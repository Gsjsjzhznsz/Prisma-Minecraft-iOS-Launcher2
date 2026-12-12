// ZL2GamePath.m —— ★Task473: ZL2 版本隔离系统移植（上游 b6310dd 同构）
// ★Task499: 影子根隔离（symlink 桥）——隔离消费链复活（Task484 退役的反面收口）

#import "ZL2GamePath.h"
#import "PLProfiles.h"
#import "LauncherPreferences.h"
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
        && ![self isIsolationFormGameDir:ame473_gd]) {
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

static NSInteger ame499_seedStep(NSString *verDir, NSString *root) {
    NSFileManager *ame499_fm = [NSFileManager defaultManager];
    NSInteger ame499_seeded = 0;
    NSInteger ame510_narrowed = 0;
    for (NSString *ame499_item in ame499_payloadDirs()) {
        NSString *ame499_verItem = [verDir stringByAppendingPathComponent:ame499_item];
        // ★Task510 版本局部 payload 收窄：mods/shaderpacks 只保结构位，绝不
        //   跨版本克隆/合并（空目录 = 干净隔离实例的诚实起点）。
        if ([ame499_noSeedDirs() containsObject:ame499_item]) {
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
