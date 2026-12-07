// ZL2GamePath.m —— ★Task473: ZL2 版本隔离系统移植（上游 b6310dd 同构）

#import "ZL2GamePath.h"
#import "PLProfiles.h"
#import "LauncherPreferences.h"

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
    // ★Task496：读侧换真键路径 internal.versionIsolation（注册嵌套面，
    //   Task473 裸键版恒 miss = 隔离判定恒 NO 的静默病灶；设置页开关行
    //   同款修复互指；默认值 @YES 用户钦定"默认开启"）。
    return getPrefBool(@"internal.versionIsolation");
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
    // ③ 主游戏根（共享根）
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
    // ★Task484：整合包导入仍落 isolationType 配置（版本元数据，供版本页
    //   展示），但启动链已不再消费（gameDirForVersion 恒主根）——payload
    //   统一落单一真实根（POJAV_HOME/minecraft）。
    if (vid.length == 0) return;
    if ([self isolationTypeForVersion:vid] == ZL2IsolationEnable) return; // 幂等
    [self ame473_setIsolationType:ZL2IsolationEnable forVersion:vid];
}

@end
