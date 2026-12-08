#import <mach-o/dyld.h>
#import <dlfcn.h>
#import <spawn.h>
#import <sys/sysctl.h>
#import <UIKit/UIKit.h>

#import "AmeTelemetry.h"   // ★Task503：匿名信息收集 bootstrap（IndieFeedback 通道）
#import "AppDelegate.h"
#import "customcontrols/CustomControlsUtils.h"
#import "HostManagerBridge.h"
#import "JavaLauncher.h"
#import "LauncherPreferences.h"
#import "PLLogOutputView.h"
#import "PLProfiles.h"
#import "ModService.h"    // ★Task474：启动期存量搁浅 payload 对账挂载
#import "SurfaceViewController.h"
#import "UIKit+hook.h"
#import "config.h"
#import "FileLayoutService.h"  // Task316：文件层桌面/安卓同构（共享核心/实例扁平化/跨启动器导入）
#import "ZL2GamePath.h"  // ★Task494（P1 容器重托管）：注册表重写第五判据消费同源 heal 原语

#include <libgen.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <errno.h>
#include "utils.h"
#include "codesign.h"

// Task 43：shaderc 编译 fork server（实现于 Natives/shaderc_sandbox.m，
// CMake 同时编进本可执行文件）。在 init_redirectStdio 之后调用——见
// main() 内注释。
int ame_sb_fork_server_early(void);

#define CS_PLATFORM_BINARY 0x4000000
#define PT_TRACE_ME 0
#define PT_DETACH 11 
int ptrace(int, pid_t, caddr_t, int);
#define fm NSFileManager.defaultManager
extern char** environ;

void printEntitlementAvailability(NSString *key) {
    NSLog(@"* %@: %@", key, getEntitlementValue(key) ? @"YES" : @"NO");
}

void uncaughtExceptionHandler(NSException *exception) {
    NSLog(@"Uncaught exception: %@", exception.description);
    NSLog(@"Call stack: %@", exception.callStackSymbols);
    // Task 27：ObjC 未捕获异常也直写 fatal_trace（同 abort/exit 取证通道），
    // 避免 latestlog 管道丢尾导致现场丢失
    NSString *reasonStr = [NSString stringWithFormat:@"NSException: %@ — %@",
        exception.name, exception.reason ?: @"(no reason)"];
    ame_write_fatal_trace(reasonStr.UTF8String);
    usleep(10000);
    handle_fatal_exit(SIGABRT);
}

bool init_checkForsubstrated() {
    // Please kindly tell pwn20wnd that he sucks
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0};
    size_t miblen = 4;
    size_t size;
    int st = sysctl(mib, miblen, NULL, &size, NULL, 0);
    struct kinfo_proc * process = NULL;
    struct kinfo_proc * newprocess = NULL;
    do {
        size += size / 10;
        newprocess = realloc(process, size);
        if (!newprocess){
            if (process){
                free(process);
            }
            return nil;
        }
        process = newprocess;
        st = sysctl(mib, miblen, process, &size, NULL, 0);
    } while (st == -1 && errno == ENOMEM);
    if (st == 0){
        if (size % sizeof(struct kinfo_proc) == 0){
            int nprocess = size / sizeof(struct kinfo_proc);
            if (nprocess){
                for (int i = nprocess - 1; i >= 0; i--){
                    if(strcmp(process[i].kp_proc.p_comm,"substrated") == 0) {
                        return true;
                    }
                }
            }
        }
    }
    return false;
}

bool init_checkForJailbreak() {
    if (NSProcessInfo.processInfo.macCatalystApp) {
        // macOS doesn't automatically enable JIT.
        return false;
    } else if (init_checkForsubstrated()) {
        return true;
    }

    // Check if posix_spawn is hooked
    for (int i=0; i < _dyld_image_count(); i++) {
        if (strcmp(_dyld_get_image_name(i),"/usr/lib/pspawn_payload-stg2.dylib") == 0 ||
            strstr(_dyld_get_image_name(i),"/systemhook.dylib") != NULL) {
            return true;
        }
    }

    // Check if we have platform bit set
    // ★ Task274-f r2（F5）：flags 清零 + csops 返回值并入条件——原实现未初始化即用（csops 失败时按栈垃圾判定 platform 位）。失败/未置位统一落既有的 /Applications 目录探测兜底。
    uint32_t flags = 0;
    if (csops(0, CS_OPS_STATUS, &flags, sizeof(flags)) == 0 && (flags & CS_PLATFORM_BINARY) != 0) {
        return true;
    }

    return opendir("/Applications") != NULL;
}

void init_logDeviceAndVer(char *argument) {
    // Amethyst version
    // Task223（清单第 23 项“log 里遗留旧名字”）：横幅先报本 fork 身份
    //（Prisma，Task218 改名后的仓库名），上游出处行保持致谢语义不变。
    NSLog(@"[Pre-Init] Prisma Launcher (fork of Amethyst iOS Remastered) INIT!");
    NSLog(@"[Pre-Init] Fork: https://github.com/Gsjsjzhznsz/Prisma-Minecraft-iOS-Launcher");
    NSLog(@"[Pre-Init] Upstream: https://github.com/herbrine8403/Amethyst-iOS-MyRemastered");
    NSLog(@"[Pre-Init] Please try not to post this log of the remastered launcher to the original GitHub Issues for help.");
    NSLog(@"[Pre-Init] Version: %@ (%s)", NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"], CONFIG_TYPE);
    NSLog(@"[Pre-Init] Commit: %s (%s)", CONFIG_COMMIT, CONFIG_BRANCH);
    
    NSString *tsPath = [NSString stringWithFormat:@"%@/../_TrollStore", NSBundle.mainBundle.bundlePath];
    const char *type;
    if (!access(tsPath.UTF8String, F_OK)) {
        type = "TrollStore";
    } else if (isJailbroken) {
        type = "Jailbroken";
    } else {
        type = "Unjailbroken";
    }
    setenv("POJAV_DETECTEDINST", type, 1);
    
    NSLog(@"[Pre-Init] Device: %@", [HostManager GetModelName]);
    NSLog(@"[Pre-Init] %@ (%s)", UIDevice.currentDevice.completeOSVersion, type);
    
    NSLog(@"[Pre-init] Entitlements availability:");
    printEntitlementAvailability(@"com.apple.developer.kernel.extended-virtual-addressing");
    printEntitlementAvailability(@"com.apple.developer.kernel.increased-memory-limit");
    printEntitlementAvailability(@"com.apple.private.security.no-sandbox");
    // JIT-relevant entitlements: TrollStore grants jb.pmap_cs.custom_trust
    // (kernel-level JIT without a debugger), which isJITEnabled() fast-paths
    // on. dynamic-codesigning is the per-app JIT entitlement (iOS 18+).
    // Logging them here settles "did the launcher even see my JIT entitlement"
    // questions from latestlog alone.
    printEntitlementAvailability(@"jb.pmap_cs.custom_trust");
    printEntitlementAvailability(@"dynamic-codesigning");
}

void init_redirectStdio() {
    if (getenv("LOG_TO_CONSOLE") != NULL) {
        NSLog(@"[Pre-init] LOG_TO_CONSOLE is set, not logging to latestlog.txt");
        return;
    }

    NSLog(@"[Pre-init] Starting logging STDIO to latestlog.txt\n");

    NSString *home = @(getenv("POJAV_HOME"));
    NSString *currName = [home stringByAppendingPathComponent:@"latestlog.txt"];
    NSString *oldName = [home stringByAppendingPathComponent:@"latestlog.old.txt"];
    // Task 171：异常死亡证据保全（多人游戏偶发崩溃的日志总被轮换吃掉）。
    // 病历：用户报"多人游戏有时候会崩溃，参考上一个提交的 log.old.txt"，
    // 但该文件是干净的 26.3 多人会话（mysv.dpdns.org，60fps，干净
    // exit(0)）——崩溃会话的 latestlog 在下一次启动的"先删后移"轮换里
    // 只能存活一代，用户再玩一局就永远丢了（本会话日志即被覆盖）。
    // 保全员：轮换前读旧 latestlog.txt 尾部 8KB，若没有 hooked_exit 的
    // "exit(N) called" 终止标记（正常退出/退出码非零都会留痕；原生
    // SIGSEGV/SIGKILL 类死亡无标记），把它复制为 latestlog.crash.txt
    // （只保留最近一份，不参与轮换链）。下次崩溃后从应用容器直接取回
    // 完整现场。
    {
        NSString *crashName = [home stringByAppendingPathComponent:@"latestlog.crash.txt"];
        if ([fm fileExistsAtPath:currName]) {
            NSData *tail = nil;
            NSFileHandle *h = [NSFileHandle fileHandleForReadingAtPath:currName];
            if (h) {
                unsigned long long len = [h seekToEndOfFile];
                unsigned long long off = (len > 8192) ? (len - 8192) : 0;
                [h seekToFileOffset:off];
                tail = [h readDataToEndOfFile];
                [h closeFile];
            }
            BOOL hasExitMarker = NO;
            if (tail) {
                NSString *tailStr = [[NSString alloc] initWithData:tail
                                                           encoding:NSUTF8StringEncoding];
                hasExitMarker = (tailStr != nil) && [tailStr containsString:@") called"];
            }
            if (!hasExitMarker) {
                NSError *cpErr = nil;
                [fm removeItemAtPath:crashName error:nil];
                if ([fm copyItemAtPath:currName toPath:crashName error:&cpErr]) {
                    NSLog(@"[Pre-init] Task171: previous session died without an exit marker -- log preserved to latestlog.crash.txt (unclean-death forensics)");
                } else {
                    NSLog(@"[Pre-init] Task171: crash-log preservation failed: %@", cpErr.localizedDescription);
                }
            }
        }
    }
    [fm removeItemAtPath:oldName error:nil];
    [fm moveItemAtPath:currName toPath:oldName error:nil];

    [fm createFileAtPath:currName contents:nil attributes:nil];
    NSFileHandle *file = [NSFileHandle fileHandleForWritingAtPath:currName];

    if (!file) {
        NSLog(@"[Pre-init] Error: failed to open %@", currName);
        assert(0 && "Failed to open latestlog.txt. Check oslog for more details.");
    }

    setvbuf(stdout, 0, _IOLBF, 0); // make stdout line-buffered
    setvbuf(stderr, 0, _IONBF, 0); // make stderr unbuffered

    /* create the pipe and redirect stdout and stderr */
    static int pfd[2];
    // ★ Task275（P3-a11）：pipe() 失败不再静默——原失败后 dup2(-1) 使整条日志链
    //   瘫痪且无任何痕迹。
    if (pipe(pfd) != 0) {
        NSLog(@"[Pre-init] pipe() failed (errno=%d) -- stdout/stderr stay console-only", errno);
    } else {
    dup2(pfd[1], fileno(stdout));
    dup2(pfd[1], fileno(stderr));
    }

    /* create the logging thread */
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        static BOOL filteredSessionID;
        ssize_t rsize;
        char buf[2048];
        // Task 27 加固：
        // ① read() EINTR 重试 —— 信号中断曾可能让读取线程意外退出，
        //    此后全部日志丢失（latestlog 冻结在退出点）。
        // ② 每次迭代包 @try —— 单次异常不再杀死整个读取循环。
        // ③ Session ID 审查改为定界 splice（见内注释），不再丢 chunk 尾数据。
        while (YES) {
            do {
                rsize = read(pfd[0], buf, sizeof(buf)-1);
            } while (rsize < 0 && errno == EINTR);
            if (rsize <= 0) break;
            // ★ Task275（P1-a1）：每次迭代包 @autoreleasepool——原无限循环体跑在 GCD
            //   为单个 block 建的唯一 pool 里，每条日志 chunk 的临时 ObjC 对象
            //   （NSString/NSArray/NSData/userInfo 字典）全进程生命周期单调堆积永不
            //   drain，MC 加载期日志速率高，长会话可泄漏数百 MB（Task 2-a 遗留）。
            @autoreleasepool {
            @try {
            if (rsize < 2048) {
                buf[rsize] = '\0';
            }
            // Filter out Session ID here
            // Task 27 修复：旧实现 strcpy(censor) 后 rsize=strlen(buf)，
            // ① chunk 内审查点之后的既有数据全部丢掉（写文件长度被截短）；
            // ② 匹配落在 chunk 末尾时会越界写入陈旧缓冲区。
            // 改为定界 splice：仅当结束符 ')' 在本 chunk 内才替换，尾部数据
            // 整体前移，rsize 只缩短实际长度差；ID 跨 chunk 则留待下一块。
            if (!filteredSessionID) {
                static const char kCensor[] = "(Session ID is <censored>)";
                char *sessionStr = strstr(buf, "(Session ID is ");
                if (sessionStr) {
                    ptrdiff_t off = sessionStr - buf;
                    const char *closeParen = memchr(sessionStr, ')', (size_t)(rsize - off));
                    if (closeParen) {
                        size_t idLen = (size_t)(closeParen - sessionStr) + 1;
                        size_t censorLen = sizeof(kCensor) - 1;
                        size_t tailLen = (size_t)rsize - (size_t)off - idLen;
                        if (censorLen != idLen) {
                            memmove(sessionStr + censorLen, closeParen + 1, tailLen);
                        }
                        memcpy(sessionStr, kCensor, censorLen);
                        rsize = (ssize_t)((size_t)off + censorLen + tailLen);
                        filteredSessionID = true;
                    }
                }
            }
            if (canAppendToLog) {
                // canAppendToLog=YES 时，通过 appendToLog: 同时更新 UI 表格和发送通知
                [PLLogOutputView appendToLog:@(buf)];
            } else {
                // canAppendToLog=NO 时（默认状态，用户未打开日志面板），
                // PLLogOutputView 不会更新 UI，但 LanPortDetector 仍需要实时检测
                // MC "对局域网开放"端口。直接在后台线程发送通知，
                // LanPortDetector 的处理是线程安全的（processLogLine: 是无状态的，
                // setPort:source: 内部 dispatch_async 到主线程）。
                //
                // 关键修复：之前 canAppendToLog=NO 时完全不发送通知，
                // 导致 LanPortDetector 无法实时检测端口，用户先"对局域网开放"
                // 再点"当房主"时无法生成分享代码。
                NSString *logString = @(buf);
                NSArray *lines = [logString componentsSeparatedByCharactersInSet:
                    [NSCharacterSet newlineCharacterSet]];
                for (NSString *line in lines) {
                    if (line.length > 0) {
                        [[NSNotificationCenter defaultCenter] postNotificationName:@"PLLogOutputLineNotification"
                                                                            object:nil
                                                                          userInfo:@{@"line": line}];
                    }
                }
            }
            [file writeData:[NSData dataWithBytes:buf length:rsize]];
            // ★ Task275（效率·fsync 风暴）：原每 ≤2KB chunk 一次 synchronizeFile（逐块
            //   fsync 级刷盘），JVM 启动/shaderc 编译风暴期每秒数百次同步 I/O。改 8s
            //   节流（closeFile 前补一次终刷，不丢尾）。
            {
                static CFAbsoluteTime ame275_lastSync = 0;
                CFAbsoluteTime ame275_now = CFAbsoluteTimeGetCurrent();
                if (ame275_now - ame275_lastSync > 8.0) {
                    [file synchronizeFile];
                    ame275_lastSync = ame275_now;
                }
            }
            } @catch (NSException *e) {
                // 读取线程绝不能因单次异常死亡：死亡 = 后续日志全部丢失（Task 26 教训）
                NSLog(@"[Pre-init] latestlog reader exception: %@", e);
            }
            }
        }
        [file synchronizeFile];
        [file closeFile];
    });

    // We can start catching exception right now
    NSSetUncaughtExceptionHandler(&uncaughtExceptionHandler);
}

void init_setupAccounts() {
    NSString *controlPath = [@(getenv("POJAV_HOME")) stringByAppendingPathComponent:@"accounts"];
    [fm createDirectoryAtPath:controlPath withIntermediateDirectories:NO attributes:nil error:nil];
}

// Task92：预启动主动导出 UniversalJIT26.js 到 $POJAV_HOME（Documents）。
// 背景：StikDebug 侧的 JIT26 脚本必须与本启动器的 brk 协议严格配套
// （legacy 0x69 = x0 大小/返回地址，Universal + Extension 才是完整实现）。
// 此前 Documents 副本只在「检测到 legacy 脚本」的启动失败路径里补拷，
// 用户得先失败一次才能在 StikDebug 的 Assign Script 里选到文件。改为
// 每次启动导出（内容一致则跳过写盘），旧版 StikDebug（无按应用名自动
// 分配 universal.js）也能提前手动指派正确脚本，避免协议不配。
void init_exportJIT26Script(void) {
    NSString *inBundle = [NSBundle.mainBundle pathForResource:@"UniversalJIT26" ofType:@"js"];
    if (!inBundle) {
        NSLog(@"[Pre-init] UniversalJIT26.js missing from bundle — skip export");
        return;
    }
    NSString *dst = [NSString stringWithFormat:@"%s/UniversalJIT26.js", getenv("POJAV_HOME")];
    NSData *bundleData = [NSData dataWithContentsOfFile:inBundle];
    NSData *existing = [NSData dataWithContentsOfFile:dst];
    if (bundleData && [bundleData isEqualToData:existing]) {
        return; // 副本已与 IPA 内置版本一致，避免无谓写盘
    }
    if ([fm createFileAtPath:dst contents:bundleData attributes:nil]) {
        NSLog(@"[Pre-init] Exported Universal JIT script to Documents (StikDebug Assign-Script ready)");
    } else {
        NSLog(@"[Pre-init] Failed to export Universal JIT script to %@", dst);
    }
}

void init_setupCustomControls() {
    NSString *controlPath = [@(getenv("POJAV_HOME")) stringByAppendingPathComponent:@"controlmap"];
    [fm createDirectoryAtPath:controlPath withIntermediateDirectories:NO attributes:nil error:nil];
    generateAndSaveDefaultControl();
    generateAndSaveCustomControl();
    NSString *gamepadControlPath = [controlPath stringByAppendingPathComponent:@"gamepads"];
    [fm createDirectoryAtPath:gamepadControlPath withIntermediateDirectories:NO attributes:nil error:nil];
    generateAndSaveDefaultControlForGamepad();

    // ★ Task230（反馈 #3：持续奔跑没有效果）：存量布局死按钮迁移。装机日志
    //   （39633e4 latestlog.old:5667-5671）实锤用户布局里的"常用\n操作键"
    //   keycodes 全零（Task229 UNBOUND 诊断触发，用户按它期待奔跑却毫无
    //   反应）。出货布局已改为绑定 Left Control 341（sprint 键；配合已开启
    //   的 toggleSprint 即"持续奔跑"），但 generateAndSaveCustomControl 只在
    //   文件缺失时拷贝——存量安装拿不到新 bundle。此处对已安装的
    //   custom.json / classic.json / large-buttons.json 做同款修补：仅当
    //   按钮名含"常用"、四个键码全零时改为 341（用户自绑过的永不动）。
    //   Task231 修复（装机“打开闪退”根因，684915a 实测 latestlog 停在
    //   Task226 symlink 行）：(a) 递归 block 必须 __block——非 __block 自动
    //   变量在字面量求值时按值快照，此刻 ame230_walk 尚未赋值（ARC 零初始
    //   化为 nil），block 捕获 nil 后首次递归调用读 nil->invoke =
    //   EXC_BAD_ACCESS（硬件异常，@try 接不住）→ 无痕 SIGKILL 形态闪退；
    //   顶层 dict 必有 keys，首次递归必触发，每次启动必崩。
    //   (b) 解析必须 MutableContainers——options:0 返回不可变
    //   __NSDictionaryI，setValue:forKey: 抛 NSInvalidArgumentException
    //   被 @catch 吞掉，迁移永远失效（③白修）。
    //   反铒：Task232（反馈 #4 复发轮）：仅扫三个固定文件名不够——装机
    //   4bdd916 会话零 "sprint dead-button migrated" 锚点，用户布局是自建
    //   文件名（控件编辑器保存的任意名字）；且死按钮名含"持续 奔跑"
    //   不含"常用"。本轮改为扫描 controlmap 下【全部 .json】（排除 gamepads
    //   子目录），名字含"常用"或"奔跑"且四键码全零 → 绑 341（Left
    //   Control；配合 toggleSprint 即点一次持续奔跑）。用户自绑过（任一
    //   键码非零）的按钮永不动。
    @try {
        NSArray<NSString *> *ame230_all = [[NSFileManager defaultManager]
            contentsOfDirectoryAtPath:controlPath error:nil] ?: @[];
        NSMutableArray<NSString *> *ame230_files = [NSMutableArray array];
        for (NSString *ame230_fn in ame230_all) {
            if ([ame230_fn.pathExtension caseInsensitiveCompare:@"json"] != NSOrderedSame) continue;
            // 游戏手柄布局子目录里的文件不扫（形态不同，不迁移）
            NSString *ame230_full = [controlPath stringByAppendingPathComponent:ame230_fn];
            BOOL ame230_isDir = NO;
            if ([[NSFileManager defaultManager] fileExistsAtPath:ame230_full isDirectory:&ame230_isDir] && ame230_isDir) continue;
            [ame230_files addObject:ame230_fn];
        }
        for (NSString *ame230_fn in ame230_files) {
            NSString *ame230_p = [controlPath stringByAppendingPathComponent:ame230_fn];
            NSData *ame230_data = [NSData dataWithContentsOfFile:ame230_p];
            if (ame230_data == nil) continue;
            id ame230_obj = [NSJSONSerialization JSONObjectWithData:ame230_data
                                                            options:NSJSONReadingMutableContainers
                                                              error:nil];
            if (![ame230_obj isKindOfClass:[NSDictionary class]]) continue;
            __block BOOL ame230_changed = NO;
            __block void (^ame230_walk)(id) = ^(id node) {
                if ([node isKindOfClass:[NSDictionary class]]) {
                    // ★ Task247（T1 非SDL开常用操作键无法左右键 根修）：抽屉本体
                    //   保护。Task230 的全量 walk 把"常用\n操作键"抽屉本体的
                    //   [0,0,0,0] 误改绑 341（当时不知道这是抽屉开关按钮；Task233
                    //   实锤全零 = 抽屉本体合法形态）——用户每点一次抽屉 =
                    //   Task179 轻点锁定把 Ctrl 钉住，游戏内左/右键与疾跑行为随
                    //   抽屉开合漂移。本轮两件事：
                    //   ① 已污染布局修复：抽屉本体名字命中"常用/奔跑"且键码恰
                    //     为迁移产物 [341,0,0,0] → 复位全零（写回文件）；
                    //   ② 迁移规则收紧：抽屉容器（含 buttonProperties 的节点）
                    //     的 properties 子节点永不改绑；旧"全零→341"迁移仅对
                    //     非抽屉节点继续生效（用户自绑过的永不动）。
                    if ([node objectForKey:@"buttonProperties"] != nil) {
                        id ame230_body = [node objectForKey:@"properties"];
                        NSString *ame230_bodyName = [ame230_body isKindOfClass:[NSDictionary class]]
                            ? [ame230_body objectForKey:@"name"] : nil;
                        NSArray *ame230_bodyKc = [ame230_body isKindOfClass:[NSDictionary class]]
                            ? [ame230_body objectForKey:@"keycodes"] : nil;
                        if ([ame230_bodyName isKindOfClass:[NSString class]] &&
                            ([ame230_bodyName containsString:@"常用"] || [ame230_bodyName containsString:@"奔跑"]) &&
                            [ame230_bodyKc isKindOfClass:[NSArray class]] && ame230_bodyKc.count == 4 &&
                            [ame230_bodyKc[0] intValue] == 341 &&
                            [ame230_bodyKc[1] intValue] == 0 &&
                            [ame230_bodyKc[2] intValue] == 0 &&
                            [ame230_bodyKc[3] intValue] == 0) {
                            [ame230_body setValue:@[@0, @0, @0, @0] forKey:@"keycodes"];
                            ame230_changed = YES;
                            NSLog(@"[Pre-init] Task247: drawer-body Ctrl pollution reset (name=%@)", ame230_bodyName);
                        }
                        // 抽屉容器只递归 buttonProperties 子按钮（properties 已在上面处理）
                        NSArray *ame230_subs = [node objectForKey:@"buttonProperties"];
                        if ([ame230_subs isKindOfClass:[NSArray class]]) {
                            for (id ame230_sub in ame230_subs) ame230_walk(ame230_sub);
                        }
                    } else {
                    NSString *ame230_nm = [node objectForKey:@"name"];
                    NSArray *ame230_kc = [node objectForKey:@"keycodes"];
                    if ([ame230_nm isKindOfClass:[NSString class]] &&
                        ([ame230_nm containsString:@"常用"] || [ame230_nm containsString:@"奔跑"]) &&
                        [ame230_kc isKindOfClass:[NSArray class]] && ame230_kc.count >= 1) {
                        BOOL ame230_allZero = YES;
                        for (id k in ame230_kc) {
                            if ([k isKindOfClass:[NSNumber class]] && [k intValue] != 0) { ame230_allZero = NO; break; }
                        }
                        if (ame230_allZero) {
                            NSMutableArray *ame230_new = [ame230_kc mutableCopy];
                            ame230_new[0] = @341;
                            [node setValue:ame230_new forKey:@"keycodes"];
                            ame230_changed = YES;
                        }
                    }
                    for (NSString *ame230_k in [node allKeys]) ame230_walk([node objectForKey:ame230_k]);
                    }
                } else if ([node isKindOfClass:[NSArray class]]) {
                    for (id v in (NSArray *)node) ame230_walk(v);
                }
            };
            ame230_walk(ame230_obj);
            if (ame230_changed) {
                NSData *ame230_out = [NSJSONSerialization dataWithJSONObject:ame230_obj
                                                                    options:NSJSONWritingPrettyPrinted error:nil];
                if (ame230_out != nil && [ame230_out writeToFile:ame230_p options:NSDataWritingAtomic error:nil]) {
                    NSLog(@"[Pre-init] Task230: sprint dead-button migrated to Left Control 341 in %@", ame230_fn);
                }
            }
        }
    } @catch (NSException *ame230_e) {
        NSLog(@"[Pre-init] Task230: layout migration exception (%@)", ame230_e);
    }
}

// ★ Task484 注册表历史路径重写：launcher_profiles.json 里 gameDir 含
// "/instances/" 字面段（历史绝对路径任意 home 前缀形态，实例名层级一并剥除）、
// "/.ame287_forge_root" 字面段（URI-safe 别名历史形态）、以 "instances/"
// 相对前缀、或等于/位于 lasm（Library/Application Support/minecraft，483 代
// 旧根）之下 → 原位重写为 <root>/<tail>（整合包 profile 全悬空防线）。
// 同名 .ame484 备份保底（绝不删数据）。★Task493（P1-1）返回值语义升级：
// >=0 = 明确成功（含 0 无可改写）；-1 = 硬失败（读失败/JSON 解析失败/写盘
// 失败）——调用方据此置位迁移位图 step6，失败永不掩埋（旧版失败与 0 同形，
// marker 照写 → 永不重试 → gameDir 悬空搁浅）。
static NSInteger ame484_rewriteLegacyPrefixInProfiles(NSString *registryPath,
                                                      NSString *rootPath,
                                                      NSString *lasmPath) {
    if (registryPath.length == 0 || rootPath.length == 0) return 0;
    NSFileManager *ame484_fm = NSFileManager.defaultManager;
    if (![ame484_fm fileExistsAtPath:registryPath]) return 0;
    NSData *ame484_raw = [NSData dataWithContentsOfFile:registryPath];
    if (!ame484_raw) return -1;   // ★Task493（P1-1）：读失败是硬失败，与「无可改写」区分
    NSError *ame484_jsonErr = nil;
    NSMutableDictionary *ame484_doc = [[NSJSONSerialization JSONObjectWithData:ame484_raw
        options:NSJSONReadingMutableContainers error:&ame484_jsonErr] mutableCopy];
    if (!ame484_doc || ![ame484_doc isKindOfClass:NSDictionary.class]) return -1;   // ★Task493（P1-1）：解析失败硬失败
    NSMutableDictionary *ame484_profiles = [ame484_doc[@"profiles"] isKindOfClass:NSDictionary.class]
        ? [ame484_doc[@"profiles"] mutableCopy] : nil;
    if (!ame484_profiles) return 0;
    NSString *ame484_rootStd = [rootPath stringByStandardizingPath];
    NSString *ame484_lasmStd = lasmPath.length > 0 ? [lasmPath stringByStandardizingPath] : @"";
    NSInteger ame484_changed = 0;
    for (NSString *ame484_key in ame484_profiles.allKeys) {
        NSMutableDictionary *ame484_p = [ame484_profiles[ame484_key] isKindOfClass:NSDictionary.class]
            ? [ame484_profiles[ame484_key] mutableCopy] : nil;
        if (!ame484_p) continue;
        NSString *ame484_gd = [ame484_p[@"gameDir"] isKindOfClass:NSString.class]
            ? ame484_p[@"gameDir"] : nil;
        if (ame484_gd.length == 0) continue;
        NSString *ame484_new = nil;
        // 判据族（互斥按序）：lasm 前缀 / instances 段（剥实例名层） / 相对 instances/ 前缀 / ame287 别名段
        if (ame484_lasmStd.length > 0 &&
            ([ame484_gd isEqualToString:ame484_lasmStd] ||
             [ame484_gd hasPrefix:[ame484_lasmStd stringByAppendingString:@"/"]])) {
            NSString *ame484_tail = [ame484_gd substringFromIndex:ame484_lasmStd.length];
            ame484_new = ame484_tail.length > 0
                ? [ame484_rootStd stringByAppendingString:ame484_tail]
                : ame484_rootStd;
        } else {
            NSRange ame484_inst = [ame484_gd rangeOfString:@"/instances/" options:NSBackwardsSearch];
            BOOL ame484_rel = [ame484_gd hasPrefix:@"instances/"];
            if (ame484_inst.location != NSNotFound || ame484_rel) {
                NSString *ame484_after = ame484_rel
                    ? [ame484_gd substringFromIndex:@"instances/".length]
                    : [ame484_gd substringFromIndex:NSMaxRange(ame484_inst)];
                // 剥实例名层：instances/<id>/<tail> → 根/<tail>（收编已拉平层级）
                NSArray *ame484_comps = [ame484_after pathComponents];
                // Task484-r2：NSArray 下标/firstObject 取值静态类型是 id，.length 直连
                //   编译失败（CI 46216967666 main.m:539:72 实锚）——显式收型 NSString*
                NSString *ame484_first = ame484_comps.count > 0
                    ? (NSString *)ame484_comps.firstObject : nil;
                NSString *ame484_tail = (ame484_first.length > 0 && ame484_comps.count > 1)
                    ? [ame484_after substringFromIndex:[ame484_after rangeOfString:ame484_first].location
                                                     + ame484_first.length + 1]
                    : nil;
                ame484_new = ame484_tail.length > 0
                    ? [ame484_rootStd stringByAppendingPathComponent:ame484_tail]
                    : ame484_rootStd;
            } else {
                NSRange ame484_ame287 = [ame484_gd rangeOfString:@"/.ame287_forge_root"];
                if (ame484_ame287.location != NSNotFound) {
                    NSString *ame484_tail = [ame484_gd substringFromIndex:NSMaxRange(ame484_ame287)];
                    ame484_new = ame484_tail.length > 0
                        ? [ame484_rootStd stringByAppendingString:ame484_tail]
                        : ame484_rootStd;
                }
            }
        }
        // ★Task494（P1 容器重托管·第五判据）：前四判据全不命中且 gameDir 为
        //   绝对路径、磁盘上不存在、命中旧容器形态（含 /Containers/Data/
        //   Application/ 段）→ 直接调 [ZL2GamePath ame494_healLegacyGameDirPath:]
        //   重托管到当前容器/当前根（[Task494] container rehost 锚在 heal 内
        //   打）。线上病历：实例 gameDir 指向已卸载的旧 LiveContainer 容器
        //   UUID，四判据（lasm/instances 段/相对前缀/ame287 别名）均不认
        //   容器 UUID 形态 → 悬空 gameDir 一直存活。结果 != 原值才记一次
        //   改写；硬失败语义沿用 Task493 位图（本函数 -1 → step6 不置位
        //   下轮补跑），本判据不新增失败态。
        if (ame484_new.length == 0 && [ame484_gd isAbsolutePath]
            && ![ame484_fm fileExistsAtPath:ame484_gd]) {
            NSString *ame494_healed = [ZL2GamePath ame494_healLegacyGameDirPath:ame484_gd];
            if (ame494_healed.length > 0 && ![ame494_healed isEqualToString:ame484_gd]) {
                ame484_new = ame494_healed;
            }
        }
        if (ame484_new.length == 0 || [ame484_new isEqualToString:ame484_gd]) continue;
        ame484_p[@"gameDir"] = ame484_new;
        ame484_profiles[ame484_key] = ame484_p;
        ame484_changed++;
    }
    if (ame484_changed == 0) return 0;
    ame484_doc[@"profiles"] = ame484_profiles;
    NSData *ame484_out = [NSJSONSerialization dataWithJSONObject:ame484_doc
        options:NSJSONWritingPrettyPrinted error:nil];
    if (!ame484_out) return -1;   // ★Task493（P1-1）：序列化失败硬失败
    if (![ame484_fm fileExistsAtPath:[registryPath stringByAppendingString:@".ame484"]]) {
        [ame484_fm copyItemAtPath:registryPath
            toPath:[registryPath stringByAppendingString:@".ame484"] error:nil];
    }
    if ([ame484_out writeToFile:registryPath atomically:YES]) {
        NSLog(@"[Task484] profiles rewritten: %ld gameDir(s) re-rooted -> %@ (%@)",
              (long)ame484_changed, rootPath, registryPath.lastPathComponent);
        return ame484_changed;
    }
    return -1;   // ★Task493（P1-1）：写盘失败（典型磁盘满）硬失败，step6 不置位下轮补跑
}

// ★Task493（重制版报告 P1-1/P1-2/P1-3/P2-1/P2-6 根修）：单根迁移七步完成位图。
// 旧 marker 只记「迁移开始」不记「逐步完成位」：注册表重写失败（磁盘满等）
// 后 lasm/.ame287/instances 三源已在前轮摘除，sourcesPresent=NO 走幂等直通，
// 残留 gameDir 永久悬空（备份里看得见、启动用错根摸不着）。根修四件套：
//   ① marker 位图化（.ame484_single_root_steps）：七步各自完成位 + sealed 总位，
//     每轮启动按位补跑未完成步骤；注册表重写以「明确成功」才置位（P1-1）；
//   ② fold 顶层同名冲突不再静默搁浅：src 项空目录直删，否则整树归档至
//     instances_conflict-<时间戳>/<顶层名>，日志锚显式报告（P1-2/P2-1）；
//   ③ .minecraft 真实目录纳入收编清单（P1-3）；
//   ④ 空壳判定改「零条目（含隐藏）才删」，仅剩 .fabric 等隐藏数据的目录
//     不再被判空壳连数据删除（P2-6）。
// 旧空 marker .ame484_single_root 继续落位（兼容外部判读），位图才是权威。
static NSString *ame493_stepsMarkerPath(NSString *rootPath) {
    return [rootPath stringByAppendingPathComponent:@".ame484_single_root_steps"];
}

static NSMutableDictionary *ame493_loadSteps(NSString *rootPath) {
    NSData *ame493_raw = [NSData dataWithContentsOfFile:ame493_stepsMarkerPath(rootPath)];
    id ame493_json = ame493_raw ? [NSJSONSerialization JSONObjectWithData:ame493_raw options:0 error:nil] : nil;
    if ([ame493_json isKindOfClass:[NSMutableDictionary class]]) return ame493_json;
    if ([ame493_json isKindOfClass:[NSDictionary class]]) return [ame493_json mutableCopy];
    return [NSMutableDictionary dictionary];
}

static BOOL ame493_stepDone(NSDictionary *ame493_steps, NSString *ame493_key) {
    return [ame493_steps[ame493_key] boolValue];
}

static void ame493_setStepDone(NSMutableDictionary *ame493_steps, NSString *rootPath, NSString *ame493_key) {
    ame493_steps[ame493_key] = @YES;
    NSData *ame493_out = [NSJSONSerialization dataWithJSONObject:ame493_steps
        options:NSJSONWritingPrettyPrinted error:nil];
    if (ame493_out) [ame493_out writeToFile:ame493_stepsMarkerPath(rootPath) atomically:YES];
}

// 冲突归档目录（P1-2/P2-1）：root/instances_conflict-<yyyyMMdd-HHmmss>，
// 惰性创建；同轮多次冲突共享同一目录（同秒时间戳）。
static NSString *ame493_conflictArchiveDir(NSString *rootPath) {
    NSDateFormatter *ame493_fmt = [[NSDateFormatter alloc] init];
    ame493_fmt.dateFormat = @"yyyyMMdd-HHmmss";
    ame493_fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    NSString *ame493_dir = [rootPath stringByAppendingPathComponent:
        [@"instances_conflict-" stringByAppendingString:[ame493_fmt stringFromDate:[NSDate date]]]];
    [NSFileManager.defaultManager createDirectoryAtPath:ame493_dir
        withIntermediateDirectories:YES attributes:nil error:nil];
    return ame493_dir;
}

// ★ Task484 move-if-absent 整目录收编原语（Task493 位图化轮增强）：
//   src 全部条目（含隐藏——Task493：隐藏项也是数据）并入 dst；dst 同名在场时
//   不再静默搁浅：src 项为空目录直删，否则整树归档至 instances_conflict-
//   <时间戳>/（「绝不覆盖用户数据」语义不变，被跳过项从此可追溯可救援）；
//   src 搬空（零条目，含隐藏——P2-6：仅剩 .fabric 的目录不再被判空壳连数据
//   删除）即摘壳。返回搬入条数；conflictedOut 非空时回填归档数。
static NSInteger ame484_foldMoveIfAbsent(NSString *srcDir, NSString *dstDir, NSString *rootPath, NSInteger *conflictedOut) {
    NSFileManager *ame484_fmf = NSFileManager.defaultManager;
    if (![ame484_fmf fileExistsAtPath:dstDir]) {
        [ame484_fmf createDirectoryAtPath:dstDir withIntermediateDirectories:YES attributes:nil error:nil];
    }
    NSInteger ame484_moved = 0, ame484_conflicted = 0;
    for (NSString *ame484_name in [ame484_fmf contentsOfDirectoryAtPath:srcDir error:nil] ?: @[]) {
        if (ame484_name.length == 0) continue;
        NSString *ame484_from = [srcDir stringByAppendingPathComponent:ame484_name];
        NSString *ame484_to = [dstDir stringByAppendingPathComponent:ame484_name];
        if ([ame484_fmf fileExistsAtPath:ame484_to]) {
            // ★Task493（P1-2）：顶层同名冲突不再静默跳过——空目录直删，其余归档
            NSDictionary *ame484_srcAttrs = [ame484_fmf attributesOfItemAtPath:ame484_from error:nil];
            BOOL ame484_srcIsEmptyDir = NO;
            if (ame484_srcAttrs && [ame484_srcAttrs fileType] == NSFileTypeDirectory) {
                NSArray *ame484_srcEntries = [ame484_fmf contentsOfDirectoryAtPath:ame484_from error:nil] ?: @[];
                ame484_srcIsEmptyDir = (ame484_srcEntries.count == 0);
            }
            if (ame484_srcIsEmptyDir) {
                [ame484_fmf removeItemAtPath:ame484_from error:nil];
                continue;
            }
            if (rootPath.length > 0) {
                NSString *ame484_conflictTo = [[ame493_conflictArchiveDir(rootPath)
                    stringByAppendingPathComponent:ame484_name] copy];
                NSUInteger ame484_seq = 2;
                while ([ame484_fmf fileExistsAtPath:ame484_conflictTo]) {
                    ame484_conflictTo = [[ame493_conflictArchiveDir(rootPath)
                        stringByAppendingPathComponent:
                        [NSString stringWithFormat:@"%@-%lu", ame484_name, (unsigned long)ame484_seq++]] copy];
                }
                if ([ame484_fmf moveItemAtPath:ame484_from toPath:ame484_conflictTo error:nil]) {
                    ame484_conflicted++;
                    NSLog(@"[Task493] fold conflict archived: %@/%@ -> %@ (dst entry kept, never overwritten)",
                          srcDir.lastPathComponent, ame484_name, ame484_conflictTo);
                    continue;
                }
            }
            NSLog(@"[Task493] fold conflict UNRESOLVED (archive move failed): %@ -- dst kept authoritative, src kept in place", ame484_from);
            continue;
        }
        if ([ame484_fmf moveItemAtPath:ame484_from toPath:ame484_to error:nil]) ame484_moved++;
    }
    // ★Task493（P2-6）：空壳判定改零条目（含隐藏）
    NSArray *ame484_left = [ame484_fmf contentsOfDirectoryAtPath:srcDir error:nil] ?: @[];
    if (ame484_left.count == 0) [ame484_fmf removeItemAtPath:srcDir error:nil];
    if (conflictedOut) *conflictedOut = ame484_conflicted;
    return ame484_moved;
}

// ★ Task484 版本隔离形态数据上提（Task322 game/ 扁平化同族）：根下
// versions/<vid>/ 内的游戏内容项 move-if-absent 上提到根（jar/json/prisma/
// native/logs 不动）——安卓 Pojav 扁平布局同构；FML 12 game locator 硬要求
// gameDir 必须直接包含 versions/，隔离形态 gameDir=versions/<vid> 是
// x9rnO7v 定谳的 "game locator failed" 根因面。
// ★Task493（P2-1）：根同名在场时不再静默搁浅——vid 项整树归档至
// instances_conflict-<时间戳>/<vid>/<item>，可追溯可救援。
static NSInteger ame484_promoteIsolationPayload(NSString *rootPath) {
    NSFileManager *ame484_fmp = NSFileManager.defaultManager;
    NSString *ame484_versions = [rootPath stringByAppendingPathComponent:@"versions"];
    NSArray<NSString *> *ame484_items = @[
        @"mods", @"saves", @"config", @"resourcepacks", @"shaderpacks",
        @"screenshots", @"crash-reports", @"options.txt",
        @"servers.dat", @"servers.dat_old", @"usercache.json",
        @"hotbar.nbt", @"realms_persistence.json",
    ];
    NSInteger ame484_promoted = 0, ame484_conflicted = 0;
    for (NSString *ame484_vid in [ame484_fmp contentsOfDirectoryAtPath:ame484_versions error:nil] ?: @[]) {
        if ([ame484_vid hasPrefix:@"."]) continue;
        NSString *ame484_vd = [ame484_versions stringByAppendingPathComponent:ame484_vid];
        BOOL ame484_isDir = NO;
        if (![ame484_fmp fileExistsAtPath:ame484_vd isDirectory:&ame484_isDir] || !ame484_isDir) continue;
        for (NSString *ame484_item in ame484_items) {
            NSString *ame484_from = [ame484_vd stringByAppendingPathComponent:ame484_item];
            if (![ame484_fmp fileExistsAtPath:ame484_from]) continue;
            NSString *ame484_to = [rootPath stringByAppendingPathComponent:ame484_item];
            if ([ame484_fmp fileExistsAtPath:ame484_to]) {
                // ★Task493（P2-1）：根在场即权威（绝不覆盖），但 src 项不再静默搁浅
                NSString *ame484_conflictBase = [ame493_conflictArchiveDir(rootPath)
                    stringByAppendingPathComponent:ame484_vid];
                [ame484_fmp createDirectoryAtPath:ame484_conflictBase
                    withIntermediateDirectories:YES attributes:nil error:nil];
                NSString *ame484_conflictTo = [ame484_conflictBase stringByAppendingPathComponent:ame484_item];
                NSUInteger ame484_seq = 2;
                while ([ame484_fmp fileExistsAtPath:ame484_conflictTo]) {
                    ame484_conflictTo = [ame484_conflictBase stringByAppendingPathComponent:
                        [NSString stringWithFormat:@"%@-%lu", ame484_item, (unsigned long)ame484_seq++]];
                }
                if ([ame484_fmp moveItemAtPath:ame484_from toPath:ame484_conflictTo error:nil]) {
                    ame484_conflicted++;
                    NSLog(@"[Task493] isolation payload conflict archived: %@ -> %@", ame484_from, ame484_conflictTo);
                }
                continue;
            }
            if ([ame484_fmp moveItemAtPath:ame484_from toPath:ame484_to error:nil]) ame484_promoted++;
        }
    }
    if (ame484_conflicted > 0) {
        NSLog(@"[Task493] isolation payload conflicts archived: %ld item(s) -- root entries kept authoritative", (long)ame484_conflicted);
    }
    return ame484_promoted;
}

// ═══════════════════════════════════════════════════════════════════════════
// ★Task495-C：旧容器实例数据物理迁移（“尸体收编”）。
// 病历链：LiveContainer 每次重装宿主容器 UUID 漂移（实锚 7ACEA57C-…→284E7626-…）。
// Task494（faecb4e2）的 ame494_healLegacyGameDirPath 只收敛了“路径指针”——把存量
// 配置里指向旧容器的死 gameDir 重托管到当前容器；但旧容器里实际存在的用户数据
// 文件（mods/saves/config/resourcepacks/shaderpacks/options.txt/...）从未被搬走：
// 路径全对、mods 目录是空的，FML Mod List 只剩 Minecraft+NeoForge 本体
// （mclo.gs/htus71C latestlog 定谳）。本 sweep 在启动早期一次性补齐物理搬迁，
// 纪律：一次性 / 幂等 / 保守——
//   ① 枚举 /private/var/mobile/Containers/Data/Application/*（除当前宿主容器
//     UUID 与当前数据根），在候选旧容器下按已知形态找旧数据根：
//     LC guest 形态 Documents/Data/Application/<guest>/Documents 下的
//     minecraft / .minecraft / instances（实例父形态）/ Library/Application
//     Support/minecraft（483 代 lasm），直连形态 Documents 下同款；
//   ② 指纹门：旧 home 层须有本启动器家族 marker（latestlog.txt/controlmap/
//     accounts/Prisma2/launcher_preferences*.plist/...）才认领——防误吞其他
//     App 容器里的同名 minecraft 目录；再加内容门（白名单项至少一项在场）。
//   ③ 白名单 deep-merge 进当前单根（对齐本文件 ame484_promoteIsolationPayload
//     既有清单，扩充 coremods/kubejs——NeoForge coremods 与 KubeJS 脚本同为
//     用户内容；versions/assets/libraries 等下载类 payload 与
//     launcher_profiles.json（注册表指针归 Task484/494 重写链管辖）明确不在
//     搬移面）：当前根缺席 → 整项 move（rename 跨容器失败则 copy+unlink，
//     copy 先实点校验文件数/字节数相等后才摘源）；当前根同名在场 → 绝不
//     覆盖，冲突项整条目归档至当前根 ame495_migrated_archive/<ts>/<相对路径>
//     （Task493 instances_conflict 惯例同构），目录递归合并、冲突叶项各自归档。
//   ④ 幂等：当前数据根写 ame495_migrate.done（JSON：每旧根 → 源容器 UUID/
//     统计），已处理旧根下次启动零开销跳过；发现标记外的新旧容器 UUID 照常
//     收编并追加记录。
//   ⑤ 全程不删除旧容器原始数据（move 失败保留原文件；copy+unlink 只在实点
//     校验通过后摘源）。任何失败只打日志，绝不阻塞启动。
// 调用点：main() 内 init_setupPCLLayout 之后（Task484 单根 + POJAV_GAME_DIR
// 已落位、PCL 布局收敛完成）、PLProfiles updateCurrent / ame353 校验链之前。
// ═══════════════════════════════════════════════════════════════════════════

// 白名单（对齐本文件 ame484_promoteIsolationPayload 既有清单；扩充 coremods/kubejs）
static NSArray<NSString *> *ame495_whitelistItems(void) {
    return @[
        @"mods", @"saves", @"config", @"resourcepacks", @"shaderpacks",
        @"coremods", @"kubejs", @"screenshots", @"crash-reports",
        @"options.txt", @"servers.dat", @"servers.dat_old",
        @"usercache.json", @"hotbar.nbt", @"realms_persistence.json",
    ];
}

// 旧 home 层指纹 marker（任一在场即认定“本启动器家族的数据容器”）。
// 取材均为本启动器启动链在 POJAV_HOME 层落位的实锚文件/目录（init_* 系列产物）。
static NSArray<NSString *> *ame495_homeFingerprints(void) {
    return @[
        @"latestlog.txt", @"controlmap", @"accounts", @"Prisma2",
        @"ame316_filelayout.done", @".ame321_upgrade_record.plist",
        @"resolv.conf", @"java_runtimes", @"customcontrols",
        @"launcher_preferences.plist", @"launcher_preferences_v2.plist",
    ];
}

// ★Task495-C 统计账（moved/archived = 文件/条目计数，bytes = 搬移+归档实点字节）
typedef struct {
    NSInteger moved;          // 成功搬入当前根的文件数（文件粒度实点）
    NSInteger archived;       // 冲突归档成功条目数
    NSInteger skipped;        // move+copy 双失败（原文件保留原地）条目数
    NSInteger conflicts;      // 同名冲突 encounter 总数（含归档失败）
    unsigned long long bytes; // 搬移+归档字节合计（目录树实点统计）
} ame495_stats_t;

// 目录树实点统计（copy 校验与 bytes 记账共用；enumeratorAtPath 不跟随 symlink）
static void ame495_treeStats(NSString *path, NSFileManager *ame495_fm,
                             NSInteger *filesOut, unsigned long long *bytesOut) {
    NSInteger ame495_n = 0;
    unsigned long long ame495_b = 0;
    NSDirectoryEnumerator *ame495_enum = [ame495_fm enumeratorAtPath:path];
    NSString *ame495_rel;
    while ((ame495_rel = [ame495_enum nextObject])) {
        NSDictionary *ame495_a = [ame495_fm attributesOfItemAtPath:
            [path stringByAppendingPathComponent:ame495_rel] error:nil];
        if (!ame495_a) continue;
        if ([ame495_a[NSFileType] isEqualToString:NSFileTypeDirectory]) continue;
        ame495_n++;
        ame495_b += [ame495_a[NSFileSize] unsignedLongLongValue];
    }
    if (filesOut) *filesOut = ame495_n;
    if (bytesOut) *bytesOut = ame495_b;
}

// 单条目实点审计：文件 → 1 文件/字节数；目录 → 树内文件数/总字节（一次性迁移
// 可接受的 O(N) 遍历；marker 记账与 copy 校验共用同一实现，口径恒一致）。
static void ame495_itemAudit(NSString *path, NSFileManager *ame495_fm,
                             NSInteger *filesOut, unsigned long long *bytesOut) {
    NSDictionary *ame495_a = [ame495_fm attributesOfItemAtPath:path error:nil];
    if (!ame495_a) { if (filesOut) *filesOut = 0; if (bytesOut) *bytesOut = 0; return; }
    if ([ame495_a[NSFileType] isEqualToString:NSFileTypeDirectory]) {
        ame495_treeStats(path, ame495_fm, filesOut, bytesOut);
        return;
    }
    if (filesOut) *filesOut = 1;
    if (bytesOut) *bytesOut = [ame495_a[NSFileSize] unsignedLongLongValue];
}

// 保源搬移原语：① rename（同卷同用户跨容器目录 rename 通常一步到位，原子）；
// ② 失败降级 copy+unlink——copy 成功且实点校验（文件：字节数相等；目录：文件
// 数+字节数相等）通过才摘源；校验不过删除残拷贝、保留旧容器原文件（绝不裸删）。
static BOOL ame495_movePreservingSource(NSString *src, NSString *dst, NSFileManager *ame495_fm) {
    if ([ame495_fm moveItemAtPath:src toPath:dst error:nil]) return YES;
    if ([ame495_fm copyItemAtPath:src toPath:dst error:nil]) {
        NSDictionary *ame495_sa = [ame495_fm attributesOfItemAtPath:src error:nil];
        BOOL ame495_ok = NO;
        if (ame495_sa && [ame495_sa[NSFileType] isEqualToString:NSFileTypeDirectory]) {
            NSInteger ame495_sn = 0, ame495_dn = 0;
            unsigned long long ame495_sb = 0, ame495_db = 0;
            ame495_treeStats(src, ame495_fm, &ame495_sn, &ame495_sb);
            ame495_treeStats(dst, ame495_fm, &ame495_dn, &ame495_db);
            ame495_ok = (ame495_sn == ame495_dn && ame495_sb == ame495_db);
        } else {
            NSDictionary *ame495_da = [ame495_fm attributesOfItemAtPath:dst error:nil];
            ame495_ok = ame495_sa && ame495_da
                && [ame495_sa[NSFileSize] unsignedLongLongValue]
                   == [ame495_da[NSFileSize] unsignedLongLongValue];
        }
        if (ame495_ok) {
            [ame495_fm removeItemAtPath:src error:nil];
            return YES;
        }
        NSLog(@"[Task495-C] copy verify FAILED (count/bytes mismatch) -- dst copy removed, source kept in place: %@", src);
        [ame495_fm removeItemAtPath:dst error:nil];
    }
    return NO;
}

// 冲突归档：src 整条目搬移至 archiveBase/<rel>[-N]（Task493 instances_conflict
// 同构：同轮共享 <ts> 目录、同名顺序 -2/-3…；目录结构保持相对路径）。
// rename 失败（极端跨卷）降级保源 copy。返回最终归档路径；失败返回 nil 且
// 原文件保留原地——归档本身绝不能弄丢数据。
static NSString *ame495_archiveConflict(NSString *src, NSString *relPath,
                                        NSString *archiveBase, NSFileManager *ame495_fm) {
    if (archiveBase.length == 0 || relPath.length == 0) return nil;
    NSString *ame495_to = [archiveBase stringByAppendingPathComponent:relPath];
    NSUInteger ame495_seq = 2;
    while ([ame495_fm fileExistsAtPath:ame495_to]) {
        ame495_to = [archiveBase stringByAppendingPathComponent:
            [NSString stringWithFormat:@"%@-%lu", relPath, (unsigned long)ame495_seq++]];
    }
    [ame495_fm createDirectoryAtPath:[ame495_to stringByDeletingLastPathComponent]
        withIntermediateDirectories:YES attributes:nil error:nil];
    if ([ame495_fm moveItemAtPath:src toPath:ame495_to error:nil]) return ame495_to;
    if (ame495_movePreservingSource(src, ame495_to, ame495_fm)) return ame495_to;
    NSLog(@"[Task495-C] conflict archive FAILED -- item kept in old container (never deleted): %@", src);
    return nil;
}

// deep-merge：srcDir → dstDir 递归并入（现役根权威，绝不覆盖）。
//   叶子缺席 → move（保源原语）；叶子同名 → 双方皆目录递归，否则整条目冲突
//   归档；src 侧搬空（零条目含隐藏，Task493 P2-6 空壳判定同款）才摘壳，
//   残留冲突项绝不删。item = 归属白名单键（mods/saves/...，perItem 文件计数）。
static void ame495_mergeTree(NSString *srcDir, NSString *dstDir, NSString *relPrefix,
                             NSString *item, NSString *archiveBase,
                             NSFileManager *ame495_fm, ame495_stats_t *st,
                             NSMutableDictionary<NSString *, NSNumber *> *perItem) {
    if (![ame495_fm fileExistsAtPath:dstDir]) {
        [ame495_fm createDirectoryAtPath:dstDir withIntermediateDirectories:YES attributes:nil error:nil];
    }
    for (NSString *ame495_name in [ame495_fm contentsOfDirectoryAtPath:srcDir error:nil] ?: @[]) {
        if (ame495_name.length == 0) continue;
        NSString *ame495_from = [srcDir stringByAppendingPathComponent:ame495_name];
        NSString *ame495_to = [dstDir stringByAppendingPathComponent:ame495_name];
        NSString *ame495_rel = relPrefix.length > 0
            ? [NSString stringWithFormat:@"%@/%@", relPrefix, ame495_name] : ame495_name;
        if (![ame495_fm fileExistsAtPath:ame495_to]) {
            NSInteger ame495_n = 0;
            unsigned long long ame495_b = 0;
            if ([ame495_fm moveItemAtPath:ame495_from toPath:ame495_to error:nil]
                || ame495_movePreservingSource(ame495_from, ame495_to, ame495_fm)) {
                ame495_itemAudit(ame495_to, ame495_fm, &ame495_n, &ame495_b);
                st->moved += ame495_n;
                st->bytes += ame495_b;
                perItem[item] = @([perItem[item] integerValue] + ame495_n);
            } else {
                st->skipped++;
                NSLog(@"[Task495-C] leaf move FAILED (rename+copy) -- kept in old container (never deleted): %@", ame495_from);
            }
            continue;
        }
        NSDictionary *ame495_fa = [ame495_fm attributesOfItemAtPath:ame495_from error:nil];
        BOOL ame495_fDir = ame495_fa && [ame495_fa[NSFileType] isEqualToString:NSFileTypeDirectory];
        NSDictionary *ame495_ta = [ame495_fm attributesOfItemAtPath:ame495_to error:nil];
        BOOL ame495_tDir = ame495_ta && [ame495_ta[NSFileType] isEqualToString:NSFileTypeDirectory];
        if (ame495_fDir && ame495_tDir) {
            ame495_mergeTree(ame495_from, ame495_to, ame495_rel, item, archiveBase, ame495_fm, st, perItem);
            continue;
        }
        // 叶子同名冲突（file vs file / 类型不一）：现役根权威，整条目归档
        st->conflicts++;
        NSString *ame495_arch = ame495_archiveConflict(ame495_from, ame495_rel, archiveBase, ame495_fm);
        if (ame495_arch) {
            st->archived++;
            NSInteger ame495_na = 0;
            unsigned long long ame495_ba = 0;
            ame495_itemAudit(ame495_arch, ame495_fm, &ame495_na, &ame495_ba);
            st->bytes += ame495_ba;
            NSLog(@"[Task495-C] conflict archived (dst entry kept, never overwritten): %@ -> %@", ame495_from, ame495_arch);
        } else {
            st->skipped++;
        }
    }
    NSArray *ame495_left = [ame495_fm contentsOfDirectoryAtPath:srcDir error:nil] ?: @[];
    if (ame495_left.count == 0) [ame495_fm removeItemAtPath:srcDir error:nil];
}

// 单白名单项搬移决策树：
//   当前根缺席 → 整项 move（保源原语）；在场且双方皆目录 → deep-merge；
//   在场但类型不一（file vs dir / file vs file）→ 整项冲突归档（现役根权威）。
// relPrefix 归档相对路径前缀（顶层项 = @""，实例嵌套项 = instances/<实例名>）。
static void ame495_migrateOneItem(NSString *src, NSString *item, NSString *relPrefix,
                                  NSString *curRoot, NSString *archiveBase,
                                  NSFileManager *ame495_fm, ame495_stats_t *st,
                                  NSMutableDictionary<NSString *, NSNumber *> *perItem) {
    if (![ame495_fm fileExistsAtPath:src]) return;
    NSString *ame495_dst = [curRoot stringByAppendingPathComponent:item];
    NSString *ame495_rel = relPrefix.length > 0
        ? [NSString stringWithFormat:@"%@/%@", relPrefix, item] : item;

    if (![ame495_fm fileExistsAtPath:ame495_dst]) {
        NSInteger ame495_n = 0;
        unsigned long long ame495_b = 0;
        if ([ame495_fm moveItemAtPath:src toPath:ame495_dst error:nil]
            || ame495_movePreservingSource(src, ame495_dst, ame495_fm)) {
            ame495_itemAudit(ame495_dst, ame495_fm, &ame495_n, &ame495_b);
            st->moved += ame495_n;
            st->bytes += ame495_b;
            perItem[item] = @([perItem[item] integerValue] + ame495_n);
        } else {
            st->skipped++;
            NSLog(@"[Task495-C] item move FAILED (rename+copy) -- kept in old container (never deleted): %@", src);
        }
        return;
    }

    NSDictionary *ame495_sa = [ame495_fm attributesOfItemAtPath:src error:nil];
    BOOL ame495_sDir = ame495_sa && [ame495_sa[NSFileType] isEqualToString:NSFileTypeDirectory];
    NSDictionary *ame495_da = [ame495_fm attributesOfItemAtPath:ame495_dst error:nil];
    BOOL ame495_dDir = ame495_da && [ame495_da[NSFileType] isEqualToString:NSFileTypeDirectory];
    if (ame495_sDir && ame495_dDir) {
        ame495_mergeTree(src, ame495_dst, ame495_rel, item, archiveBase, ame495_fm, st, perItem);
        return;
    }
    st->conflicts++;
    NSString *ame495_arch = ame495_archiveConflict(src, ame495_rel, archiveBase, ame495_fm);
    if (ame495_arch) {
        st->archived++;
        NSInteger ame495_na = 0;
        unsigned long long ame495_ba = 0;
        ame495_itemAudit(ame495_arch, ame495_fm, &ame495_na, &ame495_ba);
        st->bytes += ame495_ba;
        NSLog(@"[Task495-C] conflict archived (dst entry kept, never overwritten): %@ -> %@", src, ame495_arch);
    } else {
        st->skipped++;
    }
}

// 单旧根 → 当前根内容搬移：
//   ① 顶层白名单项（minecraft / .minecraft / lasm 形态根）；
//   ② 根内嵌 instances/<实例>/ 白名单项（实例层级折平并入单根——Task484
//     instances 收编语义同构，冲突归档路径保留 instances/<实例名>/<项> 结构）；
//   ③ 实例父形态根（根即 instances/，<名>/ 即实例层）。
static void ame495_migrateRootContent(NSString *oldRoot, NSString *curRoot,
                                      NSString *archiveBase, NSFileManager *ame495_fm,
                                      ame495_stats_t *st,
                                      NSMutableDictionary<NSString *, NSNumber *> *perItem) {
    for (NSString *ame495_item in ame495_whitelistItems()) {
        ame495_migrateOneItem([oldRoot stringByAppendingPathComponent:ame495_item],
                              ame495_item, @"", curRoot, archiveBase,
                              ame495_fm, st, perItem);
    }
    BOOL ame495_parentForm = [oldRoot.lastPathComponent caseInsensitiveCompare:@"instances"] == NSOrderedSame;
    NSString *ame495_instDir = ame495_parentForm
        ? oldRoot : [oldRoot stringByAppendingPathComponent:@"instances"];
    for (NSString *ame495_name in [ame495_fm contentsOfDirectoryAtPath:ame495_instDir error:nil] ?: @[]) {
        if ([ame495_name hasPrefix:@"."]) continue;
        NSString *ame495_inst = [ame495_instDir stringByAppendingPathComponent:ame495_name];
        BOOL ame495_isDir = NO;
        if (![ame495_fm fileExistsAtPath:ame495_inst isDirectory:&ame495_isDir] || !ame495_isDir) continue;
        for (NSString *ame495_item in ame495_whitelistItems()) {
            ame495_migrateOneItem([ame495_inst stringByAppendingPathComponent:ame495_item],
                                  ame495_item,
                                  [NSString stringWithFormat:@"instances/%@", ame495_name],
                                  curRoot, archiveBase, ame495_fm, st, perItem);
        }
    }
}

// POJAV_HOME 形态下首个 Containers/Data/Application/<uuid> 段（= LiveContainer
// 宿主容器 UUID；直连安装形态即本 App 自身容器 UUID）。
static NSString *ame495_firstContainerUuid(NSString *path) {
    NSArray<NSString *> *ame495_c = path.pathComponents;
    for (NSUInteger ame495_i = 0; ame495_i + 3 < ame495_c.count; ame495_i++) {
        if ([ame495_c[ame495_i] isEqualToString:@"Containers"]
            && [ame495_c[ame495_i + 1] isEqualToString:@"Data"]
            && [ame495_c[ame495_i + 2] isEqualToString:@"Application"]) {
            return ame495_c[ame495_i + 3];
        }
    }
    return nil;
}

// 指纹门：旧 home 层有任一启动器家族 marker 才认领（防误吞其他 App 容器数据）。
static BOOL ame495_homeHasFingerprint(NSString *homeBase, NSFileManager *ame495_fm) {
    for (NSString *ame495_m in ame495_homeFingerprints()) {
        if ([ame495_fm fileExistsAtPath:[homeBase stringByAppendingPathComponent:ame495_m]]) return YES;
    }
    return NO;
}

// 单白名单项数据判定：文件在场即算；目录须非空（零条目含隐藏）——空 mods/ 壳
// 不算数据，防旧容器“空根”过早 seal 幂等标记（Task493 P2-6 空壳判定同款）。
static BOOL ame495_itemHasData(NSString *path, NSFileManager *ame495_fm) {
    BOOL ame495_isDir = NO;
    if (![ame495_fm fileExistsAtPath:path isDirectory:&ame495_isDir]) return NO;
    if (!ame495_isDir) return YES;
    return ([ame495_fm contentsOfDirectoryAtPath:path error:nil] ?: @[]).count > 0;
}

// 内容门：根内（顶层 / instances/<实例>/ / 实例父形态根 <名>/）存在任一“有数据”
// 的白名单项（ame495_itemHasData 判定）。
static BOOL ame495_rootHasContent(NSString *rootStd, NSFileManager *ame495_fm) {
    NSArray<NSString *> *ame495_items = ame495_whitelistItems();
    for (NSString *ame495_item in ame495_items) {
        if (ame495_itemHasData([rootStd stringByAppendingPathComponent:ame495_item], ame495_fm)) return YES;
    }
    BOOL ame495_parentForm = [rootStd.lastPathComponent caseInsensitiveCompare:@"instances"] == NSOrderedSame;
    NSMutableArray<NSString *> *ame495_bases = [NSMutableArray array];
    if (ame495_parentForm) {
        [ame495_bases addObject:rootStd];
    } else {
        NSString *ame495_inst = [rootStd stringByAppendingPathComponent:@"instances"];
        if ([ame495_fm fileExistsAtPath:ame495_inst]) [ame495_bases addObject:ame495_inst];
    }
    for (NSString *ame495_base in ame495_bases) {
        for (NSString *ame495_name in [ame495_fm contentsOfDirectoryAtPath:ame495_base error:nil] ?: @[]) {
            if ([ame495_name hasPrefix:@"."]) continue;
            for (NSString *ame495_item in ame495_items) {
                if (ame495_itemHasData([[ame495_base stringByAppendingPathComponent:ame495_name]
                    stringByAppendingPathComponent:ame495_item], ame495_fm)) return YES;
            }
        }
    }
    return NO;
}

// 旧数据根形态探测：homeBase/<subPath> 存在且为目录 → standardized 路径；
// 防自噬（等于/含于当前根一律不认领）。
static NSString *ame495_probeRootInHome(NSString *homeBase, NSString *subPath,
                                        NSString *curRootStd, NSFileManager *ame495_fm) {
    if (homeBase.length == 0 || subPath.length == 0) return nil;
    NSString *ame495_root = [homeBase stringByAppendingPathComponent:subPath];
    BOOL ame495_isDir = NO;
    if (![ame495_fm fileExistsAtPath:ame495_root isDirectory:&ame495_isDir] || !ame495_isDir) return nil;
    NSString *ame495_std = [ame495_root stringByResolvingSymlinksInPath];
    if (ame495_std.length == 0) return nil;
    if ([ame495_std isEqualToString:curRootStd]) return nil;
    if ([ame495_std hasPrefix:[curRootStd stringByAppendingString:@"/"]]) return nil;
    if ([curRootStd hasPrefix:[ame495_std stringByAppendingString:@"/"]]) return nil;
    return ame495_std;
}

// ★Task495-C 主入口：枚举兄弟容器 → 逐形态探测（指纹/内容双门）→ 逐根搬移
// → ame495_migrate.done 逐根落账。全程失败只打日志不阻塞启动。
static void ame495_migrateLegacyContainerData(void) {
    const char *ame495_homeC = getenv("POJAV_HOME");
    if (!ame495_homeC || !*ame495_homeC) return;
    NSString *ame495_home = @(ame495_homeC);
    const char *ame495_gdC = getenv("POJAV_GAME_DIR");
    NSString *ame495_curRoot = (ame495_gdC && *ame495_gdC)
        ? @(ame495_gdC)
        : [ame495_home stringByAppendingPathComponent:@"minecraft"];
    NSString *ame495_curRootStd = [ame495_curRoot stringByResolvingSymlinksInPath];
    if (ame495_curRootStd.length == 0) return;
    NSFileManager *ame495_fm = [NSFileManager defaultManager];

    // 自识宿主容器 UUID（POJAV_HOME 首个 Containers/Data/Application 段）；
    // 无法自识（路径形态异常）→ 保守放弃，绝不盲扫
    NSString *ame495_hostUuid = ame495_firstContainerUuid(ame495_home);
    if (ame495_hostUuid.length == 0) {
        NSLog(@"[Task495-C] cannot self-identify host container UUID from POJAV_HOME -- sweep skipped (conservative)");
        return;
    }

    NSString *ame495_appsRoot = @"/private/var/mobile/Containers/Data/Application";
    NSArray<NSString *> *ame495_appDirs = [ame495_fm contentsOfDirectoryAtPath:ame495_appsRoot error:nil];
    if (ame495_appDirs.count == 0) {
        NSLog(@"[Task495-C] sibling container enumeration unavailable (sandboxed?) -- sweep skipped");
        return;
    }

    // 幂等标记（当前数据根/ame495_migrate.done；JSON 每根追加式落账）
    NSString *ame495_markerPath = [ame495_curRootStd stringByAppendingPathComponent:@"ame495_migrate.done"];
    NSMutableDictionary *ame495_marker = nil;
    {
        NSData *ame495_raw = [NSData dataWithContentsOfFile:ame495_markerPath];
        id ame495_json = ame495_raw
            ? [NSJSONSerialization JSONObjectWithData:ame495_raw
                options:NSJSONReadingMutableContainers error:nil] : nil;
        if ([ame495_json isKindOfClass:[NSMutableDictionary class]]) ame495_marker = ame495_json;
        else if ([ame495_json isKindOfClass:[NSDictionary class]]) ame495_marker = [ame495_json mutableCopy];
    }
    if (!ame495_marker) ame495_marker = [NSMutableDictionary dictionary];
    id ame495_ro = ame495_marker[@"roots"];
    NSMutableDictionary *ame495_rootRecords = [ame495_ro isKindOfClass:[NSDictionary class]]
        ? [ame495_ro mutableCopy] : [NSMutableDictionary dictionary];

    NSDateFormatter *ame495_fmt = [[NSDateFormatter alloc] init];
    ame495_fmt.dateFormat = @"yyyyMMdd-HHmmss";
    ame495_fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    NSString *ame495_ts = [ame495_fmt stringFromDate:[NSDate date]];
    NSString *ame495_archiveBase = [[ame495_curRootStd stringByAppendingPathComponent:
        @"ame495_migrated_archive"] stringByAppendingPathComponent:ame495_ts];

    ame495_stats_t ame495_total = {0, 0, 0, 0, 0};
    NSInteger ame495_rootsDone = 0, ame495_rootsSkipped = 0;
    NSMutableDictionary<NSString *, NSNumber *> *ame495_perItemTotal = [NSMutableDictionary dictionary];
    NSInteger ame495_siblingCount = 0;

    for (NSString *ame495_uuid in ame495_appDirs) {
        if (![ame495_uuid isKindOfClass:[NSString class]] || ame495_uuid.length == 0) continue;
        if ([ame495_uuid caseInsensitiveCompare:ame495_hostUuid] == NSOrderedSame) continue; // 当前宿主容器跳过
        ame495_siblingCount++;
        NSString *ame495_container = [ame495_appsRoot stringByAppendingPathComponent:ame495_uuid];

        // home 基座展开：
        //   A. LiveContainer guest 形态 Documents/Data/Application/<guest>/Documents
        //   B. 直连形态 Documents
        NSMutableArray<NSString *> *ame495_homes = [NSMutableArray array];
        NSString *ame495_lcData = [ame495_container stringByAppendingPathComponent:@"Documents/Data/Application"];
        for (NSString *ame495_guest in [ame495_fm contentsOfDirectoryAtPath:ame495_lcData error:nil] ?: @[]) {
            NSString *ame495_h = [[ame495_lcData stringByAppendingPathComponent:ame495_guest]
                stringByAppendingPathComponent:@"Documents"];
            if ([ame495_fm fileExistsAtPath:ame495_h]) [ame495_homes addObject:ame495_h];
        }
        NSString *ame495_directHome = [ame495_container stringByAppendingPathComponent:@"Documents"];
        if ([ame495_fm fileExistsAtPath:ame495_directHome]) [ame495_homes addObject:ame495_directHome];

        for (NSString *ame495_homeBase in ame495_homes) {
            if (!ame495_homeHasFingerprint(ame495_homeBase, ame495_fm)) continue;
            NSArray<NSString *> *ame495_forms = @[
                @"minecraft", @".minecraft", @"instances",
                @"Library/Application Support/minecraft", // 483 代 lasm 旧根
            ];
            for (NSString *ame495_form in ame495_forms) {
                NSString *ame495_oldRoot = ame495_probeRootInHome(ame495_homeBase, ame495_form,
                                                                  ame495_curRootStd, ame495_fm);
                if (!ame495_oldRoot) continue;
                if (!ame495_rootHasContent(ame495_oldRoot, ame495_fm)) continue;
                // 幂等闸门：marker 已记旧根（含同容器多形态去重——.minecraft 符号
                // 链解析后与 minecraft 同 std 键）→ 零开销跳过
                if (ame495_rootRecords[ame495_oldRoot]) {
                    ame495_rootsSkipped++;
                    NSLog(@"[Task495-C] legacy root already migrated (marker) -- skipped: %@", ame495_oldRoot);
                    continue;
                }
                NSLog(@"[Task495-C] legacy root adopted: %@ -> %@ (container %@)",
                      ame495_oldRoot, ame495_curRootStd, ame495_uuid);
                ame495_stats_t ame495_st = {0, 0, 0, 0, 0};
                NSMutableDictionary<NSString *, NSNumber *> *ame495_perItem = [NSMutableDictionary dictionary];
                @try {
                    ame495_migrateRootContent(ame495_oldRoot, ame495_curRootStd, ame495_archiveBase,
                                              ame495_fm, &ame495_st, ame495_perItem);
                } @catch (NSException *ame495_e) {
                    NSLog(@"[Task495-C] legacy root migration exception %@ (%@) -- continuing",
                          ame495_e.name, ame495_e.reason);
                }
                ame495_rootsDone++;
                ame495_total.moved += ame495_st.moved;
                ame495_total.archived += ame495_st.archived;
                ame495_total.skipped += ame495_st.skipped;
                ame495_total.conflicts += ame495_st.conflicts;
                ame495_total.bytes += ame495_st.bytes;
                for (NSString *ame495_k in ame495_perItem) {
                    ame495_perItemTotal[ame495_k] = @([ame495_perItemTotal[ame495_k] integerValue]
                        + [ame495_perItem[ame495_k] integerValue]);
                }
                NSLog(@"[Task495-C] legacy root migrated: src=%@ dst=%@ moved=%ld archived=%ld conflicts=%ld skipped=%ld bytes=%llu",
                      ame495_oldRoot, ame495_curRootStd, (long)ame495_st.moved, (long)ame495_st.archived,
                      (long)ame495_st.conflicts, (long)ame495_st.skipped, ame495_st.bytes);
                if (ame495_st.skipped > 0) {
                    // ★Task493 P1-1「失败永不掩埋」同款纪律：有 skipped 残留（move/copy
                    //   双失败项仍在旧容器）→ 本根不落 marker，下轮按磁盘实况续搬
                    NSLog(@"[Task495-C] legacy root migration incomplete (skipped=%ld) -- marker NOT written, will retry next launch: %@",
                          (long)ame495_st.skipped, ame495_oldRoot);
                } else {
                    // marker 追加（每根落账一次；写失败时下轮按磁盘实况重扫天然幂等——
                    // 已搬空项不再在场，残留项走同一决策树续搬）
                    ame495_rootRecords[ame495_oldRoot] = @{
                        @"container": ame495_uuid,
                        @"at": ame495_ts,
                        @"moved": @(ame495_st.moved),
                        @"archived": @(ame495_st.archived),
                        @"conflicts": @(ame495_st.conflicts),
                        @"skipped": @(ame495_st.skipped),
                        @"bytes": @(ame495_st.bytes),
                    };
                    ame495_marker[@"roots"] = ame495_rootRecords;
                    ame495_marker[@"schema"] = @"prisma.ame495-legacy-data-migration/1";
                    ame495_marker[@"markerFile"] = @"ame495_migrate.done";
                    ame495_marker[@"updated"] = ame495_ts;
                    NSData *ame495_out = [NSJSONSerialization dataWithJSONObject:ame495_marker
                        options:NSJSONWritingPrettyPrinted error:nil];
                    if (ame495_out) [ame495_out writeToFile:ame495_markerPath atomically:YES];
                }
            }
        }
    }

    if (ame495_rootsDone == 0 && ame495_rootsSkipped == 0) {
        NSLog(@"[Task495-C] legacy data migration: no legacy container roots found (siblings=%ld, host=%@)",
              (long)ame495_siblingCount, ame495_hostUuid);
        return;
    }
    if (ame495_rootsSkipped > 0) {
        NSLog(@"[Task495-C] legacy roots skipped by idempotent marker: %ld", (long)ame495_rootsSkipped);
    }
    NSLog(@"[Task495-C] legacy data migration done: roots=%ld mods=%ld saves=%ld config=%ld conflicts=%ld archived=%ld skipped=%ld marker=ame495_migrate.done",
          (long)ame495_rootsDone,
          (long)[ame495_perItemTotal[@"mods"] integerValue],
          (long)[ame495_perItemTotal[@"saves"] integerValue],
          (long)[ame495_perItemTotal[@"config"] integerValue],
          (long)ame495_total.conflicts, (long)ame495_total.archived, (long)ame495_total.skipped);
    NSMutableArray<NSString *> *ame495_detail = [NSMutableArray array];
    for (NSString *ame495_k in ame495_perItemTotal) {
        if ([ame495_k isEqualToString:@"mods"] || [ame495_k isEqualToString:@"saves"]
            || [ame495_k isEqualToString:@"config"]) continue;
        NSInteger ame495_v = [ame495_perItemTotal[ame495_k] integerValue];
        if (ame495_v > 0) [ame495_detail addObject:[NSString stringWithFormat:@"%@=%ld", ame495_k, (long)ame495_v]];
    }
    if (ame495_detail.count > 0) {
        NSLog(@"[Task495-C] other items migrated: %@ (bytes=%llu)",
              [ame495_detail componentsJoinedByString:@" "], ame495_total.bytes);
    }
}

void init_setupMultiDir() {
    NSString *multidir = getPrefObject(@"general.game_directory");
    if (multidir.length == 0) {
        multidir = @"default";
        setPrefObject(@"general.game_directory", multidir);
        NSLog(@"[Pre-init] Game directory was not set. Defaulting to %@ for future use.\n", multidir);
    } else {
        NSLog(@"[Pre-init] Restored game directory preference (%@)\n", multidir);
    }

    const char *home = getenv("POJAV_HOME");
    NSString *lasmPath = [NSString stringWithFormat:@"%s/Library/Application Support/minecraft", home];


    // ★ Task484：单一真实根 = POJAV_HOME/minecraft（无空格、「文件」App 一眼
    //   可见、URI-safe 别名机制整体退役）。instances 永不重建；lasm /
    //   .ame287_forge_root / instances 存量一次性收编。
    NSString *ame484_rootPath = [NSString stringWithFormat:@"%s/minecraft", home];
    [fm createDirectoryAtPath:ame484_rootPath
       withIntermediateDirectories:YES attributes:nil error:nil];
    NSArray *dirsToCreate = @[
        [NSString stringWithFormat:@"%s/.demo", home],
        [NSString stringWithFormat:@"%s/java_runtimes", home],
    ];
    for (NSString *dir in dirsToCreate) {
        [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    }
    @try {
        NSFileManager *ame484_mfm = [NSFileManager defaultManager];
        NSString *ame484_marker = [ame484_rootPath stringByAppendingPathComponent:@".ame484_single_root"];
        NSString *ame484_aliasPath = [NSString stringWithFormat:@"%s/.ame287_forge_root", home];
        NSString *ame484_instPath = [@(home ?: "") stringByAppendingPathComponent:@"instances"];
        NSString *ame484_dotMCPath = [NSString stringWithFormat:@"%s/.minecraft", home];
        NSString *ame484_oldMarker = [@(home ?: "") stringByAppendingPathComponent:@".ame483_single_root"];
        // ★Task493（P1-1 根修）：幂等语义从「sourcesPresent 记状态」升级为「位图
        //   记逐步完成」。旧空 marker 在场 = 旧代码已走完一轮收尾（此时隔离
        //   payload 上提不再重跑——保护 Task484 之后新建的 versions/<vid> 隔离
        //   数据，Task322 行业通例布局）；但 step6 注册表重写照常补跑（旧代码
        //   「失败也照写 marker」的悬空债在位图化后按位清偿）。
        NSMutableDictionary *ame493_steps = ame493_loadSteps(ame484_rootPath);
        BOOL ame493_legacyDone = [ame484_mfm fileExistsAtPath:ame484_marker];
        NSInteger ame484_foldedLasm = 0, ame484_foldedAlias = 0, ame484_foldedInst = 0, ame484_foldedDotMC = 0;
        NSInteger ame484_conflicts = 0, ame484_promoted = 0, ame484_profiles = 0;
        // ① 可见别名链摘除（minecraft 曾为 Task319 别名 → 数据实体在 lasm）
        if (!ame493_stepDone(ame493_steps, @"step1_alias_dissolved")) {
            NSString *ame484_rootLink = [ame484_mfm destinationOfSymbolicLinkAtPath:ame484_rootPath error:nil];
            if (ame484_rootLink.length > 0) {
                [ame484_mfm removeItemAtPath:ame484_rootPath error:nil];
                [ame484_mfm createDirectoryAtPath:ame484_rootPath withIntermediateDirectories:YES attributes:nil error:nil];
                NSLog(@"[Task484] single-root migration: visible alias link dissolved (was -> %@)", ame484_rootLink);
            }
            ame493_setStepDone(ame493_steps, ame484_rootPath, @"step1_alias_dissolved");
        }
        // ② lasm 收编（483 代旧根；符号链接摘链，真实目录 move-if-absent 并入；
        //   ★Task493 位图化：lasm 缺席也置位——「已收编」与「从未有过」等价）
        if (!ame493_stepDone(ame493_steps, @"step2_lasm_folded")) {
            if ([ame484_mfm fileExistsAtPath:lasmPath]) {
                NSDictionary *ame484_lasmAttrs = [ame484_mfm attributesOfItemAtPath:lasmPath error:nil];
                if (ame484_lasmAttrs && [ame484_lasmAttrs fileType] == NSFileTypeSymbolicLink) {
                    [ame484_mfm removeItemAtPath:lasmPath error:nil];
                    NSLog(@"[Task484] single-root migration: lasm alias link removed");
                } else {
                    NSInteger ame493_c = 0;
                    ame484_foldedLasm = ame484_foldMoveIfAbsent(lasmPath, ame484_rootPath, ame484_rootPath, &ame493_c);
                    ame484_conflicts += ame493_c;
                    NSLog(@"[Task484] single-root migration: lasm folded (%ld item(s) moved, %ld conflict(s) archived, no overwrite)", (long)ame484_foldedLasm, (long)ame493_c);
                }
            }
            ame493_setStepDone(ame493_steps, ame484_rootPath, @"step2_lasm_folded");
        }
        // ③ .ame287_forge_root 退役：符号链接摘链；真实目录 move-if-absent 并入
        if (!ame493_stepDone(ame493_steps, @"step4_alias287_folded")) {
            if ([ame484_mfm fileExistsAtPath:ame484_aliasPath]) {
                NSDictionary *ame484_aliasAttrs = [ame484_mfm attributesOfItemAtPath:ame484_aliasPath error:nil];
                if (ame484_aliasAttrs && [ame484_aliasAttrs fileType] == NSFileTypeSymbolicLink) {
                    [ame484_mfm removeItemAtPath:ame484_aliasPath error:nil];
                    NSLog(@"[Task484] single-root migration: forge alias link removed");
                } else {
                    NSInteger ame493_c = 0;
                    ame484_foldedAlias = ame484_foldMoveIfAbsent(ame484_aliasPath, ame484_rootPath, ame484_rootPath, &ame493_c);
                    ame484_conflicts += ame493_c;
                    NSLog(@"[Task484] single-root migration: forge alias dir folded (%ld item(s), %ld conflict(s) archived)", (long)ame484_foldedAlias, (long)ame493_c);
                }
            }
            ame493_setStepDone(ame493_steps, ame484_rootPath, @"step4_alias287_folded");
        }
        // ④ instances 残余收编（≤482 老设备升级链；空壳直删；摘空即删）
        if (!ame493_stepDone(ame493_steps, @"step5_instances_folded")) {
            if ([ame484_mfm fileExistsAtPath:ame484_instPath]) {
                NSInteger ame493_c = 0;
                ame484_foldedInst = ame484_foldMoveIfAbsent(ame484_instPath, ame484_rootPath, ame484_rootPath, &ame493_c);
                ame484_conflicts += ame493_c;
                NSLog(@"[Task484] single-root migration: instances folded (%ld item(s) moved, %ld conflict(s) archived)", (long)ame484_foldedInst, (long)ame493_c);
            }
            ame493_setStepDone(ame493_steps, ame484_rootPath, @"step5_instances_folded");
        }
        // ⑤ .minecraft 真实目录收编（★Task493 P1-3：旧版「绝不覆盖」只保不收，
        //   数据整树搁浅判例；真实目录 move-if-absent 并入单根，摘空才删；
        //   符号链接形态不动——归 init_setupPCLLayout 重指链管辖）
        if (!ame493_stepDone(ame493_steps, @"step5b_dotmc_folded")) {
            NSDictionary *ame484_dotMCAttrs = [ame484_mfm attributesOfItemAtPath:ame484_dotMCPath error:nil];
            if (ame484_dotMCAttrs && [ame484_dotMCAttrs fileType] == NSFileTypeDirectory) {
                NSInteger ame493_c = 0;
                ame484_foldedDotMC = ame484_foldMoveIfAbsent(ame484_dotMCPath, ame484_rootPath, ame484_rootPath, &ame493_c);
                ame484_conflicts += ame493_c;
                NSLog(@"[Task493] single-root migration: .minecraft real dir folded (%ld item(s) moved, %ld conflict(s) archived)", (long)ame484_foldedDotMC, (long)ame493_c);
            }
            ame493_setStepDone(ame493_steps, ame484_rootPath, @"step5b_dotmc_folded");
        }
        // ⑥ 版本隔离形态数据上提（versions/<vid> 内容项 → 根）。★Task493 门控：
        //   仅「旧代码尚未收尾」的设备执行——已收尾设备重跑会把 Task484 之后
        //   新建的 versions/<vid> 隔离数据误上提（旧 sourcesPresent 门控语义保持）。
        if (!ame493_stepDone(ame493_steps, @"step3_payload_promoted")) {
            if (!ame493_legacyDone) {
                ame484_promoted = ame484_promoteIsolationPayload(ame484_rootPath);
                if (ame484_promoted > 0) {
                    NSLog(@"[Task484] single-root migration: isolation payload promoted up (%ld item(s))", (long)ame484_promoted);
                }
            }
            ame493_setStepDone(ame493_steps, ame484_rootPath, @"step3_payload_promoted");
        }
        // ⑦ 注册表历史路径重写（现役 + 一层整合包注册表遍）。★Task493（P1-1）：
        //   以「明确成功」置位——任一注册表硬失败（-1）则 step6 不置位，
        //   下轮启动按位补跑；marker 位图不再掩埋写盘失败。
        if (!ame493_stepDone(ame493_steps, @"step6_registry_rewritten")) {
            BOOL ame493_regOK = YES;
            NSInteger ame493_rc = ame484_rewriteLegacyPrefixInProfiles(
                [ame484_rootPath stringByAppendingPathComponent:@"launcher_profiles.json"],
                ame484_rootPath, lasmPath);
            if (ame493_rc < 0) {
                ame493_regOK = NO;
            } else {
                ame484_profiles += ame493_rc;
            }
            if (ame493_regOK) {
                for (NSString *ame484_pack in [ame484_mfm contentsOfDirectoryAtPath:ame484_rootPath error:nil] ?: @[]) {
                    if ([ame484_pack hasPrefix:@"."]) continue;
                    NSString *ame484_packReg = [[ame484_rootPath stringByAppendingPathComponent:ame484_pack]
                        stringByAppendingPathComponent:@"launcher_profiles.json"];
                    NSInteger ame493_rc2 = ame484_rewriteLegacyPrefixInProfiles(ame484_packReg, ame484_rootPath, lasmPath);
                    if (ame493_rc2 < 0) { ame493_regOK = NO; break; }
                    ame484_profiles += ame493_rc2;
                }
            }
            if (ame493_regOK) {
                ame493_setStepDone(ame493_steps, ame484_rootPath, @"step6_registry_rewritten");
            } else {
                NSLog(@"[Task493] single-root migration: registry rewrite FAILED -- step6 bit NOT set, will retry next launch (P1-1: failure no longer masked)");
            }
        }
        // ⑧ 收尾：七步位齐 → sealed 总位 + 兼容空 marker 落位 + 旧代 marker 清理
        //   （instances_retired-* 归档绝不回流）。位未齐则下轮按位补跑（P1-1）。
        BOOL ame493_allDone = ame493_stepDone(ame493_steps, @"step1_alias_dissolved")
            && ame493_stepDone(ame493_steps, @"step2_lasm_folded")
            && ame493_stepDone(ame493_steps, @"step3_payload_promoted")
            && ame493_stepDone(ame493_steps, @"step4_alias287_folded")
            && ame493_stepDone(ame493_steps, @"step5_instances_folded")
            && ame493_stepDone(ame493_steps, @"step5b_dotmc_folded")
            && ame493_stepDone(ame493_steps, @"step6_registry_rewritten");
        if (ame493_allDone) {
            if (![ame493_steps[@"sealed"] boolValue]) {
                ame493_steps[@"sealed"] = @YES;
                NSData *ame493_seal = [NSJSONSerialization dataWithJSONObject:ame493_steps
                    options:NSJSONWritingPrettyPrinted error:nil];
                if (ame493_seal) [ame493_seal writeToFile:ame493_stepsMarkerPath(ame484_rootPath) atomically:YES];
            }
            if (![ame484_mfm fileExistsAtPath:ame484_marker]) {
                [@"" writeToFile:ame484_marker atomically:YES encoding:NSUTF8StringEncoding error:nil];
                NSLog(@"[Task484] single-root marker written -> %@", ame484_marker);
            }
            [ame484_mfm removeItemAtPath:ame484_oldMarker error:nil];   // 旧代 marker 清理
            NSLog(@"[Task484] single-root migration done: lasm=%ld alias=%ld instances=%ld dotmc=%ld conflicts=%ld promoted=%ld profiles=%ld root=%@",
                  (long)ame484_foldedLasm, (long)ame484_foldedAlias, (long)ame484_foldedInst, (long)ame484_foldedDotMC,
                  (long)ame484_conflicts, (long)ame484_promoted, (long)ame484_profiles, ame484_rootPath);
        } else {
            NSLog(@"[Task493] single-root migration incomplete -- unfinished step bit(s) persist, will resume next launch (P1-1 bitmap root fix)");
        }
    } @catch (NSException *ame484_e) {
        NSLog(@"[Task484] single-root migration exception %@ (%@) -- continuing", ame484_e.name, ame484_e.reason);
    }
    [fm changeCurrentDirectoryPath:ame484_rootPath];
    setenv("POJAV_GAME_DIR", ame484_rootPath.UTF8String, 1);
}

// ★ Task319/320（PCL 风格文件布局）：Plain Craft Launcher 顶层观感 = 启动器本体
//   + <启动器数据目录> + .minecraft/（游戏目录）。iOS 侧映射：
//   · .minecraft → Task226 游戏目录链（随实例切换自动跟随，桌面工具链语义：
//     saves/mods/options.txt/resourcepacks 一眼可见；导出/整合包链本就写
//     .minecraft 前缀，命名对齐后内外一致）；
//   · minecraft → 可见别名（「文件」App 隐藏点前缀目录，Task318 折中保留），
//     重指 .minecraft 形成 minecraft → .minecraft → instances/<现役> 链；
//   · Prisma2/ → 启动器数据目录（Task319 曾定名 PCL，Task320 用户拍板改名
//     Prisma2）：plugins（Task317 插件系统根）+ AI（会话/待办/版本缓存）。
//     providers.json【绝不进 Prisma2/】——Task275 安全纪律（含 apiKey 的文件
//     不落「文件」App 可读层），继续住 Application Support/AI。
//   迁移纪律：真实目录整体 move 幂等（新位置已存在即跳过）；plugins 旧位符号链接退役（Task322：可见层新旧并存根修，不再于旧位建链——断链保护归 ame317_pluginsRootDir 保底自愈）；providers.json 先摘后迁，
//   摘不动则整轮不迁（宁可保旧布局，不让密钥落可读层）；任何失败只打日志
//   不阻塞启动。
void init_setupPCLLayout() {
    NSString *home = @(getenv("POJAV_HOME") ?: "");
    if (home.length == 0) return;
    // ★ Task320（用户拍板「把 pcl 改成 Prisma2」）：启动器数据目录定名 Prisma2/
    //   （Task319 短暂窗口期曾名 PCL/）。
    NSString *prismaDir = [home stringByAppendingPathComponent:@"Prisma2"];
    NSString *legacyAIDir = [home stringByAppendingPathComponent:@"AI"];

    // —— 0) Task319 窗口期设备改名迁移：PCL/ → Prisma2/（真实目录整体 move
    //        幂等；Prisma2 已存在则不动 PCL 留查证——绝不覆盖用户数据）
    NSString *legacyPCL = [home stringByAppendingPathComponent:@"PCL"];
    if (![fm fileExistsAtPath:prismaDir]) {
        NSDictionary *pcAttrs = [fm attributesOfItemAtPath:legacyPCL error:nil];
        if (pcAttrs && [pcAttrs fileType] == NSFileTypeDirectory) {
            NSError *ame320_rErr = nil;
            if ([fm moveItemAtPath:legacyPCL toPath:prismaDir error:&ame320_rErr]) {
                NSLog(@"[Pre-init] Task320: PCL/ renamed to Prisma2/ (Task319 window-device migration)");
            } else {
                NSLog(@"[Pre-init] Task320: PCL->Prisma2 rename failed (%@) -- keeps Task319 layout this launch", ame320_rErr.localizedDescription);
            }
        }
    }
    // ★ Task322：plugins 旧位符号链接退役（"文件页新旧两个元素"并存根修，
    //   装机 12e9ca9 实锤：Task318→319→320 升级链在 Documents 根同时留下旧位
    //   plugins 链接与新 Prisma2/ 目录，用户视角即同页双元素）。链接的防断链
    //   职责已由 ame317_pluginsRootDir 保底自愈承担（AmePluginPermissions 自
    //   建目录），可见层新旧并存弊大于利——旧位符号链接一律移除（悬空/有效
    //   都移）；真实目录/文件绝不触碰（未迁移真实目录由 DataTransferService
    //   Task321 扫描器按代际迁移，attributesOfItemAtPath 不跟随链接天然兼容）。
    {
        NSString *legacyPluginsLink = [home stringByAppendingPathComponent:@"plugins"];
        NSDictionary *lpAttrs = [fm attributesOfItemAtPath:legacyPluginsLink error:nil];
        if (lpAttrs && [lpAttrs fileType] == NSFileTypeSymbolicLink) {
            if ([fm removeItemAtPath:legacyPluginsLink error:nil]) {
                NSLog(@"[Pre-init] Task322: legacy root plugins symlink retired (in-app consumers all on Prisma2/plugins)");
            }
        }
    }

    // —— 1) providers.json 安全前摘（老设备 Task275 迁移未跑完就遇整体搬迁
    //        的竞态堵口）：Documents/AI/providers.json → Application Support/AI/
    NSString *legacyProviders = [legacyAIDir stringByAppendingPathComponent:@"providers.json"];
    if ([fm fileExistsAtPath:legacyProviders]) {
        NSString *asBase = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,
                                                                NSUserDomainMask, YES) firstObject] ?: home;
        NSString *asAI = [asBase stringByAppendingPathComponent:@"AI"];
        [fm createDirectoryAtPath:asAI withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *modern = [asAI stringByAppendingPathComponent:@"providers.json"];
        if (![fm fileExistsAtPath:modern]) {
            NSError *ame319_pErr = nil;
            if ([fm moveItemAtPath:legacyProviders toPath:modern error:&ame319_pErr]) {
                NSLog(@"[Pre-init] Task319: providers.json routed to Application Support before Prisma2 migration (Task275 hardening kept)");
            } else {
                NSLog(@"[Pre-init] Task319: providers.json move failed (%@) -- AI dir NOT migrated this launch (apiKey never lands in file-sharing-visible Prisma2/)", ame319_pErr.localizedDescription);
                return; // 密钥文件未摘出：宁可整轮不迁
            }
        } else {
            [fm removeItemAtPath:legacyProviders error:nil]; // 外露副本清除（Task275 同语义）
        }
    }

    // —— 2) Prisma2/ 建目录
    [fm createDirectoryAtPath:prismaDir withIntermediateDirectories:YES attributes:nil error:nil];

    // —— 3) plugins → Prisma2/plugins（真实目录整体 move；★ Task322 旧位不再留符号链接——可见层新旧并存根修，断链保护归 ame317_pluginsRootDir）
    NSString *legacyPlugins = [home stringByAppendingPathComponent:@"plugins"];
    NSString *prismaPlugins = [prismaDir stringByAppendingPathComponent:@"plugins"];
    if (![fm fileExistsAtPath:prismaPlugins]) {
        NSDictionary *pAttrs = [fm attributesOfItemAtPath:legacyPlugins error:nil];
        if (pAttrs && [pAttrs fileType] == NSFileTypeDirectory) {
            NSError *ame319_plErr = nil;
            if ([fm moveItemAtPath:legacyPlugins toPath:prismaPlugins error:&ame319_plErr]) {
                NSLog(@"[Pre-init] Task319: plugins/ migrated into Prisma2/plugins (legacy symlink retired per Task322)");
            } else {
                NSLog(@"[Pre-init] Task319: plugins migration failed (%@) -- keeps legacy layout this launch", ame319_plErr.localizedDescription);
            }
        }
    } else {
        // ★ Task344：旧位真实目录增量收编（zip 导入曾在旧位重建 plugins/
        //   真实目录=文件页新旧并存回潮+引擎永不可读的死数据）。现役根已
        //   存在时按 id 合流：现役根没有的同 id 整体移入（装载期 Task344
        //   自愈判定去留），已有的同 id 保留现役版；收编后旧位连根清除。
        NSDictionary *lpAttrs = [fm attributesOfItemAtPath:legacyPlugins error:nil];
        if (lpAttrs && [lpAttrs fileType] == NSFileTypeDirectory) {
            NSInteger ame344_adopted = 0, ame344_keptCurrent = 0;
            for (NSString *ame344_pid in [fm contentsOfDirectoryAtPath:legacyPlugins error:nil]) {
                if ([ame344_pid hasPrefix:@"."]) continue;
                NSString *ame344_src = [legacyPlugins stringByAppendingPathComponent:ame344_pid];
                NSString *ame344_dst = [prismaPlugins stringByAppendingPathComponent:ame344_pid];
                BOOL ame344_srcDir = NO;
                if (![fm fileExistsAtPath:ame344_src isDirectory:&ame344_srcDir] || !ame344_srcDir) continue;
                if ([fm fileExistsAtPath:ame344_dst]) { ame344_keptCurrent++; continue; } // 现役版优先
                if ([fm moveItemAtPath:ame344_src toPath:ame344_dst error:nil]) ame344_adopted++;
            }
            // 旧位的 state.json（一代授权账本）不搬：授权以现役根账本 +
            // Task344 装载期自愈映射为准。
            NSError *ame344_rmErr = nil;
            if ([fm removeItemAtPath:legacyPlugins error:&ame344_rmErr]) {
                NSLog(@"[Pre-init] Task344: stray legacy plugins/ root adopted (moved=%ld keptCurrent=%ld, root removed)",
                      (long)ame344_adopted, (long)ame344_keptCurrent);
            } else if (ame344_adopted > 0 || ame344_keptCurrent > 0) {
                NSLog(@"[Pre-init] Task344: stray legacy plugins/ root partially adopted (moved=%ld keptCurrent=%ld, remove failed: %@)",
                      (long)ame344_adopted, (long)ame344_keptCurrent, ame344_rmErr.localizedDescription);
            }
        }
    }

    // —— 4) AI → Prisma2/AI（真实目录整体 move；App 内路径已全量切 Prisma2/AI，旧位不留链接）
    NSString *prismaAI = [prismaDir stringByAppendingPathComponent:@"AI"];
    if (![fm fileExistsAtPath:prismaAI]) {
        NSDictionary *aAttrs = [fm attributesOfItemAtPath:legacyAIDir error:nil];
        if (aAttrs && [aAttrs fileType] == NSFileTypeDirectory) {
            NSError *ame319_aiErr = nil;
            if ([fm moveItemAtPath:legacyAIDir toPath:prismaAI error:&ame319_aiErr]) {
                NSLog(@"[Pre-init] Task319: AI/ migrated into Prisma2/AI (sessions/todos/version cache)");
            } else {
                NSLog(@"[Pre-init] Task319: AI migration failed (%@) -- keeps legacy layout this launch", ame319_aiErr.localizedDescription);
            }
        }
    } else {
        // ★ Task321（旧版升级自动迁移·收尾加固）：Prisma2/AI 已在且旧位 AI/ 仍为
        //   真实目录（升级中断后重装 / 兄弟迁移先落旧位 / 新旧交替使用）→ 文件级
        //   新者为准合并：目标缺失直接 move；双方俱在时 mtime 新者胜（绝不把新
        //   会话回滚成旧会话）。providers.json 永不并入 Prisma2/AI（Task275：
        //   路由 Application Support/AI 或清除外露副本）。合并后旧位能删则删，
        //   非空留待下轮重试（move 幂等，任何失败只打日志不阻塞启动）。
        NSDictionary *ame321_aAttrs = [fm attributesOfItemAtPath:legacyAIDir error:nil];
        if (ame321_aAttrs && [ame321_aAttrs fileType] == NSFileTypeDirectory) {
            [fm createDirectoryAtPath:prismaAI withIntermediateDirectories:YES attributes:nil error:nil];
            NSString *ame321_asBase = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,
                                                                          NSUserDomainMask, YES) firstObject] ?: home;
            NSString *ame321_asProviders = [[ame321_asBase stringByAppendingPathComponent:@"AI"]
                                            stringByAppendingPathComponent:@"providers.json"];
            NSMutableArray<NSString *> *ame321_rels = [NSMutableArray array];
            {
                NSDirectoryEnumerator *ame321_snap = [fm enumeratorAtPath:legacyAIDir];
                NSString *ame321_rel;
                while ((ame321_rel = [ame321_snap nextObject])) [ame321_rels addObject:ame321_rel];
            }
            NSInteger ame321_merged = 0;
            for (NSString *ame321_rel in ame321_rels) {
                NSString *ame321_src = [legacyAIDir stringByAppendingPathComponent:ame321_rel];
                NSDictionary *ame321_sAttrs = [fm attributesOfItemAtPath:ame321_src error:nil];
                if (!ame321_sAttrs || [ame321_sAttrs fileType] == NSFileTypeDirectory) continue;
                if ([ame321_rel isEqualToString:@"providers.json"]) { // Task275 特护：密钥永不落可读层
                    if (![fm fileExistsAtPath:ame321_asProviders]) {
                        [fm createDirectoryAtPath:ame321_asProviders.stringByDeletingLastPathComponent
                           withIntermediateDirectories:YES attributes:nil error:nil];
                        if ([fm moveItemAtPath:ame321_src toPath:ame321_asProviders error:nil]) {
                            NSLog(@"[Pre-init] Task321: legacy AI/providers.json routed to Application Support (Task275 kept)");
                        }
                    } else {
                        [fm removeItemAtPath:ame321_src error:nil]; // 外露副本清除
                    }
                    continue;
                }
                NSString *ame321_dst = [prismaAI stringByAppendingPathComponent:ame321_rel];
                NSDictionary *ame321_dAttrs = [fm attributesOfItemAtPath:ame321_dst error:nil];
                // mtime 取值走 NSFileModificationDate 下标（NSDictionary 点语法属性族
                //   在 main.m 编译单元不可见——CI r1 实锤，勿改回点语法）
                NSDate *ame321_sM = ame321_sAttrs[NSFileModificationDate];
                NSDate *ame321_dM = ame321_dAttrs[NSFileModificationDate];
                BOOL ame321_take = (ame321_dAttrs == nil) || !ame321_dM ||
                    !ame321_sM || [ame321_sM compare:ame321_dM] == NSOrderedDescending;
                if (!ame321_take) continue;
                [fm createDirectoryAtPath:ame321_dst.stringByDeletingLastPathComponent
                   withIntermediateDirectories:YES attributes:nil error:nil];
                if (ame321_dAttrs) [fm removeItemAtPath:ame321_dst error:nil];
                if ([fm moveItemAtPath:ame321_src toPath:ame321_dst error:nil]) ame321_merged++;
            }
            NSLog(@"[Pre-init] Task321: legacy AI/ merged into Prisma2/AI newer-wins (%ld files)", (long)ame321_merged);
            [fm removeItemAtPath:legacyAIDir error:nil]; // 空则删；非空留待下轮（幂等重试）
        }
    }

    // —— 5/6) ★Task484：单根落位后顶层布局收敛 —— minecraft = 单一真实根
    //   （「文件」App 一眼可见，绝不再做别名手术）；.minecraft 保留为指向
    //    minecraft 的唯一别名（桌面工具链硬编码 .minecraft 的兼容兜底）。
    //    旧「minecraft 别名 → .minecraft → 游戏目录链」三级链整体退役。
    NSString *ame484_rootLinkPath = [NSString stringWithFormat:@"%s/minecraft",
                                     getenv("POJAV_HOME") ?: ""];
    if (![fm fileExistsAtPath:ame484_rootLinkPath]) {
        [fm createDirectoryAtPath:ame484_rootLinkPath withIntermediateDirectories:YES attributes:nil error:nil];
    } else if ([fm destinationOfSymbolicLinkAtPath:ame484_rootLinkPath error:nil].length > 0) {
        // 兜底：Task484 迁移未及的符号链接形态（理论上 setupMultiDir 已摘）
        [fm removeItemAtPath:ame484_rootLinkPath error:nil];
        [fm createDirectoryAtPath:ame484_rootLinkPath withIntermediateDirectories:YES attributes:nil error:nil];
        NSLog(@"[Pre-init] Task484: minecraft symlink residue dissolved -> real dir");
    }
    NSString *dotMC = [home stringByAppendingPathComponent:@".minecraft"];
    NSDictionary *dAttrs = [fm attributesOfItemAtPath:dotMC error:nil];
    if (dAttrs) {
        if ([dAttrs fileType] == NSFileTypeSymbolicLink) {
            NSString *cur = [fm destinationOfSymbolicLinkAtPath:dotMC error:nil] ?: @"";
            NSString *resolvedCur = cur.length
                ? [[dotMC.stringByDeletingLastPathComponent stringByAppendingPathComponent:cur]
                   stringByResolvingSymlinksInPath] : @"";
            if (![resolvedCur isEqualToString:[ame484_rootLinkPath stringByResolvingSymlinksInPath]]) {
                [fm removeItemAtPath:dotMC error:nil];
                [fm createSymbolicLinkAtPath:dotMC withDestinationPath:@"minecraft" error:nil];
                NSLog(@"[Pre-init] Task484: .minecraft alias re-pointed to single real root minecraft/");
            }
        }
        // 真实目录/文件：绝不覆盖用户数据
    } else {
        [fm createSymbolicLinkAtPath:dotMC withDestinationPath:@"minecraft" error:nil];
        NSLog(@"[Pre-init] Task484: .minecraft created -> single real root minecraft/ (desktop tools semantics)");
    }
}

// ★ Task322（文件同步④·game 层退役）：FCL/HMCL/PCL 行业通例 = 版本隔离数据
//   直接住 versions/<id>/（与 jar/json 同层——用户对照 FCL 树实锤：saves/
//   config/logs/options.txt 与 26.3.jar 并排）。Task224 曾引入 versions/<id>/
//   game 分居层（动机"重校验/清理可伤存档"），逐流复核为理论性威胁：清理
//   按文件前缀只扫日志类（Cleanup ame255_mcLogPaths）；残根"清理并重装"与
//   版本删除（Task255）本就连坐整个 versions/<id>/（含 game/）——分居层从未
//   真正挡住破坏面，反而让存档比 FCL 深一层（"文件的地方不和其他启动器同步"
//   的最后一处结构差）。本函数把存量 game/ 内容一次性上提（幂等：目标存在
//   即跳过绝不覆盖；game/ 空则删、非空留待下轮重试）。profile 重指由
//   ModService ame271 自愈链（SceneDelegate 启动段）同轮完成。
void init_flattenIsolatedGameDirs() {
    const char *ame322_env = getenv("POJAV_GAME_DIR");
    if (!ame322_env || !*ame322_env) return;
    NSString *gameRoot = @(ame322_env);
    NSString *versionsDir = [gameRoot stringByAppendingPathComponent:@"versions"];
    NSArray *vdirs = [fm contentsOfDirectoryAtPath:versionsDir error:nil];
    if (vdirs.count == 0) return;
    NSInteger ame322_total = 0;
    for (NSString *vd in vdirs) {
        NSString *vpath = [versionsDir stringByAppendingPathComponent:vd];
        NSDictionary *vAttrs = [fm attributesOfItemAtPath:vpath error:nil];
        if (!vAttrs || [vAttrs fileType] != NSFileTypeDirectory) continue;
        NSString *gameSub = [vpath stringByAppendingPathComponent:@"game"];
        NSDictionary *gAttrs = [fm attributesOfItemAtPath:gameSub error:nil];
        if (!gAttrs || [gAttrs fileType] != NSFileTypeDirectory) continue;
        NSInteger ame322_moved = 0;
        for (NSString *entry in [fm contentsOfDirectoryAtPath:gameSub error:nil]) {
            NSString *src = [gameSub stringByAppendingPathComponent:entry];
            NSString *dst = [vpath stringByAppendingPathComponent:entry];
            if ([fm fileExistsAtPath:dst]) continue;   // 绝不覆盖
            if ([fm moveItemAtPath:src toPath:dst error:nil]) ame322_moved++;
        }
        ame322_total += ame322_moved;
        NSArray *left = [fm contentsOfDirectoryAtPath:gameSub error:nil];
        if (left.count == 0) {
            [fm removeItemAtPath:gameSub error:nil];
            NSLog(@"[Pre-init] Task322: versions/%@/game flattened (%ld items up, empty subdir removed)", vd, (long)ame322_moved);
        } else {
            NSLog(@"[Pre-init] Task322: versions/%@/game partial flatten (%ld items up, %lu occupied targets left)", vd, (long)ame322_moved, (unsigned long)left.count);
        }
    }
    if (ame322_total > 0) {
        NSLog(@"[Pre-init] Task322: game-subdir flatten done (%ld items up to versions/<id>, FCL/HMCL/PCL parity)", (long)ame322_total);
    }
}

// ★ Task321（旧版升级自动迁移）：Prisma1（≤6.5.5）原地升级识别 + 快照落档。
//   前提：两代包名一致（com.prisma-devs.prisma2）→ 原地升级 = iOS 容器保留，
//   用户数据天然传承；真正需要"迁移"的是布局代差，由紧随其后的
//   init_setupMultiDir（内含 Task316 共享核心去重/实例扁平化）与
//   init_setupPCLLayout（AI 归位 Prisma2/AI、providers.json 前摘、
//   .minecraft/minecraft 三件套）自动完成。本函数职责只有三件：
//   ① 结构指纹认定一代形态：无 Prisma2/、无 ame316_filelayout.done、
//      无本快照，且有 accounts/ 或 instances/（二者在一代装机上必居其一；
//      全新安装时二者都要到 init 链后半段才创建 → 天然不误报）；
//   ② 快照落档 POJAV_HOME/.ame321_upgrade_record.plist（来源形态/当前版本/
//      盘点计数/时间戳）——支持排查的取证锚点，幂等（已存在即跳过）；
//   ③ NSLog 横幅，latestlog 可查证升级链已挂挡。
//   纪律：本函数【只读 + 落档】，不动任何用户数据（动数据的是后续两链）。
//   快照在 zip 导出与兄弟迁移的排除清单里（本侧状态，永不随数据搬运）。
void init_migrateLegacyUpgrade() {
    NSString *home = @(getenv("POJAV_HOME") ?: "");
    if (home.length == 0) return;
    NSString *ame321_prisma2 = [home stringByAppendingPathComponent:@"Prisma2"];
    NSString *ame321_marker316 = [home stringByAppendingPathComponent:@"ame316_filelayout.done"];
    NSString *ame321_record = [home stringByAppendingPathComponent:@".ame321_upgrade_record.plist"];
    // 幂等闸门：任一二代痕迹存在 → 布局已收编或已落档，零开销返回
    if ([fm fileExistsAtPath:ame321_prisma2] ||
        [fm fileExistsAtPath:ame321_marker316] ||
        [fm fileExistsAtPath:ame321_record]) return;

    // 一代形态认定：accounts/ 或 instances/ 任一存在（全新安装二者皆未创建）
    NSString *ame321_accDir = [home stringByAppendingPathComponent:@"accounts"];
    NSString *ame321_instDir = [home stringByAppendingPathComponent:@"instances"];
    BOOL ame321_hasAcc = [fm fileExistsAtPath:ame321_accDir];
    BOOL ame321_hasInst = [fm fileExistsAtPath:ame321_instDir];
    if (!ame321_hasAcc && !ame321_hasInst) return; // 全新空容器，不写记录

    // 盘点（只 stat 顶层，启动路径零深遍历）
    NSUInteger ame321_nInst = 0, ame321_nAcc = 0, ame321_nAI = 0;
    if (ame321_hasInst) {
        ame321_nInst = [[fm contentsOfDirectoryAtPath:ame321_instDir error:nil]
            filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"NOT self LIKE '.%'"]].count;
    }
    if (ame321_hasAcc) {
        ame321_nAcc = [[fm contentsOfDirectoryAtPath:ame321_accDir error:nil]
            filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"NOT self LIKE '.%'"]].count;
    }
    NSString *ame321_legacyAI = [home stringByAppendingPathComponent:@"AI"];
    NSDictionary *ame321_aiAttrs = [fm attributesOfItemAtPath:ame321_legacyAI error:nil];
    if (ame321_aiAttrs && [ame321_aiAttrs fileType] == NSFileTypeDirectory) {
        ame321_nAI = [[fm contentsOfDirectoryAtPath:ame321_legacyAI error:nil]
            filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"NOT self LIKE '.%'"]].count;
    }

    NSDictionary *ame321_snap = @{
        @"kind": @"prisma1-legacy", // 一代形态（≤6.5.5 结构指纹；具体小版本号旧版未落盘，不可考）
        @"appVersion": ([NSBundle mainBundle].infoDictionary[@"CFBundleShortVersionString"] ?: @"?"),
        @"detectedAt": [NSDate date],
        @"instances": @(ame321_nInst),
        @"accounts": @(ame321_nAcc),
        @"aiFiles": @(ame321_nAI),
    };
    if ([ame321_snap writeToFile:ame321_record atomically:YES]) {
        NSLog(@"[Pre-init] Task321: legacy Prisma1 (<=6.5.5 layout) upgrade detected -- adoption chain engaged "
              "(instances=%lu accounts=%lu aiFiles=%lu, snapshot=.ame321_upgrade_record.plist)",
              (unsigned long)ame321_nInst, (unsigned long)ame321_nAcc, (unsigned long)ame321_nAI);
    } else {
        // 落档失败只打日志：数据收编不受影响（后续两链照跑），下轮再补档
        NSLog(@"[Pre-init] Task321: legacy upgrade snapshot write FAILED -- adoption chain still engaged");
    }
}

void init_setupResolvConf() {
    // Write known DNS servers to the config
    NSString *path = [NSString stringWithFormat:@"%s/resolv.conf", getenv("POJAV_HOME")];
    if (![fm fileExistsAtPath:path]) {
        [@"nameserver 8.8.8.8\n"
         @"nameserver 8.8.4.4"
        writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
}

void init_setupHomeDirectory() {
    setenv("HOME", [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask]
        .lastObject.path.stringByDeletingLastPathComponent.UTF8String, 1);
    NSString *homeDir;
    NSError *homeError;
    
    BOOL isNotSandboxed = [@(getenv("HOME")).lastPathComponent isEqualToString:NSUserName()];
    homeDir = [NSString stringWithFormat:@"%s/Documents%@", getenv("HOME"),
        isNotSandboxed ? @"/AngelAuraAmethyst":@""];

    if (![fm fileExistsAtPath:homeDir] ) {
        [fm createDirectoryAtPath:homeDir withIntermediateDirectories:NO attributes:nil error:&homeError];
    }
    
    if(homeError != nil) {
        // TODO: Persistent storage
        homeError = nil;
        homeDir = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).lastObject;
        [fm createDirectoryAtPath:homeDir withIntermediateDirectories:YES attributes:nil error:&homeError];
    }
    
    setenv("POJAV_HOME", realpath(homeDir.UTF8String, NULL), 1);
}

int main(int argc, char *argv[]) {
    // ★ Task301：内置 JIT 自重拉起子进程分支（第三轨）。必须在【一切】初始化
    // 之前分支——含 shaderc 沙箱分支。装机 2c6458a latestlog 实锤：LC guest 内
    // posix_spawn appex 内嵌二进制被 AMFI 拒（errno=2），而主二进制自身 exec
    // 必合法（它正在跑）。协调器 posix_spawn 本体 + env PRISMA_JIT_HELPER_CHILD=1
    // + PRISMA_JIT_COORDINATOR_DYLIB；此处 dlopen 协调器 dylib，调
    // @_cdecl("prisma_jit_direct_main") 入口（StikJIT.enableJIT 全链：RSD 探测
    // → DDI 下载/挂载 → debugserver vAttach 父 PID → universal 脚本协议），
    // 返回码即进程退出码。dlopen/dlsym 失败也必须原子写回 RESULT_FILE（协调器
    // 轮询以文件存在+内容为准），否则宿主只能等 600s 超时。
    if (getenv("PRISMA_JIT_HELPER_CHILD") != NULL) {
        const char *ame301_dylibPath = getenv("PRISMA_JIT_COORDINATOR_DYLIB");
        const char *ame301_resultPath = getenv("PRISMA_JIT_RESULT_FILE");
        const char *ame301_failMsg = NULL;
        void *ame301_h = NULL;
        int ame301_rc = 3;
        if (ame301_dylibPath == NULL) {
            ame301_failMsg = "PRISMA_JIT_COORDINATOR_DYLIB missing in child env";
        } else {
            ame301_h = dlopen(ame301_dylibPath, RTLD_NOW | RTLD_LOCAL);
            if (ame301_h == NULL) {
                NSLog(@"[JIT] Task301 child dlopen(%s) failed: %s", ame301_dylibPath, dlerror());
                ame301_failMsg = "coordinator dylib dlopen failed in self-relaunch child";
            }
        }
        if (ame301_h != NULL) {
            typedef int (*ame301_entry_t)(void);
            ame301_entry_t ame301_entry = (ame301_entry_t)dlsym(ame301_h, "prisma_jit_direct_main");
            if (ame301_entry != NULL) {
                ame301_rc = ame301_entry();
                _exit(ame301_rc);
            }
            NSLog(@"[JIT] Task301 child dlsym(prisma_jit_direct_main) failed: %s", dlerror());
            ame301_failMsg = "prisma_jit_direct_main symbol missing in coordinator dylib";
        }
        if (ame301_resultPath != NULL && ame301_failMsg != NULL) {
            NSString *payload = [NSString stringWithFormat:@"0\t[self-relaunch] %s", ame301_failMsg];
            [payload writeToFile:@(ame301_resultPath) atomically:YES encoding:NSUTF8StringEncoding error:nil];
        }
        _exit(3);
    }

    // Task 42：shaderc 编译沙箱 helper 子进程分支。必须在【一切】launcher/JVM/
    // hook 初始化之前分支（pJLI_Launch、ptrace JIT 分支都在其后）。父进程的
    // shaderc shim 通过 posix_spawn 以 AME_SHADERC_SANDBOX=1 + AME_SB_FD=3
    // 拉起本进程；此路径只有 dlopen(libshaderc_impl) + 32MB 栈编译循环，
    // 不触碰 UIKit/JavaLauncher/偏好设置。EOF（父退出）即干净返回。
    if (getenv("AME_SHADERC_SANDBOX") != NULL) {
        extern int ame_shaderc_sandbox_child_main(void);
        return ame_shaderc_sandbox_child_main();
    }

    if (pJLI_Launch) {
        return pJLI_Launch(argc, (const char **)argv,
                   0, NULL, // sizeof(const_jargs) / sizeof(char *), const_jargs,
                   0, NULL, // sizeof(const_appclasspath) / sizeof(char *), const_appclasspath,
                   "1.8.0-internal",
                   "1.8",

                   "java", "openjdk",
                   /* (const_jargs != NULL) ? JNI_TRUE : */ JNI_FALSE,
                   JNI_TRUE, JNI_FALSE, JNI_TRUE);
    }

    if (!isJITEnabled(true) && argc == 2) {
        NSLog(@"calling ptrace(PT_TRACE_ME)");
        // Child process can call to PT_TRACE_ME
        // then both parent and child processes get CS_DEBUGGED
        int ret = ptrace(PT_TRACE_ME, 0, 0, 0);
        return ret;
    }

    setenv("BUNDLE_PATH", dirname(argv[0]), 1);
    isJailbroken = init_checkForJailbreak();
    init_setupHomeDirectory();
    init_redirectStdio();
    // Task 43：在此 fork shaderc 编译服务器（不 exec）。位置选择的三个理由：
    //   1) stderr 已接 latestlog 管道——子进程取证（sb_clog raw write）直接
    //      经管道落 latestlog.txt（父进程的日志读取线程活着，跨进程收走）；
    //   2) 进程此刻只有主线程 + 日志读取线程（read() 阻塞中，不持 malloc/
    //      stdio/dyld 锁）——子进程可安全 dlopen impl + malloc；
    //   3) JVM/JIT/hook/ANGLE 均未诞生——进程内堆踩踏的“外部写入者”在子
    //      进程地址空间里从未运行，编译环境天然纯净。
    // 失败（沙盒禁 fork 等）只打日志，launcher 照常继续（shim 自动降级）。
    ame_sb_fork_server_early();
    init_logDeviceAndVer(argv[0]);

    loadPreferences(NO);
    init_hookFunctions();
    init_hookUIKitConstructor();

    // ★Task503：匿名信息收集一次性 bootstrap（loadPreferences 之后 = 偏好就绪；
    //   内部异步 utility 队列：崩溃回填 ≤3 份/轮 → 会话 ping → 离线队列重发，
    //   全 @try 吞咽永不阻塞启动链；用户关闭态 = 停发 + 队列清空）。
    [AmeTelemetry ame503_bootstrap];

    debugLogEnabled = getPrefBool(@"general.debug_logging");
    NSLog(@"[Debugging] Debug log enabled: %@", debugLogEnabled ? @"YES" : @"NO");

    // ★Task452（「打开即闪退」判读轮）：启动器自身 JavaScriptCore 解释器钉死。
    //   临床：装机（iPadOS 27.0.1，议题#3 三轮装机定罪的 JIT26 通道劣化态——
    //   RX 授予落调试器别名池空壳）反馈打开即闪退，latestlog 止于壳构建尾
    //   （[Ame417]）且无异常块（stderr 无缓冲 + Task171 证据链口径）= 硬信号
    //   级死亡。Task451 预检只护游戏发射路径（JavaLauncher 授予前预检），
    //   而启动器进程自身的 JSC（插件引擎 AmePluginBridge/JSExport）与 JVM
    //   同享 enabler 的可执行映射通道：插件 JS 在壳构建/主页生命周期事件
    //   爆发期被 Baseline/DFG/FTL JIT 编译，JIT'd 函数落空壳 RX = 首取指
    //   SIGBUS——无 ObjC 异常（NSSetUncaughtExceptionHandler 不进信号）、
    //   ame273 报告缺席、日志静默冻结，与装机临床逐项吻合。摘除面 =
    //   JSC_useJIT 环境族钉 LLInt 解释器（JSC Options 首个 VM 诞生时读环境，
    //   本点远早于任何 JSContext；插件 JS 均为 UI 胶水脚本，解释器开销可
    //   忽略，零功能变化）。逃生阀 debug.plugin_jit_allow（默认关 = 钉死；
    //   ON = 恢复历史 JIT 行为，仅诊断对照用）。
    if (!getPrefBool(@"debug.plugin_jit_allow")) {
        setenv("JSC_useJIT", "0", 1);
        setenv("JSC_useBaselineJIT", "0", 1);
        setenv("JSC_useDFGJIT", "0", 1);
        setenv("JSC_useFTLJIT", "0", 1);
        NSLog(@"[Task452] open: JSC interpreter pinned (JIT26 hollow-RX exposure removed for launcher process; escape valve debug.plugin_jit_allow=OFF)");
    } else {
        NSLog(@"[Task452] open: JSC pinning skipped (debug.plugin_jit_allow=ON -- legacy JIT behavior restored)");
    }

    init_setupResolvConf();
    // ★ Task321（旧版升级自动迁移）：一代 Prisma1（≤6.5.5）原地升级识别 + 快照落档。
    //   必须先于 init_setupMultiDir/init_setupPCLLayout——二代痕迹（Prisma2/、
    //   ame316 marker）落位后指纹即失效。函数本体只读+落档，数据收编由后续两链
    //   完成（装机锚点：latestlog 搜 "Task321: legacy Prisma1"）。
    init_migrateLegacyUpgrade();
    init_setupMultiDir();
    init_setupPCLLayout(); // Task319/320：PCL 风格顶层布局（.minecraft + Prisma2/ 数据目录）+ 数据迁移（Task321 扩：AI 新者为准合并）
    // ★Task495-C（P1 旧容器实例数据物理迁移）：Task494 只收敛了“路径指针”，旧
    //   LiveContainer 容器尸体里的用户数据（mods/saves/config/...）从未搬走——
    //   FML Mod List 只剩 Minecraft+NeoForge 本体的报障根因（mclo.gs/htus71C）。
    //   此处启动早期一次性 sweep：枚举兄弟容器 → 指纹/内容双门 → 白名单
    //   deep-merge 进当前单根（不覆盖，冲突归档 ame495_migrated_archive/<ts>/），
    //   幂等标记 ame495_migrate.done。必须晚于 init_setupMultiDir（Task484 单根
    //   落位 + POJAV_GAME_DIR 发布）与 init_setupPCLLayout（PCL 布局收敛），
    //   早于 PLProfiles updateCurrent / ame353 校验链（搬迁后的 mods 对 UI 与
    //   FML 扫描同帧可见）。
    ame495_migrateLegacyContainerData();
    init_flattenIsolatedGameDirs(); // Task322④：存量 versions/<id>/game 上提（FCL/HMCL/PCL 混居通例，profile 重指归 ame271）
    toggleIsolatedPref(NO);
    // Task 167：MobileGlues DSA 黑屏反向迁移的【常跑】调用点。原挂载点
    // application:configurationForConnectingSceneSession: 只在新建场景会话时
    // 触发（既有会话设备永不再调——60+ 份历史上传日志零出现该回调内日志，
    // Task166 迁移因此在装机设备上从未执行，DSA 存量 1 压制新默认，
    // GLES/4.0 黑屏修复失效）。本点位于 toggleIsolatedPref 之后（读到的是
    // 生效存储）、任何偏好消费者（JavaLauncher/设置页）之前；哨兵保证
    // 幂等，与 AppDelegate 的保留调用点互为冗余。装机锚点：
    // "[Preferences] Task167 MG DSA black-screen migration ran (stored=1, flipped=1)"。
    ame130_migrateMgPerfDefaults();
    // Task211：CF 源迁 Modrinth + 垃圾 Key 清理（同位置的幂等一次性迁移；
    // 装机锚点 "[Preferences] Task211: ..."，详见 LauncherPreferences.h）
    ame211_migrateCfSourceToModrinth();
    // Task212：holy gl4es 退役——存量渲染器值迁移到 ZL2 经典版（须在
    // updateCurrent 之前，profile 解析拿到的即迁移后的值）。
    ame212_migrateHolyGl4es();
    [PLProfiles updateCurrent];
    init_setupAccounts();
    init_setupCustomControls();
    init_exportJIT26Script();

    // If sandbox is disabled, W^X JIT can be enabled by Amethyst itself
    if (!isJITEnabled(true) && getEntitlementValue(@"com.apple.private.security.no-sandbox")) {
        NSLog(@"[Pre-init] no-sandbox: YES, trying to enable JIT");
        int pid;
        int ret = posix_spawnp(&pid, argv[0], NULL, NULL, (char *[]){argv[0], "", NULL}, environ);
        if (ret == 0) {
            // Cleanup child process
            waitpid(pid, NULL, WUNTRACED);
            ptrace(PT_DETACH, pid, NULL, 0);
            kill(pid, SIGTERM);
            wait(NULL);

            if (isJITEnabled(true)) {
                NSLog(@"[Pre-init] JIT has been enabled with PT_TRACE_ME");
            } else {
                NSLog(@"[Pre-init] Failed to enable JIT: unknown reason");
            }
        } else {
            NSLog(@"[Pre-init] Failed to enable JIT: posix_spawn() failed errno %d", errno);
        }
    }

    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
