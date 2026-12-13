// ZL2GamePath.m —— ★Task473: ZL2 版本隔离系统移植（上游 b6310dd 同构）
// ★Task499: 影子根隔离（symlink 桥）——隔离消费链复活（Task484 退役的反面收口）

#import "ZL2GamePath.h"
#import "PLProfiles.h"
#import "LauncherPreferences.h"
#import "UZKArchive.h"   // ★Task511 r1：版本感知播种直用解压原语（ModService.h 新门在 CI 缓存陈旧接口面不可见判例：同 commit 远程 blob 含新门、main.m/PLWorldBackupService.m 同头编译过，唯新 selector 调用点齐炸 → 新依赖面绕行）
#include <sys/clonefile.h>   // ★Task499：同卷 APFS 克隆（COW 秒级零占用播种）

@implementation ZL2GamePath

+ (NSString *)gameHome {
    const char *ame473_gd = getenv("POJAV_GAME_DIR");
    if (ame473_gd && *ame473_gd) return [NSString stringWithUTF8String:ame473_gd];
    const char *ame473_home = getenv("POJAV_HOME");
    if (ame473_home && *ame473_home) return [NSString stringWithUTF8String:ame473_home];
    return NSHomeDirectory();
}

+ (NSString *)versionPathForVersion:(NSString *)vid {
    NSString *ame473_root = [self gameHome];
    if (vid.length == 0 || ame473_root.length == 0) return ame473_root;
    return [[ame473_root stringByAppendingPathComponent:@"versions"]
        stringByAppendingPathComponent:vid];
}

+ (nullable NSString *)configPathForVersion:(NSString *)vid {
    if (vid.length == 0) return nil;
    return [[[self versionPathForVersion:vid] stringByAppendingPathComponent:@"prisma"]
        stringByAppendingPathComponent:@"version.config"];
}

+ (ZL2IsolationType)isolationTypeForVersion:(NSString *)vid {
    if (vid.length == 0) return ZL2IsolationFollowGlobal;
    NSString *ame473_path = [self configPathForVersion:vid];
    NSData *ame473_data = ame473_path.length > 0 ? [NSData dataWithContentsOfFile:ame473_path] : nil;
    if (!ame473_data) return ZL2IsolationFollowGlobal;
    id ame473_json = [NSJSONSerialization JSONObjectWithData:ame473_data options:0 error:nil];
    if (![ame473_json isKindOfClass:[NSDictionary class]]) return ZL2IsolationFollowGlobal;
    id ame473_raw = ame473_json[@"isolationType"];
    if ([ame473_raw isKindOfClass:[NSString class]]) {
        // ZL2 上游 Gson @SerializedName 字符串形态
        if ([ame473_raw isEqualToString:@"ENABLE"]) return ZL2IsolationEnable;
        if ([ame473_raw isEqualToString:@"DISABLE"]) return ZL2IsolationDisable;
        return ZL2IsolationFollowGlobal;
    }
    if ([ame473_raw isKindOfClass:[NSNumber class]]) {
        NSInteger ame473_v = [ame473_raw integerValue];
        if (ame473_v == 1) return ZL2IsolationEnable;
        if (ame473_v == 2) return ZL2IsolationDisable;
        return ZL2IsolationFollowGlobal;
    }
    return ZL2IsolationFollowGlobal;
}

+ (void)ame473_setIsolationType:(ZL2IsolationType)type forVersion:(NSString *)vid {
    if (vid.length == 0) return;
    NSString *ame473_path = [self configPathForVersion:vid];
    if (ame473_path.length == 0) return;
    NSMutableDictionary *ame473_json = [NSMutableDictionary dictionary];
    NSData *ame473_data = [NSData dataWithContentsOfFile:ame473_path];
    if (ame473_data) {
        id ame473_old = [NSJSONSerialization JSONObjectWithData:ame473_data options:0 error:nil];
        if ([ame473_old isKindOfClass:[NSDictionary class]]) {
            [ame473_json addEntriesFromDictionary:ame473_old];
        }
    }
    NSString *ame473_name = (type == ZL2IsolationEnable) ? @"ENABLE"
                          : (type == ZL2IsolationDisable) ? @"DISABLE" : @"FOLLOW_GLOBAL";
    ame473_json[@"isolationType"] = ame473_name;
    ame473_json[@"schema"] = @"prisma.zl2-isolation/1";
    NSString *ame473_dir = [ame473_path stringByDeletingLastPathComponent];
    NSFileManager *ame473_fm = [NSFileManager defaultManager];
    if (![ame473_fm fileExistsAtPath:ame473_dir]) {
        [ame473_fm createDirectoryAtPath:ame473_dir withIntermediateDirectories:YES
                              attributes:nil error:nil];
    }
    NSData *ame473_out = [NSJSONSerialization dataWithJSONObject:ame473_json
                                                         options:NSJSONWritingPrettyPrinted error:nil];
    if (ame473_out) [ame473_out writeToFile:ame473_path atomically:YES];
}

+ (BOOL)globalIsolationDefault {
    // ★Task499 纠偏：真键路径 = general.versionIsolation。Task496 曾误判注册
    //   在 internal 子字典并把读写换到 internal.versionIsolation——实锚：注册
    //   物理位于 PLPreferences if(global) 块的 general 字典（@"versionIsolation":
    //   @YES），internal 子字典只有 isolated/autolaunch_profile 等四键。dot 键
    //   路径不存在的后果 = Setter 静默丢弃（PLPreferences "Setter 静默丢弃族"）
    //   + Getter 恒 NO → 手动开关从未落盘、重启恒回出厂（用户复诉"点开就被
    //   关闭"）。本轮读写三处（本函数 + 设置页开关行）统一换 general. 前缀。
    //   默认值 @YES 用户钦定"默认开启"（注册处 Task496 注记延续）。
    return getPrefBool(@"general.versionIsolation");
}

+ (BOOL)isIsolationForVersion:(NSString *)vid {
    switch ([self isolationTypeForVersion:vid]) {
        case ZL2IsolationEnable:
            return YES;
        case ZL2IsolationDisable:
            return NO;
        default:
            return [self globalIsolationDefault];
    }
}

+ (NSString *)gameDirForVersion:(NSString *)vid {
    // ★Task484（Task473 隔离切换退役）：FML 12 game locator 硬要求 gameDir
    //   直接包含 versions/——隔离形态 gameDir=versions/<vid> 触发
    //   versions/versions 嵌套 → game locator failed（mclo.gs/x9rnO7v 定谳
    //   exit(1) 链）。恒返主根（POJAV_HOME/minecraft 扁平单根）。
    return [self gameHome];
}

+ (BOOL)isIsolationFormGameDir:(NSString *)gameDir {
    if (![gameDir isKindOfClass:[NSString class]] || gameDir.length == 0) return NO;
    NSString *ame473_clean = [gameDir hasPrefix:@"./"] ? [gameDir substringFromIndex:2] : gameDir;
    if ([ame473_clean isEqualToString:@"."] || [ame473_clean isEqualToString:@"./"]) return NO;
    NSArray<NSString *> *ame473_comps = ame473_clean.pathComponents;
    // 形态：versions/<vid> 或 versions/<vid>/game（Task472 前历史隔离写入——惰性不读）
    return ame473_comps.count >= 2 && [ame473_comps[0] isEqualToString:@"versions"];
}

// ★Task512 整合包导入临时目录形态（pathComponents 任一 modrinth_ 前缀组件）：
//   Task474 提升后 staging/mods 是空壳，永不再是真实游戏根。装机判例
//   （Dec 13 f205407 latestlog.old 77-79）：profile gameDir 停留
//   modrinth_F1BFFC47-…/mods（旧导入会话残骸）→ 模组链（扫描/ensure/下载
//   落点）全被带偏到空目录 = 「模组不见了」第一根；启动链 ame353 祖先链
//   探测不受影响 → 写读分居。路由侧旁路 = 单入口十面同源收口。
+ (BOOL)ame512_isImportStagingPath:(NSString *)ame512_p {
    if (![ame512_p isKindOfClass:[NSString class]] || ame512_p.length == 0) return NO;
    for (NSString *ame512_c in ame512_p.pathComponents) {
        if ([ame512_c hasPrefix:@"modrinth_"]) return YES;
    }
    return NO;
}

+ (NSString *)gameDirForProfile:(NSString *)profileName {
    if (!profileName.length) {
        profileName = PLProfiles.current.selectedProfileName ?: @"(Default)";
    }
    NSDictionary *ame473_prof = nil;
    id ame473_candidate = PLProfiles.current.profiles[profileName];
    if ([ame473_candidate isKindOfClass:[NSDictionary class]]) ame473_prof = ame473_candidate;
    if (![ame473_prof isKindOfClass:[NSDictionary class]]) ame473_prof = @{};
    NSString *ame473_vid = [ame473_prof[@"lastVersionId"] isKindOfClass:[NSString class]]
        ? ame473_prof[@"lastVersionId"] : @"";
    // ① ★Task484：版本级隔离切换分支退役（FML 12 game locator 硬要求
    //   gameDir 直接包含 versions/，mclo.gs/x9rnO7v 定谳）——恒走主根；
    //   isolationType 配置继续留存供 UI 展示，启动链不再消费。
    // ② 实例自定义路径（上游 customPath 分支同构；历史隔离形态值惰性不读）
    NSString *ame473_gd = [ame473_prof[@"gameDir"] isKindOfClass:[NSString class]]
        ? ame473_prof[@"gameDir"] : @"";
    if (ame473_gd.length > 0 && ![ame473_gd isEqualToString:@"."]
        && ![ame473_gd isEqualToString:@"./"]
        && ![self isIsolationFormGameDir:ame473_gd]
        && ![self ame512_isImportStagingPath:ame473_gd]) {
        if ([ame473_gd isAbsolutePath]) {
            // ★Task494（P1 容器重托管）：旧容器 UUID 死路径不再直通下发——
            //   先经 ame494_healLegacyGameDirPath 收敛（存在性通过时原样返回
            //   零漂移；死容器路径重托管到当前 gameHome 之下，
            //   [Task494] container rehost 锚在 heal 内打）。线上病历：实例
            //   gameDir 解析到已不存在的旧 LiveContainer 容器 UUID，下发进
            //   JavaLauncher -Duser.dir → chdir 后 Fabric Loader 建 mods 目录
            //   NoSuchFileException → exit(1)。与校验链（ame353）同一来源。
            return [self ame494_healLegacyGameDirPath:ame473_gd];
        }
        NSString *ame473_clean = [ame473_gd hasPrefix:@"./"] ? [ame473_gd substringFromIndex:2] : ame473_gd;
        return [[self gameHome] stringByAppendingPathComponent:ame473_clean];
    }
    // ★Task512（判例同上）：staging 形态 gameDir 不直通，落旁路日志（「模组
    //   不见了」第一根；存储值惰性不洗——热读路径零写回，旁路即全域生效）。
    if (ame473_gd.length > 0 && [self ame512_isImportStagingPath:ame473_gd]) {
        NSLog(@"[Task512] gameDirForProfile: profile '%@' gameDir points into modrinth import staging (%@) -- stale import dir is never a real game home, falling through to isolation/main-root resolution",
              profileName, ame473_gd);
    }
    // ③ ★Task499：版本级隔离复活（影子根口径）——隔离开启（版本三态或全局档
    //    默认 YES）且版本实体在盘时返回影子根 <root>/.prisma_isolated/<vid>/
    //    （versions/libraries/assets 符号链接桥接主根 = gameDir 直接含
    //    versions/，FML 12 game locator 硬要求满足，Task483 x9rnO7v
    //    "game locator failed" 死穴结构性消除；mods/saves/config 等指向
    //    versions/<vid>/<item> = 版本夹即 .minecraft，ZL2 上游语义）。
    //    Task484 的「隔离切换退役」病灶（隔离 UI 开而启动链不消费 → 版本目录
    //    jar 搁浅、模组页有启动无）由此复活消费链收口；此处只做幂等轻量建链，
    //    播种（主根 payload → 版本目录克隆）在启动链（JavaLauncher Task499 块）。
    //    实例自定义路径分支（②）优先级不变：用户显式配置 gameDir 时隔离不覆盖。
    if ([self ame499_isolationActiveForVersion:ame473_vid]) {
        NSString *ame506_shadow = [self ame499_prepareIsolatedShadowForVersion:ame473_vid
                                                                         root:[self gameHome]];
        // ★Task506：播种异步入队（本函数可能在主线程被 UI 多次调用——
        //   mclo.gs/eIVBKcO 判例「点模组页冻结 ~1min」根修；per-vid 去重，
        //   启动链 Task499 块 dispatch_sync 排空保证启动前 payload 必齐）。
        [self ame499_enqueueSeedForVersion:ame473_vid root:[self gameHome]];
        return ame506_shadow;
    }
    // ④ 主游戏根（共享根）——Task484 扁平单根语义（非隔离版本行为零漂移）
    return [self gameHome];
}

// ★Task494（P1 容器重托管·同源修复原语）：线上病历——实例 gameDir 被解析到
// 已不存在的旧 LiveContainer 容器 UUID（/var/mobile/Containers/Data/
// Application/<旧>.../Documents/minecraft），实际运行容器已是新 UUID，
// Fabric Loader 创建 mods 目录 NoSuchFileException → exit(1)。修法：
//   触发判据（三者同时成立才动）：绝对路径 + fileExistsAtPath=NO（磁盘上
//   不存在）+ 含 /Containers/Data/Application/ 段（lowercaseString 大小写
//   不敏感判定）。其余（nil/空/存在性通过/非绝对/非容器形态）一律原样
//   返回（幂等零副作用，行为零漂移）。
//   重托管规则：
//   ① 含 minecraft 段（按 pathComponents 精确段匹配，防 /minecraftfoo
//     误伤）：取最后一个 minecraft 段之后的尾巴 tail，新路径 = 当前游戏根
//     [self gameHome] + tail（tail 空则 = gameHome）；尾段里的实例键/未知
//     段原样保留（收编语义对齐 main.m ame484 重写器）。
//   ② 不含 minecraft 段但含 Documents 段：取最后一个 Documents 段之后的
//     尾巴拼到 gameHome 下，仅当尾段首层是已知内容目录名（minecraft/
//     instances/versions/mods/saves 等白名单，对齐 ame484 收编清单）才
//     重映射，否则保守返回 gameHome（未知结构宁落主根不猜）。
//   每次实际重映射打 [Task494] container rehost 锚（old -> new 全量取证）。
+ (NSString *)ame494_healLegacyGameDirPath:(NSString *)path {
    if (path.length == 0) return path;                       // nil/空：原样
    if (![path isAbsolutePath]) return path;                 // 非绝对：原样
    NSFileManager *ame494_fm = [NSFileManager defaultManager];
    if ([ame494_fm fileExistsAtPath:path]) return path;      // 存在性通过：原样
    if (![[path lowercaseString]
            containsString:@"/containers/data/application/"]) return path; // 非容器形态：原样

    NSString *ame494_home = [self gameHome];
    NSArray<NSString *> *ame494_comps = path.pathComponents;

    // ① 含 minecraft 段：最后一个 minecraft 段之后的尾巴整体重托管
    NSInteger ame494_mcIdx = -1;
    for (NSUInteger ame494_i = 0; ame494_i < ame494_comps.count; ame494_i++) {
        if ([(NSString *)ame494_comps[ame494_i] caseInsensitiveCompare:@"minecraft"]
                == NSOrderedSame) ame494_mcIdx = (NSInteger)ame494_i;
    }
    if (ame494_mcIdx >= 0) {
        NSString *ame494_tail = @"";
        if ((NSUInteger)ame494_mcIdx + 1 < ame494_comps.count) {
            ame494_tail = [[ame494_comps subarrayWithRange:
                NSMakeRange((NSUInteger)ame494_mcIdx + 1,
                            ame494_comps.count - (NSUInteger)ame494_mcIdx - 1)]
                componentsJoinedByString:@"/"];
        }
        NSString *ame494_new = ame494_tail.length > 0
            ? [ame494_home stringByAppendingPathComponent:ame494_tail]
            : ame494_home;
        NSLog(@"[Task494] container rehost: %@ -> %@", path, ame494_new);
        return ame494_new;
    }

    // ② 不含 minecraft 段但含 Documents 段：尾巴首层命中白名单才重映射
    NSInteger ame494_docIdx = -1;
    for (NSUInteger ame494_i = 0; ame494_i < ame494_comps.count; ame494_i++) {
        if ([(NSString *)ame494_comps[ame494_i] caseInsensitiveCompare:@"Documents"]
                == NSOrderedSame) ame494_docIdx = (NSInteger)ame494_i;
    }
    if (ame494_docIdx >= 0) {
        NSArray<NSString *> *ame494_tailComps = ((NSUInteger)ame494_docIdx + 1 < ame494_comps.count)
            ? [ame494_comps subarrayWithRange:
                NSMakeRange((NSUInteger)ame494_docIdx + 1,
                            ame494_comps.count - (NSUInteger)ame494_docIdx - 1)]
            : @[];
        NSString *ame494_head = (NSString *)ame494_tailComps.firstObject;
        NSArray<NSString *> *ame494_knownHeads = @[
            // 已知内容目录白名单（对齐 main.m ame484 收编清单 + 桌面通例）
            @"minecraft", @".minecraft", @"instances", @"versions", @"mods",
            @"saves", @"config", @"resourcepacks", @"shaderpacks",
            @"screenshots", @"logs", @"crash-reports", @"assets", @"libraries",
            @"server-resource-packs", @"options.txt", @"servers.dat",
            @"servers.dat_old", @"usercache.json", @"hotbar.nbt",
            @"realms_persistence.json",
        ];
        BOOL ame494_headKnown = NO;
        if (ame494_head.length > 0) {
            for (NSString *ame494_k in ame494_knownHeads) {
                if ([ame494_head caseInsensitiveCompare:ame494_k] == NSOrderedSame) {
                    ame494_headKnown = YES;
                    break;
                }
            }
        }
        NSString *ame494_tail = [ame494_tailComps componentsJoinedByString:@"/"];
        NSString *ame494_new = ame494_headKnown
            ? [ame494_home stringByAppendingPathComponent:ame494_tail]
            : ame494_home;   // 未知首层（含空尾巴）：保守落主根
        NSLog(@"[Task494] container rehost: %@ -> %@%@", path, ame494_new,
              ame494_headKnown ? @""
              : @" (unknown tail head, conservative fallback to gameHome)");
        return ame494_new;
    }

    // 死容器路径但既无 minecraft 也无 Documents 段：无据可依，原样返回
    return path;
}

+ (void)applyIsolationForModPackVersion:(NSString *)vid {
    // ★Task499：整合包导入强制隔离恢复全语义（isolationType=ENABLE 是消费键，
    //   非元数据展示件——gameDirForProfile ③ 影子根分支消费；payload 落
    //   versions/<vid>/ = 隔离写面，启动链播种/建链后版本夹即 .minecraft）。
    if (vid.length == 0) return;
    if ([self isolationTypeForVersion:vid] == ZL2IsolationEnable) return; // 幂等
    [self ame473_setIsolationType:ZL2IsolationEnable forVersion:vid];
}

#pragma mark - ★Task499 影子根隔离（symlink 桥）

// payload 面（对齐 ModService ame474_payloadItems 家族 + ZL2 上游隔离语义）
static NSArray<NSString *> *ame499_payloadDirs(void) {
    static NSArray<NSString *> *ame499_dirs;
    static dispatch_once_t ame499_once;
    dispatch_once(&ame499_once, ^{
        ame499_dirs = @[@"mods", @"saves", @"config", @"resourcepacks",
                        @"shaderpacks", @"texturepacks", @"screenshots"];
    });
    return ame499_dirs;
}

static NSArray<NSString *> *ame499_payloadFiles(void) {
    static NSArray<NSString *> *ame499_files;
    static dispatch_once_t ame499_once;
    dispatch_once(&ame499_once, ^{
        ame499_files = @[@"options.txt", @"servers.dat"];
    });
    return ame499_files;
}

// 桥接三件（主根结构在 gameDir 下可见 = FML 12 game locator / Pojav Java 侧
// DIR_HOME_VERSION = DIR_GAME_NEW+"/versions" 两口径同时满足；Task483
// x9rnO7v "versions/versions 嵌套 → game locator failed → exit(1)" 死穴消除）
static NSArray<NSString *> *ame499_bridgeDirs(void) {
    static NSArray<NSString *> *ame499_bridge;
    static dispatch_once_t ame499_once;
    dispatch_once(&ame499_once, ^{
        ame499_bridge = @[@"versions", @"libraries", @"assets"];
    });
    return ame499_bridge;
}

// 影子根内真实目录（每版本会话日志/崩清报告，不桥接不播种）
static NSArray<NSString *> *ame499_localDirs(void) {
    static NSArray<NSString *> *ame499_local;
    static dispatch_once_t ame499_once;
    dispatch_once(&ame499_once, ^{
        ame499_local = @[@"logs", @"crash-reports"];
    });
    return ame499_local;
}

// 同卷 APFS clonefile（COW 秒级零占用）；EXDEV/ENOTSUP/EEXIST 回落 copyItemAtPath
static BOOL ame499_cloneOrCopy(NSString *src, NSString *dst) {
    const char *ame499_s = src.fileSystemRepresentation;
    const char *ame499_d = dst.fileSystemRepresentation;
    if (ame499_s && ame499_d && clonefile(ame499_s, ame499_d, 0) == 0) return YES;
    return [[NSFileManager defaultManager] copyItemAtPath:src toPath:dst error:nil];
}

// 幂等符号链接：已就位零动；目标漂移摘链重建；真实文件/目录在位绝不摘除
// （数据保护优先，Task493/P2-8 "真实目录绝不 remove" 判例同口径）
static BOOL ame499_ensureSymlink(NSString *linkPath, NSString *target) {
    NSFileManager *ame499_fm = [NSFileManager defaultManager];
    NSDictionary *ame499_attrs = [ame499_fm attributesOfItemAtPath:linkPath error:nil];
    if (ame499_attrs) {
        if ([ame499_attrs fileType] != NSFileTypeSymbolicLink) return YES; // 真实数据在位
        NSString *ame499_dst = [ame499_fm destinationOfSymbolicLinkAtPath:linkPath error:nil];
        if ([ame499_dst isEqualToString:target]) return YES;               // 已就位
        [ame499_fm removeItemAtPath:linkPath error:nil];                   // 漂移链接重建
    }
    return [ame499_fm createSymbolicLinkAtPath:linkPath withDestinationPath:target error:nil];
}

// ★Task510 跨版本播种收窄（版本局部 payload）：mods/shaderpacks 不再自主根
//   播种进新隔离版本。判例链：①用户复诉「版本隔离问题依旧」（Dec 12，
//   IMG_0870：1.21.11 fabric 档模组页 99 jar）＋ ②mclo.gs/1KFH8ep：26.4 启动
//   吃到 YACL/Zoomify/Alternate Current（1.21.11 fabric 依赖集）全量版本校验
//   炸——根因 = payload 救援语义把主根 mods 联合集整体克隆进每个新隔离版本
//   （Task507 台账只防「用户清空后被复活」，不防「新版本天生带着跨版本
//   模组」）。mods/shaderpacks 强版本绑定（fabric mods 带 minecraft 依赖
//   区间），克隆进新版本 = 隔离失效感实锤。本轮起：新隔离版本 = 干净空
//   mods（版本夹结构位照建，prepare ③ 建链不变）；saves/config/
//   resourcepacks/texturepacks/screenshots/options/servers 救援语义保形
//   （用户数据面，跨版本无冲突）。已存在数据绝不摘除（真实数据保护判例
//   同口径）；台账保形：首见即落 .ame499_seeded/<item>（老代补种窗口关闭）。
// ★Task511 版本感知播种恢复（「模组不见了」复诉根修）：Task510 收窄把
//   mods 跨【版本实例】一刀切停，但用户同 MC 版本的合法 jar（sodium/
//   fabric-api 26.4 系）也被同刀带走 = 新隔离实例天生空 mods，用户读感
//   「模组全部不见了」（Dec 12 复诉）。修法 = 播种粒度从 vid 细化到 MC 版
//   本：源池 jar 逐个读声明依赖（fabric.mod.json depends.minecraft /
//   mods.toml versionRange），仅与目标 MC 版本兼容者播种；跨版本 jar
//   （1KFH8ep 的 1.21.11 家族）结构性进不来 = Task510 止画面保形。
//   同 modId 只播首个（Fabric Duplicate mod id 判例，Task510 尾标同源）。
//   台账换代 mods_v2：Task510 代的空 mods 是收窄产物非用户清空，本轮补
//   一次版本感知播种（迁移治愈，一次性）；此后用户清空 = v2 台账在位
//   绝不复活（Task507 语义保形）。
static NSArray<NSString *> *ame499_noSeedDirs(void) {
    static NSArray<NSString *> *ame510_dirs;
    static dispatch_once_t ame510_once;
    dispatch_once(&ame510_once, ^{
        ame510_dirs = @[@"mods", @"shaderpacks"];
    });
    return ame510_dirs;
}

// 播种步（缺项才播，已存在非空目录绝不覆盖——用户搁浅 jar / 显式非空目录均原地保形）
// 返回实际播种数。clonefile 同卷秒级，故 UI/启动两路均可安全调用。
// ★Task506 扩口：existing 且为【空目录】时不再视为已播种——clonefile 失败回退
//   copyItemAtPath 深拷贝会被 UI 线程感知（mclo.gs/eIVBKcO 判例「点模组页冻结
//   ~1min」），历史代曾在播种前由 prepare ③ 先建空目录（旧版 prepare 无条件
//   seedStep 在先，Task506 起播种入队），空目录存在但根目录有真实 payload 的
//   状态必须补种（合并拷贝，绝不覆盖已有条目），否则 saves/截图永久搁浅主根。
static BOOL ame499_dirExistsNonEmpty(NSString *p) {
    NSFileManager *ame506_fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (![ame506_fm fileExistsAtPath:p isDirectory:&isDir] || !isDir) return NO;
    return [ame506_fm contentsOfDirectoryAtPath:p error:nil].count > 0;
}

// 合并拷贝：src 树逐项拷入 dst（dst 必为已存在目录）；dst 已有同名项跳过（绝不覆盖）
static BOOL ame499_mergeTree(NSString *src, NSString *dst) {
    NSFileManager *ame506_fm = [NSFileManager defaultManager];
    BOOL ame506_all = YES;
    NSError *ame506_err = nil;
    NSArray<NSString *> *ame506_kids = [ame506_fm contentsOfDirectoryAtPath:src error:&ame506_err];
    if (ame506_err && ame506_kids == nil) return NO;
    for (NSString *ame506_kid in ame506_kids) {
        NSString *ame506_s = [src stringByAppendingPathComponent:ame506_kid];
        NSString *ame506_d = [dst stringByAppendingPathComponent:ame506_kid];
        if ([ame506_fm fileExistsAtPath:ame506_d]) continue; // 绝不覆盖已有条目
        BOOL isDir = NO;
        [ame506_fm fileExistsAtPath:ame506_s isDirectory:&isDir];
        if (isDir) {
            if ([ame506_fm createDirectoryAtPath:ame506_d withIntermediateDirectories:YES attributes:nil error:nil]) {
                if (!ame499_mergeTree(ame506_s, ame506_d)) ame506_all = NO;
            } else {
                ame506_all = NO;
            }
        } else {
            if (![[NSFileManager defaultManager] copyItemAtPath:ame506_s toPath:ame506_d error:nil]) ame506_all = NO;
        }
    }
    return ame506_all;
}

// ★Task507 播种台账（one-shot marker）：versions/<vid>/.ame499_seeded/<item>。
//   病历（用户判例「版本隔离失效」，Dec 10 装机 0a529b3 复测仍现）：Task506
//   的空目录合并补种无法区分「旧代搁浅空目录」与「用户主动清空的隔离版本」
//   ——用户清空某版本 mods/saves 想要干净隔离实例，下一次播种步（每次
//   gameDirForProfile / 启动链排空都会跑）把主根联合集整体复活 = 隔离失效。
//   台账语义：首次播种（或确认已有真实数据）即落台账；台账在位的空目录 =
//   用户主动清空，绝不复活主根；台账缺席的空目录 = 旧代搁浅，补种一次并落
//   台账（Task506 治愈语义对升级用户保形：升级后第一轮补种照常，之后停）。
static void ame499_writeSeedMarker(NSString *verDir, NSString *item) {
    NSString *ame507_dir = [verDir stringByAppendingPathComponent:@".ame499_seeded"];
    NSString *ame507_file = [ame507_dir stringByAppendingPathComponent:item];
    if ([[NSFileManager defaultManager] fileExistsAtPath:ame507_file]) return;
    [[NSFileManager defaultManager] createDirectoryAtPath:ame507_dir
                              withIntermediateDirectories:YES attributes:nil error:nil];
    [@"" writeToFile:ame507_file atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

// ---------- ★Task511 版本感知播种 helpers ----------

// 目标实例的 MC 版本：① 权威 = versions/<vid>/<vid>.json 的 inheritsFrom ?: id；
// ② 回落 = vid 数字号 token 取首分量最大者（fabric-loader-0.20.1-26.4-cb4018f4 → 26.4）
static NSString *ame511_mcVersionFromVersionDir(NSString *verDir) {
    NSString *ame511_vid = [verDir lastPathComponent];
    NSString *ame511_jsonPath = [[verDir stringByAppendingPathComponent:ame511_vid]
        stringByAppendingPathExtension:@"json"];
    NSData *ame511_data = [NSData dataWithContentsOfFile:ame511_jsonPath];
    if (ame511_data) {
        id ame511_json = [NSJSONSerialization JSONObjectWithData:ame511_data options:0 error:nil];
        if ([ame511_json isKindOfClass:[NSDictionary class]]) {
            for (NSString *ame511_key in @[@"inheritsFrom", @"id"]) {
                id ame511_v = ((NSDictionary *)ame511_json)[ame511_key];
                if ([ame511_v isKindOfClass:[NSString class]] &&
                    ((NSString *)ame511_v).length > 0 &&
                    [((NSString *)ame511_v) rangeOfString:@"/"].location == NSNotFound) {
                    return ame511_v;
                }
            }
        }
    }
    NSArray<NSString *> *ame511_toks = [ame511_vid componentsSeparatedByString:@"-"];
    NSString *ame511_best = nil;
    NSInteger ame511_bestMajor = -1;
    for (NSString *ame511_t in ame511_toks) {
        if (ame511_t.length < 3) continue;   // 数字号至少 x.y
        NSString *ame511_head = [ame511_t componentsSeparatedByString:@"."].firstObject ?: @"";
        NSInteger ame511_major = ame511_head.integerValue;
        BOOL ame511_dotted = [ame511_t rangeOfString:@"."].location != NSNotFound;
        if (ame511_dotted && ame511_major > ame511_bestMajor) {
            ame511_bestMajor = ame511_major;
            ame511_best = ame511_t;
        }
    }
    return ame511_best;
}

static NSArray<NSNumber *> *ame511_versionComponents(NSString *v) {
    NSMutableArray<NSNumber *> *ame511_c = [NSMutableArray array];
    for (NSString *ame511_p in [v componentsSeparatedByString:@"."]) {
        NSScanner *ame511_s = [NSScanner scannerWithString:ame511_p ?: @""];
        NSInteger ame511_n = 0;
        (void)[ame511_s scanInteger:&ame511_n];   // 26.4-alpha → 26,4(alpha 吃 0)
        [ame511_c addObject:@(ame511_n)];
    }
    return [ame511_c copy];
}

static NSComparisonResult ame511_compareVersions(NSString *a, NSString *b) {
    NSArray<NSNumber *> *ame511_ca = ame511_versionComponents(a);
    NSArray<NSNumber *> *ame511_cb = ame511_versionComponents(b);
    NSUInteger ame511_n = MAX(ame511_ca.count, ame511_cb.count);
    for (NSUInteger ame511_i = 0; ame511_i < ame511_n; ame511_i++) {
        NSInteger ame511_va = ame511_i < ame511_ca.count ? ame511_ca[ame511_i].integerValue : 0;
        NSInteger ame511_vb = ame511_i < ame511_cb.count ? ame511_cb[ame511_i].integerValue : 0;
        if (ame511_va < ame511_vb) return NSOrderedAscending;
        if (ame511_va > ame511_vb) return NSOrderedDescending;
    }
    return NSOrderedSame;
}

static BOOL ame511_samePrefix(NSArray<NSNumber *> *a, NSArray<NSNumber *> *b, NSUInteger depth) {
    for (NSUInteger ame511_i = 0; ame511_i < depth; ame511_i++) {
        NSInteger ame511_va = ame511_i < a.count ? a[ame511_i].integerValue : 0;
        NSInteger ame511_vb = ame511_i < b.count ? b[ame511_i].integerValue : 0;
        if (ame511_va != ame511_vb) return NO;
    }
    return YES;
}

// 单子句：op ∈ >=,<=,==,=,>,<,~,^（空 = 精确/通配 26.x / 1.20.x）
static BOOL ame511_clauseMatches(NSString *clause, NSString *mc) {
    NSString *ame511_c = [clause stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (ame511_c.length == 0) return YES;
    NSString *ame511_op = @"";
    if ([ame511_c hasPrefix:@">="]) { ame511_op = @">="; ame511_c = [ame511_c substringFromIndex:2]; }
    else if ([ame511_c hasPrefix:@"<="]) { ame511_op = @"<="; ame511_c = [ame511_c substringFromIndex:2]; }
    else if ([ame511_c hasPrefix:@"=="]) { ame511_op = @"="; ame511_c = [ame511_c substringFromIndex:2]; }
    else if ([ame511_c hasPrefix:@">"])  { ame511_op = @">";  ame511_c = [ame511_c substringFromIndex:1]; }
    else if ([ame511_c hasPrefix:@"<"])  { ame511_op = @"<";  ame511_c = [ame511_c substringFromIndex:1]; }
    else if ([ame511_c hasPrefix:@"~"])  { ame511_op = @"~";  ame511_c = [ame511_c substringFromIndex:1]; }
    else if ([ame511_c hasPrefix:@"^"])  { ame511_op = @"^";  ame511_c = [ame511_c substringFromIndex:1]; }
    else if ([ame511_c hasPrefix:@"="])  { ame511_op = @"=";  ame511_c = [ame511_c substringFromIndex:1]; }
    ame511_c = [ame511_c stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (ame511_c.length == 0) return YES;
    NSArray<NSNumber *> *ame511_cc = ame511_versionComponents(ame511_c);
    if (ame511_op.length == 0 || [ame511_op isEqualToString:@"="]) {
        // 通配组件（26.x / 1.20.x / 1.x / *）：前缀等值
        NSArray<NSString *> *ame511_parts = [ame511_c componentsSeparatedByString:@"."];
        NSUInteger ame511_wildAt = NSNotFound;
        for (NSUInteger ame511_i = 0; ame511_i < ame511_parts.count; ame511_i++) {
            NSString *ame511_p = ame511_parts[ame511_i];
            if ([ame511_p caseInsensitiveCompare:@"x"] == NSOrderedSame ||
                [ame511_p isEqualToString:@"*"]) { ame511_wildAt = ame511_i; break; }
        }
        if (ame511_wildAt != NSNotFound) {
            if (ame511_wildAt == 0) return YES;
            NSArray<NSNumber *> *ame511_mcC = ame511_versionComponents(mc);
            if (ame511_mcC.count < ame511_wildAt) return NO;
            for (NSUInteger ame511_i = 0; ame511_i < ame511_wildAt; ame511_i++) {
                if (ame511_mcC[ame511_i].integerValue != ame511_cc[ame511_i].integerValue) return NO;
            }
            return YES;
        }
        return ame511_compareVersions(mc, ame511_c) == NSOrderedSame;
    }
    NSComparisonResult ame511_ord = ame511_compareVersions(mc, ame511_c);
    if ([ame511_op isEqualToString:@">="]) return ame511_ord != NSOrderedAscending;
    if ([ame511_op isEqualToString:@"<="]) return ame511_ord != NSOrderedDescending;
    if ([ame511_op isEqualToString:@">"])  return ame511_ord == NSOrderedDescending;
    if ([ame511_op isEqualToString:@"<"])  return ame511_ord == NSOrderedAscending;
    if ([ame511_op isEqualToString:@"~"]) return (ame511_ord != NSOrderedAscending) &&
        ame511_samePrefix(ame511_versionComponents(mc), ame511_cc, 2);
    if ([ame511_op isEqualToString:@"^"]) return (ame511_ord != NSOrderedAscending) &&
        ame511_samePrefix(ame511_versionComponents(mc), ame511_cc, 1);
    return NO;
}

// 区间串：|| 分支（OR）→ forge 方括号半开区间 → 空格多子句（AND，fabric）
static BOOL ame511_rangeMatches(NSString *range, NSString *mc) {
    if (!range || range.length == 0) return NO;
    NSString *ame511_r = [range stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    for (NSString *ame511_alt in [ame511_r componentsSeparatedByString:@"||"]) {
        NSString *ame511_a = [ame511_alt stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (ame511_a.length == 0) continue;
        unichar ame511_open = [ame511_a characterAtIndex:0];
        if (ame511_open == '[' || ame511_open == '(') {
            unichar ame511_close = [ame511_a characterAtIndex:ame511_a.length - 1];
            if (ame511_close == ']' || ame511_close == ')') {
                NSString *ame511_inner = [ame511_a substringWithRange:NSMakeRange(1, ame511_a.length - 2)];
                NSArray<NSString *> *ame511_parts = [ame511_inner componentsSeparatedByString:@","];
                NSString *ame511_lo = [ame511_parts.firstObject stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
                NSString *ame511_hi = ame511_parts.count > 1
                    ? [ame511_parts[1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] : @"";
                BOOL ame511_ok = YES;
                if (ame511_lo.length > 0) {
                    NSComparisonResult ame511_o = ame511_compareVersions(mc, ame511_lo);
                    ame511_ok = (ame511_open == '[') ? (ame511_o != NSOrderedAscending) : (ame511_o == NSOrderedDescending);
                }
                if (ame511_ok && ame511_hi.length > 0) {
                    NSComparisonResult ame511_o = ame511_compareVersions(mc, ame511_hi);
                    ame511_ok = (ame511_close == ']') ? (ame511_o != NSOrderedDescending) : (ame511_o == NSOrderedAscending);
                }
                if (ame511_ok) return YES;
                continue;
            }
        }
        BOOL ame511_all = YES;
        for (NSString *ame511_clause in [ame511_a componentsSeparatedByString:@" "]) {
            NSString *ame511_cl = [ame511_clause stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (ame511_cl.length == 0) continue;
            if (!ame511_clauseMatches(ame511_cl, mc)) { ame511_all = NO; break; }
        }
        if (ame511_all) return YES;
    }
    return NO;
}

// jar 单条目读取（★Task511 r1：直用 UZKArchive 原语，语义同 ModService
//   readFileFromJar 家法——逐次新建 archive，池 jar 量级 30~100，仅 mods_v2
//   台账缺席时跑一次，成本可忽略）。
static NSData *ame511_jarEntry(NSString *ame511_jar, NSString *ame511_entry) {
    if (!ame511_jar || !ame511_entry) return nil;
    NSError *ame511_err = nil;
    UZKArchive *ame511_arc = [[UZKArchive alloc] initWithPath:ame511_jar error:&ame511_err];
    if (!ame511_arc || ame511_err) return nil;
    return [ame511_arc extractDataFromFile:ame511_entry error:&ame511_err];
}

// ★Task512 环境依赖键（非 jar 可满足面）：依赖闭包/可满足性判定豁免——
//   minecraft/java/fabricloader/quilt_loader/quilt_base 由游戏本体、JVM 与
//   Loader 提供，池内永无对应 jar，入判定 = 全军覆没。
static NSSet<NSString *> *ame512_envDepKeys(void) {
    static NSSet<NSString *> *ame512_s;
    static dispatch_once_t ame512_once;
    dispatch_once(&ame512_once, ^{
        ame512_s = [NSSet setWithArray:@[@"minecraft", @"java", @"fabricloader",
                                         @"quilt_loader", @"quilt_base"]];
    });
    return ame512_s;
}

// ★Task512 池 jar 清单（单次解包读面，ame511_jarEntry 家法）：
//   @{"modId": NSString, "mcOK": @(BOOL), "mcDeclared": @(BOOL), "deps": @[modId...]}
//   - fabric.mod.json 权威：depends.minecraft 求值（ame511_rangeMatches 全族）；
//     其余键 = 模组间依赖 modId 集（★Task512 闭包消费面）。
//   - forge 系 META-INF/mods.toml / neoforge.mods.toml：[[dependencies.X]] +
//     mandatory=true（缺省 false 不收）同吃；minecraft 键求值 MC 兼容。
//   - 返回 nil = jar 不可读（清单缺席不参与闭包，诚实边界保形）。
//   - mcDeclared=NO（缺 minecraft 声明）≠ 不兼容：自动选种仍不收（Task511
//     保形），★Task512 依赖闭包按需拉入（语言适配器/库 jar 家族；装机
//     判例：fabric-language-kotlin 未播 → zoomify「Could not find adapter
//     'kotlin'」GUI 崩溃，Dec 13 latestlog.txt 545-583）。
static NSDictionary *ame512_jarManifest(NSString *jarPath, NSString *mc) {
    NSData *ame512_fabric = ame511_jarEntry(jarPath, @"fabric.mod.json");
    if (ame512_fabric) {
        id ame512_json = [NSJSONSerialization JSONObjectWithData:ame512_fabric options:0 error:nil];
        if (![ame512_json isKindOfClass:[NSDictionary class]]) return nil;
        NSDictionary *ame512_dict = (NSDictionary *)ame512_json;
        NSString *ame512_modId = [ame512_dict[@"id"] isKindOfClass:[NSString class]]
            ? ame512_dict[@"id"] : @"";
        BOOL ame512_declared = NO;
        BOOL ame512_ok = NO;
        NSMutableSet<NSString *> *ame512_deps = [NSMutableSet set];
        id ame512_dep = ame512_dict[@"depends"];
        if ([ame512_dep isKindOfClass:[NSDictionary class]]) {
            for (NSString *ame512_k in ame512_dep) {
                if (![ame512_k isKindOfClass:[NSString class]] || ame512_k.length == 0) continue;
                if ([ame512_k isEqualToString:@"minecraft"]) {
                    ame512_declared = YES;
                    id ame512_v = ame512_dep[ame512_k];
                    NSArray<NSString *> *ame512_ranges = nil;
                    if ([ame512_v isKindOfClass:[NSString class]]) ame512_ranges = @[ame512_v];
                    else if ([ame512_v isKindOfClass:[NSArray class]]) ame512_ranges = ame512_v;
                    for (NSString *ame512_r in ame512_ranges) {
                        if ([ame512_r isKindOfClass:[NSString class]] &&
                            ame511_rangeMatches(ame512_r, mc)) { ame512_ok = YES; break; }
                    }
                } else if (![ame512_envDepKeys() containsObject:ame512_k.lowercaseString]) {
                    [ame512_deps addObject:ame512_k];
                }
            }
        }
        return @{@"modId": ame512_modId, @"mcOK": @(ame512_ok),
                 @"mcDeclared": @(ame512_declared), @"deps": [ame512_deps allObjects]};
    }
    for (NSString *ame512_toml in @[@"META-INF/mods.toml", @"META-INF/neoforge.mods.toml"]) {
        NSData *ame512_d = ame511_jarEntry(jarPath, ame512_toml);
        if (!ame512_d) continue;
        NSString *ame512_text = [[NSString alloc] initWithData:ame512_d encoding:NSUTF8StringEncoding];
        if (!ame512_text) continue;
        NSString *ame512_curDep = nil;
        BOOL ame512_mandatory = NO;
        BOOL ame512_declared = NO;
        BOOL ame512_ok = NO;
        NSMutableSet<NSString *> *ame512_deps = [NSMutableSet set];
        for (NSString *ame512_raw in [ame512_text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
            NSString *ame512_L = [ame512_raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if ([ame512_L hasPrefix:@"[[dependencies."]) {
                NSRange ame512_q1 = [ame512_L rangeOfString:@"."];
                NSRange ame512_q2 = [ame512_L rangeOfString:@"]]" options:NSBackwardsSearch];
                ame512_curDep = (ame512_q1.location != NSNotFound && ame512_q2.location > ame512_q1.location)
                    ? [ame512_L substringWithRange:NSMakeRange(ame512_q1.location + 1,
                                                               ame512_q2.location - ame512_q1.location - 1)] : nil;
                ame512_mandatory = NO;
                continue;
            }
            if ([ame512_L hasPrefix:@"[[mods]]"]) { ame512_curDep = nil; ame512_mandatory = NO; continue; }
            if ([ame512_L hasPrefix:@"modId="]) {
                NSRange ame512_q1 = [ame512_L rangeOfString:@"\""];
                NSRange ame512_q2 = [ame512_L rangeOfString:@"\"" options:NSBackwardsSearch];
                if (ame512_q1.location != NSNotFound && ame512_q2.location > ame512_q1.location) {
                    ame512_curDep = [ame512_L substringWithRange:NSMakeRange(ame512_q1.location + 1,
                                                                           ame512_q2.location - ame512_q1.location - 1)];
                }
                ame512_mandatory = NO;
                continue;
            }
            if ([ame512_L hasPrefix:@"mandatory="]) {
                ame512_mandatory = ([ame512_L rangeOfString:@"true"].location != NSNotFound);
                if (ame512_mandatory && ame512_curDep.length > 0) {
                    if ([ame512_curDep isEqualToString:@"minecraft"]) ame512_declared = YES;
                    else if (![ame512_envDepKeys() containsObject:ame512_curDep.lowercaseString])
                        [ame512_deps addObject:ame512_curDep];
                }
                continue;
            }
            if (ame512_declared && ame512_curDep && [ame512_curDep isEqualToString:@"minecraft"] &&
                [ame512_L hasPrefix:@"versionRange="]) {
                NSRange ame512_q1 = [ame512_L rangeOfString:@"\""];
                NSRange ame512_q2 = [ame512_L rangeOfString:@"\"" options:NSBackwardsSearch];
                if (ame512_q1.location != NSNotFound && ame512_q2.location > ame512_q1.location) {
                    NSString *ame512_r = [ame512_L substringWithRange:NSMakeRange(ame512_q1.location + 1,
                                                                                 ame512_q2.location - ame512_q1.location - 1)];
                    if (ame511_rangeMatches(ame512_r, mc)) ame512_ok = YES;
                }
            }
        }
        if (ame512_declared || ame512_deps.count > 0 || ame512_ok) {
            return @{@"modId": @"", @"mcOK": @(ame512_ok),
                     @"mcDeclared": @(ame512_declared), @"deps": [ame512_deps allObjects]};
        }
    }
    return nil;
}

// jar 声明的 MC 依赖是否兼容目标版本；outModId 供同 modId 去重（声明缺席 = 不兼容不播种）
// ★Task512 改由 ame512_jarManifest 供数（单次解包双消费；语义逐分支保形）
static BOOL ame511_jarSupportsMc(NSString *jarPath, NSString *mc, NSString **outModId) {
    if (mc.length == 0) return NO;
    NSDictionary *ame512_m = ame512_jarManifest(jarPath, mc);
    if (!ame512_m) return NO;
    if (outModId) *outModId = ame512_m[@"modId"];
    return [ame512_m[@"mcOK"] boolValue];
}

// ★Task512 播种源池构建（原 ame511_seedVersionLocalMods 内联逻辑抽出，供
//   v3 迁移复用）：主根 mods（第一优先）+ 同 MC 版本兄弟实例 mods（补缺）。
static NSArray<NSString *> *ame512_seedSources(NSString *verDir, NSString *root, NSString *mc) {
    NSFileManager *ame512_fm = [NSFileManager defaultManager];
    NSMutableArray<NSString *> *ame512_srcs = [NSMutableArray array];
    NSString *ame512_dstReal = [[verDir stringByAppendingPathComponent:@"mods"] stringByResolvingSymlinksInPath];
    NSString *ame512_pool = [[root stringByAppendingPathComponent:@"mods"] stringByResolvingSymlinksInPath];
    if (ame512_pool.length > 0 && [ame512_fm fileExistsAtPath:ame512_pool] &&
        ![ame512_pool isEqualToString:ame512_dstReal]) {
        [ame512_srcs addObject:ame512_pool];
    }
    NSString *ame512_versionsDir = [[root stringByAppendingPathComponent:@"versions"] stringByResolvingSymlinksInPath];
    for (NSString *ame512_sib in [ame512_fm contentsOfDirectoryAtPath:ame512_versionsDir error:nil]) {
        if ([ame512_sib isEqualToString:verDir.lastPathComponent]) continue;
        NSString *ame512_sibMods = [ame512_versionsDir stringByAppendingPathComponent:
            [NSString stringWithFormat:@"%@/mods", ame512_sib]];
        NSString *ame512_sibReal = [ame512_sibMods stringByResolvingSymlinksInPath];
        if ([ame512_sibReal isEqualToString:ame512_dstReal]) continue;
        if (![ame512_fm fileExistsAtPath:ame512_sibReal]) continue;
        NSString *ame512_sibMc = ame511_mcVersionFromVersionDir(
            [ame512_versionsDir stringByAppendingPathComponent:ame512_sib]);
        if (ame512_sibMc.length == 0 || ![ame512_sibMc isEqualToString:mc]) continue;
        if (![ame512_srcs containsObject:ame512_sibReal]) [ame512_srcs addObject:ame512_sibReal];
    }
    return [ame512_srcs copy];
}

// ★Task512 依赖闭包选种（「Could not find adapter 'kotlin'」判例根修）：
//   选种 = MC 兼容 jar 起点 + depends 闭包不动点——依赖 modId 池内有可满足
//   提供者 → 拉入（缺 minecraft 声明的库 jar 放行；声明不兼容拒入）；池内
//   无提供者 → 依赖者本体剔除（绝不播「带死依赖」的 jar = GUI 崩溃预防）。
//   环境键（ame512_envDepKeys）豁免；自依赖（modId = 自身）视同满足。
//   inv 条目 = @{path,name,src,modId,mcOK,mcDeclared,deps}；返回 plan 条目
//   @{path,name,src,modId,closure}（source 序保形 = 池优先先到先得）。
static NSArray<NSDictionary *> *ame512_dependencyClosedPlan(NSArray<NSDictionary *> *inv) {
    NSSet<NSString *> *ame512_env = ame512_envDepKeys();
    NSMutableDictionary<NSString *, NSNumber *> *ame512_prov = [NSMutableDictionary dictionary];
    for (NSUInteger ame512_i = 0; ame512_i < inv.count; ame512_i++) {
        NSString *ame512_id = inv[ame512_i][@"modId"];
        if ([ame512_id isKindOfClass:[NSString class]] && ame512_id.length > 0 &&
            ame512_prov[ame512_id.lowercaseString] == nil) {
            ame512_prov[ame512_id.lowercaseString] = @(ame512_i);
        }
    }
    NSMutableIndexSet *ame512_sel = [NSMutableIndexSet indexSet];
    NSMutableIndexSet *ame512_base = [NSMutableIndexSet indexSet];
    for (NSUInteger ame512_i = 0; ame512_i < inv.count; ame512_i++) {
        if ([inv[ame512_i][@"mcOK"] boolValue]) {
            [ame512_sel addIndex:ame512_i];
            [ame512_base addIndex:ame512_i];
        }
    }
    NSMutableIndexSet *ame512_banned = [NSMutableIndexSet indexSet];
    for (int ame512_iter = 0; ame512_iter < 8; ame512_iter++) {
        __block BOOL ame512_changed = NO;
        NSIndexSet *ame512_snapshot = [ame512_sel copy];
        [ame512_snapshot enumerateIndexesUsingBlock:^(NSUInteger ame512_i, BOOL *ame512_stop) {
            for (NSString *ame512_dep in inv[ame512_i][@"deps"]) {
                if (![ame512_dep isKindOfClass:[NSString class]] || ame512_dep.length == 0) continue;
                if ([ame512_env containsObject:ame512_dep.lowercaseString]) continue;
                NSNumber *ame512_pj = ame512_prov[ame512_dep.lowercaseString];
                BOOL ame512_sat = NO;
                if (ame512_pj) {
                    NSUInteger ame512_j = ame512_pj.unsignedIntegerValue;
                    if (ame512_j == ame512_i) {
                        ame512_sat = YES;   // 自依赖视同满足
                    } else if (![ame512_banned containsIndex:ame512_j]) {
                        if ([ame512_sel containsIndex:ame512_j]) {
                            ame512_sat = YES;
                        } else if ([inv[ame512_j][@"mcOK"] boolValue] ||
                                   ![inv[ame512_j][@"mcDeclared"] boolValue]) {
                            [ame512_sel addIndex:ame512_j];
                            NSLog(@"[Task512] seed closure: %@ provides '%@' (depended by %@%@)",
                                  inv[ame512_j][@"name"], ame512_dep, inv[ame512_i][@"name"],
                                  [inv[ame512_j][@"mcDeclared"] boolValue]
                                      ? @"" : @" -- no MC declaration, library pass");
                            ame512_sat = YES;
                            ame512_changed = YES;
                        }
                    }
                }
                if (!ame512_sat) {
                    NSLog(@"[Task512] seed exclude: %@ requires '%@' -- no satisfiable provider in pool (jar left out, game-side dep crash prevented)",
                          inv[ame512_i][@"name"], ame512_dep);
                    [ame512_sel removeIndex:ame512_i];
                    [ame512_banned addIndex:ame512_i];
                    ame512_changed = YES;
                    *ame512_stop = YES;
                }
            }
        }];
        if (!ame512_changed) break;
    }
    NSMutableArray<NSDictionary *> *ame512_plan = [NSMutableArray array];
    [ame512_sel enumerateIndexesUsingBlock:^(NSUInteger ame512_i, BOOL *ame512_stop) {
        [ame512_plan addObject:@{@"path": inv[ame512_i][@"path"], @"name": inv[ame512_i][@"name"],
                                 @"src": inv[ame512_i][@"src"], @"modId": inv[ame512_i][@"modId"],
                                 @"closure": @(![ame512_base containsIndex:ame512_i])}];
    }];
    return [ame512_plan copy];
}

// 版本感知 mods 播种（★Task511 面 + ★Task512 依赖闭包核）：源池 = 主根 mods
// （第一优先）+ 同 MC 版本兄弟实例 mods（补缺，ame512_seedSources）；选种 =
// MC 兼容起点 + depends 闭包（ame512_dependencyClosedPlan）。
static NSInteger ame511_seedVersionLocalMods(NSString *verDir, NSString *root) {
    NSFileManager *ame511_fm = [NSFileManager defaultManager];
    NSString *ame511_mc = ame511_mcVersionFromVersionDir(verDir);
    if (ame511_mc.length == 0) return 0;
    NSString *ame511_dst = [verDir stringByAppendingPathComponent:@"mods"];
    if (![ame511_fm fileExistsAtPath:ame511_dst]) {
        [ame511_fm createDirectoryAtPath:ame511_dst withIntermediateDirectories:YES attributes:nil error:nil];
    }
    NSArray<NSString *> *ame512_srcs = ame512_seedSources(verDir, root, ame511_mc);
    NSString *ame511_pool = [[root stringByAppendingPathComponent:@"mods"] stringByResolvingSymlinksInPath];
    // ★Task512 清单盘点（同名先到先得保形；清单不可读 jar 不参与闭包）
    NSMutableArray<NSDictionary *> *ame512_inv = [NSMutableArray array];
    NSMutableSet<NSString *> *ame512_names = [NSMutableSet set];
    for (NSString *ame511_src in ame512_srcs) {
        NSString *ame511_srcLabel = [ame511_src isEqualToString:ame511_pool] ? @"pool" : @"sibling";
        for (NSString *ame511_f in [ame511_fm contentsOfDirectoryAtPath:ame511_src error:nil]) {
            if (!([ame511_f hasSuffix:@".jar"] || [ame511_f hasSuffix:@".jar.disabled"])) continue;
            NSString *ame511_key = ame511_f.lowercaseString;
            if ([ame512_names containsObject:ame511_key]) continue;
            [ame512_names addObject:ame511_key];
            NSString *ame511_from = [ame511_src stringByAppendingPathComponent:ame511_f];
            NSDictionary *ame512_m = ame512_jarManifest(ame511_from, ame511_mc);
            if (!ame512_m) continue;
            [ame512_inv addObject:@{@"path": ame511_from, @"name": ame511_f, @"src": ame511_srcLabel,
                                    @"modId": ame512_m[@"modId"], @"mcOK": ame512_m[@"mcOK"],
                                    @"mcDeclared": ame512_m[@"mcDeclared"], @"deps": ame512_m[@"deps"]}];
        }
    }
    NSArray<NSDictionary *> *ame512_plan = ame512_dependencyClosedPlan(ame512_inv);
    // 播种（dst 在位 skip 保形 + 同 modId 去重保形：闭包拉入者与起点撞 id
    //   时先到先得，Task511 判例日志保形）
    NSMutableSet<NSString *> *ame511_takenIds = [NSMutableSet set];
    NSInteger ame511_n = 0;
    for (NSDictionary *ame512_p in ame512_plan) {
        NSString *ame511_f = ame512_p[@"name"];
        NSString *ame511_to = [ame511_dst stringByAppendingPathComponent:ame511_f];
        if ([ame511_fm fileExistsAtPath:ame511_to]) continue;
        NSString *ame512_mid = ame512_p[@"modId"];
        if ([ame512_mid isKindOfClass:[NSString class]] && ame512_mid.length > 0) {
            NSString *ame511_idKey = ame512_mid.lowercaseString;
            if ([ame511_takenIds containsObject:ame511_idKey]) {
                NSLog(@"[Task511] seed skip duplicate modId '%@': %@ (first jar already seeded)",
                      ame512_mid, ame511_f);
                continue;
            }
            [ame511_takenIds addObject:ame511_idKey];
        }
        if (ame499_cloneOrCopy(ame512_p[@"path"], ame511_to)) {
            ame511_n++;
            NSLog(@"[Task512] seed jar: %@ (mc=%@ from %@%@)", ame511_f, ame511_mc,
                  ame512_p[@"src"], [ame512_p[@"closure"] boolValue] ? @", closure" : @"");
        }
    }
    return ame511_n;
}

// ★Task512 v3 迁移原语（mods_v2 代无闭包坏面在盘修复）：①闭包补种（复用
//   ame511_seedVersionLocalMods——dst 在位 skip = 只补缺席提供者，绝不覆盖）；
//   ②不可满足修剪不动点（≤3 轮）：dst 内池名克隆 jar 依赖终检不可满足 →
//   .jar.disabled（可逆、可见；用户手置 jar 名不在池 = 绝不动）。返回修复
//   操作数。
static NSInteger ame512_closureRepairVersionMods(NSString *verDir, NSString *root) {
    NSFileManager *ame512_fm = [NSFileManager defaultManager];
    NSInteger ame512_ops = 0;
    ame512_ops += ame511_seedVersionLocalMods(verDir, root);   // ①补种（闭包核复用）
    NSString *ame511_mc = ame511_mcVersionFromVersionDir(verDir);
    if (ame511_mc.length == 0) return ame512_ops;
    NSString *ame512_dst = [verDir stringByAppendingPathComponent:@"mods"];
    NSArray<NSString *> *ame512_srcs = ame512_seedSources(verDir, root, ame511_mc);
    // 池名清单（修剪守卫：只动我们自己克隆过的 jar）
    NSMutableSet<NSString *> *ame512_poolNames = [NSMutableSet set];
    for (NSString *ame512_src in ame512_srcs) {
        for (NSString *ame512_f in [ame512_fm contentsOfDirectoryAtPath:ame512_src error:nil]) {
            if ([ame512_f hasSuffix:@".jar"] || [ame512_f hasSuffix:@".jar.disabled"]) {
                [ame512_poolNames addObject:ame512_f.lowercaseString];
            }
        }
    }
    for (int ame512_round = 0; ame512_round < 3; ame512_round++) {
        BOOL ame512_changed = NO;
        // dst 在盘 .jar 清单（disabled 不充当提供者）
        NSMutableDictionary<NSString *, NSDictionary *> *ame512_dstInv = [NSMutableDictionary dictionary];
        NSMutableSet<NSString *> *ame512_ids = [NSMutableSet set];
        for (NSString *ame512_f in [ame512_fm contentsOfDirectoryAtPath:ame512_dst error:nil]) {
            if (![ame512_f hasSuffix:@".jar"]) continue;
            NSDictionary *ame512_m = ame512_jarManifest([ame512_dst stringByAppendingPathComponent:ame512_f], ame511_mc);
            if (!ame512_m) continue;
            ame512_dstInv[ame512_f] = ame512_m;
            NSString *ame512_id = ame512_m[@"modId"];
            if ([ame512_id isKindOfClass:[NSString class]] && ame512_id.length > 0) {
                [ame512_ids addObject:ame512_id.lowercaseString];
            }
        }
        for (NSString *ame512_f in [ame512_dstInv.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
            NSDictionary *ame512_m = ame512_dstInv[ame512_f];
            NSString *ame512_badDep = nil;
            for (NSString *ame512_dep in ame512_m[@"deps"]) {
                if (![ame512_dep isKindOfClass:[NSString class]]) continue;
                if ([ame512_envDepKeys() containsObject:ame512_dep.lowercaseString]) continue;
                if (![ame512_ids containsObject:ame512_dep.lowercaseString]) { ame512_badDep = ame512_dep; break; }
            }
            if (!ame512_badDep) continue;
            if (![ame512_poolNames containsObject:ame512_f.lowercaseString]) continue;   // 用户手置不碰
            NSString *ame512_to = [ame512_dst stringByAppendingPathComponent:
                [NSString stringWithFormat:@"%@.disabled", ame512_f]];
            if ([ame512_fm moveItemAtPath:[ame512_dst stringByAppendingPathComponent:ame512_f]
                                      toPath:ame512_to error:nil]) {
                NSLog(@"[Task512] seed prune: %@ (dep '%@' unsatisfiable) -> .jar.disabled",
                      ame512_f, ame512_badDep);
                ame512_ops++;
                ame512_changed = YES;
            }
        }
        if (!ame512_changed) break;
    }
    return ame512_ops;
}

static NSInteger ame499_seedStep(NSString *verDir, NSString *root) {
    NSFileManager *ame499_fm = [NSFileManager defaultManager];
    NSInteger ame499_seeded = 0;
    NSInteger ame510_narrowed = 0;
    for (NSString *ame499_item in ame499_payloadDirs()) {
        NSString *ame499_verItem = [verDir stringByAppendingPathComponent:ame499_item];
        // ★Task510/511 版本局部 payload：shaderpacks 收窄保形（结构位照建，绝不跨
        //   版本克隆）；mods 升级为【版本感知播种】（同 MC 版本池 jar 恢复，跨版本
        //   仍结构性排除，见 Task511 判例链注释）。
        if ([ame499_noSeedDirs() containsObject:ame499_item]) {
            if ([ame499_item isEqualToString:@"mods"]) {
                BOOL ame511_isDir = NO;
                BOOL ame511_exists = [ame499_fm fileExistsAtPath:ame499_verItem isDirectory:&ame511_isDir] && ame511_isDir;
                BOOL ame511_empty = ame511_exists &&
                    [ame499_fm contentsOfDirectoryAtPath:ame499_verItem error:nil].count == 0;
                // ★Task512 v3 台账：v2 代播种无依赖闭包（zoomify 播进而 kotlin 语言
                //   适配器缺席 = GUI 崩溃家族，Dec 13 装机 f205407 latestlog.txt
                //   545-583 实锤）→ v3 换代 = 一次性闭包修复（ame512_closureRepair
                //   VersionMods：补缺席提供者 + 不可满足池名克隆置 .disabled）。
                //   v3 在位后语义与 v2 保形（清空绝不复活）。
                NSString *ame512_v3 = [verDir stringByAppendingPathComponent:
                    @".ame499_seeded/mods_v3"];
                BOOL ame512_v3Armed = [ame499_fm fileExistsAtPath:ame512_v3];
                if (ame511_exists && !ame511_empty) {
                    ame499_writeSeedMarker(verDir, ame499_item);   // 真实数据在位（一代台账补记）
                    ame499_writeSeedMarker(verDir, @"mods_v2");    // v2 语义：有数据 = 已种
                    if (!ame512_v3Armed) {
                        NSInteger ame512_ops = ame512_closureRepairVersionMods(verDir, root);
                        ame499_writeSeedMarker(verDir, @"mods_v3");
                        NSLog(@"[Task512] mods_v3 dependency-closure migration: ops=%ld (versions/%@/mods; add missing providers + prune unsatisfiable pool clones)",
                              (long)ame512_ops, [verDir lastPathComponent]);
                    }
                    continue;
                }
                NSString *ame511_v2 = [verDir stringByAppendingPathComponent:
                    @".ame499_seeded/mods_v2"];
                if ([ame499_fm fileExistsAtPath:ame511_v2]) {
                    ame499_writeSeedMarker(verDir, ame499_item);   // 旧台账补齐（幂等）
                    if (!ame512_v3Armed) ame499_writeSeedMarker(verDir, @"mods_v3");   // ★Task512 清空面 v3 补账（清空不复活保形）
                    continue;   // v2 台账在位 = 本代已播过 / 用户主动清空 → 绝不复活
                }
                if (!ame511_exists) {
                    [ame499_fm createDirectoryAtPath:ame499_verItem
                                          withIntermediateDirectories:YES attributes:nil error:nil];
                }
                NSInteger ame511_n = ame511_seedVersionLocalMods(verDir, root);
                ame499_writeSeedMarker(verDir, @"mods_v2");
                ame499_writeSeedMarker(verDir, @"mods_v3");   // ★Task512 v3 换代记账
                ame499_writeSeedMarker(verDir, ame499_item);
                if (ame511_n > 0) ame499_seeded += ame511_n;
                NSLog(@"[Task511] version-aware mods seed: %ld compatible jar(s) -> versions/%@/mods (pool + same-MC siblings; cross-version excluded; mods_v2 marker armed)",
                      (long)ame511_n, [verDir lastPathComponent]);
                continue;
            }
            if (![ame499_fm fileExistsAtPath:ame499_verItem]) {
                [ame499_fm createDirectoryAtPath:ame499_verItem
                                      withIntermediateDirectories:YES attributes:nil error:nil];
                ame510_narrowed++;
            }
            ame499_writeSeedMarker(verDir, ame499_item);   // 首见即落台账（补种窗口关闭）
            continue;
        }
        if ([ame499_fm fileExistsAtPath:ame499_verItem]) {
            // ★Task506：存在且为空目录且源非空 → 合并补种（绝不覆盖已有条目）
            //   ★Task507：台账门——在位台账 = 用户主动清空的隔离版本，绝不复活；
            //   缺席台账 = 旧代搁浅，补种一次 + 落台账。
            BOOL isDir = NO;
            [ame499_fm fileExistsAtPath:ame499_verItem isDirectory:&isDir];
            BOOL ame507_empty = isDir &&
                [ame499_fm contentsOfDirectoryAtPath:ame499_verItem error:nil].count == 0;
            if (isDir && !ame507_empty) {
                ame499_writeSeedMarker(verDir, ame499_item);   // 非空真实数据 = 补记台账（幂等）
            } else if (ame507_empty &&
                       ame499_dirExistsNonEmpty([root stringByAppendingPathComponent:ame499_item])) {
                NSString *ame507_marker = [verDir stringByAppendingPathComponent:
                    [NSString stringWithFormat:@".ame499_seeded/%@", ame499_item]];
                if ([ame499_fm fileExistsAtPath:ame507_marker]) {
                    NSLog(@"[Task507] isolation seed skip (user-emptied, marker present): versions/%@/%@",
                          [verDir lastPathComponent], ame499_item);
                } else {
                    if (ame499_mergeTree([root stringByAppendingPathComponent:ame499_item], ame499_verItem)) {
                        ame499_seeded++;
                        ame499_writeSeedMarker(verDir, ame499_item);
                    }
                }
            }
            continue; // 已存在非空目录绝不覆盖
        }
        NSString *ame499_src = [root stringByAppendingPathComponent:ame499_item];
        BOOL ame499_isDir = NO;
        if (![ame499_fm fileExistsAtPath:ame499_src isDirectory:&ame499_isDir] || !ame499_isDir) continue;
        if (ame499_cloneOrCopy(ame499_src, ame499_verItem)) {
            ame499_seeded++;
            ame499_writeSeedMarker(verDir, ame499_item);   // 首播即落台账
        }
    }
    if (ame510_narrowed > 0) {
        NSLog(@"[Task510] isolation seed narrowed: %ld version-local payload dir(s) left CLEAN in versions/%@ (mods/shaderpacks no cross-version copy; userdata rescue unchanged)",
              (long)ame510_narrowed, [verDir lastPathComponent]);
    }
    for (NSString *ame499_item in ame499_payloadFiles()) {
        NSString *ame499_verItem = [verDir stringByAppendingPathComponent:ame499_item];
        if ([ame499_fm fileExistsAtPath:ame499_verItem]) continue;        // 已存在绝不覆盖
        NSString *ame499_src = [root stringByAppendingPathComponent:ame499_item];
        if (![ame499_fm fileExistsAtPath:ame499_src]) continue;
        if (ame499_cloneOrCopy(ame499_src, ame499_verItem)) ame499_seeded++;
    }
    return ame499_seeded;
}

+ (BOOL)ame499_isolationActiveForVersion:(NSString *)vid {
    if (vid.length == 0 || [vid hasPrefix:@"latest-"]) return NO;
    if ([vid rangeOfString:@"/"].location != NSNotFound) return NO;       // 路径穿透防御
    NSFileManager *ame499_fm = [NSFileManager defaultManager];
    NSString *ame499_verDir = [self versionPathForVersion:vid];
    BOOL ame499_isDir = NO;
    // 幽灵版本/未装版本不建影子（防 .prisma_isolated 垃圾目录累积）
    if (![ame499_fm fileExistsAtPath:ame499_verDir isDirectory:&ame499_isDir] || !ame499_isDir) return NO;
    return [self isIsolationForVersion:vid];
}

+ (NSString *)ame499_isolatedShadowRootForVersion:(NSString *)vid root:(NSString *)root {
    if (vid.length == 0 || root.length == 0) return root ?: @"";
    return [[root stringByAppendingPathComponent:@".prisma_isolated"]
        stringByAppendingPathComponent:vid];
}

+ (NSString *)ame499_prepareIsolatedShadowForVersion:(NSString *)vid root:(NSString *)root {
    if (vid.length == 0 || root.length == 0) return [self gameHome];
    NSFileManager *ame499_fm = [NSFileManager defaultManager];
    NSString *ame499_shadow = [self ame499_isolatedShadowRootForVersion:vid root:root];
    BOOL ame499_fresh = ![ame499_fm fileExistsAtPath:ame499_shadow];
    for (NSString *ame499_dir in @[
            [root stringByAppendingPathComponent:@".prisma_isolated"], ame499_shadow]) {
        if (![ame499_fm fileExistsAtPath:ame499_dir]) {
            [ame499_fm createDirectoryAtPath:ame499_dir withIntermediateDirectories:YES
                                  attributes:nil error:nil];
        }
    }
    // ★Task506：步骤①播种已迁出本函数——本函数收窄为纯结构（幂等轻量建链）。
    //   mclo.gs/eIVBKcO 判例：clonefile 跨卷失败时 copyItemAtPath 深拷贝 saves/
    //   screenshots（GB 级）在主线程 gameDirForProfile 内直跑 = 点模组页冻结
    //   ~1min（与模组数无关）。播种改经 ame506 串行种子队列（UI 路径异步入队、
    //   启动路径 dispatch_sync 排空），空目录补种语义见 ame499_seedStep 扩口。
    //   ① 播种（缺项才播；已存在绝不覆盖；clonefile 同卷秒级）—— 已迁移
    // ② 桥接三件（目标先确保存在 = 悬空链接零容忍）
    for (NSString *ame499_item in ame499_bridgeDirs()) {
        NSString *ame499_target = [root stringByAppendingPathComponent:ame499_item];
        BOOL ame499_isDir = NO;
        if (![ame499_fm fileExistsAtPath:ame499_target isDirectory:&ame499_isDir]) {
            [ame499_fm createDirectoryAtPath:ame499_target withIntermediateDirectories:YES
                                  attributes:nil error:nil];
        }
        ame499_ensureSymlink([ame499_shadow stringByAppendingPathComponent:ame499_item],
                             ame499_target);
    }
    // ③ 版本轴 payload（版本夹即 .minecraft；确保版本目录目标存在后建链）
    NSString *ame499_verDir = [root stringByAppendingPathComponent:
        [NSString stringWithFormat:@"versions/%@", vid]];
    for (NSString *ame499_item in ame499_payloadDirs()) {
        NSString *ame499_verItem = [ame499_verDir stringByAppendingPathComponent:ame499_item];
        BOOL ame499_isDir = NO;
        if (![ame499_fm fileExistsAtPath:ame499_verItem isDirectory:&ame499_isDir] || !ame499_isDir) {
            [ame499_fm createDirectoryAtPath:ame499_verItem withIntermediateDirectories:YES
                                  attributes:nil error:nil];
        }
        ame499_ensureSymlink([ame499_shadow stringByAppendingPathComponent:ame499_item],
                             ame499_verItem);
    }
    // ④ 本地真实目录（每版本会话日志/崩清报告）
    for (NSString *ame499_item in ame499_localDirs()) {
        NSString *ame499_local = [ame499_shadow stringByAppendingPathComponent:ame499_item];
        if (![ame499_fm fileExistsAtPath:ame499_local]) {
            [ame499_fm createDirectoryAtPath:ame499_local withIntermediateDirectories:YES
                                  attributes:nil error:nil];
        }
    }
    if (ame499_fresh) {
        NSLog(@"[Task499] isolated shadow created: %@ (vid=%@, seed=queued-Task506)",
              ame499_shadow, vid);
    }
    return ame499_shadow;
}

// ---------------------------------------------------------------------------
// ★Task506：串行种子队列（播种出主线程的唯一通道）
//   - UI 路径（gameDirForProfile）：ame499_enqueueSeedForVersion 异步入队，
//     per-vid 去重 = 一次页面往返只播一次，重复 gameDirForProfile 调用零开销；
//   - 启动路径（JavaLauncher Task499 块）：ame499_seedNowBlockingForVersion
//     dispatch_sync 排空队列（含先前 UI 入队项）后再播本版本 → 游戏启动前
//     payload 必齐，且与后台播种互斥零竞态；
//   - 队列串行 = 两路播种天然互斥，seedStep 幂等（缺项才播 + 空目录合并补种）。
// ---------------------------------------------------------------------------
static dispatch_queue_t ame499_seedQueue(void) {
    static dispatch_queue_t ame506_q;
    static dispatch_once_t ame506_once;
    dispatch_once(&ame506_once, ^{
        ame506_q = dispatch_queue_create("ame.zl2gamepath.seed506", DISPATCH_QUEUE_SERIAL);
    });
    return ame506_q;
}

static NSMutableSet<NSString *> *ame499_seedRequestedSet(void) {
    static NSMutableSet<NSString *> *ame506_requested;
    static dispatch_once_t ame506_once;
    dispatch_once(&ame506_once, ^{ ame506_requested = [NSMutableSet set]; });
    return ame506_requested;
}

+ (void)ame499_enqueueSeedForVersion:(NSString *)vid root:(NSString *)root {
    if (vid.length == 0 || root.length == 0) return;
    NSMutableSet<NSString *> *ame506_requested = ame499_seedRequestedSet();
    @synchronized (ame506_requested) {
        if ([ame506_requested containsObject:vid]) return;   // per-vid 去重
        [ame506_requested addObject:vid];
    }
    dispatch_async(ame499_seedQueue(), ^{
        NSString *ame506_verDir = [root stringByAppendingPathComponent:
            [NSString stringWithFormat:@"versions/%@", vid]];
        NSInteger ame506_seeded = ame499_seedStep(ame506_verDir, root);
        if (ame506_seeded > 0) {
            NSLog(@"[Task506] isolation seed(async): %ld payload item(s) -> versions/%@",
                  (long)ame506_seeded, vid);
        }
    });
}

+ (void)ame499_seedNowBlockingForVersion:(NSString *)vid root:(NSString *)root {
    if (vid.length == 0 || root.length == 0) return;
    NSMutableSet<NSString *> *ame506_requested = ame499_seedRequestedSet();
    dispatch_sync(ame499_seedQueue(), ^{
        @synchronized (ame506_requested) { [ame506_requested addObject:vid]; }
        NSString *ame506_verDir = [root stringByAppendingPathComponent:
            [NSString stringWithFormat:@"versions/%@", vid]];
        NSInteger ame506_seeded = ame499_seedStep(ame506_verDir, root);
        NSLog(@"[Task506] isolation seed(blocking, launch): %ld payload item(s) -> versions/%@",
              (long)ame506_seeded, vid);
    });
}

+ (void)ame499_seedIsolatedPayloadForVersion:(NSString *)vid root:(NSString *)root {
    // Task506 兼容门面：直调旧 API 的调用点收口为阻塞队列播种（语义升级）。
    [self ame499_seedNowBlockingForVersion:vid root:root];
}

+ (BOOL)ame499_isShadowPath:(NSString *)path {
    if (path.length == 0) return NO;
    NSString *ame499_std = [path stringByStandardizingPath];
    NSString *ame499_base = [[self gameHome] stringByAppendingPathComponent:@".prisma_isolated"];
    return [ame499_std hasPrefix:ame499_std.length ? [ame499_base stringByAppendingString:@"/"] : ame499_base];
}

@end
