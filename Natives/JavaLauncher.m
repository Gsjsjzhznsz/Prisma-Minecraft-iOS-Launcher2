#include <dirent.h>
#include <dlfcn.h>
#include <errno.h>
#include <libgen.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/sysctl.h>   // ★Task429（§11.3）：JIT 豁免检测 —— sysctl KERN_PROC + CS_DEBUGGED 位
#include <time.h>   // ★Task428：selfexit marker 的 ts（time(NULL)）
#include <unistd.h>
#include <mach/mach.h>
#include "utils.h"
#include "ZinkConfig.h"

// god knows why Copilot was trying to add this.
#import "authenticator/BaseAuthenticator.h"
#import "ZL2GamePath.h" // ★Task473: ZL2 版本隔离系统单入口
#import "authenticator/ThirdPartyAuthenticator.h"
#import "NMToast.h"
#import "AmeTelemetry.h"   // ★Task511：preflight 判决出站（后端可见性缺口根修）
#import "CrashAnalyzer.h"   // Task218：崩溃识别引擎（hs_err 分型/渲染器归因）
// 鬼知道为什么copilot要把这玩意加里头……

#import "ios_uikit_bridge.h"
#import "StikDebugViewController.h" // Task294：内置 JIT 轨（jit_enabler=builtin / auto 优先）
#import "JavaLauncher.h"
#import "LauncherPreferences.h"
#import "PLLogOutputView.h"
#import "PLProfiles.h"
#import "ModService.h"   // Task225：隔离嗅探（与 ModService/ModsManager 同源）
#import "MinecraftResourceUtils.h"
#import "PLGameIntegrityService.h"   // ★Task428：启动前游戏完整性校验（3.3，HMCL checkGameState 对标）
#import "installer/ForgeProcessorExecutor.h"   // ★Task467：NeoForge processor 产物保环 Tier B 执行器
#import "external/UnzipKit/UZKArchive.h"      // ★Task467：installer jar 抽 install_profile.json（NeoForgeDirectInstaller dataFromZip 同源 API）
#import "PLRendererPluginService.h"   // ★Task429：渲染器插件（§11.4）——仅头文件类型面；消费一律 NSClassFromString 软链，零链接符号依赖
#include <CommonCrypto/CommonDigest.h>   // ★Task487：守卫 dylib 代际归属 sha256（CC_SHA256 全量对账）

// ★Task428（1.2）：PLProfiles 新增类方法的本地前置声明（PLProfiles.h 不在
//   授权清单内；启动链消费有效隔离解析——单一事实源在 PLProfiles.m，
//   决策树全文见彼处块注释）。签名勿漂移。
@interface PLProfiles (Ame428Task428Launch)
@end

#define fm NSFileManager.defaultManager

extern char **environ;

// Task468：mobilegl.* 偏好归一化读取器（plist-only，ame280_kw_batch 同款零 UI 行）。
// getPrefObject 返回值可能是 NSString 或 NSNumber，统一转字符串后再做值域比较。
// 定义于 init_loadDefaultEnv 之前：Task468 的 MVK 参数缓冲开关在该函数内调用。
static NSString *ame468_pref_string(NSString *key) {
    id v = getPrefObject(key);
    if (!v) return nil;
    if ([v isKindOfClass:[NSString class]]) return v;
    if ([v respondsToSelector:@selector(stringValue)]) return [v stringValue];
    return nil;
}

// Task485：MobileGL glslang 崩溃守卫（自动降级梯，marker 持久化）。
// 病历：hs_err_pid15831（FO/Fabric modrinth_779D）与 hs_err_pid15874（fp/NeoForge
// modrinth_06DC）逐字节同签名——libMobileGL.dylib GIT@8df5508
// glslang::GlslangToSpv+0x1e640 空指针（si_addr=0，ldr x8,[x0] 且 x0=0），
// 均死于 GL 上下文创建后首批着色器翻译、均为 MOBILEGL_ASYNC_SHADER_COMPILE=1
// 的 asio 编译工作线程、DirectVulkan 档 GL4.0 路线、JVM 启动 ~5s；两实例
// 100% 必现（fatal_trace 00:17:37 前科合计三连）。glslang 在 vendored 预编译
// dylib 内不可修（Task469 换装 8df5508 二进制），启动器侧自动降级梯：
//   stage1 证据初见 -> MOBILEGL_ASYNC_SHADER_COMPILE=0（编译线程池关，翻译
//                     回主线程；线程本地 glslang 状态竞态即被结构性排除）；
//   stage2 复发     -> MOBILEGL_BACKEND_TYPE 降档 DirectGLES（Espryt/MetalANGLE
//                     GL->GLES 路线，结构性绕开 glslang->SPIRV->Vulkan 全链；
//                     Task156 drawelements multidraw 守卫随档自动在场）；
//   stage3 再复发   -> 劝换 Metal(Metallum)/升 dylib，守卫穷尽仅保形不再升级。
// 证据 = POJAV_HOME/hs_err_pid*.log（JVM -XX:ErrorFile 落盘，Problematic frame
// 首段即 glslang::GlslangToSpv）+ ame273_crash_report.txt，取 mtime 最新签名者；
// marker = POJAV_HOME/.ame485_glslang_guard.plist（stage/file/decidedAt），
// newer-than-decidedAt 的新签名文件即复发；删 marker 文件即手动复位。
// 注：DirectVulkan 档 libMobileGL 不读 MG config.json（Task153 strings 实证），
// GL33 降级面在该档无效——梯子只走 async -> tier 两级真旋钮。
static NSString *ame485_guardMarkerPath(void) {
    const char *ame485_home = getenv("POJAV_HOME");
    if (!ame485_home || !*ame485_home) return nil;
    return [@(ame485_home) stringByAppendingPathComponent:@".ame485_glslang_guard.plist"];
}

static BOOL ame485_fileHasGlslangSignature(NSString *path) {
    NSFileHandle *ame485_fh = [NSFileHandle fileHandleForReadingAtPath:path];
    if (!ame485_fh) return NO;
    NSData *ame485_data = [ame485_fh readDataOfLength:64 * 1024];   // hs_err Problematic frame 恒在头部
    [ame485_fh closeFile];
    NSString *ame485_head = [[NSString alloc] initWithData:ame485_data encoding:NSUTF8StringEncoding];
    return [ame485_head containsString:@"GlslangToSpv"];
}

// 纯求值不落盘：返回当前应处 stage（0=无证据无 marker；1/2=生效级；3=穷尽），
// evidenceOut 回填最新签名证据文件名（hs_err_pidNNN.log / ame273_crash_report.txt）。
// ★Task487 收 activeDylibSha 参数：marker 的 dylib 代归属（dylibSha 字段）≠ 当前
// 装载代 → generation reset（删 marker 复位）。语义链：Task487 给 vendored
// libMobileGL.dylib 与 1.0.1 插件包同落 convertSwizzle 空判四字节补丁（sha
// fd907f65… → 28490080…），旧代 hs_err 证据对新代不再成立——而 hs_err 文本
// 无 sha（补丁 size-preserving，GlslangToSpv 符号地址不变，代际不可从文本
// 区分），归属只能由 marker 携带；不 reset 则旧 stage 残留永远压着修复代
// DirectVulkan 档（stage>=2 强制 DirectGLES），用户装了修复版 MobileGlues
// 却回不到全功能档 = 本轮要解的用户诉求。复位后旧证据一概不算（新代真崩
// 新 hs_err 下轮初见起梯，梯子完整保留）；旧代 marker（Task485，无 dylibSha
// 字段）在 vendored 换代后同样整体复位；用户删 marker 手动复位语义不变。
static NSInteger ame485_glslangGuardStage(NSString **evidenceOut, NSString *activeDylibSha) {
    if (evidenceOut) *evidenceOut = nil;
    NSString *ame485_markerPath = ame485_guardMarkerPath();
    if (!ame485_markerPath) return 0;
    NSString *ame485_homeDir = [ame485_markerPath stringByDeletingLastPathComponent];
    // 证据扫描：先比 mtime（便宜），仅新晋者读头 64KB 查签名（贵者最后）
    NSString *ame485_newest = nil;
    NSDate *ame485_newestDate = nil;
    for (NSString *ame485_it in [fm contentsOfDirectoryAtPath:ame485_homeDir error:nil]) {
        BOOL ame485_isHsErr = [ame485_it hasPrefix:@"hs_err_pid"] && [ame485_it hasSuffix:@".log"];
        if (!ame485_isHsErr && ![ame485_it isEqualToString:@"ame273_crash_report.txt"]) continue;
        NSString *ame485_full = [ame485_homeDir stringByAppendingPathComponent:ame485_it];
        NSDictionary *ame485_attr = [fm attributesOfItemAtPath:ame485_full error:nil];
        NSDate *ame485_mt = ame485_attr[NSFileModificationDate];
        if (!ame485_mt) continue;
        if (ame485_newestDate && [ame485_mt compare:ame485_newestDate] != NSOrderedDescending) continue;
        if (!ame485_fileHasGlslangSignature(ame485_full)) continue;
        ame485_newest = ame485_full;
        ame485_newestDate = ame485_mt;
    }
    NSDictionary *ame485_marker = [NSDictionary dictionaryWithContentsOfFile:ame485_markerPath];
    // ★Task487 generation reset：marker 代归属 ≠ 当前装载代 → 删 marker 复位。
    // activeDylibSha 非 16 hex（helper 失败）不触发，保守保形。
    if (ame485_marker && activeDylibSha.length == 16) {
        NSString *ame485_markerSha = ame485_marker[@"dylibSha"];
        if (!(ame485_markerSha && [ame485_markerSha isEqualToString:activeDylibSha])) {
            [fm removeItemAtPath:ame485_markerPath error:nil];
            NSLog(@"[JavaLauncher] Task487: glslang guard generation reset -- marker dylibSha=%@ vs active=%@, old evidence cleared (new dylib may lift the stage ladder; delete .ame485_glslang_guard.plist to reset manually)",
                  ame485_markerSha ?: @"(pre-487 marker, no sha)", activeDylibSha);
            ame485_marker = nil;
            ame485_newest = nil;   // 旧代证据清零（文本无 sha、mtime 无法分代）
        }
    }
    NSInteger ame485_base = ame485_marker ? [ame485_marker[@"stage"] integerValue] : 0;
    NSDate *ame485_decidedAt = ame485_marker[@"decidedAt"];
    if (!ame485_newest) {
        if (evidenceOut && ame485_marker) *evidenceOut = ame485_marker[@"file"];
        return ame485_base;   // 无新证据：缓解持久化（stage 维持不升级）
    }
    if (evidenceOut) *evidenceOut = [ame485_newest lastPathComponent];
    if (!ame485_marker || ame485_base <= 0) return 1;   // 证据初见
    if (![ame485_decidedAt isKindOfClass:[NSDate class]]) return ame485_base;   // marker 损坏：保守保形
    BOOL ame485_recurred = ([ame485_newestDate compare:ame485_decidedAt] == NSOrderedDescending
                            && ![ame485_marker[@"file"] isEqualToString:[ame485_newest lastPathComponent]]);
    return ame485_recurred ? (NSInteger)MIN(ame485_base + 1, 3) : ame485_base;
}

// 求值后的落盘（幂等：stage+file+代归属均同则零写，mtime 不 churn）
static void ame485_glslangGuardCommit(NSInteger stage, NSString *evidenceFile, NSString *activeDylibSha) {
    if (stage <= 0 || evidenceFile.length == 0) return;
    NSString *ame485_markerPath = ame485_guardMarkerPath();
    if (!ame485_markerPath) return;
    NSDictionary *ame485_old = [NSDictionary dictionaryWithContentsOfFile:ame485_markerPath];
    NSString *ame485_oldSha = ame485_old[@"dylibSha"] ?: @"";
    NSString *ame485_newSha = activeDylibSha ?: @"";
    if (ame485_old && [ame485_old[@"stage"] integerValue] == stage
        && [ame485_old[@"file"] isEqualToString:evidenceFile]
        && [ame485_oldSha isEqualToString:ame485_newSha]) return;
    NSDictionary *ame485_marker = @{@"stage": @(stage),
                                    @"file": evidenceFile,
                                    @"decidedAt": [NSDate date],
                                    @"dylibSha": ame485_newSha};
    if ([ame485_marker writeToFile:ame485_markerPath atomically:YES]) {
        NSLog(@"[JavaLauncher] Task485: guard marker committed (stage=%ld file=%@ dylibSha=%@; delete .ame485_glslang_guard.plist to reset)",
              (long)stage, evidenceFile, ame485_newSha.length ? ame485_newSha : @"?");
    }
}

BOOL validateVirtualMemorySpace(size_t size) {
    size <<= 20; // convert to MB
    void *map = mmap(0, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    // check if process successfully maps and unmaps a contiguous range
    if(map == MAP_FAILED || munmap(map, size) != 0)
        return NO;
    return YES;
}

void init_loadDefaultEnv() {
    /* Define default env */

    // Silent Caciocavallo NPE error in locating Android-only lib
    setenv("LD_LIBRARY_PATH", "", 1);

    // Ignore mipmap for performance(?) seems does not affect iOS
    //setenv("LIBGL_MIPMAP", "3", 1);

    // Disable overloaded functions hack for Minecraft 1.17+
    setenv("LIBGL_NOINTOVLHACK", "1", 1);

    // Fix white color on banner and sheep, since GL4ES 1.1.5
    setenv("LIBGL_NORMALIZE", "1", 1);

    // Task205：日志等级（启动器设置"调试日志"行，general.debug_logging——复用既有键，
    // Task202 前它只控启动器侧 NSDebugLog，本轮起同时驱动渲染器诊断粒度）。
    // debug 级全线放宽渲染器诊断粒度：
    //   - vgpu：Task202 材质探针/Task189 绘制归因/Task193 四步归因/Task205
    //     墓碑的限频放宽 + realize_glenv 属性装配 tracer 上线（材质损坏/
    //     UV 错位类问题一击定位）
    //   - tinygl4angle：Task191/203/204 观察器扩容（首 N 次 → 更多）
    //   - 预编译 gl4es：开 LIBGL_LOGSHADERERROR（唯一可用杠杆，无源码）
    // 标准级保持既有限频，零额外开销。env 在 JVM 启动前设置，游戏会话
    // 全程生效；设置变更下次会话生效（行内 NSLog 已提示）。
    if (getPrefBool(@"general.debug_logging")) {
        setenv("AMETHYST_LOG_LEVEL", "debug", 1);
        setenv("LIBGL_LOGSHADERERROR", "1", 1);
        NSLog(@"[JavaLauncher] Task205: AMETHYST_LOG_LEVEL=debug (renderer diagnostics verbose)");
    } else {
        setenv("AMETHYST_LOG_LEVEL", "standard", 1);
    }

    // Override OpenGL version to 4.1 for Zink
    setenv("MESA_GL_VERSION_OVERRIDE", "4.1", 1);

    // Task468：MoltenVK Metal 参数缓冲开关（抄 Witch-Launcher 调优面）。Witch 侧
    // 实锤：MoltenVK 1.4.1 的 argument buffers 在 A11 上拿坏 chunk lightmap 的
    // texelFetch（世界渲染发黑），其 JavaLauncher 无条件
    // MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS=0。本仓不跟无条件档（M4 级设备
    // 参数缓冲是正收益，盲关反向回退）——plist-only 偏好
    // moltenvk.use_metal_argument_buffers 透传（"0"=关/"1"=开，未设=引擎默认；
    // A11 类设备装机复黑时置 0 一键止损）。
    {
        NSString *mvkArgBuf = ame468_pref_string(@"moltenvk.use_metal_argument_buffers");
        if (mvkArgBuf && [mvkArgBuf length]) {
            int mvkVal = [mvkArgBuf intValue] != 0;
            char mvkBuf[4];
            snprintf(mvkBuf, sizeof(mvkBuf), "%d", mvkVal);
            setenv("MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS", mvkBuf, 1);
            NSLog(@"[JavaLauncher] Task468: MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS=%d (moltenvk.use_metal_argument_buffers)", mvkVal);
        }
    }

    // Suppress [mvk-info] log spam (swapchain creation, etc.)
    // 对齐 Ynnyny 仓库：抑制 MoltenVK 日志刷屏，便于诊断启动问题
    // 但当帧率解锁开启时，临时启用性能跟踪以诊断 present mode 问题
    if (getPrefBool(@"video.disable_game_vsync")) {
        // 帧率解锁诊断：启用 MoltenVK 性能跟踪，输出帧率和 swapchain 信息
        // 有助于确认 Vulkan 模式下 present mode 是否为 IMMEDIATE
        setenv("MVK_CONFIG_PERFORMANCE_TRACKING", "1", 1);
        setenv("MVK_CONFIG_LOG_LEVEL", "2", 1); // 仍然抑制 info 级别，但 performance log 会输出
        // 尝试强制 present mode 为 IMMEDIATE（不等 vsync）。
        //
        // 核实结论（升级到 MoltenVK 1.4.2 时对比二进制确认）：
        // MVK_CONFIG_SWAPCHAIN_PRESENT_MODE 这个配置项在 MoltenVK 里并不存在——
        // 1.2.9 与 1.4.2 的 MVK_CONFIG_* 列表中都没有它（只有
        // MVK_CONFIG_SWAPCHAIN_MAG_FILTER_USE_NEAREST 等少数几项）。
        // 因此下面这行 setenv 当前不会生效，保留它只为前向兼容，不要依赖它。
        //
        // Vulkan 模式的帧率解锁实际由另两层完成（见下方"三层机制"注释）：
        //   1. Java 层：enableVsync=false + maxFps=260
        //   2. EGL 层：eglSwapInterval(0) → zink 据此选 IMMEDIATE present mode
        setenv("MVK_CONFIG_SWAPCHAIN_PRESENT_MODE", "0", 1);
        NSLog(@"[JavaLauncher] MoltenVK performance tracking + IMMEDIATE present mode requested for VSync diagnosis");
    } else {
        setenv("MVK_CONFIG_LOG_LEVEL", "2", 1);
    }

    // Runs JVM in a separate thread
    setenv("HACK_IGNORE_START_ON_FIRST_THREAD", "1", 1);

    // 解锁帧率（关闭垂直同步）：读取启动器偏好，通过环境变量传递给 Java 层和 native 桥接层。
    //
    // 帧率解锁的三层机制（各层独立生效，互为兜底）：
    //
    // 1. Java 层（PojavLauncher.java）读取 POJAV_DISABLE_VSYNC=1 后：
    //    a) 强制写 enableVsync=false → MC 不再调用 glfwSwapInterval(1)
    //    b) 强制写 maxFps=260 → MC 1.16+ 源码中 maxFps>=260 视为"无限制"
    //       （之前用 maxFps=0 会被 MC 当作无效值忽略，导致帧率仍被 maxFps=120 限制）
    //
    // 2. native 桥接层（egl_bridge.m pojavSwapInterval）读取 POJAV_DISABLE_VSYNC=1 后：
    //    拦截 MC 的 glfwSwapInterval(1) 请求，强制改为 interval=0
    //    （会记录每次拦截，帮助诊断 mod 运行时重新启用 VSync 的情况）
    //
    // 3. EGL 初始化层（gl_bridge.m gl_make_current）读取 POJAV_DISABLE_VSYNC=1 后：
    //    在 eglMakeCurrent 成功后立即调用 eglSwapInterval(0)。
    //    这是 zink 渲染器帧率解锁的关键——Mesa 21.0 的 zink 在延迟创建 Vulkan swapchain
    //    时根据当前 eglSwapInterval 选择 present mode：
    //      interval=0 → VK_PRESENT_MODE_IMMEDIATE_KHR（不等 vsync，帧率可超 60）
    //      interval=1 → VK_PRESENT_MODE_FIFO_KHR（等 vsync，锁在屏幕刷新率）
    //    如果等 MC 调用 glfwSwapInterval 时才设置，swapchain 可能已用 FIFO 创建，
    //    Mesa 21.0 的 zink 不会动态重建 swapchain，导致帧率锁死在屏幕刷新率。
    //
    // 关于 MoltenVK 配置与 Vulkan 帧率解锁研究：
    //   实际运行的 MoltenVK 版本为 1.4.3（Task309 恢复：用户实测 1.4.3 正常，
    //   WINDOW_IN_USE 双崩元凶实为帧率解锁钩子已整体回退退役；
    //   历史链 1.2.9 → 1.4.2 → 1.4.3（Task246 起，Task309 驳回 308 误伤回退））。
    //   设备是否支持 IMMEDIATE present mode 由 MVKPhysicalDeviceMetalFeatures.presentModeImmediate
    //   自动检测（大多数 iOS 设备支持）。
    //
    //   注意：MVK_CONFIG_SWAPCHAIN_PRESENT_MODE 并非 MoltenVK 的真实配置项，
    //   1.2.9 / 1.4.2 中均未实现，设置它不会改变 present mode。
    //
    //   Vulkan 模式帧率解锁的多层机制：
    //   1. MC 选项层：enableVsync=false + maxFps=260（MC 1.16+ 视 260 为 unlimited）
    //   2. EGL 层：eglSwapInterval(0) —— zink（GL→Vulkan）据此在创建 swapchain
    //      时选择 IMMEDIATE present mode，这是实际生效的那层
    //   3. MC 26.2 兼容：同时写入 maxFps/maxFramerate/framerateLimit 多种选项名
    //
    // 各渲染器的帧率解锁效果：
    // - zink（GL→Vulkan）：通过 eglSwapInterval(0) → IMMEDIATE present mode 完全解锁
    // - Vulkan（LWJGL3）：无环境变量可用，依赖 MC 自身 enableVsync=false；
    //                     若锁帧需配合渲染器切换到 zink 走 eglSwapInterval(0)
    // - ANGLE Metal：eglSwapInterval(0) 让 ANGLE 不等 vsync，渲染线程不阻塞
    // - ProMotion 设备：通过 CADisableMinimumFrameDurationOnPhone + preferredFrameRateRange 启用 120Hz
    setenv("POJAV_DISABLE_VSYNC", getPrefBool(@"video.disable_game_vsync") ? "1" : "0", 1);

    // 帧率解锁诊断日志：记录关键环境变量和偏好设置
    // Task300-r2 勘误：maximumFramesPerSecond 在 iPhoneOS26.2 SDK 是只读属性
    // （CI run 39225659390 "assignment to readonly property" 实锤）——它报告的是
    // 面板能力上限（本机 60Hz，iPad Air M4 非 ProMotion），不可赋值也不可突破。
    // 帧率解锁的完整能力面=渲染侧 presentMode=IMMEDIATE（ame298/300 双层钩子
    // 已 Task309 整体回退退役，装机定性为 WINDOW_IN_USE 双崩元凶；zink 路径
    // 不受影响），MC 侧 maxFps=260 与 EGL interval(0) 已在位；显示层无锁可解，
    // 此处仅落诊断值供装机日志对单。
    NSLog(@"[JavaLauncher] Framerate unlock configuration:");
    NSLog(@"[JavaLauncher]   video.disable_game_vsync=%d", getPrefBool(@"video.disable_game_vsync"));
    NSLog(@"[JavaLauncher]   POJAV_DISABLE_VSYNC=%s", getenv("POJAV_DISABLE_VSYNC"));
    NSLog(@"[JavaLauncher]   UIScreen.maximumFramesPerSecond=%d (readonly panel capability)", (int)UIScreen.mainScreen.maximumFramesPerSecond);
}


void init_loadCustomEnv() {
    NSString *envvars = getPrefObject(@"java.env_variables");
    if (envvars == nil) return;
    NSLog(@"[JavaLauncher] Reading custom environment variables");
    for (NSString *line in [envvars componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet]) {
        if (![line containsString:@"="]) {
            NSLog(@"[JavaLauncher] Warning: skipped empty value custom env variable: %@", line);
            continue;
        }
        NSRange range = [line rangeOfString:@"="];
        NSString *key = [line substringToIndex:range.location];
        NSString *value = [line substringFromIndex:range.location+range.length];
        setenv(key.UTF8String, value.UTF8String, 1);
        NSLog(@"[JavaLauncher] Added custom env variable: %@", line);
    }
}

/// 加载 MobileGlues 配置并写入 config.json
///
/// 将用户偏好设置写入 <POJAV_HOME>/MG/config.json，供 MobileGlues 渲染器读取。
///
/// 渲染器与 MobileGlues 的关系（重要）：
/// - MobileGlues 渲染器（libmobileglues.dylib）：直接加载 MobileGlues，config.json 生效。
/// - MobileGL 家族（Task142 "mg" 逻辑键解析出的 libMobileGL / -gles / mithril）：
///   Task 144 起同样写入 config.json —— Task142 把渲染器层改成 "mg" 逻辑键后，
///   旧白名单（mobileglues/auto/vulkan）全部 miss，家族后端从未拿到 config.json
///   与 MG_DIR_PATH，用户在 MobileGlues 分区改的全部偏好（no_error / multidraw /
///   FSR 等）对 mg 会话静默失效（装机日志 20:39/20:40 会话
///   "MobileGlues config not written (renderer is not mobileglues/auto/vulkan)"）。
///   本函数改读 ame_effective_renderer()（解析后的家族物理键），家族键入白名单。
/// - Auto 渲染器：Task 144 起在 launchJVM 中按 MC 版本解析 —— 1.17+ 优先
///   MobileGL（Vulkan 直连，装机验证最快路径，dylib 缺失回退 ANGLE），
///   旧版本仍 ANGLE。渲染器为 auto 时 MobileGlues 不会被加载，config.json
///   虽然会写入但不会被读取（保持既有语义）。
/// - Vulkan 渲染器：Vulkan 模式下 OpenGL 回退库使用 MobileGlues（对齐 Ynnyny 仓库），
///   config.json 会被 MobileGlues 读取并生效。
/// Task 130：导出 FSR1 RCAS 锐化强度环境变量并返回规整后的值。
/// 偏好键 mobileglues.fsr_rcas_sharpness 是唯一用户入口（PLPreferences 默认值
/// 表提供 0.2）。mpv 口径 [0,1] 越大越锐；负值 = 显式关闭（仅 EASU）；
/// NaN/越界回默认 0.2。三路分发同源：
///   ① MobileGlues 渲染器：config.json 的 fsr1RcasSharpness（settings.cpp 读，
///      本函数返回值写入）；
///   ② MobileGL/zink 路径：环境变量 AMETHYST_FSR_RCAS_SHARPNESS
///      （mgl_fsr.mm / osm_bridge.mm 的 ame130_rcas_sharpness 解析）；
///   ③ setenv 在所有渲染器路径导出（含上方 usesMobileGlues 早退分支）。
/// setenv 内部拷贝字符串，临时 NSString 的 UTF8String 无悬垂问题。
static double ame130_export_rcas_env(void) {
    id sharpObj = getPrefObject(@"mobileglues.fsr_rcas_sharpness");
    double sharpness = 0.2;
    if ([sharpObj isKindOfClass:NSNumber.class]) {
        sharpness = [(NSNumber *)sharpObj doubleValue];
    } else if ([sharpObj isKindOfClass:NSString.class]) {
        // Task 130：设置页 pick 行存字符串（pickKeys 如 @"0.2" / @"-1"）；
        // 默认表则是 NSNumber @0.2——双态解析， stringValue 相同语义。
        sharpness = [(NSString *)sharpObj doubleValue];
    }
    if (!(sharpness >= -1.0 && sharpness <= 1.0) || sharpness != sharpness) {
        sharpness = 0.2;   // NaN/超出 [-1,1] 回默认
    }
    setenv("AMETHYST_FSR_RCAS_SHARPNESS",
           [[NSString stringWithFormat:@"%.4f", sharpness] UTF8String], 1);
    NSLog(@"[JavaLauncher] Task130: AMETHYST_FSR_RCAS_SHARPNESS=%.4f exported (RCAS sharpness, mpv scale, default 0.2, negative = off)", sharpness);
    return sharpness;
}

// ★Task429（审计补全）→ ★Task429-r1 热修（dev run 43686992635 实录：前向声明
//   不携带方法表，:267-270 四选择器 no known instance/class method）——
//   影子协议完整定义前置于此（消费点 init_loadMobileGluesConfig 先于原
//   定义位置），原处留注释指向本块。PLRendererPluginEntry 类型面由
//   :33 PLRendererPluginService.h import 提供。
@protocol Ame429PluginRuntimeShadow <NSObject>
+ (nullable NSDictionary *)ame429_aggregatedJavaInject;
@end
@protocol Ame429RendererServiceShadow <NSObject>
+ (NSString *)rendererPluginsRootDir;
+ (BOOL)isRendererPluginId:(NSString *)key;
+ (nullable PLRendererPluginEntry *)entryForRendererKey:(NSString *)key;
@end

// ★Task487：守卫证据的 dylib 代际归属 helper——计算当前会话实际装载的
// MobileGL dylib 的 sha256 前 16 hex：①渲染器插件已装（renderer key 命中
// 插件条目）→ resolvedDylibPath（插件目录 libmobileglues.dylib，egl_bridge
// Task475 源①优先装载同一文件）；②未装 → bundle Frameworks/
// libMobileGL.dylib（vendored Task469 代，Task487 起带 convertSwizzle 空判
// 四字节补丁）。读失败/软链缺失 → nil（守卫视为代归属未知，generation
// reset 不触发，保守保形）。定义于影子协议之后：消费点 init_loadMobile
// GluesConfig 先于原定义位置的 Task429 判例同款（声明面已前置，实现体
// 位置保持就近）。
static NSString *ame487_activeMobileGlDylibShaPrefix(NSString *renderer) {
    NSString *ame487_path = nil;
    id<Ame429RendererServiceShadow> ame487_svc =
        (id<Ame429RendererServiceShadow>)NSClassFromString(@"PLRendererPluginService");
    if ([ame487_svc respondsToSelector:@selector(entryForRendererKey:)]
        && renderer.length > 0) {
        PLRendererPluginEntry *ame487_entry = [ame487_svc entryForRendererKey:renderer];
        ame487_path = ame487_entry.resolvedDylibPath;
    }
    if (ame487_path.length == 0) {
        ame487_path = [[NSBundle mainBundle].bundlePath
            stringByAppendingPathComponent:@"Frameworks/libMobileGL.dylib"];
    }
    if (![[NSFileManager defaultManager] fileExistsAtPath:ame487_path]) return nil;
    NSData *ame487_data = [NSData dataWithContentsOfFile:ame487_path
                                                 options:NSDataReadingMappedIfSafe
                                                   error:nil];
    if (ame487_data.length == 0) return nil;
    unsigned char ame487_digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(ame487_data.bytes, (CC_LONG)ame487_data.length, ame487_digest);
    NSMutableString *ame487_hex = [NSMutableString stringWithCapacity:16];
    for (int ame487_i = 0; ame487_i < 8; ame487_i++)
        [ame487_hex appendFormat:@"%02x", ame487_digest[ame487_i]];
    return ame487_hex;
}

// ★Task434（二代 issue#3 跟进）：JIT26 调试映射运行时能力探针。
//   依据 Task433 jre17 libjvm 反汇编取证（上方 Task433 闸注释同源）：
//   具备 JIT26 调试映射实现的 libjvm 二进制必然编译期携带特征字符串
//   XNU_HAS_TXM（环境变量名）/ DeviceHasTXM（dlsym 符号名）/
//   "Got JIT mapping"（映射成功 stdout 行）；缺实现构建三者全无。
//   装机实锤（056a466 + Java 21 21.0.8，装机 hs_err_pid46873 +
//   latestlog）：镜像轨旗标在册（+MirrorMappedCodeCache）但 latestlog
//   全程零 mapping 行 = 映射请求零发起 → 普通 mmap 页在 TXM 调试 JIT
//   下不可执行 → 首取指 ~StubRoutines::call_stub SIGBUS BUS_ADRALN
//   （java.lang <clinit> 55ms 即死，问题帧与 Task430 病历逐位同形）。
//   探针通过 = 清掉历史 marker（新鲜度：marker 恒指当前会话探针）；
//   探针缺失 = 落 ame434_jit26_missing.txt（fopen+fsync 通道），
//   ame273 据此给精确处置指引（换 Java 17 运行时），取代 Task433
//   文案中被装机实测证伪的「改用 Java 21」建议。文件缺失 = 未知
//   （不告警零回归）。
static void ame434_probeJit26Runtime(NSString *javaHome) {
    if (javaHome.length == 0) return;
    NSFileManager *ame434_fm = [NSFileManager defaultManager];
    NSString *ame434_libjvm = nil;
    for (NSString *ame434_rel in @[@"lib/server/libjvm.dylib", @"lib/libjvm.dylib"]) {
        NSString *ame434_cand = [javaHome stringByAppendingPathComponent:ame434_rel];
        if ([ame434_fm fileExistsAtPath:ame434_cand]) { ame434_libjvm = ame434_cand; break; }
    }
    if (ame434_libjvm.length == 0) {
        NSLog(@"[Ame434] JIT26 runtime probe: libjvm.dylib not found under %@ -- probe skipped (unknown, no guidance change)", javaHome);
        return;
    }
    NSData *ame434_data = [NSData dataWithContentsOfFile:ame434_libjvm
                                                 options:NSDataReadingMappedIfSafe
                                                   error:nil];
    if (ame434_data.length == 0) {
        NSLog(@"[Ame434] JIT26 runtime probe: read failed for %@ -- probe skipped", ame434_libjvm);
        return;
    }
    static const char *ame434_markers[] = { "XNU_HAS_TXM", "DeviceHasTXM", "Got JIT mapping" };
    BOOL ame434_found = NO;
    const char *ame434_bytes = ame434_data.bytes;
    NSUInteger ame434_len = ame434_data.length;
    for (NSUInteger ame434_mi = 0; ame434_mi < 3 && !ame434_found; ame434_mi++) {
        const char *ame434_m = ame434_markers[ame434_mi];
        // 有界子串扫描（★Task434：Darwin string.h 不声明 memmem——
        //   spvc_shim.c 同判例，首字符闸 + memcmp 防隐式声明告警）
        NSUInteger ame434_ml = strlen(ame434_m);
        if (ame434_len < ame434_ml) continue;
        const char *ame434_end = ame434_bytes + (ame434_len - ame434_ml);
        for (const char *ame434_p = ame434_bytes; ame434_p <= ame434_end; ame434_p++) {
            if (ame434_p[0] == ame434_m[0] &&
                memcmp(ame434_p, ame434_m, ame434_ml) == 0) {
                ame434_found = YES;
                break;
            }
        }
    }
    const char *ame434_home = getenv("POJAV_HOME");
    char ame434_path[1024];
    BOOL ame434_havePath = NO;
    if (ame434_home != NULL) {
        snprintf(ame434_path, sizeof(ame434_path), "%s/ame434_jit26_missing.txt", ame434_home);
        ame434_havePath = YES;
    }
    if (ame434_found) {
        NSLog(@"[Ame434] JIT26 runtime probe: %@ carries JIT26 debug-mapping markers -- mirror track viable on this runtime", ame434_libjvm);
        if (ame434_havePath) unlink(ame434_path);   // 新鲜度：探针通过即清历史缺失 marker
    } else {
        NSLog(@"[Ame434] JIT26 runtime probe: %@ LACKS JIT26 debug-mapping markers (XNU_HAS_TXM/DeviceHasTXM/'Got JIT mapping' all absent) -- mirror flag will not engage mapping under TXM debugger JIT; ame434_jit26_missing.txt armed", ame434_libjvm);
        if (ame434_havePath) {
            FILE *ame434_f = fopen(ame434_path, "w");
            if (ame434_f != NULL) {
                fprintf(ame434_f, "time=%lld\nruntime=%s\nreason=jit26 debug-mapping markers absent (Task434, gen2 issue#3 follow-up)\n",
                        (long long)time(NULL), ame434_libjvm.UTF8String);
                fflush(ame434_f);
                fsync(fileno(ame434_f));
                fclose(ame434_f);
            }
        }
    }
}

void init_loadMobileGluesConfig() {
    // Task 144：改读 ame_effective_renderer()（单一事实源）而非裸 profile 键。
    // Task142 后 profile 存的是 "mg" 逻辑键，旧白名单永远 miss；解析后拿到的
    // 是家族物理键（libMobileGL / -gles / mithril），与"auto"同表判断。
    NSString *renderer = ame_effective_renderer();
    NSLog(@"[JavaLauncher] init_loadMobileGluesConfig: renderer=%@", renderer);

    // ★Task429（§11.4）：渲染器插件会话（driverType=mobileglues）同享 MG
    //   config 写盘链 —— ame_effective_renderer 对插件键原样透传（显式选择
    //   分支），旧白名单必然 miss；软链取插件条目判驱动类型 + 取 driver.json
    //   覆盖层（下方 config 字典收尾处消费）。服务缺席 = 零变化。
    BOOL ame429_pluginMgRenderer = NO;
    NSDictionary *ame429_driverConfig = nil;
    {
        id<Ame429RendererServiceShadow> ame429_svc =
            (id<Ame429RendererServiceShadow>)NSClassFromString(@"PLRendererPluginService");
        if (ame429_svc &&
            [ame429_svc respondsToSelector:@selector(isRendererPluginId:)] &&
            [ame429_svc respondsToSelector:@selector(entryForRendererKey:)] &&
            [ame429_svc isRendererPluginId:renderer]) {
            PLRendererPluginEntry *ame429_entry = [ame429_svc entryForRendererKey:renderer];
            // driverType 字面量 @"mobileglues"（与服务侧常量同源；此处刻意
            // 不引用 extern 符号——软链消费面零链接依赖）
            if ([ame429_entry.driverType isEqualToString:@"mobileglues"]) {
                ame429_pluginMgRenderer = YES;
            }
            if (ame429_entry.driverConfig) {
                ame429_driverConfig = ame429_entry.driverConfig;
            }
            NSLog(@"[Ame429] renderer plugin session: %@ (driver=%@, driverConfig=%@)",
                  ame429_entry.pluginId, ame429_entry.driverType,
                  ame429_driverConfig ? @"YES" : @"no");
        }
    }

    BOOL usesMobileGlues = ame429_pluginMgRenderer ||
        [renderer isEqualToString:@ RENDERER_NAME_MOBILEGLUES] ||
        [renderer isEqualToString:@"auto"] ||
        [renderer isEqualToString:@ RENDERER_NAME_VULKAN] ||
        [renderer isEqualToString:@ RENDERER_NAME_MOBILEGL] ||
        [renderer isEqualToString:@ RENDERER_NAME_MOBILEGL_GLES] ||
        [renderer isEqualToString:@ RENDERER_NAME_MITHRIL];

    if (!usesMobileGlues) {
        NSLog(@"[JavaLauncher] MobileGlues config not written (renderer is not mobileglues/auto/vulkan/mgfamily)");
        // Task 130：config.json 不写，但 RCAS 锐化环境变量仍需导出——
        // zink / MobileGL 路径的 mgl_fsr.mm / osm_bridge.mm 读的是
        // AMETHYST_FSR_RCAS_SHARPNESS（与渲染器无关的统一出口）。
        ame130_export_rcas_env();
        return;
    }

    // 警告：auto 渲染器（mg 后端=Vulkan 直连/默认时保持 auto）按 MC 版本解析
    // Task144/161：1.17+ → libMobileGL（Vulkan 直连，config.json 不读，
    // MobileGlues 分区偏好在两端 inert 但无害）；≤1.16 → ANGLE。需要
    // MobileGlues 完整配置（含 FSR1 联动）请选 GLES / OpenGL 4.0 后端
    // （Task161 起 auto 同样跟随后端键，见 ame_effective_renderer）。
    if ([renderer isEqualToString:@"auto"]) {
        NSLog(@"[JavaLauncher] renderer 'auto' (mg backend = Vulkan direct / default): "
              @"resolved per MC version (1.17+ -> libMobileGL, else ANGLE). "
              @"MobileGlues config is inert on libMobileGL. Pick the GLES / "
              @"OpenGL 4.0 backend for MobileGlues + FSR1 (Task161 auto-follows the backend key).");
    } else if ([renderer isEqualToString:@ RENDERER_NAME_VULKAN]) {
        NSLog(@"[JavaLauncher] Vulkan renderer detected, MobileGlues used as GL fallback. Config will take effect.");
    } else {
        NSLog(@"[JavaLauncher] MobileGlues renderer detected, config will take effect.");
    }

    NSString *mgDirPath = [NSString stringWithFormat:@"%s/MG", getenv("POJAV_HOME")];
    setenv("MG_DIR_PATH", mgDirPath.UTF8String, 1);

    NSMutableDictionary *config = [NSMutableDictionary dictionary];

    // 安全默认值
    // 注意：MobileGlues 的 Version(int code) 构造函数把数字转为字符串后取前 3 位
    // 作为 Major.Minor.Patch（settings.h 第 102-116 行）。例如 40 → "40" → 4.0.0。
    // customGLVersion 约束（settings.cpp 第 71-79 行）：>46 截断为 46，<32 且非 0 截断为 32，
    // 33-39 截断为 33，0 使用默认值 40。
    // 因此必须写入十进制数（40, 41, 42, ..., 46），不能写入十六进制 0x040000。
    //
    // Task 166：DSA 默认改为【关】。三会话 A/B 实锤（同机同模组包同
    // MobileGlues 2.0.17）：9e6fc27 两档（latestlog.es/.4.0，
    // enable_ext_direct_state_access=0）→ "DSA support not detected" →
    // 全程可玩 + FSR 生效；Task158 后的会话（cc9bfe4 双黑 + 3368468 新黑，
    // =1）→ "ARB_direct_state_access detected, enabling DSA" → 黑屏
    // （swap 100% 健康 + render-texture 探针全零 + 首秒固定 10 次一次性
    // "No context is current"）。机理：MobileGlues 2.0.17 的 DSA 是
    // DSAWrapper 模拟层（temporarilyBindFramebuffer 的状态往返在 FSR1
    // fb0 重定向下的自洽性未经上游验证，上游 core 仓后续才有“stop asking
    // the driver what we know”类的 DSA 状态修复），MC 26.x 的 DSA 路径
    // 一旦激活即不再走经典路径。Task129d 开启它的性能依据来自 zink 会话
    // （Mesa 原生 DSA，与 MobileGlues 无关）。用户偏好分区
    // mobileglues.enable_ext_direct_state_access 仍可强制开回（下方覆盖链）。
    config[@"enableExtDirectStateAccess"] = @0;
    config[@"maxGlslCacheSize"] = @128;
    // 默认 GL 4.0（MobileGlues 2.0.0 DEFAULT_GL_VERSION=40，
    // 内置 glslang+SPIRV-Cross 从源码编译，GLSL→SPIRV→ESSL 转换链可靠工作）
    config[@"customGLVersion"] = @40;

    // Task 158：mg 家族 GLES / OpenGL 4.0 后端重映射到 MobileGlues 后的
    // 配置强制（5.1.0 正式版同款形态——9e6fc27 装机日志 latestlog.es /
    // latestlog.4.0 实证两档全程可玩且 FSR 生效）。
    //   mode 1（mg GLES 后端）：enableANGLE=3（ForceEnable，绕过 iOS 上
    //     hasVulkan12()==0 的 ANGLE 支持检测）+ customGLVersion=32——ANGLE
    //     在 iOS 的实际上限是 GLES 3.0/3.1，桌面 GLSL（#version 400）会被
    //     ANGLE 编译器拒收导致方块不渲染（5.1.0 时代的同款修复）；
    //   mode 2（mg OpenGL 4.0 后端）：enableANGLE=0（DisableIfPossible →
    //     MobileGlues 自有 glslang→SPIRV→ESSL 转译链）+ customGLVersion=40；
    //   mode 0：独立 MobileGlues 直选或 mg+Vulkan 直连——不强制，
    //     mobileglues.custom_gl_version 用户分区偏好照常透传（5.1.0 语义；
    //     Vulkan 直连下 libMobileGL 不读 config.json，Task153 strings 实证，
    //     写入无害）。
    // 模式来自 ame158_mg_mobileglues_mode()（存储层判定，与
    // ame_effective_renderer 的 mg→libmobileglues 重映射天然一致）。
    int ame158_mode = ame158_mg_mobileglues_mode();
    if (ame158_mode == 1) {
        config[@"enableANGLE"] = @3;
        config[@"customGLVersion"] = @32;
        NSLog(@"[JavaLauncher] Task158: mg GLES backend -> MobileGlues (enableANGLE=3 ForceEnable, customGLVersion=32; 5.1.0 semantics, FSR1 linkage follows fsr1_setting)");
    } else if (ame158_mode == 2) {
        config[@"enableANGLE"] = @0;
        config[@"customGLVersion"] = @40;
        NSLog(@"[JavaLauncher] Task158: mg OpenGL 4.0 backend -> MobileGlues (enableANGLE=0, customGLVersion=40; 5.1.0 semantics, FSR1 linkage follows fsr1_setting)");
    }

    id enableNoError = getPrefObject(@"mobileglues.enable_no_error");
    if (enableNoError) {
        config[@"enableNoError"] = @([enableNoError intValue]);
        NSLog(@"[JavaLauncher]   mobileglues.enable_no_error = %@ -> enableNoError = %@", enableNoError, config[@"enableNoError"]);
    }

    id enableExtTimerQuery = getPrefObject(@"mobileglues.enable_ext_timer_query");
    if (enableExtTimerQuery) {
        config[@"enableExtTimerQuery"] = [enableExtTimerQuery boolValue] ? @1 : @0;
        NSLog(@"[JavaLauncher]   mobileglues.enable_ext_timer_query = %@ -> enableExtTimerQuery = %@", enableExtTimerQuery, config[@"enableExtTimerQuery"]);
    }

    id enableExtComputeShader = getPrefObject(@"mobileglues.enable_ext_compute_shader");
    if (enableExtComputeShader) {
        config[@"enableExtComputeShader"] = [enableExtComputeShader boolValue] ? @1 : @0;
        NSLog(@"[JavaLauncher]   mobileglues.enable_ext_compute_shader = %@ -> enableExtComputeShader = %@", enableExtComputeShader, config[@"enableExtComputeShader"]);
    }

    id enableExtDirectStateAccess = getPrefObject(@"mobileglues.enable_ext_direct_state_access");
    if (enableExtDirectStateAccess) {
        config[@"enableExtDirectStateAccess"] = [enableExtDirectStateAccess boolValue] ? @1 : @0;
        NSLog(@"[JavaLauncher]   mobileglues.enable_ext_direct_state_access = %@ -> enableExtDirectStateAccess = %@", enableExtDirectStateAccess, config[@"enableExtDirectStateAccess"]);
    }

    id maxGlslCacheSize = getPrefObject(@"mobileglues.max_glsl_cache_size");
    if (maxGlslCacheSize) {
        config[@"maxGlslCacheSize"] = @([maxGlslCacheSize intValue]);
        NSLog(@"[JavaLauncher]   mobileglues.max_glsl_cache_size = %@ -> maxGlslCacheSize = %@", maxGlslCacheSize, config[@"maxGlslCacheSize"]);
    }

    id multidrawMode = getPrefObject(@"mobileglues.multidraw_mode");
    if (multidrawMode) {
        // Task 79（借鉴调研落地）：MG 2.0.16 起多重绘制后端选择改为"优先序"
        // 机制——config 键 multidrawOrder（逗号分隔、best-first，全局序可含
        // 伪项 native=各入口同形的 GLES core/EXT 函数；每入口可用
        // multidrawOrder<EntryPoint> 覆盖）。旧的 multidrawMode 整数键已被
        // 弃用：settings.cpp 只打 legacy 警告、从不读取——此前这里写进去的
        // 值一直是静默 no-op（用户在 UI 里切"间接/模拟"毫无效果）。
        // 三个既有档位映射为等价的优先序（与 settings.cpp 的默认序对齐）：
        //   0 Auto     = MG 默认序：native/EXT 优先，单调用批量后端优先于
        //                逐子绘制循环，compute 垫底
        //   1 Indirect = 间接族优先：multiindirect/indirect 打头（GPU 整批
        //                提交，转译开销最小），不用 native 伪项
        //   2 Emulated = CPU 循环优先：unroll/basevertex 打头（最保守，驱动
        //                缺扩展时的兜底形态）
        NSString *mdOrder = nil;
        switch ([multidrawMode intValue]) {
            case 1:
                mdOrder = @"multiindirect,indirect,multibasevertex,multiarrays,basevertex,unroll,compute";
                break;
            case 2:
                mdOrder = @"unroll,basevertex,indirect,multiindirect,multibasevertex,multiarrays,compute";
                break;
            default:
                mdOrder = @"native,multiindirect,multibasevertex,multiarrays,indirect,basevertex,unroll,compute";
                break;
        }
        config[@"multidrawOrder"] = mdOrder;
        NSLog(@"[JavaLauncher]   mobileglues.multidraw_mode = %@ -> multidrawOrder = %@ (旧键 multidrawMode 已被 MG 2.0.16+ 弃用，不再写入)",
              multidrawMode, mdOrder);
    }

    id angleDepthClearFixMode = getPrefObject(@"mobileglues.angle_depth_clear_fix_mode");
    if (angleDepthClearFixMode) {
        config[@"angleDepthClearFixMode"] = [angleDepthClearFixMode boolValue] ? @1 : @0;
        NSLog(@"[JavaLauncher]   mobileglues.angle_depth_clear_fix_mode = %@ -> angleDepthClearFixMode = %@", angleDepthClearFixMode, config[@"angleDepthClearFixMode"]);
    }

    // Task 158：mg 重映射会话（mode 1/2）下，ANGLE/GL 版本轴由后端选择独占
    //（这正是后端浮窗的语义），custom_gl_version 用户偏好只在 mode 0 生效。
    id customGlVersion = (ame158_mode == 0) ? getPrefObject(@"mobileglues.custom_gl_version") : nil;
    if (customGlVersion) {
        NSString *verStr = [customGlVersion description];
        NSLog(@"[JavaLauncher]   mobileglues.custom_gl_version = %@ (raw)", customGlVersion);
        // MobileGlues 期望十进制数：Version(int code) 把 code 转字符串后取前 3 位作为
        // Major.Minor.Patch。例如 40 → "40" → 4.0.0，46 → "46" → 4.6.0。
        // 不能用十六进制 0x040000（=262144），会被截断为 46（4.6.0）。
        if ([verStr isEqualToString:@"3.0"]) config[@"customGLVersion"] = @30;
        else if ([verStr isEqualToString:@"3.1"]) config[@"customGLVersion"] = @31;
        else if ([verStr isEqualToString:@"3.2"]) config[@"customGLVersion"] = @32;
        else if ([verStr isEqualToString:@"3.3"]) config[@"customGLVersion"] = @33;
        else if ([verStr isEqualToString:@"4.0"]) config[@"customGLVersion"] = @40;
        else if ([verStr isEqualToString:@"4.1"]) config[@"customGLVersion"] = @41;
        else if ([verStr isEqualToString:@"4.2"]) config[@"customGLVersion"] = @42;
        else if ([verStr isEqualToString:@"4.3"]) config[@"customGLVersion"] = @43;
        else if ([verStr isEqualToString:@"4.4"]) config[@"customGLVersion"] = @44;
        else if ([verStr isEqualToString:@"4.5"]) config[@"customGLVersion"] = @45;
        else if ([verStr isEqualToString:@"4.6"]) config[@"customGLVersion"] = @46;
        // verStr == @"0" 时不匹配任何条件，保留默认值 @40（即 GL 4.0）
        NSLog(@"[JavaLauncher]   -> customGLVersion = %d (decimal, MobileGlues Version(int) format)",
              [config[@"customGLVersion"] intValue]);
    }

    id fsr1Setting = getPrefObject(@"mobileglues.fsr1_setting");
    if (fsr1Setting) {
        config[@"fsr1Setting"] = @([fsr1Setting intValue]);
        NSLog(@"[JavaLauncher]   mobileglues.fsr1_setting = %@ -> fsr1Setting = %@", fsr1Setting, config[@"fsr1Setting"]);
    }

    // Task 130：FSR1 RCAS 锐化强度写入 MobileGlues config（fsr1RcasSharpness，
    // settings.cpp 读）；环境变量同步导出（ame130_export_rcas_env，见函数定义处
    // 的三路分发注释）。
    config[@"fsr1RcasSharpness"] = @(ame130_export_rcas_env());

    // ★Task429（§11.4）：渲染器插件 driver.json 覆盖层 —— 仅该插件档会话
    //   生效；插件 wins（插件档即插件自带驱动调优，置于用户分区偏好之后
    //   收尾）。仅收编 String/Number 值（与 config.json 同型；Boolean 由
    //   NSNumber boolValue 承载——MG 侧同判）。未知键原样透传（MG 对
    //   config.json 的未知键自带忽略语义）。
    if (ame429_driverConfig.count > 0) {
        NSUInteger ame429_merged = 0;
        for (NSString *ame429_k in ame429_driverConfig) {
            id ame429_v = ame429_driverConfig[ame429_k];
            if (![ame429_k isKindOfClass:[NSString class]]) continue;
            if ([ame429_v isKindOfClass:[NSString class]] ||
                [ame429_v isKindOfClass:[NSNumber class]]) {
                config[ame429_k] = ame429_v;
                ame429_merged++;
            }
        }
        NSLog(@"[Ame429] plugin driver.json overlay merged into MG config: %lu key(s) (renderer-plugin session only)",
              (unsigned long)ame429_merged);
    }

    NSError *error = nil;
    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:config options:NSJSONWritingPrettyPrinted error:&error];
    if (jsonData) {
        NSString *jsonString = [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
        [fm createDirectoryAtPath:mgDirPath withIntermediateDirectories:YES attributes:nil error:nil];
        [jsonString writeToFile:[mgDirPath stringByAppendingPathComponent:@"config.json"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
        NSLog(@"[JavaLauncher] MobileGlues config written to %@/config.json", mgDirPath);
        NSLog(@"[JavaLauncher] config.json content:\n%@", jsonString);
    } else {
        NSLog(@"[JavaLauncher] Failed to serialize MobileGlues config: %@", error);
    }
}

/// ★ Task256（清单 8）：JVM 预设单一事实源解析——profile.jvm_preset（版本
///   设置页"JVM 预设"行，实例级覆写）→ java.jvm_preset（全局设置页）→
///   @"normal"。init_loadCustomJvmFlags 的 custom 参数注入与 launchJVM 的
///   GC 段注入两处共用，解析永不漂移。
///   ★ Task285（用户定案"肯定是版本设置的jvm预设优先"）：Task284 的
///   performance 升格【撤销】——global=performance 不再盖过实例非定制
///   值，恢复 profile → global → normal 原序（custom 任一层声明仍最高）。
///   病历复盘：Task284 误判"用户全局选了性能优先被实例压制"，装机日志
///   (a94669c) 实锤全局 java.jvm_preset 根本不存在（"Getter could not
///   find preference java.jvm_preset"）——用户是在版本设置里选了 memory，
///   版本设置优先本就是既定设计；要性能优先应在 版本设置 → 高级 → JVM
///   预设 选"性能优先"（Task256 已提供该档，选中即生效）。本轮另加
///   来源日志：生效预设 + 来源层 + 双层冲突提示，下轮日志一眼定音。
static NSString *ame256_effectiveJvmPreset(void) {
    NSString *ame256_profile = [PLProfiles resolveKeyForCurrentProfile:@"jvm_preset"];
    NSString *ame256_global = getPrefObject(@"java.jvm_preset");
    BOOL ame284_profileValid = [ame256_profile isKindOfClass:[NSString class]] && ame256_profile.length > 0;
    BOOL ame284_globalValid = [ame256_global isKindOfClass:[NSString class]] && ame256_global.length > 0;
    // custom 档 = 用户显式自管参数，保持最高优先（任一层声明即生效）
    if ([ame256_profile isEqualToString:@"custom"] || [ame256_global isEqualToString:@"custom"]) {
        return @"custom";
    }
    // ★ Task285：恢复 profile（版本设置）优先原序——Task284 performance
    //   升格撤销（用户定案"版本设置的jvm预设优先"）。
    if (ame284_profileValid) {
        static dispatch_once_t ame256_once;
        dispatch_once(&ame256_once, ^{
            NSLog(@"[JavaLauncher] Task285: JVM preset='%@' (source=profile/版本设置; global=%@%@" ,
                  ame256_profile,
                  ame284_globalValid ? ame256_global : @"<unset>",
                  ame284_globalValid ? @", unused -- 版本设置优先)" : @")");
            if (ame284_globalValid && ![ame256_global isEqualToString:ame256_profile]) {
                NSLog(@"[JavaLauncher] Task285: preset conflict profile='%@' vs global='%@' -- profile wins (版本设置优先); switch in 版本设置→高级→JVM 预设 if intended",
                      ame256_profile, ame256_global);
            }
        });
        return ame256_profile;
    }
    if (ame284_globalValid) {
        static dispatch_once_t ame285_once;
        dispatch_once(&ame285_once, ^{
            NSLog(@"[JavaLauncher] Task285: JVM preset='%@' (source=global/全局设置)", ame256_global);
        });
        return ame256_global;
    }
    return @"normal";
}

// ═══ ★Task429（PDF v5 §11.2/§11.3/§11.4 + v6 §3.2.1）：插件注入三刀口 ═══
// 消费前置助手（软链判例 = ame428 PLGameIntegrityService 同款）：
//   AmePluginRuntime / PLRendererPluginService 一律经 NSClassFromString 取
//   类——任一服务 TU 未进构建（如主控尚未补 CMakeLists 源清单行）时类查找
//   为 nil，消费面整体跳过：零链接符号依赖、运行期零崩溃。
// 软链影子协议（完整定义已前置至 init_loadMobileGluesConfig 上方；
//   ★Task429-r1：前向声明不携带方法表=消费点选择器不可见，判例留档）：
// 三刀口契约（§11.2）：
//   ①customJvmFlags 区段   —— 插件追加 JVM 参数（init_loadCustomJvmFlags）
//   ②agent/classpath 注入点 —— 插件 -javaagent jar 与附加 -cp 拼接
//   ③native 库路径拼接      —— 渲染器插件 dlopen 路径白名单 + nativeLibDirs
// 三处统一消费 AmePluginRuntime 在 game.starting 前汇总的同一份聚合快照
// （进程内缓存一次，刀口①②③读到的必然是同一次汇总——插件间互不感知）。

/// 聚合快照（launchJVM 进程内一次；launchHeadlessJVM 安装器路径不消费——
/// 插件注入面只作用于游戏会话）。
static NSDictionary *ame429_javaInjectSnapshot(void) {
    static NSDictionary *ame429_cache = nil;
    if (ame429_cache) return ame429_cache;
    id<Ame429PluginRuntimeShadow> ame429_rt =
        (id<Ame429PluginRuntimeShadow>)NSClassFromString(@"AmePluginRuntime");
    if (!ame429_rt || ![ame429_rt respondsToSelector:@selector(ame429_aggregatedJavaInject)]) {
        // 服务缺席（TU 未链接/插件系统未编入）：零注入零崩溃，一行留痕
        NSLog(@"[Ame429] AmePluginRuntime absent -- java-inject aggregate skipped (service-absent safe)");
        ame429_cache = @{};
        return ame429_cache;
    }
    NSDictionary *ame429_agg = [ame429_rt ame429_aggregatedJavaInject];
    ame429_cache = ([ame429_agg isKindOfClass:[NSDictionary class]] && ame429_agg.count > 0)
        ? ame429_agg : @{};
    return ame429_cache;
}

/// 当前选中渲染器插件的包目录（刀口③拼 java.library.path 用；nil = 本会话
/// 非渲染器插件）。由渲染器消费块（launchJVM AMETHYST_RENDERER 解析点）写入。
static NSString *ame429_rendererPluginLibDir = nil;

/// 渲染器插件根（白名单锚点；经软链取——服务缺席返回空串 = 白名单无插件源）
static NSString *ame429_rendererPluginsRoot(void) {
    id<Ame429RendererServiceShadow> ame429_svc =
        (id<Ame429RendererServiceShadow>)NSClassFromString(@"PLRendererPluginService");
    if (!ame429_svc || ![ame429_svc respondsToSelector:@selector(rendererPluginsRootDir)]) return @"";
    NSString *ame429_root = [ame429_svc rendererPluginsRootDir];
    return [ame429_root isKindOfClass:[NSString class]] ? ame429_root : @"";
}

/// ★Task429（§11.3）：JIT 豁免检测 —— sysctl KERN_PROC + CS_DEBUGGED 位。
/// 契约（§11.3）：JIT 环境 CS_DEBUGGED 置位 ⇔ 调试器信任链在场 ⇔ Library
/// Validation 解除 ⇔ 未签名 dylib 可 dlopen（渲染器插件 / agent 自带 native
/// 的物理前提；与 main.m init_hookFunctions 的 init_bypassDyldLibValidation
/// 环境互为表里——钩子改写校验行为，本位证明豁免资格在场）。
/// 取证通道：sysctl(CTL_KERN, KERN_PROC, KERN_PROC_PID) 的 kp_proc.p_csflags
/// （utils.m JIT26DebuggerAttachedViaPtrace 同款 mib 面；CS_DEBUGGED 位与
/// utils.m isJITEnabled 的 csops 判据同一内核位——第二通道冗余取证）。
/// ZSign 兜底（对未签名插件 dylib 做 ad-hoc 重签以在无 JIT 环境下过
/// Library Validation）仅为文档注释——未实现，属后续泛化轮（第六版落地
/// 顺序：先跑通内置单条链路）。
static BOOL ame429_jitExemptionSatisfied(BOOL ame429_quiet) {
    // ★Task429-r1 热修（dev run 43686992635 实录：:634/:640 no member named
    //   'p_csflags' in 'struct extern_proc'——本 SDK kinfo_proc 外层结构无该
    //   成员）——改走 utils.m Task181 同款 csops(CS_OPS_STATUS=0) 判据
    //   （utils.h:187 实名声明；CS_DEBUGGED 位同源，utils.m:455 先例）。
    uint32_t ame429_csFlags = 0;
    if (csops(getpid(), 0, &ame429_csFlags, sizeof(ame429_csFlags)) != 0) {
        NSLog(@"[Ame429] JIT exemption probe FAILED (csops errno=%d) -- assume NOT exempt (unsigned dylib dlopen will fail Library Validation)", errno);
        return NO;
    }
    BOOL ame429_ok = (ame429_csFlags & CS_DEBUGGED) != 0;
    if (!ame429_quiet && !ame429_ok) {
        NSLog(@"[Ame429] JIT exemption NOT satisfied (csflags=0x%X, CS_DEBUGGED bit clear) -- "
              @"unsigned plugin dylibs (renderer plugin / agent-bundled natives) will be rejected "
              @"by Library Validation. Enable JIT (StikDebug / TrollStore / dynamic-codesigning "
              @"entitlement) and relaunch. (ZSign ad-hoc re-sign fallback is documented-only, "
              @"not implemented.)", ame429_csFlags);
    } else if (!ame429_quiet) {
        NSLog(@"[Ame429] JIT exemption satisfied (CS_DEBUGGED set) -- Library Validation relaxed, unsigned plugin dylibs loadable");
    }
    return ame429_ok;
}

// ═════════════════════════════════════════════════════════════════════
// ★Task495-A（渲染器插件 dlopen 失败根治）：发射前自探 + 依赖预载 + 回退链
//
// 病历（mclo.gs/htus71C 已存 /tmp/htus71C.log，行 96-105 / 477-479 / 613 /
// 811）：zink26 插件从 renderer-repo 安装成功（zip 3573037B, abi=arm64）、
// 插件会话激活（driver=zink）、Task494 P1-4 绝对路径发布在场，但 JVM 侧
// LWJGL MacOSXLibraryDL.loadLibrary 对
// <数据容器>/Documents/Prisma2/plugins/renderer/zink26/libOSMesa26.dylib
// 的 dlopen 返回 NULL 且 dlerror()==null（异常消息 "(error = null)"）→
// GL.create 抛 UnsatisfiedLinkError → hooked_abort + VMError report_and_die。
//
// Mach-O 静态解析结论（task495a_selfcheck.py 同款解析器复算）：
//   · 插件 libOSMesa26.dylib = arm64 MH_DYLIB，LC_ID_DYLIB=
//     @rpath/libOSMesa26.dylib，LC_LOAD_DYLIB 仅系统库
//     （/usr/lib/libSystem.B.dylib、/usr/lib/libz.1.dylib、
//     /usr/lib/libc++.1.dylib），零 LC_RPATH，零外部 dylib 依赖
//     ⇒ 失败不在依赖解析（dlopen 失败根因排除 @rpath/libMoltenVK 缺失说）。
//   · LC_BUILD_VERSION platform=2(macOS) minos=14.0.0 sdk=18.5.0，无
//     LC_CODE_SIGNATURE —— 与内置 libOSMesa.8.dylib（platform=2/macOS、
//     同样无签名、随包 Frameworks，装机 latestlog 实证恒可加载）结构同源。
//   · 两者唯一差异 = 装载路径（数据容器 Documents vs app bundle
//     Frameworks）与 retag pass 是否经手。
//
// htus71C 全程零 Task107 重标签日志 ⇒ 插件文件从未被
// PLPatchMachOPlatformForFile 处理过：内置 Frameworks 路径不走
// shouldUseDyldBypass 分支（零日志自洽）、Java runtime 库 platform=iOS
// 早退（零日志自洽），唯独插件这条"home 目录 + macOS platform + 无签名"
// 组合若进了 retag pass 必落 "retagged unsigned lib, no signature to
// rebuild" 告警行——缺席 = retag pass 对该路径未生效（realpath-HOME 错配
// 或 fd 打开失败一类，hook 侧静默 return NO）。
//
// 修复三板斧（本文件 + main_hook.m 双落点）：
//   ① retag pass 强制补跑 + 依赖预载（ame495_preflightPluginDylibs）：
//      显式调用 PLPatchMachOPlatformForFile（hook 侧 realpath/HOME 错配时
//      在此兜住），随后插件目录全部 .dylib + 主 dylib 依赖名命中的内置
//      Frameworks dylib 逐个 dlopen——句柄常驻静态表（绝不 dlclose，避免
//      卸载后重载竞态），LWJGL 后续 dlopen 按规范路径/inode 去重直返缓存
//      句柄，GL.create 走通。
//   ② 发射前自探（ame495_probeDlopenEndpoints）：双 endpoint（fishhook
//      捕获的 orig_dlopen + dlsym(RTLD_NEXT,"dlopen") 真身）各试一次，
//      失败逐条 NSLog dlerror/errno/文件大小/sha8/Mach-O 头摘要——dyld
//      拒载必设错误串，error=null 形状的取证在此补齐；probe 先 RTLD_NOW
//      （严格验证）失败再 RTLD_LAZY（LWJGL 同语义）终审，防 NOW 误杀
//      惰性符号形态。
//   ③ 回退链（插件块调用点）：自探失败 = 本会话回落内置 Mesa25 osm 档
//      （RENDERER_NAME_VK_ZINK = libOSMesa.8.dylib，随包恒在）继续启动，
//      绝不 abort；NMToast 一次性明示 + 日志留档；用户已选插件偏好不丢
//      （仅本会话改道——Task493 P0-1 "osm 装载失败信号化+zink 回落" 判例
//      的启动器侧前置版）。
// ═════════════════════════════════════════════════════════════════════
// main_hook.m fishhook 捕获的原生 dlopen（init_hookFunctions rebindings；
// 非静态全局，extern 引用合法）
extern void *(*orig_dlopen)(const char *path, int mode);

/// ★Task495-A：预载句柄常驻表（绝不 dlclose——dlclose 卸载后 LWJGL 重载
/// 会重新走完整校验链，恰好复刻病历；常驻 = 后续 dlopen 全部命中去重快路径）
static void *ame495_preloadHandles[16];
static int ame495_preloadCount = 0;

/// ★Task495-A：Mach-O 头摘要取证（fat/thin → LC_BUILD_VERSION platform/
/// minos/sdk + LC_ID_DYLIB install name + LC_LOAD_DYLIB 依赖名列表；非系统
/// 依赖收集进 ame495_outDeps 供预载 pass 命中内置 Frameworks）。摘要同时
/// 以 NSLog 落盘（返回值 = 单行摘要字符串，失败返回 nil）。
static NSString *ame495_readMachOSummary(const char *ame495_path,
                                         NSMutableArray<NSString *> *ame495_outDeps) {
    FILE *ame495_f = fopen(ame495_path, "rb");
    if (!ame495_f) return nil;
    uint32_t ame495_hdr[8];
    if (fread(ame495_hdr, sizeof(uint32_t), 8, ame495_f) != 8) { fclose(ame495_f); return nil; }
    uint32_t ame495_magic = ame495_hdr[0];
    uint32_t ame495_ncmds = 0, ame495_sizeofcmds = 0;
    long ame495_lcOff = 32;   // MH_MAGIC_64 头定长 32
    BOOL ame495_thin = NO;
    if (ame495_magic == 0xfeedfacf) {
        // thin arm64：ncmds=hdr[5], sizeofcmds=hdr[6]
        ame495_ncmds = ame495_hdr[5];
        ame495_sizeofcmds = ame495_hdr[6];
        ame495_thin = YES;
    } else if (ame495_magic == 0xbebafeca || ame495_magic == 0xcafebabe) {
        // FAT（大端 fat_header）：nfat_arch = hdr[4]（BE）；取第一个 arm64 切片。
        // 注：字节序用手写 bswap32（OSSwapBigToHostInt32 需 libkern 头链，
        // 本文件未引入——__builtin_bswap32 同语义零依赖）。
        uint32_t ame495_nfat = __builtin_bswap32(ame495_hdr[4]);
        BOOL ame495_found = NO;
        for (uint32_t ame495_i = 0; ame495_i < ame495_nfat && ame495_i < 8 && !ame495_found; ame495_i++) {
            uint32_t ame495_farch[5];
            if (fread(ame495_farch, sizeof(uint32_t), 5, ame495_f) != 5) break;
            uint32_t ame495_cputype = __builtin_bswap32(ame495_farch[0]);
            uint32_t ame495_offset  = __builtin_bswap32(ame495_farch[2]);
            uint32_t ame495_size    = __builtin_bswap32(ame495_farch[3]);
            if (ame495_cputype == 0x0100000c /* CPU_TYPE_ARM64 */) {
                ame495_lcOff = (long)ame495_offset + 32;
                // 读切片 mach_header_64 的 ncmds(+16)/sizeofcmds(+20)
                uint32_t ame495_sh[2];
                fseek(ame495_f, (long)ame495_offset + 16, SEEK_SET);
                if (fread(ame495_sh, sizeof(uint32_t), 2, ame495_f) == 2) {
                    ame495_ncmds = ame495_sh[0];
                    ame495_sizeofcmds = ame495_sh[1];
                    ame495_found = YES;
                }
                (void)ame495_size;
            }
        }
        if (!ame495_found) { fclose(ame495_f); return @"fat(no arm64 slice)"; }
    } else {
        fclose(ame495_f);
        return [NSString stringWithFormat:@"unknown magic 0x%08x", ame495_magic];
    }
    if (ame495_ncmds == 0 || ame495_ncmds > 4096 || ame495_sizeofcmds == 0 || ame495_sizeofcmds > (64u << 20)) {
        fclose(ame495_f);
        return @"malformed header";
    }
    uint8_t *ame495_lc = (uint8_t *)malloc(ame495_sizeofcmds);
    if (!ame495_lc) { fclose(ame495_f); return nil; }
    fseek(ame495_f, ame495_lcOff, SEEK_SET);
    size_t ame495_got = fread(ame495_lc, 1, ame495_sizeofcmds, ame495_f);
    fclose(ame495_f);
    if (ame495_got != ame495_sizeofcmds) { free(ame495_lc); return @"truncated load commands"; }

    uint32_t ame495_platform = 0, ame495_minos = 0, ame495_sdk = 0;
    NSString *ame495_installName = nil;
    size_t ame495_pos = 0;
    for (uint32_t ame495_i = 0; ame495_i < ame495_ncmds && ame495_pos + 8 <= ame495_sizeofcmds; ame495_i++) {
        uint32_t ame495_cmd, ame495_cmdsize;
        memcpy(&ame495_cmd, ame495_lc + ame495_pos, 4);
        memcpy(&ame495_cmdsize, ame495_lc + ame495_pos + 4, 4);
        if (ame495_cmdsize < 8 || ame495_pos + ame495_cmdsize > ame495_sizeofcmds) break;
        if (ame495_cmd == 0x32 /* LC_BUILD_VERSION */ && ame495_cmdsize >= 24) {
            memcpy(&ame495_platform, ame495_lc + ame495_pos + 8, 4);
            memcpy(&ame495_minos, ame495_lc + ame495_pos + 12, 4);
            memcpy(&ame495_sdk, ame495_lc + ame495_pos + 16, 4);
        } else if ((ame495_cmd == 0x0d /* LC_ID_DYLIB */ || ame495_cmd == 0x0c /* LC_LOAD_DYLIB */) &&
                   ame495_cmdsize >= 24) {
            uint32_t ame495_nameOff;
            memcpy(&ame495_nameOff, ame495_lc + ame495_pos + 8, 4);
            if (ame495_nameOff > 0 && ame495_nameOff < ame495_cmdsize) {
                const char *ame495_nm = (const char *)(ame495_lc + ame495_pos + ame495_nameOff);
                size_t ame495_nmMax = ame495_cmdsize - ame495_nameOff;
                if (memchr(ame495_nm, '\0', ame495_nmMax)) {
                    NSString *ame495_dep = [NSString stringWithUTF8String:ame495_nm];
                    if (ame495_cmd == 0x0d) {
                        ame495_installName = ame495_dep;
                    } else if (ame495_outDeps &&
                               ![ame495_dep hasPrefix:@"/usr/lib/"] &&
                               ![ame495_dep hasPrefix:@"/System/Library/"]) {
                        [ame495_outDeps addObject:ame495_dep];   // 非系统依赖（@rpath/… 或绝对路径）
                    }
                }
            }
        }
        ame495_pos += ame495_cmdsize;
    }
    free(ame495_lc);
    // ★Task495-r2：块指针显式类型（原 NSString * 直接收块字面量 = CI
    //   Build for ios 真红 "initializing 'NSString *__strong' with an
    //   expression of incompatible type 'NSString *(^)(uint32_t)'"）。
    NSString *(^ame495_ver)(uint32_t) = ^NSString *(uint32_t ame495_v) {
        return [NSString stringWithFormat:@"%u.%u.%u", (ame495_v >> 16) & 0xffff, (ame495_v >> 8) & 0xff, ame495_v & 0xff];
    };
    NSString *ame495_summary = [NSString stringWithFormat:@"%@ plat=%u(minos=%@ sdk=%@) id=%@ ncmds=%u",
                                ame495_thin ? @"thin-arm64" : @"fat-arm64",
                                ame495_platform, ame495_ver(ame495_minos), ame495_ver(ame495_sdk),
                                ame495_installName ?: @"<none>", ame495_ncmds];
    NSLog(@"[Task495-A] Mach-O summary %@: %@", ame495_path, ame495_summary);
    return ame495_summary;
}

/// ★Task495-A：双 endpoint dlopen 探针——先 fishhook 捕获的原生 dlopen
/// （orig_dlopen），失败再 dlsym(RTLD_NEXT,"dlopen") 真身（hooked_dlopen
/// bypass 分支同款 endpoint）。每次失败 NSLog dlerror/errno（dlerror 消息
/// 一次性，本层读走必须本层转记）。成功返回句柄（调用方负责常驻保留）。
static void *ame495_probeDlopenEndpoints(const char *ame495_path, int ame495_mode,
                                         NSString *ame495_tag) {
    void *ame495_h = orig_dlopen(ame495_path, ame495_mode);
    if (ame495_h) {
        NSLog(@"[Task495-A] %@ dlopen OK via orig_dlopen (%s, mode=0x%x) handle=%p", ame495_tag, ame495_path, ame495_mode, ame495_h);
        return ame495_h;
    }
    const char *ame495_err = dlerror();
    NSLog(@"[Task495-A] %@ dlopen FAILED via orig_dlopen (%s, mode=0x%x): dlerror=%s errno=%d", ame495_tag, ame495_path, ame495_mode, ame495_err ?: "(null)", errno);
    static void *(*ame495_sys)(const char *, int);
    if (!ame495_sys) ame495_sys = (void *(*)(const char *, int))dlsym(RTLD_NEXT, "dlopen");
    if (ame495_sys) {
        ame495_h = ame495_sys(ame495_path, ame495_mode);
        if (ame495_h) {
            NSLog(@"[Task495-A] %@ dlopen OK via sys_dlopen(RTLD_NEXT) (%s) handle=%p", ame495_tag, ame495_path, ame495_h);
            return ame495_h;
        }
        ame495_err = dlerror();
        NSLog(@"[Task495-A] %@ dlopen FAILED via sys_dlopen(RTLD_NEXT) (%s): dlerror=%s errno=%d", ame495_tag, ame495_path, ame495_err ?: "(null)", errno);
    }
    return NULL;
}

/// ★Task495-A：预载单个 dylib（probe 成功即入常驻表）。返回 probe 结果。
static BOOL ame495_preloadDylib(const char *ame495_path, NSString *ame495_tag) {
    if (!ame495_path || ame495_path[0] == '\0') return NO;
    void *ame495_h = ame495_probeDlopenEndpoints(ame495_path, RTLD_NOW | RTLD_GLOBAL, ame495_tag);
    if (!ame495_h) {
        // RTLD_NOW 严格档失败 → RTLD_LAZY 复验（LWJGL MacOSXLibraryDL 同语义；
        // 防 NOW 对惰性解析符号的误杀——病历主探针必须与 LWJGL 同形）
        NSLog(@"[Task495-A] %@ RTLD_NOW failed -- retrying RTLD_LAZY (LWJGL-equivalent semantics)", ame495_tag);
        ame495_h = ame495_probeDlopenEndpoints(ame495_path, RTLD_LAZY | RTLD_GLOBAL, ame495_tag);
    }
    if (ame495_h && ame495_preloadCount < (int)(sizeof(ame495_preloadHandles) / sizeof(ame495_preloadHandles[0]))) {
        ame495_preloadHandles[ame495_preloadCount++] = ame495_h;
    }
    return ame495_h != NULL;
}

// ★Task510 preflight 挂死分型（0=无 1=step②解析 2=dlopen 家族）——verdict
//   分型落账与下一份冻结日志定界共用：解析挂死即时持久判决（次起零探针），
//   dlopen 家族超时由外层落账（Task508 inflight-stale 语义保形）。
static NSInteger ame510_pfHangKind = 0;

/// ★Task510 step② 有界解析（8s 内嵌看门狗）：ame495_readMachOSummary 循环体
///   本身有界（ncmds≤4096 / sizeofcmds≤64MB / pos+=cmdsize≥8）静态无死路，
///   但装机 da5b23a 判例（Dec 12 19:23 latestlog.old）：step② begin 后零回
///   执直落 35s 外层看门狗——冻结点无法分型。有界包装 = 解析挂死与 dlopen
///   挂死当场分型：解析挂死即跳 ③④ 直接回落（孤儿线程不再陪跑 27s）。
///   done 三态防 fopen 失败 nil 被误判为挂死。超时留孤儿在解析体里（dyld
///   锁无关，Task508 探测判例自洽），回落链照常发射。
static NSString *ame510_readMachOSummaryBounded(const char *ame510_path,
                                                NSMutableArray<NSString *> *ame510_outDeps,
                                                BOOL *ame510_outHung) {
    if (ame510_outHung) *ame510_outHung = NO;
    dispatch_semaphore_t ame510_sem = dispatch_semaphore_create(0);
    __block NSString *ame510_res = nil;
    __block BOOL ame510_done = NO;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        ame510_res = ame495_readMachOSummary(ame510_path, ame510_outDeps);
        ame510_done = YES;
        dispatch_semaphore_signal(ame510_sem);
    });
    if (dispatch_semaphore_wait(ame510_sem,
                                dispatch_time(DISPATCH_TIME_NOW, (int64_t)8 * NSEC_PER_SEC)) != 0
        && !ame510_done) {
        if (ame510_outHung) *ame510_outHung = YES;
        ame510_pfHangKind = 1;
        return nil;
    }
    return ame510_res;
}

/// ★Task510 主探针 LAZY 先行：LWJGL MacOSXLibraryDL 实装语义 = RTLD_LAZY；
/// 旧 NOW|GLOBAL 先行档把全量符号绑定风暴前移到探针（Mesa 26 大库挂死家族
/// 嫌疑档）。LAZY = 与游戏实读同形，NOW 退居复验（LAZY 失败才升档）。
static BOOL ame510_preloadDylibLazyFirst(const char *ame510_path, NSString *ame510_tag) {
    if (!ame510_path || ame510_path[0] == '\0') return NO;
    void *ame510_h = ame495_probeDlopenEndpoints(ame510_path, RTLD_LAZY | RTLD_GLOBAL, ame510_tag);
    if (!ame510_h) {
        NSLog(@"[Task510] %@ RTLD_LAZY failed -- retrying RTLD_NOW (strict bind verification)", ame510_tag);
        ame510_h = ame495_probeDlopenEndpoints(ame510_path, RTLD_NOW | RTLD_GLOBAL, ame510_tag);
    }
    if (ame510_h && ame495_preloadCount < (int)(sizeof(ame495_preloadHandles) / sizeof(ame495_preloadHandles[0]))) {
        ame495_preloadHandles[ame495_preloadCount++] = ame510_h;
    }
    return ame510_h != NULL;
}

/// ★Task495-A：插件会话发射前自探 + 依赖预载 pass。
///   ① PLPatchMachOPlatformForFile 强制补跑（hook 侧 realpath/HOME 错配时
///      在此兜住 retag+ad-hoc 重签；平台已匹配时内部早退，幂等）。
///   ② 主 dylib Mach-O 解析：非系统依赖名命中序——插件目录同名 → 内置
///      Frameworks 同名（名命中即预载，依赖先行）。
///   ③ 插件目录全部 .dylib 逐个预载（覆盖运行时 dlopen 形态的伴生库）。
///   ④ 主 dylib 终探（先 NOW 后 LAZY 双档，见 ame495_preloadDylib）。
/// 返回 YES = 主 dylib 已装载（句柄常驻，LWJGL dlopen 将去重命中）；
/// 返回 NO = 全 endpoint 失败（ame495_outError 携带主探针失败摘要，调用方
/// 走内置 osm 回退链）。
static BOOL ame495_preflightPluginDylibs(NSString *ame495_dir, NSString *ame495_mainDylib,
                                         NSString **ame495_outError) {
    const char *ame495_main = ame495_mainDylib.UTF8String;
    if (!ame495_main || ame495_main[0] == '\0') {
        if (ame495_outError) *ame495_outError = @"main dylib path empty";
        return NO;
    }
    // ① retag pass 强制补跑（幂等；结果仅日志取证——YES=patched/NO=早退或失败）
    BOOL ame495_retagged = PLPatchMachOPlatformForFile(ame495_main);
    NSLog(@"[Task495-A] retag pass on %@ -> %d (NO = platform already matched / fd or realpath failed; see Task107 lines above)", ame495_mainDylib, ame495_retagged);

    // ② 主 dylib 依赖解析 + ③ 目录伴生库枚举
    NSMutableArray<NSString *> *ame495_deps = [NSMutableArray array];
    // ★Task507 分步取证锚（冻结病历 latestlog.old.txt 02:05 判例：retag 后零
    //   dep/sibling/dlerror 日志，冻结点无法定界）——后续冻结报告可精确到步。
    NSLog(@"[Task507] preflight step② Mach-O parse begin (%@)", ame495_mainDylib.lastPathComponent);
    CFAbsoluteTime ame508_t0 = CFAbsoluteTimeGetCurrent();
    // ★Task510：解析有界化（8s）+ 挂死分型——超时即跳 ③④ 直接回落
    BOOL ame510_parseHung = NO;
    NSString *ame508_summary = ame510_readMachOSummaryBounded(ame495_main, ame495_deps, &ame510_parseHung);
    if (ame510_parseHung) {
        NSLog(@"[Task510] preflight step② PARSE HANG (>8s bounded, orphan left in parse body) -- skip step③④, divert to builtin fallback now");
        if (ame495_outError) *ame495_outError = @"step② Mach-O parse hang (>8s bounded)";
        return NO;
    }
    NSLog(@"[Task508] preflight step② done: summary=%@ deps=%lu (%.0fms)",
          ame508_summary ?: @"<nil>", (unsigned long)ame495_deps.count,
          (CFAbsoluteTimeGetCurrent() - ame508_t0) * 1000.0);
    NSString *ame495_fwDir = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"Frameworks"];
    // 依赖先行：插件目录同名优先，未命中落内置 Frameworks 同名
    for (NSString *ame495_dep in ame495_deps) {
        NSString *ame495_base = ame495_dep.lastPathComponent;
        NSString *ame495_cand1 = [ame495_dir stringByAppendingPathComponent:ame495_base];
        NSString *ame495_cand2 = [ame495_fwDir stringByAppendingPathComponent:ame495_base];
        NSString *ame495_pick = nil;
        if ([fm fileExistsAtPath:ame495_cand1]) ame495_pick = ame495_cand1;
        else if ([fm fileExistsAtPath:ame495_cand2]) ame495_pick = ame495_cand2;
        if (ame495_pick) {
            NSLog(@"[Task495-A] dep preload hit: %@ (from LC_LOAD_DYLIB %@)", ame495_pick, ame495_dep);
            (void)ame495_preloadDylib(ame495_pick.UTF8String, @"dep");
        } else {
            NSLog(@"[Task495-A] dep %@ not resolvable (plugin dir + builtin Frameworks both miss) -- main probe will carry the authoritative dyld verdict", ame495_dep);
        }
    }
    // 目录伴生库（运行时 dlopen 形态，如随包 MoltenVK；主 dylib 自身排除）
    NSArray<NSString *> *ame495_children = [fm contentsOfDirectoryAtPath:ame495_dir error:nil];
    int ame508_preloadBefore = ame495_preloadCount;
    NSLog(@"[Task508] preflight step③ sibling enumeration: %lu candidates",
          (unsigned long)ame495_children.count);
    for (NSString *ame495_child in [ame495_children sortedArrayUsingSelector:@selector(compare:)]) {
        if (![ame495_child hasSuffix:@".dylib"]) continue;
        if ([ame495_child isEqualToString:ame495_mainDylib.lastPathComponent]) continue;
        NSString *ame495_full = [ame495_dir stringByAppendingPathComponent:ame495_child];
        NSLog(@"[Task495-A] sibling dylib preload: %@", ame495_full);
        (void)ame495_preloadDylib(ame495_full.UTF8String, @"sibling");
    }
    NSLog(@"[Task508] preflight step③ done: preloaded=%d (%.0fms)",
          ame495_preloadCount - ame508_preloadBefore,
          (CFAbsoluteTimeGetCurrent() - ame508_t0) * 1000.0);
    // ④ 主 dylib 终探（ame495_preloadDylib 内含 NOW→LAZY 双档 + 双 endpoint）
    struct stat ame495_st;
    NSString *ame495_sizeInfo = (stat(ame495_main, &ame495_st) == 0)
        ? [NSString stringWithFormat:@"size=%lld", (long long)ame495_st.st_size] : @"size=?";
    // ★Task507 分步取证锚④：主探针 dlopen（★Task510 改 LAZY 先行，LWJGL 同形）
    NSLog(@"[Task507] preflight step④ main dlopen probe begin (%@, LAZY|GLOBAL→NOW|GLOBAL)", ame495_sizeInfo);
    if (ame510_preloadDylibLazyFirst(ame495_main, @"main")) {
        NSLog(@"[Task495-A] plugin main dylib PRELOADED and handle kept (%@) -- LWJGL dlopen will dedupe by inode; GL.create clear", ame495_sizeInfo);
        NSLog(@"[Task508] preflight step④ done (%.0fms since step② begin): main handle kept", (CFAbsoluteTimeGetCurrent() - ame508_t0) * 1000.0);
        return YES;
    }
    if (ame495_outError) {
        *ame495_outError = [NSString stringWithFormat:@"dlopen failed on all endpoints (%@, see [Task495-A] dlerror/errno lines above)", ame495_sizeInfo];
    }
    return NO;
}

/// ★Task507 preflight 看门狗（mclo.gs latestlog.old.txt 02:05 zink26 冻结判例）：
///   dlopen(libOSMesa26.dylib, RTLD_NOW|RTLD_GLOBAL) 在 Mesa 静态初始化里永久
///   挂死（retag 已打、dep/sibling/dlerror 零日志、preflight OK/FAILED 行永不
///   出现、启动线程卡死在 RENDERER 导出之前，UI 仍响应 >62s）。旧设计只防
///   「失败」不防「挂死」。修法：preflight 整体下沉侧队列，启动线程带
///   35s 壁钟上限等待；超时 = 视同失败 → 走既有 Task495-A 回落链（内置
///   Mesa25 osm 档 + toast + 用户偏好不丢）。孤儿侧线程若事后完成 dlopen，
///   句柄照常常驻（ame495_preloadHandles 仅本链写入，无跨线程读者，安全）；
///   若事后果真 dyld 锁挂死，回落会话将在 JVM 侧 GL.create 处给出清晰日志
///   终点（好于启动链无声冻结）。
/// ★Task508 verdict 缓存 + dyld 毒锁探测辅助（preflight 挂死档案化）：
///   key = "ame508.pf.{verdict,inflight}.<lastPathComponent>-<size>.<代际>"
///   （size 入键而非 mtime——retag pass 会原地补平台位改 mtime，mtime 入键则判决永失配；
///   重装/换文件 size 变化自动出新探 + 衰减双保险；
///   ★Task512 代际后缀 = 探针策略换代旧判决永失配，见 ame512_pfGen）。
///   verdict 值 = "ok" | "hang:<unixts>" | "parsehang:<unixts>"（Task511 分型）；
///   inflight 值 = "<unixts>"（进程死于探针途中时残留 >120s 即视同 hang——
///   探针永不完成 = 孤儿线程永持 dyld 锁家族）。

/// ★Task512 探针代际绑定（pf1=NOW-first Task507~509 判决面 / pf2=LAZY-first
///   Task510 / pf3=LAZY-first+衰减重定 Task512）。判例（Dec 13 装机
///   f205407 latestlog line245）：NOW 时代写下的 libOSMesa26.dylib hang 判决
///   在 LAZY 时代继续生效 = 用户两轮复诉「zink26 加载失败」而探针从未重跑
///   （同代 mobileglues 探针 mode=0x9 LAZY|GLOBAL 一次成功 = 新策略无恙
///   实锤）。key 携代际后缀 = 代际更替旧判决永失配，装机存量 hang 不再连坐。
static NSString *const ame512_pfGen = @"pf3";

static NSString *ame508_pfVerdictKey(NSString *ame508_path) {
    struct stat ame508_st;
    NSString *ame508_id = ame508_path.lastPathComponent;
    if (ame508_path.fileSystemRepresentation &&
        stat(ame508_path.fileSystemRepresentation, &ame508_st) == 0) {
        ame508_id = [NSString stringWithFormat:@"%@-%lld",
                     ame508_id, (long long)ame508_st.st_size];
    }
    return ame508_id;
}

static NSString *ame508_pfPrefGet(NSString *ame508_key) {
    return [[NSUserDefaults standardUserDefaults] stringForKey:ame508_key];
}

static void ame508_pfPrefSet(NSString *ame508_key, NSString *ame508_val) {
    NSUserDefaults *ame508_d = [NSUserDefaults standardUserDefaults];
    if (ame508_val) [ame508_d setObject:ame508_val forKey:ame508_key];
    else [ame508_d removeObjectForKey:ame508_key];
}

/// ★Task508 dyld 毒锁探测：孤儿 probe 线程若卡死在 dlopen 的 Mesa 静态初始
///   化器内 = dyld runtime lock 被无限期持有 —— 本进程后续一切 dlopen（内置
///   osm 回落、LWJGL 链、JVM 自身库链）必连环冻死。5s 探 libz.1 缓存命中路
///   （已载图快速返回仍需短暂过锁 = 有效探针）；超时 = 毒锁实锤。
static BOOL ame508_dyldLockAlive(void) {
    dispatch_semaphore_t ame508_sem = dispatch_semaphore_create(0);
    __block BOOL ame508_ok = NO;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        void *ame508_h = dlopen("/usr/lib/libz.1.dylib", RTLD_LAZY | RTLD_LOCAL);
        ame508_ok = (ame508_h != NULL);
        if (ame508_h) dlclose(ame508_h);
        dispatch_semaphore_signal(ame508_sem);
    });
    BOOL ame508_got = dispatch_semaphore_wait(ame508_sem,
        dispatch_time(DISPATCH_TIME_NOW, (int64_t)5 * NSEC_PER_SEC)) == 0;
    return ame508_got && ame508_ok;
}

static BOOL ame495_preflightWithWatchdog(NSString *ame507_dir, NSString *ame507_mainDylib,
                                         NSString **ame507_outError) {
    // ★Task508 档案化判决缓存（判例：Dec 12 latestlog e285e63 —— Task507
    //   看门狗已把探针下沉侧队列，但超时后回落链仍撞孤儿线程持有的 dyld
    //   全局锁：「35s 后永远未响应」家族。修法三层：①verdict 缓存——
    //   hang/inflight-stale 即零 dlopen 跳探（本会话回落发射在干净 dyld 上，
    //   次起零延迟）；②超时后 dyld 毒锁探测——毒锁 = 判决落账 + 干净
    //   exit(0)（绝不带毒会话发射，下次启动判决缓存直落回落）；③探针完成
    //   侧同步落判决（成功=ok，fast-fail 清账可重试——dyld 拒载非挂死）。
    NSString *ame508_id = ame508_pfVerdictKey(ame507_mainDylib);
    // ★Task512 key 携探针代际后缀（pf3）——pf1/pf2 时代判决失配自然过期
    NSString *ame508_vkey = [NSString stringWithFormat:@"ame508.pf.verdict.%@.%@", ame508_id, ame512_pfGen];
    NSString *ame508_ikey = [NSString stringWithFormat:@"ame508.pf.inflight.%@.%@", ame508_id, ame512_pfGen];
    time_t ame508_now = time(NULL);
    NSString *ame508_verdict = ame508_pfPrefGet(ame508_vkey);
    if (ame508_verdict && ![ame508_verdict hasPrefix:@"ok"]) {
        // ★Task511 分型衰减 + ★Task512 hang 衰减重定：parsehang（step② 文件
        //   IO 挂死，无 dyld 锁面）10 分钟重试；dlopen 家族 hang 7 天 → 30 分钟
        //   ——pf2/pf3（LAZY-first）代际零实锤 hang（两轮复诉均为缓存拦截未触
        //   探针；同代 mobileglues LAZY 探针一次成功），真 hang 也有 30 分钟
        //   自愈面（最坏代价 = 半小时一次 35s 看门狗 + 毒锁守卫，绝不再
        //   「加载失败」一周连坐）。inflight-stale 仍按 hang 落账。
        long long ame508_ts = 0;
        BOOL ame511_parseKind = [ame508_verdict hasPrefix:@"parsehang:"];
        sscanf(ame508_verdict.UTF8String,
               ame511_parseKind ? "parsehang:%lld" : "hang:%lld", &ame508_ts);
        long long ame511_decay = ame511_parseKind ? 600 : 1800;
        if (ame508_now - (time_t)ame508_ts > ame511_decay) {
            NSLog(@"[Task511] preflight %s verdict decayed (%llds > %llds cap) -- probe will be retried this session",
                  ame511_parseKind ? "parse-hang" : "hang",
                  (long long)(ame508_now - (time_t)ame508_ts), ame511_decay);
            ame508_pfPrefSet(ame508_vkey, nil);
            ame508_verdict = nil;
        }
    }
    NSString *ame508_inflight = ame508_pfPrefGet(ame508_ikey);
    if (ame508_inflight) {
        long long ame508_its = 0;
        sscanf(ame508_inflight.UTF8String, "%lld", &ame508_its);
        if (ame508_now - (time_t)ame508_its > 120) {
            NSLog(@"[Task508] stale inflight marker (%llds old, prior session died mid-probe) -- recording hang verdict",
                  (long long)(ame508_now - (time_t)ame508_its));
            ame508_pfPrefSet(ame508_vkey, [NSString stringWithFormat:@"hang:%lld", (long long)ame508_now]);
            ame508_verdict = [NSString stringWithFormat:@"hang:%lld", (long long)ame508_now];
        }
    }
    if (ame508_verdict && ![ame508_verdict hasPrefix:@"ok"]) {
        NSLog(@"[Task511] preflight verdict cache HIT (%s) for %@ -- probe SKIPPED entirely (zero dlopen, clean dyld lock) -- builtin Mesa25 osm fallback engages this session (plugin preference kept)",
              [ame508_verdict hasPrefix:@"parsehang:"] ? "parsehang" : "hang",
              ame507_mainDylib.lastPathComponent);
        if (ame507_outError) *ame507_outError = @"prior hang verdict (Task508 cache) -- probe skipped";
        return NO;
    }
    ame508_pfPrefSet(ame508_ikey, [NSString stringWithFormat:@"%lld", (long long)ame508_now]);
    __block BOOL ame507_ok = NO;
    __block NSString *ame507_err = nil;
    dispatch_semaphore_t ame507_sem = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @try {
            ame507_ok = ame495_preflightPluginDylibs(ame507_dir, ame507_mainDylib, &ame507_err);
        } @catch (NSException *ame507_e) {
            ame507_ok = NO;
            ame507_err = [NSString stringWithFormat:@"preflight exception: %@", ame507_e.name];
        }
        // ★Task508 探针完成侧判决落账（超时后迟到的完成同点生效：inflight
        //   清账 + verdict 补记——孤儿若事后真完成，下一次启动不再误判 hang）
        //   ★Task510 分型落账：解析挂死（ame510_pfHangKind==1）持久判决，
        //   次起零探针直落回落；其余失败保形 fast-fail 清账可重试。
        ame508_pfPrefSet(ame508_ikey, nil);
        if (ame507_ok) {
            ame508_pfPrefSet(ame508_vkey, @"ok");
        } else if (ame510_pfHangKind == 1) {
            // ★Task511：解析挂死改记 parsehang（10 分钟衰减重试）
            //   —— 解析是纯文件 IO（有界循环体），无 dyld 锁面；环境性停顿
            //   （容器逐出/IO 拥塞）不该把插件禁用一周。同会话照常回落，
            //   下次启动重探；dlopen 家族 hang ★Task512 衰减重定 30 分钟
            //   （pf3 代际零实锤，见 ame512_pfGen 注）。
            NSLog(@"[Task511] parse-hang verdict recorded (parsehang, 10-min decay retry) for %@", ame507_mainDylib.lastPathComponent);
            ame508_pfPrefSet(ame508_vkey, [NSString stringWithFormat:@"parsehang:%lld", (long long)time(NULL)]);
            [[NSUserDefaults standardUserDefaults] synchronize];
        } else {
            ame508_pfPrefSet(ame508_vkey, nil);
        }
        dispatch_semaphore_signal(ame507_sem);
    });
    dispatch_time_t ame507_deadline = dispatch_walltime(DISPATCH_TIME_NOW,
                                                       (int64_t)35 * NSEC_PER_SEC);
    if (dispatch_semaphore_wait(ame507_sem, ame507_deadline) != 0) {
        // ★Task510 分型：能走到外层超时 = 挂死点不在 step② 解析（有界化已把
        //   解析挂死拦截在 8s）= dlopen 家族（dep/sibling/main probe），落 kind=2。
        if (ame510_pfHangKind == 0) ame510_pfHangKind = 2;
        NSLog(@"[Task507] plugin preflight WATCHDOG timeout (35s) -- preflight of %@ stuck (kind=step%d; see step② done/③/④ anchors above for the split); "
              @"diverting to builtin Mesa25 osm via Task495-A fallback chain (orphan probe thread left behind)",
              ame507_mainDylib, (int)ame510_pfHangKind);
        // ★Task508 毒锁分诊：毒锁 = 判决落账 + 干净退出（下一启判决缓存零
        //   延迟回落）；非毒（孤儿卡在非 dyld 资源上）= 本会话照常回落发射。
        if (!ame508_dyldLockAlive()) {
            NSLog(@"[Task508] dyld lock POISONED by orphan probe thread -- hang verdict persisted, exiting cleanly this session (never launch a poisoned session; next launch falls back instantly via verdict cache)");
            ame508_pfPrefSet(ame508_vkey, [NSString stringWithFormat:@"hang:%lld", (long long)time(NULL)]);
            [[NSUserDefaults standardUserDefaults] synchronize];
            sleep(1);
            exit(0);
        }
        NSLog(@"[Task508] dyld lock alive (orphan stuck on non-dyld resource) -- builtin fallback may proceed on this session");
        if (ame507_outError) *ame507_outError = @"preflight watchdog timeout (dlopen stuck >35s)";
        return NO;
    }
    if (ame507_outError) *ame507_outError = ame507_err;
    return ame507_ok;
}

void init_loadCustomJvmFlags(int* argc, const char** argv) {
    // ★ Task255（清单 11）：JVM 预设 custom 档的自定义参数注入。
    //   java.jvm_preset=custom 时，java.jvm_preset_custom_args 的内容与
    //   javaArgs 同链注入（同 purge 规则：Xms/Xmx/d32/d64 由启动器内存
    //   分配体系独占，用户侧重复指定会被忽略并记日志）。
    static NSMutableArray<NSString *> *retainedCustomFlags = nil;
    if (retainedCustomFlags == nil) {
        retainedCustomFlags = [NSMutableArray array];
    }
    // 注意：不清空 retainedCustomFlags，因为 launchJava 在进程生命周期内只调用一次。
    // 如果未来变为可多次调用，需要在调用前清空。

    void (^ame255_pushFlag)(NSString *) = ^(NSString *jvmarg) {
        if (jvmarg.length == 0) return;
        NSArray *argsToPurge = @[@"Xms", @"Xmx", @"d32", @"d64"];
        for (NSString *argToPurge in argsToPurge) {
            if ([jvmarg hasPrefix:argToPurge]) {
                NSLog(@"[JavaLauncher] Ignored JVM flag: -%@", jvmarg);
                return;
            }
        }
        if (*argc + 1 >= 1000) {
            NSLog(@"[JavaLauncher] Warning: margv reached limit (1000), discarding custom JVM flag: -%@", jvmarg);
            return;
        }
        NSString *flagStr = [@"-" stringByAppendingString:jvmarg];
        [retainedCustomFlags addObject:flagStr];
        ++*argc;
        argv[*argc] = flagStr.UTF8String;
        NSLog(@"[JavaLauncher] Added custom JVM flag: %s", argv[*argc]);
    };

    /* ★ Task256（清单 8）：实例级覆写优先——profile.jvm_preset（版本设置
       页"JVM 预设"行）有值时盖过全局 java.jvm_preset；无键回退全局
       （行为与 Task255 全量一致）。ame256_effectiveJvmPreset 同时供 GC
       注入点复用，两处解析永不漂移。 */
    NSString *ame255_preset = ame256_effectiveJvmPreset();
    BOOL ame255_custom = [ame255_preset isKindOfClass:[NSString class]] &&
                         [ame255_preset isEqualToString:@"custom"];
    if (ame255_custom) {
        NSString *ame255_customArgs = getPrefObject(@"java.jvm_preset_custom_args");
        if ([ame255_customArgs isKindOfClass:[NSString class]] &&
            ame255_customArgs.length > 0) {
            ame255_customArgs = [ame255_customArgs stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            NSLog(@"[JavaLauncher] Task255: JVM preset=custom -- injecting jvm_preset_custom_args");
            for (NSString *arg in [ame255_customArgs componentsSeparatedByString:@" "]) {
                ame255_pushFlag([arg stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]);
            }
        } else {
            NSLog(@"[JavaLauncher] Task255: JVM preset=custom but jvm_preset_custom_args empty (GC tuning skipped, JVM defaults apply)");
        }
    }

    // ★Task429（§11.2 刀口①）：插件 JVM 参数注入 —— AmePluginRuntime 已在
    //   game.starting 前把各插件 manifest "java-inject".jvmFlags 汇总（权限
    //   门 java.inject：声明+授权双闸 fail-closed，ame.super 接管同语义放行）。
    //   插件 flags 与 Task255 custom 档同链同规（ame255_pushFlag：Xms/Xmx/
    //   d32/d64 purge + margv 1000 上限 + retainedCustomFlags 强引用防悬垂）
    //   ——插件间互不感知，JavaLauncher 只消费聚合结果。
    {
        NSArray *ame429_flags = ame429_javaInjectSnapshot()[@"jvmFlags"];
        for (NSString *ame429_flag in ame429_flags) {
            if (![ame429_flag isKindOfClass:[NSString class]]) continue;
            ame255_pushFlag(ame429_flag);
        }
        if (ame429_flags.count > 0) {
            NSLog(@"[Ame429] knife① plugin jvmFlags consumed: %lu item(s)",
                  (unsigned long)ame429_flags.count);
        }
    }

    NSString *jvmargs = [PLProfiles resolveKeyForCurrentProfile:@"javaArgs"];
    if (jvmargs == nil) return;
    // Make the separator happy
    jvmargs = [jvmargs stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    jvmargs = [@" " stringByAppendingString:jvmargs];

    // 关键修复（N3+N4）：retainedCustomFlags 强引用所有自定义 JVM flag 字符串，
    // 防止 [@"-" stringByAppendingString:jvmarg].UTF8String 返回的 C 字符串悬垂。
    //
    // 之前 argv[*argc] = [@"-" stringByAppendingString:jvmarg].UTF8String 直接取临时
    // NSString 的 UTF8String，autoreleased NSString 在 runloop drain 后会释放，
    // 导致 argv 中的指针悬垂。虽然 launchJava 通常在 JVM 启动前不会 drain autoreleasepool，
    // 但这是脆弱的隐式依赖。retainedCustomFlags 作为静态变量，生命周期覆盖整个进程，
    // 保证字符串在 pJLI_Launch 调用期间有效。

    NSLog(@"[JavaLauncher] Reading custom JVM flags");
    for (NSString *arg in [jvmargs componentsSeparatedByString:@" -"]) {
        NSString *jvmarg = [arg stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (jvmarg.length == 0) continue;
        ame255_pushFlag(jvmarg);
    }
}

// 进程内 JVM 只能创建一次（第二次 JLI_Launch 会崩溃）。
// launchJVM 与 launchHeadlessJVM 在调用 JLI_Launch 前都会置位；
// launchJVM 检测到该标记时拒绝再次创建 JVM 并引导用户重启 app。
static BOOL gJvmUsedInProcess = NO;

BOOL JVMUsedInProcess(void) {
    return gJvmUsedInProcess;
}

// Task98：从任意形态的版本 ID 提取 MC 主版本号（年份制口径）。
//
// 病历（2af8c45 装机日志，6c3d49d 构建，MC 26.3 Fabric 整合包 110 mods，
// MG/zink 渲染器无关，iPad Air M4）：版本 ID 是 Fabric 形态
// "fabric-loader-0.19.5-26.3-e4ecd7db"，旧解析按 "." 切分取 parts[0] =
// "fabric-loader-0"（intValue=0）→ 错选 LWJGL 333 → lwjgl-341 集合里的
// lwjgl-sdl.jar（org.lwjgl.sdl.*，MC 26.3 的 NativeLibrariesBootstrap 第五个
// 加载项）不在 classpath → NoClassDefFoundError: org/lwjgl/sdl/SDL →
// "Loading library SDL" 崩溃。此前所有 26.3 装机会话（26.3-pre/rc、zink/MG
// SDL3 基建验证）都是原版形态 ID（"26.3-rc2" 以 "26" 开头），旧解析恰好正确，
// Fabric 整合包首次暴露盲区。
//
// 解析口径（两层，与 ForgeDirectInstaller/ModpackImportService 的年份锚定
// 先例同族，含两处为 LWJGL 选择专门加的防误伤）：
//   1) 1.x 谱系优先短路（返回 1）：命中 "(?:^|[-_])1\.\d" 即认定 1.x 线。
//      既覆盖 "1.20.1"，也覆盖 "fabric-loader-0.19.3-1.20.1-9c2ee306"；更重要
//      的是挡住 "1.20.1-forge-47.3.0" 里 forge 构建号（47.x）被年份正则误读
//      为 >= 26（旧解析对这类 ID 取 parts[0]="1" 同样回落 333，行为不变）。
//   2) 年份制主版本：锚定在串首或 [-_] 之后的两位数字，后随 "." 或 "w"+数字
//      （"(?:^|[-_])(\d{2})(?=[.w])"）：
//        "26.3" → 26；"26.2-rc1" → 26；"26w14a"（快照）→ 26；
//        "fabric-loader-0.19.5-26.3-e4ecd7db" → 26（"-26." 命中）；
//        "25w45a" → 25（<26，放行 333）。
//      [-_] 锚定 + 后随 [.w] 共同排除两类误伤：loader 版本段 "0.19.5" 的 "19"
//      前面是 "."（非锚点）；十六进制哈希段（如 "e4ecd7db"、假想的 "26f3a1b2"）
//      不含 "."，'w' 也绝不出现在十六进制里。
NSInteger ame98_mcMajorFromVersionId(NSString *versionId) {
    if (![versionId isKindOfClass:[NSString class]] || versionId.length == 0) {
        return 0;
    }
    // (1) 1.x 谱系短路。
    NSRegularExpression *legacyRegex = [NSRegularExpression
        regularExpressionWithPattern:@"(?:^|[-_])1\\.\\d" options:0 error:nil];
    if ([legacyRegex firstMatchInString:versionId
                                options:0
                                  range:NSMakeRange(0, versionId.length)]) {
        return 1;
    }
    // (2) 年份制主版本。
    NSRegularExpression *yearRegex = [NSRegularExpression
        regularExpressionWithPattern:@"(?:^|[-_])(\\d{2})(?=[.w])" options:0 error:nil];
    NSTextCheckingResult *match = [yearRegex firstMatchInString:versionId
                                                        options:0
                                                          range:NSMakeRange(0, versionId.length)];
    if (match && match.numberOfRanges >= 2) {
        return [[versionId substringWithRange:[match rangeAtIndex:1]] integerValue];
    }
    return 0;
}

// 解析 profile 的 lwjglVersion 设置为具体的 LWJGL 版本：
//   "333" / "341" -> 原样使用
//   "auto"        -> MC 26.x 及以上用 3.4.1，其余用 3.3.3
//
// MC 26.3 起窗口与键盘系统从 GLFW 迁到 SDL3，只有 3.4.1 带真正的 SDL3 绑定
// （lwjgl-sdl.jar 加载真实 libSDL3），因此 26.x 及以上必须选 341。
// Task98：版本号提取改用 ame98_mcMajorFromVersionId（Fabric/NeoForge/Forge
// 前缀形态的 ID 也能读到真实 MC 主版本，详见其头注释）。
static NSString *ResolveLwjglVersion(NSString *profileValue, NSString *mcVersionId) {
    if ([profileValue isEqualToString:@"333"] || [profileValue isEqualToString:@"341"]) {
        return profileValue;
    }
    NSInteger mcMajor = ame98_mcMajorFromVersionId(mcVersionId);
    if (mcMajor >= 26) {
        NSLog(@"[LWJGLSel] Task98: MC major %ld extracted from version id \"%@\" -> LWJGL 341 (SDL3 bindings)",
              (long)mcMajor, mcVersionId);
        return @"341";
    }
    return @"333";
}

// 把 "libXxx.dylib" 形式的磁盘文件名转成 LWJGL 期望的"裸名"（"Xxx"）。
//
// LWJGL 加载 native 库时（Platform.mapLibraryName 的 macOS 分支）先用正则
//     (?:^|/)lib\w+(?:[.]\d+)*[.]dylib$
// 判断传入的 libname 是否"已经是 dylib 文件名"：是则原样使用，否则交给
// System.mapLibraryName 补 "lib" 前缀与 ".dylib" 后缀。
//
// 问题在 \w 不含连字符：像 "libMobileGL-gles.dylib" 这种带 '-' 的文件名反而不匹配该
// 正则，被当成裸名再补一层 -> "liblibMobileGL-gles.dylib.dylib"，磁盘上没有这个文件，
// 于是 UnsatisfiedLinkError。名字里没有连字符的库（mobileglues / OSMesa.8 / gl4es_114
// / MobileGL / MoltenVK 等）恰好都能匹配，所以长期只有 GLES 这一个库受影响。
//
// 传裸名则一定安全：裸名不以 "lib" 开头，必定不匹配该正则，统一走 System.mapLibraryName
// 补回前缀后缀，结果与磁盘文件名逐字一致，且不依赖文件名里是否有特殊字符。
static NSString *lwjglBareLibName(const char *fileName) {
    if (fileName == NULL) {
        return nil;
    }
    NSString *name = [NSString stringWithUTF8String:fileName];
    // "lib".length == 3，".dylib".length == 6，合计 9。
    if (name.length > 9 && [name hasPrefix:@"lib"] && [name hasSuffix:@".dylib"]) {
        return [name substringWithRange:NSMakeRange(3, name.length - 9)];
    }
    // 不是标准命名（例如别名）就原样返回，保持原有行为。
    return name;
}

// Task 87：桌面弹窗类 mod 预检 ----------------------------------------------
// 病历（7b88b69 latestlog.old.txt，6054498 构建，BMC2 [FABRIC] 1.20.1，537 mods）：
// 整合包主线程在 Fabric setupLanguageAdapters 的 Class.forName 阶段被
// toni.missingmodschecker.MissingModsWindow.open 的 Object.wait() 硬阻塞
// （[LaunchWatchdog] Task86 两个采样实证，用户 30s 后强制取消，"卡在启动界面"）。
// MissingModsChecker 是 CurseForge/Modrinth 上的正规桌面工具 mod：检测到缺失依赖
// 时弹 Swing 窗口等待用户点击确认。iOS 上该窗口永远无法显示 → 无限阻塞。
// 而 Fabric 自身的依赖解析此时已完成（本例仅 2 条 recommends 级警告，无硬缺失），
// 弹窗纯属桌面端体验增强——去掉它整合包照常启动。
//
// 对策：JVM 启动前扫描 mods 目录，把实证的"桌面弹窗类"mod 改名为 .jar.disabled
// （Fabric 只加载 .jar 结尾的文件；想恢复把文件名改回即可）。
// 名单原则：只收真机实证过的案犯，宁缺毋滥——missingmodschecker 是叶子工具
// mod（依赖树里没有任何 mod 依赖它），禁用不会破坏依赖解析。
// ★ Task225（反馈 #2：ANGLE 非 SDL 版本报错——实为 assets 缺文件）：
// 02a3fe1 日志集 latestlog.txt（1.20.1 + tinygl4angle）铁证：渲染链健康
//（37 帧 swap、深度格式重映射生效），死亡点 = enn.<init> 资源加载时
// java.nio.file.NoSuchFileException:
// .../assets/objects/f0/f0065754...——assets 个体文件缺失（下载中断/被
// 清理），MC 1.20.1 直接崩（不会自补）。修法：JVM 启动前的【资源完整性
// 预检 + 自动补齐】——读 assets/indexes/<id>.json，逐 object stat，
// 缺失者从官方资源服串行补下（预算 20s / 上限 300 个；超限只告警不强撑，
// 下轮继续补）。镜像走 PLMirrorCenter 不引入（预检路径保持零依赖）。
// ★Task478（装机 88d96bc 一启动闪退根修公共件）：nil 守卫 JSON 字典读取——
// dataWithContentsOfFile 对缺失文件返回 nil，裸传 JSONObjectWithData 会抛
// NSInvalidArgumentException('data parameter is nil')（Task473 版本隔离
// 布局判例见 ame225/ame471 函数内注释）。ame138_readJSONDictionary 同族
// 口径收编进发射路径。
static NSDictionary *ame478_jsonDictFromFile(NSString *path) {
    if (path.length == 0) return nil;
    NSData *ame478_data = [NSData dataWithContentsOfFile:path];
    if (ame478_data.length == 0) return nil;
    id ame478_obj = [NSJSONSerialization JSONObjectWithData:ame478_data
                                                    options:0 error:nil];
    return [ame478_obj isKindOfClass:[NSDictionary class]] ? ame478_obj : nil;
}

static int ame225_healMissingAssets(NSString *versionId) {
    if (versionId.length == 0) return 0;
    const char *gameRootC = getenv("POJAV_GAME_DIR");
    if (!gameRootC || !*gameRootC) return 0;
    NSString *gameRoot = [NSString stringWithUTF8String:gameRootC];

    // 1. 版本 JSON → assets 索引名（"assets" 字段，如 "5"）
    // ★Task478（闪退根修，88d96bc 装机 latestlog 实锚 'data parameter is nil'）：
    //   Task473 版本隔离开启（isolation=1）时 POJAV_GAME_DIR 即版本目录本身，
    //   旧布局拼接 versions/<vid>/<vid>.json 必不存在 → dataWithContentsOfFile
    //   返回 nil → JSONObjectWithData 裸调抛 NSInvalidArgumentException =
    //   一按启动就闪退（主线程未捕获异常，Task287 日志行后即崩）。修法三层：
    //   a) 候选路径族（经典布局 / 隔离布局）；b) 仍缺再通配扫版本目录 *.json
    //   取首个含 "assets" 键的（MCDL/NeoForge 落盘名不一定是 <vid>.json，
    //   装机实锚 26.3.json）；c) 每跳读取走 ame478_jsonDictFromFile nil 守卫
    //   （ame138 家族口径），全落空静默退出交既有流程（与旧版语义一致）。
    NSString *ame478_vidJson = [versionId stringByAppendingPathExtension:@"json"];
    NSDictionary *versionJson = ame478_jsonDictFromFile(
        [gameRoot stringByAppendingPathComponent:
            [NSString stringWithFormat:@"versions/%@/%@", versionId, ame478_vidJson]]);
    if (!versionJson) {
        versionJson = ame478_jsonDictFromFile(
            [gameRoot stringByAppendingPathComponent:ame478_vidJson]);
    }
    if (!versionJson) {
        NSArray<NSString *> *ame478_dirs = @[
            [gameRoot stringByAppendingPathComponent:
                [NSString stringWithFormat:@"versions/%@", versionId]],
            gameRoot, // 隔离布局（版本目录即 gameRoot）
        ];
        for (NSString *ame478_dir in ame478_dirs) {
            NSArray<NSString *> *ame478_entries = [[NSFileManager defaultManager]
                contentsOfDirectoryAtPath:ame478_dir error:nil];
            for (NSString *ame478_name in ame478_entries) {
                if (![ame478_name hasSuffix:@".json"]) continue;
                NSDictionary *ame478_cand = ame478_jsonDictFromFile(
                    [ame478_dir stringByAppendingPathComponent:ame478_name]);
                if ([ame478_cand[@"assets"] isKindOfClass:[NSString class]]) {
                    versionJson = ame478_cand;
                    break;
                }
            }
            if (versionJson) break;
        }
    }
    NSString *indexId = versionJson[@"assets"];
    if (![indexId isKindOfClass:[NSString class]] || indexId.length == 0) {
        return 0;  // 老版本/异常 JSON：无从预检，交给既有流程
    }

    // 2. 索引 JSON → objects（★Task478 同族守卫：索引缺席 = 全新安装会整包
    //    下载，静默退出交既有流程；旧裸调在隔离布局缺索引时即抛
    //    'data parameter is nil'，与版本 JSON 同族闪退第三形态）
    NSString *indexPath = [gameRoot stringByAppendingPathComponent:
        [NSString stringWithFormat:@"assets/indexes/%@.json", indexId]];
    NSDictionary *indexJson = ame478_jsonDictFromFile(indexPath);
    NSDictionary *objects = [indexJson isKindOfClass:[NSDictionary class]]
        ? indexJson[@"objects"] : nil;
    if (![objects isKindOfClass:[NSDictionary class]] || objects.count == 0) {
        return 0;  // 索引缺失（全新安装会整包下载）或形状异常
    }

    // 3. 逐 object stat，收集缺失
    NSFileManager *ame225_fm = [NSFileManager defaultManager];
    NSMutableArray<NSDictionary *> *missing = [NSMutableArray array];
    NSUInteger checked = 0;
    for (NSString *name in objects) {
        NSDictionary *obj = objects[name];
        NSString *hash = [obj isKindOfClass:[NSDictionary class]] ? obj[@"hash"] : nil;
        if (![hash isKindOfClass:[NSString class]] || hash.length < 4) continue;
        checked++;
        // ★ Task226（反馈 #2：非 SDL 版本报错——"Couldn't set icon" +
        // NoSuchFileException 堆栈）：旧实现按"安装器同款约定"跳过
        // icons/minecraft.icns（省流量的历史习惯），但 Mac 伪装平台下
        // MC 1.20.1 的 Minecraft 构造器会读它（java.nio
        // NoSuchFileException f0065754... = icons/minecraft.icns，
        // 官方 index-5 实证）。异常虽被 MC 捕获不致命，但用户在日志里
        // 看到整段红色堆栈 = "报错"。修法：icns 纳入预检补齐（~100KB
        // 一次性下载，换日志干净）。
        NSString *rel = [NSString stringWithFormat:@"assets/objects/%@/%@",
            [hash substringToIndex:2], hash];
        NSString *abs = [gameRoot stringByAppendingPathComponent:rel];
        if (![ame225_fm fileExistsAtPath:abs]) {
            [missing addObject:@{@"name": name, @"hash": hash, @"rel": rel}];
        }
    }
    if (missing.count == 0) {
        NSLog(@"[AssetsHeal] Task225 assets integrity OK (%lu objects checked, index=%@)", (unsigned long)checked, indexId);
        return 0;
    }
    NSLog(@"[AssetsHeal] Task225 %lu/%lu asset object(s) MISSING (index=%@) -- healing",
          (unsigned long)missing.count, (unsigned long)checked, indexId);

    // 4. 串行补齐（预算 20s / 上限 300 个）
    NSUInteger cap = MIN((NSUInteger)300, missing.count);
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:20.0];
    int healed = 0;
    for (NSUInteger i = 0; i < cap; i++) {
        if ([NSDate.date compare:deadline] == NSOrderedDescending) {
            NSLog(@"[AssetsHeal] Task225 budget exhausted after %d heal(s); %lu remain for next launch",
                  healed, (unsigned long)(missing.count - i));
            break;
        }
        NSDictionary *m = missing[i];
        // ★ Task227（反馈 #1 第二半）：heal 下载 URL 用了完整 rel 路径
        // （resources.download.minecraft.net/assets/objects/f0/<hash>）——
        // 官方资源端点只认 <hash 前 2 字符>/<hash>（ef1e3e2a 装机实锤：
        // "download failed for icons/minecraft.icns (未能打开文件"f0065…"）"
        // = 404 映射成 NSCocoaError 256）。修法：URL 改官方两段式 + 落盘前
        // 建中间目录（缺失资产的 objects/f0/ 层目录可能从未创建）+
        // 国内镜像 bmclapi 回退（主站不可达时第二跳）。
        NSString *ame227_hash = [m[@"hash"] isKindOfClass:[NSString class]] ? m[@"hash"] : nil;
        if (ame227_hash.length < 4) continue;
        NSString *ame227_two = [ame227_hash substringToIndex:2];
        NSURL *assetURL = [NSURL URLWithString:[NSString stringWithFormat:
            @"https://resources.download.minecraft.net/%@/%@", ame227_two, ame227_hash]];
        NSURL *ame227_mirrorURL = [NSURL URLWithString:[NSString stringWithFormat:
            @"https://bmclapi2.bangbang93.com/assets/%@/%@", ame227_two, ame227_hash]];
        if (assetURL == nil) continue;
        NSError *err = nil;
        NSData *data = [NSData dataWithContentsOfURL:assetURL
                                         options:NSDataReadingMappedIfSafe
                                           error:&err];
        if (data.length == 0 && ame227_mirrorURL != nil) {
            NSLog(@"[AssetsHeal] Task227 primary fetch failed (%@) -- retrying via bmclapi mirror", err.localizedDescription ?: @"?");
            err = nil;
            data = [NSData dataWithContentsOfURL:ame227_mirrorURL
                                     options:NSDataReadingMappedIfSafe
                                       error:&err];
        }
        if (data.length > 0) {
            NSString *dst = [gameRoot stringByAppendingPathComponent:m[@"rel"]];
            // Task227：缺失资产的目标层目录（如 objects/f0/）可能不存在，
            // writeToFile 对缺失父目录直接失败——先递归建层再原子落位。
            NSString *dstDir = [dst stringByDeletingLastPathComponent];
            if (dstDir.length > 0 && ![ame225_fm fileExistsAtPath:dstDir]) {
                [ame225_fm createDirectoryAtPath:dstDir
                          withIntermediateDirectories:YES attributes:nil error:nil];
            }
            // .tmp 原子落位（半写文件比缺失更难排查）
            NSString *tmp = [dst stringByAppendingString:@".ametmp"];
            if ([data writeToFile:tmp atomically:YES] &&
                [ame225_fm moveItemAtPath:tmp toPath:dst error:nil]) {
                healed++;
            }
        } else {
            NSLog(@"[AssetsHeal] Task227 download failed for %@ via both primary+mirror (%@)", m[@"name"],
                  err.localizedDescription ?: @"unknown");
        }
    }
    NSLog(@"[AssetsHeal] Task225 healed %d/%lu missing object(s)", healed, (unsigned long)missing.count);
    return healed;
}

// ======================================================================
// ★Task428（3.3 完整性检查重建）：selfexit 会话立桩（Task251/306 同族）。
// ----------------------------------------------------------------------
// 语义：$POJAV_HOME/ame428_selfexit.marker 在 JLI_Launch 前立桩（ts/pid/ver），
// JVM 有序返回（pJLI_Launch 正常归还，main 走完）时清除；进程被 SIGKILL /
// JVM fatal / 任何未收尾路径杀死时 marker 残留 → 下次启动 PLGameIntegrityService
// 的判定（见 PLGameIntegrityService.m Ame428LastSessionEndedAbnormally）把本次
// 校验升级为全量 SHA-1 级；System.exit 路径进程被 _exit(0)（hooked_exit，
// 本文件不可挂），由 PatchSVC shutdown hook 落盘的 latestlog.selfexit-*.txt
// 快照（mtime ≥ 立桩 ts）在判定侧兜底为“有序退出”。
// 文件名/首行格式与 PLGameIntegrityService.m 的 kAme428SelfExitMarkerName
// 共用约定（首行 "ts=<epoch>"），改动须两侧同步。
// ======================================================================
static NSString *ame428_selfExitMarkerPath(void) {
    const char *ame428_home = getenv("POJAV_HOME");
    if (!ame428_home || !*ame428_home) return nil;
    return [@(ame428_home) stringByAppendingPathComponent:@"ame428_selfexit.marker"];
}

/// 立桩：会话起点（JLI_Launch 前）。已存在则覆盖（上次残留即本次判定的依据，
/// 在此之前 PLGameIntegrityService 已完成读取）。
static void ame428_armSelfExitMarker(NSString *versionTag) {
    NSString *ame428_path = ame428_selfExitMarkerPath();
    if (ame428_path.length == 0) return;
    NSString *ame428_body = [NSString stringWithFormat:@"ts=%lld\npid=%d\nver=%@\n",
        (long long)time(NULL), getpid(), versionTag ?: @"-"];
    [ame428_body writeToFile:ame428_path
                   atomically:YES
                     encoding:NSUTF8StringEncoding error:nil];
    NSLog(@"[JavaLauncher] Task428: selfexit marker armed (%@)", ame428_path);
}

/// 清除：JVM 有序返回（pJLI_Launch 归还，Java main 走完、shutdown hooks 已跑）。
/// 异常路径不清（残留即“上次异常退出”信号，供下次判定升级全量校验）。
static void ame428_clearSelfExitMarkerOnOrderlyJvmExit(void) {
    NSString *ame428_path = ame428_selfExitMarkerPath();
    if (ame428_path.length == 0) return;
    if ([[NSFileManager defaultManager] removeItemAtPath:ame428_path error:nil]) {
        NSLog(@"[JavaLauncher] Task428: selfexit marker cleared (JVM returned orderly)");
    }
}

static int ame87_disableDesktopDialogMods(NSString *gameDir) {
    if (gameDir.length == 0) {
        return 0;
    }
    NSString *modsDir = [gameDir stringByAppendingPathComponent:@"mods"];
    BOOL isDir = NO;
    NSFileManager *fileMgr = [NSFileManager defaultManager];
    if (![fileMgr fileExistsAtPath:modsDir isDirectory:&isDir] || !isDir) {
        return 0;
    }
    NSArray<NSString *> *files = [fileMgr contentsOfDirectoryAtPath:modsDir error:nil];
    if (files.count == 0) {
        return 0;
    }
    // 实证名单（小写子串匹配 .jar 文件名）
    NSArray<NSString *> *patterns = @[@"missingmodschecker"];
    int disabled = 0;
    for (NSString *file in files) {
        NSString *lower = file.lowercaseString;
        if (![lower hasSuffix:@".jar"]) {
            continue; // 已是 .disabled / 非 jar 一律跳过
        }
        BOOL matched = NO;
        for (NSString *pattern in patterns) {
            if ([lower rangeOfString:pattern].location != NSNotFound) {
                matched = YES;
                break;
            }
        }
        if (!matched) {
            continue;
        }
        NSString *srcPath = [modsDir stringByAppendingPathComponent:file];
        NSString *dstPath = [srcPath stringByAppendingString:@".disabled"];
        if ([fileMgr moveItemAtPath:srcPath toPath:dstPath error:nil]) {
            disabled++;
            NSLog(@"[ModDialogGuard] Task87: disabled desktop dialog mod \"%@\" (renamed to .disabled; rename back to re-enable) -- Swing dialogs can never be shown on iOS and would block startup forever (7b88b69 evidence)", file);
        } else {
            NSLog(@"[ModDialogGuard] Task87: FAILED to disable \"%@\" (rename error) -- startup may stall if this mod opens a dialog", file);
        }
    }
    return disabled;
}

// ★ Task287（PocketJ 对标移植）：IMBlocker / InputMethodBlocker 桌面输入法
//   阻断类 mod 自动禁用——此类 mod 携带 macOS 桌面 JNA 输入监听库，iOS
//   App 内 ffi closure 非可执行（Task138 controlify 同域结论），Java 17+
//   会话加载即 UnsatisfiedLinkError/NoClassDef 打崩启动。改名 .jar.disabled
//   保留可恢复（改名回即还原）。上游 PocketJ 同款门（Java>=17，其 8 会话
//   存量路径不触碰）。
static int ame287_disableUnsupportedInputMods(NSString *gameDir) {
    if (gameDir.length == 0) {
        return 0;
    }
    NSString *modsDir = [gameDir stringByAppendingPathComponent:@"mods"];
    BOOL isDir = NO;
    NSFileManager *fileMgr = [NSFileManager defaultManager];
    if (![fileMgr fileExistsAtPath:modsDir isDirectory:&isDir] || !isDir) {
        return 0;
    }
    NSArray<NSString *> *files = [fileMgr contentsOfDirectoryAtPath:modsDir error:nil];
    if (files.count == 0) {
        return 0;
    }
    int disabled = 0;
    for (NSString *file in files) {
        NSString *lower = file.lowercaseString;
        if (![lower hasSuffix:@".jar"]) {
            continue; // 已是 .disabled / 非 jar 一律跳过
        }
        if (![lower containsString:@"imblocker"] &&
            ![lower containsString:@"inputmethodblocker"]) {
            continue;
        }
        NSString *srcPath = [modsDir stringByAppendingPathComponent:file];
        NSString *dstPath = [srcPath stringByAppendingString:@".disabled"];
        NSUInteger duplicateIndex = 2;
        while ([fileMgr fileExistsAtPath:dstPath]) {
            dstPath = [srcPath stringByAppendingFormat:@".%lu.disabled",
                (unsigned long)duplicateIndex++];
        }
        NSError *error = nil;
        if ([fileMgr moveItemAtPath:srcPath toPath:dstPath error:&error]) {
            disabled++;
            NSLog(@"[ModCompat] Task287: disabled desktop input-method mod \"%@\" (renamed to .disabled) -- its macOS JNA library cannot run inside an iOS app (PocketJ 同款防御)", file);
        } else {
            NSLog(@"[ModCompat] Task287: FAILED to disable \"%@\": %@", file, error.localizedDescription);
        }
    }
    return disabled;
}

// ★ Task482-B（FML 早显窗口真退役）：装机实锚（用户 2026-11-28 JVM 日志）
//   'Loading ImmediateWindowProvider fmlearlywindow' 在场 = 旧三条 -D
//   （fml.earlyprogresswindow / neoforge.enabledEarlyDisplay /
//   forge.disableEarlyDisplay）对 FML 12.x 全部无效（FML 源码核验：FMLConfig
//   只读 config/fml.toml，无系统属性桥）。早显在 MobileGL 转译栈上拉第二 GL
//   上下文，两代着色器事故（Task203 'initializing shaders' → 本轮
//   'Missing uniform tex in GlProgram{color@6}'——源码核验非致命但污染日志、
//   浪费 GPU、纯风险面）。修法 = FML 官方开关 earlyWindowControl=false +
//   earlyWindowProvider="none" 写入 <gameDir>/config/fml.toml（FML 优雅禁用
//   路径 ImmediateWindowHandler.load：provider=null 继续启动）。Task478 原生
//   Metal 首帧遮罩已在位，早显纯冗余。幂等：已含 earlyWindowControl 键则
//   不动（不与用户配置打架）。
static void ame482_writeFmlEarlyDisplayConfig(NSString *gameDir) {
    if (gameDir.length == 0) return;
    @try {
        NSString *ame482_cfgDir = [gameDir stringByAppendingPathComponent:@"config"];
        [[NSFileManager defaultManager] createDirectoryAtPath:ame482_cfgDir
                                  withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *ame482_toml = [ame482_cfgDir stringByAppendingPathComponent:@"fml.toml"];
        NSString *ame482_old = [NSString stringWithContentsOfFile:ame482_toml
                                                        encoding:NSUTF8StringEncoding error:nil];
        // ★Task482-r1（装机实锚 2026-11-28 20:15 日志 L460 'Loading
        //   ImmediateWindowProvider fmlearlywindow' 依旧在场）：旧幂等门
        //   「键名在场即跳过」被 FML 出厂默认 fml.toml 自带的
        //   earlyWindowControl = true 永久命中 = 早显永不退役。r1 改值
        //   感知门：键缺席 → 追加整块；值为 true（FML 出厂/误配）→ 原位翻 false
        //   （其余行零触碰）；值已 false → 幂等静默。用户显式配置仍优先
        //   （显式 true 视为待纠正出厂值——本键的消费面是启动 UX 风险面，
        //   Task478 原生 Metal 首帧已覆盖，保留 true 只有风险没有收益）。
        NSError *ame482_rxErr = nil;
        NSRegularExpression *ame482_rx = [NSRegularExpression
            regularExpressionWithPattern:@"^\\s*earlyWindowControl\\s*=\\s*(true|false)"
                                 options:NSRegularExpressionAnchorsMatchLines
                                   error:&ame482_rxErr];
        // ★Task494 P2-7：TOML 合法引号形态 earlyWindowControl = "false" 旧裸值
        //   正则（earlyWindowControl\\s*=\\s*(true|false)）不认 —— " 挡在
        //   (true|false) 前 = 不命中 → 落入追加分支写出第二键（TOML 重复键
        //   = FML 解析未定义面）。补引号形态专用正则，与裸值正则对同一行
        //   互斥命中（裸值行 " 挡住引号正则，引号行裸值正则同样 miss），
        //   裸值未命中再探引号；两正则命中组同为 (true|false)，取值/幂等/
        //   翻写逻辑完全同构（翻写仅替换命中组 true→false，两侧引号原样
        //   保留 = 仍单键合法 TOML）。裸值正则原样保形（task482 selfcheck
        //   A4 断言锚为连续子串，不可内联改形）。
        NSRegularExpression *ame494_rxQuoted = [NSRegularExpression
            regularExpressionWithPattern:@"^\\s*earlyWindowControl\\s*=\\s*\"(true|false)\""
                                 options:NSRegularExpressionAnchorsMatchLines
                                   error:&ame482_rxErr];
        NSTextCheckingResult *ame482_hit = (ame482_rx && ame482_old.length > 0)
            ? [ame482_rx firstMatchInString:ame482_old options:0
                                      range:NSMakeRange(0, ame482_old.length)] : nil;
        if (!ame482_hit && ame494_rxQuoted && ame482_old.length > 0) {
            ame482_hit = [ame494_rxQuoted firstMatchInString:ame482_old options:0
                                                     range:NSMakeRange(0, ame482_old.length)];
        }
        if (ame482_hit && [ame482_hit numberOfRanges] > 1) {
            NSString *ame482_val = [ame482_old substringWithRange:[ame482_hit rangeAtIndex:1]];
            if ([ame482_val isEqualToString:@"false"]) return; // 幂等：已禁用
            NSMutableString *ame482_fix = [ame482_old mutableCopy];
            [ame482_fix replaceCharactersInRange:[ame482_hit rangeAtIndex:1]
                                      withString:@"false"];
            if ([ame482_fix writeToFile:ame482_toml atomically:YES
                               encoding:NSUTF8StringEncoding error:nil]) {
                NSLog(@"[JavaLauncher] Task482: FML early display flipped true->false in fml.toml -> %@", ame482_toml);
            } else {
                NSLog(@"[JavaLauncher] Task482: fml.toml flip write failed -- left as-is");
            }
            return;
        }
        NSMutableString *ame482_out = [NSMutableString string];
        if (ame482_old.length > 0) {
            [ame482_out appendString:ame482_old];
            if (![ame482_old hasSuffix:@"\n"]) [ame482_out appendString:@"\n"];
        }
        [ame482_out appendString:
            @"# Task482: FML 12.x ignores the legacy -Dfml.earlyprogresswindow /\n"
            "# -Dneoforge.enabledEarlyDisplay / -Dforge.disableEarlyDisplay system\n"
            "# properties (device log anchor: 'Loading ImmediateWindowProvider\n"
            "# fmlearlywindow'). Disable the early display via the supported FML\n"
            "# config keys -- the native Metal overlay (Task478) already covers\n"
            "# startup UX, and the extra GL context has produced two generations of\n"
            "# shader failures on the MobileGL translation stack.\n"
            "earlyWindowControl = false\n"
            "earlyWindowProvider = \"none\"\n"];
        [ame482_out writeToFile:ame482_toml atomically:YES encoding:NSUTF8StringEncoding error:nil];
        NSLog(@"[JavaLauncher] Task482: FML early display disabled via fml.toml -> %@", ame482_toml);
    } @catch (NSException *ame482_e) {
        NSLog(@"[JavaLauncher] Task482: fml.toml write exception %@ -- early display left as-is", ame482_e.name);
    }
}

static NSString *ame287_configureForgeUriSafeRoot(NSString *versionId, NSString *gameDir) {
    // ★Task484（mclo.gs/x9rnO7v 装机 375e5c5 全文定谳）：Forge URI-safe 别名
    //   机制整体退役——单一真实根 POJAV_HOME/minecraft 无空格即 URI-safe，
    //   「别名 gameDir ≠ versions 所在根」正是 FML 12 game locator 必炸的
    //   根因面（game locator failed / indevjar failed / minecraft is not
    //   installed → exit(1)）。本函数仅保留 Task288 残余复原：env 指向历史
    //   别名（.ame287_forge_root）→ 还原真实根并摘除别名链接（永不重建）。
    const char *ame287_envC = getenv("POJAV_GAME_DIR");
    if (ame287_envC && strstr(ame287_envC, "ame287_forge") != NULL) {
        NSString *ame287_aliasPath = @(ame287_envC);
        // ★Task493（重制版报告 P2-8）：历史语义是「摘符号链接」——旧实现
        // strstr 命中即 removeItemAtPath，ame353 对齐若送来含 ame287_forge
        // 子串的真实目录路径将递归删除用户数据。显式 NSFileTypeSymbolicLink
        // 判定后才摘，真实目录绝不 remove。
        NSDictionary *ame493_attrs = [NSFileManager.defaultManager
            attributesOfItemAtPath:ame287_aliasPath error:nil];
        if (!ame493_attrs || [ame493_attrs fileType] != NSFileTypeSymbolicLink) {
            NSLog(@"[JavaLauncher] Task493/P2-8: path contains 'ame287_forge' but is NOT a symlink (%@) -- left untouched (real dir never removed)", ame287_aliasPath);
            return gameDir;
        }
        NSString *ame287_prev = [NSFileManager.defaultManager
            destinationOfSymbolicLinkAtPath:ame287_aliasPath error:nil];
        [NSFileManager.defaultManager removeItemAtPath:ame287_aliasPath error:nil];
        if (ame287_prev.length > 0) {
            setenv("POJAV_GAME_DIR", ame287_prev.UTF8String, 1);
            NSLog(@"[JavaLauncher] Task288: legacy forge alias dissolved, POJAV_GAME_DIR restored -> %@", ame287_prev);
        } else {
            NSLog(@"[JavaLauncher] Task288: legacy forge alias residue removed (dangling) -> %@", ame287_aliasPath);
        }
    }
    return gameDir;
}

// Task 95：整合包完整性提醒门 ----------------------------------------------
// 病历（96c527f latestlog.txt，1ee7111 构建，BMC2 [FABRIC] 1.20.1，536 mods）：
//   实例 mods 目录缺失 FTB 全家桶 + balm + terrablender + kleeslabs 等 8+ 个
//   jar（导入期 404 跳过/失败未修复），config/fabric-loader.json 的
//   dependencyOverrides 掩盖了 Fabric 依赖解析的硬缺失报错，游戏死在 main
//   entrypoint 的 NoClassDefFoundError 链——用户只能看到"启动 24 秒后闪退"。
// 对策：ModpackImportService Task95 会在实例根目录写 import_report.json；
//   启动前读取该报告，若有未确认的 failed/skipped 条目则弹一次性提醒
//   （acknowledged 置位后不再打扰；重新导入会重写报告并复位该标志）。
//   不做硬阻断：缺失的可能是可选 mod，是否继续由用户决定；崩溃发生时由
//   PLCrashView Task95 分析器给出精确的缺失类清单与修复指引兜底。
static void ame95_warnIncompleteImport(NSString *gameDir) {
    if (gameDir.length == 0) {
        return;
    }
    NSString *reportPath = [gameDir stringByAppendingPathComponent:@"import_report.json"];
    NSData *data = [NSData dataWithContentsOfFile:reportPath];
    if (data.length == 0) {
        return; // 无报告 = 非 Task95 路径导入（老实例/手装 mod），不打扰
    }
    NSError *parseError = nil;
    NSDictionary *report = [NSJSONSerialization JSONObjectWithData:data
                                                           options:0
                                                             error:&parseError];
    if (![report isKindOfClass:[NSDictionary class]]) {
        NSLog(@"[ImportGuard] Task95: import report unreadable (%@) -- skipping reminder", parseError.localizedDescription ?: @"(bad json)");
        return;
    }
    NSUInteger failedCount = [report[@"failedCount"] unsignedLongValue];
    NSUInteger skippedCount = [report[@"skippedCount"] unsignedLongValue];
    if (failedCount == 0 && skippedCount == 0) {
        return; // 完整导入（或重导入已修复），无需提醒
    }
    if ([report[@"acknowledged"] boolValue]) {
        return; // 用户已确认过本报告，不再重复打扰
    }
    // 提醒后立即置位 acknowledged（防多弹）；重新导入会重写报告复位
    NSMutableDictionary *ack = [report mutableCopy];
    ack[@"acknowledged"] = @YES;
    NSError *writeError = nil;
    NSData *out = [NSJSONSerialization dataWithJSONObject:ack options:0 error:&writeError];
    if (out && !writeError) {
        [out writeToFile:reportPath options:NSDataWritingAtomic error:nil];
    }
    // 组装提醒文案：计数 + 最多 5 个缺失文件名 + 修复指引
    NSArray<NSDictionary *> *failed = [report[@"failed"] isKindOfClass:[NSArray class]] ? report[@"failed"] : @[];
    NSArray<NSDictionary *> *skipped = [report[@"skipped"] isKindOfClass:[NSArray class]] ? report[@"skipped"] : @[];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSArray<NSDictionary *> *list in @[failed, skipped]) {
        for (NSDictionary *entry in list) {
            NSString *n = entry[@"fileName"];
            if ([n isKindOfClass:[NSString class]] && n.length > 0 && ![names containsObject:n]) {
                [names addObject:n];
                if (names.count >= 5) break;
            }
        }
        if (names.count >= 5) break;
    }
    NSMutableString *msg = [NSMutableString stringWithFormat:
        localize(@"ame189.jl.missing_header", nil),
        (unsigned long)(failedCount + skippedCount), (unsigned long)failedCount, (unsigned long)skippedCount];
    if (names.count > 0) {
        for (NSString *n in names) {
            [msg appendFormat:@"  • %@\n", n];
        }
        NSUInteger totalMissing = failedCount + skippedCount;
        if (totalMissing > names.count) {
            [msg appendFormat:localize(@"ame189.jl.missing_more", nil), (unsigned long)totalMissing];
        }
        [msg appendString:@"\n"];
    }
    [msg appendString:localize(@"ame189.jl.missing_footer", nil)];
    NSLog(@"[ImportGuard] Task95: incomplete import detected (failed=%lu skipped=%lu) -- one-shot reminder shown; launch continues",
          (unsigned long)failedCount, (unsigned long)skippedCount);
    showDialog(localize(@"Warning", nil), msg);
}

// ============================================================================
// Task97: 进程 CWD 与 -Duser.dir 对齐（桌面启动器等价行为）
// ============================================================================
// 2f90d13 装机日志实锤（BMC2 [FABRIC] 1.20.1, 474 mods, 6c3d49d 构建, zink,
// iPad Air M4 / iPadOS 27）：启动史上最深推进（474 mods 全量加载、窗口初始化、
// 资源加载），随后死在两个 mod 的 'main' entrypoint，且两类崩溃同根同源：
//   * paintings (Paintings++ 11.0.0.1) PaintingPackReader.scanPacks:
//       filter Files.exists/isDirectory("./resourcepacks") == true（java.nio
//       按 user.dir 解析 → 游戏目录，整合包自带 resourcepacks/），随后
//       folder.toFile().listFiles() 返回 NULL（java.io.File 按进程 CWD 解析，
//       CWD 里没有该目录）→ Arrays.stream(null) → NPE；
//   * sparsestructures 2.1.2 onInitialize:
//       CONFIG_FILE_PATH.toFile().exists() == false（进程 CWD，守卫放行）→
//       Files.createDirectories("config/sparsestructures.json5")（user.dir =
//       游戏目录）命中整合包自带同名「文件」→ FileAlreadyExistsException。
// 根因：本启动器只传 -Duser.dir=<gameDir> 而从未 chdir，java.io（进程 CWD）
// 与 java.nio（user.dir）两套相对路径解析各看各的目录；桌面启动器永远以
// CWD == 游戏目录启动 java，故同样的 mod 在桌面无恙。
// 本地 JDK 行为复现（scripts/verify_task97.py D 区）：listFiles()==NULL 与
// FileAlreadyExistsException 两签名与真机崩溃逐字一致。
// 副作用审计（Task97, 2026-09）：latestlog.txt 走绝对路径 pipe 捕获（main.m）；
// 全部 dlopen 经 @rpath/@loader_path 解析；ObjC 侧文件 IO 均
// NSHomeDirectory/NSBundle 绝对路径——chdir 无相对路径受害者。对齐后 log4j
// 的 logs/latest.log 也会正确落进实例目录（桌面等价行为），早前
// "Cannot access RandomAccessFile logs/latest.log" ENOENT 一并消失。
// 失败策略：chdir 失败仅告警不阻断（维持旧行为，日志留 [CwdAlign] 取证）。
static void ame97_alignProcessCwdToGameDir(NSString *gameDir) {
    if (gameDir.length == 0) {
        NSLog(@"[CwdAlign] Task97: gameDir empty, skipping CWD alignment");
        return;
    }
    const char *dir = gameDir.fileSystemRepresentation;
    if (chdir(dir) != 0) {
        int savedErrno = errno;
        NSLog(@"[CwdAlign] Task97: FAILED to chdir(%@) errno=%d -- continuing with unaligned CWD "
              "(mods mixing java.io/java.nio relative paths may misbehave)", gameDir, savedErrno);
        return;
    }
    setenv("PWD", dir, 1);
    // 权威取证：chdir 后回读 getcwd（NSFileManager currentDirectoryPath 内部即 getcwd）
    NSString *nowCwd = [[NSFileManager defaultManager] currentDirectoryPath];
    NSLog(@"[CwdAlign] Task97: process CWD aligned to game dir: %@", nowCwd);
}

// ============================================================================
// Task 99（修复 A）：MC 26.3 Window 初始化的 AppKit 菜单集成崩溃
//
// 证据链（b919e0f/2253a10 上传日志对，7ed3d01 构建，fabric-loader-0.19.5-
// 26.3-e4ecd7db，110 mods，zink，iPad Air M4）：
//   * Task97/98 修复双双生效——[LWJGLSel] Task98 正确选出 LWJGL 341（对照
//     2af8c45 的错选 333），[CwdAlign] Task97 对齐成功，SDL/EGL 桥、zink/
//     MoltenVK、主窗口 "Minecraft* 26.3 1572x1092"、GL 4.1 Mesa 全部就绪，
//     渲染线程跑到 Minecraft.<init>；
//   * 然后死于：
//       java.lang.RuntimeException: java.lang.NoSuchMethodException:
//         Method cannot be found for signature 8958362280
//         at ca.weblite.objc.RuntimeUtils.msg / Client.sendProxy
//         at com.mojang.blaze3d.platform.MacosUtil.disableCloseWindowMenuItem
//         at com.mojang.blaze3d.platform.Window.<init>(Window.java:121)
//       Description: Initializing game
//   * 26.3-rc-3（f17ef7b，同一代码路径）完整游玩无恙——Mojang 在 rc-3 之后
//     到 26.3 正式版之间改动了 Window 构造里的 macOS 集成调用（正式版新增/
//     改为 disableCloseWindowMenuItem），首次暴露本层。
//
// 根因：启动器为了让 LWJGL/JNA 在 iOS 上工作而伪装 os.name=Mac OS X，
// MC 26.3 的 Window.<init> 因此认定自己跑在 macOS 上，调用 MacosUtil 的
// AppKit 集成（经 jna-objc 桥 ca.weblite.objc.Client.sendProxy
// ("NSApplication","sharedApplication") 起步，随后走 mainMenu →
// numberOfItems → itemAtIndex: → submenu → title → setEnabled: 的标准菜单
// 巡游）。iOS 只有 UIKit，没有 AppKit——objc_getClass("NSApplication")
// 落空，jna-objc 的方法解析随之抛 NoSuchMethodException，MC 以
// "Initializing game" 崩溃。与渲染器无关（崩在任何 GL 呈现之前）。
//
// 修复：在 JLI_Launch 之前用 ObjC 运行时公开 API 注册三个最小桩类
// （objc_allocateClassPair + class_addMethod + objc_registerClassPair）：
//   NSApplication : +sharedApplication → 单例；-mainMenu → 单例桩菜单；
//                   -windows → 真 NSArray @[]（Foundation 在 iOS 存在）
//   NSMenu       : -numberOfItems → 0（MC 的巡游循环零次即返回），
//                   -itemAtIndex: → nil，-title → @""
//   NSMenuItem   : -title → @""，-submenu → nil，-setEnabled: → 无操作
// 守卫：仅当 objc_getClass("NSApplication") == NULL 时注册（真 macOS 永不
// 触碰；iOS 恒触发；绝不覆盖真实类）。
// 安全网：三个桩类都装 +resolveInstanceMethod: —— 若 26.3+ 的菜单巡游
// 触到未实现选择子，动态补一个返回 nil 的无操作 IMP 并响亮留痕（优于
// doesNotRecognizeSelector 的硬崩溃；MC 侧巡游代码对 null 返回有守卫）。
// 幂等：静态标志，重复调用零副作用。
// ============================================================================
#include <objc/runtime.h>
#include <objc/message.h>

static id ame99_shared_app_stub(void);
static id ame99_shared_menu_stub(void);

// —— IMP 实现（类型编码与 AppKit 真实声明一致，jna-objc 按编码选 marshaller）
static id ame99_app_sharedApplication(id self, SEL _cmd) { return ame99_shared_app_stub(); }
static id ame99_app_mainMenu(id self, SEL _cmd) { return ame99_shared_menu_stub(); }
// Task 100（修复 A 续）：NSApplication 的全部菜单出口都返回共享菜单桩。
// 病历（7a30912 装机日志，ccabe82 构建）：Task99 桩让 sharedApplication 成功
// 返回桩实例后，MC 26.3 的 MacosUtil 继续取 windowsMenu——该选择子当时未
// 显式实现，resolveInstanceMethod 兜底返回 nil，jna-objc 把 nil 包装成 Java
// null 返回，MacosUtil.java:27 第一句 windowsMenu.sendInt(...) 即 NPE：
//   java.lang.NullPointerException: Cannot invoke "ca.weblite.objc.Proxy.sendInt"
//     because "windowsMenu" is null  at MacosUtil.disableCloseWindowMenuItem(:27)
// 修复：windowsMenu 显式返回 NSMenu 桩（numberOfItems=0 → 巡游零次返回），
// appleMenu/helpMenu/servicesMenu 同批补齐（同一菜单访问器家族，防下一层
// 踩空；宁可多补不可再 NPE）。
static id ame99_app_windowsMenu(id self, SEL _cmd) {
    static bool s_logged = false;
    if (!s_logged) {
        s_logged = true;
        NSLog(@"[AppKitStub] Task100: windowsMenu requested -> NSMenu stub returned "
              @"(7a30912 NPE at MacosUtil.java:27 fixed; menu walk no-ops)");
    }
    return ame99_shared_menu_stub();
}
static NSArray *ame99_app_windows(id self, SEL _cmd) { return @[]; }
static long ame99_menu_numberOfItems(id self, SEL _cmd) { return 0; }          // NSInteger
static id ame99_menu_itemAtIndex(id self, SEL _cmd, long index) { return nil; }
static NSString *ame99_any_title(id self, SEL _cmd) { return @""; }
static BOOL ame99_item_isEnabled(id self, SEL _cmd) { return NO; }
static id ame99_item_submenu(id self, SEL _cmd) { return nil; }
static void ame99_noop_vBB(id self, SEL _cmd, BOOL b) {}
static void ame99_noop_vq(id self, SEL _cmd, long q) {}
static void ame99_noop_v_id(id self, SEL _cmd, id o) {}

// 兜底 IMP：任何未预期选择子 → 返回 nil（配合 resolveInstanceMethod:）
static id ame99_generic_nil(id self, SEL _cmd) { return nil; }

// Task230 (feedback #1: ANGLE/non-SDL 1.20.1 crash, second layer): the generic
// no-op used to be registered with a FIXED 0-argument type encoding "@@:".
// jna-objc's RuntimeUtils.msg (java-objc-bridge 1.1) validates the Java-side
// argument count against the ObjC method signature BEFORE dispatching --
// vanilla 1.20.1 MacosUtil calls
//   sharedApplication.send("setApplicationIconImage:", nsimage)
// with ONE argument, the stub advertised ZERO
// ("requires 0 arguments, but received 1" -> RuntimeException ->
// "Initializing game" crash, 39633e4 latestlog.old.txt:498 with our own
// Task99 log line "unexpected selector <setApplicationIconImage:>" right
// above it). Fix: derive the argument count from the selector's colons and
// advertise one '@' (id) argument per colon, returning id (nil). Every
// java-objc-bridge Client.send argument is an id, so this signature is
// exactly what the Java-side validator expects. Capped at 8 for safety
// against pathological selector names.
static BOOL ame230_addGenericNoop(Class cls, SEL name) {
    if (!cls || name == NULL) return NO;
    const char *ame230_sel = sel_getName(name);
    NSUInteger ame230_colons = 0;
    for (const char *p = ame230_sel; *p != '\0'; ++p) {
        if (*p == ':') ++ame230_colons;
    }
    if (ame230_colons > 8) ame230_colons = 8;
    char ame230_types[16];
    // "@ @ :" = return id, self id, _cmd SEL, then N x id (one per colon)
    NSUInteger ame230_i = 0;
    ame230_types[ame230_i++] = '@';   // return: id (nil -> Java null)
    ame230_types[ame230_i++] = '@';   // self
    ame230_types[ame230_i++] = ':';   // _cmd
    for (NSUInteger c = 0; c < ame230_colons; ++c) ame230_types[ame230_i++] = '@';
    ame230_types[ame230_i] = '\0';
    return class_addMethod(cls, name, (IMP)ame99_generic_nil, ame230_types);
}

// 安全网：未实现选择子 → 动态补无操作 IMP（返回 nil）+ 留痕
static BOOL ame99_resolveInstanceMethod(Class self, SEL _cmd, SEL name) {
    NSLog(@"[AppKitStub] Task99: unexpected selector <%s> on %s -- generic nil no-op installed "
          "(Task230 colon-aware signature)", sel_getName(name), class_getName(self));
    if (!ame230_addGenericNoop(self, name)) return NO;
    return YES;
}

static id ame99_shared_app_stub(void) {
    static id sApp = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class cls = objc_getClass("NSApplication");
        if (cls) sApp = class_createInstance(cls, 0);   // 桩类自身
    });
    return sApp;
}

static id ame99_shared_menu_stub(void) {
    static id sMenu = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class cls = objc_getClass("NSMenu");
        if (cls) sMenu = class_createInstance(cls, 0);
    });
    return sMenu;
}

static void ame99_installAppKitMenuStubs(void) {
    static bool installed = false;
    if (installed) return;
    installed = true;

    // 守卫：真实 AppKit 存在（真 macOS）则绝不插桩。iOS 上恒 NULL。
    if (objc_getClass("NSObject") == NULL) {
        NSLog(@"[AppKitStub] Task99: ObjC runtime unavailable, skipping");
        return;
    }
    if (objc_getClass("NSApplication") != NULL) {
        NSLog(@"[AppKitStub] Task99: real AppKit present, stubs not needed");
        return;
    }

    // —— NSMenu（先建：NSApplication.mainMenu 要返回它）
    Class menuCls = objc_allocateClassPair(objc_getClass("NSObject"), "NSMenu", 0);
    if (menuCls) {
        class_addMethod(menuCls, @selector(numberOfItems), (IMP)ame99_menu_numberOfItems, "q@:");
        class_addMethod(menuCls, @selector(itemAtIndex:), (IMP)ame99_menu_itemAtIndex, "@@:q");
        class_addMethod(menuCls, @selector(title), (IMP)ame99_any_title, "@@:");
        class_addMethod(menuCls, @selector(setTitle:), (IMP)ame99_noop_v_id, "v@:@");
        class_addMethod(menuCls, @selector(setAutoenablesItems:), (IMP)ame99_noop_vBB, "v@:B");
        class_addMethod(menuCls, @selector(removeItemAtIndex:), (IMP)ame99_noop_vq, "v@:q");
        class_addMethod(menuCls, @selector(addItem:), (IMP)ame99_noop_v_id, "v@:@");
        class_addMethod(object_getClass(menuCls), @selector(resolveInstanceMethod:),
                        (IMP)ame99_resolveInstanceMethod, "B@::");
        objc_registerClassPair(menuCls);
    }

    // —— NSMenuItem
    Class itemCls = objc_allocateClassPair(objc_getClass("NSObject"), "NSMenuItem", 0);
    if (itemCls) {
        class_addMethod(itemCls, @selector(title), (IMP)ame99_any_title, "@@:");
        class_addMethod(itemCls, @selector(setTitle:), (IMP)ame99_noop_v_id, "v@:@");
        class_addMethod(itemCls, @selector(setEnabled:), (IMP)ame99_noop_vBB, "v@:B");
        class_addMethod(itemCls, @selector(isEnabled), (IMP)ame99_item_isEnabled, "B@:");
        class_addMethod(itemCls, @selector(submenu), (IMP)ame99_item_submenu, "@@:");
        class_addMethod(itemCls, @selector(setSubmenu:), (IMP)ame99_noop_v_id, "v@:@");
        class_addMethod(object_getClass(itemCls), @selector(resolveInstanceMethod:),
                        (IMP)ame99_resolveInstanceMethod, "B@::");
        objc_registerClassPair(itemCls);
    }

    // —— NSApplication
    Class appCls = objc_allocateClassPair(objc_getClass("NSObject"), "NSApplication", 0);
    if (appCls) {
        class_addMethod(object_getClass(appCls), @selector(sharedApplication),
                        (IMP)ame99_app_sharedApplication, "@@:");
        class_addMethod(appCls, @selector(mainMenu), (IMP)ame99_app_mainMenu, "@@:");
        // Task 100（修复 A 续）：菜单访问器全家族（windowsMenu 是 7a30912 实锤
        // 崩溃点；appleMenu/helpMenu/servicesMenu 为同族预防性补齐）
        class_addMethod(appCls, @selector(windowsMenu), (IMP)ame99_app_windowsMenu, "@@:");
        class_addMethod(appCls, @selector(appleMenu), (IMP)ame99_app_windowsMenu, "@@:");
        class_addMethod(appCls, @selector(helpMenu), (IMP)ame99_app_windowsMenu, "@@:");
        class_addMethod(appCls, @selector(servicesMenu), (IMP)ame99_app_windowsMenu, "@@:");
        class_addMethod(appCls, @selector(setMainMenu:), (IMP)ame99_noop_v_id, "v@:@");
        class_addMethod(appCls, @selector(windows), (IMP)ame99_app_windows, "@@:");
        class_addMethod(appCls, @selector(delegate), (IMP)ame99_generic_nil, "@@:");
        class_addMethod(appCls, @selector(setDelegate:), (IMP)ame99_noop_v_id, "v@:@");
        class_addMethod(object_getClass(appCls), @selector(resolveInstanceMethod:),
                        (IMP)ame99_resolveInstanceMethod, "B@::");
        objc_registerClassPair(appCls);
    }

    NSLog(@"[AppKitStub] Task99: NSApplication/NSMenu/NSMenuItem stubs installed "
          "(iOS has no AppKit; MC 26.3 MacosUtil menu walk no-ops, numberOfItems=0)");
}

// ============================================================================
// Task 229 (feedback #1: "ANGLE errors on non-SDL build" -- actually an
// MC 1.20.1 all-renderer startup crash): vanilla 1.20.1's
// MacosUtil.loadIcon(IoSupplier) drives the ca.weblite.objc bridge
// (java-objc-bridge 1.1, loaded via the version json osx rule) with:
//   Client.sendProxy("NSData","alloc").send("initWithBase64Encoding:", b64)
//   Client.sendProxy("NSImage","alloc").send("initWithData:", data)
//   Client.sendProxy("NSApplication","sharedApplication").send(
//       "setApplicationIconImage:", img)
// jna-objc's msg() probes the target via methodSignatureForSelector: -- iOS
// NSData has NO initWithBase64Encoding: (macOS 10.9 legacy selector, iOS
// never had it; iOS uses initWithBase64EncodedString:options:) and NSImage
// does not exist as a class at all -- either miss throws
// NoSuchMethodException: Method cannot be found for signature 8668353440
// -> "Initializing game" hard crash (e24a60a9 latestlog.old crash report:
// ehg.a:45 = MacosUtil.loadIcon, ehn.a:154 = Window.setIcon; ProGuard
// official mapping proof: enn=Minecraft, ehn=Window, ehg=MacosUtil).
//
// Why the 226/227 builds did NOT crash but 228 does (causal chain):
//   * Task226 fixed the JNA re-signing -> the ca.weblite bridge went from
//     NoClassDefFoundError (swallowed upstream, degraded) to actually usable;
//   * Task227 fixed AssetsHeal (official <2char>/<hash> URL + bmclapi
//     fallback) -> icons/minecraft.icns now really lands on disk (device log
//     "Task225 healed 2/2" proof);
//   * with both in place, loadIcon's IoSupplier reads real icns bytes for
//     the first time and walks into the ObjC bridge -- previously the
//     missing icns degraded via NoSuchFileException (which is why the
//     1.20.1+ANGLE crash in the Task227 forensics happened later, at the
//     shader stage). Renderer-independent (dies before any GL present);
//     ANGLE was simply the renderer the user picked.
//
// Fix (Task99 stub system extension, zero Java-side changes):
//   (1) register an NSImage stub class (iOS has none): NSObject subclass,
//       -initWithData: returns self, +resolveInstanceMethod: safety net
//       (same shape as the Task99 stubs);
//   (2) class_addMethod the macOS legacy selector initWithBase64Encoding:
//       onto the real Foundation NSData (returns self; the payload is never
//       consumed -- the chain ends in the NSApplication stub's no-op). The
//       runtime allows adding methods to existing classes and no iOS system
//       code ever calls this macOS-only selector;
//   (3) setApplicationIconImage: is already covered by the Task99
//       NSApplication stub's resolveInstanceMethod: generic nil no-op.
// Guards identical to Task99: real macOS (AppKit present) never touches
// this; idempotent.
// ============================================================================
static id ame229_image_initWithData(id self, SEL _cmd, id data) { return self; }

static BOOL ame229_resolveInstanceMethod(Class self, SEL _cmd, SEL name) {
    NSLog(@"[AppKitStub] Task229: unexpected selector <%s> on %s -- generic nil no-op installed "
          "(Task230 colon-aware signature)",
          sel_getName(name), class_getName(self));
    if (!ame230_addGenericNoop(self, name)) return NO;
    return YES;
}

static id ame229_nsdata_initWithBase64Encoding(id self, SEL _cmd, id b64String) {
    // Payload is not decoded: the NSImage stub's initWithData: does not
    // consume it either and the chain ends in the NSApplication stub no-op.
    // This IMP only needs methodSignatureForSelector: to succeed.
    static bool s_logged = false;
    if (!s_logged) {
        s_logged = true;
        NSLog(@"[AppKitStub] Task229: NSData initWithBase64Encoding: (macOS legacy) served by stub -- MC 1.20.1 loadIcon proceeds");
    }
    return self;
}

static void ame229_installIconPathStubs(void) {
    static bool installed = false;
    if (installed) return;
    installed = true;

    if (objc_getClass("NSObject") == NULL) return;
    // Real macOS has a real NSImage and real selectors -- never stub.
    if (objc_getClass("NSImage") != NULL) {
        NSLog(@"[AppKitStub] Task229: real NSImage present, icon stubs not needed");
        return;
    }

    // (1) NSImage stub (+alloc inherited from NSObject; -initWithData: -> self)
    Class imgCls = objc_allocateClassPair(objc_getClass("NSObject"), "NSImage", 0);
    if (imgCls) {
        class_addMethod(imgCls, @selector(initWithData:), (IMP)ame229_image_initWithData, "@@:@");
        class_addMethod(imgCls, @selector(init), (IMP)ame229_image_initWithData, "@@:");
        class_addMethod(object_getClass(imgCls), @selector(resolveInstanceMethod:),
                        (IMP)ame229_resolveInstanceMethod, "B@::");
        objc_registerClassPair(imgCls);
    }

    // (2) NSData gains the macOS legacy selector (iOS never had it)
    Class nsDataCls = objc_getClass("NSData");
    if (nsDataCls && class_getInstanceMethod(nsDataCls, @selector(initWithBase64Encoding:)) == NULL) {
        class_addMethod(nsDataCls, @selector(initWithBase64Encoding:),
                        (IMP)ame229_nsdata_initWithBase64Encoding, "@@:@");
    }

    NSLog(@"[AppKitStub] Task229: NSImage stub + NSData legacy-b64 selector installed "
          "(MC 1.20.1 MacosUtil.loadIcon no-ops instead of crashing; AppKit-free iOS)");
}


// ---------------------------------------------------------------------------
// Task 134 → Task 140：TouchController mod 侧配置处理的历史与现状。
//
// Task134 曾在此向 mod 写入空布局预设（"Amethyst Clean"，layout=[]）+
// config.json 指针，配合 mod_touch_hide_controls 开关达成"界面无控件"；
// Task138 修复了 plist→JSON 序列化使 mod 真正读到；Task139 又叠加隐藏
// 启动器自身 ctrlView —— 最终效果是屏幕上一个按钮都没有，而用户期望
// "屏蔽启动器自带控件、保留模组自己的虚拟按钮"（上游内置预设自带
// 完整按钮：摇杆/跳跃/聊天/暂停等，见 BuiltinPresetsProviderImpl）。
//
// Task140（现行）：mod 的配置启动器【永不写入】——屏蔽控件开关只作用于
// 启动器自身控件层（SurfaceViewController.ame139_modControlsHidden）；
// 本文件仅保留 ame140_remediateTouchControllerConfig 的一次性修复：把
// Task134-139 污染的空布局指针恢复/移除，让 mod 回落内置默认预设。
// mod 的配置体系（fifthlight/TouchController，kotlinx.serialization）：
//   <gameDir>/config/touchcontroller/config.json          全局配置（preset 字段选预设）
//   <gameDir>/config/touchcontroller/preset/<uuid>.json   自定义布局预设
//   <gameDir>/config/touchcontroller/order.json           预设顺序表（uuid 数组）
// ---------------------------------------------------------------------------
// Task 138：JSON 读写全面替换 Task134 的 plist 序列化。
//
// 病历（本轮 latestlog.txt.old.txt 26.2 会话实锤）：Task134 用
// NSDictionary/NSArray 的 writeToFile 写 config.json 与 order.json——
// 该 API 输出的是 plist XML（文件头为 <?xml version="1.0" ...），而 mod
// 侧 GlobalConfigHolder.load 与 PresetsContainer 用 kotlinx.serialization
// 按 JSON 解析，读到首个字符为 < 直接抛 JsonDecodingException
// （期望 JSON 对象开头，却读到了 XML 声明）→ 全局配置读取失败回落默认 → preset 指针
// 丢失 → 屏蔽控件失效；读取侧同病：dictionaryWithContentsOfFile/
// arrayWithContentsOfFile 对 mod 写出的合法 JSON 恒返回 nil，"保留 mod
// 已有设置"的读改写逻辑从未生效过（每次启动都把 mod 的全部设置清成只剩
// preset 一个键，且还是 XML 形态）。本函数现全部改用 NSJSONSerialization
// 读写两个文件，mod 侧 "Reading TouchController config file" 不再报错，
// 读改写真正保留 mod 设置；存量被污染的 XML 文件会在下一次启动被合法
// JSON 覆盖（XML 解析失败按"无既有配置"处理，与全新安装等价）。
static NSDictionary *ame138_readJSONDictionary(NSString *path) {
    NSData *ame138_data = [NSData dataWithContentsOfFile:path];
    if (!ame138_data) return nil;
    id ame138_obj = [NSJSONSerialization JSONObjectWithData:ame138_data
        options:0 error:nil];
    return [ame138_obj isKindOfClass:NSDictionary.class] ? ame138_obj : nil;
}

static NSArray *ame138_readJSONArray(NSString *path) {
    NSData *ame138_data = [NSData dataWithContentsOfFile:path];
    if (!ame138_data) return nil;
    id ame138_obj = [NSJSONSerialization JSONObjectWithData:ame138_data
        options:0 error:nil];
    return [ame138_obj isKindOfClass:NSArray.class] ? ame138_obj : nil;
}
// Task 140 注：ame138_readJSONArray 暂无调用者（Task134 的 order.json 读写
// 随 mod 侧空布局写入一并退役）；保留为 JSON 工具集的一部分（与
// ame138_readJSONDictionary/ame138_writeJSON 同族，未来 mod 配置类功能复用）。

static BOOL ame138_writeJSON(id obj, NSString *path) {
    if (![NSJSONSerialization isValidJSONObject:obj]) return NO;
    NSData *ame138_out = [NSJSONSerialization dataWithJSONObject:obj
        options:NSJSONWritingPrettyPrinted error:nil];
    if (!ame138_out) return NO;
    return [ame138_out writeToFile:path options:NSDataWritingAtomic error:nil];
}

// Task 140：mod 侧配置处理重构 —— 从“写空布局”改为“只修复”。
//
// 病历（用户本轮反馈“静态库的触碰可以使用了，但是虚拟按钮没有显示”）：
// Task134 起本函数在 mod_touch_hide_controls 开启时向 mod 写入空布局
// 预设（"Amethyst Clean"，layout=[]）+ config.json 指针；Task139 又叠加
// 隐藏启动器自身 ctrlView —— 两层一起 = 屏幕上一个按钮都没有。用户要的
// 是“屏蔽启动器自带控件、用模组自己的按钮”（TouchController 的内置
// 预设自带完整虚拟按钮：摇杆/跳跃/聊天/暂停等，见上游
// BuiltinPresetsProviderImpl）。此外备份键 control.mod_touch_prev_preset_json
// 在真实设备上从未落盘（装机日志 "Getter could not find preference"），
// 关闭开关后无从恢复 —— mod 被永久锁死在空布局上，虚拟按钮再也不显示。
//
// 新语义（Task140）：
//   - 屏蔽控件开关只作用于启动器自身控件层（SurfaceViewController 的
//     ame139_modControlsHidden 门控），mod 的布局/配置启动器【永不触碰】；
//   - 本函数仅做一次性修复：config.json 的 preset 指针若指向我们写过的
//     空布局 uuid（Task134-139 污染），恢复备份或直接移除指针（mod 回落
//     内置默认预设 = 完整虚拟按钮）；用户手动在 mod 界面选的其它预设
//     一律不动。空布局预设文件保留（用户仍可在 mod 配置界面选用）。
// ★ Task261（右 Shift"又出问题了"根修——新实例默认键位家族）：
// 历轮病例链：Task181 净化器洗键（v1 标记止血）/ Task224 隔离目录换代重洗
// （v2 恢复）/ Task225 恢复只覆盖 v2 cohort（v3）。结构性盲区 = 【全新
// 实例】（新装实例、隔离新档、迁移后新建 instance）：options.txt 由 MC
// 生成默认 key_key.sneak=key.keyboard.left.shift，而用户布局里的潜行按钮
// 是右SHIFT(344) —— 按键事件链全绿但 MC 的潜行键位根本不在右 Shift =
// "右 SHIFT 按钮打空"（Task229 根因 (c) 同族）。Task229 的跨实例键位
// 同步只补【缺失】键行，默认行已存在 → 永不修复。
// 修法（JVM 启动前、MC 读 options.txt 之前）：活动控件布局含 344 按钮
// && 当前 options.txt 的 sneak 处于原版默认态 && v4 标记缺席 → 改绑
// key.keyboard.right.shift（旧数字格式 42→54）+ 写 v4 标记（一次性：
// 用户此后在游戏内主动改回左 Shift 不再被翻转，尊重用户后续选择）。
static void ame261_repairSneakBindingForRightShiftLayout(NSString *gameDir) {
    if (gameDir.length == 0) return;
    // 1. 活动布局是否含 344（profile 的 defaultTouchCtrl → controlmap/<名>）
    NSString *ame261_ctrlName = [PLProfiles resolveKeyForCurrentProfile:@"defaultTouchCtrl"];
    if (![ame261_ctrlName isKindOfClass:[NSString class]] || ame261_ctrlName.length == 0) return;
    NSString *ame261_ctrlPath = [NSString stringWithFormat:@"%s/controlmap/%@",
        getenv("POJAV_HOME"), ame261_ctrlName];
    NSData *ame261_ctrlData = [NSData dataWithContentsOfFile:ame261_ctrlPath];
    if (ame261_ctrlData.length == 0) return;
    id ame261_ctrlJson = [NSJSONSerialization JSONObjectWithData:ame261_ctrlData
                                                         options:0 error:nil];
    BOOL ame261_hasRShift = NO;
    NSMutableArray<id> *ame261_stack = [NSMutableArray array];
    if (ame261_ctrlJson != nil) [ame261_stack addObject:ame261_ctrlJson];
    while (ame261_stack.count > 0 && !ame261_hasRShift) {
        id ame261_node = ame261_stack.lastObject;
        [ame261_stack removeLastObject];
        if ([ame261_node isKindOfClass:[NSArray class]]) {
            for (id ame261_sub in (NSArray *)ame261_node) [ame261_stack addObject:ame261_sub];
        } else if ([ame261_node isKindOfClass:[NSDictionary class]]) {
            NSDictionary *ame261_dict = (NSDictionary *)ame261_node;
            for (id ame261_sub in ame261_dict.allValues) [ame261_stack addObject:ame261_sub];
            id ame261_kcs = ame261_dict[@"keycodes"];
            if ([ame261_kcs isKindOfClass:[NSArray class]]) {
                for (id ame261_kc in (NSArray *)ame261_kcs) {
                    if ([ame261_kc isKindOfClass:[NSNumber class]] && [ame261_kc intValue] == 344) {
                        ame261_hasRShift = YES;
                        break;
                    }
                }
            }
        }
    }
    if (!ame261_hasRShift) {
        NSLog(@"[Task261] sneak rebind repair: no RIGHT_SHIFT(344) button in active layout (%@), skip",
              ame261_ctrlName);
        return;
    }

    // 2. 当前实例 options.txt 的 sneak 现状
    NSString *ame261_optPath = [gameDir stringByAppendingPathComponent:@"options.txt"];
    NSString *ame261_content = [NSString stringWithContentsOfFile:ame261_optPath
                                                         encoding:NSUTF8StringEncoding
                                                            error:nil];
    if (ame261_content.length == 0) return;
    NSString *ame261_target = nil;
    for (NSString *ame261_ln in [ame261_content componentsSeparatedByString:@"\n"]) {
        if ([ame261_ln hasPrefix:@"key_key.sneak:"]) {
            NSString *ame261_val = [[ame261_ln substringFromIndex:@"key_key.sneak:".length]
                stringByTrimmingCharactersInSet:
                [NSCharacterSet characterSetWithCharactersInString:@"\r "]];
            // 仅在原版默认态修复（新键名/旧数字格式双形态，与 Task225 v3 同口径）
            if ([ame261_val isEqualToString:@"key.keyboard.left.shift"]) {
                ame261_target = @"key.keyboard.right.shift";
            } else if ([ame261_val isEqualToString:@"42"]) {
                ame261_target = @"54";
            }
            break;
        }
    }
    if (ame261_target == nil) {
        NSLog(@"[Task261] sneak rebind repair: sneak not in vanilla-default state, keep as-is");
        return;
    }

    // 3. v4 一次性标记（同目录，与 v1/v2/v3 同族）
    NSString *ame261_marker = [ame261_optPath stringByAppendingString:@".amethyst-keybinds-v4"];
    if ([NSFileManager.defaultManager fileExistsAtPath:ame261_marker]) {
        NSLog(@"[Task261] sneak rebind repair: v4 marker present, skip (one-shot)");
        return;
    }

    // 4. 备份 + 原子重写 + 写标记
    NSString *ame261_bak = [ame261_optPath stringByAppendingString:@".amethyst-bak"];
    [NSFileManager.defaultManager removeItemAtPath:ame261_bak error:nil];
    if (![NSFileManager.defaultManager copyItemAtPath:ame261_optPath
                                              toPath:ame261_bak
                                               error:nil]) {
        NSLog(@"[Task261] sneak rebind repair: backup failed, abort to avoid data loss");
        return;
    }
    NSMutableArray<NSString *> *ame261_out = [NSMutableArray array];
    for (NSString *ame261_ln in [ame261_content componentsSeparatedByString:@"\n"]) {
        if ([ame261_ln hasPrefix:@"key_key.sneak:"]) {
            [ame261_out addObject:[NSString stringWithFormat:@"key_key.sneak:%@", ame261_target]];
        } else {
            [ame261_out addObject:ame261_ln];
        }
    }
    NSString *ame261_new = [ame261_out componentsJoinedByString:@"\n"];
    BOOL ame261_ok = [ame261_new writeToFile:ame261_optPath atomically:YES
                                    encoding:NSUTF8StringEncoding error:nil];
    [@"" writeToFile:ame261_marker atomically:YES encoding:NSUTF8StringEncoding error:nil];
    NSLog(@"[Task261] sneak rebind repair: layout has RIGHT_SHIFT(344), sneak was vanilla-default "
          @"-> %@ (write=%@, marker=v4, options=%@)",
          ame261_target, ame261_ok ? @"OK" : @"FAILED", ame261_optPath);
}

static void ame140_remediateTouchControllerConfig(NSString *gameDir) {
    if (gameDir.length == 0) {
        return;
    }
    NSString *configFile = [gameDir stringByAppendingPathComponent:
        @"config/touchcontroller/config.json"];
    // Task134-139 曾写入的空布局预设 uuid（识别污染指针用）
    NSString *cleanUuid = @"0196a1ba-6e9a-7b4c-8d5e-3f2a1c0e9b7d";

    NSMutableDictionary *config = [NSMutableDictionary dictionary];
    NSDictionary *ame138_loaded = ame138_readJSONDictionary(configFile);
    if (ame138_loaded) {
        config = ame138_loaded.mutableCopy;
    }

    // 只在指针指向【我们的】空布局时动手（用户自选预设不动）
    NSDictionary *preset = [config[@"preset"] isKindOfClass:NSDictionary.class]
        ? config[@"preset"] : nil;
    BOOL pointsToClean = [preset isKindOfClass:NSDictionary.class] &&
        [preset[@"uuid"] isKindOfClass:NSString.class] &&
        [preset[@"uuid"] isEqualToString:cleanUuid];

    if (!pointsToClean) {
        // 从未污染，或用户已自选其它预设：不动配置
        return;
    }

    // 有备份（Task134 语义下存的）→ 恢复原值；无备份 → 移除指针回落内置默认
    NSString *backup = getPrefObject(@"control.mod_touch_prev_preset_json");
    if ([backup isKindOfClass:NSString.class] && backup.length > 0) {
        NSData *raw = [backup dataUsingEncoding:NSUTF8StringEncoding];
        id restored = [NSJSONSerialization JSONObjectWithData:raw options:0 error:nil];
        if (restored) {
            config[@"preset"] = restored;
        }
        setPrefObject(@"control.mod_touch_prev_preset_json", @"");
        ame138_writeJSON(config, configFile);
        NSLog(@"[TouchController] Task140: polluted empty-layout pointer remediated (backup restored) -- mod default/custom buttons return");
    } else {
        [config removeObjectForKey:@"preset"];
        ame138_writeJSON(config, configFile);
        NSLog(@"[TouchController] Task140: polluted empty-layout pointer removed -- mod falls back to built-in default preset (full virtual buttons)");
    }
}

// ============================================================================
// Task 158（Fix B）：JVM 启动前的游戏库完整性自愈闸门（非阻断）
//
// 病历（latestlog.forge，10cee5d 构建，1.20.1-forge-47.4.13 + 116 mods，
// Forge 走到 Minecraft.<init> 即闪退）：
//   java.lang.NoClassDefFoundError: com/mojang/text2speech/Narrator
//     at net.minecraft.client.GameNarrator.<init>
//
// 机制闭环（BootstrapLauncher 1.1.2 + securejarhandler 2.1.10 源码逐行实证，
// 见 scripts/task158_bl/ 取证产物）：
//   ① BootstrapLauncher.loadLegacyClassPath 回退读 java.class.path；我们的
//      PojavClassLoader.addURL 重写会把 generateLaunchClassPath 的每个游戏
//      jar 路径追加进该属性（Java 侧 generateLaunchClassPath 对不存在的文件
//      "Ignored non-exists file" 直接跳过）；
//   ② MC-BOOTSTRAP / GAME 模块层由这些 jar 模块化构成；ModuleClassLoader 的
//      父链是 boot/platform 层——系统类加载器（-cp 上的 launcher.jar 影子类）
//      对模块层【完全不可见】（Task154 起 launcher.jar 正确地在 ignoreList 里，
//      那次修复的代价就是模块层失去了 launcher.jar 携带的 com.mojang 桩）；
//   ③ 模块层里 com.mojang.text2speech 桩已由随包的 mojang-stubs.jar 补齐
//      （JavaApp/Makefile Task158 规则——它恒在 -cp → 恒在 java.class.path →
//      自动成为 MC-BOOTSTRAP 模块，GameNarrator 可加载）；
//   ④ 但【真实游戏库】缺失仍是模块层的静默黑洞：BootstrapLauncher 对不
//      存在的路径 Files.notExists → continue，磁盘上缺哪个 jar，哪个 jar 的
//      全部类就在模块层凭空消失——游戏内第一个触类点抛 NoClassDefFoundError，
//      用户看到的只是"Forge 闪退"。
//
// 本闸门把④变成可自愈/可诊断：JVM 启动前遍历合并版 JSON 的 libraries，
// 逐个核对磁盘存在性，缺者同步下载（官方源 → BMCLAPI 镜像双路），失败仅
// 记日志点名（非阻断——历史证明部分库缺失可被容忍，如 oshi/objc-bridge；
// 阻断会把"可容忍缺失"误伤成"无法启动"）。
// ============================================================================
static NSData *ame158_fetchSynchronous(NSString *urlString) {
    NSURL *ame158_url = [NSURL URLWithString:urlString];
    if (!ame158_url) return nil;
    NSURLSessionConfiguration *ame158_cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    ame158_cfg.timeoutIntervalForRequest = 20.0;
    ame158_cfg.timeoutIntervalForResource = 45.0;
    NSURLSession *ame158_session = [NSURLSession sessionWithConfiguration:ame158_cfg];
    dispatch_semaphore_t ame158_sem = dispatch_semaphore_create(0);
    __block NSData *ame158_result = nil;
    NSURLSessionDataTask *ame158_task = [ame158_session dataTaskWithURL:ame158_url
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            if (error == nil && data.length > 0 &&
                [response isKindOfClass:NSHTTPURLResponse.class] &&
                [(NSHTTPURLResponse *)response statusCode] == 200) {
                ame158_result = data;
            }
            dispatch_semaphore_signal(ame158_sem);
        }];
    [ame158_task resume];
    dispatch_semaphore_wait(ame158_sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(50.0 * NSEC_PER_SEC)));
    [ame158_task cancel];
    return ame158_result;
}

// BMCLAPI 镜像改写（与 ForgeDirectInstaller/PLMirrorCenter 同源的host 映射）
static NSString *ame158_bmclapiMirror(NSString *urlString) {
    NSString *ame158_mojang = @"https://libraries.minecraft.net/";
    NSString *ame158_forge = @"https://maven.minecraftforge.net/";
    if ([urlString hasPrefix:ame158_mojang]) {
        return [@"https://bmclapi2.bangbang93.com/libraries/"
            stringByAppendingString:[urlString substringFromIndex:ame158_mojang.length]];
    }
    if ([urlString hasPrefix:ame158_forge]) {
        return [@"https://bmclapi2.bangbang93.com/maven/"
            stringByAppendingString:[urlString substringFromIndex:ame158_forge.length]];
    }
    return nil;
}

// ═════════════════════════════════════════════════════════════════════
// ★ Task467（NeoForge processor 产物保环）：SRG/PATCHED/EXTRA 三类 processor
//   本地产物（install_profile processors 输出，官方 maven 从不发布——
//   ForgeDirectInstaller.m Step D 注释实锤）在 Modrinth 版本 json 写入
//   路径（无 installer 处理链）天然缺失。病历（装机 ffb71a0 latestlog
//   2026-11-22）：JIT/dyld 链修复后 FML 首次真达模组加载，
//   "Failed to find required file .../libraries/net/minecraft/client/
//   26.3-1/client-26.3-1-srg.jar" → FML 视角 minecraft/neoforge 双未安装
//   → 28 条模组依赖全 [MISSING] → ModLoadingException 致命错误屏 exit(1)。
//   既有一号门（本函数）与 Task428 完整性服务对无 downloads URL 条目
//   双双跳过/不修 = 结构性盲区。保环三层：
//     Tier A 搁浅回收：旧库根（版本轴统一/迁移前形态）探到即零流量拷贝；
//     Tier B processor 自愈：maven.neoforged.net 拉 installer → UZK 抽
//       install_profile.json → 工具链库预下载 → ForgeProcessorExecutor
//       本地生成（进程内 headless JVM 单次约束）→ 成功即复用 ame173
//       「重启并启动」弹窗收束（internal.autolaunch_profile 冷启自动续跑）；
//     Tier C 指引弹窗：自愈不可用/失败 → 新 i18n 双键
//       i18n_str_ame467_srg_missing{_title,} 指引重装，启动中断
//       （不再烧 JIT 等待烧进 FML 致命屏）。
// ═════════════════════════════════════════════════════════════════════

// maven 坐标 → 库相对路径（ForgeDirectInstaller mavenPathToRelativePath 同源语义）
static NSString *ame467_mavenNameToRelPath(NSString *ame467_name) {
    NSArray *ame467_seg = [ame467_name componentsSeparatedByString:@":"];
    if (ame467_seg.count < 3) return nil;
    NSString *ame467_group = ame467_seg[0];
    NSString *ame467_artifact = ame467_seg[1];
    NSString *ame467_version = ame467_seg[2];
    NSString *ame467_classifier = ame467_seg.count > 3 ? ame467_seg[3] : nil;
    NSString *ame467_file = ame467_classifier.length
        ? [NSString stringWithFormat:@"%@-%@-%@.jar", ame467_artifact, ame467_version, ame467_classifier]
        : [NSString stringWithFormat:@"%@-%@.jar", ame467_artifact, ame467_version];
    return [NSString stringWithFormat:@"%@/%@/%@/%@",
            [ame467_group stringByReplacingOccurrencesOfString:@"."
                                     withString:@"/"], ame467_artifact, ame467_version, ame467_file];
}

// NeoForge 目标判定（launchTarget id 或 libraries 坐标含 neoforge/fancymodloader）
static BOOL ame467_isNeoForgeTarget(NSDictionary *launchTarget) {
    NSString *ame467_vid = [launchTarget[@"id"] isKindOfClass:NSString.class] ? launchTarget[@"id"] : @"";
    if ([ame467_vid containsString:@"neoforge"]) return YES;
    NSArray *ame467_libs = [launchTarget[@"libraries"] isKindOfClass:NSArray.class] ? launchTarget[@"libraries"] : nil;
    for (NSDictionary *ame467_lib in ame467_libs) {
        if (![ame467_lib isKindOfClass:NSDictionary.class]) continue;
        NSString *ame467_name = [ame467_lib[@"name"] isKindOfClass:NSString.class] ? ame467_lib[@"name"] : @"";
        if ([ame467_name containsString:@"neoforged"] || [ame467_name containsString:@"fancymodloader"]) return YES;
    }
    return NO;
}

// 收集缺失的 processor 产物：无 downloads URL 且 name = group:artifact:version:
// classifier、classifier ∈ {srg, client, extra} 三类（jar-in-jar 无关，只看 json）
// ★Task471：入参换链合并库数组（Task428 同款 inheritsFrom 链合并，见
//   ame471_mergedLibraries）——child-only 扫描对「条目落父辈 json」的
//   Modrinth 导入形态天然漏报。
static NSArray<NSDictionary *> *ame467_missingProcessorArtifacts(NSArray *libs, NSString *libRoot) {
    NSMutableArray *ame467_missing = [NSMutableArray array];
    NSArray *ame467_libs = [libs isKindOfClass:NSArray.class] ? libs : nil;
    NSFileManager *ame467_fm = NSFileManager.defaultManager;
    for (NSDictionary *ame467_lib in ame467_libs) {
        if (![ame467_lib isKindOfClass:NSDictionary.class]) continue;
        if ([ame467_lib[@"skip"] boolValue]) continue;
        NSString *ame467_name = [ame467_lib[@"name"] isKindOfClass:NSString.class] ? ame467_lib[@"name"] : nil;
        if (!ame467_name) continue;
        NSArray *ame467_seg = [ame467_name componentsSeparatedByString:@":"];
        if (ame467_seg.count != 4) continue;   // 必须带 classifier 段
        NSString *ame467_classifier = ame467_seg[3];
        if (![ame467_classifier isEqualToString:@"srg"] &&
            ![ame467_classifier isEqualToString:@"client"] &&
            ![ame467_classifier isEqualToString:@"extra"]) continue;
        // ★Task471：URL 豁免撤销——srg/client/extra 三类是 installer processor
        //   本地生成产物（官方 maven 从不发布），json 携带的 URL 即便存在也
        //   不可依赖（ame158 URL 补链 404 即黑洞；MnPXaJV 判例的 FML 需要
        //   与 URL 有无无关，文件在场是唯一判据）。
        (void)ame467_lib[@"downloads"];
        NSString *ame467_rel = ame467_mavenNameToRelPath(ame467_name);
        if (!ame467_rel) continue;
        NSString *ame467_dest = [libRoot stringByAppendingPathComponent:ame467_rel];
        if ([ame467_fm fileExistsAtPath:ame467_dest]) continue;
        [ame467_missing addObject:@{@"name": ame467_name, @"rel": ame467_rel, @"dest": ame467_dest}];
    }
    return ame467_missing;
}

// Tier A 搁浅回收：版本轴统一/迁移前的历史库根探到即零流量拷贝
static NSUInteger ame467_strandedRecovery(NSArray<NSDictionary *> *missing, NSString *libRoot, NSString *vid) {
    if (missing.count == 0) return 0;
    const char *ame467_homeC = getenv("POJAV_HOME");
    if (!ame467_homeC || !*ame467_homeC) return 0;
    NSString *ame467_home = @(ame467_homeC);
    NSMutableArray<NSString *> *ame471_roots = [NSMutableArray array];
    // ★Task471：基础游戏根（POJAV_GAME_DIR）列入搁浅源——旧门口径的查库根
    //   正是它，历史安装产物最可能搁浅于此（MnPXaJV 判例：门 clean 71
    //   present 与实例轴缺失并存的唯一自洽解释）。
    const char *ame471_baseC = getenv("POJAV_GAME_DIR");
    if (ame471_baseC && *ame471_baseC) {
        NSString *ame471_baseRoot = [@(ame471_baseC) stringByAppendingPathComponent:@"libraries"];
        if (![ame471_roots containsObject:ame471_baseRoot]) [ame471_roots addObject:ame471_baseRoot];
    }
    [ame471_roots addObject:[ame467_home stringByAppendingPathComponent:@"libraries"]];
    if (vid.length > 0) {
        [ame471_roots addObject:[NSString stringWithFormat:@"%@/versions/%@/libraries",
                                 libRoot.stringByDeletingLastPathComponent, vid]];
    }
    NSFileManager *ame467_fm = NSFileManager.defaultManager;
    NSUInteger ame467_recovered = 0;
    for (NSDictionary *ame467_item in missing) {
        NSString *ame467_rel = ame467_item[@"rel"];
        NSString *ame467_dest = ame467_item[@"dest"];
        for (NSString *ame467_root in ame471_roots) {
            NSString *ame467_src = [ame467_root stringByAppendingPathComponent:ame467_rel];
            if (![ame467_fm fileExistsAtPath:ame467_src]) continue;
            [ame467_fm createDirectoryAtPath:ame467_dest.stringByDeletingLastPathComponent
                       withIntermediateDirectories:YES attributes:nil error:nil];
            NSError *ame467_err = nil;
            if ([ame467_fm copyItemAtPath:ame467_src toPath:ame467_dest error:&ame467_err]) {
                ame467_recovered++;
                NSLog(@"[JavaLauncher] Task467: stranded artifact recovered %@ (root=%@)", ame467_rel, ame467_root);
            } else {
                NSLog(@"[JavaLauncher] Task467: stranded copy failed %@ (%@)", ame467_rel, ame467_err.localizedDescription ?: @"unknown");
            }
            break;
        }
    }
    return ame467_recovered;
}

// Tier B：processor 自愈——installer 拉取 → install_profile 抽取 → 工具链库
// 预下载 → ForgeProcessorExecutor 本地生成（进程内 headless JVM 单次约束，
// 成功后本进程不得再进游戏 JVM —— 调用方复用 ame173「重启并启动」弹窗收束）
static BOOL ame467_runProcessorHeal(NSArray<NSDictionary *> *missing, NSDictionary *launchTarget, NSString *libRoot, NSString *gameDir) {
    if ([ForgeProcessorExecutor jvmUsedThisProcess]) {
        NSLog(@"[JavaLauncher] Task467: headless JVM already used this process -- Tier B unavailable");
        return NO;
    }
    NSString *ame467_vid = [launchTarget[@"id"] isKindOfClass:NSString.class] ? launchTarget[@"id"] : @"";
    NSString *ame467_mc = [launchTarget[@"inheritsFrom"] isKindOfClass:NSString.class] ? launchTarget[@"inheritsFrom"] : nil;
    if (ame467_mc.length == 0 || ame467_vid.length == 0) {
        NSLog(@"[JavaLauncher] Task467: inheritsFrom/id unavailable -- Tier B unavailable");
        return NO;
    }
    NSString *ame467_marker = [NSString stringWithFormat:@"%@-neoforge-", ame467_mc];
    if (![ame467_vid hasPrefix:ame467_marker]) {
        NSLog(@"[JavaLauncher] Task467: id %@ does not carry <mc>-neoforge- prefix -- Tier B unavailable", ame467_vid);
        return NO;
    }
    NSString *ame467_pureLoader = [ame467_vid substringFromIndex:ame467_marker.length];
    // installer URL 构造 1:1 对齐 PLComponentService ame429_installForgeLikeVendor
    // （同源勿漂移；NeoForge = 新坐标 net/neoforged/neoforge，1.20.1 才走老 forge 坐标）
    NSString *ame467_installerURL = [NSString stringWithFormat:
        @"https://maven.neoforged.net/releases/net/neoforged/neoforge/%@/neoforge-%@-installer.jar",
        ame467_pureLoader, ame467_pureLoader];
    NSLog(@"[JavaLauncher] Task467: Tier B fetching installer %@", ame467_installerURL);
    NSData *ame467_blob = ame158_fetchSynchronous(ame467_installerURL);
    if (!ame467_blob) {
        NSLog(@"[JavaLauncher] Task467: installer fetch failed -- Tier B unavailable");
        return NO;
    }
    NSString *ame467_tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:@"ame467-neoforge-installer.jar"];
    if (![ame467_blob writeToFile:ame467_tmp options:NSDataWritingAtomic error:nil]) {
        NSLog(@"[JavaLauncher] Task467: installer tmp write failed");
        return NO;
    }
    // install_profile.json 抽取（NeoForgeDirectInstaller dataFromZip 同源 UZK API）
    NSError *ame467_zipErr = nil;
    UZKArchive *ame467_archive = [[UZKArchive alloc] initWithPath:ame467_tmp error:&ame467_zipErr];
    NSData *ame467_profileData = ame467_archive
        ? [ame467_archive extractDataFromFile:@"install_profile.json" error:&ame467_zipErr] : nil;
    if (!ame467_profileData && ame467_archive) {
        ame467_profileData = [ame467_archive extractDataFromFile:@"/install_profile.json" error:nil];
    }
    if (!ame467_profileData) {
        NSLog(@"[JavaLauncher] Task467: install_profile.json extract failed (%@)", ame467_zipErr.localizedDescription ?: @"unknown");
        return NO;
    }
    NSError *ame467_jsonErr = nil;
    NSDictionary *ame467_profile = [NSJSONSerialization JSONObjectWithData:ame467_profileData
                                                                  options:0 error:&ame467_jsonErr];
    if (![ame467_profile isKindOfClass:NSDictionary.class] || ame467_jsonErr) {
        NSLog(@"[JavaLauncher] Task467: install_profile.json parse failed");
        return NO;
    }
    // processor 工具链库预下载（ForgeDirectInstaller Step C 同源语义：
    // processor 的 jar 与 classpath 全部来自这份清单）
    NSArray *ame467_toolLibs = [ame467_profile[@"libraries"] isKindOfClass:NSArray.class] ? ame467_profile[@"libraries"] : nil;
    NSUInteger ame467_toolFetched = 0, ame467_toolFailed = 0;
    for (NSDictionary *ame467_lib in ame467_toolLibs) {
        if (![ame467_lib isKindOfClass:NSDictionary.class]) continue;
        NSString *ame467_name = [ame467_lib[@"name"] isKindOfClass:NSString.class] ? ame467_lib[@"name"] : nil;
        NSDictionary *ame467_art = [ame467_lib[@"downloads"][@"artifact"] isKindOfClass:NSDictionary.class]
            ? ame467_lib[@"downloads"][@"artifact"] : nil;
        NSString *ame467_url = [ame467_art[@"url"] isKindOfClass:NSString.class] ? ame467_art[@"url"] : nil;
        if (!ame467_name || !ame467_url.length) continue;
        NSString *ame467_rel = [ame467_art[@"path"] isKindOfClass:NSString.class] && ((NSString *)ame467_art[@"path"]).length
            ? ame467_art[@"path"] : ame467_mavenNameToRelPath(ame467_name);
        if (!ame467_rel) continue;
        NSString *ame467_dest = [libRoot stringByAppendingPathComponent:ame467_rel];
        if ([NSFileManager.defaultManager fileExistsAtPath:ame467_dest]) continue;
        NSData *ame467_toolBlob = ame158_fetchSynchronous(ame467_url);
        if (!ame467_toolBlob) {
            NSString *ame467_mirror = ame158_bmclapiMirror(ame467_url);
            if (ame467_mirror) ame467_toolBlob = ame158_fetchSynchronous(ame467_mirror);
        }
        if (ame467_toolBlob) {
            [NSFileManager.defaultManager createDirectoryAtPath:ame467_dest.stringByDeletingLastPathComponent
                                       withIntermediateDirectories:YES attributes:nil error:nil];
            if ([ame467_toolBlob writeToFile:ame467_dest options:NSDataWritingAtomic error:nil]) {
                ame467_toolFetched++;
                continue;
            }
        }
        ame467_toolFailed++;
        NSLog(@"[JavaLauncher] Task467: toolchain fetch failed %@ (%@)", ame467_name, ame467_rel);
    }
    NSLog(@"[JavaLauncher] Task467: toolchain libraries fetched=%lu failed=%lu",
          (unsigned long)ame467_toolFetched, (unsigned long)ame467_toolFailed);
    // 本地生成（executor 自带 JVM 单次防御 + vanilla client/mojmaps 自拉）
    NSLog(@"[JavaLauncher] Task467: Tier B running processors (mc=%@ loader=%@) -- headless JVM, may take ~30s",
          ame467_mc, ame467_pureLoader);
    NSError *ame467_execErr = nil;
    BOOL ame467_ok = [ForgeProcessorExecutor runProcessorsWithProfile:ame467_profile
                                                         installerPath:ame467_tmp
                                                      minecraftVersion:ame467_mc
                                                           mainGameDir:gameDir
                                                          baseProgress:0.0
                                                         progressSpan:0.0
                                                             progress:nil
                                                                error:&ame467_execErr];
    if (!ame467_ok) {
        NSLog(@"[JavaLauncher] Task467: processors failed (%@)", ame467_execErr.localizedDescription ?: @"unknown");
        return NO;
    }
    // 产物验证（missing 清单逐项 fileExists）
    NSFileManager *ame467_fm = NSFileManager.defaultManager;
    for (NSDictionary *ame467_item in missing) {
        if (![ame467_fm fileExistsAtPath:ame467_item[@"dest"]]) {
            NSLog(@"[JavaLauncher] Task467: post-heal verification FAILED: %@ still missing", ame467_item[@"rel"]);
            return NO;
        }
    }
    NSLog(@"[JavaLauncher] Task467: Tier B SUCCESS -- %lu artifact(s) generated; restart required before game JVM",
          (unsigned long)missing.count);
    return YES;
}

// Tier C：指引弹窗（新 i18n 双键；既有弹窗家族同构——启动中断，不再烧 JIT
// 等待烧进 FML 致命屏。窗口遍历 = Task175 同款 boilerplate）
static void ame467_presentMissingArtifactDialog(NSArray<NSDictionary *> *missing) {
    NSString *ame467_first = missing.firstObject[@"rel"] ?: @"client-*-srg.jar";
    dispatch_async(dispatch_get_main_queue(), ^{
        UIAlertController *ame467_alert = [UIAlertController
            alertControllerWithTitle:localize(@"i18n_str_ame467_srg_missing_title", nil)
            message:[NSString stringWithFormat:localize(@"i18n_str_ame467_srg_missing", nil), ame467_first]
            preferredStyle:UIAlertControllerStyleAlert];
        UIWindow *ame467_key = nil;
        for (UIScene *ame467_scene in [UIApplication sharedApplication].connectedScenes) {
            if (![ame467_scene isKindOfClass:[UIWindowScene class]]) continue;
            if (@available(iOS 15.0, *)) {
                if (ame467_scene.activationState != UISceneActivationStateForegroundActive) continue;
            }
            for (UIWindow *ame467_win in ((UIWindowScene *)ame467_scene).windows) {
                if (ame467_win.isKeyWindow) { ame467_key = ame467_win; break; }
            }
            if (ame467_key) break;
        }
        // presentedViewController/present 链在 UIViewController 上（CI 判例 N+23：
        // UIWindow 无 presented 面——r0 编译雷 2274/2279，rootVC 下溯同 Task175）
        UIViewController *ame467_top = ame467_key.rootViewController;
        while (ame467_top.presentedViewController != nil) {
            ame467_top = ame467_top.presentedViewController;
        }
        [ame467_alert addAction:[UIAlertAction actionWithTitle:localize(@"resman.common.cancel", nil)
                                                        style:UIAlertActionStyleDefault handler:nil]];
        [ame467_top presentViewController:ame467_alert animated:YES completion:nil];
    });
}

// ★Task471（R2 链展开）：inheritsFrom 链展开（chain = [子, 父, 祖父...]，
//   Task428 PLGameIntegrityService 同款解析口径，根 = 启动链 gameDir/versions）。
static NSArray<NSDictionary *> *ame471_versionChainFrom(NSDictionary *child, NSString *gameDir) {
    NSMutableArray<NSDictionary *> *ame471_chain = [NSMutableArray array];
    if (![child isKindOfClass:NSDictionary.class]) return ame471_chain;
    [ame471_chain addObject:child];
    // ★Task478（闪退二连根修）：inheritsFrom 父辈版本 JSON 的 versions 根双口径
    //   ——Task473 隔离布局下 gameDir 即 versions/<vid> 本身，<gameDir>/versions
    //   不存在；父辈版本永远落在主根 versions/ 下（ZL2GamePath gameHome 单一
    //   入口）。经典共享根（gameDir/versions）保留为第二候选（历史形态零回归）。
    // ★Task480：几何共享根候选（Task479 判例②同款语义：解析符号链接 + 尾段
    //   versions/<vid> 上提两级 = 共享根）——ame287 alias 形态下 gameHome 与
    //   alias 双候选都不落在物理 versions/ 兄弟位（f9c9205 装机 latestlog
    //   yslnZnW 实锚 chain truncated），补共享根口径后 inheritsFrom 父辈链走全，
    //   与 Java 侧 ame480 几何候选同一家法（JavaApp/Tools.java 同轮根修）。
    NSMutableArray<NSString *> *ame471_roots = [NSMutableArray arrayWithArray:@[
        [ZL2GamePath gameHome], gameDir,
    ]];
    {
        NSString *ame480_real = [gameDir stringByResolvingSymlinksInPath];
        NSString *ame480_versions = [ame480_real stringByDeletingLastPathComponent];
        if ([[ame480_versions lastPathComponent] isEqualToString:@"versions"]) {
            NSString *ame480_shared = [ame480_versions stringByDeletingLastPathComponent];
            if (ame480_shared.length > 0 && ![ame471_roots containsObject:ame480_shared]) {
                [ame471_roots addObject:ame480_shared];
            }
        }
    }
    NSString *ame471_cursor = [child[@"inheritsFrom"] isKindOfClass:NSString.class]
        ? child[@"inheritsFrom"] : nil;
    NSInteger ame471_guard = 0;
    while (ame471_cursor.length > 0 && ame471_guard++ < 8) {
        NSDictionary *ame471_parent = nil;
        NSString *ame471_parentPath = nil;
        for (NSString *ame471_root in ame471_roots) {
            ame471_parentPath = [[[ame471_root stringByAppendingPathComponent:@"versions"]
                stringByAppendingPathComponent:ame471_cursor]
                stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.json", ame471_cursor]];
            // ★Task478：ame478_jsonDictFromFile nil 守卫（旧裸调 JSONObjectWithData
            //   在父辈 JSON 缺席时抛 'data parameter is nil' = 同族闪退第二雷）。
            ame471_parent = ame478_jsonDictFromFile(ame471_parentPath);
            if (ame471_parent) break;
        }
        if (![ame471_parent isKindOfClass:NSDictionary.class]) {
            NSLog(@"[JavaLauncher] Task471: inheritsFrom parent JSON unreadable (%@) -- chain truncated", ame471_parentPath);
            break;
        }
        [ame471_chain addObject:ame471_parent];
        ame471_cursor = [ame471_parent[@"inheritsFrom"] isKindOfClass:NSString.class]
            ? ame471_parent[@"inheritsFrom"] : nil;
    }
    return ame471_chain;
}

// ★Task471（R2 链合并）：从最父辈向子辈收敛，子辈同组覆盖（组键 = name 的
//   最后冒号前段，Task428 库合并同语义，杜绝父辈同组条目遮蔽子辈覆盖）。
static NSArray<NSDictionary *> *ame471_mergedLibraries(NSDictionary *launchTarget, NSString *gameDir) {
    NSArray<NSDictionary *> *ame471_chain = ame471_versionChainFrom(launchTarget, gameDir);
    NSMutableArray<NSDictionary *> *ame471_merged = [NSMutableArray array];
    for (NSInteger ame471_i = (NSInteger)ame471_chain.count - 1; ame471_i >= 0; ame471_i--) {
        NSArray *ame471_arr = [ame471_chain[ame471_i][@"libraries"] isKindOfClass:NSArray.class]
            ? ame471_chain[ame471_i][@"libraries"] : nil;
        for (NSDictionary *ame471_lib in ame471_arr) {
            if (![ame471_lib isKindOfClass:NSDictionary.class]) continue;
            NSString *ame471_name = [ame471_lib[@"name"] isKindOfClass:NSString.class]
                ? ame471_lib[@"name"] : nil;
            if (ame471_name.length == 0) continue;
            NSRange ame471_colon = [ame471_name rangeOfString:@":" options:NSBackwardsSearch];
            if (ame471_colon.location == NSNotFound || ame471_colon.location == 0) continue;
            NSString *ame471_group = [ame471_name substringToIndex:ame471_colon.location];
            BOOL ame471_replaced = NO;
            for (NSUInteger ame471_j = 0; ame471_j < ame471_merged.count; ame471_j++) {
                NSString *ame471_existing = [ame471_merged[ame471_j][@"name"] isKindOfClass:NSString.class]
                    ? ame471_merged[ame471_j][@"name"] : nil;
                NSRange ame471_eColon = [ame471_existing rangeOfString:@":" options:NSBackwardsSearch];
                if (ame471_eColon.location != NSNotFound && ame471_eColon.location > 0 &&
                    [[ame471_existing substringToIndex:ame471_eColon.location] isEqualToString:ame471_group]) {
                    ame471_merged[ame471_j] = ame471_lib;   // 子辈覆盖父辈
                    ame471_replaced = YES;
                    break;
                }
            }
            if (!ame471_replaced) [ame471_merged addObject:ame471_lib];
        }
    }
    return ame471_merged;
}

// ★Task471：缺失收集统一入口（链合并扫描 + rel 去重）——保环主入口两次收集
//   （初扫 + Tier A 回收后复扫）共用，口径单一。
static NSArray<NSDictionary *> *ame471_collectMissing(NSDictionary *launchTarget, NSString *gameDir, NSString *libRoot) {
    NSArray<NSDictionary *> *ame471_libs = ame471_mergedLibraries(launchTarget, gameDir);
    NSArray<NSDictionary *> *ame471_jsonMissing = ame467_missingProcessorArtifacts(ame471_libs, libRoot);
    NSMutableDictionary<NSString *, NSDictionary *> *ame471_index = [NSMutableDictionary dictionary];
    for (NSDictionary *ame471_item in ame471_jsonMissing) {
        ame471_index[ame471_item[@"rel"]] = ame471_item;
    }
    return ame471_index.allValues;
}

// 保环主入口：YES = 产物齐备可继续启动；NO = 已弹窗收束（Tier B 重启链 /
// Tier C 指引），调用方中断启动（return 1，不进 JIT 等待）
static BOOL ame467_processorArtifactRescue(NSDictionary *launchTarget, NSString *libRoot, NSString *gameDir) {
    if (!ame467_isNeoForgeTarget(launchTarget)) return YES;   // 原版/Fabric 零触碰
    NSString *ame467_vid = [launchTarget[@"id"] isKindOfClass:NSString.class] ? launchTarget[@"id"] : @"";
    NSArray *ame467_missing = ame471_collectMissing(launchTarget, gameDir, libRoot);
    NSLog(@"[JavaLauncher] Task471: rescue scan launch-root=%@ missing=%lu",
          libRoot, (unsigned long)ame467_missing.count);
    if (ame467_missing.count == 0) return YES;
    NSLog(@"[JavaLauncher] Task467: %lu processor artifact(s) missing (NeoForge target %@) -- rescue chain engaged",
          (unsigned long)ame467_missing.count, ame467_vid);
    NSUInteger ame467_recovered = ame467_strandedRecovery(ame467_missing, libRoot, ame467_vid);
    ame467_missing = ame471_collectMissing(launchTarget, gameDir, libRoot);   // 重新收集（Task471 链合并口径同初扫）
    if (ame467_missing.count == 0) {
        NSLog(@"[JavaLauncher] Task467: Tier A recovered %lu stranded artifact(s) -- launch continues",
              (unsigned long)ame467_recovered);
        return YES;
    }
    if (ame467_runProcessorHeal(ame467_missing, launchTarget, libRoot, gameDir)) {
        ame173_showJvmUsedRestartDialog(PLProfiles.current.selectedProfileName ?: @"");
        return NO;   // 进程内 headless JVM 已创建——本进程不得再进游戏 JVM
    }
    NSLog(@"[JavaLauncher] Task467: rescue exhausted -- aborting launch with guidance dialog");
    ame467_presentMissingArtifactDialog(ame467_missing);
    return NO;
}

static BOOL ame158_repairMissingLibraries(NSDictionary *launchTarget, NSString *launchGameDir) {
    const char *ame158_gameDir = getenv("POJAV_GAME_DIR");
    if (!ame158_gameDir || !*ame158_gameDir) return YES;
    NSArray *ame158_libs = [launchTarget[@"libraries"] isKindOfClass:NSArray.class]
        ? launchTarget[@"libraries"] : nil;
    if (ame158_libs.count == 0) return YES;

    NSFileManager *ame158_fm = NSFileManager.defaultManager;
    // ★Task471：库根对齐启动链——优先显式 launchGameDir（JVM chdir 同根，
    //   MnPXaJV 判例：门查 POJAV_GAME_DIR 基础根 71 present 而 FML 查实例轴
    //   根即死）；POJAV_GAME_DIR 仅兜底（无实例轴时与旧口径等价）。
    NSString *ame158_libRoot = (launchGameDir.length > 0)
        ? [launchGameDir stringByAppendingPathComponent:@"libraries"]
        : [@(ame158_gameDir) stringByAppendingPathComponent:@"libraries"];
    NSUInteger ame158_present = 0, ame158_repaired = 0, ame158_failed = 0, ame158_skipped = 0;

    for (NSDictionary *ame158_lib in ame158_libs) {
        if (![ame158_lib isKindOfClass:NSDictionary.class]) continue;
        NSString *ame158_name = [ame158_lib[@"name"] isKindOfClass:NSString.class]
            ? ame158_lib[@"name"] : nil;
        // 与 Java 侧 preProcessLibraries 的 _skip 集合同步：LWJGL 自带、
        // text2speech 由 mojang-stubs 桩提供（真实 jar 进 classpath 会与桩
        // split-package，Task158 语义下必须留在 classpath 之外）、twitch 弃用。
        if (!ame158_name ||
            [ame158_name hasPrefix:@"org.lwjgl:"] ||
            [ame158_name hasPrefix:@"com.mojang:text2speech"] ||
            [ame158_name hasPrefix:@"net.java.dev.jna:platform:"] ||
            [ame158_name hasPrefix:@"tv.twitch"]) {
            ame158_skipped++;
            continue;
        }
        // client 伪库条目（tweakVersionJson 添加，path 相对 libraries 的 ../versions）
        if ([ame158_lib[@"skip"] boolValue]) { ame158_skipped++; continue; }
        // OS 规则（iOS 视作 osx）：规则不允许的 natives 类库不需要
        id ame158_rules = ame158_lib[@"rules"];
        if ([ame158_rules isKindOfClass:NSArray.class] &&
            [(NSArray *)ame158_rules count] > 0 &&
            ![MinecraftResourceUtils evaluateRules:(NSArray *)ame158_rules]) {
            ame158_skipped++;
            continue;
        }
        NSDictionary *ame158_artifact =
            [ame158_lib[@"downloads"][@"artifact"] isKindOfClass:NSDictionary.class]
                ? ame158_lib[@"downloads"][@"artifact"] : nil;
        NSString *ame158_rel = [ame158_artifact[@"path"] isKindOfClass:NSString.class]
            ? ame158_artifact[@"path"] : nil;
        // 相对路径含 ".."（版本 jar 伪条目）或无 path 的条目不由本闸门处理
        if (!ame158_rel || [ame158_rel containsString:@".."]) { ame158_skipped++; continue; }
        NSString *ame158_dest = [ame158_libRoot stringByAppendingPathComponent:ame158_rel];
        if ([ame158_fm fileExistsAtPath:ame158_dest]) { ame158_present++; continue; }

        NSString *ame158_url = [ame158_artifact[@"url"] isKindOfClass:NSString.class]
            ? ame158_artifact[@"url"] : nil;
        if (!ame158_url) {
            ame158_failed++;
            NSLog(@"[JavaLauncher] Task158: library jar missing and no download URL: %@ (%@)",
                  ame158_name, ame158_dest.lastPathComponent);
            continue;
        }
        NSLog(@"[JavaLauncher] Task158: downloading missing library jar: %@", ame158_name);
        NSData *ame158_blob = ame158_fetchSynchronous(ame158_url);
        if (!ame158_blob) {
            NSString *ame158_mirror = ame158_bmclapiMirror(ame158_url);
            if (ame158_mirror) {
                ame158_blob = ame158_fetchSynchronous(ame158_mirror);
            }
        }
        if (ame158_blob) {
            NSString *ame158_parent = ame158_dest.stringByDeletingLastPathComponent;
            [ame158_fm createDirectoryAtPath:ame158_parent
                      withIntermediateDirectories:YES attributes:nil error:nil];
            if ([ame158_blob writeToFile:ame158_dest options:NSDataWritingAtomic error:nil]) {
                ame158_repaired++;
                NSLog(@"[JavaLauncher] Task158: repaired %@ (%lu bytes)",
                      ame158_dest.lastPathComponent, (unsigned long)ame158_blob.length);
                continue;
            }
        }
        ame158_failed++;
        NSLog(@"[JavaLauncher] Task158: could NOT download missing library %@ -- classes in this jar will be absent (possible in-game NoClassDefFoundError)", ame158_name);
    }

    if (ame158_repaired > 0 || ame158_failed > 0) {
        NSLog(@"[JavaLauncher] Task158: library gate summary: %lu present, %lu repaired, %lu failed, %lu skipped",
              (unsigned long)ame158_present, (unsigned long)ame158_repaired,
              (unsigned long)ame158_failed, (unsigned long)ame158_skipped);
    } else {
        NSLog(@"[JavaLauncher] Task158: library gate clean (%lu present, %lu skipped)",
              (unsigned long)ame158_present, (unsigned long)ame158_skipped);
    }

    // ★Task467：NeoForge processor 产物保环（SRG/PATCHED/EXTRA 无 URL 条目
    // 是本门与 Task428 的共同盲区——三层保环见上方 ame467 块注释）。
    // ★Task471：libRoot/gameDir 全部换启动链解析根（launchGameDir）——
    //   Tier B ForgeProcessorExecutor 的 mainGameDir 同根，自愈产物落位
    //   FML 实际查找处（否则自愈成功也救不了实例轴）。
    return ame467_processorArtifactRescue(launchTarget, ame158_libRoot,
        launchGameDir.length > 0 ? launchGameDir : @(ame158_gameDir));
}

// Task181：老 Forge（1.x 谱系）SplashProgress 禁用（1.8.9+vgpu 会话崩溃根修）。
// 病历（afa23a6 装机 latestlog.txt，Forge 11.15.1.2318 + libvgpu）：
//   1. Forge 1.7.x–1.12.2 的 SplashProgress 在独立线程（Thread-7）里抢 GL
//      上下文做闪屏纹理——日志实锤 "Texture creation: Invalid enum"
//      （SplashProgress.checkGLError）+ eglCreateWindowSurface 0x3003；
//   2. 随后主线程 LoadingScreenRenderer 构造 Framebuffer 时
//      glCheckFramebufferStatus 返回 unknown status:0 → 崩溃（splash 线程
//      与主线程的 GL 状态在共享 ctx 上互相踩踏）。
// 移动端单上下文环境无法承载 SplashProgress 的多线程 GL 模型，Pojav 系
// 对老 Forge 的标准处理就是禁用 splash。规则：文件不存在 → 写
// enabled=false 最小配置；存在且 enabled=true → 备份后就地改 false；
// 已是 false → 不动。仅 Forge 1.x 谱系生效（vanilla/fabric/neoforge 不写；
// 1.13+ Forge 已移除 SplashProgress，写了也无害，但一并限 1.x 保持最小面）。
static void ame181_disableLegacyForgeSplash(NSString *gameDir, NSString *versionId) {
    if (![gameDir isKindOfClass:[NSString class]] || gameDir.length == 0) return;
    if (![versionId isKindOfClass:[NSString class]] || versionId.length == 0) return;
    NSString *ame181_lower = versionId.lowercaseString;
    if ([ame181_lower rangeOfString:@"neoforge"].location != NSNotFound) return;  // NeoForge 26.x earlydisplay 另案（Task181 已修 GLFW 指针错位）
    if ([ame181_lower rangeOfString:@"forge"].location == NSNotFound) return;
    if (ame98_mcMajorFromVersionId(versionId) != 1) return;  // 仅 1.x 谱系

    NSString *ame181_cfgDir = [gameDir stringByAppendingPathComponent:@"config"];
    NSString *ame181_path = [ame181_cfgDir stringByAppendingPathComponent:@"splash.properties"];
    NSFileManager *ame181_fm = [NSFileManager defaultManager];
    if (![ame181_fm fileExistsAtPath:ame181_path]) {
        [ame181_fm createDirectoryAtPath:ame181_cfgDir
              withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *ame181_body = @"# Written by Amethyst (Task181): SplashProgress disabled -- its background-thread GL breaks single-context mobile renderers.\nenabled=false\n";
        if ([ame181_body writeToFile:ame181_path atomically:YES encoding:NSUTF8StringEncoding error:nil]) {
            NSLog(@"[JavaLauncher] Task181: legacy Forge splash disabled (wrote %@, versionId=%@)", ame181_path.lastPathComponent, versionId);
        }
        return;
    }
    // 已有文件：只改 enabled 行（备份 .amethyst-bak）。
    NSString *ame181_old = [NSString stringWithContentsOfFile:ame181_path encoding:NSUTF8StringEncoding error:nil];
    if (![ame181_old isKindOfClass:[NSString class]]) return;
    if ([ame181_old rangeOfString:@"enabled=false"].location != NSNotFound) return;  // 已禁用
    NSArray<NSString *> *ame181_lines = [ame181_old componentsSeparatedByString:@"\n"];
    NSMutableArray<NSString *> *ame181_out = [NSMutableArray arrayWithCapacity:ame181_lines.count];
    BOOL ame181_flipped = NO;
    for (NSString *ame181_line in ame181_lines) {
        if (!ame181_flipped && [ame181_line hasPrefix:@"enabled"]) {
            [ame181_out addObject:@"enabled=false"];
            ame181_flipped = YES;
        } else {
            [ame181_out addObject:ame181_line];
        }
    }
    if (!ame181_flipped) {
        // 文件里没有 enabled 行（异常档案）：追加一行。
        [ame181_out addObject:@"enabled=false"];
        ame181_flipped = YES;
    }
    NSString *ame181_bak = [ame181_path stringByAppendingString:@".amethyst-bak"];
    [ame181_fm removeItemAtPath:ame181_bak error:nil];
    if ([ame181_fm copyItemAtPath:ame181_path toPath:ame181_bak error:nil]) {
        NSString *ame181_new = [ame181_out componentsJoinedByString:@"\n"];
        if ([ame181_new writeToFile:ame181_path atomically:YES encoding:NSUTF8StringEncoding error:nil]) {
            NSLog(@"[JavaLauncher] Task181: legacy Forge splash disabled (flipped enabled->false in existing %@, backup kept, versionId=%@)",
                  ame181_path.lastPathComponent, versionId);
        }
    } else {
        NSLog(@"[JavaLauncher] Task181: WARN backup failed, leaving splash.properties untouched (%@)", ame181_path.lastPathComponent);
    }
}

// ==================== Task 217：自动渲染器智能化（崩溃自学 + 决策留痕） ====================
//
// 设计要点（病历与边界）：
// - 裁决信号选用 hs_err_pid*.log 的 mtime：JVM 收到 SIGSEGV/SIGILL/SIGABRT
//   等致命信号时由 -XX:ErrorFile 写出（Task 27 定向到 POJAV_HOME）；而
//   FastQuit / 正常退出走 exit(0)，不落 hs_err——两类死亡天然可区分。
//   SIGKILL（内存 jetsam）不落 hs_err，会被误判为"干净"——保守方向的
//   假阴性（宁可漏学不误学），内存类死亡另有诊断链（Task106 病历）。
// - 计数与拉黑存实例偏好（launcher_preferences.plist，get/setPrefObject
//   通道）：auto 渲染器本就是 profile 级语义，实例粒度已覆盖单版本实例
//   的主流形态；多 profile 共实例时共享一份学习状态，方向仍正确。
// - 显式选择的渲染器永远不经此链（本函数只在 AMETHYST_RENDERER=="auto"
//   分支被调用）；用户手动显式选回被拉黑的渲染器时，顺手清掉其拉黑态
//   （逃生舱：学习永不绑架用户意图）。
// - 连败阈值 2：一次崩溃可能是偶发（mod 冲突/瞬时资源），两次连续信号级
//   死亡才定性为渲染器问题；干净会话即清零计数。

/// 渲染器在主 bundle Frameworks/ 下的存在性（与 Task144 内联检查同口径）。
static BOOL ame217_rendererDylibPresent(const char *rendererName) {
    if (!rendererName || !rendererName[0]) return NO;
    NSString *path = [NSBundle.mainBundle.bundlePath
        stringByAppendingPathComponent:[@"Frameworks" stringByAppendingPathComponent:@(rendererName)]];
    return [NSFileManager.defaultManager fileExistsAtPath:path];
}

/// Task217：裁决上一会话（崩溃自学的记分员）。在每次 auto 解析前调用。
/// 读哨兵（.ame217_session："<renderer>|<epoch>"）→ 扫描 POJAV_HOME 下
/// mtime 晚于哨兵时间的 hs_err_pid*.log：有 = 上一会话信号级死亡 → 经
/// CrashAnalyzer 分型后记连败（OOM 不记锅、渲染器归因优先）；无 = 干净
/// 会话 → 清该渲染器连败。哨兵读后即删（幂等，单次裁决）。
///
/// Task218 升级（用户指令："依据判断脚本和参考 FCL 改进崩溃识别"）：
///   1. 取"最新"hs_err（旧实现对目录序首个命中即 break，多崩溃文件并存的
///      场景可能裁决到旧文件）；
///   2. 读 hs_err 内容分型（信号 / OOM / Problematic frame / native 帧），
///      而不是只看文件存在；
///   3. OOM 不记渲染器连败（内存不足不是渲染器的锅），诊断走降内存建议；
///   4. 渲染器归因：崩溃帧命中渲染器家族库时，连败记在被归因渲染器头上
///      （即使 auto 会话解析的是另一个——同库族伴生崩溃不再张冠李戴）；
///   5. FCL 式诊断弹窗：每个崩溃文件只弹一次，呈现分型 + 处置建议 +
///      "查看崩溃报告"（系统分享面板导出 hs_err 原文件）。

/// Task218：FCL 式崩溃诊断弹窗（定义见下方；先声明供裁决器调用）。
static void ame218_showCrashDiagnosis(NSDictionary *diag, NSString *hsErrPath,
                                      BOOL blacklisted, NSString *failRenderer);

static void ame217_autoRendererAdjudicateLastSession(void) {
    NSString *home = @(getenv("POJAV_HOME"));
    if (home.length == 0) return;
    NSString *sentinelPath = [home stringByAppendingPathComponent:@".ame217_session"];
    NSString *sentinel = [NSString stringWithContentsOfFile:sentinelPath
        encoding:NSUTF8StringEncoding error:nil];
    [NSFileManager.defaultManager removeItemAtPath:sentinelPath error:nil];
    if (sentinel.length == 0) return;

    NSArray<NSString *> *parts = [sentinel componentsSeparatedByString:@"|"];
    if (parts.count < 2) return;
    NSString *renderer = parts[0];
    long long epoch = [parts[1] longLongValue];
    if (renderer.length == 0 || epoch <= 0) return;

    // Task218：多崩溃文件并存时取 mtime 最新的一份（旧实现目录序首个即
    // break——裁决到旧文件会把上上会话的死法记到本会话头上）。
    NSString *newestHsErr = nil;
    NSTimeInterval newestMtime = 0;
    for (NSString *entry in [NSFileManager.defaultManager contentsOfDirectoryAtPath:home error:nil]) {
        if (![entry hasPrefix:@"hs_err_pid"] || ![entry hasSuffix:@".log"]) continue;
        NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:
            [home stringByAppendingPathComponent:entry] error:nil];
        NSDate *mtime = attrs.fileModificationDate;
        if (!mtime) continue;
        NSTimeInterval t = [mtime timeIntervalSince1970];
        if (t >= (NSTimeInterval)(epoch - 2) && t > newestMtime) {
            newestMtime = t;
            newestHsErr = entry;
        }
    }

    if (newestHsErr) {
        // ---- Task218 分型（CrashAnalyzer：信号 / OOM / 渲染器归因）----
        NSString *hsErrPath = [home stringByAppendingPathComponent:newestHsErr];
        NSDictionary *diag = [CrashAnalyzer analyzeHsErrFile:hsErrPath];
        BOOL isOOM = [diag[@"isOOM"] boolValue];
        NSString *blamed = diag[@"blamedRenderer"];

        if (isOOM) {
            // OOM：内存不足不是渲染器的锅（判断脚本口径：insufficient memory
            // 头）。连败不动，诊断弹窗给降内存/砍模组建议。
            NSLog(@"[JavaLauncher] Task218: last session (%@) classified OOM (signal %@) -- renderer fail counts untouched",
                  newestHsErr, diag[@"signal"]);
        } else {
            // 归因优先：崩溃帧命中渲染器家族库 -> 连败记它；否则记 auto
            // 会话渲染器（Task217 保守语义）。
            NSString *failRenderer = blamed ?: renderer;
            if (blamed && ![blamed isEqualToString:renderer]) {
                NSLog(@"[JavaLauncher] Task218: crash frames blame '%@' while auto session ran '%@' -- counting against the blamed renderer",
                      blamed, renderer);
            }
            NSString *failKey = [NSString stringWithFormat:@"ame217.autoRendererFails.%@", failRenderer];
            NSInteger fails = getPrefInt(failKey) + 1;
            if (fails >= 2) {
                NSString *blacklist = getPrefObject(@"ame217.autoRendererBlacklist");
                NSString *entry = [NSString stringWithFormat:@",%@", failRenderer];
                if (![blacklist isKindOfClass:[NSString class]] ||
                    ![blacklist containsString:failRenderer]) {
                    NSString *merged = ([blacklist isKindOfClass:[NSString class]] && blacklist.length > 0)
                        ? [blacklist stringByAppendingString:entry] : failRenderer;
                    setPrefObject(@"ame217.autoRendererBlacklist", merged);
                    NSLog(@"[JavaLauncher] Task217: auto renderer '%@' BLACKLISTED after %ld consecutive hs_err sessions (last: %@) -- auto falls to next candidate",
                          failRenderer, (long)fails, newestHsErr);
                }
                setPrefObject(failKey, @0);
                // 拉黑即弹诊断（含降级提示），不复用文件级去重键
                ame218_showCrashDiagnosis(diag, hsErrPath, YES, failRenderer);
                return;
            } else {
                setPrefObject(failKey, @(fails));
                NSLog(@"[JavaLauncher] Task217: last session (%@) died with hs_err under auto renderer '%@' (blamed: %@) -- fail count %ld/2",
                      newestHsErr, renderer, blamed ?: renderer, (long)fails);
            }
        }

        // ---- FCL 式诊断弹窗（每个崩溃文件只弹一次）----
        NSString *shownKey = @"ame218.crashDialogShownFor";
        NSString *shownFor = getPrefObject(shownKey);
        if (![shownFor isKindOfClass:[NSString class]] || ![shownFor isEqualToString:newestHsErr]) {
            setPrefObject(shownKey, newestHsErr);
            ame218_showCrashDiagnosis(diag, hsErrPath, NO, nil);
        }
    } else {
        NSString *failKey = [NSString stringWithFormat:@"ame217.autoRendererFails.%@", renderer];
        if (getPrefInt(failKey) > 0) {
            NSLog(@"[JavaLauncher] Task217: last session under auto renderer '%@' was clean -- fail count reset", renderer);
        }
        setPrefObject(failKey, @0);
    }
}

/// Task218：FCL 式崩溃诊断弹窗（参考 Fold Craft Launcher 的崩溃呈现：
/// 崩溃类型 + 可能原因 + 处置建议，而不是只在后台记一笔）。非阻塞——
/// 弹窗出现时本次启动照常进行；"查看崩溃报告"经系统分享面板导出
/// hs_err 原文件（与 Task175 弹窗同款 top-VC 呈现链，本文件已验证）。
static void ame218_showCrashDiagnosis(NSDictionary *diag, NSString *hsErrPath, BOOL blacklisted, NSString *failRenderer) {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSString *signal = diag[@"signal"] ?: @"(unknown)";
        NSString *frame = diag[@"problematicFrame"] ?: @"";
        NSString *body = nil;
        if ([diag[@"isOOM"] boolValue]) {
            body = [NSString stringWithFormat:localize(@"ame218.crash.oom.body", nil), signal];
        } else if (diag[@"blamedRenderer"]) {
            body = [NSString stringWithFormat:localize(@"ame218.crash.renderer.body", nil),
                    signal, diag[@"blamedRenderer"], frame];
        } else {
            body = [NSString stringWithFormat:localize(@"ame218.crash.unknown.body", nil), signal, frame];
        }
        if (blacklisted) {
            body = [body stringByAppendingString:
                [NSString stringWithFormat:localize(@"ame218.crash.blacklisted", nil), failRenderer ?: @""]];
        }

        UIAlertController *alert = [UIAlertController
            alertControllerWithTitle:localize(@"ame218.crash.title", nil)
                             message:body
                      preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:localize(@"ame218.crash.view", nil)
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *a) {
            // 系统分享面板导出 hs_err 原文件（存储到"文件"App / AirDrop / 反馈渠道）
            NSURL *ame218_fileURL = [NSURL fileURLWithPath:hsErrPath];
            UIActivityViewController *ame218_share =
                [[UIActivityViewController alloc] initWithActivityItems:@[ame218_fileURL]
                                                 applicationActivities:nil];
            UIViewController *ame218_top = nil;
            for (UIWindowScene *ame218_scene in UIApplication.sharedApplication.connectedScenes.allObjects) {
                if (ame218_scene.activationState == UISceneActivationStateForegroundActive &&
                    ame218_scene.windows.count > 0) {
                    ame218_top = ame218_scene.windows.firstObject.rootViewController;
                    while (ame218_top.presentedViewController != nil) {
                        ame218_top = ame218_top.presentedViewController;
                    }
                    break;
                }
            }
            if (ame218_top) {
                [ame218_top presentViewController:ame218_share animated:YES completion:nil];
            }
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:localize(@"ame218.crash.ok", nil)
                                                  style:UIAlertActionStyleCancel
                                                handler:nil]];

        UIViewController *ame218_presenter = nil;
        for (UIWindowScene *ame218_scene in UIApplication.sharedApplication.connectedScenes.allObjects) {
            if (ame218_scene.activationState == UISceneActivationStateForegroundActive &&
                ame218_scene.windows.count > 0) {
                ame218_presenter = ame218_scene.windows.firstObject.rootViewController;
                while (ame218_presenter.presentedViewController != nil) {
                    ame218_presenter = ame218_presenter.presentedViewController;
                }
                break;
            }
        }
        if (ame218_presenter) {
            [ame218_presenter presentViewController:alert animated:YES completion:nil];
        }
    });
}

/// Task217：auto 候选链决策。版本基线（Task144/173/212）+ dylib 存在性 +
/// 拉黑过滤；全部候选不可用时回落链首（保留可用性兜底，不让拉黑把路堵死）。
static NSString *ame217_autoRendererDecide(NSInteger minVersion) {
    // ★ Task255（清单 8：自动渲染器优化）：≤1.16（minVersion<=8 谱系）候选
    //   链头插 kw（NG-GL4ES，Task206 "Krypton Wrapper"——glslang+SPIRV-Cross
    //   着色器管线，官方口径几乎全版本可跑，老版本 MC 生态的现役首选；
    //   用户指令"1.17 版本以下应使用 kw（nogl4se）渲染器"）。原 ZL2 经典
    //   gl4es 降为第二顺位兜底，dylib 缺失/拉黑过滤链不变。
    NSArray<NSString *> *chain = (minVersion > 8)
        ? @[@ RENDERER_NAME_MOBILEGL, @ RENDERER_NAME_GL4ESZL2, @ RENDERER_NAME_MTL_ANGLE]
        : @[@ RENDERER_NAME_NGGL4ES, @ RENDERER_NAME_GL4ESZL2, @ RENDERER_NAME_MTL_ANGLE, @ RENDERER_NAME_MOBILEGL];
    NSString *blacklist = getPrefObject(@"ame217.autoRendererBlacklist");
    BOOL hasBlacklist = [blacklist isKindOfClass:[NSString class]] && blacklist.length > 0;

    NSString *picked = nil;
    NSString *reason = nil;
    for (NSString *candidate in chain) {
        if (!ame217_rendererDylibPresent(candidate.UTF8String)) {
            NSLog(@"[JavaLauncher] Task217: auto candidate %@ skipped (dylib missing from bundle)", candidate);
            continue;
        }
        if (hasBlacklist && [blacklist containsString:candidate]) {
            NSLog(@"[JavaLauncher] Task217: auto candidate %@ skipped (blacklisted by crash learning)", candidate);
            continue;
        }
        picked = candidate;
        reason = (minVersion > 8)
            ? @"modern MC baseline (Task144: 1.17+ MobileGL Vulkan direct)"
            : @"legacy MC baseline (Task255: 1.17- kw/NG-GL4ES first, ZL2 classic gl4es fallback)";
        break;
    }
    if (!picked) {
        picked = chain.firstObject;
        reason = @"all candidates unavailable/blacklisted -- availability fallback to chain head";
    }
    NSLog(@"[JavaLauncher] Task217/255: auto renderer decision: minVersion=%ld chain=%@ blacklist=%@ -> %@ (%@)",
          (long)minVersion, chain, hasBlacklist ? blacklist : @"(none)", picked, reason);
    return picked;
}

// ==================== Task 217 结束 ====================

// ★ Task286（PocketJ 对标移植）：新实例 options.txt 首启性能播种——
//   MC 首启生成的默认档（mipmap 4 / 粒子全量 / 视距 12 / 模拟距离 12）
//   对移动端过重，首启即"掉帧+烫"的差评窗口。JVM 启动前、MC
//   Options.load 之前写入一份均衡档（仅 options.txt 不存在时 = 新实例
//   首启；已有实例的玩家选择零触碰）。取值与上游 PocketJ
//   MinecraftOptionUtils 同思路但视距放宽（其 2 为超低端定标，本仓取 8
//   作 iOS 均衡默认；游戏内均可再调）。
static void ame286_seedFirstLaunchPerformanceOptions(NSString *gameDir) {
    if (gameDir.length == 0) return;
    NSString *ame286_optPath = [gameDir stringByAppendingPathComponent:@"options.txt"];
    if ([[NSFileManager defaultManager] fileExistsAtPath:ame286_optPath]) return;
    NSString *ame286_seed = @"mipmapLevels:0\n"
                            @"particleStatus:1\n"
                            @"renderDistance:8\n"
                            @"simulationDistance:6\n"
                            @"fullscreen:false\n";
    if ([ame286_seed writeToFile:ame286_optPath atomically:YES encoding:NSUTF8StringEncoding error:nil]) {
        NSLog(@"[JavaLauncher] Task286: first-launch options.txt performance seed written (%@)",
              gameDir.lastPathComponent);
    } else {
        NSLog(@"[JavaLauncher] Task286: first-launch options.txt seed write failed, MC defaults will apply");
    }
}

// ★ Task302：死调试器残留异常端口清除（"游戏卡在准备"根修）。
// 病历（Task301 看门狗只能兜底报错，救不了启动）：StikDebug 会话中途被杀
// （用户上滑 StikDebug）后，debugserver 曾在本任务登记的 task/thread 级
// 断点/软件异常端口变成死名——后续 JIT26CreateRegionLegacy 的 brk #0x69
// 异常投递进死端口 mach_msg 永久等待，SIGTRAP 安全网（JIT26TrapCatch）
// 永远收不到信号，启动界面停在"正在准备运行环境…"（装机日志 2026-10-19
// "游戏依旧卡在准备"）。修法：区域创建前扫描本任务与全部线程的
// EXC_BREAKPOINT/EXC_SOFTWARE 端口，mach_port_kobject 命中死名
// （KERN_INVALID_RIGHT/KERN_INVALID_NAME）即 set_exception_ports 置空
// 回收——brk 随即回落 BSD 层 SIGTRAP → 安全网接管建区 → 无调试器
// （jitless）也能继续启动。活调试器端口（kobject 命中）绝不触碰，
// StikDebug 附加中的会话不受影响。
static void ame302_clearStaleDebuggerPorts(void) {
    mach_port_t ame302_task = mach_task_self();
    exception_mask_t ame302_want = EXC_MASK_BREAKPOINT | EXC_MASK_SOFTWARE;
    exception_mask_t ame302_masks[EXC_TYPES_COUNT];
    mach_port_t ame302_ports[EXC_TYPES_COUNT];
    exception_behavior_t ame302_behaviors[EXC_TYPES_COUNT];
    thread_state_flavor_t ame302_flavors[EXC_TYPES_COUNT];
    mach_msg_type_number_t ame302_count = EXC_TYPES_COUNT;
    if (task_get_exception_ports(ame302_task, ame302_want, ame302_masks,
                                 &ame302_count, ame302_ports,
                                 ame302_behaviors, ame302_flavors) == KERN_SUCCESS) {
        for (mach_msg_type_number_t ame302_i = 0; ame302_i < ame302_count; ame302_i++) {
            if (ame302_ports[ame302_i] == MACH_PORT_NULL) continue;
            mach_port_type_t ame302_ptype = 0;
            kern_return_t ame302_kr = mach_port_type(ame302_task, ame302_ports[ame302_i], &ame302_ptype);
            if (ame302_kr == KERN_SUCCESS && (ame302_ptype & MACH_PORT_TYPE_DEAD_NAME)) {
                task_set_exception_ports(ame302_task, ame302_masks[ame302_i], MACH_PORT_NULL,
                                         ame302_behaviors[ame302_i], ame302_flavors[ame302_i]);
                NSLog(@"[JIT] [JavaLauncher] Task302 stale TASK exception port cleared (mask=0x%x ptype=0x%x) -- brk falls back to SIGTRAP net",
                      ame302_masks[ame302_i], ame302_ptype);
            } else if (ame302_kr == KERN_SUCCESS) {
                NSLog(@"[JIT] [JavaLauncher] Task302 live debugger TASK port present (ptype=0x%x) -- untouched", ame302_ptype);
            }
        }
    }
    // 线程级清扫（debugserver 部分路径挂 thread 端口）
    thread_act_array_t ame302_threads = NULL;
    mach_msg_type_number_t ame302_tcount = 0;
    if (task_threads(ame302_task, &ame302_threads, &ame302_tcount) == KERN_SUCCESS) {
        for (mach_msg_type_number_t ame302_t = 0; ame302_t < ame302_tcount; ame302_t++) {
            mach_msg_type_number_t ame302_tn = EXC_TYPES_COUNT;
            exception_mask_t ame302_tm[EXC_TYPES_COUNT];
            mach_port_t ame302_tp[EXC_TYPES_COUNT];
            exception_behavior_t ame302_tb[EXC_TYPES_COUNT];
            thread_state_flavor_t ame302_tf[EXC_TYPES_COUNT];
            if (thread_get_exception_ports(ame302_threads[ame302_t], ame302_want,
                                           ame302_tm, &ame302_tn, ame302_tp,
                                           ame302_tb, ame302_tf) == KERN_SUCCESS) {
                for (mach_msg_type_number_t ame302_j = 0; ame302_j < ame302_tn; ame302_j++) {
                    if (ame302_tp[ame302_j] == MACH_PORT_NULL) continue;
                    mach_port_type_t ame302_tptype = 0;
                    kern_return_t ame302_tkr = mach_port_type(ame302_task, ame302_tp[ame302_j], &ame302_tptype);
                    if (ame302_tkr == KERN_SUCCESS && (ame302_tptype & MACH_PORT_TYPE_DEAD_NAME)) {
                        thread_set_exception_ports(ame302_threads[ame302_t], ame302_tm[ame302_j], MACH_PORT_NULL,
                                                   ame302_tb[ame302_j], ame302_tf[ame302_j]);
                        NSLog(@"[JIT] [JavaLauncher] Task302 stale THREAD exception port cleared (thread=%u mask=0x%x)",
                              ame302_threads[ame302_t], ame302_tm[ame302_j]);
                    }
                }
            }
        }
        if (ame302_threads) {
            vm_deallocate(ame302_task, (vm_address_t)ame302_threads,
                          ame302_tcount * sizeof(thread_act_t));
        }
    }
}

// ★ Task301：JIT26 brk 握手有界看门狗（launchJVM / launchHeadlessJVM 共用）。
// 病历（用户 2026-10-19"启动不了游戏呢，卡住了"）：isJITEnabled=CS_DEBUGGED
// 是进程级持久态——早前 StikDebug 会话成功附加过后，即使调试器已被用户杀掉，
// CS_DEBUGGED 仍为 1，启动门秒过；而死调试器残留的任务级断点异常端口让
// brk #0x69 进 mach_msg 永久等待，SIGTRAP 安全网（JIT26TrapCatch）根本收
// 不到信号 = heap ceiling/mods 扫描后零后续日志零弹窗的"永久卡住"。
// 修法：区域创建放后台线程 + 20s 有界等待；超时自动跑内置 JIT 轨（其
// debugserver 接管后应答挂起的 brk），再给 brk 线程 90s 收尾窗口；仍无果
// 返回 NULL 走既有优雅失败弹窗。泄漏一条阻塞线程优于整机永久卡死。
static void* ame301_createRegionWithWatchdog(void) {
    // ★ Task302：区域创建前先清死调试器残留端口（根修见函数注释）——
    //   brk #0x69 从此回落 SIGTRAP 安全网，jitless 也能建区继续启动。
    ame302_clearStaleDebuggerPorts();
    dispatch_semaphore_t ame301_done = dispatch_semaphore_create(0);
    __block void *ame301_region = NULL;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        ame301_region = JIT26CreateRegionLegacySafe(getpagesize());
        dispatch_semaphore_signal(ame301_done);
    });
    // 第一轮 20s：活调试器在场的正常握手毫秒级完成
    if (dispatch_semaphore_wait(ame301_done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)20 * NSEC_PER_SEC)) == 0) {
        return ame301_region;
    }
    NSLog(@"[JIT] [JavaLauncher] Task301 brk handshake stalled >20s (dead debugger exception port?) -- auto-running builtin JIT track to service it");
    BOOL ame301_builtinAvail = [StikDebugViewController ame294_builtinTrackAvailable];
    if (ame301_builtinAvail) {
        dispatch_semaphore_t ame301_builtinSem = dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_main_queue(), ^{
            [StikDebugViewController ame294_enableBuiltinJITWithCompletion:^(BOOL success, NSString *message) {
                NSLog(@"[JIT] [JavaLauncher] Task301 watchdog builtin track: success=%d msg=%@", success, message);
                dispatch_semaphore_signal(ame301_builtinSem);
            }];
        });
        // 内置轨首跑含 DDI 下载可达数分钟（600s 上限）；期间 brk 线程若先完成
        // （新调试器接管应答了挂起的 brk）则提前出线
        for (int ame301_i = 0; ame301_i < 600; ame301_i++) {
            if (dispatch_semaphore_wait(ame301_builtinSem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)1 * NSEC_PER_SEC)) == 0) break;
            if (dispatch_semaphore_wait(ame301_done, DISPATCH_TIME_NOW) == 0) {
                NSLog(@"[JIT] [JavaLauncher] Task301 stalled brk thread got serviced mid-builtin -- resuming launch");
                return ame301_region;
            }
        }
        NSLog(@"[JIT] [JavaLauncher] Task301 builtin track done -- 90s grace for the stalled brk thread");
    } else {
        NSLog(@"[JIT] [JavaLauncher] Task301 builtin track unavailable -- 60s grace for the stalled brk thread");
        if (dispatch_semaphore_wait(ame301_done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)60 * NSEC_PER_SEC)) == 0) {
            return ame301_region;
        }
        return NULL;
    }
    if (dispatch_semaphore_wait(ame301_done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)90 * NSEC_PER_SEC)) == 0) {
        return ame301_region;
    }
    NSLog(@"[JIT] [JavaLauncher] Task301 brk handshake never serviced -- failing launch gracefully (JIT dialog follows)");
    return NULL;
}

// ★ Task304：主启动链 JIT 自动申请（用户 2026-10-19"启动重命名之后显示启动
//   画面了，但是没有依据用户选择的jit启动器申请权限，比如我的是stikdebug"）。
//   病历：RightPanel/NavigationController/DownloadVC 三条启动入口都有
//   Task134/139/267 式申请+等待链（ame169_waitForJITCondition），唯
//   SurfaceViewController 主链（点启动 → 启动画面 → launchJVM）零 JIT 申请
//   ——用户按 debug.jit_enabler 偏好选了 StikDebug，启动时却从未被带去申请，
//   区域创建在无调试器下看门狗空转后优雅失败（体感"没申请权限"）。
//   语义（launchHeadlessJVM Task139 段同构，主链场景去掉了"正在开启 JIT"
//   等待提示弹窗——启动画面本身就是反馈；builtin 显式失败的如实报错保留；
//   manual 模式保留提示弹窗否则零反馈）：
//   - isJITEnabled=YES → 立即返回 YES（零开销）；
//   - debug_skip_wait_jit=YES → 返回 YES（旧语义直接放行）；
//   - 否则按 debug.jit_enabler 偏好发起申请（stikjit:// / trollstore /
//     sidestore / stosdebug / jitstreamer / builtin；LC guest 下 Task302
//     builtinTrackAvailable=NO → auto 自动降级深链），ame169 等待环 120s
//     有界轮询。
//   返回 YES = 已开启/无需申请/等待成功；NO = 超时（调用方继续走既有区域
//   创建看门狗，jitless 优雅失败路径不受影响——不新增 return 路径）。
//   线程约定：launchJVM 运行线程（后台）；openURL 必须主线程——非主线程
//   dispatch_sync(main) 派发申请体（headless 同款模式），主线程上下文直接
//   执行；等待环纯轮询无主队列依赖（utils.m ame169 实现），两态皆安全。
static BOOL ame304_requestAndAwaitJITIfNeeded(NSString *tag) {
    if (isJITEnabled(NO)) {
        return YES;
    }
    if (getPrefBool(@"debug.debug_skip_wait_jit")) {
        NSLog(@"[JIT] [%@] Task304: debug_skip_wait_jit set -- proceeding without JIT", tag);
        return YES;
    }
    NSLog(@"[JIT] [%@] Task304: JIT not enabled -- auto-requesting via configured enabler", tag);

    __block BOOL ame304_requested = NO;
    void (^ame304_request)(void) = ^{
        NSString *ame304_enabler = getPrefObject(@"debug.jit_enabler");
        if (![ame304_enabler isKindOfClass:NSString.class] || ame304_enabler.length == 0) {
            ame304_enabler = @"auto";
        }
        BOOL ame304_noScript = getPrefBool(@"debug.jit26_script_disable");
        // ★ Task322：深链 bundle-id 单一口径（utils ame322_stikjitBundleId）——
        //   LC guest 下传宿主 id（第三方工具按 bundle-id 定位目标，guest id 必
        //   然"查无此应用"→移交转圈无果→120s 空等→游戏起不来）；非 LC 零变化。
        NSString *ame304_bundleId = ame322_stikjitBundleId();
        // Task294/302 同口径：builtin 显式 + auto 非 TS 环境按可用性
        BOOL ame304_isTrollStore = getEntitlementValue(@"jb.pmap_cs.custom_trust") && isTrollStoreInstall();
        BOOL ame304_builtinAvail = [StikDebugViewController ame294_builtinTrackAvailable];
        BOOL ame304_useBuiltin = NO;
        if ([ame304_enabler isEqualToString:@"builtin"]) {
            // ★ Task322：LC guest 下显式 builtin 同样降级深链——builtin 三轨在
            //   LC 结构性全死（Task302），显式留守只会产出"门禁报错弹窗 + 120s
            //   空等"（游戏照样起不来）；LC 用户唯一活路是第三方工具深链，
            //   如实报错语义由深链自身失败路径承担。
            ame304_useBuiltin = !ame302_isLiveContainerGuest();
            if (!ame304_useBuiltin) {
                NSLog(@"[JIT] [%@] Task322: explicit builtin under LC guest structurally dead -- degrading to deep link", tag);
            }
        } else if ([ame304_enabler isEqualToString:@"auto"] && !ame304_isTrollStore) {
            ame304_useBuiltin = ame304_builtinAvail;
        }
        NSLog(@"[JIT] [%@] Task304 enabler=%@ noScript=%d builtin=%d (avail=%d ts=%d)",
              tag, ame304_enabler, ame304_noScript, ame304_useBuiltin, ame304_builtinAvail, ame304_isTrollStore);
        NSURL *ame304_url = nil;
        if (ame304_useBuiltin) {
            ame304_requested = YES;
            [StikDebugViewController ame294_enableBuiltinJITWithCompletion:^(BOOL success, NSString *message) {
                if (success || isJITEnabled(YES)) {
                    NSLog(@"[JIT] [%@] Task304 builtin track OK", tag);
                    return;
                }
                NSLog(@"[JIT] [%@] Task304 builtin track failed: %@", tag, message);
                if ([ame304_enabler isEqualToString:@"builtin"]) {
                    // 显式 builtin：如实报错，不擅自跳第三方（Task294 语义）
                    NSString *detail = message.length ? message : localize(@"ame293.jit.builtin_fail_title", nil);
                    if ([detail localizedCaseInsensitiveContainsString:@"Timed out connecting"] ||
                        [detail localizedCaseInsensitiveContainsString:@"not ready for JIT"]) {
                        detail = [detail stringByAppendingFormat:@"\n\n%@", localize(@"ame294.jit.localdevvpn_hint", nil)];
                    }
                    showDialog(localize(@"ame293.jit.builtin_fail_title", nil), detail);
                } else if (@available(iOS 17.4, *)) {
                    // auto：降级 stikjit:// 深链（等待环继续轮询）
                    NSString *sd = @"";
                    if (!ame304_noScript) {
                        NSData *s = [NSData dataWithContentsOfFile:
                            [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"UniversalJIT26.js"]];
                        if (s) sd = [@"&script-data=" stringByAppendingString:[s base64EncodedStringWithOptions:0]];
                    }
                    [UIApplication.sharedApplication openURL:[NSURL URLWithString:
                        [NSString stringWithFormat:@"stikjit://enable-jit?bundle-id=%@&pid=%d%@", ame304_bundleId, getpid(), sd]]
                        options:@{} completionHandler:nil];
                }
            }];
            return;
        }
        if ([ame304_enabler isEqualToString:@"trollstore"]) {
            ame304_url = [NSURL URLWithString:[NSString stringWithFormat:
                @"apple-magnifier://enable-jit?bundle-id=%@", ame304_bundleId]];
        } else if ([ame304_enabler isEqualToString:@"sidestore"]) {
            ame304_url = [NSURL URLWithString:[NSString stringWithFormat:
                @"sidestore://enable-jit?bundle-id=%@", ame304_bundleId]];
        } else if ([ame304_enabler isEqualToString:@"stosdebug"]) {
            NSString *ame304_appName = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleDisplayName"] ?: @"Amethyst";
            NSMutableString *ame304_u = [NSMutableString stringWithFormat:
                @"stosdebug://enableJIT?bundleId=%@&appName=%@", ame304_bundleId, ame304_appName];
            if (!ame304_noScript) {
                NSData *ame304_script = [NSData dataWithContentsOfFile:
                    [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"UniversalJIT26.js"]];
                if (ame304_script) {
                    [ame304_u appendFormat:@"&script=%@", [ame304_script base64EncodedStringWithOptions:0]];
                }
            }
            ame304_url = [NSURL URLWithString:ame304_u];
        } else if ([ame304_enabler isEqualToString:@"jitstreamer"]) {
            ame304_url = [NSURL URLWithString:[NSString stringWithFormat:
                @"http://[fd00::]:9172/launch_app/%@", ame304_bundleId]];
        } else if ([ame304_enabler isEqualToString:@"manual"]) {
            // 手动模式：不跳转（维持旧语义），仅提示弹窗（主链无此弹窗则零反馈）
            showDialog(localize(@"i18n_str_437", nil), localize(@"i18n_str_439", nil));
        } else if (@available(iOS 17.4, *)) {
            // auto / stikjit 共用 stikjit://
            NSString *ame304_scriptData = @"";
            if (!ame304_noScript) {
                NSData *ame304_script = [NSData dataWithContentsOfFile:
                    [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"UniversalJIT26.js"]];
                if (ame304_script) {
                    ame304_scriptData = [@"&script-data=" stringByAppendingString:[ame304_script base64EncodedStringWithOptions:0]];
                }
            }
            ame304_url = [NSURL URLWithString:[NSString stringWithFormat:
                @"stikjit://enable-jit?bundle-id=%@&pid=%d%@", ame304_bundleId, getpid(), ame304_scriptData]];
        } else {
            ame304_url = [NSURL URLWithString:[NSString stringWithFormat:
                @"sidestore://sidejit-enable?pid=%d", getpid()]];
        }
        if (ame304_url) {
            [UIApplication.sharedApplication openURL:ame304_url options:@{} completionHandler:nil];
        }
        ame304_requested = YES;
    };
    if ([NSThread isMainThread]) {
        ame304_request();
    } else {
        dispatch_sync(dispatch_get_main_queue(), ame304_request);
    }
    if (!ame304_requested) {
        // 申请体未跑成（防御：manual 且无弹窗路径等），按放行处理交看门狗兜底
        NSLog(@"[JIT] [%@] Task304: no request issued (enabler config?) -- proceeding", tag);
        return YES;
    }
    BOOL ame304_ok = ame169_waitForJITCondition(^{ return isJITEnabled(NO); }, 120.0,
        [NSString stringWithFormat:@"%@-JIT", tag] ?: @"Launch-JIT");
    if (!ame304_ok) {
        NSLog(@"[JIT] [%@] Task304 JIT wait timed out (120s) -- continuing (region watchdog will fail gracefully without JIT)", tag);
    } else {
        NSLog(@"[JIT] [%@] Task304 JIT became enabled, continuing launch", tag);
    }
    return ame304_ok;
}

int launchJVM(NSString *accountId, id launchTarget, int width, int height, int minVersion) {
    NSLog(@"[JavaLauncher] Beginning JVM launch");

    // Task175：占位 mainClass 预检（用户实测"forge1.8.9 装整合包后启动 =
    // ClassNotFoundException: net.angelaura.installer.MissingLoader 裸崩"）。
    // ModpackImportService 在 loader 安装失败时写占位 JSON（mainClass 指向
    // 不存在的类）——旧路径让 JVM 起来后在 loadClass 处炸出原始堆栈，
    // 用户无从知道"是装包时加载器没装上"。此处提前拦下：弹窗复用
    // i18n_str_555（"此整合包需要 %@ %@ 加载器，自动安装失败。请通过下载
    // 界面手动安装。"——与导入期报错同文案），不进 JVM 直接返回。
    if ([launchTarget isKindOfClass:NSDictionary.class] &&
        [launchTarget[@"mainClass"] isEqualToString:@"net.angelaura.installer.MissingLoader"]) {
        // 占位 JSON 的 _comment_ 是导入期就写好的本地化完整句（i18n_str_555
        // 展开），比运行时重新拼更可靠；缺席时退回 555 现场展开。
        NSString *ame175_message = [launchTarget[@"_comment_"] isKindOfClass:NSString.class]
            ? launchTarget[@"_comment_"]
            : [NSString stringWithFormat:localize(@"i18n_str_555", nil), @"Forge", @""];
        NSLog(@"[JavaLauncher] Task175: refusing to launch placeholder version JSON (mainClass=net.angelaura.installer.MissingLoader) -- loader install had failed for this modpack");
        dispatch_async(dispatch_get_main_queue(), ^{
            // 标题留空（无现成"加载器安装失败"短标题键，正文自带完整语境；
            // 零新增 l10n）
            UIAlertController *ame175_alert = [UIAlertController
                alertControllerWithTitle:nil
                message:ame175_message
                preferredStyle:UIAlertControllerStyleAlert];
            [ame175_alert addAction:[UIAlertAction actionWithTitle:localize(@"resman.common.ok", nil)
                                                             style:UIAlertActionStyleDefault handler:nil]];
            UIViewController *ame175_top = nil;
            for (UIWindowScene *ame175_scene in UIApplication.sharedApplication.connectedScenes.allObjects) {
                if (ame175_scene.activationState == UISceneActivationStateForegroundActive &&
                    ame175_scene.windows.count > 0) {
                    ame175_top = ame175_scene.windows.firstObject.rootViewController;
                    while (ame175_top.presentedViewController != nil) {
                        ame175_top = ame175_top.presentedViewController;
                    }
                    break;
                }
            }
            [ame175_top presentViewController:ame175_alert animated:YES completion:nil];
        });
        return 1;
    }

    // 防御检查：headless JVM（Forge/NeoForge 直装 processors 阶段）已在当前进程
    // 创建过 JVM。进程内 JVM 只能创建一次，再次 JLI_Launch 必然崩溃。
    // Task173：死路弹窗升级为一键出路——「重启并启动」写 internal.autolaunch_profile
    // 后 exit(0)，下次冷启 RightPanel 检测该键自动启动（用户实测"Forge 申请
    // JIT 安装完成后启动游戏弹 java runtime 弹窗，重启刷新 JIT 状态就好"，
    // 旧弹窗把整个重启+导航+重启动的手动流程丢给用户）。
    if (gJvmUsedInProcess) {
        UIKit_returnToSplitView();
        NSString *ame173_profile = PLProfiles.current.selectedProfileName ?: @"";
        NSLog(@"[JavaLauncher] Task173: in-process JVM already used by the mod installer -- offering restart-and-launch for '%@'", ame173_profile);
        ame173_showJvmUsedRestartDialog(ame173_profile);
        return 1;
    }

    // ★Task494 P2-4：陈旧 env 清扫（单 JVM 防御之后、环境初始化之前）。
    //   launchJVM 在同进程内理论只跑一轮（上方 gJvmUsedInProcess 防御），
    //   但“上一轮已发布、本轮中途折返未重新发布”的 env 会残留到下次
    //   进入（模组安装 processors 链/防御分支早退后再启动的路径）。对
    //   “本轮尚未确认”的重试残留执行 unsetenv —— 清单 = 启动链稍后必然
    //   重新发布的键（发布点：AME_VERSION_ROOT → Task481 locate 块；
    //   AME67_INSTANCE_GAME_DIR → Task179 键位净化前置 setenv；AME429 三键
    //   → §11.4 插件拼装块，插件未启用轮亦有 unset 兕底）。AME429_ 前缀
    //   setenv 全名单已 grep 核对：JavaLauncher.m 3814-3820 仅三键，
    //   egl_bridge/input_bridge 只读不写，无误清其它 Task 运行时信号键。
    //   不清 AME_LAUNCH_VID：★Task494 P2-3 已改为本函数入口早期发布
    //   （init_loadMobileGluesConfig 调用点之前），入口即为本轮值。
    //   每键仅在原本存在时留一行清扫日志（设备日志取证锚）。
    {
        const char *ame494_stale[] = {
            "AME_VERSION_ROOT",
            "AME67_INSTANCE_GAME_DIR",
            "AME429_RENDERER_PLUGIN",
            "AME429_RENDERER_PLUGIN_DIR",
            "AME429_RENDERER_DRIVER_CONFIG",
        };
        for (size_t ame494_i = 0;
             ame494_i < sizeof(ame494_stale) / sizeof(ame494_stale[0]);
             ++ame494_i) {
            if (getenv(ame494_stale[ame494_i]) != NULL) {
                unsetenv(ame494_stale[ame494_i]);
                NSLog(@"[Task494] P2-4: stale env cleared %s", ame494_stale[ame494_i]);
            }
        }
    }

    init_loadDefaultEnv();
    init_loadCustomEnv();

    // Task67：MC 读取 options.txt 之前净化移动键位（含全量 dump 诊断）。
    // 必须在 JLI_Launch 之前——MC 的 Options.load 在 JVM 启动早期执行。
    // Task179：调用点后移到 gameDir 解析之后（约 +320 行，Task179 注释块）——
    // 旧位置只能读 POJAV_GAME_DIR 符号链接（基础实例），自定义实例的
    // 键位净化一直在错误的文件上空转。

    DeviceGetJITFlags(YES);
    BOOL requiresTXMWorkaround = DeviceHasJITFlags(JIT_FLAG_FORCE_MIRRORED | JIT_FLAG_HAS_TXM);
    BOOL jit26AlwaysAttached = getPrefBool(@"debug.debug_always_attached_jit");
    // On TXM devices the dyld Library Validation bypass itself needs the
    // debugger: redirectFunctionMirrored() calls JIT26PrepareRegionForPatching()
    // which executes `brk #0xf00d` — that breakpoint must be handled by the
    // JIT26 debugger script.  Force jit26AlwaysAttached BEFORE
    // JIT26SetDetachAfterFirstBr() so the debugger stays attached to service
    // both brk #0x69 (HotSpot) and brk #0xf00d (dyld hooks).  Without this,
    // the debugger detaches after the first brk #0x69 and the later
    // brk #0xf00d kills the process (SIGSEGV after "Platform.isMac").
    if (requiresTXMWorkaround && !jit26AlwaysAttached) {
        NSLog(@"[DyldLVBypass] TXM debug JIT mapping active — keeping debugger attached for dyld bypass");
        jit26AlwaysAttached = YES;
    }
    if (requiresTXMWorkaround) {
        // ★ Task304：主启动链 JIT 自动申请（SurfaceViewController 链此前零
        //   JIT 申请，见 ame304 函数头病历）——按 debug.jit_enabler 偏好
        //   （用户实测选 StikDebug）发起 stikjit:// 等深链并 120s 有界等待；
        //   超时/失败不 return，继续走下方区域创建看门狗的既有优雅失败。
        if (!ame304_requestAndAwaitJITIfNeeded(@"Launch")) {
            NSLog(@"[JIT] [JavaLauncher] Task304 JIT request/wait did not succeed -- proceeding to region watchdog (graceful failure path intact)");
        }
        static void *result;
        // Task91：SIGTRAP 安全网——brk 无应答（JIT26 调试器未就绪/脚本未挂载）
        // 时原裸函数直接 SIGTRAP 致死（用户实测"开启 JIT 后闪退"），改走优雅报错
        // ★ Task301：SIGTRAP 安全网只救得了"无异常端口"场景；死调试器残留
        // 端口下 brk 进 mach_msg 永久阻塞（用户实测"启动卡住"）——改走有界
        // 看门狗：超时自动跑内置 JIT 轨服务挂起的 brk，仍无果才优雅失败。
        if(!result) result = ame301_createRegionWithWatchdog();
        if (!result) {
            NSLog(@"[JIT26] JIT26CreateRegionLegacy returned NULL — JIT26 debugger not servicing brk; aborting launch gracefully");
            showDialog(localize(@"Error", nil), localize(@"i18n_str_jit26_not_ready", nil));
            [PLLogOutputView handleExitCode:1];
            return 1;
        }
        // ★Task342：探针 region 取证——ame301 探针（brk0x69 请求 1 页）与
        //   libjvm 稍后自请的 64MB mapping（"Requesting/Got JIT mapping"行）
        //   同走 debugger 应答通道。两段地址区间并排落日志，下轮装机若再
        //   现镜像布局异常（RW-RX 与请求值不符）可直接对拍 debugger 分配
        //   行为（正常堆段 vs 异常高位段 / 相邻 vs 远隔）。
        NSLog(@"[JIT] [JavaLauncher] Task342 probe region: %p (1 page) -- brk0x69 channel alive; compare with libjvm 'Got JIT mapping' line below", result);
        if ((uint32_t)result != 0x690000E0) {
            munmap(result, getpagesize());
            // legacy script 只允许调用一次 breakpoint，必须切换到 UniversalJIT26
            NSString *inBundleScriptPath = [NSBundle.mainBundle pathForResource:@"UniversalJIT26" ofType:@"js"];
            NSString *lcAppInfoPath = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"LCAppInfo.plist"];
            NSMutableDictionary *lcAppInfo = [NSMutableDictionary dictionaryWithContentsOfFile:lcAppInfoPath];
            if(lcAppInfo) {
                // LiveContainer 内：自动分配 script 并提示用户重启
                lcAppInfo[@"jitLaunchScriptJs"] = [[NSData dataWithContentsOfFile:inBundleScriptPath] base64EncodedStringWithOptions:0];
                if([lcAppInfo writeToFile:lcAppInfoPath atomically:YES]) {
                    showDialog(localize(@"Error", nil), localize(@"ame267.jit.legacy_lc", @"Prisma was launched with a legacy JIT script. It has been updated to the Universal script automatically, please restart LiveContainer to continue."));
                    [PLLogOutputView handleExitCode:1];
                    return 1;
                }
            }
            [NSFileManager.defaultManager copyItemAtPath:inBundleScriptPath toPath:[NSString stringWithFormat:@"%s/UniversalJIT26.js", getenv("POJAV_HOME")] error:nil];
            showDialog(localize(@"Error", nil), localize(@"ame267.jit.legacy_stik", @"Support for legacy JIT scripts has been removed, please switch to the Universal JIT script. Current StikDebug builds auto-assign the script by app name (older sideloaded builds bundled the same script as Amethyst-MeloNX.js), so updating StikDebug is the easiest fix. To assign manually: long-press on the launcher app when enabling JIT in StikDebug, tap \"Assign Script\", then pick UniversalJIT26.js from the launcher's Documents directory (exported automatically at every startup)."));
            [PLLogOutputView handleExitCode:1];
            return 1;
        }
        JIT26SendJITScript([NSString stringWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"UniversalJIT26Extension" ofType:@"js"]]);
        JIT26SetDetachAfterFirstBr(!jit26AlwaysAttached);
        // make sure we don't get stuck in EXC_BAD_ACCESS
        task_set_exception_ports(mach_task_self(), EXC_MASK_BAD_ACCESS, 0, EXCEPTION_DEFAULT, MACHINE_THREAD_STATE);
    }

    if (jit26AlwaysAttached) {
        // Only allow StikDebug to catch our breakpoints to prevent any stutters
        task_set_exception_ports(mach_task_self(), EXC_MASK_ALL & ~EXC_MASK_BREAKPOINT, 0,
            EXCEPTION_DEFAULT, THREAD_STATE_NONE);
    }
    // Always activate Library Validation bypass for external runtime and dylibs (JNA, etc).
    // Previously this was skipped when requiresTXMWorkaround was true, which caused
    // JNA and other unsigned dylibs to fail with code signature errors.
    // The TXM hardware breakpoint mechanism (brk #0x69) does not conflict with dlopen hooks.
    init_bypassDyldLibValidation();

    // ★Task494 P2-3：AME_LAUNCH_VID 发布前移。原 Task486 发布点在本函数深处
    //   （下方 if(NSDictionary) 块内，晚于 init_loadMobileGluesConfig 的 MG
    //   config 写盘）——写盘链内 ame_effective_renderer() 经 AME_LAUNCH_VID
    //   补读实例键 renderer（LauncherPreferences ame486 补读块），实例键
    //   驱动的 MG 插件会话（driverType=mobileglues）拿不到本轮 vid →
    //   driverConfig 覆盖层缺位。launchTarget 形参入口即已可用，此处按
    //   Task486 同条件首发；原发布点原位保留 = 幂等重发布（两处注释互指）。
    {
        NSString *ame494_vid = ([launchTarget isKindOfClass:NSDictionary.class] &&
                                [launchTarget[@"id"] isKindOfClass:NSString.class])
            ? launchTarget[@"id"] : nil;
        if (ame494_vid.length > 0) {
            setenv("AME_LAUNCH_VID", ame494_vid.UTF8String, 1);
            NSLog(@"[Task494] P2-3: AME_LAUNCH_VID published early (vid=%@) before MG config write", ame494_vid);
        }
    }

    // 加载 MobileGlues 配置（仅当用户手动选择 MobileGlues 渲染器时生效）
    init_loadMobileGluesConfig();

    // --- [更新] TouchController 通信方式支持 ---
    // 检查是否启用了 TouchController 以及选择的通信方式
    if (getPrefBool(@"control.mod_touch_enable")) {
        NSInteger mode = [getPrefObject(@"control.mod_touch_mode") integerValue];
        if (mode == 1) { // UDP 模式
            setenv("TOUCH_CONTROLLER_PROXY", "12450", 1);
            NSLog(@"[JavaLauncher] Enabled TouchController with UDP mode");
        } else if (mode == 2) { // 静态库模式
            // 设置 Unix Domain Socket 路径
            setenv("TOUCH_CONTROLLER_PROXY_SOCKET", "/tmp/touchcontroller.sock", 1);
            // Task 135：追加 legacy UDP 环境变量作为自动回落。mod 0.3.1-alpha14
            // 的 iOS 静态分支是上游重写传输层时留下的半成品：loadPlatform 里
            // `if (isIos) { IosPlatform().also { resize } }` 创建实例后【没有
            // return】（alpha13 是 `return { IosPlatform(socketPath) }` 完整形
            // 态），随后 probeNativeLibraryInfo 按 os.name（本启动器伪装为
            // "Mac OS X"）落入 Cocoa/Unknown 分支返回 null —— 静态模式在当前
            // mod 版本下必然 "No platform loaded"，进世界后弹"不支持的操作系统
            // iOS"警告（displayName 经 /var/mobile 探测判为 iOS，与 os.name
            // 无关）。mod 的 loadPlatform 检查顺序：TOUCH_CONTROLLER_PROXY（
            // legacy UDP，最优先）→ iOS 静态分支 → 按窗口类型探测。因此双环境
            // 变量并存时 alpha14 自动走 ProxyPlatform（UDP 单向通道：启动器→
            // mod 触点事件，协议已逐字节核对——AddPointer type=1 共 16 字节 /
            // RemovePointer type=2 共 8 字节，大端，与 SurfaceViewController
            // 的 TouchSender 完全匹配）。未来 mod 修复静态分支并调整检查顺序
            // 后可移除该回落。
            setenv("TOUCH_CONTROLLER_PROXY", "12450", 1);
            NSLog(@"[JavaLauncher] Enabled TouchController with Static Library mode "
                  @"(+ UDP fallback: mod 0.3.1-alpha14 iOS static branch is upstream "
                  @"WIP, legacy UDP is the only working path)");
        }
    }
    // ------------------------------------------

    // Task 138：26.1.2 controlify 3.0.1+26.1 JNA 直连 SIGBUS 根治。
    //
    // 崩溃链（本轮四日志判读 + JNA 5.13 dispatch.c 反编译实锤）：
    //   controlify 3.0.1+26.1 捆绑 libsdl4j 3.2.18（JNA 版 SDL3 绑定），
    //   加载链 = SDLNativesLoader.tryLoad → loadLibSDL3FromFilePathNow →
    //   NativeLibrary.getInstance("SDL3") → startSDL3 → SdlHints.SDL_SetHint
    //   首次调用触发 SdlHints 类初始化 → Native.register（JNA direct mapping）→
    //   jnidispatch 的 registerMethod：ffi_closure_alloc +
    //   ffi_prep_closure_loc + RegisterNatives(闭包跳板)。
    //   aarch64 上 libffi 的可执行跳板就在闭包页内；iOS 普通进程拿不到
    //   匿名可执行内存，该页只读可写不可执行 → 首个 direct-mapped 调用
    //   跳入 RW 页 → SIGBUS 于页基址+0x10（libffi 页首空闲链表头占 0x10，
    //   两次独立崩溃 0x134ea0010 与 0x119a70010 的 +0x10 形态完全吻合）。
    //   Task131/132/133/135 的符号重绑与 SDL3 二进制守卫在装机日志中全部
    //   如实生效（idempotent hit 与 verified 锚点齐全），但崩溃点位于 JNA
    //   自身的 ffi 闭包基础设施、先于任何 SDL 函数解析——守卫覆盖不到。
    //
    // 修复：设置 POJAV_NATIVEDIR。controlify 的 CUtil.IS_POJAV_LAUNCHER
    // 判定 = 该环境变量非空；检测到 Pojav 系启动器后 SDLNativesLoader 改从
    // POJAV_NATIVEDIR 下的 libSDL3.so 加载。该文件不存在时
    // NativeLibrary.getInstance 抛 UnsatisfiedLinkError，tryLoad 的
    // catch (UnsatisfiedLinkError) 兜住并记 "Failed to find SDL"，
    // initializeControlify 随即回落 GLFWControllerManager（GLFW 手柄路径，
    // 与本启动器 LWJGL 栈兼容）——游戏正常继续，不再 SIGBUS。
    //
    // 取值指向 POJAV_HOME（Documents 根，无任何 .so）：语义上符合 Pojav
    // 系约定，且绝不误中（本 app 的 SDL3 是 Frameworks 里的 libSDL3.dylib，
    // 非 .so 命名）。影响面核查：controlify 3.0.1+26.1 全 jar 仅
    // SDLNativesLoader 与 CUtil 两处读该变量；controlify 3.5.0 起（26.2
    // 会话在用）SDLNativesLoader 已改为 FFM 四级加载链（controlify_natives
    // → LWJGL → nativesInJar → loadFromSystem），不读该变量、不受影响；
    // 本启动器 ObjC 与 Java 两侧均无该变量的既有读写点。
    // 用户侧指引：26.1.2 想要完整 SDL 手柄支持，把 controlify 升级到
    // 3.5.0+mc26.1 或更新（FFM 路径，与本启动器完全兼容，26.2 会话实证）。
    {
        const char *pojavNativeDir138 = getenv("POJAV_HOME");
        if (pojavNativeDir138 && *pojavNativeDir138) {
            setenv("POJAV_NATIVEDIR", pojavNativeDir138, 1);
            NSLog(@"[JavaLauncher] Task138: POJAV_NATIVEDIR=%s (controlify JNA direct-mapping guard: "
                  @"libsdl4j ffi closure thunks are non-executable on iOS, steer Pojav-aware mods "
                  @"to graceful GLFW fallback)", pojavNativeDir138);
        }
    }

    BOOL launchJar = NO;
    NSString *gameDir;
    NSString *defaultJRETag;
    // ★Task494-r1（CI 修复，run 47830418108 JavaLauncher.m:5125 undeclared
    //   identifier 实锚）：AME429 渲染器插件随行量声明提升至 launchJVM 函数体
    //   层级——插件块位于 if(NSDictionary) 作用域（下方），libname 推导点位于
    //   if(glLibName) 作用域（更下方），两块为兄弟作用域而非同块，原
    //   if(NSDictionary) 内声明对消费点不可见。赋值/置空三处随行语义不变。
    NSString *ame494_pluginDylibAbs = nil;
    if ([launchTarget isKindOfClass:NSDictionary.class]) {
        // Task 158（Fix B）：启动前游戏库完整性自愈闸门——★Task471 调用点后移：
        //   gameDir 解析（ame275/ame225/ame428 CwdAlign/ame287 forge 收口）完成
        //   之后才查库（现调用点位于 Task428 之前），否则门查 POJAV_GAME_DIR
        //   基础根、FML 查实例轴根 = 双根脱节（MnPXaJV 装机判例：门 clean
        //   71 present 而 FML 死于实例轴 client-26.3-1-srg.jar 缺失）。
        //   ★Task467 中端口径原样：Tier B 重启链 / Tier C 指引弹窗已展示即
        //   return 1，不进 JVM。

        // Get preferred Java version from current profile
        // 26.x 官方强制要求 Java 25（Mojang 自 26.x 起将 javaVersion.majorVersion 设为 25），
        // 不再对 preferredJavaVersion 做任何钳制，直接采纳 Profile 指定的 Java 版本。
        // caciocavallo 三路切换会根据实际 Java 版本选择对应 jar（三个独立文件夹）：
        // - Java 8     → libs_caciocavallo（1.10-SNAPSHOT）
        // - Java 17/21 → libs_caciocavallo17（1.18-SNAPSHOT 纯 Java 17 编译）
        // - Java 25    → libs_caciocavallo25（1.18-SNAPSHOT 含 Java 24 class，catsruledogs iOS）
        int preferredJavaVersion = [PLProfiles resolveKeyForCurrentProfile:@"javaVersion"].intValue;
        if (preferredJavaVersion > 0) {
            if (minVersion > preferredJavaVersion) {
                NSLog(@"[JavaLauncher] Profile's preferred Java version (%d) does not meet the minimum version (%d), dropping request", preferredJavaVersion, minVersion);
            } else {
                NSDebugLog(@"[PLProfiles] Applying javaVersion (%d)", preferredJavaVersion);
                minVersion = preferredJavaVersion;
            }
        }
        if (minVersion <= 8) {
            defaultJRETag = @"1_16_5_older";
        } else if (minVersion >= 25) {
            // Task159：26.x 官方强制 Java 25（javaVersion.majorVersion=25），
            // 新增独立预选槽位，避免 26.x 误选 1_17_newer 槽的 Java 17 启动即崩
            defaultJRETag = @"1_26_newer";
        } else {
            defaultJRETag = @"1_17_newer";
        }

        // Setup AMETHYST_RENDERER
        NSString *profileRenderer = [PLProfiles resolveKeyForCurrentProfile:@"renderer"];
        // ★Task486（zink 键归一 · 上半）：向单一事实源发布本次启动版本上下文。
        //   版本页 ameV13_writeProfileKey 写 profiles[<vid>]["renderer"]
        //   （ameV13_profileName = 注册表字典键），而本链/解析器历史只读
        //   selectedProfile 条目——两键错位 → 版本页选择对解析链不可见 →
        //   auto → legacy 档位键 → libMobileGL.dylib（Task485 glslang 空指针
        //   的活跃渲染器，12-02 第四连装机日志 Task120 行实锚；用户 zink 在
        //   实例键里睡觉）。ame_effective_renderer 无 vid 形参（纯解析器），
        //   故按 AME_VERSION_ROOT（Task481）同款 setenv 发布模式发新命名
        //   空间键 AME_LAUNCH_VID，不碰既有 env；非启动路径不发布 = 解析器
        //   存量行为零变化。
        //   ★Task494 P2-3：AME_LAUNCH_VID 已于本函数早期（init_loadMobileGluesConfig
        //   调用点之前、JIT 链之后）按同条件首发 —— 此处原位保留 = 幂等重
        //   发布（Task486 发布点/日志语义不变，task486 selfcheck A1 锚保形）；
        //   两处注释互指，重复 setenv 同值无副作用。
        NSString *ame486_vid = [launchTarget[@"id"] isKindOfClass:NSString.class]
            ? launchTarget[@"id"] : nil;
        if (ame486_vid.length > 0) {
            setenv("AME_LAUNCH_VID", ame486_vid.UTF8String, 1);
        }
        // ★Task486（zink 键归一 · 下半）：profileRenderer 镜像补读——喂
        //   Task256 显式性判定 + Task120 日志口径（与解析器内补读同源同条
        //   件）。实例键显式值 = 版本页显式用户选择，Task256「显式选择永远
        //   优先」纪律同等适用（其崩案根因是 MobileGL glslang 不认 ftransform，
        //   zink = Mesa over MoltenVK 无此缺陷，≤1.16 不受让位判定误伤）。
        if (ame486_vid.length > 0
            && !([profileRenderer isKindOfClass:NSString.class] && profileRenderer.length > 0
                 && ![profileRenderer isEqualToString:@"auto"])) {
            id ame486_entry = PLProfiles.current.profiles[ame486_vid];
            NSString *ame486_candidate = nil;
            if ([ame486_entry isKindOfClass:[NSDictionary class]]
                && [ame486_entry[@"renderer"] isKindOfClass:NSString.class]) {
                ame486_candidate = ame486_entry[@"renderer"];
            }
            if (ame486_candidate.length > 0 && ![ame486_candidate isEqualToString:@"auto"]) {
                profileRenderer = ame486_candidate;
            }
        }
        // Task 113 -> Task 120 -> Task 131（形态变迁，详注见 LauncherPreferences.m）：
        // MobileGL 家族（Vulkan / GLES / Mithril 三后端）的设置入口现为渲染器
        // 悬浮菜单里的三个条目（上游形态，Task131 恢复）；Task120 的独立
        // mobilegl_backend 设置行已退役，但其 legacy 解析（renderer=auto +
        // mobilegl_backend=1/2/3）保留在 ame_effective_renderer——存量设备
        // 行为不变，直到用户显式改选。【显式渲染器选择永远优先】（Task124：
        // layerClass 与实际渲染器必须同源，否则 MobileGL 内部 MoltenVK 向普通
        // CALayer 发送 naturalDrawableSizeMVK -> unrecognized selector 崩溃）。
        // 解析逻辑与 LauncherPreferences.m 的 ame_effective_renderer() 逐字一致
        // （单一事实源；此处内联展开仅为保留原日志点）。
        NSString *renderer = ame_effective_renderer();
        // ★ Task256（清单 5：自动选择器 1.8.9 崩溃根修）：55456d9 装机
        //   latestlog.txt 实锤——1.8.9-forge 会话 profile renderer=(null)，
        //   ame_effective_renderer 的 auto 分支按 legacy 档位键
        //   mobileglues.mobilegl_backend（版本无关！）返回 libMobileGL.dylib
        //   （日志 "[Prisma] Task120: MobileGL backend override active
        //   (profile renderer was (null) -> libMobileGL.dylib)"）→ 非常量
        //   "auto" → 下方 ame217 版本感知候选链（Task255 已头插 kw）根本
        //   不跑 → MobileGL Vulkan 后端的 glslang 不认 GL1.x 兼容内建
        //   ftransform → "Vertex shader compile error: 'ftransform' : no
        //   matching overloaded function found" → 1.8.9 启动即崩。
        //   修法：MC ≤1.16（minVersion<=8 谱系，与 defaultJRETag 分界同源）
        //   且 profile 未【显式】选择渲染器（nil/空/auto）时，家族覆盖
        //   一律让位 auto → 下方决策链按版本选 kw(NG-GL4ES)→gl4es(ZL2)
        //   →ANGLE→MobileGL。显式选择（profile 键是具体渲染器名）永远
        //   优先，老用户手动选的 MobileGL 玩 1.8.9 也不被绑架。
        if (minVersion <= 8) {
            BOOL ame256_profileExplicit = [profileRenderer isKindOfClass:NSString.class] &&
                profileRenderer.length > 0 &&
                ![profileRenderer isEqualToString:@"auto"];
            if (!ame256_profileExplicit && ![renderer isEqualToString:@"auto"]) {
                NSLog(@"[Prisma] Task256: legacy MC (<=1.16) with non-explicit profile renderer "
                      @"(profile=%@, resolved=%@) -- restoring 'auto' so the version-aware "
                      @"kw-first decide chain runs (MobileGL glslang lacks ftransform on legacy GLSL)",
                      profileRenderer, renderer);
                renderer = @"auto";
            }
        }
        if (![renderer isEqualToString:profileRenderer]) {
            NSLog(@"[Prisma] Task120: MobileGL backend override active (profile renderer was %@ -> %@)",
                  profileRenderer, renderer);
            // ★ Task233（反馈 #3 纠偏，Task232 steer 退役）：Task232 曾把
            //   "家族覆盖解析出 MobileGL 且 MC >= 26" 强制改道 tinygl4angle
            //   （依据 4bdd916 单次会话的 ENTER_WORLD 冻结）。用户实测纠错：
            //   MobileGL 同存档【第二次进入正常】，冻结是概率性问题，且用户
            //   日常就是用 MGL——静默换渲染器等于夺走用户的选择。steer 移除，
            //   渲染器永远尊重解析结果；概率性冻结改由渲染停滞看门狗
            //   （SurfaceViewController Task233，25s 零换帧一次性提示
            //   "退出重进可恢复"）承接，取证留给下一轮设备日志。
        }
        // ★Task429（§11.4 渲染器插件消费刀口）：选中渲染器插件 → 白名单校验
        //   → 拼环境变量与库路径 → AMETHYST_RENDERER 换成插件 dylib 文件名
        //   （LWJGL opengl.libname / egl_bridge 预加载 / gl_bridge dlsym_EGL
        //   三链按既有判例消费；插件目录由刀口③拼入 java.library.path）。
        //   优先级/回退（与既有 libmobileglues 选择语义兼容，注释口径）：
        //   · 显式选中的渲染器插件优先于一切 auto 解析（显式选择永远优先
        //     ——Task217 同纪律；本块在 Task120 家族覆盖日志之后执行）；
        //   · 插件缺失/停用/dylib 白名单校验失败 → 回退 auto（Task138 dylib
        //     缺失守卫同款回落），由 ame217 版本感知候选链接管；
        //   · 经典键（libmobileglues.dylib 等）不经本块（isRendererPluginId
        //     只认插件 renderer 目录内登记 id）——经典选择路径零触碰。
        //   ★Task494 P1-4：ame429_dylib 是下方裸块局部量，libname 推导点
        //     （下方 opengl.libname 推导）不可直接见 → 随行变量已在 launchJVM
        //     函数体层级声明（★Task494-r1 提升：if(NSDictionary) 插件块与
        //     if(glLibName) 推导块为兄弟作用域，CI 实锚 run 47830418108）：
        //     插件登记成功 = resolvedDylibPath（绝对路径），回退/服务缺席 =
        //     nil；本调用栈存活无跨会话残留面。消费点见下方 libname 推导处
        //     插件分支。
        {
            id<Ame429RendererServiceShadow> ame429_svc =
                (id<Ame429RendererServiceShadow>)NSClassFromString(@"PLRendererPluginService");
            if (ame429_svc &&
                [ame429_svc respondsToSelector:@selector(isRendererPluginId:)] &&
                [ame429_svc respondsToSelector:@selector(entryForRendererKey:)] &&
                [ame429_svc isRendererPluginId:renderer]) {
                PLRendererPluginEntry *ame429_entry = [ame429_svc entryForRendererKey:renderer];
                NSString *ame429_dylib = ame429_entry.resolvedDylibPath;
                BOOL ame429_usable = (ame429_entry != nil) && ame429_entry.enabled &&
                                     ame429_dylib.length > 0;
                if (ame429_usable) {
                    // dylib 白名单终校验（服务侧仅产两处来源：①插件 renderer
                    // 目录内 ②bundle Frameworks 回退；此处防未来改动漂移）
                    NSString *ame429_wlRoot = ame429_rendererPluginsRoot();
                    NSString *ame429_wlFrameworks = [NSBundle.mainBundle.bundlePath
                        stringByAppendingPathComponent:@"Frameworks"];
                    // ★Task493（重制版报告 P2-14）：hasPrefix 补路径分隔符边界——
                    // 兄弟目录 plugins/renderer-evil/ 不再过闸（防漂移收口）
                    BOOL (^ame493_inDir)(NSString *, NSString *) = ^BOOL(NSString *ame493_p, NSString *ame493_d) {
                        if (ame493_d.length == 0 || ame493_p.length <= ame493_d.length) return NO;
                        if (![ame493_p hasPrefix:ame493_d]) return NO;
                        return [ame493_p characterAtIndex:ame493_d.length] == '/';
                    };
                    BOOL ame429_inWhitelist =
                        ame493_inDir(ame429_dylib, ame429_wlRoot) ||
                        ame493_inDir(ame429_dylib, ame429_wlFrameworks);
                    ame429_usable = ame429_inWhitelist;
                    if (!ame429_inWhitelist) {
                        NSLog(@"[Ame429] renderer plugin dylib OUTSIDE whitelist: %@ (root=%@) -- falling back to auto",
                              ame429_dylib, ame429_wlRoot);
                    }
                }
                if (ame429_usable) {
                    NSLog(@"[Ame429] renderer plugin active: id=%@ name=%@ driver=%@ abi=%@ dylib=%@",
                          ame429_entry.pluginId, ame429_entry.rendererName,
                          ame429_entry.driverType,
                          [ame429_entry.abi componentsJoinedByString:@","],
                          ame429_dylib);
                    // §11.3：JIT 豁免检测（未签名插件 dylib 的 dlopen 前提；
                    // 不满足只提示不阻断——LWJGL 侧加载失败有 hs_err 取证）
                    ame429_jitExemptionSatisfied(NO);
                    // 环境变量拼装（§11.4 生命周期：用户选中 → 启动链拼环境
                    // 变量与库路径 → dlopen 生效）
                    setenv("AME429_RENDERER_PLUGIN", ame429_entry.pluginId.UTF8String, 1);
                    setenv("AME429_RENDERER_PLUGIN_DIR", ame429_entry.packageDir.UTF8String, 1);
                    if (ame429_entry.driverConfigPath.length > 0) {
                        setenv("AME429_RENDERER_DRIVER_CONFIG",
                               ame429_entry.driverConfigPath.UTF8String, 1);
                    } else {
                        unsetenv("AME429_RENDERER_DRIVER_CONFIG");
                    }
                    // AMETHYST_RENDERER ← 插件 dylib 文件名：LWJGL 裸名映射
                    // （lwjglBareLibName）与 java.library.path 搜索链照常消费；
                    // 内置演示档绑定 libmobileglues.dylib 时逐位同经典
                    // MobileGlues 会话（5.1.0 已验证用户路径，零新运行时面）。
                    ame429_rendererPluginLibDir = ame429_entry.packageDir;
                    // ★Task494 P1-4：绝对路径随行（下方 libname 推导点消费）
                    ame494_pluginDylibAbs = ame429_dylib;
                    renderer = ame429_dylib.lastPathComponent;
                    // ★Task495-A：发射前自探 + 依赖预载（retag 补跑 + 双 endpoint
                    //   dlopen 取证，句柄常驻）。失败 = 本会话回落内置 Mesa25 osm 档
                    //   （RENDERER_NAME_VK_ZINK=libOSMesa.8.dylib，随包恒在、装机
                    //   实证可加载）继续启动，绝不 abort——htus71C 行 811
                    //   "GL.create → UnsatisfiedLinkError(error=null) → JVM abort"
                    //   的会话级根治；用户已选插件偏好不丢（仅本会话改道，
                    //   Task493 P0-1 egl_bridge 回落判例的启动器侧前置版）。
                    //   成功 = 预载句柄常驻，LWJGL dlopen 按 inode 去重直返缓存
                    //   句柄（ZinkStrideFix 的 libOSMesa 重绑在 hooked_dlopen
                    //   needsZinkRebind 路径照常触发）。
                    {
                        NSString *ame495_probeError = nil;
                        // ★Task507：看门狗包装（35s 超时 = 视同失败，走同一回落链）
                        if (!ame495_preflightWithWatchdog(ame429_entry.packageDir, ame429_dylib, &ame495_probeError)) {
                            NSLog(@"[Task495-A] plugin session preflight FAILED (%@) -- diverting to builtin Mesa25 osm profile (renderer=%@); session continues, never abort (Task493 P0-1 launcher-side precedent)", ame495_probeError, @ RENDERER_NAME_VK_ZINK);
                            renderer = @ RENDERER_NAME_VK_ZINK;
                            ame429_rendererPluginLibDir = nil;
                            ame494_pluginDylibAbs = nil; // ★Task495-A：回退即随行置空（P1-4 消费点自动跳过）
                            unsetenv("AME429_RENDERER_PLUGIN");
                            unsetenv("AME429_RENDERER_PLUGIN_DIR");
                            unsetenv("AME429_RENDERER_DRIVER_CONFIG");
                            // ★Task511：toast 携带预检原因 + 判决出站遥测
                            //   （后端 blamedRenderer 长期全空 = 预检失败零可见性缺口；
                            //   Dec 12 zink26「加载失败」复诉无档案可查的根修）。
                            NSString *ame511_body = localize(@"ame495.plugin.fallback.body",
                                @"The renderer plugin failed to load; this launch fell back to the built-in Mesa (Zink) renderer. Your plugin choice is kept -- try re-installing the plugin or updating the launcher.");
                            if (ame495_probeError.length > 0) {
                                ame511_body = [NSString stringWithFormat:@"%@ (%@)", ame511_body, ame495_probeError];
                            }
                            [NMToast showMessage:ame511_body];
                            [AmeTelemetry ame503_postCrashAnalysisKind:@"ame511_preflight" analysis:@{
                                @"source": @"ame511_preflight",
                                @"category": @"renderer_plugin_preflight_fail",
                                @"headline": [NSString stringWithFormat:@"renderer plugin preflight FAILED: %@ (%@)",
                                             ame429_entry.pluginId ?: @"?", ame429_dylib.lastPathComponent ?: @"?"],
                                @"details": @[[NSString stringWithFormat:@"reason=%@", ame495_probeError ?: @"(nil)"],
                                              [NSString stringWithFormat:@"plugin=%@ dylib=%@", ame429_entry.pluginId ?: @"?", ame429_dylib ?: @"?"],
                                              @"session diverted to builtin Mesa25 osm (preference kept)"],
                                @"fix": @"reinstall the plugin or retry after 10 min (parse-hang verdict decays); see latestlog [Task495-A]/[Task507]/[Task510] anchors",
                            }];
                        } else {
                            NSLog(@"[Task495-A] plugin session preflight OK (deps preloaded + handle kept; LWJGL dlopen will dedupe by inode)");
                        }
                    }
                } else {
                    NSLog(@"[Ame429] renderer plugin '%@' unavailable (entry=%@ enabled=%d dylib=%@) -- falling back to auto (Task138-style guard)",
                          renderer,
                          ame429_entry ? @"YES" : @"NO",
                          ame429_entry.enabled ? 1 : 0,
                          ame429_dylib ?: @"<nil>");
                    renderer = @"auto";
                    ame429_rendererPluginLibDir = nil;
                    ame494_pluginDylibAbs = nil; // ★Task494 P1-4：回退即随行置空
                    unsetenv("AME429_RENDERER_PLUGIN");
                    unsetenv("AME429_RENDERER_PLUGIN_DIR");
                    unsetenv("AME429_RENDERER_DRIVER_CONFIG");
                }
            } else if (!ame429_svc) {
                // 软链服务缺席：静态置 nil 防上一次会话残留（防御守卫）
                ame429_rendererPluginLibDir = nil;
                ame494_pluginDylibAbs = nil; // ★Task494 P1-4：同款防御（本调用内恒 nil，防重排漂移）
            }
        }
        // Metal 渲染器（libmetallum.dylib，Task201 随上游同步移植）：图形后端由
        // metallum agent 走原生 Metal（直接 MTLDevice），不经过 EGL 渲染器。
        // 渲染器回落 auto（→ANGLE）仅为 Surface 提供 GL 上下文，与 metallum
        // 官方集成一致（渲染器只管 GL/Vulkan 回退）。★ 必须置 AMETHYST_METAL=1：
        // agent 只认这个开关来打开渲染 patch（MetallumAgent.IS_METAL_RENDERER），
        // 否则整段渲染 patch 关闭 —— 日志 "non-Metal renderer: ... render patches
        // disabled"，26.2 起不来。
        if ([renderer isEqualToString:@ RENDERER_NAME_METAL]) {
            setenv("AMETHYST_METAL", "1", 1);
            NSLog(@"[JavaLauncher] Metal renderer selected: AMETHYST_METAL=1 (EGL renderer falls back to auto for surface)");
            renderer = @"auto";
        }
        NSLog(@"[JavaLauncher] RENDERER is set to %@\n", renderer);
        setenv("AMETHYST_RENDERER", renderer.UTF8String, 1);
        // Task 147：彻底不再导出 POJAV_RENDERER（含 Mithril）。Task 145 的
        // "Mithril 需要重绑门"前提被 Run #356 实测推翻：make-current #1/#2 的
        // Task140 读回 + Task146 三指针探针证明绑定健康（renderer 侧
        // glGetString 返回 "3.3.0 Mithril-Wrapper (Vulkan 1.2 / MoltenVK)"），
        // 而 POJAV_RENDERER 在场时 createCapabilities 反而崩——补丁门在
        // make-current #2 之后触发 fixPojavGLContext 重绑，日志无 make-current
        // #3、且桥的 make_current(NULL) 释放分支当时不留痕：重绑以隐式释放/
        // 异路线重绑收场，上下文在 createCapabilities 读取前丢失 ->
        // "no OpenGL context"（latestlog.txt 07:25:25 实锤）。绑定健康时
        // 门没有任何正向价值；unsetenv 兜底同时清掉同 app 会话内上一次
        // 残留，Sodium 反 Pojav 检测（env 存在即抛）继续安全。
        unsetenv("POJAV_RENDERER");

        // Task 215：VirGLRenderer(≤26.2)（ZL2 移植）：
        // GALLIUM_DRIVER/VTEST_SOCKET_NAME 在 egl_bridge 的 ame_virgl_start_server()
        // 里统一设置（osm_bridge dlopen guest 之前生效即可）；此处仅日志标记，
        // 并防止下方 zink 的 libOSMesa 前缀分支误伤 virgl。
        if ([renderer isEqualToString:@ RENDERER_NAME_VIRGL]) {
            NSLog(@"[JavaLauncher] VirGL renderer active: GALLIUM_DRIVER=virgl + in-process vtest server (Task 215)");
        }
        // Apply Zink-specific environment variables if Zink renderer is selected
        // Mesa 25.0.7 zink 升级配套：根据设备 GPU 代际自动调优 MESA_GL_VERSION_OVERRIDE、
        // MESA_GLSL_VERSION_OVERRIDE、MESA_EXTENSION_OVERRIDE、mesa_glthread、shader cache 等。
        // ZinkConfig 默认 Auto 级别会保留所有光影所需的 GL 扩展（compute/tessellation/geometry
        // shader 等），仅禁用 MoltenVK 支持不佳的 Transform Feedback，不影响 Iris/OptiFine。
        // Task 215：libOSMesaVirgl.dylib（virgl guest）同样命中 libOSMesa 前缀——排除。
        if ([renderer hasPrefix:@"libOSMesa"] && ![renderer isEqualToString:@ RENDERER_NAME_VIRGL]) {
            // ★ Task283（GitHub 议题 #15）：MC 版本感知 GL 下限——26.x 光照
            //   引擎需要 GL 4.4+/SSBO，旧默认 4.1 封顶 = 能进世界但光照异常
            //   全黑（A12/Zink+MoltenVK 装机日志实锤 "4.1 (Compatibility
            //   Profile)"）。MC major 由 launchTarget 版本 id 提取（ame98
            //   同源提取器），传给 ZinkConfig 做 4.5 自动抬升（显式钉
            //   zink.gl_override 永远优先）。1.x 谱系行为零变化。
            NSString *ame283_verId = nil;
            if ([launchTarget isKindOfClass:NSDictionary.class]) {
                ame283_verId = [launchTarget[@"id"] description];
            } else if ([launchTarget isKindOfClass:NSString.class]) {
                ame283_verId = (NSString *)launchTarget;
            }
            [ZinkConfig applyZinkEnvironmentFromPreferencesWithMCMajor:ame98_mcMajorFromVersionId(ame283_verId)];
            NSString *configSummary = [ZinkConfig activeConfigSummary];
            NSLog(@"[ZinkConfig] ========== Zink Renderer Active (Mesa 25) ==========");
            NSLog(@"[ZinkConfig] %@", configSummary);
            setenv("ZINK_ACTIVE_CONFIG", configSummary.UTF8String, 1);

            // 安装 zink vertex stride 4 字节对齐 fix
            // 修复 Mesa 25.0.7 zink + MoltenVK 在启用光影时因 stride 未 4 字节对齐
            // 导致 vkCreateGraphicsPipelines 失败 → SIGSEGV 的崩溃（详见 main_hook.m）
            // 必须在 libOSMesa 被 dlopen 之前调用，确保 fishhook 能拦截后续符号引用
            installZinkStrideFix();
        }

        // Apply LTW-specific environment variables if LTW renderer is selected
        // LTW (Large Thin Wrapper) OpenGL Core 3.3 → ES 3 转译层
        // 不设置 LTW_* 环境变量，使用 LTW main.c constructor 的默认值（与 Android 端一致）
        //   - LIBGL_ES：LTW 自动检测 ES 版本
        //   - LTW_NEVER_FLUSH_BUFFERS：默认 true
        //   - LTW_COHERENT_DYNAMIC_STORAGE：默认 true
        // 仅设置 POJAVEXEC_EGL 标识 EGL 由 LTW 提供（对齐 Android 端语义）
        if ([renderer isEqualToString:@ RENDERER_NAME_LTW]) {
            setenv("POJAVEXEC_EGL", RENDERER_NAME_LTW, 1);
            NSLog(@"[JavaLauncher] LTW renderer active: using LTW defaults (same as Android)");
        }

        // Task206：NG-GL4ES（"Krypton Wrapper"，ZL2 的 gl4es）。NGG_DIR_PATH
        // 指向 POJAV_HOME 下的 ngg/（上游默认 /sdcard/NGG 在 iOS 必然 fopen
        // 失败——config_refresh 对缺失文件静默返回，无 config.json 时行为与
        // 默认完全一致；指到可写目录只是让高级用户可以放 config.json 调参）。
        // 其余零环境需求：EGL 由宿主 gl_bridge 提供，dylib 由 LWJGL 作为
        // opengl.libname 在游戏上下文 current 后加载（vgpu 同款流）。
        if ([renderer isEqualToString:@ RENDERER_NAME_NGGL4ES]) {
            const char *ame206_home = getenv("POJAV_HOME");
            if (ame206_home && *ame206_home) {
                char ame206_path[1024];
                snprintf(ame206_path, sizeof(ame206_path), "%s/ngg", ame206_home);
                setenv("NGG_DIR_PATH", ame206_path, 1);
            }
            NSLog(@"[JavaLauncher] Task206: NG-GL4ES renderer active (NGG_DIR_PATH=%s)",
                  getenv("NGG_DIR_PATH") ?: "<unset>");
            // ★ Task280（kw"锁30"缓解杠杆——可选小 draw 批量转译）：Task279 装
            //   机归因 BUILD-bound（NG-GL4ES 逐 draw CPU 转译税；1/4 分辨率仍
            //   30fps 已排除像素瓶颈）。LIBGL_BATCH=30 = gl4es 官方合并杠杆
            //   （相邻 glDraw* 首个 ≤3000 顶点即入批，GL state 变化/超限断批
            //   ——ZL2 USAGE.md §LIBGL_BATCH）——MC1.8.x 实体/粒子级小 draw
            //   密集场景的标准减税路径。默认关：Task279 的 BUILD-bound 归因
            //   未排除 MC 内部 maxFps 上限（build 相位含游戏侧 fps limiter 睡
            //   眠，两边在 pres/build 计量里同貌），归因终审看 Task280 fps-cap
            //   posture 行；确认 BUILD-bound 的机器打开本偏好验证帧率抬升后
            //   再评估转默认。plist-only（ame259_quic_guard 同款，无 UI 行）。
            if (getPrefBool(@"debug.ame280_kw_batch")) {
                setenv("LIBGL_BATCH", "30", 1);
                NSLog(@"[JavaLauncher] Task280: LIBGL_BATCH=30 (debug.ame280_kw_batch=ON) -- NG-GL4ES small-draw batching engaged");
            }
        }

        // Apply MobileGL-specific environment variables
        // MobileGL（MobileGL-Dev，LGPL-3.0）两个变体共用同一个 libMobileGL.dylib 二进制，
        // 靠 MOBILEGL_BACKEND_TYPE 在运行时选择后端：
        //   libMobileGL.dylib      -> DirectVulkan (GL -> Vulkan -> MoltenVK -> Metal)
        //   libMobileGL-gles.dylib -> DirectGLES   (GL -> OpenGL ES)
        // 必须在 JVM 启动前设置：MobileGL 的 constructor 在 dlopen 时就读取该变量。
        // Task 120：GLES 档位（mobilegl_backend=2）与 libMobileGL-gles.dylib 文件名
        // 两种形态都解析为 DirectGLES——设置页的 GLES 档复用同一个 Vulkan 二进制，
        // 只切后端环境变量，不要求 -gles 变体 dylib 随包。
        //
        // MOBILEGL_LOG_FILE_PATH 指向 POJAV_HOME 下的 mobilegl.log，便于导出诊断。
        // 日志量较大，仅在选中 MobileGL 时开启。
        if (isMobileGLRenderer(renderer.UTF8String)) {
            const char *backend = [renderer isEqualToString:@ RENDERER_NAME_MOBILEGL_GLES]
                ? "DirectGLES"
                : ((getPrefInt(@"mobileglues.mobilegl_backend") == 2) ? "DirectGLES" : "DirectVulkan");
            // Task485：glslang 崩溃守卫求值（证据/marker 梯见 ame485_glslangGuardStage
            // 函数头注释）。stage2 起 DirectVulkan 档强制降档 DirectGLES：
            // Espryt(ANGLE) GL->GLES 路线结构性绕开 glslang->SPIRV->Vulkan 全链，
            // 下方既有 Task156 drawelements multidraw 守卫随档自动在场；
            // 用户显式 mobileglues.mobilegl_backend=2 与守卫同向，先解析不冲突。
            NSString *ame485_evidence = nil;
            // ★Task487：当前会话实际装载的 MobileGL dylib 代归属（插件①优先 /
            // vendored ②回退，与 egl_bridge dlopen 同源），供守卫 generation reset
            // 与 marker 归属携带；修复代（convertSwizzle 空判补丁）装上后旧代
            // marker/证据整体复位，stage 梯从零重评，用户诉求的 MobileGlues 全
            // 功能档（DirectVulkan）不再被旧代 stage 残留压档。
            NSString *ame487_dylibSha = ame487_activeMobileGlDylibShaPrefix(renderer);
            NSInteger ame485_stage = ame485_glslangGuardStage(&ame485_evidence, ame487_dylibSha);
            if (ame485_stage >= 2 && strcmp(backend, "DirectVulkan") == 0) {
                backend = "DirectGLES";
                if (ame485_stage >= 3) {
                    NSLog(@"[JavaLauncher] Task485: glslang crash persisted on DirectGLES tier (stage 3) -- guard exhausted, staying on DirectGLES; switch renderer to Metal (Metallum) or update libMobileGL.dylib (Witch GIT@8df5508); delete .ame485_glslang_guard.plist to reset; evidence=%@",
                          ame485_evidence);
                } else {
                    NSLog(@"[JavaLauncher] Task485: glslang crash recurred under async=off -- backend tier forced DirectGLES (stage 2; Espryt GL->GLES route bypasses glslang->SPIRV->Vulkan; evidence=%@)",
                          ame485_evidence);
                }
            } else if (ame485_stage == 1) {
                NSLog(@"[JavaLauncher] Task485: glslang crash guard stage 1 active (async shader compile forced OFF below; evidence=%@)",
                      ame485_evidence);
            }
            setenv("MOBILEGL_BACKEND_TYPE", backend, 1);
            const char *pojavHome = getenv("POJAV_HOME");
            if (pojavHome && *pojavHome) {
                NSString *logPath = [NSString stringWithFormat:@"%s/mobilegl.log", pojavHome];
                setenv("MOBILEGL_LOG_FILE_PATH", logPath.UTF8String, 1);
            }
            // Task156：ES（DirectGLES）后端的 multidraw 换保守档。
            // 病历：ES 档自 Task131 上架以来方块一直不渲染/透明（天空/实体/UI 正常、
            // swap 链健康、零 GL 报错）——Task140/153/154 修完启动器侧全部嫌疑后
            // 仍复现，定案为 MobileGL 26.08-dev Espryt(ANGLE) 翻译层的 native/ext
            // multidraw 路径静默丢绘制（地形批绘制走 glMultiDraw* 家族，恰好只剩
            // 方块消失）。二进制 strings 实锤其运行时开关：
            // MOBILEGL_ESPRYT_MULTIDRAW_MODE（值域 ext|multiindirect|indirect|
            // basevertex|drawelements|compute|auto）——强制 drawelements（逐子绘制
            // glDrawElements 循环，最保守）避开坏档。Vulkan(Magma) 后端有独立的
            // MOBILEGL_MAGMA_MULTIDRAW_MODE 且装机验证正常，不触碰。
            // 已有值不覆盖（设备上可用环境变量自由实验其他档位）。
            if (strcmp(backend, "DirectGLES") == 0 && getenv("MOBILEGL_ESPRYT_MULTIDRAW_MODE") == NULL) {
                setenv("MOBILEGL_ESPRYT_MULTIDRAW_MODE", "drawelements", 1);
                NSLog(@"[JavaLauncher] Task156: Espryt multidraw tier forced to 'drawelements' (ES blocks-invisible workaround)");
            }
            // Task468：MobileGL/Magma 引擎级性能旋钮层（抄 Witch-Launcher 渲染调优面，
            // 用户钦定「渲染性能很好,赶紧抄点过来」）。Task469 渲染器真正升代（用户钦定
            // 「继续优化和真正的升级渲染器」）：libMobileGL.dylib 由 Amethyst 线
            // 874b9e8@2026-09-05（85757760B 未剥离）换装 Witch fork Ynnyny/MobileGL-fix
            // GIT@8df5508@2026-10-16 构建（16447088B，vulkan-sdk-1.4.321 基线，自带
            // MC26.3 几何/UI 间歇损坏修复 + VMA 块尺寸配置 + iOS loader/EGL 修复 +
            // MetalANGLE GLES32 shim），libMoltenVK.dylib 配套对同轮换装。升代后
            // 上游 26.11 才有的三变量在 fork dylib strings 实证在场，幽灵清单翻转
            // 转正接线：MOBILEGL_MAGMA_VMA_BLOCK_SIZE_MB（默认 32，钳 8..256）/
            // MOBILEGL_LARGE_BUFFER_ADOPT_MB（默认 4，钳 1..64）/ MOBILEGL_ANGLE_BACKEND
            // （tgles|vulkan，GLES+ANGLE 路径消费，Vulkan 档惰性）+ Witch 现役第四旋钮
            // MOBILEGL_MAGMA_R11G11B10F_FALLBACK（默认关）。对齐 Witch 现役
            // MobileGLConfig.m 姿态（fork 源码级实锚：ConfigLoader QueryEnvUint32 +
            // Loader.cpp getenv）。MAGMA_* 仅 Vulkan 直连档有意义；ES（DirectGLES）
            // 档引擎自动忽略。偏好全部 plist-only（mobilegl.* 分区，零 UI 行）。
            {
                BOOL ame468_vulkanTier = (strcmp(backend, "DirectVulkan") == 0);
                NSInteger ame468_frames = getPrefInt(@"mobilegl.frames_in_flight");
                if (ame468_frames <= 0) ame468_frames = 3;   // Witch 默认三缓冲
                char ame468_framesBuf[16];
                snprintf(ame468_framesBuf, sizeof(ame468_framesBuf), "%ld", (long)ame468_frames);
                setenv("MOBILEGL_MAGMA_FRAMESINFLIGHT", ame468_framesBuf, 1);
                // 异步着色器编译：fork dylib QueryEnvQuirkOverride truthy 解析兼容
                // 0/1（On/Off/Auto 三态是 Witch 上层语义），默认 1 = 广播
                // GL_KHR_parallel_shader_compile + 编译线程池，shaderpack/世界加载期
                // 重叠编译（对齐 Witch 姿态）；仅字符串 "0" 显式关。
                NSString *ame468_async = ame468_pref_string(@"mobilegl.async_shader_compile");
                BOOL ame468_asyncOn = !(ame468_async && [ame468_async isEqualToString:@"0"]);
                // Task485：stage>=1 且用户未显式设偏好 -> 异步编译强制 OFF
                //（三连崩溃全在 asio 编译工作线程；翻译回主线程，线程本地
                // glslang 状态竞态即被结构性排除）。显式偏好恒胜出。
                if (ame485_stage >= 1 && !(ame468_async && [ame468_async length] > 0)) {
                    ame468_asyncOn = NO;
                    NSLog(@"[JavaLauncher] Task485: mobilegl.async_shader_compile unset -> forced OFF by glslang crash guard (stage %ld, evidence=%@)",
                          (long)ame485_stage, ame485_evidence);
                }
                setenv("MOBILEGL_ASYNC_SHADER_COMPILE", ame468_asyncOn ? "1" : "0", 1);
                // 着色器缓存：无默认（引擎原生行为），仅用户显式偏好时透传。
                NSString *ame468_cache = ame468_pref_string(@"mobilegl.shader_cache");
                if (ame468_cache && [ame468_cache length]) {
                    setenv("MOBILEGL_SHADER_CACHE", ame468_cache.UTF8String, 1);
                }
                // host-coherent 直信（Apple 统一内存真连贯，省 flush 往返；Witch 姿态）
                setenv("MOBILEGL_COHERENT_AS_FLUSH",
                       getPrefBool(@"mobilegl.coherent_as_flush") ? "1" : "0", 1);
                setenv("MOBILEGL_DISABLE_TIMERQUERY",
                       getPrefBool(@"mobilegl.disable_timer_query") ? "1" : "0", 1);
                setenv("MOBILEGL_ADVERTISE_FP64",
                       getPrefBool(@"mobilegl.advertise_fp64") ? "1" : "0", 1);
                setenv("MOBILEGL_DISABLE_TEXTURE_VIEW",
                       getPrefBool(@"mobilegl.disable_texture_view") ? "1" : "0", 1);
                setenv("MOBILEGL_ENABLE_SPIRV_VALIDATION",
                       getPrefBool(@"mobilegl.enable_spirv_validation") ? "1" : "0", 1);
                setenv("MOBILEGL_DISABLE_LARGE_BUFFER_ADOPTION",
                       getPrefBool(@"mobilegl.disable_large_buffer_adoption") ? "1" : "0", 1);
                if (ame468_vulkanTier) {
                    setenv("MOBILEGL_MAGMA_DISABLE_SUBGROUP",
                           getPrefBool(@"mobilegl.disable_subgroup") ? "1" : "0", 1);
                    // Magma multidraw 档位仅显式偏好透传（Vulkan 档装机验证正常，
                    // Task156 口径不触碰 ES 档）。
                    NSString *ame468_mgMulti = ame468_pref_string(@"mobilegl.magma_multidraw_mode");
                    if (ame468_mgMulti && [ame468_mgMulti length]) {
                        setenv("MOBILEGL_MAGMA_MULTIDRAW_MODE", ame468_mgMulti.UTF8String, 1);
                    }
                }
                NSString *ame468_threads = ame468_pref_string(@"mobilegl.async_shader_compile_threads");
                if (ame468_threads && [ame468_threads intValue] > 0) {
                    char ame468_threadsBuf[16];
                    snprintf(ame468_threadsBuf, sizeof(ame468_threadsBuf), "%ld", (long)[ame468_threads intValue]);
                    setenv("MOBILEGL_ASYNC_SHADER_COMPILE_THREADS", ame468_threadsBuf, 1);
                }
                if (getPrefBool(@"mobilegl.async_optimistic_shader_status")) {
                    setenv("MOBILEGL_ASYNC_OPTIMISTIC_SHADER_STATUS", "1", 1);
                }
                // Task469：幽灵三旋钮转正 + Witch 现役第四旋钮（升代后 strings 反锚全场）
                NSInteger ame468_vma = getPrefInt(@"mobilegl.vma_block_size");
                if (ame468_vma <= 0) ame468_vma = 32;   // fork 默认 32MB VMA 大块堆
                char ame468_vmaBuf[16];
                snprintf(ame468_vmaBuf, sizeof(ame468_vmaBuf), "%ld", (long)ame468_vma);
                setenv("MOBILEGL_MAGMA_VMA_BLOCK_SIZE_MB", ame468_vmaBuf, 1);
                NSInteger ame468_adopt = getPrefInt(@"mobilegl.large_buffer_adopt_size");
                if (ame468_adopt <= 0) ame468_adopt = 4;   // fork 默认 4MB GPU 常驻收养阈值
                char ame468_adoptBuf[16];
                snprintf(ame468_adoptBuf, sizeof(ame468_adoptBuf), "%ld", (long)ame468_adopt);
                setenv("MOBILEGL_LARGE_BUFFER_ADOPT_MB", ame468_adoptBuf, 1);
                // ANGLE 后端（DirectGLES 档的 ANGLE 装载路径消费；默认 TGLES）
                NSString *ame468_angle = ame468_pref_string(@"mobilegl.angle_backend");
                setenv("MOBILEGL_ANGLE_BACKEND",
                       (ame468_angle && [ame468_angle isEqualToString:@"vulkan"]) ? "vulkan" : "tgles", 1);
                // Magma R11G11B10F 格式回退（Witch 现役姿态，默认关）
                setenv("MOBILEGL_MAGMA_R11G11B10F_FALLBACK",
                       getPrefBool(@"mobilegl.r11g11b10f_fallback") ? "1" : "0", 1);
                NSLog(@"[JavaLauncher] Task469: MobileGL perf knobs applied (Witch dylib GIT@8df5508): frames=%ld async=%d coherent=%d timerQ=%d fp64=%d texview=%d spirvV=%d lba=%d vma=%ld adopt=%ld angle=%s r11=%d tier=%s",
                      (long)ame468_frames, ame468_asyncOn ? 1 : 0,
                      getPrefBool(@"mobilegl.coherent_as_flush") ? 1 : 0,
                      getPrefBool(@"mobilegl.disable_timer_query") ? 1 : 0,
                      getPrefBool(@"mobilegl.advertise_fp64") ? 1 : 0,
                      getPrefBool(@"mobilegl.disable_texture_view") ? 1 : 0,
                      getPrefBool(@"mobilegl.enable_spirv_validation") ? 1 : 0,
                      getPrefBool(@"mobilegl.disable_large_buffer_adoption") ? 1 : 0,
                      (long)ame468_vma, (long)ame468_adopt,
                      getenv("MOBILEGL_ANGLE_BACKEND") ? getenv("MOBILEGL_ANGLE_BACKEND") : "tgles",
                      getPrefBool(@"mobilegl.r11g11b10f_fallback") ? 1 : 0,
                      backend);
                // Task470：C++ 运行时伴侣对在场自检（mclo.gs/9gW8EeL 装机判例——
                // Task469 换装的 libMobileGL.dylib GIT@8df5508 其 LC_LOAD_DYLIB 带
                // @rpath/libc++_cxx23.dylib + @rpath/libc++abi_cxx23.dylib 两个新代
                // C++ 运行时依赖，伴侣对未随包 → dlopen 直接 UnsatisfiedLinkError
                // 「Loading library OpenGL」崩（dyld tried 全列表 no such file，
                // /usr/lib 亦不在 dyld cache = iPadOS 27 未越狱设备结构性缺失）。
                // 主执行档 @executable_path/Frameworks rpath 已被装机日志 tried 列表
                // 实证解析到 app Frameworks 目录，伴侣对落位该目录即全链闭环
                //（libc++_cxx23 自身仅再依赖 libc++abi_cxx23 + libSystem = OS 自带，
                // libc++abi_cxx23 仅依赖 libSystem = 叶子，Mach-O 手解闭包全绿）。
                // 本处仅自检日志不阻断启动：缺失时显式点出缺哪份与后果签名，
                // 装机日志一锚定谳，不再靠「Loading library OpenGL」盲猜。
                {
                    NSString *ame470_fwDir = [[NSBundle mainBundle].bundlePath
                                              stringByAppendingPathComponent:@"Frameworks"];
                    NSFileManager *ame470_fm = [NSFileManager defaultManager];
                    BOOL ame470_cxx = [ame470_fm fileExistsAtPath:
                        [ame470_fwDir stringByAppendingPathComponent:@"libc++_cxx23.dylib"]];
                    BOOL ame470_cxxabi = [ame470_fm fileExistsAtPath:
                        [ame470_fwDir stringByAppendingPathComponent:@"libc++abi_cxx23.dylib"]];
                    NSLog(@"[JavaLauncher] Task470: MobileGL C++ runtime companion pair: libc++_cxx23=%d libc++abi_cxx23=%d dir=%@",
                          ame470_cxx ? 1 : 0, ame470_cxxabi ? 1 : 0, ame470_fwDir);
                    if (!ame470_cxx || !ame470_cxxabi) {
                        NSLog(@"[JavaLauncher] Task470: WARNING companion pair incomplete -- libMobileGL.dylib (Witch GIT@8df5508) will fail dlopen (UnsatisfiedLinkError 'Loading library OpenGL')");
                    }
                }
            }
            // Task485：守卫决策落盘（幂等：stage+file+代归属均同零写；仅 MobileGL 会话记录）
            ame485_glslangGuardCommit(ame485_stage, ame485_evidence, ame487_dylibSha);
            NSLog(@"[JavaLauncher] MobileGL renderer active: backend=%s", backend);
        } else {
            // 切换渲染器后清掉，避免残留影响后续启动
            // ★Task494 P2-5：本清理块自清单末尾移除 MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS
            //   的无条件 unsetenv —— MVK 旋钮属 MoltenVK 底座全局（zink26/
            //   Mithril/MobileGL-DirectVulkan 同底座会话都消费），渲染器切到
            //   zink/Mithril 时连带清掉 = 防黑屏旋钮丢失（线上 zink26 崩溃
            //   疑点之一）。init_loadDefaultEnv 每轮按偏好
            //   moltenvk.use_metal_argument_buffers 重设（Task468 块），无需在
            //   渲染器切换块清除；MobileGL 自有旋钮管理（本清单 MOBILEGL_*
            //   家族）不变。
            unsetenv("MOBILEGL_BACKEND_TYPE");
            unsetenv("MOBILEGL_LOG_FILE_PATH");
            unsetenv("MOBILEGL_ESPRYT_MULTIDRAW_MODE");
            // Task468：性能旋钮层对称清偿（与上方 setenv 面一一对应）
            unsetenv("MOBILEGL_MAGMA_FRAMESINFLIGHT");
            unsetenv("MOBILEGL_ASYNC_SHADER_COMPILE");
            unsetenv("MOBILEGL_SHADER_CACHE");
            unsetenv("MOBILEGL_COHERENT_AS_FLUSH");
            unsetenv("MOBILEGL_DISABLE_TIMERQUERY");
            unsetenv("MOBILEGL_ADVERTISE_FP64");
            unsetenv("MOBILEGL_DISABLE_TEXTURE_VIEW");
            unsetenv("MOBILEGL_ENABLE_SPIRV_VALIDATION");
            unsetenv("MOBILEGL_DISABLE_LARGE_BUFFER_ADOPTION");
            unsetenv("MOBILEGL_MAGMA_DISABLE_SUBGROUP");
            unsetenv("MOBILEGL_MAGMA_MULTIDRAW_MODE");
            unsetenv("MOBILEGL_ASYNC_SHADER_COMPILE_THREADS");
            unsetenv("MOBILEGL_ASYNC_OPTIMISTIC_SHADER_STATUS");
            unsetenv("MOBILEGL_MAGMA_VMA_BLOCK_SIZE_MB");
            unsetenv("MOBILEGL_LARGE_BUFFER_ADOPT_MB");
            unsetenv("MOBILEGL_ANGLE_BACKEND");
            unsetenv("MOBILEGL_MAGMA_R11G11B10F_FALLBACK");
            // ★Task494 P2-5：MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS 不再在此清除
            //   （原无条件 unsetenv 行删除；理由见本块头注释）
        }

        // Mithril 渲染器（libmithril.dylib）自带 EGL + GL 3.3 Core（Vulkan backend），
        // 不需要额外的环境变量：EGL 符号由 gl_bridge.m 的 dlsym_EGL() 从自身 dylib 解析，
        // GL 上下文由 gl_init_context 用 EGL_OPENGL_BIT + EGL_OPENGL_API 创建。
        // SDL3 在本项目走 uikit video driver（窗口由 UIKit/Metal 提供），
        // 不涉及 SDL 的 EGL 库选择，因此无需设置 SDL 侧 EGL 路径。
        if (isMithrilRenderer(renderer.UTF8String)) {
            NSLog(@"[JavaLauncher] Mithril renderer active: EGL/GL from libmithril.dylib (Vulkan backend)");
        }
        // Setup AMETHYST_GRAPHICS_API（MC 26.2+ Graphics API：default/vulkan/opengl）
        // 仅 MC 26.2+ 识别此选项，旧版本 MC 会忽略 options.txt 中的 graphicsApi 字段。
        //
        // 关键修复（更改图形 API 无效）：
        //   之前仅当 graphicsApi 非空时才设置环境变量，导致：
        //   1. 用户从未设置过 graphicsApi 时环境变量缺失，Java 端无法清除旧值
        //   2. 环境变量缺失时 Java 端完全跳过 graphicsApi 处理逻辑
        //   现在始终设置环境变量（缺省为 "default"），让 Java 端每次启动都能正确处理：
        //   - "default"：清除 options.txt 中的 graphicsApi 行
        //   - prefer_vulkan/prefer_opengl：写入对应值
        NSString *graphicsApi = [PLProfiles resolveKeyForCurrentProfile:@"graphicsApi"];
        if (!graphicsApi || graphicsApi.length == 0) {
            graphicsApi = @"default";
        }
        // ★ Task355（一代议题 #17 根修）：prefer_vulkan × 非 MoltenVK 渲染器双占用闸。
        //   病历（#17：libmetallum 渲染器 + prefer_vulkan → error -1 游戏起不来）：
        //   MC 26.2+ 的 prefer_vulkan 走 LWJGL Vulkan，Metal 设备由 MoltenVK 实例
        //   托管；而 metallum/mithril/MobileGL(DirectVulkan) 等 GL 翻译层同样自持
        //   Vulkan-on-Metal 设备——两个 Vulkan 实例抢同一 CAMetalLayer，初始化期
        //   即 error -1。代码自证（SurfaceViewController Task166 注释）：真 Vulkan
        //   路径 = prefer_vulkan 且 renderer=libMoltenVK.dylib。此处把非法组合钳回
        //   default（MC 走 GL 路径，渲染器语义零变化），toast 明示 + 日志留档；
        //   MoltenVK 渲染器原样放行。实例级 profile 值不改写（只在启动出口钳）。
        if ([graphicsApi isEqualToString:@"prefer_vulkan"]
            && ![renderer isEqualToString:@ RENDERER_NAME_VULKAN]) {
            NSLog(@"[JavaLauncher] Task355: graphicsApi=prefer_vulkan is only valid with the %@ renderer (active=%@) -- clamped to default (issue #17: dual Vulkan-on-Metal ownership = error -1)",
                  @ RENDERER_NAME_VULKAN, renderer);
            dispatch_async(dispatch_get_main_queue(), ^{
                [NMToast showMessage:localize(@"ame369.jvm.vulkan_moltenvk_only", @"Vulkan API 仅支持 MoltenVK 渲染器（其余渲染器会双占用 Metal 设备导致 error -1），本次启动已回退默认图形 API。\nVulkan API requires the MoltenVK renderer (dual Vulkan-on-Metal ownership = error -1); fell back to the default graphics API.")];
            });
            graphicsApi = @"default";
        }
        setenv("AMETHYST_GRAPHICS_API", graphicsApi.UTF8String, 1);
        NSLog(@"[JavaLauncher] GRAPHICS_API is set to %@\n", graphicsApi);

        // Setup gameDir
        // ★Task484 扁平单根基线 + ★Task499 影子根叠加（隔离消费链复活）：
        //   基线 = 单一真实根（POJAV_HOME/minecraft，实例自定义路径分支保留）；
        //   隔离激活（版本三态或全局档 general.versionIsolation 默认 YES）时
        //   gameDirForProfile 已直接返回影子根 <root>/.prisma_isolated/<vid>/
        //   （versions/libraries/assets 符号链接桥 = gameDir 直接含 versions/，
        //   FML 12 game locator 口径满足，Task483 x9rnO7v "versions/versions
        //   嵌套 → game locator failed" 死穴结构性消除；mods/saves/config 指向
        //   versions/<vid>/<item> = 版本夹即 .minecraft——Task371 模组页扫描根
        //   与本 gameDir 天然同源，版本目录 jar 不再搁浅，"模组明明有启动不见"
        //   收口）。种子/建链/env 对齐见下方 Task499 块。
        {
            NSString *ame473_dir = [ZL2GamePath gameDirForProfile:nil];
            if (ame473_dir.length > 0) {
                gameDir = ame473_dir;
            }
        }



        // ★ Task484（Task287 退役改造）：先于全部 mods 目录扫描与 chdir
        //   （Task97 CwdAlign 消费本 gameDir）跑一遍历史别名残余摘链
        //   （x9rnO7v 判例：别名 gameDir ≠ versions 所在根 = FML 定位必炸面）。
        {
            NSString *ame287_vid = [launchTarget isKindOfClass:[NSDictionary class]]
                ? launchTarget[@"id"] : @"";
            gameDir = ame287_configureForgeUriSafeRoot(ame287_vid, gameDir);
        }

        // ★Task499：隔离影子根落地（播种 → 建链 → env 对齐 → 日志锚）。置于
        //   Task287 别名块之后（历史别名 env 复原先行，互不覆盖）、Task481
        //   定位根发布之前（ame481 对影子根 gameDir 扫 versions/ 符号链接 →
        //   命中真实根，AME_VERSION_ROOT 恒真实数据根）。env POJAV_GAME_DIR
        //   同步影子根：Tools.java DIR_GAME_NEW 静态捕获于 JVM 类初始化（晚于
        //   本 setenv），Ame353 对齐点语义延续——env 与 cwd/user.dir/gameDir
        //   恒同源（Task428 判例 N+27 口径）；影子根内 versions/libraries/
        //   assets 均为桥接链接，Java 侧 DIR_HOME_VERSION/ASSETS_PATH 全通。
        {
            NSString *ame499_vid = [launchTarget isKindOfClass:[NSDictionary class]]
                ? launchTarget[@"id"] : @"";
            if ([ZL2GamePath ame499_isolationActiveForVersion:ame499_vid]) {
                NSString *ame499_root = [ZL2GamePath gameHome];
                // ★Task506：播种统一经串行种子队列阻塞收口——UI 路径
                //   gameDirForProfile 已把播种异步入队（clonefile 失败时的
                //   copyItemAtPath 深拷贝绝不落主线程，mclo.gs/eIVBKcO 判例
                //   「点模组页冻结 ~1min」根修）；启动线程在此 dispatch_sync
                //   排空队列 = 游戏启动前 payload 必齐，且与后台播种互斥零竞态。
                [ZL2GamePath ame499_seedNowBlockingForVersion:ame499_vid root:ame499_root];
                NSString *ame499_shadow = [ZL2GamePath ame499_prepareIsolatedShadowForVersion:ame499_vid
                                                                                          root:ame499_root];
                if (ame499_shadow.length > 0) {
                    gameDir = ame499_shadow;
                    setenv("POJAV_GAME_DIR", ame499_shadow.UTF8String, 1);
                    NSLog(@"[JavaLauncher] Task499: gameDir = %@ (isolated-shadow vid=%@ root=%@)",
                          gameDir, ame499_vid, ame499_root);
                }
            }
            if (![ZL2GamePath ame499_isShadowPath:gameDir]) {
                NSLog(@"[JavaLauncher] Task484: gameDir = %@ (flat-single-root vid=%@)",
                      gameDir, ame499_vid);
            }
        }

        // ★ Task481（Jfn4dbP 装机 latestlog 17:31:49.562 exit(1) 实锚根修）：
        //   定位根发布 JVM——Task479 integrity 侧 Ame428LocateVersionRoot 命中
        //   实例根（instances/default）后只回填 integrity 内部指针，env
        //   POJAV_GAME_DIR 仍是 ame287 alias 字面路径（→ 隔离版本目录），JVM 内
        //   Tools.ame480_* 几何候选全部锚在 env/CWD 字面父子运算上，alias 链尾
        //   实例根不可见 → 父版本 JSON（inheritsFrom=26.3）五候选全落空 →
        //   FileNotFoundException → launchMinecraft exit(1)。修法 = gameDir 收口
        //   （ame287）之后、mods 扫描/chdir/JLI_Launch 之前，对本次启动版本跑
        //   同款定位并 setenv AME_VERSION_ROOT 把【真实数据根】带进 JVM
        //   （Tools.java ame480_versionMetaCandidates ⓪ 置顶直读）。不写
        //   POJAV_GAME_DIR——Task288 判例：全局 env 禁毒化，避免毒化
        //   ModService 等以 env 为共享根基准的解析。定位未命中（nil）env 不设，
        //   Java 按既有候选回落，零回归。发布日志行 = 本轮装机验证锚点。
        //   ★Task494 P2-10 注释纠偏：Task481 原注释宣称“发布行必须紧跟
        //   Task479 relocated 行”，与实锚不符 —— relocated 日志由
        //   ame481_locateVersionRootForHint 内部发射（PLGameIntegrityService.m
        //   :340，Ame428LocateVersionRoot 命中分支的 NSLog），时序恒为
        //   relocated 先、published 后（本块 setenv 后的 NSLog），两行是
        //   先后序非邻接绑定，代码不动仅纠注释。
        {
            NSString *ame481_vid = [launchTarget isKindOfClass:[NSDictionary class]]
                ? launchTarget[@"id"] : @"";
            NSString *ame481_root = [PLGameIntegrityService ame481_locateVersionRootForHint:gameDir
                                                                                        vid:ame481_vid];
            if (ame481_root.length > 0) {
                setenv("AME_VERSION_ROOT", ame481_root.UTF8String, 1);
                NSLog(@"[JavaLauncher] Task481: located version root published -> %@ (vid=%@)",
                      ame481_root, ame481_vid);
            } else {
                NSLog(@"[JavaLauncher] Task481: locate missed -- AME_VERSION_ROOT not set"
                      @" (existing candidates keep)");
            }
        }

        // ★ Task482-B：FML 早显窗口真退役（fml.toml 官方开关；置于 481 发布块
        //   之后，不扰动 Task479 relocated → Task481 published 邻接验证锚）。
        ame482_writeFmlEarlyDisplayConfig(gameDir);


        // Task 87：桌面弹窗类 mod 预检（病历见 ame87_disableDesktopDialogMods 函数头）
        // ——实证案犯自动禁用（改名 .jar.disabled），Fabric 忽略非 .jar 文件。
        int ame87_disabledDialogMods = ame87_disableDesktopDialogMods(gameDir);
        if (ame87_disabledDialogMods > 0) {
            NSLog(@"[ModDialogGuard] Task87: %d desktop dialog mod(s) auto-disabled in %@/mods (rename .disabled -> .jar to restore)", ame87_disabledDialogMods, gameDir.lastPathComponent);
        }

        // ★ Task287：IMBlocker/InputMethodBlocker 自动禁用（Java 17+ 会话门，
        //   PocketJ 同款；8 会话存量路径不触碰）
        if (minVersion >= 17) {
            int ame287_disabledInputMods = ame287_disableUnsupportedInputMods(gameDir);
            if (ame287_disabledInputMods > 0) {
                NSLog(@"[ModCompat] Task287: %d input-method mod(s) auto-disabled in %@/mods (rename .disabled -> .jar to restore)",
                      ame287_disabledInputMods, gameDir.lastPathComponent);
            }
        }

        // Task225（#2）：资源完整性预检 + 自动补齐（assets 缺个体文件 = MC
        // 1.20.1 启动期 NoSuchFileException 自杀的根因；详见函数头病历）。
        {
            NSString *ame225_vid = [launchTarget isKindOfClass:[NSDictionary class]]
                ? launchTarget[@"id"] : nil;
            if (ame225_vid.length > 0) {
                ame225_healMissingAssets(ame225_vid);
            }
        }

        // ★Task471：ame158 门 + ame467 保环调用点（gameDir 终解析之后、Task428
        //   完整性检查之前）——launchGameDir 显式传参，与 JVM chdir 同根；
        //   中断语义 = Task467 口径（Tier B/C 已展示即 return 1，不进 JVM）。
        if (!ame158_repairMissingLibraries(launchTarget, gameDir)) {
            return 1;
        }

        // ★Task428（3.3 完整性检查重建）：开关语义纠正——general.check_sha 开启时，
        // JVM 起跑前调 PLGameIntegrityService 闭环（HMCL checkGameState 对标）：
        //   · 快速档：版本 jar / libraries（含 inheritsFrom 链）/ assets 索引抽样
        //     的存在性级校验（0 字节按损坏）；缺损按类型走 PLDownloadClient 补全
        //    （jar/library 重下、assets 复用 Task225 语义的官方两段式 + 镜像候选链）。
        //   · 上次会话异常退出（ame428_selfexit.marker 残留且无新 selfexit 快照）
        //     时服务内部自动升级为全量 SHA-1 级。
        //   · 预算 20s（服务内部 Deadline），失败/超时只记日志不阻断启动；
        //     此处以 30s 信号量上界等待其完成回调（在途修复继续后台落盘）。
        //   · 关闭开关（general.check_sha=NO）时本块整段跳过——下载期 checkSHA
        //     已按"仅存在性+大小"降级，语义不再互相僭越。
        if (getPrefBool(@"general.check_sha")) {
            dispatch_semaphore_t ame428_sem = dispatch_semaphore_create(0);
            NSDate *ame428_waitUntil = [NSDate dateWithTimeIntervalSinceNow:30.0];
            [[PLGameIntegrityService sharedService] preLaunchCheckForCurrentProfile:^(BOOL ame428_ok, NSDictionary<NSString *, id> * _Nullable ame428_report) {
                NSLog(@"[JavaLauncher] Task428: pre-launch check done ok=%d checked=%@ missing=%lu (profile=%@)",
                      ame428_ok ? 1 : 0,
                      ame428_report[@"checked"],
                      (unsigned long)[ame428_report[@"missing"] count],
                      ame428_report[@"profile"]);
                dispatch_semaphore_signal(ame428_sem);
            }];
            long ame428_wait = dispatch_semaphore_wait(ame428_sem,
                dispatch_time(DISPATCH_TIME_NOW, (int64_t)([ame428_waitUntil timeIntervalSinceNow] * NSEC_PER_SEC)));
            if (ame428_wait != 0) {
                // 30s 上界兜底（服务自身 20s 预算，正常不会走到这里）：
                // 放行启动，在途修复继续后台落盘，下轮启动命中增量。
                NSLog(@"[JavaLauncher] Task428: pre-launch check wait timed out (30s cap) -- proceeding, repairs continue in background");
            }
        } else {
            NSLog(@"[JavaLauncher] Task428: general.check_sha OFF -- pre-launch integrity tier skipped (download-time checkSHA stays existence+size only)");
        }

        // Task 95：整合包完整性提醒（病历见 ame95_warnIncompleteImport 函数头）
        // ——读实例根目录的 import_report.json，有未确认缺失时一次性提醒，不阻断启动。
        ame95_warnIncompleteImport(gameDir);

        // ★ Task244（Vulkan+光影"启动直接崩溃"取证面包屑）：Vulkan 路径
        //   （MoltenVK 直连渲染器或 graphicsApi=prefer_vulkan）下扫描 mods
        //   目录的 VulkanMod 与 Iris/Oculus 共存——Iris/Oculus 是 GL 渲染管
        //   线注入器，与整体替换渲染器的 VulkanMod 已知不兼容，同装时光影
        //   阶段崩溃是确定性结果（非启动器侧可修，用户应二选一）。非该组
        //   合的崩溃留给 hs_err 诊断弹窗（Task218 机制）+ 本面包屑分诊。
        {
            BOOL ame244_vkPath = [renderer isEqualToString:@(RENDERER_NAME_VULKAN)] ||
                [graphicsApi isEqualToString:@"prefer_vulkan"];
            if (ame244_vkPath) {
                NSString *ame244_modsDir = [gameDir stringByAppendingPathComponent:@"mods"];
                NSArray<NSString *> *ame244_entries = [[NSFileManager defaultManager]
                    contentsOfDirectoryAtPath:ame244_modsDir error:NULL];
                BOOL ame244_hasVulkanMod = NO;
                BOOL ame244_hasIrisLike = NO;
                for (NSString *ame244_name in ame244_entries) {
                    NSString *ame244_low = ame244_name.lowercaseString;
                    if (![ame244_low hasSuffix:@".jar"] &&
                        ![ame244_low hasSuffix:@".jar.disabled"]) continue;
                    if ([ame244_low containsString:@"vulkanmod"]) ame244_hasVulkanMod = YES;
                    if ([ame244_low containsString:@"iris"] ||
                        [ame244_low containsString:@"oculus"]) ame244_hasIrisLike = YES;
                }
                BOOL ame244_shaderpackDir = [[NSFileManager defaultManager]
                    fileExistsAtPath:[gameDir stringByAppendingPathComponent:@"shaderpacks"]];
                if (ame244_hasVulkanMod && ame244_hasIrisLike) {
                    NSLog(@"[Task244] Vulkan forensics: VulkanMod + Iris/Oculus BOTH present under %@/mods — known-incompatible combo, shader-stage crash is deterministic; remove one of them",
                          gameDir.lastPathComponent);
                } else {
                    NSLog(@"[Task244] Vulkan forensics: vulkanmod=%d, iris/oculus=%d, shaderpacks-dir=%d (renderer=%@, graphicsApi=%@) — if crash persists, share the hs_err diagnosis dialog content",
                          ame244_hasVulkanMod, ame244_hasIrisLike, ame244_shaderpackDir,
                          renderer, graphicsApi);
                }
            }
        }

        // Task 140：TouchController mod 侧配置一次性修复（Task134-139 污染的
        // 空布局指针恢复/移除；mod 在 JVM 启动早期读取 config/touchcontroller/，
        // 此处调用当次生效。启动器不再向 mod 写入任何配置）
        ame140_remediateTouchControllerConfig(gameDir);

        // Task179：键位净化移到这里（gameDir 已解析）——经环境变量把实际
        // 实例目录递给净化器，自定义实例的 options.txt 终于能被修到。
        // 仍在 JLI_Launch 前（MC 的 Options.load 在 JVM 启动早期执行）。
        setenv("AME67_INSTANCE_GAME_DIR", gameDir.UTF8String, 1);
        ame67_sanitizeOptionsKeybinds();
        // ★ Task261（右 Shift"又出问题了"根修——新实例默认键位家族）：
        // 活动布局含右SHIFT(344) 按钮而当前实例 options.txt 的 sneak 仍是
        // 原版默认（左 Shift）时，启动前改绑 right.shift（详见函数头病历）。
        // ★ Task286：新实例首启性能播种（仅 options.txt 缺席时写均衡档，
        //   已有实例零触碰；置于 ame261 之前——其 sneak 修复读该文件，
        //   播种档无 sneak 行时其"默认态"判定与文件缺席同语义）。
        ame286_seedFirstLaunchPerformanceOptions(gameDir);
        ame261_repairSneakBindingForRightShiftLayout(gameDir);

        // Task181：老 Forge（1.x）SplashProgress 线程禁用——splash 线程与主线程
        // 在共享 GL 上下文上互相踩踏是 1.8.9 会话 FBO status:0 崩溃的根因
        // （详见函数头病历）。仍在 JLI_Launch 前，Forge 早期配置读取之前。
        ame181_disableLegacyForgeSplash(gameDir,
            [launchTarget isKindOfClass:NSDictionary.class] ? launchTarget[@"id"] : nil);
    } else {
        defaultJRETag = @"execute_jar";
        gameDir = @(getenv("POJAV_GAME_DIR"));
        launchJar = YES;
        // execute_jar 路径（如 OptiFine 安装器）的 caciocavallo 由三路切换自动处理：
        // 实际选中的 Java 运行时是哪个版本，就用对应目录的 caciocavallo jar。
        // 不再在此处对 minVersion 做任何强制提升或钳制。
    }

    // 26.x 版本官方强制要求 Java 25（Mojang 自 26.x 起将 javaVersion.majorVersion 设为 25）。
    // 不再钳制 Profile 的 javaVersion，26.x 必须使用 Java 25 启动。
    // caciocavallo 三路切换（参照 FCL/ZalithLauncher2 二元思路，扩展为三路以兼容 Java 25）：
    // 三个独立的平级文件夹，按实际 Java 版本选择：
    // - Java 8     → libs_caciocavallo（1.10-SNAPSHOT，包名 net.java.openjdk.cacio，bootclasspath/p）
    // - Java 17/21 → libs_caciocavallo17（1.18-SNAPSHOT 纯 Java 17 编译，包名 com.github.caciocavallosilano.cacio，bootclasspath/a）
    // - Java 25    → libs_caciocavallo25（1.18-SNAPSHOT 含 Java 24 class，包名 com.github.caciocavallosilano.cacio，bootclasspath/a）
    //   来自 catsruledogs/Amethyst-iOS-25。其 CTCGraphicsEnvironment 是 Java 24 class（class version 68），
    //   含 Java 25 兼容修复，纯 Java 17 编译版本会在 get_method_id 阶段 SIGSEGV。
    //   class version 68 仅 Java 24+ 可加载，故 Java 17/21 不能共用，需用 caciocavallo17 目录的纯 Java 17 jar。

    NSLog(@"[JavaLauncher] Looking for Java %d or later", minVersion);
    NSString *javaHome = getSelectedJavaHome(defaultJRETag, minVersion);

    if (javaHome == nil) {
        UIKit_returnToSplitView();
        BOOL isExecuteJar = [defaultJRETag isEqualToString:@"execute_jar"];
        showDialog(localize(@"Error", nil), [NSString stringWithFormat:localize(@"java.error.missing_runtime", nil),
            isExecuteJar ? [launchTarget lastPathComponent] : PLProfiles.current.selectedProfile[@"lastVersionId"], minVersion]);
        return 1;
    } else if ([javaHome hasPrefix:@(getenv("POJAV_HOME"))]) {
        // Symlink libawt_xawt.dylib
        NSString *dest = [NSString stringWithFormat:@"%@/lib/libawt_xawt.dylib", javaHome];
        NSString *source = [NSString stringWithFormat:@"%@/Frameworks/libawt_xawt.dylib", NSBundle.mainBundle.bundlePath];
        NSError *error;
        [fm createSymbolicLinkAtPath:dest withDestinationPath:source error:&error];
        if (error) {
            NSLog(@"[JavaLauncher] Symlink libawt_xawt.dylib failed: %@", error.localizedDescription);
        }
    }

    setenv("JAVA_HOME", javaHome.UTF8String, 1);
    NSLog(@"[JavaLauncher] JAVA_HOME has been set to %@", javaHome);

    // Task141：启动内存由当前实例的内存分配决定（实例管理 > 高级设置 > 内存分配拉条）。
    // 旧全局链 java.auto_ram / java.allocated_memory 退役（设置页两行已删）。
    // 实例未设置时回退到原自动比例（0.5/0.25）。本计算与 SurfaceViewController
    // updateJetsamControl 必须一致 —— 两处现读同一共享助手 ame141_currentLaunchAllocMem
    // （Task68 教训：Jetsam 上限与 Xmx 错位 = 启动期 SIGKILL，从结构上消除漂移）。
    int allocmem = ame141_currentLaunchAllocMem();
    NSLog(@"[JavaLauncher] Max RAM allocation is set to %d MB", allocmem);
    // ★ Task286（PocketJ 对标移植）：经典/远古版本独立内存兼容轨——
    //   rd-*/c0.*/inf-*/indev-*/a1.*/b1.*（Classic/Indev/Infdev/Alpha/Beta）
    //   世代按现代大堆跑极易在 iOS 虚拟地址空间受限设备上直接启动失败
    //   （Java 8 默认连续预留 128MB 编译堆，远古版只需几 MB，预留过大
    //   在 iOS 上直接失败——上游 PocketJ legacy path 同款结论）。
    //   general.legacy_compatibility 默认 ON，设置页可关。堆帽 192MB
    //   （PocketJ compatibilityLimit 同值）。
    BOOL ame286_legacyVersion = NO;
    if (!launchJar && getPrefBool(@"general.legacy_compatibility")
        && [launchTarget isKindOfClass:NSDictionary.class]) {
        NSString *ame286_vid = [launchTarget[@"id"] isKindOfClass:NSString.class]
            ? [launchTarget[@"id"] lowercaseString] : @"";
        NSString *ame286_vtype = [launchTarget[@"type"] isKindOfClass:NSString.class]
            ? [launchTarget[@"type"] lowercaseString] : @"";
        ame286_legacyVersion =
            [ame286_vid hasPrefix:@"rd-"] || [ame286_vid hasPrefix:@"c0."]
            || [ame286_vid hasPrefix:@"inf-"] || [ame286_vid hasPrefix:@"indev-"] || [ame286_vid hasPrefix:@"in-"]
            || [ame286_vid hasPrefix:@"a1."] || [ame286_vid hasPrefix:@"b1."]
            || [ame286_vtype isEqualToString:@"old_alpha"] || [ame286_vtype isEqualToString:@"old_beta"];
        if (ame286_legacyVersion) {
            if (allocmem > 192) allocmem = 192;
            NSLog(@"[JavaLauncher] Task286: legacy version '%@' (type=%@) -- heap clamped to %d MB + slim CodeCache",
                  launchTarget[@"id"], launchTarget[@"type"], allocmem);
        }
    }
    if (!validateVirtualMemorySpace(allocmem)) {
        // ★ Task355（一代议题 #19 根修之二）：VA 预检失败不再硬拒启——向下探测
        //   最大可预留堆，取最大可行档继续启动。
        //   病历（#19，iPad Pro M5 + Impactor 内存扩展已开）：分配 8000MB 点启动
        //   永远停在主页（validateVirtualMemorySpace 的 8GB 连续 VA mmap 直接
        //   失败 → return 1），用户必须手动逐档降到位才起得来。结构性原因：
        //   扩展权限只加 increased-memory-limit（Jetsam 物理上限抬升）不加
        //   extended-virtual-addressing（VA 空间维持 ~4GB 档）时，>VA 档位的
        //   分配值预检必败，而报错话术与"扩展已开启"自相矛盾。修法：自
        //   allocmem 起按 512MB 步进向下试探 mmap，取最大可行档（≥1024MB）
        //   继续启动 + toast 明示实际生效值（复用 ame189.utils.mem_clamped，
        //   零新增 i18n 键）；连 1024MB 都不可预留 = 结构性不可启动，维持原
        //   拒启 + 对话框。物理侧安全网不受影响——ame141 的 Task173 钳制先行，
        //   此处只救"VA 预留不足导致的拒启"。
        int ame355_try = allocmem;
        int ame355_ok = 0;
        while (ame355_try >= 1024) {
            if (validateVirtualMemorySpace(ame355_try)) { ame355_ok = ame355_try; break; }
            ame355_try -= 512;
        }
        if (ame355_ok >= 1024) {
            NSLog(@"[JavaLauncher] Task355: VA probe %dMB failed -- proceeding with largest reservable heap %dMB (issue #19)", allocmem, ame355_ok);
            dispatch_async(dispatch_get_main_queue(), ^{
                [NMToast showMessage:[NSString stringWithFormat:
                    localize(@"ame189.utils.mem_clamped", nil),
                    allocmem, ame355_ok, allocmem, ame355_ok]];
            });
            allocmem = ame355_ok;
        } else {
            UIKit_returnToSplitView();
            if (getEntitlementValue(@"com.apple.developer.kernel.increased-memory-limit")) {
                showDialog(localize(@"Error", nil), @"Insufficient contiguous virtual memory space. Lower memory allocation and try again.");
            } else {
                showDialog(localize(@"Error", nil), @"Insufficient contiguous virtual memory space. Increased Memory Limit entitlement is missing, please add it via GetMoreRam app.");
            }
            return 1;
        }
    }

    int margc = -1;
    const char *margv[1000];

    // 关键修复（N3+N4）：margv 边界检查 + 字符串生命周期管理
    //
    // N3（边界检查）：
    //   margv[1000] 是固定大小数组，每次 margv[++margc] = ... 都没有检查 margc 是否越界。
    //   如果未来扩展参数可能造成栈缓冲区溢出。这里通过 PUSH_MARGV_* 宏做防御性边界检查。
    //
    // N4（悬垂指针）：
    //   [NSString stringWithFormat:...].UTF8String 返回的 C 字符串指针依赖 autoreleased NSString
    //   的生命周期。当前 launchJVM 函数没有显式 @autoreleasepool 包裹整个函数体，autoreleased
    //   对象进入当前线程的 autorelease pool，到下一次 runloop drain 时才释放。由于函数末尾立即
    //   调用 pJLI_Launch(margc, margv, ...)，期间没有显式 drain，所以暂时安全。
    //   但这是脆弱的隐式依赖：如果将来有人在中间插入 @autoreleasepool 块或调用 drain，
    //   所有 margv 中由 stringWithFormat: 生成的指针会立即悬垂，导致 JVM 启动崩溃。
    //
    //   修复方案：用 retainedStrings 数组强引用所有通过 stringWithFormat: 创建的 NSString，
    //   确保其生命周期覆盖 pJLI_Launch 调用。retainedStrings 是局部 strong 引用，随函数
    //   退出自动释放，无需手动管理。
    NSMutableArray<NSString *> *retainedStrings = [NSMutableArray array];

    // 宏：安全地添加一个字面量参数到 margv
    // 字符串字面量（如 "-XstartOnFirstThread"）是静态存储期的 const char*，永不失效
    // 边界检查：margc 达到上限时停止添加，避免栈溢出
    #define PUSH_MARGV_LITERAL(literal) do { \
        if (margc + 1 < 1000) { \
            margv[++margc] = (literal); \
        } else { \
            NSLog(@"[JavaLauncher] Warning: margv reached limit (1000), discarding literal argument %s", (literal)); \
        } \
    } while (0)

    // 宏：通过 stringWithFormat: 构造参数并添加到 margv
    // 创建的 NSString 会被 retainedStrings 强引用，直到函数返回才释放，
    // 保证 margv 中保存的 UTF8String 指针在 pJLI_Launch 调用期间有效。
    // 注意：NSLog 警告消息不直接用 fmt 作为格式串（避免 % 被错误解析），仅打印字面量提示。
    #define PUSH_MARGV_FORMAT(ns_fmt, ...) do { \
        if (margc + 1 < 1000) { \
            NSString *_tmpStr = [NSString stringWithFormat:(ns_fmt), ##__VA_ARGS__]; \
            [retainedStrings addObject:_tmpStr]; \
            margv[++margc] = _tmpStr.UTF8String; \
        } else { \
            NSLog(@"[JavaLauncher] Warning: margv reached limit (1000), discarding formatted argument"); \
        } \
    } while (0)

    PUSH_MARGV_FORMAT(@"%@/bin/java", javaHome);
    PUSH_MARGV_LITERAL("-XstartOnFirstThread");
    if (!launchJar) {
        PUSH_MARGV_LITERAL("-Djava.system.class.loader=net.kdt.pojavlaunch.PojavClassLoader");
    }
    if (ame286_legacyVersion) {
        // ★ Task286：远古版 Xms 收小——启动即触发全堆 GC 扫描，大 Xms
        //   徒增启动停顿（PocketJ legacy path 同值 64M）。
        PUSH_MARGV_LITERAL("-Xms64M");
    } else {
        PUSH_MARGV_LITERAL("-Xms128M");
    }
    PUSH_MARGV_FORMAT(@"-Xmx%dM", allocmem);
    // ============================================================================
    // Task68: GC / safepoint 停顿观测（「加载区块卡顿」归因层）
    // ============================================================================
    // 目的：把 Java 侧停顿（GC 暂停、safepoint）与 [RenderDiag] fps/mem 行放进同一 latestlog
    // 时间轴；配合 MC 自身的 "Resizing Chunk Sections UBO" 行，下轮日志即可把游戏中掉帧归因到
    // GC 风暴 / 区块网格上传 / UBO 单帧重配 三者之一，不再靠推测。
    // 仅 Java 9+ 注入（minVersion > 8，与 defaultJRETag 的 1_16_5_older 分界同源）：
    // Java 8 无统一日志语法，误注入会导致 JVM 拒绝启动。
    // 输出量可控：gc 与 safepoint 两个 tag（每次 GC/safepoint 一行量级），非 gc* 全量。
    if (minVersion > 8) {
        PUSH_MARGV_LITERAL("-Xlog:gc,safepoint:stdout:time,uptime");
        NSLog(@"[JavaLauncher] Task68 GC/safepoint pause logging enabled (-Xlog:gc,safepoint -> stdout)");
    }
    // library.path: 单一 Frameworks 路径（对齐 Ynnyny 仓库）
    //
    // 关键修复（26.2 启动崩溃）：之前 workspace 将 LWJGL dylib 分裂为 lwjgl33/ 和 lwjgl34/ 子目录，
    // 并通过扫描版本 JSON 的 LWJGL 声明来选择路径。但 Ynnyny 仓库用单一 Frameworks 路径就能正常
    // 启动 26.2，证明分裂路径是多余的，且若 dylib 未按子目录正确摆放会导致加载错误版本 native 库。
    //
    // 现对齐 Ynnyny：所有 native dylib（含 LWJGL 专属和共享库）统一放在 Frameworks/ 根目录，
    // library.path = Frameworks。定制版 root lwjgl.jar（含 iOS 专用 LWJGL 补丁）通过 JavaApp/Makefile
    // 合并进最终 lwjgl.jar，确保 LWJGL 在 iOS 上能正确加载 GL 实现。
    NSString *frameworksPath = [NSString stringWithFormat:@"%@/Frameworks", NSBundle.mainBundle.bundlePath];
    // ★Task429（§11.2 刀口③）：native 库路径拼接 —— 渲染器插件 dlopen 路径
    //   白名单 + 插件 java-inject.nativeLibDirs。追加面全部过前缀白名单：
    //   · 渲染器插件目录 = Prisma2/plugins/renderer/<id>（服务侧收编产物，
    //     消费块已二次校验 dylib 白名单）；
    //   · nativeLibDirs = 聚合侧已按插件目录相对路径收编 + 存在性校验，此处
    //     再验"必须仍位于 Prisma2/plugins/ 之下"（防 future 漂移）。
    //   Frameworks 恒居首（既有解析序零变化——同名库 Frameworks 优先，插件
    //   侧需用独立文件名避免被随包件遮蔽）。
    {
        NSMutableArray<NSString *> *ame429_libDirs = [NSMutableArray array];
        NSString *ame429_pluginsRoot = [ame429_rendererPluginsRoot() stringByDeletingLastPathComponent];
        if (ame429_rendererPluginLibDir.length > 0 &&
            ame429_pluginsRoot.length > 0 &&
            [ame429_rendererPluginLibDir hasPrefix:ame429_pluginsRoot]) {
            [ame429_libDirs addObject:ame429_rendererPluginLibDir];
        }
        for (NSString *ame429_nd in ame429_javaInjectSnapshot()[@"nativeLibDirs"]) {
            if (![ame429_nd isKindOfClass:[NSString class]]) continue;
            if (ame429_pluginsRoot.length == 0 || ![ame429_nd hasPrefix:ame429_pluginsRoot]) {
                NSLog(@"[Ame429] knife③ nativeLibDir outside plugins whitelist -- skipped: %@", ame429_nd);
                continue;
            }
            if (![ame429_libDirs containsObject:ame429_nd]) [ame429_libDirs addObject:ame429_nd];
        }
        if (ame429_libDirs.count > 0) {
            // §11.3：插件 native 路径在场即探一次 JIT 豁免（未签名 dylib 的
            //   dlopen 前提；与渲染器消费块/J刀口②同源，进程内可多次，日志限在此点）
            ame429_jitExemptionSatisfied(NO);
            NSString *ame429_jlp = [frameworksPath
                stringByAppendingString:[@":" stringByAppendingString:
                [ame429_libDirs componentsJoinedByString:@":"]]];
            PUSH_MARGV_FORMAT(@"-Djava.library.path=%@", ame429_jlp);
            NSLog(@"[Ame429] library.path = %@ (knife③ plugin dirs appended: %@)",
                  ame429_jlp, [ame429_libDirs componentsJoinedByString:@", "]);
        } else {
            PUSH_MARGV_FORMAT(@"-Djava.library.path=%@", frameworksPath);
            NSLog(@"[JavaLauncher] library.path = %@", frameworksPath);
        }
    }

    // Task 112：钉死 OpenAL 库的解析路径（绝对路径直载）。
    //
    // 崩溃取证（26.3 SoundEngine NPE，Task112 时代）：
    //   net.minecraft.client.sounds.SoundEngine.<init>
    //     -> com.mojang.blaze3d.audio.Library.createDeviceTracker()
    //     -> CallbackDeviceTracker.isSupported()
    //     -> LWJGL SOFTSystemEvents.alcEventIsSupportedSOFT
    //        ICD 函数指针为 NULL -> Checks.check 抛 NullPointerException -> 游戏崩溃。
    //
    // 错配条件 = "库宣称有扩展，但 alcGetProcAddress/dlsym 解析不到函数指针"。
    // 当时归因为 classpath 里被平台重标签的 openal-soft 1.24.x 抢先加载。
    //
    // 修复：ALC.create() 读 org.lwjgl.openal.libname（Configuration.OPENAL_LIBRARY_NAME），
    // 而 Library.loadNative 对【绝对路径】直接 dlopen、完全跳过 classpath 提取。
    // 把该属性钉到 Frameworks/libopenal.dylib 的绝对路径，任何 classpath 劫持即告失效。
    //
    // ⚠️ Task129 论断修正（bd71210 会话 26.1.2 整合包实锤）：
    //   "无扩展 => MC 干净回退"对无守卫的 MC 版本不成立。26.1.2 的
    //   CallbackDeviceTracker.isSupported 没有 alcIsExtensionPresent 前置守卫
    //   （26.3 有——这是同一构建上 26.3 存活、26.1.2 崩溃的全部差异），
    //   直接调 LWJGL 绑定：扩展不在 ALC_EXTENSIONS 串里 => ALCCapabilities 的
    //   32/33/34 号函数槽保持 0 => Checks.check NPE。因此本钉子指向的
    //   Frameworks/libopenal.dylib 已改为 Task129 垫片（re-export 1.20.1 impl
    //   + 宣称 ALC_SOFT_system_events + 桩函数返回 ALC_FALSE），使 MC 走
    //   "result==0 => warn + PollingDeviceTracker" 的干净回退。本钉子继续
    //   保留：垫片与钉子共同构成完整防线（钉子防 classpath 劫持，垫片补扩展面）。
    NSString *task112OpenalPin = [frameworksPath stringByAppendingPathComponent:@"libopenal.dylib"];
    if ([[NSFileManager defaultManager] fileExistsAtPath:task112OpenalPin]) {
        PUSH_MARGV_FORMAT(@"-Dorg.lwjgl.openal.libname=%@", task112OpenalPin);
        NSLog(@"[Prisma] Task112: OpenAL pinned to %@", task112OpenalPin);
    } else {
        NSLog(@"[Prisma] Task112: libopenal.dylib not found, OpenAL left to LWJGL default resolution");
    }

    PUSH_MARGV_FORMAT(@"-Duser.dir=%@", gameDir);
    PUSH_MARGV_FORMAT(@"-Duser.home=%s", getenv("POJAV_HOME"));
    PUSH_MARGV_FORMAT(@"-Duser.timezone=%@", NSTimeZone.localTimeZone.name);
    PUSH_MARGV_FORMAT(@"-DUIScreen.maximumFramesPerSecond=%d", (int)UIScreen.mainScreen.maximumFramesPerSecond);

    // 发布 GameSurfaceView 指针，供 Metallum Metal 后端使用
    // +[SurfaceViewController surface] 返回静态变量 pojavWindow，该变量在
    // -[SurfaceViewController viewDidLoad] 中被赋值（早于 launchMinecraft 派发到本后台线程）。
    // 通过系统属性传递指针，可避免 JVM 渲染线程通过 ObjC runtime 查找 UIView 的不确定性。
    Class surfaceVCClass = NSClassFromString(@"SurfaceViewController");
    if (surfaceVCClass && [surfaceVCClass respondsToSelector:@selector(surface)]) {
        id surfaceView = [surfaceVCClass performSelector:@selector(surface)];
        if (surfaceView) {
            PUSH_MARGV_FORMAT(@"-Dmetallum.ios.view.pointer=%p", surfaceView);
            PUSH_MARGV_FORMAT(@"-Dmetallum.ios.screen.scale=%g", (double)UIScreen.mainScreen.scale);
            NSLog(@"[JavaLauncher] Published Metallum surface view: %p (scale=%g)", surfaceView, (double)UIScreen.mainScreen.scale);
        } else {
            NSLog(@"[JavaLauncher] Warning: +[SurfaceViewController surface] returned nil, Metallum will fall back to ObjC runtime lookup");
        }
    } else {
        NSLog(@"[JavaLauncher] Warning: SurfaceViewController class unavailable, Metallum will fall back to ObjC runtime lookup");
    }

    // ★ Task258（清单 4）：首次启动按所选语言设置游戏语言（参考 FCL/PCL2CE：
    // 首启把启动器语言写进 MC 的 options.txt lang 键）。把启动器语言码传给
    // Java 侧，由 Java 在 options.txt 无 lang 键时写入（不覆盖用户已有选择）。
    {
        NSString *ame258_langPref = getPrefObject(@"general.app_language");
        if (![ame258_langPref isKindOfClass:[NSString class]] || ame258_langPref.length == 0) {
            ame258_langPref = @"system";
        }
        NSString *ame258_mcLang = nil;
        if ([ame258_langPref isEqualToString:@"system"]) {
            // 跟随系统：取首选语言，确定性最长前缀匹配到 MC 语言码
            NSString *ame258_sys = [NSLocale.preferredLanguages firstObject] ?: @"en";
            // 有序表：前缀越具体越靠前（zh-Hant 先于 zh），首个命中即用
            NSArray<NSArray<NSString *> *> *ame258_pairs = @[
                @[@"zh-Hant", @"zh_tw"], @[@"zh-HK", @"zh_tw"], @[@"zh-TW", @"zh_tw"],
                @[@"zh-Hans", @"zh_cn"], @[@"zh-CN", @"zh_cn"], @[@"zh", @"zh_cn"],
                @[@"en-GB", @"en_gb"], @[@"en", @"en_us"],
                @[@"pt-BR", @"pt_br"], @[@"pt", @"pt_br"],
                @[@"nb", @"nb_no"], @[@"no", @"nb_no"],
                @[@"ja", @"ja_jp"], @[@"ko", @"ko_kr"], @[@"ru", @"ru_ru"],
                @[@"fr", @"fr_fr"], @[@"de", @"de_de"], @[@"es", @"es_es"],
                @[@"it", @"it_it"], @[@"pl", @"pl_pl"], @[@"nl", @"nl_nl"],
                @[@"tr", @"tr_tr"], @[@"uk", @"uk_ua"], @[@"cs", @"cs_cz"],
                @[@"hu", @"hu_hu"], @[@"fi", @"fi_fi"], @[@"sv", @"sv_se"],
                @[@"da", @"da_dk"], @[@"el", @"el_gr"], @[@"ro", @"ro_ro"],
                @[@"th", @"th_th"], @[@"vi", @"vi_vn"], @[@"id", @"id_id"],
                @[@"ms", @"ms_my"], @[@"he", @"he_il"], @[@"ar", @"ar_sa"],
                @[@"fa", @"fa_ir"], @[@"hi", @"hi_in"],
            ];
            for (NSArray *ame258_pair in ame258_pairs) {
                if ([ame258_sys hasPrefix:ame258_pair[0]]) {
                    ame258_mcLang = ame258_pair[1];
                    break;
                }
            }
            if (ame258_mcLang.length == 0) {
                // 未命中（如小众语言）：主语言段同段晳合（如 "pt-XX" → pt_br），否则 en_us
                NSString *ame258_base = [[ame258_sys componentsSeparatedByString:@"-"] firstObject] ?: @"";
                NSString *ame258_lower = [ame258_base lowercaseString];
                if ([ame258_lower isEqualToString:@"pt"]) ame258_mcLang = @"pt_br";
                else if ([ame258_lower isEqualToString:@"zh"]) ame258_mcLang = @"zh_cn";
                else if ([ame258_lower isEqualToString:@"en"]) ame258_mcLang = @"en_us";
                else if ([ame258_lower isEqualToString:@"nb"]) ame258_mcLang = @"nb_no";
                else if ([ame258_lower isEqualToString:@"no"]) ame258_mcLang = @"nb_no";
                else ame258_mcLang = @"en_us";
            }
        } else {
            // 显式选择的启动器语言码（lproj 目录名）→ MC 语言码
            NSDictionary<NSString *, NSString *> *ame258_map2 = @{
                @"zh-Hans": @"zh_cn", @"zh-CN": @"zh_cn", @"zh-Hant": @"zh_tw",
                @"en": @"en_us", @"en-GB": @"en_gb", @"en-PT": @"en_pt", @"en-UD": @"en_ud",
                @"ja": @"ja_jp", @"ko": @"ko_kr", @"ru": @"ru_ru", @"fr": @"fr_fr",
                @"de": @"de_de", @"es": @"es_es", @"es-AR": @"es_ar", @"es-CL": @"es_cl",
                @"es-EC": @"es_ec", @"es-MX": @"es_mx", @"es-UY": @"es_uy", @"es-VE": @"es_ve",
                @"pt": @"pt_br", @"pt-BR": @"pt_br", @"it": @"it_it", @"pl": @"pl_pl",
                @"nl": @"nl_nl", @"tr": @"tr_tr", @"uk": @"uk_ua", @"cs": @"cs_cz",
                @"hu": @"hu_hu", @"fi": @"fi_fi", @"sv": @"sv_se", @"da": @"da_dk",
                @"no": @"nb_no", @"nb": @"nb_no", @"el": @"el_gr", @"ro": @"ro_ro",
                @"th": @"th_th", @"vi": @"vi_vn", @"id": @"id_id", @"ms": @"ms_my",
                @"he": @"he_il", @"ar": @"ar_sa", @"fa": @"fa_ir", @"hi": @"hi_in",
                @"af": @"af_za", @"sq": @"sq_al", @"az": @"az_az", @"ba": @"ba_ba",
                @"bn": @"bn_in", @"ca": @"ca_es", @"et": @"et_ee", @"fil": @"fil_ph",
                @"kk": @"kk_kz", @"km": @"km_kh", @"lt": @"lt_lt", @"sk": @"sk_sk",
                @"sr": @"sr_sp", @"sr-Latn": @"sr_sp", @"tt": @"tt_ru",
            };
            NSString *ame258_hit = ame258_map2[ame258_langPref];
            if (ame258_hit.length) {
                ame258_mcLang = ame258_hit;
            } else {
                // 未知码：小写 + 下划线兜底（如 "xx-YY" → "xx_yy"），MC 不识别则忽略
                NSArray *ame258_parts = [ame258_langPref componentsSeparatedByString:@"-"];
                if (ame258_parts.count == 2) {
                    ame258_mcLang = [NSString stringWithFormat:@"%@_%@", [ame258_parts[0] lowercaseString], [ame258_parts[1] lowercaseString]];
                } else {
                    ame258_mcLang = [ame258_langPref lowercaseString];
                }
            }
        }
        if (ame258_mcLang.length) {
            PUSH_MARGV_FORMAT(@"-Dame.launcher.lang=%@", ame258_mcLang);
            NSLog(@"[JavaLauncher] Task258: launcher lang pref=%@ -> MC lang=%@", ame258_langPref, ame258_mcLang);
        }
    }

    PUSH_MARGV_LITERAL("-Dorg.lwjgl.glfw.checkThread0=false");
    PUSH_MARGV_LITERAL("-Dorg.lwjgl.system.allocator=system");
    //PUSH_MARGV_LITERAL("-Dorg.lwjgl.util.NoChecks=true");
    PUSH_MARGV_LITERAL("-Dlog4j2.formatMsgNoLookups=true");

    // ============================================================================
    // JNA 加载路径
    // ============================================================================
    // JNA 5.13.0 的 darwin-aarch64 libjnidispatch 从 JAR 中提取后能正常加载。
    // Tools.java / MinecraftResourceUtils.m 已强制将 JNA 替换为 5.13.0
    // （MC 26.3+ 要求的 5.17.0 在 iOS 上会导致 native crash）。
    // 保留 boot.library.path 以便未来内置 iOS arm64 版 libjnidispatch。
    PUSH_MARGV_FORMAT(@"-Djna.boot.library.path=%@", frameworksPath);

    // ============================================================================
    // 帧率解锁第四层：JVM 系统属性
    // ============================================================================
    // 某些 MC 版本/mod 可能通过 System.getProperty 读取帧率限制。
    // 设置 -Dmax.fps=260 作为 options.txt 之外的额外兜底层。
    // 不影响不读取此属性的版本。
    if (getPrefBool(@"video.disable_game_vsync")) {
        PUSH_MARGV_LITERAL("-Dmax.fps=260");
        NSLog(@"[JavaLauncher] Added JVM property -Dmax.fps=260 (frame rate unlock layer 4)");
    }

    // ============================================================================
    // ZeroTier 联机 SOCKS5 代理注入 —— ★Task429 v2-2.3 清账（第六版 3.2.8）
    // ============================================================================
    // 消费方恢复：检测 AMETHYST_SOCKS5_PROXY 环境变量，注入
    // -DsocksProxyHost/-DsocksProxyPort/-DsocksNonProxyHosts。写入方
    // （MultiplayerManager 联机流程 setenv/unsetenv，kAMETHYSTSOCKS5ProxyEnvVar）
    // 存活，而本消费块此前被整体注释 = 链路断头（环境变量设了没人消费）。
    // 前置存在性守卫（env 未设/空串零副作用）+ fail-loud NSLog（[Ame429]
    // socks5 proxy consumed = 装机日志可判消费事实）。
    // ============================================================================
    const char *socks5ProxyEnv = getenv("AMETHYST_SOCKS5_PROXY");
    if (socks5ProxyEnv && socks5ProxyEnv[0] != '\0') {
        NSString *proxyStr = [NSString stringWithUTF8String:socks5ProxyEnv];
        NSRange colonRange = [proxyStr rangeOfString:@":"];
        if (colonRange.location != NSNotFound && colonRange.location > 0 &&
            colonRange.location + 1 < proxyStr.length) {
            NSString *proxyHost = [proxyStr substringToIndex:colonRange.location];
            NSString *proxyPortStr = [proxyStr substringFromIndex:colonRange.location + 1];
            NSInteger portValue = [proxyPortStr integerValue];
            if (portValue > 0 && portValue <= 65535) {
                PUSH_MARGV_FORMAT(@"-DsocksProxyHost=%@", proxyHost);
                PUSH_MARGV_FORMAT(@"-DsocksProxyPort=%@", proxyPortStr);
                NSString *nonProxyHosts = @"localhost|127.*|[::1]|"
                                          @"*.minecraft.net|*.mojang.com|"
                                          @"*.microsoft.com|*.microsoftonline.com|"
                                          @"*.xboxlive.com|*.modrinth.com|"
                                          @"*.curseforge.com|*.githubusercontent.com|"
                                          @"*.github.com|*.amazonaws.com|"
                                          @"*.cloudfront.net|*.akamaihd.net|"
                                          @"10.*|192.168.*|172.16.*|172.17.*|172.18.*|"
                                          @"172.19.*|172.20.*|172.21.*|172.22.*|172.23.*|"
                                          @"172.24.*|172.25.*|172.26.*|172.27.*|172.28.*|"
                                          @"172.29.*|172.30.*|172.31.*";
                PUSH_MARGV_FORMAT(@"-DsocksNonProxyHosts=%@", nonProxyHosts);
                NSLog(@"[JavaLauncher] Injected ZeroTier SOCKS5 proxy: %@:%@", proxyHost, proxyPortStr);
                // ★Task429 v2-2.3 清账：fail-loud 消费哨（联机链路消费事实入
                // 装机日志，链路断裂再无可静默吞没的盲区）
                NSLog(@"[Ame429] socks5 proxy consumed: %@:%@", proxyHost, proxyPortStr);
            }
        }
    }

    // Preset OpenGL libname
    const char *glLibName = getenv("AMETHYST_RENDERER");
    if (glLibName) {
        if (!strcmp(glLibName, "auto")) {
            // Task 144：自动渲染器机制升级（用户指令"优化一下自动渲染器机制"）。
            //
            // 旧逻辑（26.2 时代"始终 ANGLE"）的顾虑是 MobileGlues 缺 config.json
            // 用不安全默认值初始化——该顾虑已被双修复消除：
            //   ① init_loadMobileGluesConfig 现按 ame_effective_renderer 白名单
            //      覆盖家族键，auto 解析出的 libMobileGL 会拿到 config.json +
            //      MG_DIR_PATH（用户 MobileGlues 分区偏好全部生效）；
            //   ② POJAV_RENDERER 环境变量激活 LWJGL 补丁的 fixPojavGLContext，
            //      渲染线程在 glGetString 探针前重绑上下文（Mithril 4.0 装机
            //      闪退的根因，同一机制对 MobileGL 家族同样是正确性收益）。
            // 新逻辑：MC 1.17+（minVersion>8，与 defaultJRETag 分界同源）优先
            // MobileGL Vulkan 直连（用户长期主用的装机验证最快路径；dylib 缺失
            // 或旧版本回退 ANGLE，保持旧行为）。layerClass 侧 auto 与 MobileGL
            // 均返回 CAMetalLayer（GameSurfaceView），Task124 同源约束不受影响。
            // Task 173：auto 的旧版本分支从 ANGLE 改为 gl4es（用户指令
            // "会根据游戏版本自动分配渲染器"）。依据：CMakeLists 对
            // tinygl4angle 的定位是 "ANGLE wrapper for 1.17+"（桌面 GL 3.3
            // 语义），旧版 MC（1.8.9-forge 等装机会话）的 legacy GLSL 120/
            // 固定管线在 gl4es（gl4es 1.1.4，legacy 语义翻译的老兵）上才是
            // 验证过的路径——用户在 1.8.9 会话手动选 gl4es 也是这个原因。
            // Task 212：legacy 默认随 holy gl4es 退役改道 ZL2 经典版
            // gl4es（gl4es(≤26.2)——同 1.1.4 血统、源码构建）。
            //
            // Task 217（增强自动渲染器智能化）：版本基线保持不变，叠加两层：
            //   (a) 崩溃自学（hs_err 裁决 + 实例级拉黑）——每次 auto 解析前，
            //       先裁决上一会话：哨兵文件记录了上次启动的渲染器与时间戳，
            //       若其后出现新的 hs_err_pid*.log（JVM 信号级死亡，区别于
            //       FastQuit 的 exit(0)）则该渲染器连败计数 +1，连续 2 次
            //       即拉黑，auto 沿候选链降档并 toast 告知；干净会话清零。
            //       显式选择的渲染器永远优先（拉黑只影响 auto 解析）。
            //   (b) 决策留痕——每次解析打印输入/候选链/拉黑态/结论，装机
            //       日志可直接复盘 auto 行为，为后续机型/版本维度优化积累证据。
            // 候选链（版本基线 + dylib 存在性 + 拉黑过滤后的首个可用项）：
            //   1.17+：MobileGL → gl4es(≤26.2) → ANGLE
            //   ≤1.16：gl4es(≤26.2) → ANGLE → MobileGL
            {
                // ---- (a) 上一会话裁决（崩溃自学）----
                ame217_autoRendererAdjudicateLastSession();
                // ---- (b) 候选链决策 ----
                NSString *ame217_pick = ame217_autoRendererDecide(minVersion);
                glLibName = ame217_pick.UTF8String;
                setenv("AMETHYST_RENDERER", glLibName, 1);
                // 哨兵：记录本次 auto 解析的渲染器 + 时间，供下一会话裁决。
                NSString *ame217_sentinel = [NSString stringWithFormat:@"%@/.ame217_session",
                    @(getenv("POJAV_HOME"))];
                [[NSString stringWithFormat:@"%@|%lld", ame217_pick,
                    (long long)[[NSDate date] timeIntervalSince1970]]
                    writeToFile:ame217_sentinel atomically:YES encoding:NSUTF8StringEncoding error:nil];
            }
            // Task 154：auto 解析结果只会是 libMobileGL/gl4es/ANGLE（见上），
            // 三者都是全局上下文模型，不导出 POJAV_RENDERER（导出会触发
            // Sodium 反 Pojav 检测，见 launchJVM 主导出处 Task145 注释）。
            // Task 154（Mithril 同步退役 POJAV_RENDERER）：Task145 为激活
            // fixPojavGLContext 而给 Mithril 保留的导出一并移除——7c32bc3
            // Mithril 会话的 mod 列表含 sodium 0.9.2（PostLaunchChecks 检测
            // 到该变量即抛异常，Task145 自己的发现），且上下文重绑已由
            // Task144 TLS 修复 + Task154 Delegate dlsym 补丁覆盖，该变量
            // 只剩雷点没有收益。全渲染器零导出口径。
        }
        if (strcmp(glLibName, RENDERER_NAME_VULKAN) == 0) {
            // 对齐 Ynnyny 仓库：Vulkan 模式下 OpenGL 回退库使用 MobileGlues
            //
            // libMoltenVK 是 Vulkan loader，不是 GL 实现；绑定它为 opengl.libname 会导致
            // LWJGL 查找 GL 符号失败。但 MC 26.2 的 NativeLibrariesBootstrap.loadOpenGL()
            // 在启动时会初始化 org.lwjgl.opengl.GL（无论游戏最终用哪个渲染器）。
            // 若 opengl.libname 未设置，LWJGL 回退到 MacOSXLibraryBundle.getWithIdentifier
            // ("com.apple.opengl")，iOS 上无系统 OpenGL framework 会失败 →
            //   UnsatisfiedLinkError: Failed to retrieve bundle with identifier: com.apple.opengl
            // 指向 libmobileglues.dylib：MobileGlues 专为 GL-on-Metal/Vulkan 设计，
            // 已使用 shipped libspirv-cross.dylib 做着色器翻译。GL.create() 能找到 GL 函数指针；
            // 若 MC 调用 GL 入口（compat 代码、着色器构建等），MobileGlues 能通过 Vulkan 路由，
            // 而非像无上下文的 gl4es 那样崩溃。
            //
            // 注意：vulkan.libname 不在此设置（对齐 Ynnyny），由 PojavLauncher.java 通过
            // System.setProperty("org.lwjgl.vulkan.libname", "libMoltenVK.dylib") 设置。
            // 若在此用 -D 传 "libMoltenVK.dylib"，LWJGL Library.loadNative 会加 "lib" 前缀和
            // ".dylib" 后缀，得到 "liblibMoltenVK.dylib.dylib"（错误文件名）。
            //
            // MoltenVK 配置（对齐 Ynnyny）：
            // - RESUME_LOST_DEVICE=1：设备丢失后自动恢复
            // - SYNCHRONOUS_QUEUE_SUBMITS=1：同步队列提交（更稳定，避免竞争）
            // - PREFILL_METAL_COMMAND_BUFFERS=1：预填充 Metal 命令缓冲区（减少 GPU 等待，性能优化）
            setenv("MVK_CONFIG_RESUME_LOST_DEVICE", "1", 1);
            setenv("MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS", "1", 1);
            setenv("MVK_CONFIG_PREFILL_METAL_COMMAND_BUFFERS", "1", 1);
        }
        // 对齐 Ynnyny：使用独立变量 openglLibName，不修改 glLibName（保持原值用于后续判断）
        const char *openglLibName = (strcmp(glLibName, RENDERER_NAME_VULKAN) == 0)
            ? RENDERER_NAME_MOBILEGLUES
            : glLibName;
        // Task 131：-gles 变体是渲染器菜单里的逻辑键（GLES 档），物理 dylib
        // 不随包——共享 libMobileGL.dylib 二进制，后端由上方 MobileGL 分支
        // 设置的 MOBILEGL_BACKEND_TYPE=DirectGLES 选择。LWJGL 的 libname
        // 必须指向磁盘上真实存在的文件（且含连字符的名字会被
        // Platform.mapLibraryName 二次包装，见下方裸名修复注释），故映射到
        // 共享二进制名。
        if (strcmp(openglLibName, RENDERER_NAME_MOBILEGL_GLES) == 0) {
            openglLibName = RENDERER_NAME_MOBILEGL;
        }

        // 关键修复（libMobileGL-gles 加载失败）：这里必须传"裸名"，不能传完整文件名。
        //
        // LWJGL 的 Platform.mapLibraryName（macOS 分支）先用一个正则判断名字是否"已经是
        // dylib 文件名"，是则原样返回，否则交给 System.mapLibraryName 补 "lib" 前缀和
        // ".dylib" 后缀：
        //     private final Pattern DYLIB =
        //         Pattern.compile("(?:^|/)lib\\w+(?:[.]\\d+)*[.]dylib$");
        //     if (DYLIB.matcher(name).find()) return name;
        //     return System.mapLibraryName(name);
        //
        // \w 不含连字符，所以 "libMobileGL-gles.dylib" 不匹配该正则（"lib"+\w+ 在 '-' 处
        // 断开），被误判为需要补前缀后缀 -> "liblibMobileGL-gles.dylib.dylib"，文件不存在
        // -> UnsatisfiedLinkError。其余渲染器名（mobileglues / OSMesa.8 / gl4es_114 /
        // MobileGL / MoltenVK）都能匹配，所以只有 GLES 这个带连字符的库名中招。
        //
        // 传裸名（去掉 "lib" 前缀与 ".dylib" 后缀）对全部渲染器都成立：裸名一定不匹配
        // DYLIB 正则（开头不是 lib），于是统一走 System.mapLibraryName 补回，得到与磁盘
        // 完全一致的文件名。
        NSString *openglLibBareName = lwjglBareLibName(openglLibName);
        // Task146：Mithril（OpenGL 4.0 档）libname 从裸名升级为绝对路径。
        // 病历：Mithril 会话 make-current 探针证实渲染器自身 glGetString 正常
        // 返回版本号（dlsym 自 dlsym_EGL 记录的句柄），但 LWJGL
        // GL.createCapabilities 拿到的同名解析返回 NULL → "no OpenGL context"。
        // 唯一未定因素：裸名 libname 的 dlopen 能否命中 dlsym_EGL 已加载的
        // 实例取决于 dyld 的路径/安装名匹配。绝对路径使 LWJGL 的 dlopen 与
        // @rpath 预加载指向同一物理文件（dyld 按规范路径去重 → 同一实例），
        // 函数解析必然落在 Mithril 自身实现上。三指针对比探针（gl_bridge
        // make-current 分支）同场留证：修复生效则 RESOLVED-SAME 且 ver 非空。
        // 文件不存在时回退裸名（原行为），其余渲染器路径零改动。
        NSString *openglLibPush = openglLibBareName;
        if (strcmp(glLibName, RENDERER_NAME_MITHRIL) == 0) {
            // Task156：Mithril 的 opengl.libname 优先指向 GL 垫片 libmithril_glshim.dylib
            //（re-export libmithril 全部符号 + 本地 glGetIntegerv/glGetInteger64v 对
            // limit 枚举 0 值补下限——MC 26.2 DynamicUniformStorage 的
            // GL_UNIFORM_BUFFER_OFFSET_ALIGNMENT 除零崩溃根修，见
            // Natives/mithril_gl_shim.c 病历）。垫片缺失时回退 Task146 绝对路径
            //（dlsym-direct 解析仍成立，仅 /0 补底失效），再回退裸名（原行为）。
            NSString *ame156_shim = [[[NSBundle mainBundle] bundlePath]
                stringByAppendingPathComponent:@"Frameworks/libmithril_glshim.dylib"];
            if ([[NSFileManager defaultManager] fileExistsAtPath:ame156_shim]) {
                openglLibPush = ame156_shim;
                NSLog(@"[JavaLauncher] Task156: Mithril libname -> GL shim %@ (re-export + limit floors)", ame156_shim);
            } else {
                NSLog(@"[JavaLauncher] Task156: Mithril GL shim missing (%@), falling back to direct dylib", ame156_shim);
                NSString *ame146_abs = [[[NSBundle mainBundle] bundlePath]
                    stringByAppendingPathComponent:@"Frameworks/libmithril.dylib"];
                if ([[NSFileManager defaultManager] fileExistsAtPath:ame146_abs]) {
                    openglLibPush = ame146_abs;
                    NSLog(@"[JavaLauncher] Task146: Mithril libname -> absolute path %@ (dedupe into dlsym_EGL instance)", ame146_abs);
                } else {
                    NSLog(@"[JavaLauncher] Task146: Mithril abs path missing (%@), fallback to bare name", ame146_abs);
                }
            }
        }
        // ★Task494 P1-4：AME429 渲染器插件会话 → opengl.libname 直取插件 dylib
        //   绝对路径（Task146 判例的插件版）。病历：插件会话 java.library.path
        //   恒指 App Frameworks，裸名 opengl.libname 的 dlopen 可能命中
        //   Frameworks 副本而非预载的插件目录副本 → dyld 路径去重失效，
        //   GL.createCapabilities 的函数指针落在无上下文实例（Task146 病历
        //   的插件变体）。绝对路径使 LWJGL dlopen 与预载指向同一物理文件
        //   （dyld 规范路径去重 → 同一实例），函数解析必然落在插件自身实现
        //   上。ame429_dylib 为插件块局部量、本作用域不可见，已经
        //   ame494_pluginDylibAbs 随行传递（声明/赋值/置空三处见插件块）。
        //   内置渲染器链（Task156 shim → Task146 abs → 裸名）原序原样不动：
        //   插件会话 glLibName = AMETHYST_RENDERER = 插件 dylib 文件名 ≠
        //   libmithril.dylib，两链天然互斥；本分支置链后仅作终值兑底
        //   （防未来出现与内置同名的插件包时裸名/垫片链抢先命中错误实例）。
        if (ame494_pluginDylibAbs.length > 0 &&
            [[NSFileManager defaultManager] fileExistsAtPath:ame494_pluginDylibAbs]) {
            openglLibPush = ame494_pluginDylibAbs;
            NSLog(@"[Task494] P1-4: plugin session opengl.libname -> absolute %@", ame494_pluginDylibAbs);
        }
        PUSH_MARGV_FORMAT(@"-Dorg.lwjgl.opengl.libname=%s", openglLibPush.UTF8String);

        // 关键修复（参照 FCL，阶段4：26.2 图形 API 切换无效）：
        // 之前仅在 renderer=libMoltenVK.dylib 时由 PojavLauncher.java 通过 System.setProperty 设置
        // org.lwjgl.vulkan.libname，导致用户保留默认 renderer=auto（解析为 ANGLE）并切换
        // graphicsApi=prefer_vulkan 时，LWJGL 找不到 Vulkan 库 → MC 静默回退 OpenGL。
        //
        // FCL 做法：在 JVM 启动前通过 -D 系统属性同时确定 OpenGL 和 Vulkan 两条路径的 native 库，
        // 无论 MC 最终选哪条路都能找到对应的库。
        //
        // 传裸名（由 lwjglBareLibName 从 RENDERER_NAME_VULKAN 剥出 "MoltenVK"）：裸名不匹配
        // LWJGL 的 DYLIB 正则，必定走 System.mapLibraryName 补回 "lib" 前缀与 ".dylib" 后缀，
        // 得到 "libMoltenVK.dylib"。
        //
        // 顺便修正此处原有注释：它声称传 "libMoltenVK.dylib" 会被二次包装成
        // "liblibMoltenVK.dylib.dylib" —— 实际上 "libMoltenVK.dylib" 是匹配 DYLIB 正则的，
        // 原样返回并不会被二次包装（日志中 Vulkan 正常加载即为佐证）。真正会中招的是
        // 名字含连字符的库（见上方 opengl.libname 的修复）。改传裸名是为了与 opengl 侧
        // 统一口径，也让规则对任何文件名都成立。
        //
        // 安全性：即使 MC 最终走 GL 路径，加载 MoltenVK 也无副作用（GL 路径不调用 Vulkan 入口）。
        PUSH_MARGV_FORMAT(@"-Dorg.lwjgl.vulkan.libname=%s",
                          lwjglBareLibName(RENDERER_NAME_VULKAN).UTF8String);

        // 显式指定 spirv-cross 库名（参照 catsruledogs/Amethyst-iOS-25）：
        // LWJGL spvc 模块默认查找 "spirv-cross" -> 加载 libspirv-cross.dylib（macOS 标准名），
        // 但实际文件名为 libspirv-cross-c-shared.0.dylib（带版本后缀的 SO 名）。
        // 显式设置 -Dorg.lwjgl.spvc.libname=spirv-cross-c-shared.0，LWJGL 的 Library.loadNative
        // 会对 libname 加 "lib" 前缀和 ".dylib" 后缀，得到 "libspirv-cross-c-shared.0.dylib"，
        // 从 library.path（Frameworks）找到该文件。
        PUSH_MARGV_LITERAL("-Dorg.lwjgl.spvc.libname=spirv-cross-c-shared.0");

        // ★Task506：SPIRV-Tools 绑定库名固定（MC 26.4 renderpearl
        // PipelineValidator.validateSPIRV 必经）。LWJGL SPV 类的配置键为
        // org.lwjgl.shaderc.spirv_tools.libname；不设时默认同样解析到
        // "shaderc"，这里显式钉死 = 对未来 LWJGL 默认漂移免疫。SPIRV-Tools
        // C API（spvContextCreate/spvValidateBinary/spvSoftwareVersionString
        // 等 55 符号）自 Task506 起由 from-source libshaderc_impl.dylib
        // 内嵌实现（Natives/spirv_tools_impl.c，轻量结构校验器），经
        // libshaderc.dylib shim re-export 透出；mclo.gs/eIVBKcO 判例
        // "A required function is missing: spvSoftwareVersionString" 结构性闭合。
        PUSH_MARGV_LITERAL("-Dorg.lwjgl.shaderc.spirv_tools.libname=shaderc");
    }

      // 添加authlib-injector参数以支持第三方认证账户的皮肤显示
    if ([accountId length] > 0 && [BaseAuthenticator.current isKindOfClass:[ThirdPartyAuthenticator class]]) {
        BaseAuthenticator *currentAuth = BaseAuthenticator.current;
        if (currentAuth.authData[@"authserver"] != nil) {
            NSLog(@"[JavaLauncher] Adding authlib-injector arguments for third party account");
            NSArray *authlibArgs = [(ThirdPartyAuthenticator *)currentAuth getJvmArgsForAuthlib];
            if (authlibArgs.count > 0) {
                for (NSString *arg in authlibArgs) {
                    // arg 来自 authlibArgs 数组，是 strong 引用；但数组本身可能在循环外
                    // 被释放，为防止悬垂，通过 PUSH_MARGV_FORMAT 持久化
                    PUSH_MARGV_FORMAT(@"%@", arg);
                    NSLog(@"[JavaLauncher] Added authlib-injector arg: %s", arg.UTF8String);
                }     
            } else {
                NSLog(@"[JavaLauncher] Warning: No authlib-injector arguments available");
            }
        }
    }
  
    NSString *librariesPath = [NSString stringWithFormat:@"%@/libs", NSBundle.mainBundle.bundlePath];
    PUSH_MARGV_FORMAT(@"-javaagent:%@/patchjna_agent.jar=", librariesPath);
    // [Metallum agent]（Task201 随上游同步）原生 Metal 后端（26.2 / 26.3）：
    //   * jar 由 JavaApp/libs/others/ 随包落在 app/libs/（见根 Makefile 的 payload 目标），
    //     agent 自带 metallum 类集与 natives/ios（libmetallum.dylib、libspvc.dylib），
    //     运行期自行解出到沙盒，不需要 Frameworks 另行放置。
    //   * 注入范围由 agent 自己判定（premain 按 MC 版本 / 加载器分流：26.2 走
    //     classes262 类集、Fabric 缺桩时跳过相应步骤、Forge 走 dummy provider
    //     且不注入自带 slf4j）。
    //   * jar 不在 libs/ 时安静跳过，便于回滚与 A/B。
    //   * [fix/java8-agent] 只对 MC major >= 26 挂载：agent 的 class 文件版本是
    //     65.0（Java 21+ 编译），而老版本 MC 走 Java 8（class 上限 52.0）——
    //     此前"老版本 MC 没有目标类，转换器天然 no-op"的假设漏掉了 agent
    //     本身在 Java 8 上就加载不了这件事（UnsupportedClassVersionError ->
    //     "processing of -javaagent failed" -> JVM 直接 abort，premain 阶段
    //     全灭，GL/SFPEW 代码根本没机会跑）。
    //     26.x 强制 Java 25（ResolveLwjglVersion 同款 major 判定），class 65 可加载。
    // ★ Task466：挂载旗标（ame466-agent-cp-conditional）——下方 classpath 循环
    //   的 Task341 排除改为条件式：仅 agent 未挂载（旧会话）时才禁入 -cp。
    BOOL ame466_metallumAgentMounted = NO;
    if ([[NSFileManager defaultManager] fileExistsAtPath:
            [librariesPath stringByAppendingPathComponent:@"metallum_agent.jar"]]) {
        NSString *metallumMcVersionId = nil;
        if ([launchTarget isKindOfClass:NSDictionary.class]) {
            metallumMcVersionId = [launchTarget[@"id"] description];
        } else if ([launchTarget isKindOfClass:NSString.class]) {
            metallumMcVersionId = (NSString *)launchTarget;
        }
        NSInteger metallumMcMajor = ame98_mcMajorFromVersionId(metallumMcVersionId);
        if (metallumMcMajor >= 26) {
            ame466_metallumAgentMounted = YES;
            PUSH_MARGV_FORMAT(@"-javaagent:%@/metallum_agent.jar=", librariesPath);
            // 把实例的 MC 版本 id 传给 agent（按版本选 metallum 类映射）
            if (metallumMcVersionId.length > 0) {
                PUSH_MARGV_FORMAT(@"-Dmetallum.mc.version=%@", metallumMcVersionId);
            }
            NSLog(@"[JavaLauncher] Task201: Metallum agent enabled: -javaagent:metallum_agent.jar (mcVersion=%@)",
                  metallumMcVersionId);
        } else {
            // Task341 文案修正：旧从句 "this session runs Java 8" 是写死的误导
            //   （1.20.1 实际跑 Java 17）；从句删除，修饰语改为与 Task341 根修
            //   同源的口径（agent jar 已摘出 -cp，见下方 classpath 循环排除）。
            NSLog(@"[JavaLauncher] Task201: Metallum agent skipped: MC major %ld < 26 (agent needs Java 21+ class files; agent jar also kept off -cp per Task341)",
                  (long)metallumMcMajor);
        }
    }
    if(getPrefBool(@"general.cosmetica")) {
        PUSH_MARGV_FORMAT(@"-javaagent:%@/arc_dns_injector.jar=23.95.137.176", librariesPath);
    }
    if(getPrefBool(@"video.fix_simple_voice_chat_mod")) {
        PUSH_MARGV_FORMAT(@"-javaagent:%@/patchsvc.jar=", librariesPath);
    }
    // ★ Task251（反馈 2 四修）：patchsvc agent 改为无条件注入——它的 premain
    //   还承担游戏会话 Java shutdown hook 注册（写 _exit 标记，26.3 退出
    //   挂死双保险的甲路；仅 -Dame.game.session=1 时注册，headless 零影响）。
    //   语音修复 transformer 本身对无关会话零副作用（只拦 6 个音频类）。
    if (!getPrefBool(@"video.fix_simple_voice_chat_mod")) {
        PUSH_MARGV_FORMAT(@"-javaagent:%@/patchsvc.jar=", librariesPath);
    }
    // ★ Task251：游戏会话标记（premain 据此决定是否注册 shutdown hook；
    //   headless JVM 不带此属性 = 安装器流程零回归）。
    PUSH_MARGV_LITERAL("-Dame.game.session=1");

    // ★ Task263（⑧大型整合包 Cobblemon showdown 卡死根修）：路径绝对化 agent。
    //   病历（261/262/263 四轮装机 gamelog，挂死签名逐字一致）：Cobblemon 的
    //   GraalShowdownService 用 java.io File("showdown") 相对路径解压 showdown.zip
    //   （系统调用按进程真实 CWD 落盘），而 GraalJS 校验 js.commonjs-require-cwd=
    //   "showdown" 时 TruffleFile.exists() 经自定义 FileSystem checkAccess 走 NIO
    //   UnixPath.toRealPath（相对路径预绝对化到 -Duser.dir 属性基准）。JDK21 桌面
    //   实证：两个基准不同时（java.io=真实 CWD / NIO=属性），解压产物对校验不可见
    //   -> guest Error "Invalid CommonJS root folder: showdown" -> ShowdownThread
    //   未捕获死亡，latch.countDown() 永不执行 -> ShowdownThread.launch() 的
    //   latch.await() 永久驻停 Render thread -> fps=0、SDL 窗口永不创建 -> 黑屏
    //   "无输出"。showdown_agent（premain + ClassFileTransformer，按类名门控两个
    //   Cobblemon 类）把 4 个相对路径 LDC 常量改写为 ame.showdown.home 锚定的绝对
    //   拼接，彻底绕开相对解析基准（本地真 jar 端到端实证：全分歧场景
    //   openConnection 完整成功，106MB 真实 showdown 解压到锚定目录零泄漏）。
    //   agent class 文件为 javac 默认 target（Java 8 兼容），全会话无条件注入
    //   （同 Task251 patchsvc 先例）；无 Cobblemon 会话 transformer 按类名零匹配。
    //   -Dame.showdown.home=<gameDir> 与 -Duser.dir 同源同值（ame97 chdir 同参）。
    if ([[NSFileManager defaultManager] fileExistsAtPath:
            [librariesPath stringByAppendingPathComponent:@"showdown_agent.jar"]]) {
        PUSH_MARGV_FORMAT(@"-javaagent:%@/showdown_agent.jar", librariesPath);
        PUSH_MARGV_FORMAT(@"-Dame.showdown.home=%@", gameDir);
        NSLog(@"[JavaLauncher] Task263: showdown agent enabled (ame.showdown.home=%@)", gameDir);
    } else {
        NSLog(@"[JavaLauncher] Task263: showdown_agent.jar not found in libs, path fix unavailable (Cobblemon modpacks may hang at showdown init)");
    }

    // ★Task500-A（PW2Cduc 病历）：Iris/renderpearl GpuTexture glId 桥 agent。
    //   NeoForge 26.3 整合包 Initializing game 崩溃：Iris mixin
    //   texture.MixinAbstractTexture 注入的 AbstractTexture.getTexture 钩子
    //   调用 GpuTexture.iris$getGlId()，而该方法本应由 Iris 自己的 GpuTexture
    //   mixin 注入（本环境该 mixin 链断裂缺席）→ NoSuchMethodError。
    //   premain transformer 在 GpuTexture 首次 define 前补 public int
    //   iris$getGlId()（反射查 GL id，缺失回落 0，绝不抛），Iris 的调用点
    //   恒可解析；mod jar 与游戏 jar 磁盘零改动。非 26.x 会话该类永不加载
    //   = 零匹配 no-op（Task251 patchsvc 无条件注入先例同款）。jar 随 libs/
    //   进 -cp（Task341/465 判例：织入代码引用 agent 类必须 jar 在 -cp）。
    if ([[NSFileManager defaultManager] fileExistsAtPath:
            [librariesPath stringByAppendingPathComponent:@"irisbridge_agent.jar"]]) {
        PUSH_MARGV_FORMAT(@"-javaagent:%@/irisbridge_agent.jar", librariesPath);
        NSLog(@"[JavaLauncher] Task500-A: irisbridge agent enabled (GpuTexture glId bridge armed)");
    } else {
        NSLog(@"[JavaLauncher] Task500-A: irisbridge_agent.jar not found in libs, Iris GpuTexture bridge unavailable (Iris shader modpacks may crash at Initializing game)");
    }

    // ★Task429（§11.2 刀口②）：插件 -javaagent 注入（"顺便修改"主通道）。
    //   聚合侧已收编存在性校验过的绝对路径（插件目录相对路径 + java.inject
    //   权限双闸 fail-closed）；此处按既有 agent 判例推送（jar 由 JVM 自加载
    //   并自动追加到系统 classpath——Task341 ame341-agent-cp-exclusion 同款
    //   语义，插件 agent jar 不需要也不进入下方 -cp 目录收集）。
    //   agent 参数带 "="（与 patchjna/patchsvc 同形态：无参 agent 亦合法）。
    {
        NSArray *ame429_agents = ame429_javaInjectSnapshot()[@"agentJars"];
        for (NSString *ame429_agentJar in ame429_agents) {
            if (![ame429_agentJar isKindOfClass:[NSString class]]) continue;
            PUSH_MARGV_FORMAT(@"-javaagent:%@=", ame429_agentJar);
            NSLog(@"[Ame429] knife② plugin javaagent injected: %@", ame429_agentJar);
        }
        // §11.3：agent 自带 native（metallum 同款运行期解出未签名 dylib）的
        //   dlopen 前提检测 —— 有 agent 注入即探一次（不满足只提示不阻断）
        if (ame429_agents.count > 0) ame429_jitExemptionSatisfied(NO);
    }

    // ★ Task259（清单 10）：FO 整合包 26.3 局域网游戏闪退根修。
    //   病历（456d65e hs_err_pid28441.log，21:08:24，elapsed 35.9s + fatal_trace
    //   21:02:56 三连 abort()）：FO 自带 e4mc 模组，"对局域网开放"时其
    //   e4mc_minecraft-init 线程初始化 netty-incubator-codec-quic（0.0.74.Final
    //   .e4mc.1，fork 版），Quiche.loadNativeLibrary() 从 natives.e4mc.link 下载
    //   libnetty_quiche_osx_aarch_64_74.dylib 落盘后 System.load —— 运行时解包的
    //   dylib 无有效代码签名，iOS 内核在 JNI_OnLoad+0x0 首条指令 SIGBUS，
    //   整个 JVM 当场死亡（用户视角：一开局域网就闪退，三次复现）。
    //   修法（零字节码手术，e4mc fork 自带的发行版打包者接口）：
    //   -Dlink.e4mc.native_path=<不存在路径> 使 loadNativeLibrary 直达
    //   System.load 分支（跳过缓存目录探测/SHA-256/下载），对不存在文件
    //   抛 UnsatisfiedLinkError（无映射无 SIGBUS）→ 其 catch 原样 rethrow →
    //   Quiche.<clinit> 的 afInet 等 JNI 常量调用同样 ULE → EIEE →
    //   e4mc QuiclimeSession.start() 的 try/catch 接住 → fail(t) 记日志 →
    //   init 线程优雅死亡。e4mc 公网中继在 iOS 不可用（原生 quic 无法加载，
    //   设计使然），游戏本体/原版局域网/内置陶瓦联机全部不受影响。
    //   关闭开关：偏好 debug 段设 ame259.quic_guard=false（无此键 = 开启）。
    if (getPrefBool(@"debug.ame259_quic_guard") == NO) {
        PUSH_MARGV_LITERAL("-Dlink.e4mc.native_path=/nonexistent.ame259.quic-disabled");
        NSLog(@"[JavaLauncher] Task259: link.e4mc.native_path stubbed "
              @"(netty-quic native SIGBUS guard; e4mc relay degrades gracefully)");
    } else {
        NSLog(@"[JavaLauncher] Task259: quic guard disabled by preference "
              @"debug.ame259_quic_guard -- e4mc will attempt native quic load");
    }

    // Workaround random stack guard allocation crashes
    PUSH_MARGV_LITERAL("-XX:+UnlockExperimentalVMOptions");
    PUSH_MARGV_LITERAL("-XX:+DisablePrimordialThreadGuardPages");

    // 关键修复（liblwjgl_stb SIGILL 崩溃，CodeCache 满）：
    //   崩溃日志显示 "CodeCache is full. Compiler has been disabled." 紧接 SIGILL
    //   at liblwjgl_stb.dylib+0x4d26c。复现路径包括：
    //   - 1.16.5 + libOSMesa + zink + MoltenVK（Java 8）
    //   - 1.20.1 + Forge + mobileglues（Java 17）
    //   说明根因与渲染器无关，是 CodeCache 容量不足。
    //
    //   项目从未设置 CodeCache 参数，完全依赖 JVM 默认值：
    //   - Java 8 默认 ReservedCodeCacheSize=48MB
    //   - Java 17+ 默认 240MB（仍可能在大量 native 加载下紧张）
    //
    //   CodeCache 满后 JIT 编译中的方法被部分无效化，CPU 执行到损坏的指令序列
    //   → SIGILL（崩溃点落在 liblwjgl_stb 是因为 stb_truetype 字体光栅化是首个
    //   大量 JIT 的 native wrapper，与渲染器无关）。
    //
    //   修复：设置为 64m，对 Java 8/17/21/25 全部生效。
    //   - 64m 仍比 Java 8 默认值（48MB）大 33%，足够避免 CodeCache 满导致的 SIGILL
    //   - InitialCodeCacheSize=16m 避免启动时立即触发 CodeCache 扩容（默认 2.25m
    //     会多次扩容，每次扩容都触发全局锁）
    //   - CodeCacheExpansionSize=4m 减少扩容次数（默认 64K 太小）
    //   - +UnlockExperimentalVMOptions 已在上一行启用，无需重复
    //
    //   iOS 27 SIGBUS fix (non-TXM devices, e.g. A15):
    //   On iOS 26+, -XX:+MirrorMappedCodeCache maps JIT code into RX memory
    //   allocated by the StikDebug debugger. With 256m, the mirrored region
    //   extends into pages whose executability is unreliable, causing intermittent
    //   SIGBUS when JIT-compiled code lands on those pages. The crash is
    //   intermittent because it depends on how much JIT code the JVM generates
    //   at runtime - if it stays within the safe region, the app exits normally.
    //   Reducing to 64m constrains the mirror mapping within the debugger's
    //   reliably allocated RX region, eliminating the SIGBUS.
    //   Repro: iOS 27 + A15 (no TXM) + StikDebug + Java 21 (MC 1.21.1).
    //   Java 25 (MC 26.2+) is unaffected - its JIT handles mirror mapping
    //   more robustly and doesn't trigger the crash even with 256m.
    // ★ Task284（"把 CodeCache 调大"）：分轨放大——镜像映射路径（iOS 26+）
    //   维持 64m：上文 SIGBUS 病历的硬边界，StikDebug 授予的 RX 映射恒
    //   64MB（装机日志 "Requesting 64 MB for JIT mapping" 为外部工具定值，
    //   本仓库不可调），预留超出 = 镜像越界到不可靠页，间歇 SIGBUS 复发；
    //   非镜像路径（iOS < 26：TrollStore/越狱/direct JIT）无此约束放大到
    //   256m——大整合包（Forge 1.12.2 + 17 coremods 装机会话）JIT 体量
    //   余量，杜绝 "CodeCache is full. Compiler has been disabled." 退化
    //   解释执行。
    //   ★ Task285（"性能优先扩大CodeCache"装机追平）：镜像轨 64m 预算内
    //   Initial 16m→48m / Expansion 4m→8m 一次到位——Forge 17+ coremods
    //   类加载 JIT 编译高峰期不再经历多次堆扩张（每次扩张 = RX 映射内
    //   mprotect 页翻转 + 锁窗口），commit 是虚拟预留、物理页按需分配，
    //   驻留零增加；总预算仍锁死 64m 外部硬边界。
    //   ★ Task342（"1.20.1 闪退"第二轮实弹）：iOS 27.0.1 (M4/TXM) + StikJIT
    //   + Java 17 装机日志实锤新形态——ReservedCodeCacheSize=64m 轨仍
    //   SIGBUS at ~StubRoutines::call_stub（pc 落在 JIT26 mapping RX 段
    //   +0xbc），且 libjvm 自报 "mapping at RW=0x7128108000, RX=0x7124108000"
    //   即 RW-RX 相距 1GB（正常镜像布局应 ≈ 请求值紧邻，参照上游 issue
    //   #293 样本 RW=RX+240MB）——镜像双视图关系破裂，RX 段无有效代码可
    //   执行 → 取指 access fault。同一 flag 在 Java 21/25 会话正常（用户
    //   Cobblemon 会话健康），问题窄化为 jre17 mirror 链（libjvm×StikJIT
    //   应答协议）。修法：debug.mirror_codecache_disable 自救开关（默认
    //   NO 零行为变化）——开启后 iOS26+ 会话退役 -XX:+MirrorMappedCode
    //   Cache 并走 256m 非镜像轨；崩溃弹窗（ame273）提供一键开启。
    BOOL ame342_retireMirror = getPrefBool(@"debug.mirror_codecache_disable");
    // ★Task430（二代 issue#2）：marker 文件兜底信号——ame273 濒死自动自救
    //   路径写 pref + ame342_mirror_retired.txt 双通道，pref 落盘万一竞态
    //   失败时 marker 在场同样退役镜像轨，防自动自救哑火（文件通道在
    //   fopen+fsync 后跨进程杀场景最可靠）。
    if (!ame342_retireMirror) {
        const char *ame430_home = getenv("POJAV_HOME");
        if (ame430_home != NULL) {
            char ame430_marker[1024];
            snprintf(ame430_marker, sizeof(ame430_marker),
                     "%s/ame342_mirror_retired.txt", ame430_home);
            if (access(ame430_marker, F_OK) == 0) {
                ame342_retireMirror = YES;
                NSLog(@"[JavaLauncher] Task430: ame342_mirror_retired.txt marker present -- retiring MirrorMappedCodeCache (auto-rescue fallback signal)");
            }
        }
    }
    //   ★ Task433（二代 issue#3）：TXM 调试 JIT 环境闸——自救（退役镜像
    //   轨）在 StikJIT/TXM 调试 JIT 设备上是结构性死路。jre17 libjvm
    //   反汇编实锤（task433_jit26_xref2/disasm）：JIT26 调试映射函数
    //   （dlsym DeviceHasTXM / XNU_HAS_TXM 环境变量 → brk #0x69 向调试器
    //   请求可执行区 → vm_remap 造 RW 别名 → "mapping at RW=%p, RX=%p"）
    //   由 MirrorMappedCodeCache 旗标单点闸控（闸字节关闭即 return NULL
    //   回落普通 mmap 路径）；普通路径产出的内存页在 TXM 下从未被授权
    //   可执行 → 首次取指 ~StubRoutines::call_stub 即 SIGBUS BUS_ADRALN
    //   （pc==si_addr，装机 hs_err_pid41485 实锤：自救已激活 256m 轨仍同
    //   签名崩，启动后 55ms java.lang <clinit> 首次 Java 调用即死；x4/x23
    //   同区段 Interpreter codelet 也从未执行）。即镜像轨是 TXM 调试 JIT
    //   设备唯一可执行内存通道——自救请求在该环境被忽略（镜像轨保留），
    //   弹窗文案（main_hook ame273 ame433 分支）同步改道讲真话。
    if (ame342_retireMirror && JIT26IsLikelyDebuggerKeepAttached()) {
        ame342_retireMirror = NO;
        NSLog(@"[JavaLauncher] Task433: self-rescue requested but TXM debugger JIT active -- mirror track kept (non-mirror track is non-executable under TXM debug JIT; gen2 issue#3)");
    }
    // ★Task434（二代 issue#3 跟进）：TXM 调试 JIT + 镜像轨会话的运行时
    //   JIT26 能力预检（ame434 探针：XNU_HAS_TXM / DeviceHasTXM /
    //   "Got JIT mapping" 三特征字符串任一命中即具备）。装机实锤：Java 21
    //   21.0.8 构建镜像轨旗标在册但 latestlog 全程零 mapping 行 = 映射请求
    //   零发起，TXM 下必然首取指即崩（hs_err_pid46873 与 Task430 病历同形）。
    //   探针结果落 ame434_jit26_missing.txt marker，ame273 据此给精确处置
    //   指引（换 Java 17），取代被装机实测证伪的「改用 Java 21」建议。
    if (@available(iOS 26.0, *) && !ame342_retireMirror && JIT26IsLikelyDebuggerKeepAttached()) {
        ame434_probeJit26Runtime(javaHome);
    }
    if (ame342_retireMirror) {
        NSLog(@"[JavaLauncher] Task342: debug.mirror_codecache_disable=1 -- retiring MirrorMappedCodeCache for this session (self-rescue path)");
    }
    if (ame286_legacyVersion) {
        // ★ Task286：远古版 JIT 体量极小（PocketJ legacy path 同值
        //   2M/16M）——小预留降低 iOS 虚拟地址空间压力，Classic/Alpha
        //   无大 CodeCache 需求；镜像轨 64m 硬边界内富余。
        PUSH_MARGV_LITERAL("-XX:ReservedCodeCacheSize=16m");
        PUSH_MARGV_LITERAL("-XX:InitialCodeCacheSize=2m");
    } else if (@available(iOS 26.0, *) && !ame342_retireMirror) {
        PUSH_MARGV_LITERAL("-XX:ReservedCodeCacheSize=64m");
        PUSH_MARGV_LITERAL("-XX:InitialCodeCacheSize=48m");
        PUSH_MARGV_LITERAL("-XX:CodeCacheExpansionSize=8m");
    } else {
        PUSH_MARGV_LITERAL("-XX:ReservedCodeCacheSize=256m");
        PUSH_MARGV_LITERAL("-XX:InitialCodeCacheSize=32m");
        PUSH_MARGV_LITERAL("-XX:CodeCacheExpansionSize=8m");
    }

    // On iOS 26, use mirror mapped JIT by default
    if (@available(iOS 26.0, *) && !ame342_retireMirror) {
        PUSH_MARGV_LITERAL("-XX:+MirrorMappedCodeCache");
    }

    // Disable Forge 1.16.x early progress window
    PUSH_MARGV_LITERAL("-Dfml.earlyprogresswindow=false");
    // Task203：Forge 26.x（64.x）early display 抑制散弹。装机病历
    // （用户实测，Forge 26.1.2 + MobileGlues）：early display 的独立小
    // 上下文在转译层上初始化着色器失败（"An error occurred initializing
    // shaders"）→ Forge 退到 LWJGL tiny file dialogs 的错误弹窗 → iOS 无
    // applescript/kdialog/zenity → "missing software!" 控制台 y/n 回退
    // （stdin=/dev/null，EOF 即返回，不会死锁，但提示吓人且 early display
    // 本身已废）。旧属性名 fml.earlyprogresswindow 对 26.x 已失效，
    // 补齐新代 Forge/NeoForge 的两个属性名；未知属性对 JVM/其他框架
    // 无害（忽略）。early display 被跳过后 Forge 无进度小窗直接进主
    // 渲染——在转译层上反而更稳（少一个异构 GL 上下文）。
    PUSH_MARGV_LITERAL("-Dneoforge.enabledEarlyDisplay=false");
    PUSH_MARGV_LITERAL("-Dforge.disableEarlyDisplay=true");

    // Load java
    NSString *libjlipath8 = [NSString stringWithFormat:@"%@/lib/jli/libjli.dylib", javaHome]; // java 8
    NSString *libjlipath11 = [NSString stringWithFormat:@"%@/lib/libjli.dylib", javaHome]; // java 11+
    BOOL isJava8 = [fm fileExistsAtPath:libjlipath8];

    // ============================================================================
    // JVM 性能优化（保守参数，不影响启动稳定性）
    // ============================================================================
    // ★ Task255（清单 11：JVM 预设）：按 java.jvm_preset 四档注入 GC 策略。
    //   memory（省内存）：G1 激进收缩——小年轻代 + 高归还比率，堆占用峰值
    //     显著下降（代价：GC 更频繁，帧生成时间波动略大）；
    //   normal（默认）：既有定稿（G1GC + 50ms + StringDeduplication，历轮
    //     装机验证基线，零回归面）；
    //   performance（性能优先）：大年轻代 + 20ms 停顿目标——减少 GC 触发
    //     频率，吞吐优先（代价：单次 GC 略长、堆占用更高）；
    //   custom：不注入任何 GC 段（用户经 java.jvm_preset_custom_args /
    //     java_args 自管，见 init_loadCustomJvmFlags 的 custom 注入链）。
    // 仅对 Java 17+ 启用 G1GC 调优。Java 8 的 G1GC 不够成熟：memory 档给
    // SerialGC（足迹最小），performance 档给 ParallelGC（吞吐最大）。
    // 不添加 -XX:+AlwaysPreTouch（延长启动时间）、-XX:TieredStopAtLevel=1（降低 JIT 性能）、
    // -XX:CICompilerCount=1（减少编译线程）等可能影响游戏体验的参数。
    // -XX:+UnlockExperimentalVMOptions 已在上方添加，UseStringDeduplication 需要实验模式。
    /* ★ Task256（清单 8）：解析链 profile.jvm_preset → java.jvm_preset → normal
       （ame256_effectiveJvmPreset 单一事实源，与 init_loadCustomJvmFlags 的
       custom 注入点同源）。 */
    NSString *ame255_preset = ame256_effectiveJvmPreset();
    if (![ame255_preset isKindOfClass:[NSString class]] || ame255_preset.length == 0) ame255_preset = @"normal";
    BOOL ame255_isCustom = [ame255_preset isEqualToString:@"custom"];
    if (!isJava8) {
        if (ame255_isCustom) {
            NSLog(@"[JavaLauncher] Task255 JVM preset=custom: GC tuning skipped (user-managed via jvm_preset_custom_args/java_args)");
        } else if ([ame255_preset isEqualToString:@"memory"]) {
            // 省内存档：G1 激进收缩。G1NewSizePercent 5%（默认 5）→ 保持，
            // MaxNewSizePercent 40%（默认 60）压小年轻代；MinHeapFreeRatio 5 /
            // MaxHeapFreeRatio 15（默认 40/70）→ 并发周期后激进归还内存给系统。
            PUSH_MARGV_LITERAL("-XX:+UseG1GC");
            PUSH_MARGV_LITERAL("-XX:MaxGCPauseMillis=200");
            PUSH_MARGV_LITERAL("-XX:+UseStringDeduplication");
            PUSH_MARGV_LITERAL("-XX:G1MaxNewSizePercent=40");
            PUSH_MARGV_LITERAL("-XX:MinHeapFreeRatio=5");
            PUSH_MARGV_LITERAL("-XX:MaxHeapFreeRatio=15");
            NSLog(@"[JavaLauncher] Task255 JVM preset=memory: G1GC shrink-to-heap (pause=200, MaxNew=40%%, free 5..15)");
        } else if ([ame255_preset isEqualToString:@"performance"]) {
            // 性能优先档：大年轻代（30..50）拉长 GC 间隔 + 20ms 停顿软目标。
            PUSH_MARGV_LITERAL("-XX:+UseG1GC");
            PUSH_MARGV_LITERAL("-XX:MaxGCPauseMillis=20");
            PUSH_MARGV_LITERAL("-XX:+UseStringDeduplication");
            PUSH_MARGV_LITERAL("-XX:G1NewSizePercent=30");
            PUSH_MARGV_LITERAL("-XX:G1MaxNewSizePercent=50");
            NSLog(@"[JavaLauncher] Task255 JVM preset=performance: G1GC throughput (pause=20, young 30..50)");
        } else if (allocmem <= 1024) {
            // ★ Task449（issue#3 第六轮 + Witch 启动器实测对标）：小堆档
            //   （≤1024MB——调试态 jetsam 钉 ~1GB 的主流量面）G1 换 ParallelGC
            //   + ParallelGCThreads=2。判据：~920MB 级堆上 G1 Full GC 压缩
            //   停顿可达 1-2min 量级（Witch JavaLauncher.m:940-945 同结论落地），
            //   与报告者「卡顿掉到 20fps」主诉同源；ParallelGC 双线程小堆
            //   吞吐/停顿更稳。UseStringDeduplication 为 G1 专属（ParallelGC
            //   下 JVM 拒启），本分支不注入。大堆（>1024MB）保持 G1 不变。
            PUSH_MARGV_LITERAL("-XX:+UseParallelGC");
            PUSH_MARGV_LITERAL("-XX:ParallelGCThreads=2");
            NSLog(@"[JavaLauncher] Task449 JVM preset=normal: small-heap (allocmem=%d MB <= 1024) ParallelGC x2 (Witch parity; G1 full-GC freeze mitigation)", allocmem);
        } else {
            // G1GC：Java 9+ 默认 GC，显式启用确保一致性。
            // 适合大堆内存（MC 通常分配 2-4GB），减少 Full GC 停顿。
            PUSH_MARGV_LITERAL("-XX:+UseG1GC");
            // 目标 GC 停顿 50ms（默认 200ms）。
            // 这是一个软目标，JVM 会尽量满足但不强制，不会导致 OOM。
            // 对 MC 的实时渲染有益，减少 GC 引起的卡顿。
            PUSH_MARGV_LITERAL("-XX:MaxGCPauseMillis=50");
            // 字符串去重：G1GC 特性，自动去重老年代中相同值的 String 对象。
            // MC 有大量重复字符串（方块名、物品名、I18N key 等），可节省 5-10% 堆内存。
            // 仅在 G1GC 下生效，开销极小。
            PUSH_MARGV_LITERAL("-XX:+UseStringDeduplication");
            NSLog(@"[JavaLauncher] JVM GC optimization: G1GC + MaxGCPauseMillis=50 + StringDeduplication (Java 17+; preset=%@)", ame255_preset);
        }
    } else {
        // ★ Task255：Java 8 预设分流（G1 不可用档）。
        if ([ame255_preset isEqualToString:@"memory"]) {
            PUSH_MARGV_LITERAL("-XX:+UseSerialGC");
            NSLog(@"[JavaLauncher] Task255 JVM preset=memory (Java 8): SerialGC (smallest footprint)");
        } else if ([ame255_preset isEqualToString:@"performance"]) {
            PUSH_MARGV_LITERAL("-XX:+UseParallelGC");
            NSLog(@"[JavaLauncher] Task255 JVM preset=performance (Java 8): ParallelGC (max throughput)");
        } else {
            NSLog(@"[JavaLauncher] Java 8 detected, skipping G1GC tuning (using default GC; preset=%@)", ame255_preset);
        }
    }

    // Task223 上游同步（upstream 455c3f5a0 / Flux 同款，仅取 SoftRef 一项）：
    // 软引用宽限从每 MB 空闲堆 1 秒降到 250ms，让材质/模型缓存在内存压力下
    // 及时释放而不是 GC 空转（大整合包加载界面的生死线）。Java 8/17+ 通用，
    // 与 GC 选择无关。注：同提交的 -Xss1m 不移植——本文件下方的 -Xss32M 是
    // MC 26.3 RenderPearl→shaderc(glslang) 深递归打穿 1MB 栈的 SIGSEGV 根修
    // （构建 662d6e2 设备日志实证），压回 1m 会复现该崩溃。
    PUSH_MARGV_LITERAL("-XX:SoftRefLRUPolicyMSPerMB=250");

    // ============================================================================
    // Java 线程栈扩容 —— glslang / spirv-cross 深递归防护（MC 26.3）
    // ============================================================================
    // iOS OpenJDK 运行时会在我们的 argv 之后注入 -Xss1M（hs_err 的 flags 序列
    // 实证："-XX:-UseCompressedClassPointers -Xss1M -XX:StackShadowPages=32"，
    // 前两者由本文件推送，故 -Xss1M/StackShadowPages 来自 JRE 内部追加）。
    // JVM 主线程（= MC 的 Render thread）因此只有 1MB 原生栈。MC 26.3 的
    // RenderPearl 在游戏线程上直接调 shaderc（内含 glslang）编译 GLSL，深递归
    // 实测打穿 1MB 栈：SIGSEGV @ glslang::TParseContext::lValueErrorCheck+0x204
    // （构建 662d6e2 设备日志）。在此推大栈：
    //   - 若覆盖了运行时注入的 1M → 全部 Java 线程 32MB 栈，shaderc/spvc 一并安全
    //   - 若运行时注入仍在其后（1M 胜出）→ main_hook.m 的 shaderc 32MB 栈
    //     重定向兜底（独立于参数顺序，保证生效）
    // 32MB 取值对齐 MobileGlues 自身转换线程（设备日志原文 "dedicated 32MB-stack
    // thread"——同一批着色器、同一库家族在该预算下验证安全）。属虚拟内存预留，
    // 物理内存按实际触页计。
    PUSH_MARGV_LITERAL("-Xss32M");

    // ============================================================================
    // JVM fatal error log 定向 —— hs_err_pid*.log 落到可取位置（Task 27）
    // ============================================================================
    // JVM 收到 SIGSEGV/SIGILL 等致命信号时会写 hs_err 文件，默认落在进程 CWD——
    // iOS 上 CWD 不可控（可能只读或用户找不到），这是此前设备上"没有 hs_err
    // 报告"的原因之一。显式定向到 POJAV_HOME（启动器主目录），%p 由 JVM
    // 展开为 pid。与 main_hook.m 的 fatal_trace.txt（abort/exit 直写取证）
    // 互补：SIGSEGV 类死亡走 hs_err，exit/abort 类死亡走 fatal_trace。
    PUSH_MARGV_FORMAT(@"-XX:ErrorFile=%@/hs_err_pid%%p.log", @(getenv("POJAV_HOME")));

    setenv("INTERNAL_JLI_PATH", (isJava8 ? libjlipath8 : libjlipath11).UTF8String, 1);
    void* libjli = dlopen(getenv("INTERNAL_JLI_PATH"), RTLD_GLOBAL);

    if (!libjli) {
        const char *error = dlerror();
        NSLog(@"[Init] JLI lib = NULL: %s", error);
        UIKit_returnToSplitView();
        showDialog(localize(@"Error", nil), @(error));
        return 1;
    }

    // Setup Caciocavallo
    PUSH_MARGV_LITERAL("-Djava.awt.headless=false");
    PUSH_MARGV_LITERAL("-Dcacio.font.fontmanager=sun.awt.X11FontManager");
    PUSH_MARGV_LITERAL("-Dcacio.font.fontscaler=sun.font.FreetypeFontScaler");
    PUSH_MARGV_FORMAT(@"-Dcacio.managed.screensize=%dx%d", width, height);
    PUSH_MARGV_LITERAL("-Dswing.defaultlaf=javax.swing.plaf.metal.MetalLookAndFeel");
    if (isJava8) {
        // Setup Caciocavallo
        PUSH_MARGV_LITERAL("-Dawt.toolkit=net.java.openjdk.cacio.ctc.CTCToolkit");
        PUSH_MARGV_LITERAL("-Djava.awt.graphicsenv=net.java.openjdk.cacio.ctc.CTCGraphicsEnvironment");
    } else {
        // 启用 native access（Java 17+ 支持，Java 25 强制要求）。
        // 参照 catsruledogs/Amethyst-iOS-25：Java 25 对受限方法（@Restricted，含 JNI、
        // sun.misc.Unsafe、Foreign API）的限制更严格，缺失此参数会导致 caciocavallo/LWJGL/JNA
        // 的 native access 触发警告路径，在 bootclasspath/a 未命名模块类上可能引发
        // get_method_id 访问不一致的类元数据导致 SIGSEGV（26.2 启动崩溃的根因）。
        // 日志中 "WARNING: Use --enable-native-access=ALL-UNNAMED to avoid a warning"
        // 也明确提示需要此参数。Java 17/21 添加此参数无副作用，统一在非 Java 8 分支添加。
        // 关键修复（26.2 启动崩溃）：删除 --enable-native-access=ALL-UNNAMED（对齐 Ynnyny 仓库）
        // Ynnyny 仓库不添加此参数也能正常启动 26.2，证明之前的诊断（Java 25 必需）是错误的。
        // 该参数会改变未命名模块的受限方法警告路径，可能干扰 bootclasspath/a 上 caciocavallo
        // 类的初始化顺序。

        // Required by Cosmetica to inject DNS
        PUSH_MARGV_LITERAL("--add-opens=java.base/java.net=ALL-UNNAMED");

        // ★ [FIX262]（Task201 随上游同步）java.base/java.lang 必须对未命名模块 open：
        //   metallum agent 用 defineClass 把 metallum 类集直接定义进 MC 的类加载器，
        //   走的是 ClassLoader#defineClass 反射 + setAccessible(true)。未命名模块下
        //   setAccessible 需要显式 opens，否则抛 InaccessibleObjectException:
        //     module java.base does not "opens java.lang" to unnamed module
        //   ⇒ defineMetallumClasses 整段失败，metallum 一个类都定义不上 ⇒ 26.2 起不来。
        //   （Forge 下 agent 是命名模块，另由 agent 侧 Instrumentation.redefineModule
        //     打开；这一条对两条路径都安全、无副作用。）
        PUSH_MARGV_LITERAL("--add-opens=java.base/java.lang=ALL-UNNAMED");

        // Setup Caciocavallo
        PUSH_MARGV_LITERAL("-Dawt.toolkit=com.github.caciocavallosilano.cacio.ctc.CTCToolkit");
        PUSH_MARGV_LITERAL("-Djava.awt.graphicsenv=com.github.caciocavallosilano.cacio.ctc.CTCGraphicsEnvironment");

        // ★ Task230（反馈 #5：局域网联机首开闪退）：netty 官方开关，跳过原生
        // 传输（kqueue/epoll）的解包与加载。装机日志（39633e4 latestlog.old
        // 尾行）实锤首开 LAN 时 netty kqueue 原生库在重标签/重签窗口被
        // AMFI 击杀（SIGKILL、无崩溃报告）；第二次会话全程纯 Java
        // LocalIoHandler/NIO 联机正常 = 原生传输零收益。与 main_hook 侧
        // hooked_dlopen 的 netty_transport_native 拦截互为双保险。
        PUSH_MARGV_LITERAL("-Dio.netty.transport.noNative=true");

        // Required by Caciocavallo17 to access internal API
        PUSH_MARGV_LITERAL("--add-exports=java.desktop/java.awt=ALL-UNNAMED");
        PUSH_MARGV_LITERAL("--add-exports=java.desktop/java.awt.peer=ALL-UNNAMED");
        PUSH_MARGV_LITERAL("--add-exports=java.desktop/sun.awt.image=ALL-UNNAMED");
        PUSH_MARGV_LITERAL("--add-exports=java.desktop/sun.java2d=ALL-UNNAMED");
        PUSH_MARGV_LITERAL("--add-exports=java.desktop/java.awt.dnd.peer=ALL-UNNAMED");
        PUSH_MARGV_LITERAL("--add-exports=java.desktop/sun.awt=ALL-UNNAMED");
        PUSH_MARGV_LITERAL("--add-exports=java.desktop/sun.awt.event=ALL-UNNAMED");
        PUSH_MARGV_LITERAL("--add-exports=java.desktop/sun.awt.datatransfer=ALL-UNNAMED");
        PUSH_MARGV_LITERAL("--add-exports=java.desktop/sun.font=ALL-UNNAMED");
        PUSH_MARGV_LITERAL("--add-exports=java.base/sun.security.action=ALL-UNNAMED");
        PUSH_MARGV_LITERAL("--add-opens=java.base/java.util=ALL-UNNAMED");
        PUSH_MARGV_LITERAL("--add-opens=java.desktop/java.awt=ALL-UNNAMED");
        PUSH_MARGV_LITERAL("--add-opens=java.desktop/sun.font=ALL-UNNAMED");
        PUSH_MARGV_LITERAL("--add-opens=java.desktop/sun.java2d=ALL-UNNAMED");
        PUSH_MARGV_LITERAL("--add-opens=java.base/java.lang.reflect=ALL-UNNAMED");
        // 参照 catsruledogs/Amethyst-iOS-25：不添加 sun.awt / sun.awt.image / java.awt.peer 的
        // add-opens。catsruledogs 不加这些 opens 也能正常启动 26.2 + Java 25。
        // workspace 之前多加这 3 条 opens 会导致 Java 25 上 GE 提前初始化，
        // 在 caciocavallo25 的 CTCGraphicsEnvironment 注册完成前触发 get_method_id → SIGSEGV。
        // 纯 Java 17 编译版 caciocavallo17（Java 17/21 用）不依赖这些 opens，
        // 其 CTCGraphicsEnvironment 通过 --add-exports（上方已添加）即可访问所需内部 API。

        // cpw.mods.bootstraplauncher 模块导出：所有 Java 版本均添加（参照 catsruledogs/Amethyst-iOS-25）。
        // 之前仅对 Java 17/21 添加、Java 25 跳过，导致 26.2 + Java 25 启动时类加载混乱，
        // 最终在 get_method_id 阶段 SIGSEGV。catsruledogs 对所有版本统一添加此导出且能正常启动 26.2。
        // TODO: workaround, will be removed once the startup part works without PLaunchApp
        PUSH_MARGV_LITERAL("--add-exports=cpw.mods.bootstraplauncher/cpw.mods.bootstraplauncher=ALL-UNNAMED");
    }

    // Add Caciocavallo bootclasspath
    // 关键修复（26.2 启动崩溃）：caciocavallo 二元切换（对齐 Ynnyny 仓库）
    //
    // 之前 workspace 误判"纯 Java 17 编译版会在 Java 25 上 get_method_id SIGSEGV"，
    // 引入了 caciocavallo25（catsruledogs Java 24 class jar）三路切换。
    // 但 Ynnyny 仓库用纯 Java 17 编译版 caciocavallo17 启动 26.2 完全正常，
    // 证明该诊断是错误的。catsruledogs jar 的 Java 24 class 反而可能是真正的崩溃源。
    //
    // 现对齐 Ynnyny：二元切换
    //   - Java 8     → libs_caciocavallo（1.10-SNAPSHOT，bootclasspath/p）
    //   - Java 17/21/25 → libs_caciocavallo17（1.18-SNAPSHOT 纯 Java 17 编译，bootclasspath/a）
    const char *cacio_bootclasspath_mode;
    NSString *cacio_libs_path;
    if (isJava8) {
        // Java 8: 1.10-SNAPSHOT，bootclasspath/p（前置，覆盖 java.awt 实现）
        cacio_bootclasspath_mode = "p";
        cacio_libs_path = [NSString stringWithFormat:@"%@/libs_caciocavallo", NSBundle.mainBundle.bundlePath];
    } else {
        // Java 17/21/25: 1.18-SNAPSHOT 纯 Java 17 编译（class version 61），bootclasspath/a
        cacio_bootclasspath_mode = "a";
        cacio_libs_path = [NSString stringWithFormat:@"%@/libs_caciocavallo17", NSBundle.mainBundle.bundlePath];
    }
    NSLog(@"[JavaLauncher] Caciocavallo: isJava8=%d libs=%@ mode=/%s",
          isJava8, cacio_libs_path.lastPathComponent, cacio_bootclasspath_mode);

    NSString *cacio_classpath = [NSString stringWithFormat:@"-Xbootclasspath/%s", cacio_bootclasspath_mode];
    NSArray *files = [fm contentsOfDirectoryAtPath:cacio_libs_path error:nil];
    for(NSString *file in files) {
        // 所有 cacio jar 均放入 -Xbootclasspath/a（或 /p for Java 8）。
        // 参照 catsruledogs/Amethyst-iOS-25：不使用 --patch-module，不使用 stub-surface-manager.jar。
        // 之前用 --patch-module 或 stub jar 注入 sun.java2d.SurfaceManagerFactory，
        // 会破坏 java.desktop 模块封装，导致 get_method_id SIGSEGV。
        if ([file hasSuffix:@".jar"]) {
            cacio_classpath = [NSString stringWithFormat:@"%@:%@/%@", cacio_classpath, cacio_libs_path, file];
        }
    }
    PUSH_MARGV_FORMAT(@"%@", cacio_classpath);

    // stub-surface-manager.jar 已删除（见上方注释）。不再使用 --patch-module。
    // CTCPreloadClassLoader.<clinit> 抛出的 ClassNotFoundException 被吞掉，不影响启动。

    // ★ Task286（PocketJ 对标移植）：iOS 27 拒绝 HotSpot 默认 1GiB
    //   compressed class space 预留——即使持有 extended-virtual-addressing
    //   entitlement 也可能在 Metaspace 初始化期失败（上游 PocketJ
    //   JavaLauncher.m 同款 workaround：majorVersion >= 27 无条件降级）。
    //   代价：klass 指针 64 位、Metaspace 略增，换 iOS 27 上 Java 17+ 的
    //   确定性可启动。
    BOOL ame286_ios27Plus = NSProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27;
    if (!getEntitlementValue(@"com.apple.developer.kernel.extended-virtual-addressing") || ame286_ios27Plus) {
        // In jailed environment, where extended virtual addressing entitlement isn't
        // present (for free dev account), allocating compressed space fails.
        // FIXME: does extended VA allow allocating compressed class space?
        PUSH_MARGV_LITERAL("-XX:-UseCompressedClassPointers");
    }

    if ([launchTarget isKindOfClass:NSDictionary.class]) {
        for (NSString *arg in launchTarget[@"arguments"][@"jvm_processed"]) {
            // arg 来自 launchTarget[@"arguments"][@"jvm_processed"] 数组，是 strong 引用；
            // 但 launchTarget 可能在循环结束后被释放，为防止悬垂，通过 PUSH_MARGV_FORMAT 持久化
            PUSH_MARGV_FORMAT(@"%@", arg);
        }
    }

    init_loadCustomJvmFlags(&margc, (const char **)margv);
    NSLog(@"[Init] Found JLI lib");

    // LWJGL 双版本：按 MC 版本选择 3.3.3 或 3.4.1（对齐 Ynnyny 仓库）
    //
    // 之前 workspace 用单一合并 lwjgl.jar；现按 LWJGL 版本拆分为
    //   app/libs/lwjgl-333/lwjgl.jar 与 app/libs/lwjgl-341/lwjgl.jar，
    // 由 ResolveLwjglVersion 在运行时选择其一。
    //
    // 两个 jar 在 JavaApp/Makefile 中均已合并定制版 root lwjgl.jar（含 iOS 专用
    // LWJGL 补丁 + LWJGL2 兼容类 org/lwjgl/opengl/Display 等），因此老版本 MC
    // （Java 8 / 1.12.2 及以下）不会因为换成 3.4.1 而失去 LWJGL2 API。
    //
    // MC 26.3 起窗口与输入从 GLFW 迁到 SDL3，必须使用 3.4.1 —— 它带真正的
    // lwjgl-sdl.jar（加载真实 libSDL3），是 SDL3 输入注入的前提。
    // MC 版本：优先用 launchTarget[@"id"]（实际启动的版本字典），
    // 其次回落到当前 profile 的 lastVersionId。
    // 注意 lastVersionId 可能是 "latest-release" 这类别名，直接拿来判断
    // 主版本号会失败，所以 NSDictionary 分支优先用 id。
    NSString *mcVersionId = nil;
    if ([launchTarget isKindOfClass:NSDictionary.class]) {
        mcVersionId = [launchTarget[@"id"] description];
    } else if ([launchTarget isKindOfClass:NSString.class]) {
        mcVersionId = (NSString *)launchTarget;
    }
    if (mcVersionId.length == 0) {
        mcVersionId = [PLProfiles.current.selectedProfile[@"lastVersionId"] description];
    }
    NSString *lwjglVersion = ResolveLwjglVersion(
        [PLProfiles resolveKeyForCurrentProfile:@"lwjglVersion"], mcVersionId);
    NSLog(@"[JavaLauncher] Using LWJGL %@ (mcVersion=%@)", lwjglVersion, mcVersionId);
    PUSH_MARGV_FORMAT(@"-Dpojav.lwjgl.version=%@", lwjglVersion);

    NSString *lwjglDir = [NSString stringWithFormat:@"%@/lwjgl-%@", librariesPath, lwjglVersion];
    NSLog(@"[JavaLauncher] Using LWJGL jar at %@/lwjgl.jar", lwjglDir);

    // 校验目标 LWJGL 目录是否存在，避免静默崩溃。
    // 注意：lwjgl-<ver>/ 是目录，不能用带 "/*" 的 classpath 条目做存在性判断。
    BOOL lwjglDirIsDir = NO;
    if (![fm fileExistsAtPath:lwjglDir isDirectory:&lwjglDirIsDir] || !lwjglDirIsDir) {
        UIKit_returnToSplitView();
        showDialog(localize(@"Error", nil), [NSString stringWithFormat:@"LWJGL jar missing: lwjgl-%@/lwjgl.jar", lwjglVersion]);
        return 1;
    }
    NSString *lwjglJar = [NSString stringWithFormat:@"%@/*", lwjglDir];

    // ---- Task 154：Forge split-package 隔离 v2（BootstrapLauncher ignoreList）----
    // 沿革：4894876 构建的 ResolutionException（"Module minecraft contains
    // package com.mojang.blaze3d.platform, module launcher exports ..."）由
    // launcher.jar 的 com/mojang/** 影子类（26.x 必需）+ BootstrapLauncher 把
    // classpath 上每个 jar 模块化引爆。Task153 曾把启动器侧 jar 整体移入
    // -Xbootclasspath/a —— split 消失，但 7c32bc3 装机日志（3b35b26 构建）
    // 实锤新崩：launcher.jar 里的 MinecraftAccount.<clinit> System.loadLibrary
    // ("AmethystAccountJNI") 改由 boot 加载器执行，其库搜索只覆盖
    // sun.boot.library.path（JDK lib 目录）→ "no AmethystAccountJNI in
    // system library path" 闪退（boot 加载器不搜 java.library.path）。
    // v2 正解（BootstrapLauncher 1.1.2 源码实证）：-DignoreList 按文件名
    // 前缀逗号分隔匹配，命中的 jar 不进 MC-BOOTSTRAP 模块层、留在传统
    // classpath 由父加载器解析。launcher.jar 进 ignoreList 后：无 "launcher"
    // 自动模块（split 根除）、类加载回到系统加载器（loadLibrary 搜
    // java.library.path=Frameworks，AmethystAccountJNI 复活）、com.mojang
    // 影子类经 ModuleClassLoader 的父委托链照常可达（与 Task153 同语义，
    // 但加载器正确）。注意：JSON 自带 -DignoreList 时必须【并入】而非
    // 覆盖（否则把 Forge 自己忽略的 jar 重新模块化）——下方原地改写。
    BOOL isForgeLaunch = NO;
    if (!launchJar && [launchTarget isKindOfClass:NSDictionary.class]) {
        NSString *ame153_mainClass = launchTarget[@"mainClass"];
        // 1.17+ Forge 与 1.20.1 NeoForge 的 mainClass 均为 BootstrapLauncher
        isForgeLaunch = ame153_mainClass.length > 0 &&
                        [ame153_mainClass containsString:@"cpw.mods.bootstraplauncher"];
    }

    // Task 154：注入 ignoreList（-D 同名后者生效——jvm_processed 在上方已
    // 推送，我们的条目排在其后必然胜出；JSON 自带时【并入】其值而非覆盖，
    // 防止把 Forge 自己忽略的 jar 重新模块化）。
    if (isForgeLaunch && [launchTarget isKindOfClass:NSDictionary.class]) {
        NSArray *ame154_jvmArgs = launchTarget[@"arguments"][@"jvm_processed"];
        NSString *ame154_ignore = @"asm,securejarhandler";   // BootstrapLauncher 1.1.2 默认值
        if ([ame154_jvmArgs isKindOfClass:NSArray.class]) {
            for (NSString *ame154_arg in ame154_jvmArgs) {
                if ([ame154_arg isKindOfClass:NSString.class] &&
                    [ame154_arg hasPrefix:@"-DignoreList="]) {
                    ame154_ignore = [ame154_arg substringFromIndex:13];
                    break;
                }
            }
        }
        if (![ame154_ignore containsString:@"launcher.jar"]) {
            ame154_ignore = [ame154_ignore stringByAppendingString:@",launcher.jar"];
        }
        PUSH_MARGV_FORMAT(@"-DignoreList=%@", ame154_ignore);
        NSLog(@"[JavaLauncher] Task154 Forge ignoreList shield: '%@' (launcher.jar stays on -cp -- system classloader keeps loadLibrary/search paths intact -- and is excluded from the BootstrapLauncher module layer; split package rooted without bootclasspath side effects)",
              ame154_ignore);
    }

    NSMutableString *classpathBuilder = [NSMutableString string];
    NSArray *libFiles = [fm contentsOfDirectoryAtPath:librariesPath error:nil];
    for (NSString *libFile in libFiles) {
        // 只收集 libs 下的 jar。lwjgl-333/ 与 lwjgl-341/ 是目录，不以 .jar 结尾，
        // 不会被误收；版本化 LWJGL 由下方的 lwjglJar 单独追加。
        // Task 154：启动器侧 jar 回归普通 -cp（Task153 的 bootclasspath 迁移
        // 撤销——boot 加载器劫持 System.loadLibrary 搜索路径，7c32bc3 的
        // AmethystAccountJNI 闪退即此）。launcher.jar 与 minecraft 的 split
        // package 由上方 ignoreList 注入根除。
        if (![libFile hasSuffix:@".jar"]) continue;
        // ★ Task341：metallum_agent.jar 禁入 -cp（ame341-agent-cp-exclusion）——
        //   ★Task466 起条件化（ame466-agent-cp-conditional）：仅 agent 未挂载
        //   （旧会话，-javaagent 已 skip）时才禁入 -cp；26 会话保留在场。
        //   Task341 原病历（装机 0d4a588 latestlog 实弹，用户 1.20.1 报障“无法
        //   启动/安装完成闪退”）：Fabric 首启 remap（GameProviderHelper.deobfuscate
        //   → tiny-remapper readClassPathAsync）把 -cp 全量喂给继承索引扫描，
        //   libs/ 目录全量收集把 metallum_agent.jar 也带上了；agent 类集
        //   classes262/*（MTLWinding 等）是 Java 25 class（major 69），
        //   1.20.1 fabric-loader 0.14.23 内嵌旧版 ASM ClassReader 直接
        //   IllegalArgumentException: Unsupported class file major version 69
        //   → 未捕获 → JVM exit(1)。Task201 的 -javaagent 门禁（MC major
        //   >= 26 才启用）只管 agent 参数，管不住本循环的 -cp 目录扫描。
        //   Task341 原修法把两会话一律禁入，其注释自证前提有误：“-javaagent
        //   的 jar 会被 JVM 自动追加到系统 classpath，26 会话
        //   metallum_agent.jar 仍在 classpath”——对系统类加载器成立（premain
        //   能跑、agent 自身代码可用），但 fabric-loader 0.20.x 的 Knot
        //   暴露白名单取自 java.class.path（-cp 实参），-javaagent 的自动
        //   追加只进系统类加载器 ucp、不更新 java.class.path → agent 类对
        //   Knot 永不暴露。装机实证（Task465 构建 0a3151f latestlog）：JIT
        //   链修复后 JVM 首次真达 MC 初始化，织入后的 MouseHandler.
        //   resyncMousePosition 引用 com.metallum.agent.MetallumAgent →
        //   KnotClassDelegate "can't load class ... as it hasn't been exposed
        //   to the game" → NoClassDefFoundError → Description: Initializing
        //   game 崩溃；同机一代（无 Task341 排除，agent jar 恒在 -cp）正常。
        //   Task341→Task465 间 v2 无会话能进 JVM（四层拦截链），潜伏至今。
        //   26 会话恢复在场的安全性：fabric-loader 0.20.x 新版 ASM 支持
        //   major 69（Task341 自己注明），remap 继承索引扫描无雷；旧会话
        //   排除原样保留（ame341-agent-cp-exclusion 根修零回归）。
        if (!ame466_metallumAgentMounted && [libFile isEqualToString:@"metallum_agent.jar"]) continue;
        [classpathBuilder appendFormat:@"%@/%@:", librariesPath, libFile];
    }
    [classpathBuilder appendString:lwjglJar];
    // ★Task429（§11.2 刀口②）：插件附加 classpath 拼接（表尾追加——既有
    //   条目次序零漂移；聚合侧已做防逃逸+存在性校验，权限闸 java.inject
    //   fail-closed）。插件 jar 与 metallum_agent.jar 同理不经 libs/ 目录
    //   收集（上方循环零触碰），直接以登记绝对路径追加。
    {
        NSArray *ame429_cpEntries = ame429_javaInjectSnapshot()[@"classpathEntries"];
        for (NSString *ame429_cp in ame429_cpEntries) {
            if (![ame429_cp isKindOfClass:[NSString class]]) continue;
            [classpathBuilder appendFormat:@"%@:", ame429_cp];
            NSLog(@"[Ame429] knife② plugin classpath entry appended: %@", ame429_cp);
        }
    }
    NSString *classpath = classpathBuilder;
    if (launchJar) {
        // JAR 放在 classpath 最前面，避免 bundle libs 中的同名类（gson/guava/kotlin-stdlib 等）
        // 优先加载，导致 installer 自带依赖被遮蔽引发 NoSuchMethodError/LinkageError
        // 标准 `java -jar` 语义下 JAR 本应是唯一 classpath，此处保留 bundle libs 仅因 PojavLauncher
        // 与 UIKit bridge 类需要加载，但 installer 自身依赖应优先
        classpath = [NSString stringWithFormat:@"%@:%@", launchTarget, classpath];
    }
    PUSH_MARGV_LITERAL("-cp");
    PUSH_MARGV_FORMAT(@"%@", classpath);
    PUSH_MARGV_LITERAL("net.kdt.pojavlaunch.PojavLauncher");

    if (launchJar) {
        PUSH_MARGV_LITERAL("-jar");
    } else {
        PUSH_MARGV_FORMAT(@"%@", accountId);
    }

    if ([launchTarget isKindOfClass:NSDictionary.class]) {
        PUSH_MARGV_FORMAT(@"%@", launchTarget[@"id"]);
        // 传递服务器地址给 PojavLauncher（FCL 风格）：
        // 留空传 @"", Java 端据此判断不追加任何参数；非空则由 Java 端按 MC 版本
        // 解析为 --server/--port 或 --quickPlayMultiplayer
        NSString *serverIp = [PLProfiles.current serverIpForCurrentProfile] ?: @"";
        PUSH_MARGV_FORMAT(@"%@", serverIp);
    } else {
        PUSH_MARGV_FORMAT(@"%@", launchTarget);
    }
    //PUSH_MARGV_LITERAL("ghidra.GhidraRun");

    pJLI_Launch = (JLI_Launch_func *)dlsym(libjli, "JLI_Launch");

    if (NULL == pJLI_Launch) {
        NSLog(@"[Init] JLI_Launch = NULL");
        return -2;
    }

    // Task97：JLI_Launch 前对齐进程 CWD 到游戏目录（桌面启动器等价行为；详见
    // ame97_alignProcessCwdToGameDir 注释：2f90d13 两 mod 崩溃同源于
    // java.io[进程 CWD] 与 java.nio[user.dir] 的相对路径解析分裂）。
    ame97_alignProcessCwdToGameDir(gameDir);

    // Task99（修复 A）：JLI_Launch 前注册 AppKit 菜单桩。必须在 MC
    // Window.<init>（其内 MacosUtil 经 jna-objc 找 NSApplication）之前——
    // JVM 启动早期装好即可；幂等。iOS 无 AppKit，不装则 26.3 正式版
    // "Initializing game" 必崩（b919e0f 实锤）。
    ame99_installAppKitMenuStubs();
    // Task229: 1.20.1 loadIcon 路径的 NSImage/NSData 桩同批安装（详见 Task229 注释块）。
    ame229_installIconPathStubs();

    // ★ Task306：SIGKILL 级闪退感知——会话 marker 立桩（先感知残留：
    //   上次会话未走退出钩子即消失 = SIGKILL 级死亡，现场铸待读报告，
    //   下次冷启动 SceneDelegate 补弹链呈现；本次会话若同样被强杀，
    //   marker 残留即下次感知依据）。
    ame306_beginGameSessionMarker(NULL);

    // ★Task428（3.3）：selfexit 会话立桩（与 ame306 同点、同一生命周期语义）。
    //   判定侧消费时机在本次启动的 preLaunchCheck（PLGameIntegrityService），
    //   早于此处立桩，不会误读本次 marker。版本标签取 launchTarget id。
    {
        NSString *ame428_tag = [launchTarget isKindOfClass:[NSDictionary class]]
            ? [launchTarget[@"id"] description] : [launchTarget description];
        ame428_armSelfExitMarker(ame428_tag);
    }

    NSLog(@"[Init] Calling JLI_Launch");

    // Cr4shed known issue: exit after crash dump,
    // reset signal handler so that JVM can catch them
    signal(SIGSEGV, SIG_DFL);
    signal(SIGPIPE, SIG_DFL);
    signal(SIGBUS, SIG_DFL);
    signal(SIGILL, SIG_DFL);
    signal(SIGFPE, SIG_DFL);

    // Free split VC
    tmpRootVC = nil;

    // 标记进程内 JVM 已创建（此后任何 JLI_Launch 都会崩溃，需重启 app）
    gJvmUsedInProcess = YES;

    // ★ Task251（反馈 2 四修）：游戏会话专属——arm 退出挂死双保险（标记
    //   轮询看门狗 + libjvm exit 二次 rebind 线程）。必须在 pJLI_Launch 前：
    //   本调用会阻塞到 JVM 终结，之后无人能 arm。headless 安装器路径
    //   （launchHeadlessJVM）不经过此处，Task144 抑制语义零回归。
    ame251_armShutdownForceExitWatchdog();

    // ★Task428（3.3）：接住 JLI_Launch 的归还值——JVM 有序返回（Java main
    //   走完、shutdown hooks 已跑）时清除 selfexit marker；异常路径
    //   （SIGKILL/JVM fatal）不走到这里，marker 残留即“上次异常退出”信号。
    int ame428_jliRc = pJLI_Launch(++margc, margv,
                   0, NULL, // sizeof(const_jargs) / sizeof(char *), const_jargs,
                   0, NULL, // sizeof(const_appclasspath) / sizeof(char *), const_appclasspath,
                   // These values are ignored in Java 17, so keep it anyways
                   "1.8.0-internal",
                   "1.8",

                   "java", "openjdk",
                   /* (const_jargs != NULL) ? JNI_TRUE : */ JNI_FALSE,
                   JNI_TRUE, JNI_FALSE, JNI_TRUE);
    ame428_clearSelfExitMarkerOnOrderlyJvmExit();
    return ame428_jliRc;
}

// ============================================================================
// Headless JVM（Forge/NeoForge 直装 processors 执行）
// ============================================================================
// 参照 launchJVM 的环境初始化与 JIT 前置，但 JVM 参数最小化：
// - 无 caciocavallo / LWJGL / 渲染相关参数
// - -Djava.awt.headless=true（processor 不需要图形环境）
// - -cp 仅含 bundle libs（launcher.jar 内含 ForgeProcessorRunner，gson 等依赖也在其中）
//
// iOS 禁止 fork/exec，无法像 ZL2 那样为每个 processor spawn 子 JVM，
// 但官方 Forge/NeoForge installer 本身就是在单个 JVM 内以 IsolatedClassLoader
// 逐个执行 processor 的（ForgeProcessorRunner 复刻该行为）。
//
// 注意：调用后进程内 JVM 已创建，游戏启动必须重启 app（见 gJvmUsedInProcess）。
int launchHeadlessJVM(NSString *mainClass, NSArray<NSString *> *args, int minJavaVersion) {
    NSLog(@"[JavaLauncher] Beginning headless JVM launch: %@ (minJava=%d)", mainClass, minJavaVersion);

    if (!mainClass.length) {
        NSLog(@"[JavaLauncher] launchHeadlessJVM: mainClass is empty");
        return -6;
    }

    // 进程内 JVM 只能创建一次
    if (gJvmUsedInProcess) {
        NSLog(@"[JavaLauncher] launchHeadlessJVM: JVM already created in this process, restart required");
        return -5;
    }

    // Task 139：JIT 前置检查升级为【自动申请 + 等待】。
    //
    // 病历：旧实现只在 JIT 未开启时报错弹窗让用户手动去开（"安装 Forge 时
    // 要求开启 JIT"的用户抱怨）；而且 iOS>26 的 TXM 设备上即使 CS_DEBUGGED
    // 已置位，JIT26 调试器通常早已离场，直接跑 processor 会在
    // JIT26CreateRegionLegacy 的 brk #0x69 上必崩（RightPanel 启动按钮的
    // 再附逻辑就是为这个写的，headless 路径漏了同款处理）。
    //
    // 现在与游戏启动链同构：
    //   (1) JIT 未开启 → 按 debug.jit_enabler 偏好自动跳转申请
    //       （TrollStore/SideStore/StosDebug/JITStreamer/StikDebug/auto 按
    //       版本判定；manual 保持旧行为报错），弹等待框轮询 isJITEnabled，
    //       开启后继续；debug_skip_wait_jit 尊重旧语义直接放行。
    //   (2) JIT 已开启 + TXM 设备 + 无活跃 JIT26 调试器 → stikjit:// 带
    //       script-data 再附（jit26_script_disable 关闭时不带脚本），
    //       轮询 JIT26IsLikelyDebuggerKeepAttached。
    if (!isJITEnabled(NO)) {
        if (getPrefBool(@"debug.debug_skip_wait_jit")) {
            NSLog(@"[JavaLauncher] launchHeadlessJVM: debug_skip_wait_jit set, proceeding without JIT");
        } else {
            NSLog(@"[JavaLauncher] launchHeadlessJVM: Task139 JIT not enabled -- auto-requesting via configured enabler");
            dispatch_sync(dispatch_get_main_queue(), ^{
                NSString *ame139_enabler = getPrefObject(@"debug.jit_enabler");
                if (![ame139_enabler isKindOfClass:NSString.class] || ame139_enabler.length == 0) {
                    ame139_enabler = @"auto";
                }
                BOOL ame139_noScript = getPrefBool(@"debug.jit26_script_disable");
                // ★ Task322：深链 bundle-id 单一口径（LC guest → 宿主 id，非 LC 零变化）
                NSString *ame139_bundleId = ame322_stikjitBundleId();
                // Task294：与 RightPanel Task134 同口径——builtin 显式选项 +
                // auto 非巨魔环境内置轨可用时优先；显式 builtin 失败不擅自跳
                // 第三方工具（仅报错），auto 失败降级 stikjit:// 深链继续等。
                BOOL ame294_isTrollStore = getEntitlementValue(@"jb.pmap_cs.custom_trust") && isTrollStoreInstall();
                BOOL ame294_builtinAvail = [StikDebugViewController ame294_builtinTrackAvailable];
                BOOL ame294_useBuiltin = NO;
                if ([ame139_enabler isEqualToString:@"builtin"]) {
                    // ★ Task322：LC guest 下显式 builtin 同样降级深链（Task302
                    //   结构性全死，显式留守 = 门禁弹窗 + 120s 空等，游戏起不来）
                    ame294_useBuiltin = !ame302_isLiveContainerGuest();
                    if (!ame294_useBuiltin) {
                        NSLog(@"[JIT] [Headless] Task322: explicit builtin under LC guest structurally dead -- degrading to deep link");
                    }
                } else if ([ame139_enabler isEqualToString:@"auto"] && !ame294_isTrollStore) {
                    ame294_useBuiltin = ame294_builtinAvail;
                }
                NSLog(@"[JIT] [Headless] Task139 enabler=%@ noScript=%d builtin=%d (avail=%d ts=%d)",
                      ame139_enabler, ame139_noScript, ame294_useBuiltin, ame294_builtinAvail, ame294_isTrollStore);
                NSURL *ame139_url = nil;
                if (ame294_useBuiltin) {
                    // Task294：内置轨（PocketJ +enableEmbeddedJIT 同构）。等待环
                    // 不变——内置轨成功后 isJITEnabled 轮询即继续主流程。
                    [StikDebugViewController ame294_enableBuiltinJITWithCompletion:^(BOOL success, NSString *message) {
                        if (success || isJITEnabled(YES)) {
                            NSLog(@"[JIT] [Headless] Task294 builtin track OK");
                            return;
                        }
                        NSLog(@"[JIT] [Headless] Task294 builtin track failed: %@", message);
                        NSString *detail = message.length ? message : localize(@"ame293.jit.builtin_fail_title", nil);
                        if ([detail localizedCaseInsensitiveContainsString:@"Timed out connecting"] ||
                            [detail localizedCaseInsensitiveContainsString:@"not ready for JIT"]) {
                            detail = [detail stringByAppendingFormat:@"\n\n%@", localize(@"ame294.jit.localdevvpn_hint", nil)];
                        }
                        if ([ame139_enabler isEqualToString:@"builtin"]) {
                            // 显式 builtin：报错不跳第三方（等环可取消/超时）
                            showDialog(localize(@"ame293.jit.builtin_fail_title", nil), detail);
                        } else if (@available(iOS 17.4, *)) {
                            // auto：降级 stikjit:// 深链，等待环继续轮询
                            NSString *sd = @"";
                            if (!ame139_noScript) {
                                NSData *s = [NSData dataWithContentsOfFile:
                                    [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"UniversalJIT26.js"]];
                                if (s) sd = [@"&script-data=" stringByAppendingString:[s base64EncodedStringWithOptions:0]];
                            }
                            [UIApplication.sharedApplication openURL:[NSURL URLWithString:
                                [NSString stringWithFormat:@"stikjit://enable-jit?bundle-id=%@&pid=%d%@", ame139_bundleId, getpid(), sd]]
                                options:@{} completionHandler:nil];
                        }
                    }];
                } else if ([ame139_enabler isEqualToString:@"trollstore"]) {
                    ame139_url = [NSURL URLWithString:[NSString stringWithFormat:
                        @"apple-magnifier://enable-jit?bundle-id=%@", ame139_bundleId]];
                } else if ([ame139_enabler isEqualToString:@"sidestore"]) {
                    ame139_url = [NSURL URLWithString:[NSString stringWithFormat:
                        @"sidestore://enable-jit?bundle-id=%@", ame139_bundleId]];
                } else if ([ame139_enabler isEqualToString:@"stosdebug"]) {
                    NSString *ame139_appName = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleDisplayName"] ?: @"Amethyst";
                    NSMutableString *ame139_u = [NSMutableString stringWithFormat:
                        @"stosdebug://enableJIT?bundleId=%@&appName=%@", ame139_bundleId, ame139_appName];
                    if (!ame139_noScript) {
                        NSData *ame139_script = [NSData dataWithContentsOfFile:
                            [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"UniversalJIT26.js"]];
                        if (ame139_script) {
                            [ame139_u appendFormat:@"&script=%@", [ame139_script base64EncodedStringWithOptions:0]];
                        }
                    }
                    ame139_url = [NSURL URLWithString:ame139_u];
                } else if ([ame139_enabler isEqualToString:@"jitstreamer"]) {
                    ame139_url = [NSURL URLWithString:[NSString stringWithFormat:
                        @"http://[fd00::]:9172/launch_app/%@", ame139_bundleId]];
                } else if ([ame139_enabler isEqualToString:@"manual"]) {
                    // 手动模式：不跳转（维持旧语义），仅弹窗告知
                } else if (@available(iOS 17.4, *)) {
                    // auto / stikjit 共用 stikjit://
                    NSString *ame139_scriptData = @"";
                    if (!ame139_noScript) {
                        NSData *ame139_script = [NSData dataWithContentsOfFile:
                            [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"UniversalJIT26.js"]];
                        if (ame139_script) {
                            ame139_scriptData = [@"&script-data=" stringByAppendingString:[ame139_script base64EncodedStringWithOptions:0]];
                        }
                    }
                    ame139_url = [NSURL URLWithString:[NSString stringWithFormat:
                        @"stikjit://enable-jit?bundle-id=%@&pid=%d%@", ame139_bundleId, getpid(), ame139_scriptData]];
                } else {
                    ame139_url = [NSURL URLWithString:[NSString stringWithFormat:
                        @"sidestore://sidejit-enable?pid=%d", getpid()]];
                }
                if (ame139_url) {
                    [UIApplication.sharedApplication openURL:ame139_url options:@{} completionHandler:nil];
                }
                showDialog(localize(@"i18n_str_437", nil), localize(@"i18n_str_439", nil));
            });
            // 后台轮询等待 JIT 生效（与 RightPanel 同款节奏；manual 模式下
            // 用户手动附加后同样能继续）
            // ★ Task275（P2-a3）：无界裸循环改有界等待（Task169/267 修的另外三处，
            //   此处漏网）——stikjit 未驻留时 Forge/NeoForge 安装线程永久空转，
            //   "正在开启 JIT"弹窗永远挂着且 cancel 点了也退不出。120s 超时
            //   走下方既有失败口径（优雅 -1 返回）。
            if (!ame169_waitForJITCondition(^{ return isJITEnabled(NO); }, 120.0, @"Headless-JIT")) {
                NSLog(@"[JavaLauncher] launchHeadlessJVM: Task275 JIT wait timed out (120s) -- failing gracefully");
                return -1;
            }
            NSLog(@"[JavaLauncher] launchHeadlessJVM: Task139 JIT became enabled, continuing");
        }
    }

    init_loadDefaultEnv();
    init_loadCustomEnv();

    DeviceGetJITFlags(YES);
    BOOL requiresTXMWorkaround = DeviceHasJITFlags(JIT_FLAG_FORCE_MIRRORED | JIT_FLAG_HAS_TXM);
    BOOL jit26AlwaysAttached = getPrefBool(@"debug.debug_always_attached_jit");
    // Same fix as launchJVM: force the debugger to stay attached on TXM
    // devices so the dyld bypass's brk #0xf00d is serviced (must happen
    // before JIT26SetDetachAfterFirstBr).
    if (requiresTXMWorkaround && !jit26AlwaysAttached) {
        NSLog(@"[DyldLVBypass] TXM debug JIT mapping active — keeping debugger attached for dyld bypass");
        jit26AlwaysAttached = YES;
    }
    // Task 139：TXM 再附（与 RightPanel 启动链同构）。CS_DEBUGGED 只证明
    // JIT 曾为本进程开启过；iOS>26 上 JIT26 调试器通常早已离场，下方
    // JIT26CreateRegionLegacySafe 的 brk #0x69 无人应答 = 必然优雅失败。
    // 在那之前：无活跃调试器且脚本未禁用时，先 stikjit:// 带 script-data
    // 再附并等待（用户诉求：">26 系统不管有没有开启都自动申请 JIT"）。
    if (requiresTXMWorkaround &&
        !JIT26IsLikelyDebuggerKeepAttached() &&
        // Task294：本会话内置轨祝福完成（祝福完即脱）不再附——headless 与
        // RightPanel 同口径，不把用户拖回外部 StikDebug。
        ![StikDebugViewController ame294_scriptCompletedThisSession] &&
        !getPrefBool(@"debug.jit26_script_disable")) {
        NSLog(@"[JIT] [Headless] Task139: CS_DEBUGGED set but no live JIT26 debugger (ppid=%d) — re-attaching script via stikjit://",
              getppid());
        dispatch_sync(dispatch_get_main_queue(), ^{
            NSString *ame139_scriptData = @"";
            NSData *ame139_script = [NSData dataWithContentsOfFile:
                [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"UniversalJIT26.js"]];
            if (ame139_script) {
                ame139_scriptData = [@"&script-data=" stringByAppendingString:[ame139_script base64EncodedStringWithOptions:0]];
            }
            [UIApplication.sharedApplication openURL:[NSURL URLWithString:
                [NSString stringWithFormat:@"stikjit://enable-jit?bundle-id=%@&pid=%d%@",
                    ame322_stikjitBundleId(), getpid(), ame139_scriptData]] // Task322 口径
                options:@{} completionHandler:nil];
            showDialog(localize(@"i18n_str_437", nil), localize(@"i18n_str_439", nil));
        });
        // ★ Task275（P2-a3）：同上，有界等待替代无界裸循环。
        if (!ame169_waitForJITCondition(^{ return JIT26IsLikelyDebuggerKeepAttached(); }, 120.0, @"Headless-JIT26")) {
            NSLog(@"[JavaLauncher] launchHeadlessJVM: Task275 JIT26 attach wait timed out (120s) -- failing gracefully");
            return -1;
        }
        NSLog(@"[JIT] [Headless] Task139: JIT26 debugger re-attached, continuing");
    }
    if (requiresTXMWorkaround) {
        static void *result;
        // Task91：同 launchJVM，SIGTRAP 安全网——无应答时优雅报错而非闪退
        // ★ Task301：同 launchJVM 换有界看门狗（死调试器端口下 brk 永久
        // mach_msg 阻塞，SIGTRAP 安全网收不到；超时自动跑内置轨后收尾）。
        if (!result) result = ame301_createRegionWithWatchdog();
        if (!result) {
            NSLog(@"[JIT26] [Headless] JIT26CreateRegionLegacy returned NULL — JIT26 debugger not servicing brk; aborting gracefully");
            showDialog(localize(@"Error", nil), localize(@"i18n_str_jit26_not_ready", nil));
            return -1;
        }
        if ((uint32_t)result != 0x690000E0) {
            munmap(result, getpagesize());
            NSString *inBundleScriptPath = [NSBundle.mainBundle pathForResource:@"UniversalJIT26" ofType:@"js"];            NSString *lcAppInfoPath = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"LCAppInfo.plist"];
            NSMutableDictionary *lcAppInfo = [NSMutableDictionary dictionaryWithContentsOfFile:lcAppInfoPath];
            if (lcAppInfo) {
                lcAppInfo[@"jitLaunchScriptJs"] = [[NSData dataWithContentsOfFile:inBundleScriptPath] base64EncodedStringWithOptions:0];
                if ([lcAppInfo writeToFile:lcAppInfoPath atomically:YES]) {
                    showDialog(localize(@"Error", nil), localize(@"ame267.jit.legacy_lc", @"Prisma was launched with a legacy JIT script. It has been updated to the Universal script automatically, please restart LiveContainer to continue."));
                    return -1;
                }
            }
            [NSFileManager.defaultManager copyItemAtPath:inBundleScriptPath toPath:[NSString stringWithFormat:@"%s/UniversalJIT26.js", getenv("POJAV_HOME")] error:nil];
            showDialog(localize(@"Error", nil), localize(@"ame267.jit.legacy_stik", @"Support for legacy JIT scripts has been removed, please switch to the Universal JIT script. Current StikDebug builds auto-assign the script by app name (older sideloaded builds bundled the same script as Amethyst-MeloNX.js), so updating StikDebug is the easiest fix. To assign manually: long-press on the launcher app when enabling JIT in StikDebug, tap \"Assign Script\", then pick UniversalJIT26.js from the launcher's Documents directory (exported automatically at every startup)."));
            return -1;
        }
        // 关键修复（N5）：同 launchJVM，防止 nil 脚本崩溃
        NSError *headlessScriptError = nil;
        NSString *extensionScript = [NSString stringWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"UniversalJIT26Extension" ofType:@"js"] encoding:NSUTF8StringEncoding error:&headlessScriptError];
        if (extensionScript) {
            JIT26SendJITScript(extensionScript);
            JIT26SetDetachAfterFirstBr(!jit26AlwaysAttached);
        } else {
            NSLog(@"[JavaLauncher] ERROR: Failed to load UniversalJIT26Extension.js (headless): %@", headlessScriptError.localizedDescription);
        }
        task_set_exception_ports(mach_task_self(), EXC_MASK_BAD_ACCESS, 0, EXCEPTION_DEFAULT, MACHINE_THREAD_STATE);
    }

    if (jit26AlwaysAttached) {
        task_set_exception_ports(mach_task_self(), EXC_MASK_ALL & ~EXC_MASK_BREAKPOINT, 0,
            EXCEPTION_DEFAULT, THREAD_STATE_NONE);
    }
    // Always activate Library Validation bypass (see launchJVM for rationale).
    init_bypassDyldLibValidation();

    // JRE 选择：按 minJavaVersion 推断 runtime tag（≥25 用 1_26_newer，≥17 用
    // 1_17_newer，否则 1_16_5_older，Task159 对齐 launchJVM 三档分界），
    // 失败回退 execute_jar。getSelectedJavaHome 内部会在 tag 槽位不满足 minVersion 时
    // 搜索任意满足版本要求的 runtime。
    NSString *defaultJRETag = (minJavaVersion >= 25) ? @"1_26_newer"
                            : ((minJavaVersion >= 17) ? @"1_17_newer" : @"1_16_5_older");
    NSString *javaHome = getSelectedJavaHome(defaultJRETag, minJavaVersion);
    if (javaHome == nil) {
        javaHome = getSelectedJavaHome(@"execute_jar", minJavaVersion);
    }
    if (javaHome == nil) {
        NSLog(@"[JavaLauncher] launchHeadlessJVM: no Java runtime >= %d available", minJavaVersion);
        showDialog(localize(@"Error", nil), [NSString stringWithFormat:localize(@"java.error.missing_runtime", nil),
            @"Forge/NeoForge installer", minJavaVersion]);
        return -3;
    }
    setenv("JAVA_HOME", javaHome.UTF8String, 1);
    NSLog(@"[JavaLauncher] Headless JAVA_HOME set to %@", javaHome);

    // user.home 指向独立临时目录，避免 processor 向主目录写入缓存
    NSString *gameDir = @(getenv("POJAV_GAME_DIR"));
    NSString *procHome = [gameDir stringByAppendingPathComponent:@".temp/forge_processor_home"];
    [[NSFileManager defaultManager] createDirectoryAtPath:procHome
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];

    // dlopen libjli（Java 8 与 Java 11+ 双路径，对齐 launchJVM）
    NSString *libjlipath8 = [NSString stringWithFormat:@"%@/lib/jli/libjli.dylib", javaHome];
    NSString *libjlipath11 = [NSString stringWithFormat:@"%@/lib/libjli.dylib", javaHome];
    BOOL isJava8 = [fm fileExistsAtPath:libjlipath8];
    setenv("INTERNAL_JLI_PATH", (isJava8 ? libjlipath8 : libjlipath11).UTF8String, 1);
    void *libjli = dlopen(getenv("INTERNAL_JLI_PATH"), RTLD_GLOBAL);
    if (!libjli) {
        const char *error = dlerror();
        NSLog(@"[JavaLauncher] launchHeadlessJVM: JLI lib = NULL: %s", error ?: "unknown");
        return -4;
    }
    pJLI_Launch = (JLI_Launch_func *)dlsym(libjli, "JLI_Launch");
    if (pJLI_Launch == NULL) {
        NSLog(@"[JavaLauncher] launchHeadlessJVM: JLI_Launch = NULL");
        return -2;
    }

    // 构造最小化 JVM 参数
    int margc = -1;
    const char *margv[256];
    NSMutableArray<NSString *> *retainedStrings = [NSMutableArray array];

    #define PUSH_HARGV_LITERAL(literal) do { \
        if (margc + 1 < 256) { \
            margv[++margc] = (literal); \
        } else { \
            NSLog(@"[JavaLauncher] launchHeadlessJVM: margv limit reached, discarding %s", (literal)); \
        } \
    } while (0)

    #define PUSH_HARGV_FORMAT(ns_fmt, ...) do { \
        if (margc + 1 < 256) { \
            NSString *_tmpStr = [NSString stringWithFormat:(ns_fmt), ##__VA_ARGS__]; \
            [retainedStrings addObject:_tmpStr]; \
            margv[++margc] = _tmpStr.UTF8String; \
        } else { \
            NSLog(@"[JavaLauncher] launchHeadlessJVM: margv limit reached, discarding formatted argument"); \
        } \
    } while (0)

    PUSH_HARGV_FORMAT(@"%@/bin/java", javaHome);
    PUSH_HARGV_LITERAL("-XstartOnFirstThread");
    // headless：无 AWT/Swing 图形环境
    PUSH_HARGV_LITERAL("-Djava.awt.headless=true");
    PUSH_HARGV_LITERAL("-Xms64M");
    PUSH_HARGV_LITERAL("-Xmx1G");
    PUSH_HARGV_FORMAT(@"-Djava.library.path=%@/Frameworks", NSBundle.mainBundle.bundlePath);
    PUSH_HARGV_FORMAT(@"-Duser.dir=%@", gameDir);
    PUSH_HARGV_FORMAT(@"-Duser.home=%@", procHome);
    PUSH_HARGV_FORMAT(@"-Duser.timezone=%@", NSTimeZone.localTimeZone.name);
    PUSH_HARGV_LITERAL("-Dlog4j2.formatMsgNoLookups=true");
    // Workaround random stack guard allocation crashes（对齐 launchJVM）
    PUSH_HARGV_LITERAL("-XX:+UnlockExperimentalVMOptions");
    PUSH_HARGV_LITERAL("-XX:+DisablePrimordialThreadGuardPages");
    // CodeCache 参数（对齐 launchJVM Task284 分轨 + Task285 镜像轨 Initial
    // 一次到位：iOS 26+ 镜像映射 64m 硬边界防 SIGBUS；iOS < 26 非镜像路
    // 径 256m 防 CodeCache 满退化）
    // ★ Task342：debug.mirror_codecache_disable 自救开关 headless 同步
    //   （launchJVM 同款语义，处理器/安装链会话同受镜像布局异常影响）。
    BOOL ame342_retireMirror = getPrefBool(@"debug.mirror_codecache_disable");
    // ★Task430（二代 issue#2）：marker 兜底同款（processors JVM 路径与
    //   launchJVM 双站对齐——pref 落盘竞态失败时 marker 在场同样退役镜像轨）。
    if (!ame342_retireMirror) {
        const char *ame430_home = getenv("POJAV_HOME");
        if (ame430_home != NULL) {
            char ame430_marker[1024];
            snprintf(ame430_marker, sizeof(ame430_marker),
                     "%s/ame342_mirror_retired.txt", ame430_home);
            if (access(ame430_marker, F_OK) == 0) {
                ame342_retireMirror = YES;
                NSLog(@"[JavaLauncher] Task430: ame342_mirror_retired.txt marker present (processors path) -- retiring MirrorMappedCodeCache");
            }
        }
    }
    // ★ Task433（二代 issue#3）：TXM 闸同款（processors JVM 路径与
    //   launchJVM 双站对齐——镜像轨是 TXM 调试 JIT 唯一可执行内存通道，
    //   自救请求在该环境被忽略；根因链见 launchJVM 站注释）。
    if (ame342_retireMirror && JIT26IsLikelyDebuggerKeepAttached()) {
        ame342_retireMirror = NO;
        NSLog(@"[JavaLauncher] Task433: self-rescue requested but TXM debugger JIT active (processors path) -- mirror track kept (gen2 issue#3)");
    }
    // ★Task434（二代 issue#3 跟进）：ame434 JIT26 运行时预检 headless 同款
    //   （双站对齐；根因链与探针语义见 launchJVM 站注释）。
    if (@available(iOS 26.0, *) && !ame342_retireMirror && JIT26IsLikelyDebuggerKeepAttached()) {
        ame434_probeJit26Runtime(javaHome);
    }
    if (@available(iOS 26.0, *) && !ame342_retireMirror) {
        PUSH_HARGV_LITERAL("-XX:ReservedCodeCacheSize=64m");
        PUSH_HARGV_LITERAL("-XX:InitialCodeCacheSize=48m");
        PUSH_HARGV_LITERAL("-XX:CodeCacheExpansionSize=8m");
    } else {
        PUSH_HARGV_LITERAL("-XX:ReservedCodeCacheSize=256m");
        PUSH_HARGV_LITERAL("-XX:InitialCodeCacheSize=32m");
        PUSH_HARGV_LITERAL("-XX:CodeCacheExpansionSize=8m");
    }
    if (@available(iOS 26.0, *) && !ame342_retireMirror) {
        PUSH_HARGV_LITERAL("-XX:+MirrorMappedCodeCache");
    }
    // ★ Task286：iOS 27 compressed class space 兼容（launchJVM 同款，见彼处
    //   注释）——装机 processors 会话同受 iOS 27 1GiB 类空间预留拒绝影响。
    if (!getEntitlementValue(@"com.apple.developer.kernel.extended-virtual-addressing")
        || NSProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27) {
        PUSH_HARGV_LITERAL("-XX:-UseCompressedClassPointers");
    }

    // classpath：bundle libs 下全部 jar（launcher.jar 含 ForgeProcessorRunner，gson 等也在其中）
    // + 版本化 LWJGL 目录（lwjgl-333/ 或 lwjgl-341/）
    NSString *librariesPath = [NSString stringWithFormat:@"%@/libs", NSBundle.mainBundle.bundlePath];
    NSMutableString *classpathBuilder = [NSMutableString string];
    NSArray *libFiles = [fm contentsOfDirectoryAtPath:librariesPath error:nil];
    for (NSString *libFile in libFiles) {
        // lwjgl-333/ 与 lwjgl-341/ 是目录，不以 .jar 结尾，不会被误收，
        // 由下方按解析出的版本单独追加。
        if (![libFile hasSuffix:@".jar"]) continue;
        // ★ Task341：metallum_agent.jar 禁入 -cp（ame341-agent-cp-exclusion）——
        //   launchJVM 主路径同病历（headless 虽不跑 Fabric remap，但
        //   Forge processors 链的 ASM 工具同样按 classpath 扫描类文件，
        //   major 69 类集无谓雷区；headless 亦无 metallum 消费面）。
        if ([libFile isEqualToString:@"metallum_agent.jar"]) continue;
        [classpathBuilder appendFormat:@"%@/%@:", librariesPath, libFile];
    }
    // headless JVM 用于 Forge/NeoForge 安装期的 processors，不运行 MC 本体，
    // 但仍可能引用 LWJGL 类。这里按当前 profile 解析版本并追加对应目录。
    NSString *headlessLwjglVersion = ResolveLwjglVersion(
        [PLProfiles resolveKeyForCurrentProfile:@"lwjglVersion"],
        PLProfiles.current.selectedProfile[@"lastVersionId"]);
    [classpathBuilder appendFormat:@"%@/lwjgl-%@/*:", librariesPath, headlessLwjglVersion];
    NSLog(@"[JavaLauncher] headless JVM using LWJGL %@", headlessLwjglVersion);
    if (classpathBuilder.length > 0 && [classpathBuilder hasSuffix:@":"]) {
        [classpathBuilder deleteCharactersInRange:NSMakeRange(classpathBuilder.length - 1, 1)];
    }
    PUSH_HARGV_LITERAL("-cp");
    PUSH_HARGV_FORMAT(@"%@", classpathBuilder);

    // main class 与其参数
    PUSH_HARGV_FORMAT(@"%@", mainClass);
    for (NSString *arg in args) {
        if (margc + 1 < 256) {
            [retainedStrings addObject:arg];
            margv[++margc] = arg.UTF8String;
        } else {
            NSLog(@"[JavaLauncher] launchHeadlessJVM: margv limit reached, discarding extra argument");
        }
    }

    // Cr4shed known issue（对齐 launchJVM）：重置信号处理器让 JVM 能捕获崩溃信号
    signal(SIGSEGV, SIG_DFL);
    signal(SIGPIPE, SIG_DFL);
    signal(SIGBUS, SIG_DFL);
    signal(SIGILL, SIG_DFL);
    signal(SIGFPE, SIG_DFL);

    // Task97：headless 路径同样对齐 CWD（Forge/NeoForge 安装期 processors 与
    // 主游戏共用 -Duser.dir=<gameDir> 语义，桌面端安装器也总以 CWD == 游戏目录运行）。
    ame97_alignProcessCwdToGameDir(gameDir);

    NSLog(@"[JavaLauncher] Calling JLI_Launch (headless, %d args)", margc + 1);

    // 标记进程内 JVM 已创建（此后任何 JLI_Launch 都会崩溃，需重启 app）
    gJvmUsedInProcess = YES;

    int ret = pJLI_Launch(++margc, margv,
                   0, NULL,
                   0, NULL,
                   "1.8.0-internal",
                   "1.8",
                   "java", "openjdk",
                   JNI_FALSE,
                   JNI_TRUE, JNI_FALSE, JNI_TRUE);
    NSLog(@"[JavaLauncher] Headless JLI_Launch returned %d", ret);
    return ret;
}
