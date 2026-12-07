//
//  PLProfiles.m
//  Amethyst
//
//  Profile manager with JSON-safe save
//

#import "LauncherPreferences.h"
#import "PLProfiles.h"
#import "ZL2GamePath.h"          // ★Task494（P2-2 校验链同源）：ame353 绝对展开/祖先链命中经容器重托管收敛
#import "utils.h"
#import "ModLoaderIconHelper.h"   // ★Task428：AUTO 档 loader 标记判据（detectLoaderFromVersionId）
#import <UIKit/UIKit.h>           // ★Task428：共享迁移确认流（UIAlertController；宿主 = 本模型类——页面间零直连纪律）
#include <string.h>               // ★Task428：zip 快照写器 memset

static PLProfiles* current;

// ★ Task353：进程内“最后已知完好注册表”路径锚——读成功才记录；
//   initWithCurrentInstance 读失守时优先回读该锚（零写入），防启动期版本根
//   对齐窗口内 updateCurrent 把出厂注册表误写进无注册表的实例根（病历见
//   initWithCurrentInstance 注）。仅进程内生命周期，冷启动无锚走原语义。
static NSString *_ame353_registryLastGoodPath = nil;

// ---------------------------------------------------------------------------
// ★Task428：本节 C 助手（文件级；zip 快照写器专用）——小端写入 / DOS
// 时间戳 / CRC32（zlib 链式语义兼容：初值 0、返回值可直接续传；表驱动
// poly 0xEDB88320，零链接期依赖）。文件属性一律 NSFileSize/
// NSFileModificationDate 下标取值（main.m CI 判例：属性点语法在部分编译
// 单元不可见）。
// ---------------------------------------------------------------------------
static void ame428_put16(uint8_t *p, uint16_t v) {
    p[0] = (uint8_t)(v & 0xff); p[1] = (uint8_t)(v >> 8);
}
static void ame428_put32(uint8_t *p, uint32_t v) {
    p[0] = (uint8_t)(v & 0xff); p[1] = (uint8_t)((v >> 8) & 0xff);
    p[2] = (uint8_t)((v >> 16) & 0xff); p[3] = (uint8_t)((v >> 24) & 0xff);
}
static uint32_t ame428_crc32(uint32_t crc, const void *buf, unsigned len) {
    static uint32_t ame428_tab[256];
    static dispatch_once_t ame428_once;
    dispatch_once(&ame428_once, ^{
        for (unsigned ame428_n = 0; ame428_n < 256; ame428_n++) {
            uint32_t ame428_c = (uint32_t)ame428_n;
            for (int ame428_k = 0; ame428_k < 8; ame428_k++) {
                ame428_c = (ame428_c & 1) ? (0xEDB88320u ^ (ame428_c >> 1)) : (ame428_c >> 1);
            }
            ame428_tab[ame428_n] = ame428_c;
        }
    });
    crc = crc ^ 0xFFFFFFFFu;
    const uint8_t *ame428_b = (const uint8_t *)buf;
    while (len--) crc = ame428_tab[(crc ^ *ame428_b++) & 0xff] ^ (crc >> 8);
    return crc ^ 0xFFFFFFFFu;
}
static void ame428_dosDateTime(NSDate *when, uint16_t *outTime, uint16_t *outDate) {
    if (!outTime || !outDate) return;
    NSCalendar *ame428_cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    NSDateComponents *ame428_c = [ame428_cal components:
        (NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay |
         NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond)
        fromDate:(when ?: [NSDate date])];
    if (!ame428_c) { *outTime = 0; *outDate = (1 << 21) | (1 << 16) | 1; return; }
    NSInteger ame428_year = ame428_c.year < 1980 ? 1980 : (ame428_c.year > 2107 ? 2107 : ame428_c.year);
    *outDate = (uint16_t)(((ame428_year - 1980) << 9)
        | ((ame428_c.month ?: 1) << 5) | (ame428_c.day ?: 1));
    *outTime = (uint16_t)(((ame428_c.hour ?: 0) << 11)
        | ((ame428_c.minute ?: 0) << 5) | (((ame428_c.second ?: 0) / 2) & 0x1f));
}

@interface PLProfiles()
// ---------------------------------------------------------------------------
// ★Task428（1.3）：主页有效性判定——扫描口径轻量子集。
// 「存在且可解析」= 在列（版本列表同判据）。路径序（Task351/255/256 原序
// 保留，仅把 fileExists 收紧为 parseable）：
//   ① latest 别名恒有效（在线解析下载流，Task351 原语义）；
//   ② profile 自身 gameDir 根（版本隔离/自定义实例的版本实体在自己根）；
//   ③ 现役根（GAME_DIR = instances/<当前实例>）；
//   ④ POJAV_HOME 旧布局兜底（仅当主根来自 GAME_DIR）。
// 宿主 = 本模型类：ZL2Home 与版本页共用，页面间零直连（ZL2Home 文件头
// Task323 判例纪律）。
// ---------------------------------------------------------------------------
+ (BOOL)ame428_jsonManifestParsesAtPath:(NSString *)path;   // ★Task472 回植修正：类扩展=原型声明（r2：实现误植 @interface 块 CI 实锚 PLProfiles.m:81）
- (void)ame491_registryHygiene;   // ★Task491：注册表卫生自愈（updateCurrent 调用；类扩展前置声明防声明域盲区）

@end

@implementation PLProfiles

+ (BOOL)ame428_jsonManifestParsesAtPath:(NSString *)path {
    if (path.length == 0) return NO;
    if (![NSFileManager.defaultManager fileExistsAtPath:path]) return NO;
    NSMutableDictionary *ame428_parsed = parseJSONFromFile(path);
    return [ame428_parsed isKindOfClass:[NSDictionary class]] && !ame428_parsed[@"NSErrorObject"];
}

+ (id)defaultProfiles {
    return @{
        @"profiles": @{
            @"(Default)": @{
                @"name": @"(Default)",
                @"lastVersionId": @"latest-release"
            }
        },
        @"selectedProfile": @"(Default)"
    }.mutableCopy;
}

+ (PLProfiles *)current {
    // ★ Task274-h S3：单例创建/整体替换本身收进类锁——两线程同见 nil 会双建实例
    // （后建者胜，先建实例上未落盘的写全部丢失）。updateCurrent 供会话中重载
    // （AI 安装流等），原子性同样由类锁保证。锁序：类锁 → 实例锁（init 内 save），
    // 实例方法从不回调 +current/+updateCurrent，无环。
    @synchronized (self) {
        if (!current) {
            [self updateCurrent];
        }
        return current;
    }
}

+ (void)updateCurrent {
    @synchronized (self) {
        current = [[PLProfiles alloc] initWithCurrentInstance];
        // ★ Task491：注册表卫生自愈（幂等，随每次注册表重载收敛）——
        //   历史轮「下载前预登记」（Task302/ame428/ame338/addons 四路家法）
        //   与畸形整合包/插件 API 在注册表留下的幽灵档：主页有卡
        //   （「未选择版本/该版本无效」）、版本列表按实体扫描恒不可见 =
        //   用户观感「主页多出额外版本，版本列表看不到」。装机锚点
        //   [PLProfiles] Task491: registry hygiene
        [current ame491_registryHygiene];
    }
}

+ (id)profile:(NSMutableDictionary *)profile resolveKey:(id)key {
    id rawValue = profile[key];
    // 兼容 javaVersion 字段：Mojang 规范是 NSDictionary（{component, majorVersion}），
    // 但部分代码（如 ForgeDirectInstaller）也写入 NSDictionary。PLProfiles 期望返回 NSString。
    if ([rawValue isKindOfClass:[NSDictionary class]]) {
        // javaVersion: 返回 majorVersion 的字符串值；缺失则落入下方 valueDefaults
        id major = rawValue[@"majorVersion"];
        if (major) return [major description];
        // 落入下方 valueDefaults 逻辑，避免返回 nil 破坏调用方
    } else if ([rawValue isKindOfClass:[NSString class]] && [(NSString *)rawValue length] > 0) {
        return rawValue;
    }

    NSDictionary *valueDefaults = @{
        @"javaVersion": @"0",
        // LWJGL 版本："auto" = MC 26.x 及以上用 3.4.1，其余用 3.3.3。
        // profile 里显式存 "333"/"341" 时以显式值为准。
        @"lwjglVersion": @"auto",
        @"gameDir": @"."
    };
    if (valueDefaults[key]) {
        return valueDefaults[key];
    }

    NSDictionary *prefDefaults = @{
        @"defaultTouchCtrl": @"control.default_ctrl",
        @"defaultGamepadCtrl": @"control.default_gamepad_ctrl",
        @"javaArgs": @"java.java_args",
        // Task159：分辨率缩放实例化（与上方退役的 renderer 回退同款机制，
        // [可撤销]）——profile 有 resolution 键（NSString）→ 实例显式值；
        // 无键 → 回退全局 video.resolution（存量设备平滑：全局行虽从设置页
        // 移除，存量值仍生效，直到用户在实例里显式设置）。撤销 = 删本行 +
        // 恢复设置页全局行。
        @"resolution": @"video.resolution",
        // Task 150（[可撤销] 删除渲染器全局控制）：renderer 的全局回退键退役
        // ——每个实例强制单独选择渲染器，profile 无 renderer 键时由
        // ame_effective_renderer 落到 "auto"（用户确认的缺省），不再读取
        // 全局 video.renderer（该键随设置页渲染器行一并退役，仅存量设备
        // 偏好文件中残留、无读取方）。撤销 = 恢复本行映射 + 设置页行。
        // @"renderer": @"video.renderer",
        // MC 26.2+ Graphics API（OpenGL/Vulkan 游戏内切换），缺省为 "default"
        // 该字段仅在 MC 26.2+ 生效，旧版本会被 MC 忽略，无副作用。
        @"graphicsApi": @"video.graphics_api"
    };
    // Task 150：nil 守卫——映射里没有的键（如退役后的 renderer）直接返回
    // nil（getPrefObject(nil) 会抛 NSInvalidArgumentException）
    id prefKey = prefDefaults[key];
    return prefKey ? getPrefObject(prefKey) : nil;
}

+ (id)resolveKeyForCurrentProfile:(id)key {
    return [self profile:self.current.selectedProfile resolveKey:key];
}

- (id)initWithCurrentInstance {
    self = [super init];
    self.profilePath = [@(getenv("POJAV_GAME_DIR")) stringByAppendingPathComponent:@"launcher_profiles.json"];
    self.profileDict = parseJSONFromFile(self.profilePath);
    if (self.profileDict[@"NSErrorObject"]) {
        // ★ Task353：注册表读失守不立即出厂重置——先回读进程内最后已知完好
        //   锚（零写入）。病历面：启动期版本根对齐（ZL2Home [Ame353]）把
        //   POJAV_GAME_DIR 指到 profile 自洽实例根后，任何
        //   reloadProfileList→updateCurrent 都会按新根读
        //   instances/<x>/launcher_profiles.json——版本轴实例（Ame329 统一）
        //   无自带注册表，旧代码当场 defaultProfiles+[self save] 把出厂注册
        //   表误写进实例根且 selectedProfile 丢失 = 启动半途“请先选择实例”。
        //   收窄面仅“当前注册表读不到”一种：有锚续用（实例根绝不被误写），
        //   无锚（冷启动真首次）维持出厂默认原语义。
        if (_ame353_registryLastGoodPath.length > 0
            && ![_ame353_registryLastGoodPath isEqualToString:self.profilePath]) {
            NSMutableDictionary *ame353_rescued = parseJSONFromFile(_ame353_registryLastGoodPath);
            if ([ame353_rescued isKindOfClass:[NSDictionary class]]
                && !ame353_rescued[@"NSErrorObject"]) {
                self.profileDict = ame353_rescued;
                NSLog(@"[Ame353] registry fallback: %@ unreadable -> last-known-good %@ (no write)",
                      self.profilePath, _ame353_registryLastGoodPath);
                return self;
            }
        }
        self.profileDict = PLProfiles.defaultProfiles;
        [self save];
    } else {
        // 读成功才记锚（失守回读的“最后已知完好”语义）
        _ame353_registryLastGoodPath = [self.profilePath copy];
    }

    return self;
}

- (id)profiles {
    // ★ Task274-h S3：惰性可变换 + 读全部收进实例锁（写方 saveProfile/save 同锁，
    // 消除跨线程 NSMutableDictionary 结构竞态）。返回的仍是活字典（外部直接
    // 变更方依赖该语义，本轮不改变）。
    @synchronized (self) {
        id profiles = self.profileDict[@"profiles"];
        if (![profiles isKindOfClass:[NSDictionary class]]) {
            profiles = [NSMutableDictionary dictionary];
            self.profileDict[@"profiles"] = profiles;
        } else if (![profiles isKindOfClass:[NSMutableDictionary class]]) {
            profiles = [profiles mutableCopy];
            self.profileDict[@"profiles"] = profiles;
        }
        return profiles;
    }
}

- (id)selectedProfile {
    return self.profiles[self.selectedProfileName];
}

- (NSString *)selectedProfileName {
    @synchronized (self) {
        return (id)self.profileDict[@"selectedProfile"];
    }
}

- (void)setSelectedProfileName:(NSString *)name {
    // ★ Task274-h S3：字典写 + save 收进实例锁；SelectedProfileChanged 通知必须发在
    //   锁外——观察者可能同步重入 PLProfiles，锁内发通知构成重入/他线程等待死锁面。
    @synchronized (self) {
        self.profileDict[@"selectedProfile"] = (id)name;
        [self save];
    }

    [[NSNotificationCenter defaultCenter] postNotificationName:@"SelectedProfileChanged" object:name];
}

/// 递归清理 NSDate 等非法 JSON 类型，确保保存不崩溃
- (id)jsonSanitizedObject:(id)obj {
    if ([obj isKindOfClass:[NSDate class]]) {
        static NSDateFormatter *formatter = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            formatter = [[NSDateFormatter alloc] init];
            formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
            formatter.timeZone = [NSTimeZone timeZoneWithAbbreviation:@"UTC"];
            formatter.dateFormat = @"yyyy-MM-dd'T'HH:mm:ss'Z'";
        });
        return [formatter stringFromDate:obj];
    } else if ([obj isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *clean = [NSMutableDictionary dictionaryWithCapacity:[obj count]];
        [obj enumerateKeysAndObjectsUsingBlock:^(id key, id val, BOOL *stop) {
            // ★ Task274-h S9：非字符串键统一走清洗（NSDate→ISO 串、NSURL→absoluteString、
            //   其余→description）——JSON 对象键必须为字符串，此前仅 NSDate 键被处理。
            id safeKey = [key isKindOfClass:[NSString class]] ? key : [self jsonSanitizedObject:key];
            clean[safeKey] = [self jsonSanitizedObject:val];
        }];
        return clean;
    } else if ([obj isKindOfClass:[NSArray class]]) {
        NSMutableArray *clean = [NSMutableArray arrayWithCapacity:[obj count]];
        for (id item in obj) {
            [clean addObject:[self jsonSanitizedObject:item]];
        }
        return clean;
    } else if ([obj isKindOfClass:[NSURL class]]) {
        // ★ Task274-h S9：NSURL 安全化（JSON 非法类型，整树枚举时一并转字符串）
        return [obj absoluteString] ?: @"";
    }
    // ★ Task274-h S9：兜底——未知类型（NSSet/NSValue/NSNull 等）转 NSString 描述，
    //   绝不抛异常；此前直透传 → isValidJSONObject 失败 → 整次保存被静默丢弃。
    return [obj description] ?: @"";
}

- (void)save {
    // ★ Task274-h S3：全树遍历（jsonSanitizedObject 递归枚举）+ 落盘整体在实例锁内，
    //   防并发变更打断枚举（枚举中字典被改 = 崩溃面）。
    @synchronized (self) {
        id sanitized = [self jsonSanitizedObject:self.profileDict];
        if ([NSJSONSerialization isValidJSONObject:sanitized]) {
            saveJSONToFile(sanitized, self.profilePath);
        } else {
            // ★ Task274-h S9：失败路径可见日志（带上下文+键数量）——此前仅一句
            //   固定文案，isValidJSONObject 不过时整次保存被静默丢弃无从排查。
            NSDictionary *ame274_profiles = ([self.profileDict isKindOfClass:[NSDictionary class]]
                ? self.profileDict[@"profiles"] : nil);
            NSLog(@"[PLProfiles] SAVE FAILED: profileDict still contains invalid JSON types after sanitization"
                  @" (topLevelKeys=%@, profileCount=%ld, selectedProfile=%@, path=%@)",
                  ([self.profileDict isKindOfClass:[NSDictionary class]] ? [self.profileDict allKeys] : nil),
                  (long)([ame274_profiles isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)ame274_profiles count] : -1),
                  self.profileDict[@"selectedProfile"],
                  self.profilePath);
        }
    }
}

- (void)saveProfile:(NSMutableDictionary<NSString *, NSString *> *)profile withName:(NSString *)name {
    // ★ Task274-h S3：读-合并-写全程在实例锁内（save 为同锁可重入）——后台安装器
    //   并发 saveProfile 与主线程读之间此前零锁。
    @synchronized (self) {
    if (!self.profileDict[@"profiles"]) {
        self.profileDict[@"profiles"] = [NSMutableDictionary dictionary];
    }
    // ★ Task271（271-a RC1 根修·自适应恢复）：saveProfile 从【整条替换】改为
    //   【合并覆盖】。旧语义 = 新字典整体顶掉旧条目——同名重装/更新（下载页
    //   Fabric/Quilt、下载页/实例页 OptiFine、AI 安装流等只写部分字段的写入方）
    //   会把既有条目的 gameDir（版本隔离）/icon/javaArgs/renderer/graphicsApi/
    //   jvm_preset/touchController/allocatedMemory/memoryAuto/resolution/serverIp
    //   等全部静默抹掉：用户视角"实例的模组列表变成了共享目录"。合并语义：
    //   既有键保留、新键覆盖同名键——安装器想写的字段照写，其余实例设置原样
    //   存活；全新条目（无同名旧档）行为与旧版一致。
    NSMutableDictionary *ame271_merged =
        [self.profileDict[@"profiles"][name] isKindOfClass:[NSDictionary class]]
            ? [NSMutableDictionary dictionaryWithDictionary:self.profileDict[@"profiles"][name]]
            : [NSMutableDictionary dictionary];
    for (NSString *ame271_key in profile) {
        id ame271_val = profile[ame271_key];
        if (ame271_val == nil) continue;
        ame271_merged[ame271_key] = ame271_val;
    }
    self.profileDict[@"profiles"][name] = ame271_merged;
    [self save];
    }
}

// ★ Task275 F6：锁内批量变更 API（声明见 .h）。
- (void)applyChanges:(void (NS_NOESCAPE ^)(NSMutableDictionary<NSString *, id> *profiles))changes {
    if (!changes) return;
    @synchronized (self) {
        id profiles = self.profileDict[@"profiles"];
        if (![profiles isKindOfClass:[NSMutableDictionary class]]) {
            profiles = [NSMutableDictionary dictionary];
            self.profileDict[@"profiles"] = profiles;
        }
        changes(profiles);
        [self save];   // 同锁可重入（saveProfile 先例）
    }
}

#pragma mark - ★ Task349 孤儿实例目录收编（zip 导入旧包实例列表可见性根修）

#pragma mark - ★ Task353 启动期版本根对齐（“该版本无效/找不到版本信息”终局线）

// 病历（装机 29f8b67 latestlog 实锤）：[Ame352] 修复遍把两个 modrinth profile
// 的 lastVersionId 修复为 fabric-loader-<ver>-<mc>-<hash>（source=versions/，
// 实体真实存在），但点启动必弹 i18n_str_432（[ZL2VersionIndex] unresolved
// loaded=1 localScan=0 disk=0）。根因 = 启动链三级口径全部以全局
// POJAV_GAME_DIR（=偏好当前实例，出厂 default）为根：①ZL2VersionIndex ②③
// 本地扫描；②MRDT versions/<id> 落位与 launchcheck 校验；③Java
// Tools.DIR_HOME_VERSION = POJAV_GAME_DIR/versions。而版本轴实例
// （Ame329 统一后 gameDir = instances/<x>/versions/<vid>）的版本实体在
// profile 自洽根——判定侧 Task351 已吃 profile gameDir（卡片“有效”），
// 启动侧没吃 = 判定/启动两张皮。修法 = 本方法求出版本根 R（
// R/versions/<vid>/<vid>.json 真实存在），调用方（ZL2Home launchGame）在发
// FindVersionInRemoteList 前把 POJAV_GAME_DIR 对齐到 R：索引/MRDT/Java 三段
// 同根自洽，MRDT 校验链（缺啥补啥）顺势把 libraries/assets 补进 profile
// 自根 = 版本隔离安装语义闭环。
// 探测顺序 = gameDir 展开点的祖先链（近→远，实例局部优先于根位；版本轴深
// 层形态第三级命中），锚点兜底 POJAV_GAME_DIR（自定义 gameDir 而版本装在
// 当前实例的形态）。纯读零副作用；latest-* 别名/未装/找不到实体返回 nil
// （别名走在线解析下载流，绝不指根）。
+ (NSString *)ame353_versionRootForProfileName:(NSString *)profileName {
    if (profileName.length == 0) return nil;
    NSDictionary *ame353_p = self.current.profiles[profileName];
    if (![ame353_p isKindOfClass:[NSDictionary class]]) return nil;
    NSString *ame353_vid = ame353_p[@"lastVersionId"];
    if (![ame353_vid isKindOfClass:[NSString class]] || ame353_vid.length == 0) return nil;
    if ([ame353_vid hasPrefix:@"latest-"]) return nil;

    NSString *ame353_home = @(getenv("POJAV_HOME") ?: "");
    if (ame353_home.length == 0) return nil;

    // gameDir 展开（★Task484 单根口径：绝对原样；相对按单一真实根
    // POJAV_HOME/minecraft/ 拼接；缺失 = POJAV_GAME_DIR）
    NSString *ame353_start = nil;
    NSString *ame353_gd = ame353_p[@"gameDir"];
    if ([ame353_gd isKindOfClass:[NSString class]] && ame353_gd.length > 0) {
        if ([ame353_gd isAbsolutePath]) {
            // ★Task494（P2-2 校验链同源）：绝对路径先经容器重托管收敛——
            //   旧容器 UUID 死路径不再原样展开成探测起点（与下发链
            //   ZL2GamePath.gameDirForProfile ② 支同一 heal 来源；存在性
            //   通过时 heal 原样返回，行为零漂移）。
            ame353_start = [ZL2GamePath ame494_healLegacyGameDirPath:ame353_gd];
        } else {
            ame353_start = [NSString stringWithFormat:@"%@/minecraft/%@",
                ame353_home, ame353_gd];
        }
    } else {
        ame353_start = @(getenv("POJAV_GAME_DIR") ?: "");
    }
    ame353_start = ame353_start.stringByStandardizingPath;
    if (ame353_start.length == 0) return nil;

    NSFileManager *ame353_fm = [NSFileManager defaultManager];
    NSString *(^ame353_jsonFor)(NSString *) = ^(NSString *root) {
        return [[[root stringByAppendingPathComponent:@"versions"]
            stringByAppendingPathComponent:ame353_vid]
            stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.json", ame353_vid]];
    };
    // 祖先链探测（最多 6 级，到 POJAV_HOME 必停）
    NSString *ame353_cur = ame353_start;
    for (int ame353_depth = 0; ame353_depth < 6; ++ame353_depth) {
        BOOL ame353_isDir = NO;
        if ([ame353_fm fileExistsAtPath:ame353_jsonFor(ame353_cur) isDirectory:&ame353_isDir]
            && !ame353_isDir) {
            // ★Task494（P2-2）：祖先链命中根返回前过一次容器重托管收敛
            //   （防历史死根经 ZL2Home launchGame 的 setenv POJAV_GAME_DIR
            //   下发——ame353 命中值会被直接对齐成启动根）。
            return [ZL2GamePath ame494_healLegacyGameDirPath:ame353_cur];
        }
        if ([ame353_cur isEqualToString:ame353_home]) break;
        NSString *ame353_parent = [ame353_cur stringByDeletingLastPathComponent];
        if (ame353_parent.length == 0 || [ame353_parent isEqualToString:ame353_cur]) break;
        ame353_cur = ame353_parent;
    }
    // 锚点兜底：版本装在当前实例而 profile gameDir 在别处的形态
    NSString *ame353_envRoot = @(getenv("POJAV_GAME_DIR") ?: "");
    if (ame353_envRoot.length > 0) {
        BOOL ame353_isDir = NO;
        if ([ame353_fm fileExistsAtPath:ame353_jsonFor(ame353_envRoot) isDirectory:&ame353_isDir]
            && !ame353_isDir) {
            // ★Task494（P2-2）：env 锚兜底命中同样过 heal（同源收敛）。
            return [ZL2GamePath ame494_healLegacyGameDirPath:ame353_envRoot];
        }
    }
    return nil;
}

#pragma mark - ★Task428→Task472：版本级隔离解析退役（共享根统一语义）

// Task472：原【隔离解析决策树全文】（A 层实例级 / B 层版本级+全局默认）
// 随四层机制一并退役。gameDir 统一 = 共享根（GAME_DIR 优先 HOME 兜底），
// ame428 命名仅保留中性路径 helper（scanRoot/versionDirForVid/注册表/清单解析）。

/// 版本级操作的共享根（= 扫描器/启动链同口径：GAME_DIR 优先 HOME 兜底）。
+ (NSString *)ame428_scanRoot {
    const char *ame428_gd = getenv("POJAV_GAME_DIR");
    if (ame428_gd && *ame428_gd) return [NSString stringWithUTF8String:ame428_gd];
    const char *ame428_h = getenv("POJAV_HOME");
    if (ame428_h && *ame428_h) return [NSString stringWithUTF8String:ame428_h];
    return @"";
}

/// versions/<vid>/ 实体目录（隔离态下的游戏数据根，与版本 jar/json 同层——
/// FCL/HMCL/PCL 混居通例，Task322 已定口径）。
+ (NSString *)ame428_versionDirForVid:(NSString *)vid {
    if (vid.length == 0) return nil;
    NSString *ame428_root = [self ame428_scanRoot];
    if (ame428_root.length == 0) return nil;
    return [[ame428_root stringByAppendingPathComponent:@"versions"]
        stringByAppendingPathComponent:vid];
}

/// 注册表里引用该 vid 的 profile 键集合。
+ (NSArray<NSString *> *)ame428_profileNamesReferencingVid:(NSString *)vid {
    if (vid.length == 0) return @[];
    NSMutableArray<NSString *> *ame428_out = [NSMutableArray array];
    NSDictionary *ame428_profiles = [PLProfiles current].profiles;
    for (NSString *ame428_key in ame428_profiles.allKeys) {
        NSDictionary *ame428_p = ame428_profiles[ame428_key];
        if (![ame428_p isKindOfClass:[NSDictionary class]]) continue;
        if ([ame428_p[@"lastVersionId"] isKindOfClass:[NSString class]] &&
            [ame428_p[@"lastVersionId"] isEqualToString:vid]) {
            [ame428_out addObject:ame428_key];
        }
    }
    return ame428_out;
}

/// 注册补登记（engage 时调用；1.3 第 2 条闭环点）：该 vid 无任何注册表
/// 条目时按 ame338 恢复流/整合包安装链同款落位登记（gameDir=versions/<vid>，
/// type=custom）。已有引用则原样返回（幂等只增）。返回可用 profile 键名。
+ (NSString *)ame428_registerProfileForVid:(NSString *)vid {
    if (vid.length == 0) return nil;
    NSArray<NSString *> *ame428_existing = [self ame428_profileNamesReferencingVid:vid];
    if (ame428_existing.count > 0) return ame428_existing.firstObject;
    NSMutableDictionary *ame428_profile = [NSMutableDictionary dictionary];
    ame428_profile[@"name"] = vid;
    ame428_profile[@"lastVersionId"] = vid;
    // ★Task472: 版本隔离退役——注册 profile 不再写 gameDir（恒共享根语义）
    ame428_profile[@"type"] = @"custom";
    ame428_profile[@"created"] = [NSDate date].description;
    [PLProfiles.current saveProfile:ame428_profile withName:vid];
    NSLog(@"[Ame428] registry engage: registered version '%@' (gameDir=versions/%@)", vid, vid);
    return vid;
}

+ (BOOL)ame428_isVersionInstalledPerScan:(NSString *)versionId profile:(NSDictionary *)profile {
    if (![versionId isKindOfClass:[NSString class]] || versionId.length == 0) return NO;
    if ([versionId isEqualToString:@"latest-release"] ||
        [versionId isEqualToString:@"latest-snapshot"] ||
        [versionId isEqualToString:@"latest"]) return YES;
    const char *ame428_gd = getenv("POJAV_GAME_DIR");
    const char *ame428_h = getenv("POJAV_HOME");
    NSString *ame428_root = nil;
    if (ame428_gd && *ame428_gd) ame428_root = [NSString stringWithUTF8String:ame428_gd];
    else if (ame428_h && *ame428_h) ame428_root = [NSString stringWithUTF8String:ame428_h];
    if (ame428_root.length == 0) return NO;
    NSString *ame428_pgd = [profile isKindOfClass:[NSDictionary class]] ? profile[@"gameDir"] : nil;
    if ([ame428_pgd isKindOfClass:[NSString class]] && ame428_pgd.length > 0 &&
        ![ame428_pgd isEqualToString:@"."] && ![ame428_pgd isEqualToString:@"./"]) {
        NSString *ame428_json = [NSString stringWithFormat:
            @"%@/versions/%@/%@.json", ame428_pgd, versionId, versionId];
        if ([self ame428_jsonManifestParsesAtPath:ame428_json]) return YES;
    }
    NSString *ame428_json3 = [NSString stringWithFormat:@"%@/versions/%@/%@.json",
        ame428_root, versionId, versionId];
    if ([self ame428_jsonManifestParsesAtPath:ame428_json3]) return YES;
    if (ame428_gd && ame428_h) {
        NSString *ame428_legacy = [NSString stringWithFormat:@"%s/versions/%@/%@.json",
            ame428_h, versionId, versionId];
        if ([self ame428_jsonManifestParsesAtPath:ame428_legacy]) return YES;
    }
    return NO;
}

#pragma mark - ★ Task491 注册表卫生自愈（幂等）

// 幽灵档两规则（只删可证明的自动垃圾，保守）：
//   R1 versionless —— lastVersionId 缺失/空。注册表全部产档路径
//     （Task302/ame428/ame338 恢复/addons/整合包/插件 API with version）成功
//     时必写版本；空 lastVersionId 档点启动恒报错、版本列表永不可见，
//     唯一来历 = 失败流/畸形包残骸。(Default)（latest-release 别名）与当前
//     选中档天然豁免。
//   R2 自动登记残骸 —— type=custom 且 name==lastVersionId（四路自动命名
//     指纹，用户改名档 name≠vid 天然免疫）且 vid 非 latest-* 且版本实体
//     （versions/<vid>/<vid>.json）不存在且非当前选中且无他者引用。实体
//     判定用 fileExists 而非 ame428 parseable 口径（损坏 json 的半截版本
//     保留档位，用户可手动重下修复，不自作主张删档）。
// 扫描根 = ame428 同源（POJAV_GAME_DIR 优先 POJAV_HOME 兜底）；根为空整条
// R2 跳过（漏判保形优先——早启动 env 未就绪时绝不误删）。每删一条 NSLog。
// ★Task494（P2-9 孤儿档判定扩面）：R2 实体缺失判定原只认嵌套形态
//   versions/<vid>/<vid>.json——平铺 versions/<vid>.json（Tools.java 候选
//   链支持的扁平形态）与 AME_VERSION_ROOT 环境根下的实体都被漏看，
//   真装好的版本被误判孤儿删档。扩面后三候选任一在场即保留：①嵌套
//   versions/<vid>/<vid>.json；②平铺 versions/<vid>.json；③
//   AME_VERSION_ROOT 非空时其下 <vid>/<vid>.json 与 <vid>.json。
//   全缺才判孤儿（保守纪律不变，每条删档仍逐条 NSLog）。
- (void)ame491_registryHygiene {
    NSDictionary *ame491_profiles = self.profileDict[@"profiles"];
    if (![ame491_profiles isKindOfClass:NSDictionary.class]) return;
    NSString *ame491_selected = self.selectedProfileName ?: @"";
    // R1 + R2 候选集（先扫后删，单次 applyChanges 单次落盘）
    NSMutableArray<NSString *> *ame491_victims = [NSMutableArray array];
    NSMutableArray<NSString *> *ame491_reasons = [NSMutableArray array];
    // R2 扫描根（一次求值）
    const char *ame491_gd = getenv("POJAV_GAME_DIR");
    const char *ame491_h = getenv("POJAV_HOME");
    NSString *ame491_root = nil;
    if (ame491_gd && *ame491_gd) ame491_root = [NSString stringWithUTF8String:ame491_gd];
    else if (ame491_h && *ame491_h) ame491_root = [NSString stringWithUTF8String:ame491_h];
    for (NSString *ame491_name in ame491_profiles.allKeys) {
        if ([ame491_name isEqualToString:@"(Default)"]) continue;
        if ([ame491_name isEqualToString:ame491_selected]) continue;
        NSDictionary *ame491_p = ame491_profiles[ame491_name];
        if (![ame491_p isKindOfClass:NSDictionary.class]) continue;
        NSString *ame491_vid = [ame491_p[@"lastVersionId"] isKindOfClass:NSString.class]
            ? ame491_p[@"lastVersionId"] : @"";
        if (ame491_vid.length == 0) {
            [ame491_victims addObject:ame491_name];
            [ame491_reasons addObject:@"versionless"];
            continue;
        }
        // R2：四路自动登记指纹 + 实体缺失
        if (ame491_root.length == 0) continue;
        if (![@"custom" isEqualToString:ame491_p[@"type"]]) continue;
        if (![ame491_name isEqualToString:ame491_vid]) continue;
        if ([ame491_vid hasPrefix:@"latest-"]) continue;
        // 无他者引用（引用集合含自身 = 1 才是孤档）
        BOOL ame491_referencedElsewhere = NO;
        for (NSString *ame491_other in ame491_profiles) {
            if ([ame491_other isEqualToString:ame491_name]) continue;
            NSDictionary *ame491_op = ame491_profiles[ame491_other];
            if (![ame491_op isKindOfClass:NSDictionary.class]) continue;
            if ([ame491_op[@"lastVersionId"] isKindOfClass:NSString.class] &&
                [ame491_op[@"lastVersionId"] isEqualToString:ame491_vid]) {
                ame491_referencedElsewhere = YES;
                break;
            }
        }
        if (ame491_referencedElsewhere) continue;
        // ★Task494（P2-9 孤儿档判定扩面）：实体缺失判定改三候选任一在场即
        //   保留——①嵌套 versions/<vid>/<vid>.json（Task491 原判定）；②平铺
        //   versions/<vid>.json（Tools.java 候选链支持的扁平形态）；③
        //   AME_VERSION_ROOT 非空时其下 <vid>/<vid>.json 与 <vid>.json。
        //   全缺才判孤儿（漏判保形优先）。
        const char *ame491_avr = getenv("AME_VERSION_ROOT");
        NSString *ame491_avrRoot = (ame491_avr && *ame491_avr)
            ? [NSString stringWithUTF8String:ame491_avr] : @"";
        NSString *ame491_jsonNested = [NSString stringWithFormat:@"%@/versions/%@/%@.json",
            ame491_root, ame491_vid, ame491_vid];
        NSString *ame491_jsonFlat = [NSString stringWithFormat:@"%@/versions/%@.json",
            ame491_root, ame491_vid];
        BOOL ame491_entityExists = [NSFileManager.defaultManager fileExistsAtPath:ame491_jsonNested]
            || [NSFileManager.defaultManager fileExistsAtPath:ame491_jsonFlat];
        if (!ame491_entityExists && ame491_avrRoot.length > 0) {
            NSString *ame491_avrNested = [NSString stringWithFormat:@"%@/%@/%@.json",
                ame491_avrRoot, ame491_vid, ame491_vid];
            NSString *ame491_avrFlat = [NSString stringWithFormat:@"%@/%@.json",
                ame491_avrRoot, ame491_vid];
            ame491_entityExists = [NSFileManager.defaultManager fileExistsAtPath:ame491_avrNested]
                || [NSFileManager.defaultManager fileExistsAtPath:ame491_avrFlat];
        }
        if (!ame491_entityExists) {
            [ame491_victims addObject:ame491_name];
            [ame491_reasons addObject:@"orphan-autoregistration"];
        }
    }
    if (ame491_victims.count == 0) return;
    [self applyChanges:^(NSMutableDictionary<NSString *, id> *ame491_all) {
        for (NSUInteger ame491_i = 0; ame491_i < ame491_victims.count; ame491_i++) {
            [ame491_all removeObjectForKey:ame491_victims[ame491_i]];
        }
    }];
    for (NSUInteger ame491_i = 0; ame491_i < ame491_victims.count; ame491_i++) {
        NSLog(@"[PLProfiles] Task491: registry hygiene removed '%@' (%@)",
              ame491_victims[ame491_i], ame491_reasons[ame491_i]);
    }
    NSLog(@"[PLProfiles] Task491: registry hygiene done (%lu removed)", (unsigned long)ame491_victims.count);
    [[NSNotificationCenter defaultCenter] postNotificationName:@"ReloadProfileList" object:nil];
}

#pragma mark - 服务器地址（FCL 风格：启动后自动加入服务器）

// 获取当前选中 profile 的服务器地址，留空返回 @""
- (NSString *)serverIpForCurrentProfile {
    return [self serverIpForProfile:self.selectedProfileName];
}

// 获取指定 profile 的服务器地址，缺失或为空均返回 @""
- (NSString *)serverIpForProfile:(NSString *)profileName {
    @synchronized (self) {
        NSString *ip = self.profiles[profileName][@"serverIp"];
        return ip ?: @"";
    }
}

// 设置指定 profile 的服务器地址，nil 转为 @""
- (void)setServerIp:(NSString *)serverIp forProfile:(NSString *)profileName {
    @synchronized (self) {
        NSMutableDictionary *profile = [self.profiles[profileName] mutableCopy];
        if (!profile) {
            profile = [NSMutableDictionary dictionary];
        }
        profile[@"serverIp"] = serverIp ?: @"";
        self.profiles[profileName] = profile;
        [self save];
    }
}

#pragma mark - ★Task450 ③ 隔离数据播种（15 期③「版本隔离文件夹没有文件」根修）

@end
