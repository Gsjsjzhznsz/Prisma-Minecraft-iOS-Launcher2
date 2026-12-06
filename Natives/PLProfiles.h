#import <Foundation/Foundation.h>

@interface PLProfiles : NSObject

@property(nonatomic) NSString *profilePath;
@property(nonatomic) NSMutableDictionary<NSString *, NSMutableDictionary<NSString *, NSMutableDictionary<NSString *, NSString *> *> *> *profileDict;

+ (PLProfiles *)current;
+ (void)updateCurrent;

+ (id)profile:(NSMutableDictionary *)profile resolveKey:(id)key;
+ (NSString *)resolveKeyForCurrentProfile:(id)key;

- (id)initWithCurrentInstance;
- (NSMutableDictionary<NSString *, NSMutableDictionary<NSString *, NSString *> *> *)profiles;

- (NSMutableDictionary<NSString *, NSString *> *)selectedProfile;
- (NSString *)selectedProfileName;
- (void)setSelectedProfileName:(NSString *)name;
- (void)save;

// 新增：修复构建错误 - 添加缺失的方法声明
- (void)saveProfile:(NSMutableDictionary<NSString *, NSString *> *)profile withName:(NSString *)name;

/// Task275 F6：锁内批量变更 API——外部对 `profiles` 活字典的裸写（后台导入
/// 线程 vs 主线程写者）构成“枚举中变更”崩溃面与读改写丢更新；统一收口：
/// block 在实例锁内直接改活字典，出锁前自动 save（save 同锁可重入）。
- (void)applyChanges:(void (NS_NOESCAPE ^)(NSMutableDictionary<NSString *, id> *profiles))changes;

/// ★ Task353：启动期版本根对齐——求该 profile 的版本根 R（满足
///   R/versions/<vid>/<vid>.json 真实存在），供启动链把 POJAV_GAME_DIR 对齐
///   到 profile 自洽根（ZL2VersionIndex 本地扫描 / MRDT versions/<id> 落位 /
///   Java DIR_HOME_VERSION 三段同根；病历与修法见 .m 实现注）。纯读零副作用；
///   latest-* 别名 / 未选版本 / 实体不在磁盘返回 nil（正常下载流不受影响）。
+ (NSString *)ame353_versionRootForProfileName:(NSString *)profileName;

/// ★ Task491：注册表里引用该 vid 的 profile 键集合（MRDT Task302 终态清理
///   归属指纹消费方——类方法实现于 PLProfiles.m ame428 区；CI r1 编译雷
///   教训 = 跨文件类方法消费必须 .h 声明，同 Task256 ame256 家族）。
+ (NSArray<NSString *> *)ame428_profileNamesReferencingVid:(NSString *)vid;

// 服务器地址（FCL 风格：启动后自动加入服务器，留空则不加入）
- (NSString *)serverIpForCurrentProfile;
- (NSString *)serverIpForProfile:(NSString *)profileName;
- (void)setServerIp:(NSString *)serverIp forProfile:(NSString *)profileName;


@end
