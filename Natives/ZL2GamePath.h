// ZL2GamePath.h —— ★Task473: ZL2（ZalithLauncher2 上游）版本隔离系统移植·单一入口
// 全部游戏内容操作（启动 chdir / mods / 存档 / 资源包 / 光影 / 备份恢复 /
// 导出 / 版本页文件操作）一律经本系统解析，禁止各自拼装（Task472 前复制管线判例）。
// 语义对齐上游 Version.getGameDir()（ZalithLauncher2 b6310dd）：
//   isolationType 三态存 versions/<vid>/prisma/version.config（JSON 键 isolationType）：
//     FOLLOW_GLOBAL → 折叠全局档 versionIsolation（PLPreferences，默认 NO）
//     ENABLE → 版本目录 versions/<vid>/（版本夹即 .minecraft——PCL2/HMCL/FCL 通例）
//     DISABLE → 主游戏根（共享根）
//   未隔离时实例自定义路径（profile.gameDir 非隔离形态值）优先于主根（上游 customPath 分支同构）；
//   历史隔离形态值（versions/<vid>[//game]）惰性不读（Task472 退役语义延续）；
//   整合包导入强制开启（上游 createIsolationForModPack 同构）。

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, ZL2IsolationType) {
    ZL2IsolationFollowGlobal = 0,
    ZL2IsolationEnable       = 1,
    ZL2IsolationDisable      = 2,
};

@interface ZL2GamePath : NSObject
/// 主游戏根（POJAV_GAME_DIR 优先 POJAV_HOME 兜底——共享 versions/assets/libraries 所在根）
+ (NSString *)gameHome;
/// versions/<vid>/（主根下；版本隔离开启时 = 游戏数据根）
+ (NSString *)versionPathForVersion:(NSString *)vid;
/// versions/<vid>/prisma/version.config（每版本配置，ZL2 同位同键）
+ (nullable NSString *)configPathForVersion:(NSString *)vid;
+ (ZL2IsolationType)isolationTypeForVersion:(NSString *)vid;
+ (void)ame473_setIsolationType:(ZL2IsolationType)type forVersion:(NSString *)vid;
/// 全局默认档（versionIsolation 偏好，默认 NO = 存量共享根用户零回归）
+ (BOOL)globalIsolationDefault;
/// 三态折叠：ENABLE=YES / DISABLE=NO / FOLLOW_GLOBAL=全局档
+ (BOOL)isIsolationForVersion:(NSString *)vid;
/// ★单一入口（版本轴）
+ (NSString *)gameDirForVersion:(NSString *)vid;
/// ★单一入口（实例轴：nil/空跟随选中实例——ame267 语义）
+ (NSString *)gameDirForProfile:(NSString *)profileName;
/// 整合包导入强制隔离（上游 createIsolationForModPack 同构；幂等）
+ (void)applyIsolationForModPackVersion:(NSString *)vid;
/// 历史隔离形态值判定（versions/<vid> / versions/<vid>/game ——惰性不读）
+ (BOOL)isIsolationFormGameDir:(NSString *)gameDir;
/// ★Task494（P1 容器重托管·同源修复原语）：绝对路径且磁盘上不存在且含
/// /Containers/Data/Application/ 段（大小写不敏感）= 旧容器 UUID 死路径 →
/// 按 minecraft / Documents 段尾重托管到当前游戏根（gameHome）之下：
///   含 minecraft 段 → 取最后一个 minecraft 段之后的尾巴整体重托管
///     （尾段实例键/未知段原样保留；tail 空 = gameHome）；
///   不含 minecraft 但含 Documents 段 → 取最后一个 Documents 段之后的尾巴，
///     仅当首层命中已知内容目录白名单（minecraft/instances/versions 等）
///     才重映射，否则保守落 gameHome；
/// 存在性通过 / nil / 空 / 非绝对 / 非容器形态一律原样返回（幂等零副作用）；
/// 每次实际重映射打 [Task494] container rehost 锚。下发链（gameDirForProfile
/// ② 支）、校验链（PLProfiles ame353 绝对分支/祖先链命中）、注册表重写第五
/// 判据（main.m）三处同源消费 = 校验与下发同一来源。
+ (NSString *)ame494_healLegacyGameDirPath:(NSString *)path;

/// ★Task499：隔离激活判定（影子根口径）。三态折叠 = ENABLE / FOLLOW_GLOBAL∧全局档
/// （general.versionIsolation，默认 YES 用户钦定）；仅当 versions/<vid>/ 实体在盘
/// 才算激活（幽灵版本/未装版本不建影子，防垃圾目录累积）。
+ (BOOL)ame499_isolationActiveForVersion:(NSString *)vid;
/// ★Task499：影子根路径（纯计算零副作用）：<root>/.prisma_isolated/<vid>/
+ (NSString *)ame499_isolatedShadowRootForVersion:(NSString *)vid root:(NSString *)root;
/// ★Task499：幂等建链（轻量，UI/启动两路都可调）：影子根内
///   versions / libraries / assets → 主根同名目录（符号链接桥——gameDir 直接
///   含 versions/ 满足 FML 12 game locator 口径，Task483 x9rnO7v 死穴结构性消除）；
///   mods/saves/config/resourcepacks/shaderpacks/texturepacks/screenshots →
///   versions/<vid>/<item>（目标目录确保存在，悬空链接零容忍）；
///   logs / crash-reports = 影子根内真实目录（每版本会话日志）。
///   已存在的真实文件/目录绝不摘除；链接目标漂移才重建。返回影子根路径。
+ (NSString *)ame499_prepareIsolatedShadowForVersion:(NSString *)vid root:(NSString *)root;
/// ★Task499：播种（仅启动链调用）：主根 payload 缺项克隆/拷贝进 versions/<vid>/
///   （同卷 APFS clonefile 秒级零占用，回落 copyItemAtPath）；版本目录已存在的
///   项绝不覆盖（用户搁浅 jar 原地保形——Task484 一次性上提门封后新落盘件不丢）。
+ (void)ame499_seedIsolatedPayloadForVersion:(NSString *)vid root:(NSString *)root;
// ★Task506：播种出主线程——UI 路径异步入队（per-vid 去重），启动路径阻塞排空
+ (void)ame499_enqueueSeedForVersion:(NSString *)vid root:(NSString *)root;
+ (void)ame499_seedNowBlockingForVersion:(NSString *)vid root:(NSString *)root;
/// ★Task499：路径是否影子根形态（.prisma_isolated/ 段判定）
+ (BOOL)ame499_isShadowPath:(NSString *)path;
@end

NS_ASSUME_NONNULL_END
