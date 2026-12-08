//
// ZL2AssetSearchViewController.m — ZL2 风格通用远程资产搜索列表页（7.0-UI-10-a）
//
// 【语义纠错】ZL2 下载页六类全部是远程搜索下载（ZalithLauncher2 的
//   DownloadModPack/Mod/ResourcePack/Saves/ShadersScreen.kt 均 route 到
//   assets/search/SearchXXXScreen.kt）；本地管理器（模组/存档/资源包/光影
//   管理）在 ZL2 属版本管理域，绝不属于下载页。上轮（7.0-UI-9-a）误把
//   五类挂到本地管理器 VC，本轮以本页纠错重接（ZL2DownloadViewController
//   ame_childForIndex: case 1-5）。
//
// 【类型 → 端点 → 版本页映射表】（全部 1:1 复刻旧 DownloadViewController.m
//   真实代码，锚点行号以基线 24e5aa6 的 DownloadViewController.m 为准）
//
//  ┌──────────┬────────────────────────────┬───────────────────────────────┐
//  │ 类型     │ 搜索端点（filters 键）      │ 结果卡点击 → 版本页（锚点）    │
//  ├──────────┼────────────────────────────┼───────────────────────────────┤
//  │ 模组     │ Modrinth/CF search         │ ModVersionViewController      │
//  │          │ limit/offset/query/sort    │ modItem + apiSource +         │
//  │          │ （projectType 缺省=mod）    │ preferredGameVersion/Loader   │
//  │          │                            │ （旧页 L5274-5292）           │
//  ├──────────┼────────────────────────────┼───────────────────────────────┤
//  │ 整合包   │ 同上 + isModpack=YES +     │ ModVersionViewController      │
//  │          │ projectType=modpack + sort │ + pendingDownloadType=        │
//  │          │                            │ @"modpack" + pendingModpackDict│
//  │          │                            │ （旧页 L4712-4735）；选完版本  │
//  │          │                            │ 走 startModpackInstallation   │
//  │          │                            │ （L4737-4946：zip 下载 3 重试  │
//  │          │                            │ → parse → 原版预装 → 导入，    │
//  │          │                            │ 6 阶段任务上报）               │
//  ├──────────┼────────────────────────────┼───────────────────────────────┤
//  │ 资源包   │ projectType=resourcepack   │ AssetVersionViewController    │
//  │          │                            │ assetType=ResourcePack +      │
//  │          │                            │ project* 全字段（L5324-5353） │
//  ├──────────┼────────────────────────────┼───────────────────────────────┤
//  │ 存档     │ projectType=world          │ AssetVersionViewController    │
//  │          │ （★Task432 双源放开：      │ assetType=World，apiSource    │
//  │          │  Modrinth                  │ 随条目/当前源（原显式 2）      │
//  │          │  project_type:world facet  │ （L5396-5425 旧页 1:1 形态）   │
//  │          │  由 ModrinthAPI 既有）     │                               │
//  ├──────────┼────────────────────────────┼───────────────────────────────┤
//  │ 光影包   │ projectType=shader         │ ShaderVersionViewController   │
//  │          │                            │ shaderItem + apiSource +      │
//  │          │                            │ preferred*（L5299-5317）      │
//  └──────────┴────────────────────────────┴───────────────────────────────┘
//
//   API 来源口径 = 旧页 apiSourceForType:（L1881-1883）/currentAPIForTabType:
//   （L1866-1877）等价；★Task432：world 强制 CurseForge 特判摘除，六类全部
//   按 PLPreferences currentDownloadSourceForType:（"curseforge" → 2，否则
//   聚合 3；Task428 口径）——存档轨与模组/整合包轨同形态双源。
//   搜索 filters 字典键 = 旧页 loadModList（L2029-2044）/loadModpackList
//   （L2191-2213）/loadShaderList（L2114-2124）/loadResourcePackList
//   （L2273-2283）/loadWorldList（L2433-2443）真实键名：limit/offset/query/
//   projectType/isModpack/sort；版本/加载器筛选不预置（ZL2 搜索过滤栏缺省
//   为空 = PlatformSearchFilter gameVersion=""，与旧页 autoApplyProfileFilters
//   不同——旧页有版本/加载器选择器可改，本页无选择器，预置会把用户锁死在
//   无结果的过滤态；版本页 preferredGameVersion/preferredLoader 仍按当前
//   profile 推导传入，承担"匹配当前环境"职责）。
//
// 【delegate 回调链】★Task440 终态（★Task441 头注改写，第 11 期报告 3.3 节）：旧三版本页
//   delegate 三协议（Mod/Shader/AssetVersionViewControllerDelegate）已随退役物理摘除，
//   本页只实现 ZL2VersionListPageDelegate 单协议（zl2VersionListPage:didSelectVersion:
//   :3206），下载/安装分流由 ame436_* 共享 helper 承载（pendingDownloadType 语义保留：
//   Mod → Task227 依赖解析确认单 → ModService；整合包 → startModpackInstallation；
//   Shader → ShaderService；ResourcePack/World → ResourcePackService/WorldService）。
//
// 【ZL2 视觉来源】SearchAssetsScreen.kt（右栏筛选语义）、_Search.Result.kt
//   （结果卡：card 底 shape large + 72dp 图标 + 标题|作者 / 描述 / 标签行 /
//   下载量 / 收藏）、_Search.Filter.kt + PlatformSortField.kt（排序五档真实
//   值域：relevance/downloads/follows/newest/updated；文案复用旧页既有 i18n
//   键）。7.0-UI-16 真机截图对齐重排：进门即搜（空关键词第 1 页浏览态）+
//   右栏筛选面板（搜索名称/游戏版本/导入整合包/目标平台/排序方式）+ 页码
//   控制器（PageController "N / M" 整页替换，两平台搜索响应 total 驱动）。
//
// 【红线】颜色/字体/圆角一律 ZL2Theme；iOS 14 API 上限；SF1.0 档符号 +
//   fallback；新建视图 translatesAutoresizingMaskIntoConstraints=NO；
//   无 viewWithTag 状态查找（chip.tag 仅作下标载荷）；中文文案硬编码/
//   既有 i18n 键复用（新文案入表为既有待办口径）。
//
// 【★Task436 批次二④/A2 改道登记】版本页 push 全量改道 ZL2VersionListPage
//   （三旧版本页在本文件零构造；三旧 delegate 协议与回调已随 Task440 摘除——协议收缩为
//   ZL2VersionListPageDelegate 单协议，活回调链由 ame436_* 共享 helper 承载，
//   ★Task441 头注现时态改写）。A2 收藏页筛选面板
//   补遗（补遗报告表 3-2 #1）：收藏模式新增顶部筛选行（分类/平台/加载器 +
//   按标题排序 + 远端刷新四件，ame436_fav* 方法族）；右栏筛选面板维持搜索域
//   专用（收藏页/窄屏仍隐藏——「收藏页与窄屏整体隐藏」旧注记语义同步改写：
//   收藏页不再「缺面板」，筛选能力由专属筛选行承担）。
//

#import "ZL2AssetSearchViewController.h"
#import "ZL2Theme.h"
#import "utils.h"
#import <objc/runtime.h>  // Task316：分类弹层 option→slug 关联对象
// 7.0-UI-10-f #import 手术（预览 harness 集成轮）：以下两条 API 头在本 TU 的
// 原位置移除——其传递链 ModrinthAPI.h/CurseForgeAPI.h → ModpackAPI.h →
// ModpackUtils.h → UnzipKit.h 在 ui_fluent_smoke COMMON 的 -I（仅 Natives 根）
// 下不可达（UnzipKit.h 位于 Natives/external/UnzipKit/，不在搜索路径；与
// AFNetworking submodule 判例 365219f 同源：ui-smoke checkout 不含 external
// 头链）。正式构建走 CMake include 路径不受影响；仅本 .m 以本 import 块后方的
// 本地最小 @interface 替代真实头（签名逐条照抄 ModrinthAPI.h / CurseForgeAPI.h，
// 本 TU 未消费的成员不收——ModpackAPI 基类 / reachedLastPage / lastError /
// CurseForgeResponse* 常量均未引用），逻辑零改动。
#import "PLPreferences.h"
#import "ModItem.h"
#import "ShaderItem.h"
#import "ResourcePackItem.h"
#import "WorldItem.h"
#import "DataPackItem.h"          // Task323：数据包 tab（Prisma1 八类对齐）
// ★Task440：旧三版本列表页（Mod/Shader/Asset VersionViewController）import 三行随整链退役摘除
#import "ZL2VersionListPage.h"          // ★Task436 批次二④：三版本列表页统一新页
#import "ModService.h"
#import "ShaderService.h"
#import "ResourcePackService.h"
#import "WorldService.h"
#import "DataPackService.h"        // Task323：数据包下载链（旧页同源）
#import "ModDependencyResolver.h"
#import "ModpackExportService.h"
#import "PLProfiles.h"
#import "IconLoader.h"
#import "ZL2FavoritesStore.h"
#import "InlineMessageView.h"
#import "DownloadTaskManager.h"
#import "DownloadTaskItem.h"
#import "PLTaskStages.h"
#import "PLMirrorCenter.h"
#import "installer/ForgeDirectInstaller.h"
#import "MinecraftResourceDownloadTask.h"
#import "ModpackImportService.h"
#import "ZL2M3Kit.h"
#import "ZL2VersionIndex.h"
#import "ModpackImportViewController.h"
#import "ZL2AggregatedSearchService.h"   // ★Task428（4.3）：聚合档双源并行服务

// ── 7.0-UI-10-f #import 手术配套：API 双源本地最小声明（仅声明，无实现——类
//    符号 OBJC_CLASS_$_ModrinthAPI / OBJC_CLASS_$_CurseForgeAPI 由预览 harness
//    桩 TU Preview/ZL2PagesStub.m 提供；正式构建由真实 .m 提供）。签名逐条照抄
//    installer/modpack/ModrinthAPI.h / CurseForgeAPI.h（本 TU 消费面：
//    +sharedInstance / +isSourceAvailable / 搜索异步版 / ame227_fetch*Title /
//    getVersionsForModWithID）；ARC 下对仅 @class 前向声明的类发类消息是
//    error（receiver forward class），故此处必须给完整最小 @interface。
@interface ModrinthAPI : NSObject
+ (instancetype)sharedInstance;
- (void)searchModWithFilters:(NSDictionary *)filters
                  completion:(void (^)(NSArray * _Nullable results, NSError * _Nullable error))completion;
@property (nonatomic, assign) NSUInteger lastSearchTotalCount;
- (void)ame227_fetchProjectTitle:(NSString *)projectID
                      completion:(void (^)(NSString * _Nullable title, NSError * _Nullable error))completion;
- (void)getVersionsForModWithID:(NSString *)modID
                     completion:(void (^)(NSArray<ModVersion *> * _Nullable versions, NSError * _Nullable error))completion;
@end

@interface CurseForgeAPI : NSObject
+ (instancetype)sharedInstance;
+ (BOOL)isSourceAvailable;
- (void)searchModWithFilters:(NSDictionary *)filters
                  completion:(void (^)(NSArray * _Nullable results, NSError * _Nullable error))completion;
@property (nonatomic, assign) NSUInteger lastSearchTotalCount;
// ★Task428（4.4）：分类失配回退感知（异步搜索路径写侧置位；预览桩未提供，
// 读侧 respondsToSelector 守卫）
@property (nonatomic, copy, nullable) NSString *ame428_lastCategoryFallbackSlug;
- (void)ame227_fetchModTitle:(NSString *)modID
                  completion:(void (^)(NSString * _Nullable title, NSError * _Nullable error))completion;
// ★Task436 A2：收藏条目远端刷新（GET /mods/{id} 富元数据 name/summary/icon
//   三键——Task238 前置富卡片同端点；签名照抄 CurseForgeAPI.h）
- (void)ame238_fetchProjectInfo:(NSString *)modID
                     completion:(void (^)(NSDictionary * _Nullable info, NSError * _Nullable error))completion;
- (void)getVersionsForModWithID:(NSString *)modID
                     completion:(void (^)(NSArray<ModVersion *> * _Nullable versions, NSError * _Nullable error))completion;
@end

#pragma mark - 静态工具（旧页同款实现，TU 本地）

// SF Symbols 取图兜底（ZL2Home/ZL2Download 同款 helper：符号名异常时降级旧名）
static UIImage *ZL2AssetSystemImage(NSString *name, NSString *fallback) {
    UIImage *image = [UIImage systemImageNamed:name];
    if (!image && fallback) image = [UIImage systemImageNamed:fallback];
    return image;
}

// 从版本模型 primaryFile 提取 SHA1（旧页 PLSha1FromPrimaryFile 同款实现，
// DownloadViewController.m L5431-5437；改名避免阅读混淆，static 无链接冲突）
static NSString *ZL2AssetSha1FromPrimaryFile(NSDictionary *primaryFile) {
    NSDictionary *hashes = primaryFile[@"hashes"];
    if (![hashes isKindOfClass:[NSDictionary class]]) return nil;
    NSString *sha1 = hashes[@"sha1"];
    if ([sha1 isKindOfClass:[NSString class]] && sha1.length > 0) return sha1;
    return nil;
}

// 格式化下载量数字（旧页 formatDownloadCount 同款：1234 → 1.2K / 1234567 → 1.2M）
// 格式化下载量数字（7.0-UI-16：ZL2 中文量级对齐——真机截图 1.9万/112万/137万；
// 旧 K/M 为英文社区口径，与 ZL2 上游不符）
static NSString *ZL2AssetFormatTrimZero(NSString *text) {
    if ([text hasSuffix:@".0"]) {
        return [text substringToIndex:text.length - 2];
    }
    return text;
}

static NSString *ZL2AssetFormatDownloadCount(NSNumber *downloads) {
    if (!downloads) return @"0";
    NSInteger dl = [downloads integerValue];
    if (dl >= 100000000) {
        NSString *raw = [NSString stringWithFormat:localize(@"ame369.asearch.dl_yi_fmt", @"%.1f亿"), dl / 100000000.0];
        return ZL2AssetFormatTrimZero(raw);
    }
    if (dl >= 10000) {
        NSString *raw = [NSString stringWithFormat:localize(@"ame369.asearch.dl_wan_fmt", @"%.1f万"), dl / 10000.0];
        return ZL2AssetFormatTrimZero(raw);
    }
    return [NSString stringWithFormat:@"%ld", (long)dl];
}

// 搜索结果分页页大小（旧页六类 loadXxxList 统一 @30；7.0-UI-16 页码控制器沿用，
// 整页替换语义下仍以"满页 30 条"判定 hasNext）
static NSInteger const ZL2AssetSearchPageSize = 30;

#pragma mark - 结果卡 Cell（7.0-UI-16：ZL2 _Search.Result 真机截图逐元素对齐）

// 卡片结构（用户上传 ZL2 真机截图 2026-10-22 像素级对齐）：
//   卡（surfaceContainer / radiusL / 内边距 12）
//   ├ 左图标 72×72 radiusM（ZL2 72dp 卡图；IconLoader 占位 → 异步真实图标）
//   ├ 标题行：名称（fontTitleMedium）+ " | 作者: X"（fontBodyMedium 次级色，
//   │  ZL2 "标题 | 作者: X" 单行同排；HorizontalStack 语义隐藏自收）
//   ├ 描述 2 行（fontBodyMedium / onSurfaceVariant）
//   ├ 标签行（categories 空格连接 / fontLabelMedium / onSurfaceVariant）
//   ├ 右上来源徽标（CurseForge 橙 / Modrinth 绿——平台品牌身份色，ZL2 上游
//   │  PlatformBadge 同口径；主题令牌体系外的例外，语义=平台识别非主题化 UI）
//   └ 右列：⬇ 下载量（万/亿中文量级）+ ♡ 收藏（FavoriteToggleLabel 语义）
//   旧版 56×56 图标 + 名称/作者/下载点赞三行形态由本形态取代（真机截图口径）。
@interface ZL2AssetResultCell : UITableViewCell

@property (nonatomic, strong) UIView *cardView;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *authorLabel;
@property (nonatomic, strong) UILabel *descLabel;
@property (nonatomic, strong) UILabel *tagsLabel;
@property (nonatomic, strong) UIView *sourceBadgeView;
@property (nonatomic, strong) UILabel *sourceBadgeLabel;
@property (nonatomic, strong) UIImageView *downloadsIconView;
@property (nonatomic, strong) UILabel *downloadsLabel;
@property (nonatomic, strong) UIControl *favoriteControl;
@property (nonatomic, strong) UIImageView *favoriteIconView;
@property (nonatomic, strong) UILabel *favoriteLabel;
@property (nonatomic, copy) void (^onFavorite)(void);

- (void)ame_configureWithData:(NSDictionary *)data
              placeholderName:(NSString *)symbolName
               fallbackSymbol:(NSString *)fallbackName;

@end

// 平台品牌徽标色（ZL2 上游 CurseForge #F16436 / Modrinth #02AF7C 对齐；
// 非主题令牌例外的依据见卡头注释）
static UIColor *ZL2AssetSourceBadgeColor(NSInteger apiSource) {
    if (apiSource == 2) {
        return [UIColor colorWithRed:0.945 green:0.392 blue:0.212 alpha:1.0];
    }
    return [UIColor colorWithRed:0.008 green:0.686 blue:0.486 alpha:1.0];
}

@implementation ZL2AssetResultCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _cardView = [[UIView alloc] init];
        _cardView.backgroundColor = [ZL2Theme surfaceContainer];
        _cardView.layer.cornerRadius = [ZL2Theme radiusL];
        _cardView.layer.masksToBounds = YES;
        _cardView.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_cardView];

        _iconView = [[UIImageView alloc] init];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.layer.cornerRadius = [ZL2Theme radiusM];
        _iconView.layer.masksToBounds = YES;
        _iconView.translatesAutoresizingMaskIntoConstraints = NO;
        [_cardView addSubview:_iconView];

        // 标题行（HorizontalStack：名称压缩截断优先，作者行隐藏自收）
        UIStackView *titleStack = [[UIStackView alloc] init];
        titleStack.axis = UILayoutConstraintAxisHorizontal;
        titleStack.alignment = UIStackViewAlignmentCenter;
        titleStack.spacing = 6;
        titleStack.translatesAutoresizingMaskIntoConstraints = NO;
        [_cardView addSubview:titleStack];

        _nameLabel = [[UILabel alloc] init];
        _nameLabel.font = [ZL2Theme fontTitleMedium];
        _nameLabel.textColor = [ZL2Theme onSurface];
        _nameLabel.numberOfLines = 1;
        _nameLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [titleStack addArrangedSubview:_nameLabel];

        _authorLabel = [[UILabel alloc] init];
        _authorLabel.font = [ZL2Theme fontBodyMedium];
        _authorLabel.textColor = [ZL2Theme onSurfaceVariant];
        _authorLabel.numberOfLines = 1;
        _authorLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [titleStack addArrangedSubview:_authorLabel];
        [_nameLabel setContentCompressionResistancePriority:749 forAxis:UILayoutConstraintAxisHorizontal];
        [_authorLabel setContentCompressionResistancePriority:750 forAxis:UILayoutConstraintAxisHorizontal];
        [_authorLabel setContentHuggingPriority:251 forAxis:UILayoutConstraintAxisHorizontal];

        _sourceBadgeView = [[UIView alloc] init];
        _sourceBadgeView.layer.cornerRadius = 10;
        _sourceBadgeView.layer.masksToBounds = YES;
        _sourceBadgeView.translatesAutoresizingMaskIntoConstraints = NO;
        [_cardView addSubview:_sourceBadgeView];

        _sourceBadgeLabel = [[UILabel alloc] init];
        _sourceBadgeLabel.font = [ZL2Theme fontLabelMedium];
        _sourceBadgeLabel.textColor = [UIColor whiteColor];
        _sourceBadgeLabel.numberOfLines = 1;
        _sourceBadgeLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [_sourceBadgeView addSubview:_sourceBadgeLabel];

        _descLabel = [[UILabel alloc] init];
        _descLabel.font = [ZL2Theme fontBodyMedium];
        _descLabel.textColor = [ZL2Theme onSurfaceVariant];
        _descLabel.numberOfLines = 2;
        _descLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [_cardView addSubview:_descLabel];

        _tagsLabel = [[UILabel alloc] init];
        _tagsLabel.font = [ZL2Theme fontLabelMedium];
        _tagsLabel.textColor = [ZL2Theme onSurfaceVariant];
        _tagsLabel.numberOfLines = 1;
        _tagsLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [_cardView addSubview:_tagsLabel];

        // 右列（下载量 + 收藏，ZL2 卡右侧上下两行）
        _downloadsIconView = [[UIImageView alloc] init];
        _downloadsIconView.contentMode = UIViewContentModeScaleAspectFit;
        _downloadsIconView.translatesAutoresizingMaskIntoConstraints = NO;
        _downloadsIconView.userInteractionEnabled = NO;
        [_cardView addSubview:_downloadsIconView];

        _downloadsLabel = [[UILabel alloc] init];
        _downloadsLabel.font = [ZL2Theme fontLabelLarge];
        _downloadsLabel.textColor = [ZL2Theme onSurface];
        _downloadsLabel.numberOfLines = 1;
        _downloadsLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [_cardView addSubview:_downloadsLabel];

        _favoriteControl = [[UIControl alloc] init];
        _favoriteControl.translatesAutoresizingMaskIntoConstraints = NO;
        _favoriteControl.isAccessibilityElement = YES;
        _favoriteControl.accessibilityLabel = localize(@"ame369.common.favorites", @"收藏");
        _favoriteControl.accessibilityTraits = UIAccessibilityTraitButton;
        [_favoriteControl addTarget:self
                             action:@selector(ame_favoriteTapped)
                   forControlEvents:UIControlEventTouchUpInside];
        [_cardView addSubview:_favoriteControl];

        _favoriteIconView = [[UIImageView alloc] init];
        _favoriteIconView.contentMode = UIViewContentModeScaleAspectFit;
        _favoriteIconView.translatesAutoresizingMaskIntoConstraints = NO;
        _favoriteIconView.userInteractionEnabled = NO;
        [_favoriteControl addSubview:_favoriteIconView];

        _favoriteLabel = [[UILabel alloc] init];
        // ★ Task429：收藏钮加大——label 随图标升到 LabelLarge（14pt 图标时代挤成小字）
        _favoriteLabel.font = [ZL2Theme fontLabelLarge];
        _favoriteLabel.textColor = [ZL2Theme onSurfaceVariant];
        _favoriteLabel.numberOfLines = 1;
        _favoriteLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _favoriteLabel.userInteractionEnabled = NO;
        [_favoriteControl addSubview:_favoriteLabel];

        [NSLayoutConstraint activateConstraints:@[
            [_cardView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:12],
            [_cardView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-12],
            [_cardView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:4],
            [_cardView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-4],

            [_iconView.leadingAnchor constraintEqualToAnchor:_cardView.leadingAnchor constant:12],
            [_iconView.centerYAnchor constraintEqualToAnchor:_cardView.centerYAnchor],
            [_iconView.widthAnchor constraintEqualToConstant:72],
            [_iconView.heightAnchor constraintEqualToConstant:72],

            [_sourceBadgeView.topAnchor constraintEqualToAnchor:_cardView.topAnchor constant:10],
            [_sourceBadgeView.trailingAnchor constraintEqualToAnchor:_cardView.trailingAnchor constant:-12],
            [_sourceBadgeView.heightAnchor constraintEqualToConstant:20],

            [_sourceBadgeLabel.leadingAnchor constraintEqualToAnchor:_sourceBadgeView.leadingAnchor constant:8],
            [_sourceBadgeLabel.trailingAnchor constraintEqualToAnchor:_sourceBadgeView.trailingAnchor constant:-8],
            [_sourceBadgeLabel.centerYAnchor constraintEqualToAnchor:_sourceBadgeView.centerYAnchor],

            [titleStack.topAnchor constraintEqualToAnchor:_cardView.topAnchor constant:12],
            [titleStack.leadingAnchor constraintEqualToAnchor:_iconView.trailingAnchor constant:12],
            [titleStack.trailingAnchor constraintLessThanOrEqualToAnchor:_downloadsLabel.leadingAnchor constant:-10],

            [_downloadsIconView.centerYAnchor constraintEqualToAnchor:_downloadsLabel.centerYAnchor],
            [_downloadsIconView.trailingAnchor constraintEqualToAnchor:_downloadsLabel.leadingAnchor constant:-4],
            [_downloadsIconView.widthAnchor constraintEqualToConstant:13],
            [_downloadsIconView.heightAnchor constraintEqualToConstant:13],
            // ★ Task373：下载量行铺在来源徽章下方（原 top=card+14 与徽章
            //   y∈[10,30] 同区 → 装机 IMG_0542 实锤 "↓ 2000万"与 "Modrinth"
            //   完全重叠成 "2Modrinth万"）。改为锚徽章底部 + 6，右列三层
            //   （徽章/下载量/收藏）自上而下互不侵入。
            [_downloadsLabel.topAnchor constraintEqualToAnchor:_sourceBadgeView.bottomAnchor constant:6],
            [_downloadsLabel.trailingAnchor constraintEqualToAnchor:_cardView.trailingAnchor constant:-12],

            // ★ Task429：收藏钮加大（用户复诉"收藏按钮太小了"）——对齐 ZL2
            //   FavoriteToggleLabel 的图标口径（按 ID 页 22pt 心形同款）与 Apple
            //   HIG 44pt 最小命中面：图标 14→22、label Medium→Large、控件定高
            //   44/定宽 ≥64（含 12pt 左侧隐形命中冗余，视觉内容保持右对齐紧凑），
            //   顶部间距 12→6 抵消高度增长，新增底缘 ≤ 约束把右列链纳入卡片自增高
            //   （右列总高 10+20+6+17+6+44=103+8 底距 → 卡高 ~111，左列 ~100 取 max）。
            [_favoriteControl.topAnchor constraintEqualToAnchor:_downloadsLabel.bottomAnchor constant:6],
            [_favoriteControl.trailingAnchor constraintEqualToAnchor:_cardView.trailingAnchor constant:-12],
            [_favoriteControl.heightAnchor constraintEqualToConstant:44],
            [_favoriteControl.widthAnchor constraintGreaterThanOrEqualToConstant:64],
            [_favoriteControl.bottomAnchor constraintLessThanOrEqualToAnchor:_cardView.bottomAnchor constant:-8],

            [_favoriteIconView.leadingAnchor constraintEqualToAnchor:_favoriteControl.leadingAnchor constant:12],
            [_favoriteIconView.centerYAnchor constraintEqualToAnchor:_favoriteControl.centerYAnchor],
            [_favoriteIconView.widthAnchor constraintEqualToConstant:22],
            [_favoriteIconView.heightAnchor constraintEqualToConstant:22],

            [_favoriteLabel.leadingAnchor constraintEqualToAnchor:_favoriteIconView.trailingAnchor constant:6],
            [_favoriteLabel.trailingAnchor constraintEqualToAnchor:_favoriteControl.trailingAnchor],
            [_favoriteLabel.centerYAnchor constraintEqualToAnchor:_favoriteControl.centerYAnchor],

            [_descLabel.topAnchor constraintEqualToAnchor:titleStack.bottomAnchor constant:5],
            [_descLabel.leadingAnchor constraintEqualToAnchor:_iconView.trailingAnchor constant:12],
            [_descLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_downloadsLabel.leadingAnchor constant:-12],
            // ★ Task373：描述/标签尾部额外避让收藏钮（IMG_0542 首卡描述长尾
            //   压进 "♡ 收藏" 区实锤）——双 ≤ 取 min，右列整柱都是文本禁区
            [_descLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_favoriteControl.leadingAnchor constant:-12],

            [_tagsLabel.topAnchor constraintEqualToAnchor:_descLabel.bottomAnchor constant:5],
            [_tagsLabel.leadingAnchor constraintEqualToAnchor:_iconView.trailingAnchor constant:12],
            [_tagsLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_downloadsLabel.leadingAnchor constant:-12],
            [_tagsLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_favoriteControl.leadingAnchor constant:-12],
            [_tagsLabel.bottomAnchor constraintLessThanOrEqualToAnchor:_cardView.bottomAnchor constant:-10],
        ]];
    }
    return self;
}

- (void)ame_favoriteTapped {
    if (self.onFavorite) self.onFavorite();
}

- (void)ame_setFavorite:(BOOL)favorite {
    UIImage *heart = [UIImage systemImageNamed:(favorite ? @"heart.fill" : @"heart")];
    self.favoriteIconView.image = [heart imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    self.favoriteIconView.tintColor = favorite ? [ZL2Theme tertiary] : [ZL2Theme onSurfaceVariant];
    self.favoriteLabel.text = localize(@"ame369.common.favorites", @"收藏");
    self.favoriteLabel.textColor = favorite ? [ZL2Theme tertiary] : [ZL2Theme onSurfaceVariant];
    self.favoriteControl.accessibilityLabel = favorite ? localize(@"ame369.asearch.unfavorite", @"取消收藏") : localize(@"ame369.common.favorites", @"收藏");
}

// 旧页 cell 同款：高亮态压暗卡片（ZL2 Compose 的 ripple 等价物）
- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    [super setHighlighted:highlighted animated:animated];
    self.cardView.alpha = highlighted ? 0.7 : 1.0;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.onFavorite = nil;
    [self ame_setFavorite:NO];
    self.nameLabel.text = nil;
    self.authorLabel.text = nil;
    self.authorLabel.hidden = NO;
    self.descLabel.text = nil;
    self.descLabel.hidden = NO;
    self.tagsLabel.text = nil;
    self.tagsLabel.hidden = NO;
    self.sourceBadgeLabel.text = nil;
    // 图标复位为占位形态（IconLoader 加载时会重设占位图，这里复位形态属性）
    self.iconView.contentMode = UIViewContentModeScaleAspectFit;
    self.iconView.tintColor = [ZL2Theme onSurfaceVariant];
}

- (void)ame_configureWithData:(NSDictionary *)data
              placeholderName:(NSString *)symbolName
               fallbackSymbol:(NSString *)fallbackName {
    // 占位图：类型 SF 符号（模板渲染，加载中/失败均显示，旧页 cell 同款）
    UIImage *symbol = ZL2AssetSystemImage(symbolName, fallbackName);
    UIImage *placeholder = [symbol imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    self.iconView.image = placeholder;
    self.iconView.tintColor = [ZL2Theme onSurfaceVariant];
    self.iconView.contentMode = UIViewContentModeScaleAspectFit;

    // 名称（旧页 cell：title ?: slug ?: Unknown）
    NSString *title = data[@"title"];
    if (![title isKindOfClass:[NSString class]] || title.length == 0) title = data[@"slug"];
    if (![title isKindOfClass:[NSString class]] || title.length == 0) title = @"Unknown";
    self.nameLabel.text = title;

    // 作者（ZL2 "标题 | 作者: X" 同排语义；CF/Modrinth 均补齐 author 键）
    NSString *author = data[@"author"];
    if ([author isKindOfClass:[NSString class]] && author.length > 0) {
        self.authorLabel.text = [NSString stringWithFormat:localize(@"ame369.asearch.author_fmt", @"| 作者: %@"), author];
        self.authorLabel.hidden = NO;
    } else {
        self.authorLabel.text = nil;
        self.authorLabel.hidden = YES;
    }

    // 描述（2 行截断，ZL2 卡描述行）
    NSString *desc = data[@"description"];
    if (![desc isKindOfClass:[NSString class]]) desc = @"";
    self.descLabel.text = desc;
    self.descLabel.hidden = (desc.length == 0);

    // 标签行（categories 空格连接；CF 侧暂无 id→名映射表，空数组整行隐藏）
    NSMutableString *tags = [NSMutableString string];
    NSArray *categories = data[@"categories"];
    if ([categories isKindOfClass:[NSArray class]]) {
        for (NSString *category in categories) {
            if (![category isKindOfClass:[NSString class]] || category.length == 0) continue;
            if (tags.length > 0) [tags appendString:@" "];
            [tags appendString:category];
        }
    }
    self.tagsLabel.text = tags;
    self.tagsLabel.hidden = (tags.length == 0);

    // 来源徽标（apiSource 项内优先：收藏快照/双源混排都能正确显示平台身份）
    NSInteger source = [data[@"apiSource"] isKindOfClass:[NSNumber class]]
        ? [data[@"apiSource"] integerValue] : 1;
    self.sourceBadgeView.backgroundColor = ZL2AssetSourceBadgeColor(source);
    self.sourceBadgeLabel.text = (source == 2) ? @"CurseForge" : @"Modrinth";

    // 下载量（ZL2 中文量级：⬇ 1.9万）
    UIImage *downloadsSymbol = ZL2AssetSystemImage(@"arrow.down", @"arrow.down");
    self.downloadsIconView.image = [downloadsSymbol imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    self.downloadsIconView.tintColor = [ZL2Theme onSurfaceVariant];
    self.downloadsLabel.text = ZL2AssetFormatDownloadCount(data[@"downloads"]);

    // 图标异步加载（IconLoader 72pt 对齐 ZL2 72dp 卡图；取消旧请求 → 占位 →
    // 双层缓存 → 降采样 → CDN 镜像 → 兜底；旧页 cell loadIconFromURL 同款二次校验）
    NSString *iconUrl = data[@"imageUrl"];
    if (![iconUrl isKindOfClass:[NSString class]] || iconUrl.length == 0) iconUrl = data[@"icon_url"];
    __weak typeof(self) weakSelf = self;
    [IconLoader loadIconForImageView:self.iconView
                                 URL:iconUrl
                         placeholder:placeholder
                            fallback:placeholder
                          targetSize:CGSizeMake(72, 72)
                             options:IconLoaderOptionsDefault
                          completion:^(UIImage *image) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || !image) return;
        // 真实项目图标 AspectFill 填充，覆盖占位 SF 符号的 AspectFit 形态
        strongSelf.iconView.contentMode = UIViewContentModeScaleAspectFill;
        // [UIColor clearColor] = 壳 container 同款透明容器判例（非主题色硬编码，
        // 语义为解除模板着色，ZL2DownloadViewController/旧下载页 cell 同款）
        strongSelf.iconView.tintColor = [UIColor clearColor];
    }];
}

@end

// 游戏版本选择弹层的数据源/委托（独立小类：主页面已是结果列表的
// dataSource/delegate，二表共存时按指针分流会让每个回调都长出 if 分叉，
// 内聚到 handler 更贴近 ZL2 版本筛选对话框的独立语义）
@interface ZL2VersionSheetHandler : NSObject <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) NSArray<NSString *> *allVersions;   // 全量版本号（去重去 latest-*）
@property (nonatomic, copy) NSString *filterText;                 // 弹层内搜索词
@property (nonatomic, weak) UITableView *table;
@property (nonatomic, copy) void (^onPick)(NSString *versionId);
- (void)reloadFilterWithText:(NSString *)text;
@end

@implementation ZL2VersionSheetHandler

- (NSArray<NSString *> *)ame_visibleVersions {
    NSString *needle = [self.filterText stringByReplacingOccurrencesOfString:@" " withString:@""];
    if (needle.length == 0) return self.allVersions;
    NSMutableArray<NSString *> *visible = [NSMutableArray array];
    for (NSString *version in self.allVersions) {
        if (!version) continue;
        if ([version localizedCaseInsensitiveContainsString:needle]) {
            [visible addObject:version];
        }
    }
    return visible;
}

- (void)reloadFilterWithText:(NSString *)text {
    self.filterText = text;
    [self.table reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[self ame_visibleVersions].count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"ZL2VersionSheetCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                      reuseIdentifier:@"ZL2VersionSheetCell"];
        cell.backgroundColor = [UIColor clearColor];
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        cell.textLabel.font = [ZL2Theme fontBodyLarge];
        cell.textLabel.textColor = [ZL2Theme onSurface];
    }
    NSArray<NSString *> *visible = [self ame_visibleVersions];
    if (indexPath.row < (NSInteger)visible.count) {
        cell.textLabel.text = visible[indexPath.row];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:NO];
    NSArray<NSString *> *visible = [self ame_visibleVersions];
    if (indexPath.row >= (NSInteger)visible.count) return;
    if (self.onPick) self.onPick(visible[indexPath.row]);
}

@end

#pragma mark - 主页面

@interface ZL2AssetSearchViewController () <
    UITableViewDataSource, UITableViewDelegate,
    ZL2VersionListPageDelegate>

// 构造入参（init 注入后只读）
@property (nonatomic, assign, readwrite) ZL2AssetSearchType assetType;
@property (nonatomic, copy, readwrite) NSString *pageTitle;

// ★Task496-B：底部弹层高度域自适应（设计上限/候选高 → MIN(上限, 视口高-56)，保底 160）
- (CGFloat)ame496b_sheetContentHeightCap:(CGFloat)designCap candidate:(CGFloat)candidate;

// 结果列表与空态
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIView *emptyContainer;
@property (nonatomic, strong) UIImageView *emptyIconView;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong) UIActivityIndicatorView *loadingIndicator;

// 右侧筛选面板（7.0-UI-16：ZL2 SearchAssetsScreen 右栏真机对齐——
// 搜索名称 / 游戏版本 / 导入整合包 / 目标平台 / 排序方式）
@property (nonatomic, strong) UIView *filterPanel;
// ★Task500-B：右栏筛选面板竖向滚动宿主（矮视口 / macOS 可调窗口下面板内容
//   高于视口时原约束链 filterPanel.top=safe+8 + panelStack 四钉（panelStack 高度
//   下限）与 filterPanel.bottom≤view.bottom 冲突 → required 断链 = 筛选项
//   被剪且不可达。改后面板在 _panelScroll 内滚动：内容短 = hug@996 恰包内容；
//   内容长 = bottom-fill@995 让视口充满、内容内部滚动，required 链恒可满足）
@property (nonatomic, strong) UIScrollView *panelScroll;
@property (nonatomic, strong) UIView *panelContent;
@property (nonatomic, strong) NSLayoutConstraint *panelWidthConstraint;   // 宽态 300
@property (nonatomic, strong) NSLayoutConstraint *tableToPanelConstraint; // 列表随面板收窄
@property (nonatomic, strong) ZL2M3SearchBar *nameSearchBar;
@property (nonatomic, strong) UIControl *versionFieldControl;
@property (nonatomic, strong) UILabel *versionFieldValueLabel;
@property (nonatomic, strong) UIButton *importButton;      // 整合包类型独有
@property (nonatomic, strong) UIControl *platformControl;
@property (nonatomic, strong) UIView *platformChipView;
@property (nonatomic, strong) UILabel *platformChipLabel;
@property (nonatomic, strong) UIControl *sortControl;
@property (nonatomic, strong) UIView *sortChipView;
@property (nonatomic, strong) UILabel *sortChipLabel;

// 页码控制器（ZL2 PageController：1 / 500 + 前后翻页，真机截图口径）
@property (nonatomic, strong) UIView *paginationBar;
@property (nonatomic, strong) UIButton *prevPageButton;
@property (nonatomic, strong) UIButton *nextPageButton;
@property (nonatomic, strong) UILabel *pageInfoLabel;

// 搜索状态
@property (nonatomic, copy) NSString *searchQuery;
@property (nonatomic, copy) NSString *sortField;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *results;
@property (nonatomic, assign) NSInteger currentOffset;
@property (nonatomic, assign) BOOL hasMore;
@property (nonatomic, assign) BOOL inFlight;
@property (nonatomic, assign) BOOL hasSearched;
@property (nonatomic, assign) NSInteger requestGeneration;   // 过期响应防护（搜索词/排序变更即失效）
@property (nonatomic, assign) NSInteger inputGeneration;     // 0.5s 防抖代际
@property (nonatomic, assign) BOOL pendingSearchAfterFlight; // 请求期间到达的新搜索（latest-wins）

// 页码与筛选状态（7.0-UI-16）
@property (nonatomic, assign) NSInteger currentPage;         // 1-based 页码
@property (nonatomic, assign) NSUInteger knownTotalCount;    // 搜索响应 total；0 = 总数未知
@property (nonatomic, copy) NSString *gameVersionFilter;     // nil/空 = 不限版本
@property (nonatomic, assign) NSInteger platformOverride;    // 0=按下载源偏好（★Task428 起聚合为默认档） 1=Modrinth 2=CurseForge 3=聚合
@property (nonatomic, strong) UIView *versionSheetContent;   // 版本选择弹层内容（展示期持有）
@property (nonatomic, strong) NSObject *sheetHandler;        // ZL2VersionSheetHandler（弹层期持有）
// ★Task496-B：版本弹层键盘避让观察者（弹层期持有，onDismiss 摘除）
@property (nonatomic, strong, nullable) id versionSheetKeyboardObserver;
@property (nonatomic, copy) NSString *categoryFilter;         // Task316：分类 slug；nil/空 = 不限分类
@property (nonatomic, strong) UIControl *categoryFieldControl;// Task316：分类字段（ZL2 右栏同位）
@property (nonatomic, strong) UILabel *categoryFieldValueLabel;
@property (nonatomic, strong) UIView *categorySheetContent;   // 分类弹层内容（展示期持有）

// ★Task428（4.4）：CF 分类树缓存（源=CurseForge 档右栏分类值域——slug/name
// 键，后台拉取一次按类型缓存；nil/空 = 未拉取或失败 → 回退 Modrinth 口径表）
@property (nonatomic, strong, nullable) NSArray<NSDictionary<NSString *, NSString *> *> *ame428_cfCategoryTable;
@property (nonatomic, copy, nullable) NSString *ame428_cfCategoryType;   // 缓存对应的类型 token
@property (nonatomic, assign) BOOL ame428_cfCategoryFetchDone;           // 本会话已尝试拉取（防重复打网）

// Task323：加载器筛选（Prisma1 DownloadViewController 侧栏加载器组同语义；
// 仅模组/整合包类型暴露；值域 = fabric/forge/quilt/neoforge，nil = 不限。
// 两平台 API 层既有消费端：CurseForgeAPI ame173 loader→modLoaderType 映射 /
// ModrinthAPI facets categories:<loader>）
@property (nonatomic, copy) NSString *loaderFilter;           // nil/空 = 不限加载器
@property (nonatomic, strong) UIControl *loaderFieldControl;  // 右栏加载器字段
@property (nonatomic, strong) UILabel *loaderFieldValueLabel;
@property (nonatomic, strong) UIView *loaderSheetContent;     // 加载器弹层内容（展示期持有）

// 排序值域（ZL2 PlatformSortField 真实值域 + 旧页既有 i18n 文案键）
@property (nonatomic, copy) NSArray<NSString *> *sortValues;
@property (nonatomic, copy) NSArray<NSString *> *sortTitleKeys;

// 版本页 pending（旧页 pendingDownloadType/pendingModpackDict 语义 1:1）
@property (nonatomic, copy) NSString *pendingDownloadType;
@property (nonatomic, strong) NSDictionary *pendingModpackDict;
@property (nonatomic, strong) ResourcePackItem *pendingResourcePackItem;
@property (nonatomic, strong) WorldItem *pendingWorldItem;
@property (nonatomic, strong) DataPackItem *pendingDataPackItem;   // Task323：数据包版本页回填

// 目标实例快照（旧页 targetProfileName 语义：打开页面时锁定，防操作期间切实例错写目录）
@property (nonatomic, copy) NSString *lockedProfileName;

// 收藏模式（7.0-UI-14）：数据源 = ZL2FavoritesStore，其余全链同构复用
@property (nonatomic, assign) BOOL favoritesMode;

// ★Task436 A2：收藏页筛选面板状态（分类/平台/加载器/按标题排序 + 远端刷新；
// 缺字段维度直通不过滤——收藏快照仅 Modrinth 侧携带 categories/loaders）
@property (nonatomic, copy, nullable) NSString *ame436_favCategoryFilter;   // slug；nil/空 = 不限
@property (nonatomic, assign) NSInteger ame436_favPlatformFilter;           // 0=全部 1=Modrinth 2=CurseForge
@property (nonatomic, copy) NSArray<NSString *> *ame436_favLoaderFilters;    // ★Task441 ④：加载器多选（fabric/forge/quilt/neoforge 子集；空=不限，命中任一即保留）
@property (nonatomic, assign) NSInteger ame436_favSortMode;                  // ★Task441 ④：排序多档 0=收藏时间序（默认）/1=标题 A-Z/2=下载量 多→少
@property (nonatomic, assign) BOOL ame436_favRefreshing;                    // 远端刷新在途（防重入）
@property (nonatomic, strong) UIView *ame436_favFilterBar;                  // 收藏筛选行容器（收藏模式独有）
@property (nonatomic, strong) UIScrollView *ame436_favFilterScroll;
@property (nonatomic, strong) UIStackView *ame436_favFilterStack;           // chips 横排
@property (nonatomic, strong) UIButton *ame436_favRefreshButton;
@property (nonatomic, strong) UIActivityIndicatorView *ame436_favRefreshSpinner;
@property (nonatomic, strong) UIView *ame436_favSheetContent;               // 筛选弹层内容（展示期持有）

// 整合包安装流的原版预装任务句柄（旧页 vanillaPreinstallTask 语义）
@property (nonatomic, strong) MinecraftResourceDownloadTask *vanillaPreinstallTask;

@end

@implementation ZL2AssetSearchViewController

#pragma mark - Lifecycle

- (instancetype)initWithType:(ZL2AssetSearchType)type title:(NSString *)title {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _assetType = type;
        _pageTitle = [title copy] ?: @"";
        _results = [NSMutableArray array];
        _searchQuery = @"";
        _sortField = @"relevance";   // ZL2 PlatformSearchFilter 缺省 RELEVANCE
        _hasMore = YES;
        _hasSearched = NO;
        _currentOffset = 0;
        _requestGeneration = 0;
        _inputGeneration = 0;
        _currentPage = 1;
        _knownTotalCount = 0;
        _platformOverride = 0;
        _gameVersionFilter = nil;
        _sortValues = @[@"relevance", @"downloads", @"follows", @"newest", @"updated"];
        // ZL2 PlatformSortField 语义（相关度/下载量/人气=关注/新创建/最近更新），
        // 文案复用旧页排序菜单既有 i18n 键（零新键）
        _sortTitleKeys = @[@"i18n_str_162", @"i18n_str_2061", @"i18n_str_2035", @"i18n_str_2064", @"i18n_str_2033"];
        // ★ Task323：FCL 语义加载器自动预选（Prisma1 DownloadViewController
        // Task179 autoApplyProfileFiltersIfNeeded 等价）——仅模组/整合包 tab，
        // 从当前选中实例反解加载器（ame_profileLoader）；用户可在右栏改/清。
        // 仅透传两平台均支持的四值（optifine/vanilla 不发，防 CF modLoaderType
        // 无映射空结果）。
        _loaderFilter = nil;
        if (type == ZL2AssetSearchTypeMod || type == ZL2AssetSearchTypeModpack) {
            NSString *profileLoader = [self ame_profileLoader];
            if ([profileLoader isEqualToString:@"fabric"] ||
                [profileLoader isEqualToString:@"forge"] ||
                [profileLoader isEqualToString:@"quilt"] ||
                [profileLoader isEqualToString:@"neoforge"]) {
                _loaderFilter = profileLoader;
            }
        }
    }
    return self;
}

- (instancetype)initWithFavorites {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _assetType = ZL2AssetSearchTypeMod;   // 占位（收藏模式按项内 projectType 分流）
        _pageTitle = localize(@"ame369.common.favorites", @"收藏");
        _favoritesMode = YES;
        _results = [NSMutableArray array];
        _searchQuery = @"";
        _sortField = @"relevance";
        _hasMore = NO;
        _hasSearched = YES;   // 收藏直出，不走网络搜索态
        _currentOffset = 0;
        _requestGeneration = 0;
        _inputGeneration = 0;
        _currentPage = 1;
        _knownTotalCount = 0;
        _platformOverride = 0;
        _gameVersionFilter = nil;
        _sortValues = @[];
        _sortTitleKeys = @[];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [ZL2Theme surface];

    // 旧页 targetProfileName 同款：打开页面瞬间快照当前选中实例
    // （DownloadViewController.m L695-701；下载完成回调统一用快照，防切实例错写）
    // ★ Task324：管理器改道入口显式透传 targetProfileName 时优先取透传值
    //   （Task265 目标实例语义保留：下载写入目标 = 调用方绑定实例，非当前选中）
    self.lockedProfileName = self.targetProfileName.length > 0
        ? self.targetProfileName
        : PLProfiles.current.selectedProfileName;

    [self buildViews];
    [self ame_applyFilterPanelAppearance];
    [self ame_refreshEmptyAndLoading];

    // ★Task428（4.4）：CF 起始档（偏好 curseforge；★Task432 起 world 不再
    //   强制 CF 特判，仅历史偏好显式存过 curseforge 时预取）CF 分类树
    //   （右栏分类值域切 CF 口径的数据源；聚合/Modrinth 档不拉）
    if (!self.favoritesMode) {
        [self ame428_prefetchCurseForgeCategoryTableIfNeeded];
    }

    if (self.favoritesMode) {
        [self ame_reloadFavorites];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(ame_favoritesDidChange:)
                                                     name:ZL2FavoritesDidChangeNotification
                                                   object:nil];
        return;
    }

    // 7.0-UI-16 进门即搜（ZL2 语义：SearchXXXScreen 初始即拉第 1 页浏览列表，
    // 无需先输入关键词——空关键词 + relevance 排序 = 热门浏览态；旧实现的
    // "搜索你感兴趣的X" 引导空态即用户实测"模组什么都不显示"的直接来源）
    [self ame_triggerSearchWithQuery:@""];
}

- (void)dealloc {
    if (self.favoritesMode) {
        [[NSNotificationCenter defaultCenter] removeObserver:self];
    }
    // 无 timer（防抖走 dispatch_after + 代际号自失效）；
    // IconLoader 对 imageView 弱引用，无需手动取消
}

#pragma mark - 类型派生表

// PLPreferences / projectType 口径令牌（旧页 currentAPIForTabType 同款键名）
- (NSString *)ame_typeToken {
    switch (self.assetType) {
        case ZL2AssetSearchTypeMod:          return @"mod";
        case ZL2AssetSearchTypeModpack:      return @"modpack";
        case ZL2AssetSearchTypeResourcePack: return @"resourcepack";
        case ZL2AssetSearchTypeWorld:        return @"world";
        case ZL2AssetSearchTypeShader:       return @"shader";
        case ZL2AssetSearchTypeDataPack:     return @"datapack";   // Task323
    }
    return @"mod";
}

// 搜索框占位（按类型区分中文文案，任务规格）
- (NSString *)ame_placeholderText {
    switch (self.assetType) {
        case ZL2AssetSearchTypeMod:          return localize(@"ame369.asearch.type.mod", @"搜索模组");
        case ZL2AssetSearchTypeModpack:      return localize(@"ame369.asearch.type.modpack", @"搜索整合包");
        case ZL2AssetSearchTypeResourcePack: return localize(@"ame369.asearch.type.resourcepack", @"搜索资源包");
        case ZL2AssetSearchTypeWorld:        return localize(@"ame369.asearch.type.world", @"搜索存档");
        case ZL2AssetSearchTypeShader:       return localize(@"ame369.asearch.type.shader", @"搜索光影包");
        case ZL2AssetSearchTypeDataPack:     return localize(@"ame369.asearch.type.datapack", @"搜索数据包");   // Task323
    }
    return localize(@"ame369.common.search", @"搜索");
}

// 引导空态文案（初始未搜索时，ZL2 式引导）
- (NSString *)ame_guideSymbol {
    switch (self.assetType) {
        case ZL2AssetSearchTypeMod:          return @"puzzlepiece";
        case ZL2AssetSearchTypeModpack:      return @"archivebox";
        case ZL2AssetSearchTypeResourcePack: return @"paintbrush";
        case ZL2AssetSearchTypeWorld:        return @"globe";
        case ZL2AssetSearchTypeShader:       return @"lightbulb";
        case ZL2AssetSearchTypeDataPack:     return @"doc.text";   // Task323（SF1.0）
    }
    return @"magnifyingglass";
}

// API 来源口径（旧页 apiSourceForType:/currentAPIForTabType: 等价：
// 六类统一按 PLPreferences 下载源偏好；1=Modrinth 2=CurseForge 3=聚合。
// ★Task432（存档轨放开双源）：原「world 强制 CurseForge——Modrinth 无
// project_type:world facet」特判摘除——ModrinthAPI facets 链既有
// project_type:world 直通（ame429_A_FacetsStringForFilters 加载器禁发表
// 亦含 world），ZL2AggregatedSearchService 双源并行/单源降级全链复用，
// 实现形态与模组/整合包轨同构。
// ★Task428（4.3）：新增 3=聚合档且为默认档——旧档"聚合只在旧下载页可达，
// ZL2 主路径不可见"的纠错。platformOverride=0（未显式选择）时仅历史偏好
// 显式存过 CurseForge 的跟随，其余（modrinth/aggregate/全新安装）一律落
// 聚合默认；选择项经 ame_applyPlatform: 持久化（含 "aggregate"，旧页同值域）
- (NSInteger)ame_apiSourceForType {
    if (self.platformOverride == 1) return 1;
    if (self.platformOverride == 2) return 2;
    if (self.platformOverride == 3) return 3;
    NSString *source = [PLPreferences currentDownloadSourceForType:[self ame_typeToken]];
    return [source isEqualToString:@"curseforge"] ? 2 : 3;
}

// ★Task428（4.3）：聚合档判定（消费 ZL2AggregatedSearchService；收藏页不聚合。
//   ★Task432：原「world 不聚合——world 强制 CurseForge」随存档轨双源放开
//   一并退役，world 与其它轨同口径进聚合）
- (BOOL)ame_isAggregateMode {
    if (self.favoritesMode) return NO;
    return [self ame_apiSourceForType] == 3;
}

- (id)ame_searchAPI {
    return ([self ame_apiSourceForType] == 2) ? (id)[CurseForgeAPI sharedInstance]
                                              : (id)[ModrinthAPI sharedInstance];
}

// 旧页 currentProfileMinecraftVersion 等价移植（L2643-2650，不链接旧页本体）：
// selectedProfile.lastVersionId → ModpackExportService.parseVersionId → minecraft
- (NSString *)ame_profileMinecraftVersion {
    NSDictionary *profile = PLProfiles.current.selectedProfile;
    NSString *lastVersionId = profile[@"lastVersionId"];
    if (![lastVersionId isKindOfClass:[NSString class]] || lastVersionId.length == 0) return nil;
    NSDictionary *parsed = [ModpackExportService parseVersionId:lastVersionId];
    return parsed[@"minecraft"];
}

// 旧页 currentProfileLoader 等价移植（L2654-2661）
- (NSString *)ame_profileLoader {
    NSDictionary *profile = PLProfiles.current.selectedProfile;
    NSString *lastVersionId = profile[@"lastVersionId"];
    if (![lastVersionId isKindOfClass:[NSString class]] || lastVersionId.length == 0) return nil;
    NSDictionary *parsed = [ModpackExportService parseVersionId:lastVersionId];
    return parsed[@"loader"];
}

#pragma mark - Layout

- (void)buildViews {
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    BOOL isSearchMode = !self.favoritesMode;

    // ① 右侧筛选面板（ZL2 SearchAssetsScreen 右栏真机对齐：搜索名称 /
    //    游戏版本 / 导入整合包 / 目标平台 / 排序方式；仅搜索域——★Task436 A2
    //    收藏页改用顶部筛选行 ame436_favFilterBar，不再「整体隐藏」缺筛选）
    //    ★Task500-B：宿主迁入 _panelScroll（面板自身可竖向滚动，语义见属性区注记）
    _panelScroll = [[UIScrollView alloc] init];
    _panelScroll.backgroundColor = [UIColor clearColor];
    _panelScroll.alwaysBounceVertical = YES;
    _panelScroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    _panelScroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_panelScroll];

    _panelContent = [[UIView alloc] init];
    _panelContent.translatesAutoresizingMaskIntoConstraints = NO;
    [_panelScroll addSubview:_panelContent];

    _filterPanel = [[UIView alloc] init];
    _filterPanel.backgroundColor = [UIColor clearColor];
    _filterPanel.translatesAutoresizingMaskIntoConstraints = NO;
    [_panelContent addSubview:_filterPanel];

    UIStackView *panelStack = [[UIStackView alloc] init];
    panelStack.axis = UILayoutConstraintAxisVertical;
    panelStack.alignment = UIStackViewAlignmentFill;
    panelStack.spacing = 10;
    panelStack.translatesAutoresizingMaskIntoConstraints = NO;
    [_filterPanel addSubview:panelStack];

    // 搜索名称（ZL2M3SearchBar 组件复用：0.5s 防抖 + return 立即搜）
    _nameSearchBar = [[ZL2M3SearchBar alloc] init];
    _nameSearchBar.placeholder = localize(@"dl.asset.filter.name", nil);
    _nameSearchBar.accessibilityLabel = localize(@"dl.asset.filter.name", nil);
    [panelStack addArrangedSubview:_nameSearchBar];

    // 游戏版本字段（点开版本选择弹层；筛选生效时显示已选版本号）
    UIImage *magnifier = ZL2AssetSystemImage(@"magnifyingglass", @"search");
    UILabel *versionValueLabel = nil;
    _versionFieldControl = [self ame_panelFieldControlWithIcon:magnifier
                                                    valueLabel:&versionValueLabel];
    _versionFieldValueLabel = versionValueLabel;
    _versionFieldControl.isAccessibilityElement = YES;
    _versionFieldControl.accessibilityLabel = localize(@"dl.asset.filter.version", nil);
    _versionFieldControl.accessibilityTraits = UIAccessibilityTraitButton;
    [_versionFieldControl addTarget:self
                             action:@selector(ame_versionFieldTapped)
                   forControlEvents:UIControlEventTouchUpInside];
    [panelStack addArrangedSubview:_versionFieldControl];

    // 分类字段（Task316 ZL2 筛选同步：SearchModScreen 分类同位；slug 表见
    // ame_categoryTableForType，Modrinth categories facet / CurseForge categories=id）
    // Task323：表空类型（数据包）不展示死字段（ame_categoryFieldTapped 空表早退
    // 的旧口径升级为创建期隐藏）
    if (!self.favoritesMode && [self ame_categoryTableForType].count > 0) {
        UIImage *tagIcon = ZL2AssetSystemImage(@"tag", @"tag");
        UILabel *categoryValueLabel = nil;
        _categoryFieldControl = [self ame_panelFieldControlWithIcon:tagIcon
                                                         valueLabel:&categoryValueLabel];
        _categoryFieldValueLabel = categoryValueLabel;
        _categoryFieldControl.isAccessibilityElement = YES;
        _categoryFieldControl.accessibilityLabel = localize(@"dl.asset.filter.category", nil);
        _categoryFieldControl.accessibilityTraits = UIAccessibilityTraitButton;
        [_categoryFieldControl addTarget:self
                                  action:@selector(ame_categoryFieldTapped)
                        forControlEvents:UIControlEventTouchUpInside];
        [panelStack addArrangedSubview:_categoryFieldControl];
    }

    // ★ Task323：加载器字段（Prisma1 侧栏加载器组同语义；仅模组/整合包；
    //   底部弹层五选：全部/Fabric/Forge/Quilt/NeoForge）
    if (!self.favoritesMode &&
        (self.assetType == ZL2AssetSearchTypeMod || self.assetType == ZL2AssetSearchTypeModpack)) {
        UIImage *loaderIcon = ZL2AssetSystemImage(@"wrench", @"gear");
        UILabel *loaderValueLabel = nil;
        _loaderFieldControl = [self ame_panelFieldControlWithIcon:loaderIcon
                                                       valueLabel:&loaderValueLabel];
        _loaderFieldValueLabel = loaderValueLabel;
        _loaderFieldControl.isAccessibilityElement = YES;
        _loaderFieldControl.accessibilityLabel = localize(@"ame369.common.loader", @"加载器");
        _loaderFieldControl.accessibilityTraits = UIAccessibilityTraitButton;
        [_loaderFieldControl addTarget:self
                                action:@selector(ame_loaderFieldTapped)
                      forControlEvents:UIControlEventTouchUpInside];
        [panelStack addArrangedSubview:_loaderFieldControl];
    }

    // 导入整合包（仅整合包类别展示，ZL2 SearchModPackScreen 同位按钮；
    // 1:1 复用旧页导入流：push ModpackImportViewController → 自带文件选择）
    if (self.assetType == ZL2AssetSearchTypeModpack) {
        _importButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _importButton.backgroundColor = [ZL2Theme surfaceContainer];
        _importButton.layer.cornerRadius = [ZL2Theme radiusM];
        _importButton.layer.masksToBounds = YES;
        _importButton.titleLabel.font = [ZL2Theme fontLabelLarge];
        [_importButton setTitle:localize(@"dl.asset.import", nil) forState:UIControlStateNormal];
        [_importButton setTitleColor:[ZL2Theme onSurface] forState:UIControlStateNormal];
        _importButton.translatesAutoresizingMaskIntoConstraints = NO;
        _importButton.accessibilityLabel = localize(@"dl.asset.import", nil);
        [_importButton addTarget:self
                          action:@selector(ame_importTapped)
                forControlEvents:UIControlEventTouchUpInside];
        [panelStack addArrangedSubview:_importButton];
    }

    // 目标平台双行下拉（label + 平台品牌色 chip + chevron；
    // ★Task432：存档不再强制 CurseForge 禁用，六类同权）
    UIView *platformChipView = nil;
    UILabel *platformChipLabel = nil;
    _platformControl = [self ame_panelDropdownControlWithLabelText:localize(@"dl.asset.filter.platform", nil)
                                                          chipView:&platformChipView
                                                         chipLabel:&platformChipLabel];
    _platformChipView = platformChipView;
    _platformChipLabel = platformChipLabel;
    _platformControl.accessibilityLabel = localize(@"dl.asset.filter.platform", nil);
    [_platformControl addTarget:self
                         action:@selector(ame_platformTapped)
               forControlEvents:UIControlEventTouchUpInside];
    [panelStack addArrangedSubview:_platformControl];
    // ★Task432：原「world 禁用目标平台下拉（userInteractionEnabled=NO +
    //   alpha 0.5）」特判摘除——存档轨与其它轨同权切换聚合/Modrinth/CurseForge。

    // 排序方式双行下拉（五档 PlatformSortField 与旧 chips 同值域）
    UIView *sortChipView = nil;
    UILabel *sortChipLabel = nil;
    _sortControl = [self ame_panelDropdownControlWithLabelText:localize(@"i18n_str_161", nil)
                                                      chipView:&sortChipView
                                                     chipLabel:&sortChipLabel];
    _sortChipView = sortChipView;
    _sortChipLabel = sortChipLabel;
    _sortControl.accessibilityLabel = localize(@"i18n_str_161", nil);
    [_sortControl addTarget:self
                     action:@selector(ame_sortTapped)
           forControlEvents:UIControlEventTouchUpInside];
    [panelStack addArrangedSubview:_sortControl];

    // ★Task436 A2：收藏页顶部筛选行（分类 / 平台 / 加载器 / 按标题排序四件
    //    + 远端刷新钮；横滑 chips 窄屏适配——布局占位与隐藏的页码器同槽，
    //    列表 top 锚零改动）
    if (self.favoritesMode) {
        [self ame436_buildFavoritesFilterBar];
    }

    // ② 页码控制器（ZL2 PageController："1 / 500" + 前后翻页；列表列顶部居中）
    _paginationBar = [[UIView alloc] init];
    _paginationBar.backgroundColor = [ZL2Theme surfaceContainer];
    _paginationBar.layer.cornerRadius = [ZL2Theme radiusS];
    _paginationBar.layer.masksToBounds = YES;
    _paginationBar.translatesAutoresizingMaskIntoConstraints = NO;
    _paginationBar.hidden = !isSearchMode;
    [self.view addSubview:_paginationBar];

    UIStackView *pageStack = [[UIStackView alloc] init];
    pageStack.axis = UILayoutConstraintAxisHorizontal;
    pageStack.alignment = UIStackViewAlignmentCenter;
    pageStack.spacing = 10;
    pageStack.translatesAutoresizingMaskIntoConstraints = NO;
    [_paginationBar addSubview:pageStack];

    _prevPageButton = [UIButton buttonWithType:UIButtonTypeCustom];
    UIImage *prevIcon = ZL2AssetSystemImage(@"chevron.left", @"chevron.left");
    [_prevPageButton setImage:[prevIcon imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]
                     forState:UIControlStateNormal];
    _prevPageButton.tintColor = [ZL2Theme onSurface];
    _prevPageButton.translatesAutoresizingMaskIntoConstraints = NO;
    _prevPageButton.accessibilityLabel = localize(@"ame369.common.prev_page", @"上一页");
    [_prevPageButton addTarget:self
                        action:@selector(ame_prevPageTapped)
              forControlEvents:UIControlEventTouchUpInside];
    [pageStack addArrangedSubview:_prevPageButton];
    [_prevPageButton.widthAnchor constraintEqualToConstant:32].active = YES;
    [_prevPageButton.heightAnchor constraintEqualToConstant:32].active = YES;

    _pageInfoLabel = [[UILabel alloc] init];
    _pageInfoLabel.font = [ZL2Theme fontLabelLarge];
    _pageInfoLabel.textColor = [ZL2Theme onSurface];
    _pageInfoLabel.numberOfLines = 1;
    _pageInfoLabel.textAlignment = NSTextAlignmentCenter;
    _pageInfoLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _pageInfoLabel.text = localize(@"ame369.asearch.page1", @"第 1 页");
    [pageStack addArrangedSubview:_pageInfoLabel];

    _nextPageButton = [UIButton buttonWithType:UIButtonTypeCustom];
    UIImage *nextIcon = ZL2AssetSystemImage(@"chevron.right", @"chevron.right");
    [_nextPageButton setImage:[nextIcon imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]
                     forState:UIControlStateNormal];
    _nextPageButton.tintColor = [ZL2Theme onSurface];
    _nextPageButton.translatesAutoresizingMaskIntoConstraints = NO;
    _nextPageButton.accessibilityLabel = localize(@"ame369.common.next_page", @"下一页");
    [_nextPageButton addTarget:self
                        action:@selector(ame_nextPageTapped)
              forControlEvents:UIControlEventTouchUpInside];
    [pageStack addArrangedSubview:_nextPageButton];
    [_nextPageButton.widthAnchor constraintEqualToConstant:32].active = YES;
    [_nextPageButton.heightAnchor constraintEqualToConstant:32].active = YES;

    // ③ 结果列表（UITableView + ZL2 真机卡 cell；页码语义整页替换，无滚动续载）
    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.rowHeight = 128;
    _tableView.estimatedRowHeight = 0;
    _tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    _tableView.translatesAutoresizingMaskIntoConstraints = NO;
    _tableView.accessibilityLabel = localize(@"ame369.asearch.results_a11y", @"搜索结果");
    [self.view addSubview:_tableView];
    [_tableView registerClass:[ZL2AssetResultCell class] forCellReuseIdentifier:@"ZL2AssetResultCell"];

    // ④ 空态（无结果 / 源不可用；进门即搜后不再有引导态）
    _emptyContainer = [[UIView alloc] init];
    _emptyContainer.translatesAutoresizingMaskIntoConstraints = NO;
    _emptyContainer.hidden = YES;
    [self.view addSubview:_emptyContainer];

    _emptyIconView = [[UIImageView alloc] init];
    _emptyIconView.contentMode = UIViewContentModeScaleAspectFit;
    _emptyIconView.tintColor = [ZL2Theme onSurfaceVariant];
    _emptyIconView.translatesAutoresizingMaskIntoConstraints = NO;
    [_emptyContainer addSubview:_emptyIconView];

    _emptyLabel = [[UILabel alloc] init];
    _emptyLabel.font = [ZL2Theme fontBodyMedium];
    _emptyLabel.textColor = [ZL2Theme onSurfaceVariant];
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    _emptyLabel.numberOfLines = 0;
    _emptyLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [_emptyContainer addSubview:_emptyLabel];

    // ⑤ 加载指示（首页拉取期列表中心 spinner）
    _loadingIndicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    _loadingIndicator.color = [ZL2Theme primary];
    _loadingIndicator.hidesWhenStopped = YES;
    _loadingIndicator.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_loadingIndicator];

    // ⑥ 约束：列表列（左）+ 筛选面板（右 300pt，窄屏/收藏页整体让位）
    //    ★Task500-B：300pt 宽约束迁到 _panelScroll（面板列宽）；面板列加
    //    hug@996（视口够高恰包内容）+ bottom-fill@995（挤不下时视口充满、
    //    面板内容内部滚动），required 链矮窗恒可满足
    _panelWidthConstraint = [_panelScroll.widthAnchor constraintEqualToConstant:300];
    _tableToPanelConstraint = [_tableView.trailingAnchor constraintEqualToAnchor:_filterPanel.leadingAnchor constant:-4];
    _panelWidthConstraint.active = NO;
    _tableToPanelConstraint.active = NO;
    // 窄屏/收藏页的等宽兑底（面板隐藏时列表仍需确定 trailing；与
    // tableToPanel 不同时满足，低优先级自动让位不冲突）
    NSLayoutConstraint *tableTrailingFallback =
        [_tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-8];
    tableTrailingFallback.priority = 500;

    UILayoutGuide *panelLG = _filterPanel.layoutMarginsGuide;
    UILayoutGuide *ame500_panelContentLG = _panelScroll.contentLayoutGuide;
    UILayoutGuide *ame500_panelFrameLG = _panelScroll.frameLayoutGuide;
    NSLayoutConstraint *ame500_panelHug = [_panelScroll.heightAnchor
        constraintEqualToAnchor:_panelContent.heightAnchor];
    ame500_panelHug.priority = 996;   // hug：视口够高 = 面板列恰包全部筛选项
    NSLayoutConstraint *ame500_panelFill = [_panelScroll.bottomAnchor
        constraintEqualToAnchor:self.view.bottomAnchor];
    ame500_panelFill.priority = 995;  // 挤不下：视口充满，面板内容内部滚动
    [NSLayoutConstraint activateConstraints:@[
        [_panelScroll.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [_panelScroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-8],

        [_panelContent.topAnchor constraintEqualToAnchor:ame500_panelContentLG.topAnchor],
        [_panelContent.bottomAnchor constraintEqualToAnchor:ame500_panelContentLG.bottomAnchor],
        [_panelContent.leadingAnchor constraintEqualToAnchor:ame500_panelContentLG.leadingAnchor],
        [_panelContent.widthAnchor constraintEqualToAnchor:ame500_panelFrameLG.widthAnchor],

        [_filterPanel.topAnchor constraintEqualToAnchor:_panelContent.topAnchor],
        [_filterPanel.leadingAnchor constraintEqualToAnchor:_panelContent.leadingAnchor],
        [_filterPanel.trailingAnchor constraintEqualToAnchor:_panelContent.trailingAnchor],
        [_filterPanel.bottomAnchor constraintEqualToAnchor:_panelContent.bottomAnchor],

        [panelStack.topAnchor constraintEqualToAnchor:_filterPanel.topAnchor constant:4],
        [panelStack.leadingAnchor constraintEqualToAnchor:_filterPanel.leadingAnchor constant:6],
        [_filterPanel.trailingAnchor constraintEqualToAnchor:panelStack.trailingAnchor constant:6],
        [panelStack.bottomAnchor constraintEqualToAnchor:_filterPanel.bottomAnchor constant:-4],

        [_paginationBar.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [_paginationBar.centerXAnchor constraintEqualToAnchor:_tableView.centerXAnchor],
        [_paginationBar.heightAnchor constraintEqualToConstant:40],

        [pageStack.topAnchor constraintEqualToAnchor:_paginationBar.topAnchor],
        [pageStack.bottomAnchor constraintEqualToAnchor:_paginationBar.bottomAnchor],
        [pageStack.leadingAnchor constraintEqualToAnchor:_paginationBar.leadingAnchor constant:12],
        [_paginationBar.trailingAnchor constraintEqualToAnchor:pageStack.trailingAnchor constant:12],

        [_tableView.topAnchor constraintEqualToAnchor:_paginationBar.bottomAnchor constant:6],
        [_tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        _tableToPanelConstraint,
        tableTrailingFallback,
        [_tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        ame500_panelHug,
        ame500_panelFill,

        [_emptyContainer.centerXAnchor constraintEqualToAnchor:_tableView.centerXAnchor],
        [_emptyContainer.centerYAnchor constraintEqualToAnchor:_tableView.centerYAnchor],
        [_emptyContainer.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.view.leadingAnchor constant:24],
        [_emptyContainer.trailingAnchor constraintLessThanOrEqualToAnchor:self.view.trailingAnchor constant:-24],

        [_emptyIconView.topAnchor constraintEqualToAnchor:_emptyContainer.topAnchor],
        [_emptyIconView.centerXAnchor constraintEqualToAnchor:_emptyContainer.centerXAnchor],
        [_emptyIconView.widthAnchor constraintEqualToConstant:68],
        [_emptyIconView.heightAnchor constraintEqualToConstant:68],

        [_emptyLabel.topAnchor constraintEqualToAnchor:_emptyIconView.bottomAnchor constant:12],
        [_emptyLabel.centerXAnchor constraintEqualToAnchor:_emptyContainer.centerXAnchor],
        [_emptyLabel.bottomAnchor constraintEqualToAnchor:_emptyContainer.bottomAnchor],

        [_loadingIndicator.centerXAnchor constraintEqualToAnchor:_tableView.centerXAnchor],
        [_loadingIndicator.centerYAnchor constraintEqualToAnchor:_tableView.centerYAnchor],
    ]];

    // panelLG 未消费（字段内边距由 panelStack 四边钉定承担）；声明防未用告警
    (void)panelLG;

    // 面板可见性随容器宽度收敛（收藏页恒隐藏；窄屏让位全宽列表）
    [self ame_setFilterPanelVisible:(isSearchMode && self.view.bounds.size.width >= 560.0)];

    // 搜索名称回调（0.5s 防抖 + return 立即）
    __weak typeof(self) weakSelf = self;
    self.nameSearchBar.onTextChanged = ^(NSString *text) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        [strongSelf ame_debouncedSearchText:(text ?: @"")];
    };
    self.nameSearchBar.onReturn = ^(NSString *text) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf ame_triggerSearchWithQuery:(text ?: @"")];
    };
}

// 通用面板单行字段（图标右置 + 值文本，ZL2 右栏字段形态；高度 48）
- (UIControl *)ame_panelFieldControlWithIcon:(UIImage *)icon
                                  valueLabel:(UILabel **)outValue {
    UIControl *control = [[UIControl alloc] init];
    control.backgroundColor = [ZL2Theme surfaceContainerHigh];
    control.layer.cornerRadius = [ZL2Theme radiusM];
    control.layer.masksToBounds = YES;
    control.translatesAutoresizingMaskIntoConstraints = NO;

    UIImageView *iconView = [[UIImageView alloc] initWithImage:[icon imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
    iconView.tintColor = [ZL2Theme onSurfaceVariant];
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.userInteractionEnabled = NO;
    [control addSubview:iconView];

    UILabel *valueLabel = [[UILabel alloc] init];
    valueLabel.font = [ZL2Theme fontBodyLarge];
    valueLabel.textColor = [ZL2Theme onSurfaceVariant];
    valueLabel.numberOfLines = 1;
    valueLabel.translatesAutoresizingMaskIntoConstraints = NO;
    valueLabel.userInteractionEnabled = NO;
    [control addSubview:valueLabel];

    [NSLayoutConstraint activateConstraints:@[
        [control.heightAnchor constraintEqualToConstant:48],
        [iconView.trailingAnchor constraintEqualToAnchor:control.trailingAnchor constant:-14],
        [iconView.centerYAnchor constraintEqualToAnchor:control.centerYAnchor],
        [iconView.widthAnchor constraintEqualToConstant:18],
        [iconView.heightAnchor constraintEqualToConstant:18],
        [valueLabel.leadingAnchor constraintEqualToAnchor:control.leadingAnchor constant:14],
        [valueLabel.centerYAnchor constraintEqualToAnchor:control.centerYAnchor],
        [valueLabel.trailingAnchor constraintLessThanOrEqualToAnchor:iconView.leadingAnchor constant:-8],
    ]];
    if (outValue) *outValue = valueLabel;
    return control;
}

// 双行下拉字段（上行小标签 + 下行当前值 chip + 右缘 chevron，ZL2 目标平台/
// 排序方式字段真机形态；高度 64）
- (UIControl *)ame_panelDropdownControlWithLabelText:(NSString *)labelText
                                            chipView:(UIView **)outChipView
                                           chipLabel:(UILabel **)outChipLabel {
    UIControl *control = [[UIControl alloc] init];
    control.backgroundColor = [ZL2Theme surfaceContainerHigh];
    control.layer.cornerRadius = [ZL2Theme radiusM];
    control.layer.masksToBounds = YES;
    control.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *label = [[UILabel alloc] init];
    label.text = labelText;
    label.font = [ZL2Theme fontLabelMedium];
    label.textColor = [ZL2Theme onSurfaceVariant];
    label.numberOfLines = 1;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.userInteractionEnabled = NO;
    [control addSubview:label];

    UIView *chipView = [[UIView alloc] init];
    chipView.layer.cornerRadius = 8;
    chipView.layer.masksToBounds = YES;
    chipView.translatesAutoresizingMaskIntoConstraints = NO;
    chipView.userInteractionEnabled = NO;
    [control addSubview:chipView];

    UILabel *chipLabel = [[UILabel alloc] init];
    chipLabel.font = [ZL2Theme fontLabelMedium];
    chipLabel.numberOfLines = 1;
    chipLabel.translatesAutoresizingMaskIntoConstraints = NO;
    chipLabel.userInteractionEnabled = NO;
    [chipView addSubview:chipLabel];

    UIImage *chevron = ZL2AssetSystemImage(@"chevron.down", @"chevron.down");
    UIImageView *chevronView = [[UIImageView alloc] initWithImage:[chevron imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
    chevronView.tintColor = [ZL2Theme onSurfaceVariant];
    chevronView.contentMode = UIViewContentModeScaleAspectFit;
    chevronView.translatesAutoresizingMaskIntoConstraints = NO;
    chevronView.userInteractionEnabled = NO;
    [control addSubview:chevronView];

    [NSLayoutConstraint activateConstraints:@[
        [control.heightAnchor constraintEqualToConstant:64],
        [label.topAnchor constraintEqualToAnchor:control.topAnchor constant:9],
        [label.leadingAnchor constraintEqualToAnchor:control.leadingAnchor constant:14],
        [label.trailingAnchor constraintLessThanOrEqualToAnchor:chevronView.leadingAnchor constant:-8],

        [chipView.topAnchor constraintEqualToAnchor:label.bottomAnchor constant:6],
        [chipView.leadingAnchor constraintEqualToAnchor:control.leadingAnchor constant:14],
        [chipView.heightAnchor constraintEqualToConstant:22],
        [chipView.bottomAnchor constraintEqualToAnchor:control.bottomAnchor constant:-9],

        [chipLabel.leadingAnchor constraintEqualToAnchor:chipView.leadingAnchor constant:8],
        [chipLabel.trailingAnchor constraintEqualToAnchor:chipView.trailingAnchor constant:-8],
        [chipLabel.centerYAnchor constraintEqualToAnchor:chipView.centerYAnchor],

        [chevronView.trailingAnchor constraintEqualToAnchor:control.trailingAnchor constant:-14],
        [chevronView.centerYAnchor constraintEqualToAnchor:control.centerYAnchor],
        [chevronView.widthAnchor constraintEqualToConstant:14],
        [chevronView.heightAnchor constraintEqualToConstant:14],
    ]];
    if (outChipView) *outChipView = chipView;
    if (outChipLabel) *outChipLabel = chipLabel;
    return control;
}

// 面板值外观同步（平台品牌色 chip / 排序当前值 / 已选版本号）
- (void)ame_applyFilterPanelAppearance {
    if (!self.platformChipLabel) return;   // buildViews 前/收藏页无面板
    NSInteger source = [self ame_apiSourceForType];
    // ★Task428（4.3）：聚合档 chip——主题主色（非平台品牌色，"双源合并"语义）
    if (source == 3) {
        self.platformChipLabel.text = localize(@"ame428.platform.aggregate", @"聚合");
        self.platformChipView.backgroundColor = [ZL2Theme primary];
    } else {
        self.platformChipLabel.text = (source == 2) ? @"CurseForge" : @"Modrinth";
        self.platformChipView.backgroundColor = ZL2AssetSourceBadgeColor(source);
    }
    self.platformChipLabel.textColor = [UIColor whiteColor];

    NSInteger sortIndex = [self.sortValues indexOfObject:(self.sortField ?: @"")];
    NSString *sortTitle = localize(@"ame369.asearch.sort.relevance", @"相关性");
    if (sortIndex >= 0 && sortIndex < (NSInteger)self.sortTitleKeys.count) {
        NSString *localized = localize(self.sortTitleKeys[sortIndex], nil);
        if (localized.length > 0) sortTitle = localized;
    }
    self.sortChipLabel.text = sortTitle;
    self.sortChipView.backgroundColor = [ZL2Theme surfaceBright];
    self.sortChipLabel.textColor = [ZL2Theme onSurface];

    NSString *versionText = self.gameVersionFilter;
    if (![versionText isKindOfClass:[NSString class]]) versionText = @"";
    if (versionText.length > 0) {
        self.versionFieldValueLabel.text = versionText;
        self.versionFieldValueLabel.textColor = [ZL2Theme onSurface];
    } else {
        self.versionFieldValueLabel.text = localize(@"dl.asset.filter.version", nil);
        self.versionFieldValueLabel.textColor = [ZL2Theme onSurfaceVariant];
    }

    // 分类字段态（Task316：选中 slug 显示中文名，未选显示占位）
    if (self.categoryFieldValueLabel) {
        NSString *categoryText = [self ame_categoryDisplayNameForSlug:self.categoryFilter];
        if (categoryText.length > 0) {
            self.categoryFieldValueLabel.text = categoryText;
            self.categoryFieldValueLabel.textColor = [ZL2Theme onSurface];
        } else {
            self.categoryFieldValueLabel.text = localize(@"dl.asset.filter.category", nil);
            self.categoryFieldValueLabel.textColor = [ZL2Theme onSurfaceVariant];
        }
    }

    // ★ Task323：加载器字段态（选中显示品牌名，未选显示占位）
    if (self.loaderFieldValueLabel) {
        NSString *loaderText = [self ame_loaderDisplayNameForValue:self.loaderFilter];
        if (loaderText.length > 0) {
            self.loaderFieldValueLabel.text = loaderText;
            self.loaderFieldValueLabel.textColor = [ZL2Theme onSurface];
        } else {
            self.loaderFieldValueLabel.text = localize(@"ame369.common.loader", @"加载器");
            self.loaderFieldValueLabel.textColor = [ZL2Theme onSurfaceVariant];
        }
    }
}

// 面板显隐收敛（宽态 ≥560pt 展示右栏；窄屏列表全宽，ZL2 横屏语义。
// ★Task436 A2：收藏页不进本收敛——右栏面板收藏页恒隐藏，筛选改走顶部筛选行
// ame436_favFilterBar（分类/平台/加载器/标题排序/远端刷新），非「缺面板」）
- (void)ame_setFilterPanelVisible:(BOOL)visible {
    if (self.filterPanel.hidden != !visible) {
        self.filterPanel.hidden = !visible;
    }
    // ★Task500-B：滚动宿主随面板同步显隐（面板隐藏时面板列不残留命中面）
    if (self.panelScroll.hidden != !visible) {
        self.panelScroll.hidden = !visible;
    }
    if (self.panelWidthConstraint.isActive != visible) {
        self.panelWidthConstraint.active = visible;
    }
    if (self.tableToPanelConstraint.isActive != visible) {
        self.tableToPanelConstraint.active = visible;
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.favoritesMode) {
        // ★Task436 A2：右栏面板收藏页恒隐藏（筛选 = 顶部筛选行，见 A2 方法族）
        [self ame_setFilterPanelVisible:NO];
        return;
    }
    BOOL wide = (self.view.bounds.size.width >= 560.0);
    [self ame_setFilterPanelVisible:wide];
}

#pragma mark - 收藏模式（7.0-UI-14：收藏仓库直出 + 全链同构复用）

- (void)ame_reloadFavorites {
    [self.results removeAllObjects];
    for (NSDictionary *snapshot in [[ZL2FavoritesStore sharedStore] allFavorites]) {
        // ★Task432（P1 收藏仓异形档崩）：仓库装载处已滤异形条目，消费点再兜底
        // 一层——非字典快照直接跳过，防外部改写档残留进入渲染链。
        if (![snapshot isKindOfClass:[NSDictionary class]]) continue;
        // 快照 → 搜索结果同形字典（openResult 全链直接消费）
        NSMutableDictionary *item = [NSMutableDictionary dictionary];
        item[@"apiSource"] = snapshot[@"platform"] ?: @(1);
        item[@"id"] = snapshot[@"projectId"] ?: @"";
        item[@"title"] = snapshot[@"title"] ?: @"";
        item[@"description"] = snapshot[@"description"] ?: @"";
        item[@"imageUrl"] = snapshot[@"imageUrl"] ?: @"";
        item[@"author"] = snapshot[@"author"] ?: @"";
        item[@"downloads"] = snapshot[@"downloads"] ?: @0;
        item[@"projectType"] = snapshot[@"projectType"] ?: @"mod";
        item[@"isModpack"] = @([item[@"projectType"] isEqualToString:@"modpack"]);
        // ★Task436 A2：收藏筛选（分类/平台/加载器；缺字段维度直通不过滤）
        if ([self ame436_favItemPassFilters:item]) {
            [self.results addObject:item];
        }
    }
    // ★Task441 ④：排序多档——0=仓库 followTime 新→旧默认序（不重排）/1=标题 A-Z
    //   （ame436 语义平移）/2=下载量 多→少（downloads 缺失条目按 0 沉底，同量并列标题序稳定）
    switch (self.ame436_favSortMode) {
        case 1:
            [self.results sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                NSString *ame436_ta = [a[@"title"] isKindOfClass:[NSString class]] ? a[@"title"] : @"";
                NSString *ame436_tb = [b[@"title"] isKindOfClass:[NSString class]] ? b[@"title"] : @"";
                return [ame436_ta localizedCaseInsensitiveCompare:ame436_tb];
            }];
            break;
        case 2:
            [self.results sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                long long ame441_da = [a[@"downloads"] isKindOfClass:[NSNumber class]] ? [a[@"downloads"] longLongValue] : 0;
                long long ame441_db = [b[@"downloads"] isKindOfClass:[NSNumber class]] ? [b[@"downloads"] longLongValue] : 0;
                if (ame441_da != ame441_db) return ame441_da > ame441_db ? NSOrderedAscending : NSOrderedDescending;
                NSString *ame436_ta = [a[@"title"] isKindOfClass:[NSString class]] ? a[@"title"] : @"";
                NSString *ame436_tb = [b[@"title"] isKindOfClass:[NSString class]] ? b[@"title"] : @"";
                return [ame436_ta localizedCaseInsensitiveCompare:ame436_tb];
            }];
            break;
        default: break;
    }
    [self.tableView reloadData];
    [self ame_refreshEmptyAndLoading];
}

- (void)ame_favoritesDidChange:(NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self ame_reloadFavorites];
    });
}

#pragma mark - ★Task436 A2：收藏页筛选面板（分类/平台/加载器 + 按标题排序 + 远端刷新）

// 顶部筛选行构建（buildViews 收藏模式调用；横滑 chips + 尾部刷新钮——
// 补遗报告表 3-2 #1「四件验收」落位：分类/平台/加载器筛选 + 按标题排序 +
// 远端刷新；窄屏适配 = 单行横滑，右栏面板维持搜索域专用）
- (void)ame436_buildFavoritesFilterBar {
    _ame436_favFilterBar = [[UIView alloc] init];
    _ame436_favFilterBar.backgroundColor = [ZL2Theme surfaceContainer];
    _ame436_favFilterBar.layer.cornerRadius = [ZL2Theme radiusS];
    _ame436_favFilterBar.layer.masksToBounds = YES;
    _ame436_favFilterBar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_ame436_favFilterBar];

    _ame436_favFilterScroll = [[UIScrollView alloc] init];
    _ame436_favFilterScroll.showsHorizontalScrollIndicator = NO;
    _ame436_favFilterScroll.alwaysBounceHorizontal = YES;
    _ame436_favFilterScroll.translatesAutoresizingMaskIntoConstraints = NO;
    [_ame436_favFilterBar addSubview:_ame436_favFilterScroll];

    _ame436_favFilterStack = [[UIStackView alloc] init];
    _ame436_favFilterStack.axis = UILayoutConstraintAxisHorizontal;
    _ame436_favFilterStack.spacing = 8;
    _ame436_favFilterStack.alignment = UIStackViewAlignmentCenter;
    _ame436_favFilterStack.translatesAutoresizingMaskIntoConstraints = NO;
    [_ame436_favFilterScroll addSubview:_ame436_favFilterStack];

    _ame436_favRefreshButton = [UIButton buttonWithType:UIButtonTypeCustom];
    UIImage *ame436_refreshIcon = [UIImage systemImageNamed:@"arrow.clockwise"];
    if (!ame436_refreshIcon) ame436_refreshIcon = [UIImage systemImageNamed:@"arrowshape.turn.up.right"];
    [_ame436_favRefreshButton setImage:[ame436_refreshIcon imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]
                              forState:UIControlStateNormal];
    _ame436_favRefreshButton.tintColor = [ZL2Theme onSurface];
    _ame436_favRefreshButton.translatesAutoresizingMaskIntoConstraints = NO;
    _ame436_favRefreshButton.accessibilityLabel = localize(@"ame436.fav.refresh", @"刷新远端信息");
    [_ame436_favRefreshButton addTarget:self
                                 action:@selector(ame436_favRefreshTapped)
                       forControlEvents:UIControlEventTouchUpInside];
    [_ame436_favFilterBar addSubview:_ame436_favRefreshButton];

    _ame436_favRefreshSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    _ame436_favRefreshSpinner.color = [ZL2Theme primary];
    _ame436_favRefreshSpinner.hidesWhenStopped = YES;
    _ame436_favRefreshSpinner.translatesAutoresizingMaskIntoConstraints = NO;
    _ame436_favRefreshSpinner.userInteractionEnabled = NO;
    [_ame436_favFilterBar addSubview:_ame436_favRefreshSpinner];

    [NSLayoutConstraint activateConstraints:@[
        [_ame436_favFilterBar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8],
        [_ame436_favFilterBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:8],
        [_ame436_favFilterBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-8],
        [_ame436_favFilterBar.heightAnchor constraintEqualToConstant:40],

        [_ame436_favFilterScroll.leadingAnchor constraintEqualToAnchor:_ame436_favFilterBar.leadingAnchor constant:6],
        [_ame436_favFilterScroll.topAnchor constraintEqualToAnchor:_ame436_favFilterBar.topAnchor],
        [_ame436_favFilterScroll.bottomAnchor constraintEqualToAnchor:_ame436_favFilterBar.bottomAnchor],
        [_ame436_favFilterScroll.trailingAnchor constraintEqualToAnchor:_ame436_favRefreshButton.leadingAnchor constant:-2],

        [_ame436_favFilterStack.topAnchor constraintEqualToAnchor:_ame436_favFilterScroll.contentLayoutGuide.topAnchor],
        [_ame436_favFilterStack.bottomAnchor constraintEqualToAnchor:_ame436_favFilterScroll.contentLayoutGuide.bottomAnchor],
        [_ame436_favFilterStack.leadingAnchor constraintEqualToAnchor:_ame436_favFilterScroll.contentLayoutGuide.leadingAnchor],
        [_ame436_favFilterStack.trailingAnchor constraintEqualToAnchor:_ame436_favFilterScroll.contentLayoutGuide.trailingAnchor],
        [_ame436_favFilterStack.heightAnchor constraintEqualToAnchor:_ame436_favFilterScroll.frameLayoutGuide.heightAnchor],

        [_ame436_favRefreshButton.trailingAnchor constraintEqualToAnchor:_ame436_favFilterBar.trailingAnchor constant:-6],
        [_ame436_favRefreshButton.centerYAnchor constraintEqualToAnchor:_ame436_favFilterBar.centerYAnchor],
        [_ame436_favRefreshButton.widthAnchor constraintEqualToConstant:36],
        [_ame436_favRefreshButton.heightAnchor constraintEqualToConstant:36],

        [_ame436_favRefreshSpinner.centerXAnchor constraintEqualToAnchor:_ame436_favRefreshButton.centerXAnchor],
        [_ame436_favRefreshSpinner.centerYAnchor constraintEqualToAnchor:_ame436_favRefreshButton.centerYAnchor],
    ]];

    [self ame436_rebuildFavoritesFilterChips];
}

// chips 重建（值随筛选状态；tag 载荷 = chip 下标——ZL2 红线「chip.tag 仅作
// 下标载荷」口径；文本即值，ZL2M3FilterChip 构造时同步进 accessibilityLabel）
- (void)ame436_rebuildFavoritesFilterChips {
    if (!_ame436_favFilterStack) return;
    [_ame436_favFilterStack.arrangedSubviews makeObjectsPerformSelector:@selector(removeFromSuperview)];

    // ① 分类（值域 = 六类 Modrinth 口径表并集；选中显示本地化名）
    NSString *ame436_categoryName = self.ame436_favCategoryFilter.length > 0
        ? [self ame436_favCategoryNameForSlug:self.ame436_favCategoryFilter]
        : localize(@"dl.asset.filter.category", nil);
    [self ame436_addFavChip:ame436_categoryName selected:(self.ame436_favCategoryFilter.length > 0) tag:0];

    // ② 平台（全部 / Modrinth / CurseForge；收藏快照 platform 键恒在场）
    NSString *ame436_platformName = nil;
    switch (self.ame436_favPlatformFilter) {
        case 1: ame436_platformName = @"Modrinth"; break;
        case 2: ame436_platformName = @"CurseForge"; break;
        default: ame436_platformName = localize(@"dl.asset.filter.platform", nil); break;
    }
    [self ame436_addFavChip:ame436_platformName selected:(self.ame436_favPlatformFilter != 0) tag:1];

    // ③ 加载器（★Task441 ④ 多选：命中任一即保留；空=不限）
    NSString *ame436_loaderName;
    if (self.ame436_favLoaderFilters.count == 0) {
        ame436_loaderName = localize(@"ame369.common.loader", @"加载器");
    } else if (self.ame436_favLoaderFilters.count == 1) {
        ame436_loaderName = [self ame_loaderDisplayNameForValue:self.ame436_favLoaderFilters.firstObject];
    } else {
        NSMutableArray<NSString *> *ame441_names = [NSMutableArray array];
        for (NSString *ame441_slug in self.ame436_favLoaderFilters) {
            [ame441_names addObject:[self ame_loaderDisplayNameForValue:ame441_slug]];
        }
        ame436_loaderName = [ame441_names componentsJoinedByString:@"/"];
    }
    [self ame436_addFavChip:ame436_loaderName selected:(self.ame436_favLoaderFilters.count > 0) tag:2];

    // ④ 排序方式（★Task441 ④ 多档弹层；复用 i18n_str_161 排序方式，选中=非默认档）
    [self ame436_addFavChip:localize(@"i18n_str_161", @"排序方式")
                   selected:(self.ame436_favSortMode != 0) tag:3];
}

- (void)ame436_addFavChip:(NSString *)title selected:(BOOL)selected tag:(NSInteger)tag {
    ZL2M3FilterChip *chip = [[ZL2M3FilterChip alloc] initWithText:title];
    chip.selected = selected;
    chip.tag = tag;
    [chip addTarget:self action:@selector(ame436_favChipTapped:) forControlEvents:UIControlEventTouchUpInside];
    [_ame436_favFilterStack addArrangedSubview:chip];
}

// chips 点击统一入口（tag 分流 0=分类 1=平台 2=加载器 3=标题排序开关）
- (void)ame436_favChipTapped:(ZL2M3FilterChip *)chip {
    switch (chip.tag) {
        case 0: [self ame436_favCategoryTapped]; break;
        case 1: [self ame436_favPlatformTapped]; break;
        case 2: [self ame436_favLoaderTapped]; break;
        case 3: [self ame436_favSortChipTapped]; break;
        default: break;
    }
}

// 分类弹层（值域 = 六类 Modrinth 口径表并集；首行「全部」清除项置顶）
- (void)ame436_favCategoryTapped {
    if (self.ame436_favSheetContent) {
        [ZL2M3BottomSheet dismissWithContentView:self.ame436_favSheetContent];
        return;
    }
    __weak typeof(self) weakSelf = self;
    self.ame436_favSheetContent =
        [self ame436_favOptionSheetWithTitle:localize(@"dl.asset.filter.category", nil)
                                  footerHint:localize(@"ame436.fav.filter_missing_hint", @"部分条目缺少该字段信息，缺字段条目不过滤")
                                     options:[self ame436_favCategoryTable]
                                    selected:(self.ame436_favCategoryFilter ?: @"")
                                      onPick:^(NSString *slug) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            strongSelf.ame436_favCategoryFilter = slug.length > 0 ? slug : nil;
            [strongSelf ame436_reloadFavoritesWithFilters];
        }];
}

// 平台弹层（全部/Modrinth/CurseForge；快照 platform 键 1/2 恒在场 = 严格过滤）
- (void)ame436_favPlatformTapped {
    if (self.ame436_favSheetContent) {
        [ZL2M3BottomSheet dismissWithContentView:self.ame436_favSheetContent];
        return;
    }
    __weak typeof(self) weakSelf = self;
    NSArray<NSDictionary *> *ame436_options = @[
        @{@"slug": @"1", @"name": @"Modrinth"},
        @{@"slug": @"2", @"name": @"CurseForge"},
    ];
    self.ame436_favSheetContent =
        [self ame436_favOptionSheetWithTitle:localize(@"dl.asset.filter.platform", nil)
                                  footerHint:nil
                                     options:ame436_options
                                    selected:[NSString stringWithFormat:@"%ld", (long)self.ame436_favPlatformFilter]
                                      onPick:^(NSString *slug) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            strongSelf.ame436_favPlatformFilter = slug.integerValue;   // @""（全部）→ 0
            [strongSelf ame436_reloadFavoritesWithFilters];
        }];
}

// 加载器多选弹层（★Task441 ④：ame_loaderTable 同值域；行点击即翻转成员资格，
// 「完成」应用——命中任一加载器即保留，缺字段条目直通不过滤）
- (void)ame436_favLoaderTapped {
    if (self.ame436_favSheetContent) {
        [ZL2M3BottomSheet dismissWithContentView:self.ame436_favSheetContent];
        return;
    }
    __weak typeof(self) weakSelf = self;
    NSArray<NSArray<NSString *> *> *ame436_table = [self ame_loaderTable];
    NSMutableArray<NSDictionary *> *ame436_options = [NSMutableArray array];
    for (NSUInteger ame436_i = 1; ame436_i < ame436_table.count; ame436_i++) {
        [ame436_options addObject:@{@"slug": ame436_table[ame436_i][0], @"name": ame436_table[ame436_i][1]}];
    }
    self.ame436_favSheetContent =
        [self ame436_favMultiOptionSheetWithTitle:localize(@"ame369.common.loader", @"加载器")
                                       footerHint:localize(@"ame436.fav.filter_missing_hint", @"部分条目缺少该字段信息，缺字段条目不过滤")
                                          options:ame436_options
                                     selectedSlugs:(self.ame436_favLoaderFilters ?: @[])
                                          onApply:^(NSArray<NSString *> *slugs) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            strongSelf.ame436_favLoaderFilters = [slugs copy];
            [strongSelf ame436_reloadFavoritesWithFilters];
        }];
}

// 排序方式弹层（★Task441 ④ 多档：1=标题 A-Z（ame436 键复用）/2=下载量优先
// （i18n_str_32 复用）；复用单选弹层构建器，首行「全部」= 回归收藏时间默认序）
- (void)ame436_favSortChipTapped {
    if (self.ame436_favSheetContent) {
        [ZL2M3BottomSheet dismissWithContentView:self.ame436_favSheetContent];
        return;
    }
    __weak typeof(self) weakSelf = self;
    NSArray<NSDictionary *> *ame436_options = @[
        @{@"slug": @"1", @"name": localize(@"ame436.fav.sort_by_title", @"按标题排序")},
        @{@"slug": @"2", @"name": localize(@"i18n_str_32", @"下载量")},
    ];
    self.ame436_favSheetContent =
        [self ame436_favOptionSheetWithTitle:localize(@"i18n_str_161", @"排序方式")
                                  footerHint:nil
                                     options:ame436_options
                                    selected:(self.ame436_favSortMode == 1 ? @"1" : self.ame436_favSortMode == 2 ? @"2" : @"")
                                      onPick:^(NSString *slug) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            strongSelf.ame436_favSortMode = slug.integerValue;   // @""（全部）→ 0 = 收藏时间默认序
            [strongSelf ame436_reloadFavoritesWithFilters];
        }];
}

// 远端刷新（★Task436 A2 第四件）：逐条目拉远端元数据回填当前列表内存条目。
// 口径登记（如实）：① 仅回填内存（self.results），不回写 ZL2FavoritesStore
// 仓库——仓库公开面无更新口（toggleFavoriteWithProject: 双发会丢 followTime
// 排序位）；② 刷新对象 = 当前可见（已过滤）条目，回填不触发重筛；③ Modrinth
// GET project/{id}（getEndpoint 既有声明）回填 title/description/imageUrl/
// downloads/categories/loaders；CurseForge ame238 /mods/{id} 回填 name/
// summary/icon 三键；④ 失败条目静默计数，汇总信息条提示成功/总数。
- (void)ame436_favRefreshTapped {
    if (self.ame436_favRefreshing) return;
    if (self.results.count == 0) return;
    self.ame436_favRefreshing = YES;
    self.ame436_favRefreshButton.hidden = YES;
    [self.ame436_favRefreshSpinner startAnimating];

    NSArray<NSDictionary *> *ame436_targets = [self.results copy];
    dispatch_group_t ame436_group = dispatch_group_create();
    __block NSUInteger ame436_okCount = 0;
    __weak typeof(self) weakSelf = self;

    for (NSDictionary *ame436_entry in ame436_targets) {
        if (![ame436_entry isKindOfClass:[NSMutableDictionary class]]) continue;
        NSInteger ame436_source = [ame436_entry[@"apiSource"] isKindOfClass:[NSNumber class]]
            ? [ame436_entry[@"apiSource"] integerValue] : 1;
        if (ame436_source != 1 && ame436_source != 2) ame436_source = 1;
        NSString *ame436_pid = [ame436_entry[@"id"] isKindOfClass:[NSString class]] ? ame436_entry[@"id"] : @"";
        if (ame436_pid.length == 0) continue;

        dispatch_group_enter(ame436_group);
        if (ame436_source == 1) {
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                // ★Task436-r1：Modrinth project/{id} 原生 JSON 直取——ame412_fetchProjectDetails
                //   转换字典字段面（name/summary/icon）不含 categories/loaders，backfill 消费
                //   面需要原生 JSON；端点与 ModrinthAPI init 同源（api.modrinth.com/v2）；
                //   HTTP 2xx 状态闸 = Task431 ame_syncFetch 判例（错误体不当数据）
                NSString *ame436_url = [NSString stringWithFormat:
                    @"https://api.modrinth.com/v2/project/%@", ame436_pid];
                NSURL *ame436_u = [NSURL URLWithString:ame436_url];
                if (!ame436_u) {
                    dispatch_group_leave(ame436_group);
                    return;
                }
                [[NSURLSession sharedSession] dataTaskWithURL:ame436_u
                    completionHandler:^(NSData *ame436_data, NSURLResponse *ame436_resp, NSError *ame436_err) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        __strong typeof(weakSelf) strongSelf = weakSelf;
                        NSHTTPURLResponse *ame436_http = (id)ame436_resp;
                        id ame436_json = nil;
                        if (ame436_data
                            && [ame436_http isKindOfClass:[NSHTTPURLResponse class]]
                            && ame436_http.statusCode == 200) {
                            ame436_json = [NSJSONSerialization JSONObjectWithData:ame436_data
                                                                          options:0 error:nil];
                        }
                        if (strongSelf && [ame436_json isKindOfClass:[NSDictionary class]]) {
                            [strongSelf ame436_backfillFavoriteEntry:(NSMutableDictionary *)ame436_entry
                                                   fromModrinthJSON:ame436_json];
                            ame436_okCount += 1;
                        }
                        dispatch_group_leave(ame436_group);
                    });
                }];
            });
        } else {
            [[CurseForgeAPI sharedInstance] ame238_fetchProjectInfo:ame436_pid
                completion:^(NSDictionary * _Nullable info, NSError * _Nullable error) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    __strong typeof(weakSelf) strongSelf = weakSelf;
                    if (strongSelf && [info isKindOfClass:[NSDictionary class]]) {
                        [strongSelf ame436_backfillFavoriteEntry:(NSMutableDictionary *)ame436_entry
                                              fromCurseForgeInfo:info];
                        ame436_okCount += 1;
                    }
                    dispatch_group_leave(ame436_group);
                });
            }];
        }
    }

    dispatch_group_notify(ame436_group, dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.ame436_favRefreshing = NO;
        strongSelf.ame436_favRefreshButton.hidden = NO;
        [strongSelf.ame436_favRefreshSpinner stopAnimating];
        [strongSelf.tableView reloadData];
        [InlineMessageView showInViewController:strongSelf
                                          title:localize(@"ame436.fav.refresh", @"刷新远端信息")
                                        message:[NSString stringWithFormat:
                                                     localize(@"ame436.fav.refresh_done_fmt", @"已刷新 %lu/%lu 个收藏"),
                                                     (unsigned long)ame436_okCount, (unsigned long)ame436_targets.count]
                                           type:InlineMessageTypeInfo];
        NSLog(@"[ZL2AssetSearch] Task436 A2 favorites remote refresh: %lu/%lu ok",
              (unsigned long)ame436_okCount, (unsigned long)ame436_targets.count);
    });
}

// Modrinth project/{id} JSON → 收藏条目字段回填（loader 筛选消费 categories∪loaders）
- (void)ame436_backfillFavoriteEntry:(NSMutableDictionary *)entry
                   fromModrinthJSON:(NSDictionary *)json {
    NSString *ame436_title = json[@"title"];
    if ([ame436_title isKindOfClass:[NSString class]] && ame436_title.length > 0) entry[@"title"] = ame436_title;
    NSString *ame436_desc = json[@"description"];
    if ([ame436_desc isKindOfClass:[NSString class]] && ame436_desc.length > 0) entry[@"description"] = ame436_desc;
    NSString *ame436_icon = json[@"icon_url"];
    if ([ame436_icon isKindOfClass:[NSString class]] && ame436_icon.length > 0) entry[@"imageUrl"] = ame436_icon;
    if ([json[@"downloads"] isKindOfClass:[NSNumber class]]) entry[@"downloads"] = json[@"downloads"];
    if ([json[@"categories"] isKindOfClass:[NSArray class]]) entry[@"categories"] = json[@"categories"];
    if ([json[@"loaders"] isKindOfClass:[NSArray class]]) entry[@"loaders"] = json[@"loaders"];
}

// CurseForge /mods/{id} 富元数据 → 收藏条目字段回填（ame238 三键口径）
- (void)ame436_backfillFavoriteEntry:(NSMutableDictionary *)entry
                 fromCurseForgeInfo:(NSDictionary *)info {
    NSString *ame436_name = info[@"name"];
    if ([ame436_name isKindOfClass:[NSString class]] && ame436_name.length > 0) entry[@"title"] = ame436_name;
    NSString *ame436_summary = info[@"summary"];
    if ([ame436_summary isKindOfClass:[NSString class]] && ame436_summary.length > 0) entry[@"description"] = ame436_summary;
    NSString *ame436_icon = info[@"icon"];
    if ([ame436_icon isKindOfClass:[NSString class]] && ame436_icon.length > 0) entry[@"imageUrl"] = ame436_icon;
}

// 分类值域 = 六类 Modrinth 口径表并集（ame436_modrinthCategoryTableForType:
// 同一份数据源 slug 去重；收藏条目 categories 键由 Modrinth 侧写入，slug 全域
// 落该并集内；CF 条目无 categories 键 → 直通不过滤，见 passFilters）
- (NSArray<NSDictionary *> *)ame436_favCategoryTable {
    NSMutableDictionary<NSString *, NSDictionary *> *ame436_bySlug = [NSMutableDictionary dictionary];
    for (NSString *ame436_type in @[@"mod", @"modpack", @"resourcepack", @"shader", @"world", @"datapack"]) {
        for (NSDictionary *ame436_entry in [self ame436_modrinthCategoryTableForType:ame436_type]) {
            NSString *ame436_slug = [ame436_entry[@"slug"] isKindOfClass:[NSString class]] ? ame436_entry[@"slug"] : nil;
            if (ame436_slug.length == 0) continue;
            ame436_bySlug[ame436_slug] = ame436_entry;
        }
    }
    return [ame436_bySlug.allValues sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"name"] compare:b[@"name"]];
    }];
}

- (NSString *)ame436_favCategoryNameForSlug:(NSString *)slug {
    if (slug.length == 0) return @"";
    for (NSDictionary *entry in [self ame436_favCategoryTable]) {
        if ([entry[@"slug"] isEqualToString:slug]) return entry[@"name"];
    }
    return slug;   // 未知 slug 兜底原样展示（ame_categoryDisplayNameForSlug 同口径）
}

// 过滤判定（★Task436 A2：缺字段维度直通不过滤——诚实降级口径：
// ① 平台：快照恒有 platform（仓库键）→ 严格过滤；
// ② 分类：条目无 categories 键（CF 侧快照）→ 直通；有则 slug 命中才保留；
// ③ 加载器：categories ∪ loaders 两键找 loader slug；两键皆缺 → 直通）
- (BOOL)ame436_favItemPassFilters:(NSDictionary *)item {
    if (self.ame436_favPlatformFilter != 0) {
        NSInteger ame436_source = [item[@"apiSource"] isKindOfClass:[NSNumber class]]
            ? [item[@"apiSource"] integerValue] : 1;
        if (ame436_source != self.ame436_favPlatformFilter) return NO;
    }
    if (self.ame436_favCategoryFilter.length > 0) {
        NSArray *ame436_categories = [item[@"categories"] isKindOfClass:[NSArray class]] ? item[@"categories"] : nil;
        if (ame436_categories.count > 0 &&
            ![ame436_categories containsObject:self.ame436_favCategoryFilter]) return NO;
    }
    // ★Task441 ④：加载器多选——categories ∪ loaders 两键找 slug，命中任一所选即保留；
    //   两键皆缺 → 直通（诚实降级口径不变）
    NSArray<NSString *> *ame441_loadersSel = self.ame436_favLoaderFilters;
    if (ame441_loadersSel.count > 0) {
        NSArray *ame436_categories = [item[@"categories"] isKindOfClass:[NSArray class]] ? item[@"categories"] : @[];
        NSArray *ame436_loaders = [item[@"loaders"] isKindOfClass:[NSArray class]] ? item[@"loaders"] : @[];
        if (ame436_categories.count == 0 && ame436_loaders.count == 0) return YES;   // 缺字段直通
        NSMutableSet<NSString *> *ame441_wanted = [NSMutableSet set];
        for (NSString *ame441_slug in ame441_loadersSel) {
            if ([ame441_slug isKindOfClass:[NSString class]] && ame441_slug.length > 0) {
                [ame441_wanted addObject:ame441_slug.lowercaseString];
            }
        }
        for (NSString *ame436_slug in ame436_categories) {
            if ([ame436_slug isKindOfClass:[NSString class]] &&
                [ame441_wanted containsObject:ame436_slug.lowercaseString]) return YES;
        }
        for (NSString *ame436_slug in ame436_loaders) {
            if ([ame436_slug isKindOfClass:[NSString class]] &&
                [ame441_wanted containsObject:ame436_slug.lowercaseString]) return YES;
        }
        return NO;
    }
    return YES;
}

// 筛选/排序变更收口（重载列表 + 刷新 chips 值显示）
- (void)ame436_reloadFavoritesWithFilters {
    [self ame_reloadFavorites];
    [self ame436_rebuildFavoritesFilterChips];
}

// 通用选项弹层（标题 + 清除项 + 选项行 + 可选脚注；ame_categoryFieldTapped
// 弹层形态收编——收藏面板三组筛选共用一份构建器，选中行 primaryContainer 高亮）
- (UIView *)ame436_favOptionSheetWithTitle:(NSString *)title
                                footerHint:(NSString *)footerHint
                                   options:(NSArray<NSDictionary *> *)options
                                  selected:(NSString *)selected
                                    onPick:(void (^)(NSString *slug))onPick {
    CGFloat ame436_width = MIN(440.0, self.view.bounds.size.width - 48.0);
    if (ame436_width < 280.0) ame436_width = 280.0;

    UIView *content = [[UIView alloc] init];
    content.backgroundColor = [ZL2Theme surfaceContainerLow];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    content.layer.cornerRadius = [ZL2Theme radiusXL];
    content.layer.masksToBounds = YES;

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = title;
    titleLabel.font = [ZL2Theme fontTitleMedium];
    titleLabel.textColor = [ZL2Theme onSurface];
    titleLabel.numberOfLines = 1;
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:titleLabel];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.backgroundColor = [UIColor clearColor];
    scroll.showsVerticalScrollIndicator = YES;
    scroll.alwaysBounceVertical = YES;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:scroll];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 6;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];

    __weak typeof(self) weakSelf = self;
    __weak typeof(content) weakContent = content;
    // 首行 = 清除项「全部」（slug=@""；归一为不过滤）
    NSMutableArray<NSDictionary *> *ame436_rows = [NSMutableArray arrayWithObject:
        @{@"slug": @"", @"name": localize(@"ame193.misc.1", @"全部")}];
    [ame436_rows addObjectsFromArray:options];
    for (NSDictionary *entry in ame436_rows) {
        NSString *slug = [entry[@"slug"] isKindOfClass:[NSString class]] ? entry[@"slug"] : @"";
        NSString *name = [entry[@"name"] isKindOfClass:[NSString class]] ? entry[@"name"] : slug;
        UIButton *option = [UIButton buttonWithType:UIButtonTypeCustom];
        option.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        option.titleEdgeInsets = UIEdgeInsetsMake(0, 14, 0, 14);
        option.titleLabel.font = [ZL2Theme fontBodyLarge];
        [option setTitle:name forState:UIControlStateNormal];
        [option setTitleColor:[ZL2Theme onSurface] forState:UIControlStateNormal];
        option.backgroundColor = [slug isEqualToString:selected]
            ? [ZL2Theme primaryContainer] : [ZL2Theme surfaceContainer];
        option.layer.cornerRadius = [ZL2Theme radiusS];
        option.layer.masksToBounds = YES;
        option.translatesAutoresizingMaskIntoConstraints = NO;
        [option.heightAnchor constraintEqualToConstant:44].active = YES;
        [option addTarget:self action:@selector(ame436_favSheetOptionTapped:)
         forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(option, @selector(ame436_favSheetOptionTapped:), slug, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(option, "ame436_fav_onPick", onPick, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [stack addArrangedSubview:option];
    }
    [stack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor].active = YES;
    [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:8].active = YES;
    [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-8].active = YES;

    CGFloat ame436_height = ((CGFloat)ame436_rows.count) * 50.0 + 110.0;
    if (footerHint.length > 0) ame436_height += 30.0;
    // ★Task496-B：弹层高度域自适应最小可视高——旧口径硬顶 420pt，在
    //   iPhone SE 横屏 / iPad 分屏窄高（~320-440pt）下弹层顶部（标题/首行）
    //   被推出屏外不可达（sheet chrome ≈ 抓手+边距+安全区底 ≈ 56pt）。
    //   统一改为 MIN(设计上限, 视口高-56)，保底 160 维持内滚动可用。
    ame436_height = [self ame496b_sheetContentHeightCap:420.0 candidate:ame436_height];

    NSLayoutYAxisAnchor *ame436_scrollBottomAnchor = content.bottomAnchor;
    if (footerHint.length > 0) {
        UILabel *hintLabel = [[UILabel alloc] init];
        hintLabel.text = footerHint;
        hintLabel.font = [ZL2Theme fontLabelMedium];
        hintLabel.textColor = [ZL2Theme onSurfaceVariant];
        hintLabel.numberOfLines = 2;
        hintLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [content addSubview:hintLabel];
        [NSLayoutConstraint activateConstraints:@[
            [hintLabel.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:20],
            [hintLabel.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-20],
            [hintLabel.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-8],
        ]];
        ame436_scrollBottomAnchor = hintLabel.topAnchor;   // 脚注在场时列表底距挂脚注上方
    }

    [NSLayoutConstraint activateConstraints:@[
        [content.widthAnchor constraintEqualToConstant:ame436_width],
        [content.heightAnchor constraintEqualToConstant:ame436_height],
        [titleLabel.topAnchor constraintEqualToAnchor:content.topAnchor constant:18],
        [titleLabel.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:20],
        [scroll.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:12],
        [scroll.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:16],
        [scroll.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-16],
        [scroll.bottomAnchor constraintEqualToAnchor:ame436_scrollBottomAnchor constant:-6],
    ]];

    [ZL2M3BottomSheet presentWithContentView:content
                                  onDismiss:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.ame436_favSheetContent = nil;
        (void)weakContent;
    }];
    return content;
}

- (void)ame436_favSheetOptionTapped:(UIButton *)sender {
    NSString *slug = objc_getAssociatedObject(sender, @selector(ame436_favSheetOptionTapped:));
    void (^onPick)(NSString *) = objc_getAssociatedObject(sender, "ame436_fav_onPick");
    UIView *content = self.ame436_favSheetContent;
    if (content) [ZL2M3BottomSheet dismissWithContentView:content];
    if (onPick) onPick(slug ?: @"");
}

// ★Task441 ④ 多选选项弹层（单选构建器同视觉语言——行点击即翻转成员资格，
// 选中行 primaryContainer 高亮；底部「完成」应用并收口，全不选=清空=不限）
- (UIView *)ame436_favMultiOptionSheetWithTitle:(NSString *)title
                                     footerHint:(NSString *)footerHint
                                        options:(NSArray<NSDictionary *> *)options
                                   selectedSlugs:(NSArray<NSString *> *)selectedSlugs
                                        onApply:(void (^)(NSArray<NSString *> *slugs))onApply {
    CGFloat ame436_width = MIN(440.0, self.view.bounds.size.width - 48.0);
    if (ame436_width < 280.0) ame436_width = 280.0;

    UIView *content = [[UIView alloc] init];
    content.backgroundColor = [ZL2Theme surfaceContainerLow];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    content.layer.cornerRadius = [ZL2Theme radiusXL];
    content.layer.masksToBounds = YES;

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = title;
    titleLabel.font = [ZL2Theme fontTitleMedium];
    titleLabel.textColor = [ZL2Theme onSurface];
    titleLabel.numberOfLines = 1;
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:titleLabel];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.backgroundColor = [UIColor clearColor];
    scroll.showsVerticalScrollIndicator = YES;
    scroll.alwaysBounceVertical = YES;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:scroll];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 6;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];

    NSMutableSet<NSString *> *ame441_selected = [NSMutableSet setWithArray:
        [selectedSlugs isKindOfClass:[NSArray class]] ? selectedSlugs : @[]];
    for (NSDictionary *entry in options) {
        NSString *slug = [entry[@"slug"] isKindOfClass:[NSString class]] ? entry[@"slug"] : @"";
        NSString *name = [entry[@"name"] isKindOfClass:[NSString class]] ? entry[@"name"] : slug;
        if (slug.length == 0) continue;
        UIButton *option = [UIButton buttonWithType:UIButtonTypeCustom];
        option.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        option.titleEdgeInsets = UIEdgeInsetsMake(0, 14, 0, 14);
        option.titleLabel.font = [ZL2Theme fontBodyLarge];
        [option setTitle:name forState:UIControlStateNormal];
        [option setTitleColor:[ZL2Theme onSurface] forState:UIControlStateNormal];
        option.backgroundColor = [ame441_selected containsObject:slug]
            ? [ZL2Theme primaryContainer] : [ZL2Theme surfaceContainer];
        option.layer.cornerRadius = [ZL2Theme radiusS];
        option.layer.masksToBounds = YES;
        option.translatesAutoresizingMaskIntoConstraints = NO;
        [option.heightAnchor constraintEqualToConstant:44].active = YES;
        [option addTarget:self action:@selector(ame441_favMultiRowTapped:)
         forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(option, @selector(ame441_favMultiRowTapped:), slug, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(option, "ame441_fav_multiset", ame441_selected, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(option, "ame441_fav_stack", stack, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [stack addArrangedSubview:option];
    }
    [stack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor].active = YES;
    [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:8].active = YES;
    [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-8].active = YES;

    // 底部「完成」应用钮（primary 实底，ZL2M3Dialog 确认钮同色调语言）
    UIButton *applyButton = [UIButton buttonWithType:UIButtonTypeCustom];
    applyButton.backgroundColor = [ZL2Theme primary];
    applyButton.layer.cornerRadius = [ZL2Theme radiusS];
    applyButton.layer.masksToBounds = YES;
    applyButton.translatesAutoresizingMaskIntoConstraints = NO;
    [applyButton setTitle:localize(@"resman.common.done", @"完成") forState:UIControlStateNormal];
    [applyButton setTitleColor:[ZL2Theme onPrimary] forState:UIControlStateNormal];
    applyButton.titleLabel.font = [ZL2Theme fontLabelLarge];
    [applyButton addTarget:self action:@selector(ame441_favMultiApplyTapped:)
          forControlEvents:UIControlEventTouchUpInside];
    objc_setAssociatedObject(applyButton, "ame441_fav_multiset", ame441_selected, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(applyButton, "ame441_fav_onApply", onApply, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(applyButton, "ame441_fav_content", content, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [content addSubview:applyButton];

    CGFloat ame436_height = ((CGFloat)stack.arrangedSubviews.count) * 50.0 + 168.0;
    if (footerHint.length > 0) ame436_height += 30.0;
    // ★Task496-B：同上——弹层高度域自适应最小可视高（旧硬顶 420pt）。
    ame436_height = [self ame496b_sheetContentHeightCap:420.0 candidate:ame436_height];

    NSLayoutYAxisAnchor *ame436_scrollBottomAnchor = applyButton.topAnchor;
    if (footerHint.length > 0) {
        UILabel *hintLabel = [[UILabel alloc] init];
        hintLabel.text = footerHint;
        hintLabel.font = [ZL2Theme fontLabelMedium];
        hintLabel.textColor = [ZL2Theme onSurfaceVariant];
        hintLabel.numberOfLines = 2;
        hintLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [content addSubview:hintLabel];
        [NSLayoutConstraint activateConstraints:@[
            [hintLabel.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:20],
            [hintLabel.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-20],
            [hintLabel.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-8],
        ]];
        ame436_scrollBottomAnchor = hintLabel.topAnchor;
    }

    [NSLayoutConstraint activateConstraints:@[
        [content.widthAnchor constraintEqualToConstant:ame436_width],
        [content.heightAnchor constraintEqualToConstant:ame436_height],
        [titleLabel.topAnchor constraintEqualToAnchor:content.topAnchor constant:18],
        [titleLabel.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:20],
        [scroll.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:12],
        [scroll.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:16],
        [scroll.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-16],
        [scroll.bottomAnchor constraintEqualToAnchor:ame436_scrollBottomAnchor constant:-6],
        [applyButton.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:20],
        [applyButton.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-20],
        [applyButton.heightAnchor constraintEqualToConstant:40],
    ]];
    if (footerHint.length == 0) {
        [applyButton.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-16].active = YES;
    }

    __weak typeof(self) weakSelf = self;
    [ZL2M3BottomSheet presentWithContentView:content
                                  onDismiss:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.ame436_favSheetContent = nil;
    }];
    return content;
}

- (void)ame441_favMultiRowTapped:(UIButton *)sender {
    NSString *ame441_slug = objc_getAssociatedObject(sender, @selector(ame441_favMultiRowTapped:));
    NSMutableSet<NSString *> *ame441_selected = objc_getAssociatedObject(sender, "ame441_fav_multiset");
    UIStackView *ame441_stack = objc_getAssociatedObject(sender, "ame441_fav_stack");
    if (ame441_slug.length == 0 || !ame441_selected) return;
    if ([ame441_selected containsObject:ame441_slug]) {
        [ame441_selected removeObject:ame441_slug];
    } else {
        [ame441_selected addObject:ame441_slug];
    }
    // 同弹层全部行重刷选中态（集合 = 唯一事实源）
    for (UIView *ame441_row in ame441_stack.arrangedSubviews) {
        if (![ame441_row isKindOfClass:[UIButton class]]) continue;
        NSString *ame441_rowSlug = objc_getAssociatedObject(ame441_row, @selector(ame441_favMultiRowTapped:));
        BOOL ame441_on = ame441_rowSlug.length > 0 && [ame441_selected containsObject:ame441_rowSlug];
        ((UIButton *)ame441_row).backgroundColor = ame441_on
            ? [ZL2Theme primaryContainer] : [ZL2Theme surfaceContainer];
    }
}

- (void)ame441_favMultiApplyTapped:(UIButton *)sender {
    NSMutableSet<NSString *> *ame441_selected = objc_getAssociatedObject(sender, "ame441_fav_multiset");
    void (^ame441_onApply)(NSArray<NSString *> *) = objc_getAssociatedObject(sender, "ame441_fav_onApply");
    UIView *ame441_content = objc_getAssociatedObject(sender, "ame441_fav_content");
    if (ame441_content) [ZL2M3BottomSheet dismissWithContentView:ame441_content];
    if (ame441_onApply) ame441_onApply(ame441_selected ? ame441_selected.allObjects : @[]);
}

#pragma mark - 搜索触发（0.5s 防抖文本变化 / 平台 / 排序）

- (void)ame_debouncedSearchText:(NSString *)text {
    // 0.5s 防抖（任务规格）：代际号失效旧回调，停止输入 0.5s 后自动触发
    NSString *value = text ?: @"";
    self.inputGeneration += 1;
    NSInteger gen = self.inputGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (gen != self.inputGeneration) return;   // 0.5s 内又有输入
        if ([value isEqualToString:self.searchQuery ?: @""]) return;   // 内容未变不重搜
        [self ame_triggerSearchWithQuery:value];
    });
}

// 目标平台下拉（★Task428 起三档：聚合（第一项+默认） | Modrinth | CurseForge；
// 选择持久化进下载源偏好并整页重搜；★Task432 起存档类别入口同权可达）
- (void)ame_platformTapped {
    __weak typeof(self) weakSelf = self;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:localize(@"dl.asset.filter.platform", nil)
                                                                  message:nil
                                                           preferredStyle:UIAlertControllerStyleActionSheet];
    // ★Task428（4.3）：聚合为第一项（FCL 下载页三态源选择同款）
    [sheet addAction:[UIAlertAction actionWithTitle:localize(@"ame428.platform.aggregate", @"聚合")
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        [strongSelf ame_applyPlatform:3];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Modrinth"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        [strongSelf ame_applyPlatform:1];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"CurseForge"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        [strongSelf ame_applyPlatform:2];
    }]];
    // ★Task428：取消项改用通用取消键（原 i18n_str_84 是"视频背景已设置"——
    //   裸键错接，随本方法编辑一并修正）
    [sheet addAction:[UIAlertAction actionWithTitle:localize(@"resman.common.cancel", nil)
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    sheet.popoverPresentationController.sourceView = self.platformControl;
    sheet.popoverPresentationController.sourceRect = self.platformControl.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)ame_applyPlatform:(NSInteger)platform {
    // ★Task428（4.3）：platform 值域 1=Modrinth 2=CurseForge 3=聚合（持久化
    //   "aggregate" 与旧下载页 ame291 同值域，双页偏好互通）
    if (platform != 1 && platform != 2 && platform != 3) return;
    if (platform == self.platformOverride) return;
    self.platformOverride = platform;
    [PLPreferences setDownloadSource:(platform == 2 ? @"curseforge"
                                      : (platform == 3 ? @"aggregate" : @"modrinth"))
                            forType:[self ame_typeToken]];
    // ★Task428（4.4）：切到 CF 档预取 CF 分类树（右栏分类值域切 CF 口径）
    [self ame428_prefetchCurseForgeCategoryTableIfNeeded];
    [self ame_applyFilterPanelAppearance];
    [self ame_triggerSearchWithQuery:(self.searchQuery ?: @"")];
}

// 排序方式下拉（五档 PlatformSortField；ZL2 下拉菜单语义的 iOS 等价物）
- (void)ame_sortTapped {
    __weak typeof(self) weakSelf = self;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:localize(@"i18n_str_161", nil)
                                                                  message:nil
                                                           preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSUInteger i = 0; i < self.sortValues.count; i++) {
        NSString *value = self.sortValues[i];
        NSString *title = localize(self.sortTitleKeys[i], nil);
        if (title.length == 0) title = value;
        [sheet addAction:[UIAlertAction actionWithTitle:title
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            if ([value isEqualToString:strongSelf.sortField ?: @""]) return;
            strongSelf.sortField = value;
            [strongSelf ame_applyFilterPanelAppearance];
            [strongSelf ame_triggerSearchWithQuery:(strongSelf.searchQuery ?: @"")];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:localize(@"i18n_str_84", nil)
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    sheet.popoverPresentationController.sourceView = self.sortControl;
    sheet.popoverPresentationController.sourceRect = self.sortControl.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)ame_triggerSearchWithQuery:(NSString *)query {
    self.searchQuery = query ?: @"";
    self.hasSearched = YES;
    self.currentPage = 1;
    self.knownTotalCount = 0;
    self.requestGeneration += 1;   // 新搜索使在途响应过期
    [self ame_loadListWithReset:YES];
}

#pragma mark - 数据加载（旧页 loadXxxList 语义等价移植）

#pragma mark - 数据加载（7.0-UI-16：ZL2 PageController 页码语义整页替换）

- (void)ame_loadListWithReset:(BOOL)reset {
    if (reset) {
        self.currentOffset = (self.currentPage - 1) * ZL2AssetSearchPageSize;
        self.hasMore = YES;
        [self.results removeAllObjects];
        [self.tableView reloadData];
        [self ame_refreshEmptyAndLoading];
        [self ame_updatePaginationUI];
    }
    if (self.inFlight) {
        // 请求期间防重入（任务规格）：记住 latest-wins，当前请求收尾后自动补发
        if (reset) self.pendingSearchAfterFlight = YES;
        return;
    }

    // CurseForge 单源档门控（★Task432 由「存档恒拦截」收窄为「仅 CF 单源档」：
    //   存档轨双源放开后，聚合/Modrinth 档由聚合服务单源降级（Task429 N6a）
    //   与 Modrinth 直连自然承接，不再被 CF 可用性拦截；Task162 口径——
    //   key 仅官方直连需要）
    if ([self ame_apiSourceForType] == 2 && ![CurseForgeAPI isSourceAvailable]) {
        self.inFlight = NO;
        [self ame_showEmptyStateWithIcon:@"globe" fallback:@"globe.fill"
                                    text:localize(@"i18n_str_185", nil)];
        [self.loadingIndicator stopAnimating];
        return;
    }

    self.inFlight = YES;
    [self ame_refreshEmptyAndLoading];

    NSMutableDictionary *filters = [NSMutableDictionary dictionary];
    filters[@"limit"] = @(ZL2AssetSearchPageSize);
    filters[@"offset"] = @(self.currentOffset);
    if (self.searchQuery.length > 0) {
        filters[@"query"] = self.searchQuery;
    }
    switch (self.assetType) {
        case ZL2AssetSearchTypeMod:
            // projectType 缺省 = mod（旧页 loadModList 不发该键，L2029-2044）
            break;
        case ZL2AssetSearchTypeModpack:
            // 旧页 loadModpackList L2191-2213：isModpack + projectType 双保险
            filters[@"isModpack"] = @YES;
            filters[@"projectType"] = @"modpack";
            break;
        case ZL2AssetSearchTypeResourcePack:
            filters[@"projectType"] = @"resourcepack";
            break;
        case ZL2AssetSearchTypeWorld:
            filters[@"projectType"] = @"world";
            break;
        case ZL2AssetSearchTypeShader:
            filters[@"projectType"] = @"shader";
            break;
        case ZL2AssetSearchTypeDataPack:
            // Task323：数据包（CurseForge classId 映射既有 kCurseForgeClassIDDataPacks /
            //   Modrinth project_type:datapack facet 直通）
            filters[@"projectType"] = @"datapack";
            break;
    }
    if (self.sortField.length > 0) {
        filters[@"sort"] = self.sortField;
    }
    // 游戏版本筛选（右栏版本选择弹层；两平台 API 均消费 mcVersion 键：
    // Modrinth facets versions:X / CurseForge gameVersion 参数）
    if (self.gameVersionFilter.length > 0) {
        filters[@"mcVersion"] = self.gameVersionFilter;
    }

    // ★ Task323：加载器筛选（模组/整合包；两平台 API 均消费 loader 键：
    //   CurseForge modLoaderType=fabric 4/forge 1/quilt 5/neoforge 6；
    //   Modrinth facets categories:<loader>；资源包/光影/数据包/存档由
    //   CurseForgeAPI ame173 闸门禁发，本页也只在模组/整合包暴露字段）
    if ((self.assetType == ZL2AssetSearchTypeMod || self.assetType == ZL2AssetSearchTypeModpack) &&
        self.loaderFilter.length > 0) {
        filters[@"loader"] = self.loaderFilter;
    }

    // 分类筛选（Task316：两平台 API 均消费 category 键——Modrinth facets
    // categories:<slug> / CurseForge categories=<id>）
    // ★Task428（4.4）：CF 异步搜索路径本任务起真正消费该键（ame316 归一解析
    //   + 失配回退感知）；Modrinth 异步路径暂不消费（ModrinthAPI.m 本轮只读，
    //   同步路径既有——见任务报告未尽事项）
    if (self.categoryFilter.length > 0) {
        filters[@"category"] = self.categoryFilter;
    }

    NSInteger gen = self.requestGeneration;
    __weak typeof(self) weakSelf = self;

    // ★Task428（4.3）：聚合档 → 双源并行服务（交错合并 CF 在前 + 去重 +
    //   单源降级/分类失配提示；分页 total = 两源之和上界口径）
    if ([self ame_isAggregateMode]) {
        [self ame428_loadListAggregateWithFilters:filters generation:gen];
        return;
    }

    id api = [self ame_searchAPI];
    [api searchModWithFilters:filters
                   completion:^(NSArray * _Nullable results, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            strongSelf.inFlight = NO;

            // 过期响应防护：发起后搜索词/排序/页码已变更（generation 已递增）直接丢弃；
            // 若期间有新搜索排队（latest-wins）则补发
            if (gen != strongSelf.requestGeneration) {
                if (strongSelf.pendingSearchAfterFlight) {
                    strongSelf.pendingSearchAfterFlight = NO;
                    [strongSelf ame_loadListWithReset:YES];
                }
                return;
            }

            if (results) {
                // 页码语义：整页替换（ZL2 PageController 翻页口径，非滚动追加）
                [strongSelf.results removeAllObjects];
                [strongSelf.results addObjectsFromArray:results];
                strongSelf.hasMore = ((NSInteger)results.count >= ZL2AssetSearchPageSize);
                // 总页数来源：两平台搜索响应 total（桩/异常路径 0 = 未知，页码
                // 退化为"第 N 页"；CurseForge pagination.totalCount / Modrinth total_hits）
                if ([api isKindOfClass:[CurseForgeAPI class]]) {
                    strongSelf.knownTotalCount = [(CurseForgeAPI *)api lastSearchTotalCount];
                } else if ([api isKindOfClass:[ModrinthAPI class]]) {
                    strongSelf.knownTotalCount = [(ModrinthAPI *)api lastSearchTotalCount];
                }
                [strongSelf.tableView reloadData];
            } else if (error) {
                [strongSelf ame_showError:error.localizedDescription];
            }

            // ★Task428（4.4）：CF 单源档分类失配回退提示——请求携带分类筛选但
            //   ame316 在该 classId 下无映射时，CF 侧已去分类参数回退全部结果，
            //   不再静默不筛（预览桩未实现该成员时守卫跳过）
            if ([api isKindOfClass:[CurseForgeAPI class]] && strongSelf.categoryFilter.length > 0) {
                NSString *ame428_fallback = nil;
                if ([[CurseForgeAPI sharedInstance] respondsToSelector:@selector(ame428_lastCategoryFallbackSlug)]) {
                    ame428_fallback = [(CurseForgeAPI *)[CurseForgeAPI sharedInstance] ame428_lastCategoryFallbackSlug];
                }
                if (ame428_fallback.length > 0) {
                    [strongSelf ame428_showTransientNotice:localize(@"ame428.cf.category_fallback",
                                                                    @"该分类在 CurseForge 不存在，已回退全部结果")
                                                     title:localize(@"i18n_str_388", @"提示")];
                }
            }

            [strongSelf ame_refreshEmptyAndLoading];
            [strongSelf ame_updatePaginationUI];

            if (strongSelf.pendingSearchAfterFlight) {
                strongSelf.pendingSearchAfterFlight = NO;
                [strongSelf ame_loadListWithReset:YES];
            }
        });
    }];
}

#pragma mark - ★Task428（4.3）：聚合档数据加载 + ★Task428（4.4）：CF 分类值域

// 聚合档数据加载（ZL2AggregatedSearchService 消费侧）。完成回调与单源路径
// 同构：整页替换 + total 驱动页码 + 降级提示 Toast + latest-wins 补发；
// hasMore 取"任一源满页"；条目自带 apiSource（徽标/路由/收藏快照按条目
// 自身来源，混排天然正确）。
- (void)ame428_loadListAggregateWithFilters:(NSDictionary *)filters
                                 generation:(NSInteger)gen {
    __weak typeof(self) weakSelf = self;
    [[ZL2AggregatedSearchService sharedService] searchAggregatedWithFilters:filters
                                                                completion:^(NSArray<NSDictionary *> * _Nullable merged,
                                                                             NSUInteger cfTotal,
                                                                             NSUInteger mrTotal,
                                                                             BOOL hasMore,
                                                                             NSError * _Nullable error,
                                                                             NSString * _Nullable warning) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            strongSelf.inFlight = NO;

            // 过期响应防护（单源路径同款）：代际不匹配整包丢弃，latest-wins 补发
            if (gen != strongSelf.requestGeneration) {
                if (strongSelf.pendingSearchAfterFlight) {
                    strongSelf.pendingSearchAfterFlight = NO;
                    [strongSelf ame_loadListWithReset:YES];
                }
                return;
            }

            if (merged) {
                [strongSelf.results removeAllObjects];
                [strongSelf.results addObjectsFromArray:merged];
                strongSelf.hasMore = hasMore;
                // 总页数 = 两源 total 之和（去重后实际条数略少，上界口径；
                // 单源失败侧计 0，页码随降级结果收敛）
                strongSelf.knownTotalCount = cfTotal + mrTotal;
                [strongSelf.tableView reloadData];
            } else if (error) {
                [strongSelf ame_showError:error.localizedDescription];
            }

            // 降级提示（单源失败 / CF 分类失配回退）：3s 自动消退信息条，
            // 不整页报错（旧页 ame291_showPartialWarning 同语义）
            if (warning.length > 0) {
                [strongSelf ame428_showTransientNotice:warning
                                                  title:localize(@"ame291.dl.aggregate_partial_title", @"聚合搜索")];
            }

            [strongSelf ame_refreshEmptyAndLoading];
            [strongSelf ame_updatePaginationUI];

            if (strongSelf.pendingSearchAfterFlight) {
                strongSelf.pendingSearchAfterFlight = NO;
                [strongSelf ame_loadListWithReset:YES];
            }
        });
    }];
}

// 3s 自动消退信息条（旧页 ame291_showPartialWarning 同款实现；ZL2 系页面
// 既有 toast/横幅机制 = InlineMessageView——本页 ame_showError/Success 同源）
- (void)ame428_showTransientNotice:(NSString *)message title:(NSString *)title {
    if (message.length == 0) return;
    InlineMessageView *notice = [InlineMessageView showInViewController:self
                                                                  title:title
                                                                message:message
                                                                   type:InlineMessageTypeInfo];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [notice dismiss];
    });
}

// ★Task428（4.4）：分类值域口径——CF 单源档用 CF 分类树（★Task432：原
// 「含 world 强制 CF」随双源放开退役，world 不再恒 CF 单源档）；
// Modrinth / 聚合档维持 Modrinth slug 口径（聚合档 CF 侧失配回退 + 提示）
- (BOOL)ame428_categoryDomainIsCurseForge {
    return [self ame_apiSourceForType] == 2;
}

// ★Task428（4.4）：CF 分类树预取（后台一次，按类型缓存；CF 档右栏分类弹层
// 值域数据源）。拉取失败回退 Modrinth 口径表（存量行为）+ 信息条告知；
// 本会话已尝试过不再打网（防切档抖动重复请求）。
- (void)ame428_prefetchCurseForgeCategoryTableIfNeeded {
    if (self.favoritesMode) return;
    if (![self ame428_categoryDomainIsCurseForge]) return;
    NSString *typeToken = [self ame_typeToken];
    if (self.ame428_cfCategoryFetchDone && [self.ame428_cfCategoryType isEqualToString:typeToken]) {
        return;
    }
    self.ame428_cfCategoryFetchDone = YES;
    self.ame428_cfCategoryType = typeToken;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        NSArray<NSDictionary<NSString *, NSString *> *> *ame428_tree =
            [[ZL2AggregatedSearchService sharedService] curseForgeCategoryListForProjectType:typeToken];
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf2 = weakSelf;
            if (!strongSelf2) return;
            if (ame428_tree.count > 0) {
                // 反查本地化展示名（CF slug/name 经 ame316 别名表反向对回
                // Modrinth 口径表，对得上的用本地化名，否则用 CF 原名）
                strongSelf2.ame428_cfCategoryTable = [strongSelf2 ame428_localizedCurseForgeCategoryTree:ame428_tree];
            } else {
                // 拉取失败（含预览桩无网络层）：回退 Modrinth 口径 + 信息条告知
                [strongSelf2 ame428_showTransientNotice:localize(@"ame428.cf.category_load_failed",
                                                                  @"CurseForge 分类加载失败，已展示通用分类")
                                                  title:localize(@"i18n_str_388", @"提示")];
            }
            [strongSelf2 ame_applyFilterPanelAppearance];
        });
    });
}

// ★Task428（4.4）：CF 分类树展示名反查——CF 官方 slug/name 经 ame316 的
// 别名表反向（vanilla-plus→vanilla+ / world-gen→worldgen；尺寸枚举恒等）
// 对回 Modrinth 口径表：命中取本地化名，未命中回退 CF 自带 name（英文
// 原口径）。slug 键保持 CF 官方值（搜索时 ame316 精确解析）。
- (NSArray<NSDictionary<NSString *, NSString *> *> *)ame428_localizedCurseForgeCategoryTree:(NSArray<NSDictionary<NSString *, NSString *> *> *)cfTree {
    NSDictionary<NSString *, NSString *> *ame428_reverseAlias = @{
        @"vanilla-plus": @"vanilla+",
        @"world-gen": @"worldgen",
    };
    // Modrinth 口径 slug → 本地化名（不含 CF 域前置分支的原始表）
    NSMutableDictionary<NSString *, NSString *> *ame428_mrNames = [NSMutableDictionary dictionary];
    for (NSDictionary *ame428_entry in [self ame428_modrinthCategoryTable]) {
        NSString *ame428_slug = [ame428_entry[@"slug"] isKindOfClass:NSString.class] ? ame428_entry[@"slug"] : nil;
        if (ame428_slug.length == 0) continue;
        ame428_mrNames[ame428_slug] = [ame428_entry[@"name"] isKindOfClass:NSString.class]
            ? ame428_entry[@"name"] : ame428_slug;
    }
    NSMutableArray<NSDictionary<NSString *, NSString *> *> *ame428_result = [NSMutableArray array];
    for (NSDictionary<NSString *, NSString *> *ame428_cf in cfTree) {
        NSString *ame428_slug = ame428_cf[@"slug"];
        NSString *ame428_name = ame428_cf[@"name"];
        NSString *ame428_localized = ame428_mrNames[ame428_slug];
        if (ame428_localized == nil) {
            NSString *ame428_reversed = ame428_reverseAlias[ame428_slug];
            if (ame428_reversed.length > 0) {
                ame428_localized = ame428_mrNames[ame428_reversed];
            }
        }
        [ame428_result addObject:@{
            @"slug": ame428_slug,
            @"name": (ame428_localized.length > 0 ? ame428_localized : ame428_name),
        }];
    }
    return ame428_result;
}

#pragma mark - 页码控制器（ZL2 PageController）

- (void)ame_updatePaginationUI {
    if (self.favoritesMode) {
        self.paginationBar.hidden = YES;
        return;
    }
    self.paginationBar.hidden = NO;
    BOOL hasTotal = (self.knownTotalCount > 0);
    NSInteger totalPages = 0;
    if (hasTotal) {
        totalPages = (NSInteger)((self.knownTotalCount + (NSUInteger)ZL2AssetSearchPageSize - 1)
                                 / (NSUInteger)ZL2AssetSearchPageSize);
        if (totalPages < 1) totalPages = 1;
    }
    if (hasTotal) {
        self.pageInfoLabel.text = [NSString stringWithFormat:@"%ld / %ld",
                                   (long)self.currentPage, (long)totalPages];
    } else {
        self.pageInfoLabel.text = [NSString stringWithFormat:localize(@"dl.asset.page", nil), (long)self.currentPage];
    }
    BOOL prevEnabled = (self.currentPage > 1);
    BOOL nextEnabled = hasTotal ? (self.currentPage < totalPages) : self.hasMore;
    self.prevPageButton.enabled = prevEnabled;
    self.nextPageButton.enabled = nextEnabled;
    self.prevPageButton.alpha = prevEnabled ? 1.0 : 0.35;
    self.nextPageButton.alpha = nextEnabled ? 1.0 : 0.35;
}

- (void)ame_prevPageTapped {
    if (self.inFlight || self.currentPage <= 1) return;
    self.currentPage -= 1;
    self.requestGeneration += 1;
    [self ame_loadListWithReset:YES];
}

- (void)ame_nextPageTapped {
    if (self.inFlight) return;
    if (self.knownTotalCount > 0) {
        NSInteger totalPages = (NSInteger)((self.knownTotalCount + (NSUInteger)ZL2AssetSearchPageSize - 1)
                                           / (NSUInteger)ZL2AssetSearchPageSize);
        if (self.currentPage >= totalPages) return;
    } else if (!self.hasMore) {
        return;
    }
    self.currentPage += 1;
    self.requestGeneration += 1;
    [self ame_loadListWithReset:YES];
}

#pragma mark - 游戏版本选择弹层（ZL2 版本筛选对话框语义，M3 底部弹层承载）

// ★Task496-B：底部弹层高度域自适应。旧口径各弹层内容硬顶 420/480/280pt
//   （不感知视口），在最小可视高（iPhone SE 横屏 / iPad 分屏窄高 ~320pt）
//   下弹层整体高度（内容 + 抓手/边距/安全区底 chrome ≈ 56pt）超出屏幕，
//   顶部标题/首行/搜索框被推出屏外不可达。统一收敛：内容高 = MIN(设计
//   上限, 视口高 - 56)，保底 160 维持内部滚动面可用；各弹层内部本就有
//   竖向滚动容器（scroll/table），内容超出即滚动，短内容不滚。
- (CGFloat)ame496b_sheetContentHeightCap:(CGFloat)designCap candidate:(CGFloat)candidate {
    CGFloat viewport = self.view.bounds.size.height;
    if (viewport <= 0.0) return candidate;   // 未布局兜底（防御式，不参与正常路径）
    CGFloat capped = MIN(designCap, viewport - 56.0);
    return MAX(160.0, MIN(candidate, capped));
}

- (void)ame_versionFieldTapped {
    if (self.versionSheetContent) return;   // 弹层已在展示中

    CGFloat contentWidth = MIN(560.0, self.view.bounds.size.width - 48.0);
    if (contentWidth < 280.0) contentWidth = 280.0;

    UIView *content = [[UIView alloc] init];
    content.backgroundColor = [ZL2Theme surfaceContainerLow];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    content.layer.cornerRadius = [ZL2Theme radiusXL];
    content.layer.masksToBounds = YES;
    self.versionSheetContent = content;

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = localize(@"i18n_str_188", nil);
    titleLabel.font = [ZL2Theme fontTitleMedium];
    titleLabel.textColor = [ZL2Theme onSurface];
    titleLabel.numberOfLines = 1;
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:titleLabel];

    UIButton *clearButton = [UIButton buttonWithType:UIButtonTypeCustom];
    clearButton.titleLabel.font = [ZL2Theme fontLabelLarge];
    [clearButton setTitle:localize(@"dl.asset.version.any", nil) forState:UIControlStateNormal];
    [clearButton setTitleColor:[ZL2Theme primary] forState:UIControlStateNormal];
    clearButton.translatesAutoresizingMaskIntoConstraints = NO;
    clearButton.accessibilityLabel = localize(@"dl.asset.version.any", nil);
    [clearButton addTarget:self
                    action:@selector(ame_versionCleared)
          forControlEvents:UIControlEventTouchUpInside];
    [content addSubview:clearButton];

    // 弹层内搜索（版本清单 900+ 条，内筛快速定位）
    UIView *sheetSearchCapsule = [[UIView alloc] init];
    sheetSearchCapsule.backgroundColor = [ZL2Theme surfaceContainerHigh];
    sheetSearchCapsule.layer.cornerRadius = [ZL2Theme radiusS];
    sheetSearchCapsule.layer.masksToBounds = YES;
    sheetSearchCapsule.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:sheetSearchCapsule];

    UIImageView *sheetSearchIcon = [[UIImageView alloc] initWithImage:[ZL2AssetSystemImage(@"magnifyingglass", @"search") imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
    sheetSearchIcon.tintColor = [ZL2Theme onSurfaceVariant];
    sheetSearchIcon.contentMode = UIViewContentModeScaleAspectFit;
    sheetSearchIcon.translatesAutoresizingMaskIntoConstraints = NO;
    sheetSearchIcon.userInteractionEnabled = NO;
    [sheetSearchCapsule addSubview:sheetSearchIcon];

    UITextField *sheetSearchField = [[UITextField alloc] init];
    sheetSearchField.placeholder = localize(@"i18n_str_155", nil);
    sheetSearchField.font = [ZL2Theme fontBodyLarge];
    sheetSearchField.textColor = [ZL2Theme onSurface];
    sheetSearchField.autocorrectionType = UITextAutocorrectionTypeNo;
    sheetSearchField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    sheetSearchField.clearButtonMode = UITextFieldViewModeWhileEditing;
    sheetSearchField.returnKeyType = UIReturnKeySearch;
    sheetSearchField.translatesAutoresizingMaskIntoConstraints = NO;
    sheetSearchField.accessibilityLabel = localize(@"i18n_str_155", nil);
    [sheetSearchCapsule addSubview:sheetSearchField];
    [sheetSearchField addTarget:self
                         action:@selector(ame_sheetSearchChanged:)
               forControlEvents:UIControlEventEditingChanged];

    UITableView *sheetTable = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    sheetTable.backgroundColor = [UIColor clearColor];
    sheetTable.separatorStyle = UITableViewCellSeparatorStyleNone;
    sheetTable.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    sheetTable.translatesAutoresizingMaskIntoConstraints = NO;
    sheetTable.accessibilityLabel = localize(@"ame369.asearch.version_list_a11y", @"版本列表");
    [content addSubview:sheetTable];
    [sheetTable registerClass:[UITableViewCell class] forCellReuseIdentifier:@"ZL2VersionSheetCell"];

    ZL2VersionSheetHandler *handler = [[ZL2VersionSheetHandler alloc] init];
    handler.table = sheetTable;
    self.sheetHandler = handler;
    sheetTable.dataSource = handler;
    sheetTable.delegate = handler;

    __weak typeof(self) weakSelf = self;
    __weak typeof(content) weakContent = content;
    handler.onPick = ^(NSString *versionId) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [ZL2M3BottomSheet dismissWithContentView:content];
        strongSelf.gameVersionFilter = versionId;
        [strongSelf ame_applyFilterPanelAppearance];
        [strongSelf ame_triggerSearchWithQuery:(strongSelf.searchQuery ?: @"")];
    };

    [NSLayoutConstraint activateConstraints:@[
        [content.widthAnchor constraintEqualToConstant:contentWidth],
        // ★Task496-B：版本弹层旧硬顶 480pt——最小可视高下搜索框/标题整段
        //   出屏不可达（本弹层唯一输入面就是顶部搜索框）。改自适应高度域。
        [content.heightAnchor constraintEqualToConstant:
            [self ame496b_sheetContentHeightCap:480.0 candidate:480.0]],

        [titleLabel.topAnchor constraintEqualToAnchor:content.topAnchor constant:18],
        [titleLabel.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:20],

        [clearButton.centerYAnchor constraintEqualToAnchor:titleLabel.centerYAnchor],
        [clearButton.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-20],

        [sheetSearchCapsule.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:12],
        [sheetSearchCapsule.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:20],
        [sheetSearchCapsule.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-20],
        [sheetSearchCapsule.heightAnchor constraintEqualToConstant:40],

        [sheetSearchIcon.leadingAnchor constraintEqualToAnchor:sheetSearchCapsule.leadingAnchor constant:12],
        [sheetSearchIcon.centerYAnchor constraintEqualToAnchor:sheetSearchCapsule.centerYAnchor],
        [sheetSearchIcon.widthAnchor constraintEqualToConstant:16],
        [sheetSearchIcon.heightAnchor constraintEqualToConstant:16],

        [sheetSearchField.leadingAnchor constraintEqualToAnchor:sheetSearchIcon.trailingAnchor constant:8],
        [sheetSearchField.trailingAnchor constraintEqualToAnchor:sheetSearchCapsule.trailingAnchor constant:-10],
        [sheetSearchField.topAnchor constraintEqualToAnchor:sheetSearchCapsule.topAnchor],
        [sheetSearchField.bottomAnchor constraintEqualToAnchor:sheetSearchCapsule.bottomAnchor],

        [sheetTable.topAnchor constraintEqualToAnchor:sheetSearchCapsule.bottomAnchor constant:8],
        [sheetTable.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:8],
        [sheetTable.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-8],
        [sheetTable.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-12],
    ]];

    // 版本清单加载（ZL2VersionIndex 单例：未落定时限时等待，回调恒主线程；
    // latest-* 种子别名不是真实版本号，滤除；弹层已收时静默丢弃）
    [ZL2VersionIndex.sharedIndex remoteVersionsWithCompletion:^(NSArray<NSDictionary<NSString *, id> *> *versions, BOOL loaded) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || strongSelf.versionSheetContent != weakContent) return;
            NSMutableOrderedSet<NSString *> *ids = [NSMutableOrderedSet orderedSet];
            for (NSDictionary *entry in versions) {
                if (![entry isKindOfClass:[NSDictionary class]]) continue;
                NSString *versionId = entry[@"id"];
                if (![versionId isKindOfClass:[NSString class]] || versionId.length == 0) continue;
                if ([versionId hasPrefix:@"latest-"]) continue;
                [ids addObject:versionId];
            }
            ZL2VersionSheetHandler *sheetHandler = (ZL2VersionSheetHandler *)strongSelf.sheetHandler;
            sheetHandler.allVersions = [ids array];
            [sheetHandler reloadFilterWithText:sheetSearchField.text ?: @""];
        });
    }];

    // ★Task496-B 键盘避让：版本弹层含唯一输入面（顶部搜索框），键盘弹出
    //   时盖住弹层下半部列表（部署目标 iOS 14 无系统级自动避让）——按重叠
    //   量调 sheetTable.contentInset.bottom（隐藏归零）；弹层收起时摘除
    //   观察者并复位。版本列表为 UITableView 内滚，inset 即可达性修复。
    __weak UITableView *weakSheetTable = sheetTable;
    __weak typeof(self) weakSelfForKb = self;
    self.versionSheetKeyboardObserver = [[NSNotificationCenter defaultCenter]
        addObserverForName:UIKeyboardWillChangeFrameNotification
                    object:nil queue:[NSOperationQueue mainQueue]
        usingBlock:^(NSNotification *note) {
            UITableView *table = weakSheetTable;
            __strong typeof(weakSelfForKb) strongSelfForKb = weakSelfForKb;
            if (!table || !strongSelfForKb) return;
            CGRect kbEnd = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
            CGFloat overlap = MAX(0.0, strongSelfForKb.view.bounds.size.height - kbEnd.origin.y);
            UIEdgeInsets inset = table.contentInset;
            inset.bottom = (overlap > 0.0) ? overlap + 8.0 : 0.0;
            table.contentInset = inset;
        }];

    [ZL2M3BottomSheet presentWithContentView:content
                                  onDismiss:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (strongSelf.versionSheetKeyboardObserver != nil) {
            [[NSNotificationCenter defaultCenter]
                removeObserver:strongSelf.versionSheetKeyboardObserver];
            strongSelf.versionSheetKeyboardObserver = nil;
        }
        strongSelf.versionSheetContent = nil;
        strongSelf.sheetHandler = nil;
    }];
}

- (void)ame_sheetSearchChanged:(UITextField *)field {
    ZL2VersionSheetHandler *handler = (ZL2VersionSheetHandler *)self.sheetHandler;
    if (!handler) return;
    [handler reloadFilterWithText:(field.text ?: @"")];
}

- (void)ame_versionCleared {
    UIView *content = self.versionSheetContent;
    if (content) {
        [ZL2M3BottomSheet dismissWithContentView:content];
    }
    self.gameVersionFilter = nil;
    [self ame_applyFilterPanelAppearance];
    [self ame_triggerSearchWithQuery:(self.searchQuery ?: @"")];
}

#pragma mark - 分类筛选（Task316 ZL2 筛选同步：分类 slug 表 + 弹层选择器）

/// 分类 slug 表（Modrinth 官方 tag 值域；ZL2 ScreenCategories 同源）。
/// 展示名走属性赋值（task248 闸2 仅查 selector 写入点，ZL2SettingPages 先例）；
/// CurseForge 侧按 name/slug 归一匹配（见 CurseForgeAPI ame316 解析）。
- (NSArray<NSDictionary *> *)ame_categoryTableForType {
    // ★Task428（4.4）：分类值域按当前源动态切换——CF 单源档优先展示 CF 分类树
    //   （★Task432：原「含 world 强制 CF」特判随存档轨双源放开退役；
    //   slug=CF 官方口径，ame316 映射/别名表同源；已后台拉取缓存）；
    //   未拉取/拉取失败回退下方 Modrinth slug 口径表
    //   （存量行为不变，另出信息条提示）。
    if ([self ame428_categoryDomainIsCurseForge] && self.ame428_cfCategoryTable.count > 0) {
        return self.ame428_cfCategoryTable;
    }
    return [self ame428_modrinthCategoryTable];
}

// ★Task428（4.4）：Modrinth 口径原始分类表（ame_categoryTableForType 的
// 域无关基底；CF 分类树展示名反查也消费本表）
// ★Task436：本体迁至 ame436_modrinthCategoryTableForType:（收藏页并集值域
//   复用同一份 slug→本地化名表，免跨域复制 50+ 键）
- (NSArray<NSDictionary *> *)ame428_modrinthCategoryTable {
    return [self ame436_modrinthCategoryTableForType:[self ame_typeToken]];
}

// 域参数化分类表（★Task436：type = ame_typeToken 同款令牌 mod/modpack/
// resourcepack/shader/world/datapack；收藏页并集值域数据源）
- (NSArray<NSDictionary *> *)ame436_modrinthCategoryTableForType:(NSString *)type {
    // ★Task428：条目改字典形态（@{@"slug":…, @"name":…}）——原数组字面量
    //   @[slug, name] 与消费端 entry[@"slug"]/entry[@"name"]（objectForKeyed
    //   Subscript:）不匹配，分类弹层一打开即 unrecognized selector 崩溃
    //   （Task316 遗留潜伏雷，随 4.4 值域切换一并修复；CF 分类树同为字典
    //   形态，两口径同构消费）。
    NSDictionary *tables = @{
        @"mod": @[
            @{@"slug": @"adventure", @"name": localize(@"ame369.asearch.cat.adventure", @"冒险")},
            @{@"slug": @"technology", @"name": localize(@"ame369.asearch.cat.technology", @"科技")},
            @{@"slug": @"magic", @"name": localize(@"ame369.asearch.cat.magic", @"魔法")},
            @{@"slug": @"utility", @"name": localize(@"ame369.asearch.cat.utility", @"实用")},
            @{@"slug": @"optimization", @"name": localize(@"ame369.asearch.cat.optimization", @"性能优化")},
            @{@"slug": @"decoration", @"name": localize(@"ame369.asearch.cat.decoration", @"装饰")},
            @{@"slug": @"equipment", @"name": localize(@"ame369.asearch.cat.equipment", @"装备")},
            @{@"slug": @"combat", @"name": localize(@"ame369.asearch.cat.combat", @"战斗")},
            @{@"slug": @"food", @"name": localize(@"ame369.asearch.cat.food", @"食物")},
            @{@"slug": @"storage", @"name": localize(@"ame369.asearch.cat.storage", @"存储")},
            @{@"slug": @"transportation", @"name": localize(@"ame369.asearch.cat.transportation", @"运输")},
            @{@"slug": @"worldgen", @"name": localize(@"ame369.asearch.cat.worldgen", @"世界生成")},
            @{@"slug": @"library", @"name": localize(@"ame369.asearch.cat.library", @"前置库")},
            @{@"slug": @"social", @"name": localize(@"ame369.asearch.cat.social", @"社交")},
            @{@"slug": @"education", @"name": localize(@"ame369.asearch.cat.education", @"教育")},
            @{@"slug": @"economy", @"name": localize(@"ame369.asearch.cat.economy", @"经济")},
            @{@"slug": @"game-mechanics", @"name": localize(@"ame369.asearch.cat.game_mechanics", @"游戏机制")},
            @{@"slug": @"mobs", @"name": localize(@"ame369.asearch.cat.mobs", @"生物")},
        ],
        @"modpack": @[
            @{@"slug": @"adventure", @"name": localize(@"ame369.asearch.cat.adventure", @"冒险")},
            @{@"slug": @"technology", @"name": localize(@"ame369.asearch.cat.technology", @"科技")},
            @{@"slug": @"magic", @"name": localize(@"ame369.asearch.cat.magic", @"魔法")},
            @{@"slug": @"multiplayer", @"name": localize(@"ame369.asearch.cat.multiplayer", @"多人")},
            @{@"slug": @"quests", @"name": localize(@"ame369.asearch.cat.quests", @"任务")},
            @{@"slug": @"hardcore", @"name": localize(@"ame369.asearch.cat.hardcore", @"硬核")},
            @{@"slug": @"vanilla+", @"name": localize(@"ame369.asearch.cat.vanilla_plus", @"原版增强")},
            @{@"slug": @"map-based", @"name": localize(@"ame369.asearch.cat.map_based", @"基于地图")},
            @{@"slug": @"horror", @"name": localize(@"ame369.asearch.cat.horror", @"恐怖")},
            @{@"slug": @"exploration", @"name": localize(@"ame369.asearch.cat.exploration", @"探索")},
            @{@"slug": @"extra-large", @"name": localize(@"ame369.asearch.cat.extra_large", @"超大型")},
            @{@"slug": @"lightweight", @"name": localize(@"ame369.asearch.cat.lightweight", @"轻量")},
        ],
        @"resourcepack": @[
            @{@"slug": @"16x", @"name": @"16x"}, @{@"slug": @"32x", @"name": @"32x"},
            @{@"slug": @"64x", @"name": @"64x"}, @{@"slug": @"128x", @"name": @"128x"},
            @{@"slug": @"256x", @"name": @"256x"}, @{@"slug": @"512x", @"name": @"512x"},
            @{@"slug": @"vanilla-like", @"name": localize(@"ame369.asearch.cat.vanilla_like", @"原版风")},
            @{@"slug": @"simplistic", @"name": localize(@"ame369.asearch.cat.simplistic", @"简约")},
            @{@"slug": @"realistic", @"name": localize(@"ame369.asearch.cat.realistic", @"写实")},
            @{@"slug": @"fantasy", @"name": localize(@"ame369.asearch.cat.fantasy", @"奇幻")},
            @{@"slug": @"animated", @"name": localize(@"ame369.asearch.cat.animated", @"动态")},
            @{@"slug": @"parchment", @"name": localize(@"ame369.asearch.cat.parchment", @"羊皮纸")},
        ],
        @"shader": @[
            @{@"slug": @"fantasy", @"name": localize(@"ame369.asearch.cat.fantasy", @"奇幻")},
            @{@"slug": @"realistic", @"name": localize(@"ame369.asearch.cat.realistic", @"写实")},
            @{@"slug": @"cartoon", @"name": localize(@"ame369.asearch.cat.cartoon", @"卡通")},
            @{@"slug": @"vanilla", @"name": localize(@"ame369.asearch.cat.vanilla_like", @"原版风")},
            @{@"slug": @"performance", @"name": localize(@"ame369.asearch.cat.performance", @"性能")},
            @{@"slug": @"potent", @"name": localize(@"ame369.asearch.cat.potent", @"强力")},
            @{@"slug": @"colored", @"name": localize(@"ame369.asearch.cat.colored", @"彩色")},
            @{@"slug": @"screenshot", @"name": localize(@"ame369.asearch.cat.screenshot", @"截图")},
            @{@"slug": @"semi-realistic", @"name": localize(@"ame369.asearch.cat.semi_realistic", @"半写实")},
        ],
        @"world": @[
            @{@"slug": @"adventure", @"name": localize(@"ame369.asearch.cat.adventure", @"冒险")},
            @{@"slug": @"survival", @"name": localize(@"ame369.asearch.cat.survival", @"生存")},
            @{@"slug": @"creation", @"name": localize(@"ame369.asearch.cat.creation", @"创造")},
            @{@"slug": @"parkour", @"name": localize(@"ame369.asearch.cat.parkour", @"跑酷")},
            @{@"slug": @"puzzle", @"name": localize(@"ame369.asearch.cat.puzzle", @"解谜")},
            @{@"slug": @"game-map", @"name": localize(@"ame369.asearch.cat.game_map", @"游戏地图")},
        ],
    };
    return tables[type] ?: @[];
}

- (NSString *)ame_categoryDisplayNameForSlug:(NSString *)slug {
    if (slug.length == 0) return @"";
    for (NSDictionary *entry in [self ame_categoryTableForType]) {
        if ([entry[@"slug"] isEqualToString:slug]) return entry[@"name"];
    }
    return slug;  // 未知 slug 兜底原样展示
}

- (void)ame_categoryFieldTapped {
    if (self.categorySheetContent) {
        [ZL2M3BottomSheet dismissWithContentView:self.categorySheetContent];
        return;
    }
    NSArray<NSDictionary *> *table = [self ame_categoryTableForType];
    if (table.count == 0) return;

    CGFloat contentWidth = 500.0;
    UIView *content = [[UIView alloc] init];
    content.backgroundColor = [ZL2Theme surfaceContainerLow];
    self.categorySheetContent = content;

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = localize(@"dl.asset.filter.category", nil);
    titleLabel.font = [ZL2Theme fontTitleMedium];
    titleLabel.textColor = [ZL2Theme onSurface];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:titleLabel];

    UIButton *clearButton = [UIButton buttonWithType:UIButtonTypeSystem];
    clearButton.titleLabel.font = [ZL2Theme fontLabelLarge];
    [clearButton setTitle:localize(@"dl.asset.version.any", nil) forState:UIControlStateNormal];
    clearButton.tintColor = [ZL2Theme primary];
    clearButton.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:clearButton];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.backgroundColor = [UIColor clearColor];
    scroll.showsVerticalScrollIndicator = YES;
    scroll.alwaysBounceVertical = YES;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:scroll];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 6;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];

    __weak typeof(self) weakSelf = self;
    __weak typeof(content) weakContent = content;
    NSString *selected = self.categoryFilter ?: @"";
    for (NSDictionary *entry in table) {
        NSString *slug = entry[@"slug"];
        UIButton *option = [UIButton buttonWithType:UIButtonTypeCustom];
        option.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        option.titleEdgeInsets = UIEdgeInsetsMake(0, 14, 0, 14);
        option.titleLabel.font = [ZL2Theme fontBodyLarge];
        [option setTitle:entry[@"name"] forState:UIControlStateNormal];
        [option setTitleColor:[ZL2Theme onSurface] forState:UIControlStateNormal];
        option.backgroundColor = [slug isEqualToString:selected]
            ? [ZL2Theme primaryContainer] : [ZL2Theme surfaceContainer];
        option.layer.cornerRadius = [ZL2Theme radiusS];
        option.layer.masksToBounds = YES;
        option.translatesAutoresizingMaskIntoConstraints = NO;
        [option.heightAnchor constraintEqualToConstant:44].active = YES;
        [option addTarget:self action:@selector(ame_categoryOptionTapped:)
         forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(option, @selector(ame_categoryOptionTapped:), slug, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [stack addArrangedSubview:option];
    }
    [stack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor].active = YES;
    [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:8].active = YES;
    [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-8].active = YES;

    [clearButton addTarget:self action:@selector(ame_categoryCleared) forControlEvents:UIControlEventTouchUpInside];

    [NSLayoutConstraint activateConstraints:@[
        [content.widthAnchor constraintEqualToConstant:contentWidth],
        // ★Task496-B：分类弹层旧硬顶 420pt → 自适应高度域（同版本弹层口径）。
        [content.heightAnchor constraintEqualToConstant:
            [self ame496b_sheetContentHeightCap:420.0 candidate:420.0]],
        [titleLabel.topAnchor constraintEqualToAnchor:content.topAnchor constant:18],
        [titleLabel.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:20],
        [clearButton.centerYAnchor constraintEqualToAnchor:titleLabel.centerYAnchor],
        [clearButton.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-20],
        [scroll.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:12],
        [scroll.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:16],
        [scroll.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-16],
        [scroll.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-12],
    ]];

    [ZL2M3BottomSheet presentWithContentView:content
                                  onDismiss:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.categorySheetContent = nil;
    }];
}

- (void)ame_categoryOptionTapped:(UIButton *)sender {
    NSString *slug = objc_getAssociatedObject(sender, @selector(ame_categoryOptionTapped:));
    UIView *content = self.categorySheetContent;
    if (content) [ZL2M3BottomSheet dismissWithContentView:content];
    self.categoryFilter = slug;
    [self ame_applyFilterPanelAppearance];
    [self ame_triggerSearchWithQuery:(self.searchQuery ?: @"")];
}

- (void)ame_categoryCleared {
    UIView *content = self.categorySheetContent;
    if (content) {
        [ZL2M3BottomSheet dismissWithContentView:content];
    }
    self.categoryFilter = nil;
    [self ame_applyFilterPanelAppearance];
    [self ame_triggerSearchWithQuery:(self.searchQuery ?: @"")];
}

#pragma mark - 加载器筛选（Task323：Prisma1 侧栏加载器组同语义 + 弹层选择器）

// 加载器值表（nil 值 = 不限；值域 = 两平台 API 消费端共同支持的四值：
// CurseForge modLoaderType fabric 4/forge 1/quilt 5/neoforge 6，
// Modrinth categories:<loader> facet）
- (NSArray<NSArray<NSString *> *> *)ame_loaderTable {
    return @[ @[@"", localize(@"ame193.misc.1", @"全部")],
              @[@"fabric", @"Fabric"],
              @[@"forge", @"Forge"],
              @[@"quilt", @"Quilt"],
              @[@"neoforge", @"NeoForge"] ];
}

- (NSString *)ame_loaderDisplayNameForValue:(NSString *)value {
    if (value.length == 0) return @"";
    for (NSArray<NSString *> *entry in [self ame_loaderTable]) {
        if ([entry[0] isEqualToString:value]) return entry[1];
    }
    return value;  // 未知值兜底原样展示
}

- (void)ame_loaderFieldTapped {
    if (self.loaderSheetContent) {
        [ZL2M3BottomSheet dismissWithContentView:self.loaderSheetContent];
        return;
    }
    CGFloat contentWidth = 420.0;
    UIView *content = [[UIView alloc] init];
    content.backgroundColor = [ZL2Theme surfaceContainerLow];
    self.loaderSheetContent = content;

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = localize(@"ame369.common.loader", @"加载器");
    titleLabel.font = [ZL2Theme fontTitleMedium];
    titleLabel.textColor = [ZL2Theme onSurface];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:titleLabel];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.backgroundColor = [UIColor clearColor];
    scroll.showsVerticalScrollIndicator = YES;
    scroll.alwaysBounceVertical = YES;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:scroll];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 6;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];

    __weak typeof(self) weakSelf = self;
    __weak typeof(content) weakContent = content;
    NSString *selected = self.loaderFilter ?: @"";
    for (NSArray<NSString *> *entry in [self ame_loaderTable]) {
        NSString *value = entry[0];
        UIButton *option = [UIButton buttonWithType:UIButtonTypeCustom];
        option.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        option.titleEdgeInsets = UIEdgeInsetsMake(0, 14, 0, 14);
        option.titleLabel.font = [ZL2Theme fontBodyLarge];
        [option setTitle:entry[1] forState:UIControlStateNormal];
        [option setTitleColor:[ZL2Theme onSurface] forState:UIControlStateNormal];
        option.backgroundColor = [value isEqualToString:selected]
            ? [ZL2Theme primaryContainer] : [ZL2Theme surfaceContainer];
        option.layer.cornerRadius = [ZL2Theme radiusS];
        option.layer.masksToBounds = YES;
        option.translatesAutoresizingMaskIntoConstraints = NO;
        [option.heightAnchor constraintEqualToConstant:44].active = YES;
        [option addTarget:self action:@selector(ame_loaderOptionTapped:)
         forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(option, @selector(ame_loaderOptionTapped:), value, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [stack addArrangedSubview:option];
    }
    [stack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor].active = YES;
    [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:8].active = YES;
    [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-8].active = YES;

    [NSLayoutConstraint activateConstraints:@[
        [content.widthAnchor constraintEqualToConstant:contentWidth],
        // ★Task496-B：加载器弹层旧固定 280pt → 自适应高度域（小屏下 280+40
        //   chrome 恰好压线 ~320pt，统一走同一高度域保底不超高）。
        [content.heightAnchor constraintEqualToConstant:
            [self ame496b_sheetContentHeightCap:280.0 candidate:280.0]],
        [titleLabel.topAnchor constraintEqualToAnchor:content.topAnchor constant:18],
        [titleLabel.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:20],
        [scroll.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:12],
        [scroll.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:16],
        [scroll.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-16],
        [scroll.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-12],
    ]];

    [ZL2M3BottomSheet presentWithContentView:content
                                  onDismiss:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.loaderSheetContent = nil;
        (void)weakContent;
    }];
}

- (void)ame_loaderOptionTapped:(UIButton *)sender {
    NSString *value = objc_getAssociatedObject(sender, @selector(ame_loaderOptionTapped:));
    UIView *content = self.loaderSheetContent;
    if (content) [ZL2M3BottomSheet dismissWithContentView:content];
    // 空串 = 不限（归一为 nil；弹层行语义与过滤器值域一致）
    self.loaderFilter = value.length > 0 ? value : nil;
    [self ame_applyFilterPanelAppearance];
    [self ame_triggerSearchWithQuery:(self.searchQuery ?: @"")];
}

#pragma mark - 导入整合包（ZL2 SearchModPackScreen 右栏同位按钮；旧页导入流 1:1）

- (void)ame_importTapped {
    // 旧页 openImportModpackView（DownloadViewController.m L4701-4705）同款：
    // push ModpackImportViewController，文件选择/解析/导入全链由该页承载
    ModpackImportViewController *importVC = [[ModpackImportViewController alloc] init];
    [self ame_pushViewController:importVC];
}

#pragma mark - UITableView DataSource / Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.results.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    ZL2AssetResultCell *cell = [tableView dequeueReusableCellWithIdentifier:@"ZL2AssetResultCell"
                                                             forIndexPath:indexPath];
    NSDictionary *item = (indexPath.row < (NSInteger)self.results.count) ? self.results[indexPath.row] : nil;
    if (item) {
        NSString *symbol = [self ame_guideSymbol];
        [cell ame_configureWithData:item
                    placeholderName:symbol
                     fallbackSymbol:[symbol stringByAppendingString:@".fill"]];
    }
    // 收藏心形（7.0-UI-14：搜索卡与收藏页共用 toggle，写入 ZL2FavoritesStore）
    // ★Task428（4.2/4.3）：来源值收敛 1/2（聚合档条目自带 apiSource，缺省
    //   兜底也归一到 Modrinth，防 3 档位值漏进收藏快照键）
    {
        NSString *pid = item[@"id"] ?: @"";
        NSInteger source = [item[@"apiSource"] isKindOfClass:NSNumber.class]
            ? [item[@"apiSource"] integerValue] : [self ame_apiSourceForType];
        if (source != 1 && source != 2) source = 1;
        BOOL fav = [[ZL2FavoritesStore sharedStore] isFavoritePlatform:source projectId:pid];
        [cell ame_setFavorite:fav];
    }
    __weak typeof(self) weakSelf = self;
    NSDictionary *favoriteEntry = [item copy];
    // ★Task428（4.2）：弱引用捕获本 cell——toggle 后即时回写心形选中态
    //   （对齐 ZL2SearchIdViewController ame_favoriteTapped 后刷新的语义；
    //   原实现要点后不回刷，心形停在旧态直到滚出复用）
    __weak ZL2AssetResultCell *ame428_weakCell = cell;
    // 7.0-UI-16：卡面独立下载钮退役（ZL2 真机卡无此件），点卡进版本页由
    // didSelectRow 承担；收藏心形保留（搜索卡与收藏页共用 toggle）
    cell.onFavorite = ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        NSDictionary *entry = favoriteEntry;
        if (![entry isKindOfClass:[NSDictionary class]]) return;
        NSMutableDictionary *snapshot = [entry mutableCopy];
        NSInteger source = [entry[@"apiSource"] isKindOfClass:NSNumber.class]
            ? [entry[@"apiSource"] integerValue] : [strongSelf ame_apiSourceForType];
        if (source != 1 && source != 2) source = 1;
        snapshot[@"platform"] = @(source);
        snapshot[@"projectId"] = entry[@"id"] ?: @"";
        BOOL ame428_fav = [[ZL2FavoritesStore sharedStore] toggleFavoriteWithProject:snapshot];
        [ame428_weakCell ame_setFavorite:ame428_fav];
    };
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self ame_openResultAtIndex:indexPath.row];
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    // 图标预取（旧页 prefetchIconsForTableView 同款：后续 5 个 cell 图标进缓存；
    // 7.0-UI-16 起分页走页码控制器，滚动续载判定移除，预取保留）
    for (NSInteger row = indexPath.row + 1; row <= indexPath.row + 5; row++) {
        if (row >= (NSInteger)self.results.count) break;
        NSDictionary *item = self.results[row];
        NSString *iconUrl = item[@"imageUrl"];
        if (![iconUrl isKindOfClass:[NSString class]] || iconUrl.length == 0) iconUrl = item[@"icon_url"];
        if ([iconUrl isKindOfClass:[NSString class]] && iconUrl.length > 0) {
            [IconLoader prefetchIconWithURL:iconUrl targetSize:CGSizeMake(72, 72)];
        }
    }
}

// ★Task436：收藏模式条目路由类型（快照 projectType → ZL2AssetSearchType；
// 搜索模式恒 self.assetType）。initWithFavorites 的「按项内 projectType 分流」
// 注记在旧实码缺席（收藏条目恒按占位 Mod 路由）——随版本页改道一并补齐。
- (ZL2AssetSearchType)ame436_routingTypeForItem:(NSDictionary *)dict {
    if (!self.favoritesMode) return self.assetType;
    NSString *projectType = [dict[@"projectType"] isKindOfClass:[NSString class]] ? dict[@"projectType"] : @"";
    if ([projectType isEqualToString:@"modpack"]) return ZL2AssetSearchTypeModpack;
    if ([projectType isEqualToString:@"resourcepack"]) return ZL2AssetSearchTypeResourcePack;
    if ([projectType isEqualToString:@"world"]) return ZL2AssetSearchTypeWorld;
    if ([projectType isEqualToString:@"shader"]) return ZL2AssetSearchTypeShader;
    if ([projectType isEqualToString:@"datapack"]) return ZL2AssetSearchTypeDataPack;
    return ZL2AssetSearchTypeMod;
}

#pragma mark - 结果卡点击 → 版本页（1:1 复刻旧页各类型配置；★Task436 页型改道）

- (void)ame_openResultAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.results.count) return;
    NSDictionary *dict = self.results[index];

    // 项内 apiSource 优先（收藏模式按快照平台分流；搜索模式两平台同源）
    // ★Task428（4.3）：聚合档混排条目自带 apiSource（1/2）；缺省兜底也收敛
    //   1/2（防 3=聚合档位值漏进版本页 apiSource）
    NSInteger itemSource = [dict[@"apiSource"] isKindOfClass:NSNumber.class]
        ? [dict[@"apiSource"] integerValue] : [self ame_apiSourceForType];
    if (itemSource != 1 && itemSource != 2) itemSource = 1;

    // ★Task436：路由类型派生（收藏模式按条目 projectType 分流，见上方 helper）
    ZL2AssetSearchType ame436_route = [self ame436_routingTypeForItem:dict];
    switch (ame436_route) {
        case ZL2AssetSearchTypeMod: {
            // 旧页 downloadModAtIndexPath:（L5274-5292）1:1 → ★Task436 版本页改道
            ModItem *modItem = [[ModItem alloc] initWithOnlineData:dict];
            ZL2VersionListPage *versionVC =
                [[ZL2VersionListPage alloc] initWithDomain:ZL2VersionListDomainMod];
            versionVC.projectID = modItem.onlineID;
            versionVC.apiSource = itemSource;
            versionVC.preferredGameVersion = [self ame_profileMinecraftVersion];
            versionVC.preferredLoader = [self ame_profileLoader];
            versionVC.pageTitle = modItem.displayName;
            versionVC.modItem = modItem;
            versionVC.snapshotProjectType = @"mod";
            versionVC.delegate = self;
            [self ame_pushViewController:versionVC];
            break;
        }
        case ZL2AssetSearchTypeModpack: {
            // 旧页 installModpackAtIndexPath:（L4712-4735）1:1：模组域版本页复用，
            // pendingDownloadType="modpack" + pendingModpackDict 分流安装流
            // → ★Task436 版本页改道（页仍 Mod 域承载，分流语义不变）
            ModItem *modItem = [[ModItem alloc] initWithOnlineData:dict];
            ZL2VersionListPage *versionVC =
                [[ZL2VersionListPage alloc] initWithDomain:ZL2VersionListDomainMod];
            versionVC.projectID = modItem.onlineID;
            versionVC.apiSource = itemSource;
            versionVC.preferredGameVersion = [self ame_profileMinecraftVersion];
            versionVC.preferredLoader = [self ame_profileLoader];
            versionVC.pageTitle = modItem.displayName;
            versionVC.modItem = modItem;
            versionVC.snapshotProjectType = @"modpack";
            versionVC.delegate = self;
            self.pendingDownloadType = @"modpack";
            self.pendingModpackDict = dict;
            [self ame_pushViewController:versionVC];
            break;
        }
        case ZL2AssetSearchTypeResourcePack: {
            // 旧页 downloadResourcepackAtIndexPath:（L5324-5353）1:1 → ★Task436 版本页改道
            ResourcePackItem *item = [[ResourcePackItem alloc] initWithOnlineData:dict];
            self.pendingDownloadType = @"resourcepack";
            self.pendingResourcePackItem = item;
            ZL2VersionListPage *versionVC =
                [[ZL2VersionListPage alloc] initWithDomain:ZL2VersionListDomainAsset];
            versionVC.projectID = item.onlineID;
            versionVC.apiSource = itemSource;
            versionVC.pageTitle = item.displayName;
            versionVC.snapshotProjectType = @"resourcepack";
            versionVC.delegate = self;
            versionVC.preferredGameVersion = [self ame_profileMinecraftVersion];
            versionVC.headerTitle = item.displayName;
            versionVC.headerIconURL = item.iconURL;
            versionVC.headerAuthor = item.author;
            versionVC.headerDownloads = item.downloads;
            versionVC.headerLikes = item.likes;
            versionVC.headerDescription = item.resourcePackDescription;
            versionVC.headerCategories = item.categories;
            versionVC.headerLastUpdated = item.lastUpdated;
            [self ame_pushViewController:versionVC];
            break;
        }
        case ZL2AssetSearchTypeWorld: {
            // 旧页 downloadWorldAtIndexPath:（L5396-5425）1:1 形态；
            // ★Task432：存档轨双源放开，版本页 apiSource 随条目/当前源分流
            //   （聚合档混排条目自带 apiSource，与模组/资源包轨同口径），
            //   不再显式钉 CurseForge。→ ★Task436 版本页改道
            WorldItem *item = [[WorldItem alloc] initWithOnlineData:dict];
            self.pendingDownloadType = @"world";
            self.pendingWorldItem = item;
            ZL2VersionListPage *versionVC =
                [[ZL2VersionListPage alloc] initWithDomain:ZL2VersionListDomainAsset];
            versionVC.projectID = item.onlineID;
            versionVC.apiSource = itemSource;
            versionVC.pageTitle = item.displayName;
            versionVC.snapshotProjectType = @"world";
            versionVC.delegate = self;
            versionVC.preferredGameVersion = [self ame_profileMinecraftVersion];
            versionVC.headerTitle = item.displayName;
            versionVC.headerIconURL = item.iconURL;
            versionVC.headerAuthor = item.author;
            versionVC.headerDownloads = item.downloads;
            versionVC.headerLikes = item.likes;
            versionVC.headerDescription = item.worldDescription;
            versionVC.headerCategories = item.categories;
            versionVC.headerLastUpdated = item.lastUpdated;
            [self ame_pushViewController:versionVC];
            break;
        }
        case ZL2AssetSearchTypeShader: {
            // 旧页 downloadShaderAtIndexPath:（L5299-5317）1:1 → ★Task436 版本页改道
            ShaderItem *shaderItem = [[ShaderItem alloc] initWithOnlineData:dict];
            ZL2VersionListPage *versionVC =
                [[ZL2VersionListPage alloc] initWithDomain:ZL2VersionListDomainShader];
            versionVC.projectID = shaderItem.onlineID;
            versionVC.apiSource = itemSource;
            versionVC.preferredGameVersion = [self ame_profileMinecraftVersion];
            versionVC.preferredLoader = [self ame_profileLoader];
            versionVC.pageTitle = shaderItem.displayName;
            versionVC.shaderItem = shaderItem;
            versionVC.snapshotProjectType = @"shader";
            versionVC.delegate = self;
            [self ame_pushViewController:versionVC];
            break;
        }
        case ZL2AssetSearchTypeDataPack: {
            // ★ Task323：数据包（AssetVersionTypeDataPack 详情页既有，旧页
            //   startDownloadForDataPackItem 同链；CurseForge/Modrinth 双源）
            //   → ★Task436 版本页改道
            DataPackItem *item = [[DataPackItem alloc] initWithOnlineData:dict];
            self.pendingDownloadType = @"datapack";
            self.pendingDataPackItem = item;
            ZL2VersionListPage *versionVC =
                [[ZL2VersionListPage alloc] initWithDomain:ZL2VersionListDomainAsset];
            versionVC.projectID = item.onlineID;
            versionVC.apiSource = itemSource;
            versionVC.pageTitle = item.displayName;
            versionVC.snapshotProjectType = @"datapack";
            versionVC.delegate = self;
            versionVC.preferredGameVersion = [self ame_profileMinecraftVersion];
            versionVC.headerTitle = item.displayName;
            versionVC.headerIconURL = item.iconURL;
            versionVC.headerAuthor = item.author;
            versionVC.headerDownloads = item.downloads;
            versionVC.headerLikes = item.likes;
            versionVC.headerDescription = item.dataPackDescription;
            versionVC.headerCategories = item.categories;
            versionVC.headerLastUpdated = item.lastUpdated;
            [self ame_pushViewController:versionVC];
            break;
        }
    }
}

// 宿主 nav push；无 nav 宿主（预览 harness 直嵌）时 present 包 nav 兜底（任务规格）
- (void)ame_pushViewController:(UIViewController *)viewController {
    if (self.navigationController) {
        [self.navigationController pushViewController:viewController animated:YES];
        return;
    }
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:viewController];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:nav animated:YES completion:nil];
}

// 选完版本 pop 回本页（旧页 L5452/L5475 等同款；无 nav 时消息落空安全）
- (void)ame_popVersionPage {
    [self.navigationController popViewControllerAnimated:YES];
}

#pragma mark - 版本页 delegate 回调（★Task436：新页 + 三旧页兼容面同链路）

// ★Task436 新版本页回调：按页域分流（模组/整合包 pendingDownloadType 分流；
// 光影 ShaderItem 直填；资产域 pending* 分流）——与三条旧回调方法体 1:1
// 共链（收编 ame436_* helper，零重复分流）
- (void)zl2VersionListPage:(ZL2VersionListPage *)page didSelectVersion:(ModVersion *)version {
    switch (page.domainType) {
        case ZL2VersionListDomainMod:
            [self ame436_handleModDomainVersion:version modItem:page.modItem];
            break;
        case ZL2VersionListDomainShader:
            [self ame436_handleShaderDomainVersion:version shaderItem:page.shaderItem];
            break;
        case ZL2VersionListDomainAsset:
            [self ame436_handleAssetDomainVersion:version];
            break;
    }
}

// ★Task436：模组域选版分流（原 modVersionViewController:didSelectVersion:
// 方法体收编；modItem 出参化——新页读 page.modItem，旧页读 viewController.modItem）
// 旧页 modVersionViewController:didSelectVersion:（L5439-5560）等价移植
- (void)ame436_handleModDomainVersion:(ModVersion *)version modItem:(ModItem *)modItem {
    NSDictionary *primaryFile = version.primaryFile;
    if (!primaryFile || ![primaryFile[@"url"] isKindOfClass:[NSString class]]) {
        [self ame_showError:localize(@"i18n_str_265", nil)];
        return;
    }

    // 整合包走独立安装流程（下载+解析+原版预装+导入），与普通 Mod 下载不同
    if ([self.pendingDownloadType isEqualToString:@"modpack"]) {
        NSDictionary *modpack = self.pendingModpackDict;
        self.pendingDownloadType = nil;
        self.pendingModpackDict = nil;
        // 子页面已 push 到导航栈，选完版本后 pop 回搜索列表
        [self ame_popVersionPage];
        [self ame_startModpackInstallation:version modpack:modpack];
        return;
    }

    ModItem *itemToDownload = modItem;
    itemToDownload.selectedVersionDownloadURL = primaryFile[@"url"];
    itemToDownload.fileName = primaryFile[@"filename"] ?: [NSString stringWithFormat:@"%@.jar", itemToDownload.displayName];
    itemToDownload.fileSHA1 = ZL2AssetSha1FromPrimaryFile(primaryFile);

    self.pendingDownloadType = nil;

    // 子页面已 push 到导航栈，选完版本后 pop 回搜索列表
    [self ame_popVersionPage];

    // ★ Task227（旧页 L5469-5560 1:1）：下载前依赖解析 + 双源 + PCL2CE 确认单。
    //   ① ModDependencyResolver 递归解析必需/可选前置（双源归一）；
    //   ② 有必需前置 → 确认单【一起安装前置 / 仅安装本体】；
    //   ③ 选"一起安装" → 串行下载前置到同一 mods 目录，全部结束后再下主模组。
    __weak typeof(self) weakSelf = self;
    NSString *profileName = self.lockedProfileName ?: @"default";
    [[ModDependencyResolver sharedResolver] resolveDependenciesFromVersionDetail:version.rawDictionary
                                                                       apiSource:version.apiSource
                                                            installedProjectIds:nil
                                                                          loader:[self ame_profileLoader]
                                                                     gameVersion:[self ame_profileMinecraftVersion]
                                                                      completion:^(ModDependencyPlan *plan, NSError *ame227_err) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        NSArray<ModDependencyItem *> *ame227_deps = plan.required ?: @[];
        NSLog(@"[ZL2AssetSearch] Task227 dep-resolve: %@ -> %lu required / %lu optional / %lu truncated (err=%@)",
              itemToDownload.displayName,
              (unsigned long)ame227_deps.count, (unsigned long)plan.optional.count,
              (unsigned long)plan.truncated.count, ame227_err.localizedDescription ?: @"none");
        if (ame227_deps.count == 0) {
            [strongSelf ame_startDownloadForModItem:itemToDownload];
            return;
        }
        // ③.5 依赖名 enrichment（双源各自的项目名接口；失败回退 projectId；
        // 旧页 1.8s dispatch_after 兜底为空操作，此处不复制）
        dispatch_group_t ame227_titleGroup = dispatch_group_create();
        for (ModDependencyItem *ame227_dep in ame227_deps) {
            dispatch_group_enter(ame227_titleGroup);
            void (^ame227_storeTitle)(NSString *) = ^(NSString *ame227_title) {
                ame227_dep.displayName = ame227_title ?: ame227_dep.projectId;
                dispatch_group_leave(ame227_titleGroup);
            };
            if (ame227_dep.apiSource == 1) {
                [[ModrinthAPI sharedInstance] ame227_fetchProjectTitle:ame227_dep.projectId
                                                            completion:^(NSString * _Nullable title, NSError * _Nullable err) {
                    ame227_storeTitle(title);
                }];
            } else {
                [[CurseForgeAPI sharedInstance] ame227_fetchModTitle:ame227_dep.projectId
                                                          completion:^(NSString * _Nullable title, NSError * _Nullable err) {
                    ame227_storeTitle(title);
                }];
            }
        }
        dispatch_group_notify(ame227_titleGroup, dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf2 = weakSelf;
            if (!strongSelf2) return;
            NSMutableString *ame227_list = [NSMutableString string];
            for (ModDependencyItem *ame227_dep in ame227_deps) {
                [ame227_list appendFormat:@"\u2022 %@\n", ame227_dep.displayName ?: ame227_dep.projectId];
            }
            if (plan.optional.count > 0) {
                [ame227_list appendString:localize(@"ame227.deps.optional_note", nil)];
            }
            UIAlertController *ame227_sheet = [UIAlertController
                alertControllerWithTitle:localize(@"ame227.deps.title", nil)
                                 message:[NSString stringWithFormat:localize(@"ame227.deps.message", nil),
                                            itemToDownload.displayName, ame227_list]
                          preferredStyle:UIAlertControllerStyleAlert];
            [ame227_sheet addAction:[UIAlertAction
                actionWithTitle:localize(@"ame227.deps.only_mod", nil)
                          style:UIAlertActionStyleCancel
                        handler:^(UIAlertAction * _Nonnull action) {
                [strongSelf2 ame_startDownloadForModItem:itemToDownload];
            }]];
            [ame227_sheet addAction:[UIAlertAction
                actionWithTitle:localize(@"ame227.deps.install_all", nil)
                          style:UIAlertActionStyleDefault
                        handler:^(UIAlertAction * _Nonnull action) {
                [strongSelf2 ame227_installDependencies:ame227_deps
                                              toProfile:profileName
                                             completion:^{
                    [strongSelf2 ame_startDownloadForModItem:itemToDownload];
                }];
            }]];
            if (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad) {
                ame227_sheet.popoverPresentationController.sourceView = strongSelf2.view;
                ame227_sheet.popoverPresentationController.sourceRect =
                    CGRectMake(strongSelf2.view.bounds.size.width / 2.0,
                               strongSelf2.view.bounds.size.height / 2.0, 1.0, 1.0);
            }
            [strongSelf2 presentViewController:ame227_sheet animated:YES completion:nil];
        });
    }];
}

// ★Task440：旧页兼容面 modVersionViewController:didSelectVersion: 摘除
// （ModVersionViewController 整链退役，方法体收编上行 ame436_handleModDomainVersion
// 活链不变；协议采纳面同步收缩为 ZL2VersionListPageDelegate）

// 旧页 startDownloadForModItem:（L5606-5631）等价移植：
// 进度由 Service 内部注册的下载任务 + 统一进度页驱动，调用方只做收尾提示
- (void)ame_startDownloadForModItem:(ModItem *)item {
    NSString *profileName = self.lockedProfileName ?: @"default";
    __weak typeof(self) weakSelf = self;
    [[ModService sharedService] downloadMod:item
                                  toProfile:profileName
                               expectedSHA1:item.fileSHA1
                                   progress:nil
                                 completion:^(NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (error) {
                [strongSelf ame_showError:error.localizedDescription];
                return;
            }
            [strongSelf ame_showSuccess:[NSString stringWithFormat:localize(@"i18n_str_266", nil), item.displayName]];
        });
    }];
}

// 旧页 ame227_installDependencies:toProfile:completion:（L5637-5740）1:1 移植：
// 前置串行安装（单失败不中断，最后汇总）；挑选链从严到宽（Task230 口径）：
// ① 版本+加载器双匹配 ② 仅加载器 ③ 仅版本（标记 loaderMismatch）④ 全失配跳过
- (void)ame227_installDependencies:(NSArray<ModDependencyItem *> *)deps
                         toProfile:(NSString *)profileName
                        completion:(void (^)(void))completion {
    if (deps.count == 0) {
        if (completion) completion();
        return;
    }
    NSMutableArray<ModDependencyItem *> *remaining = [deps mutableCopy];
    NSMutableArray<NSString *> *failures = [NSMutableArray new];

    __block void (^nextStep)(void) = nil;
    __weak typeof(self) weakSelf = self;
    nextStep = ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (remaining.count == 0) {
            if (failures.count > 0) {
                NSLog(@"[ZL2AssetSearch] Task227 %lu dependency(ies) failed: %@",
                      (unsigned long)failures.count, [failures componentsJoinedByString:@", "]);
            } else {
                NSLog(@"[ZL2AssetSearch] Task227 all %lu required dependencies installed", (unsigned long)deps.count);
            }
            if (completion) completion();
            return;
        }
        ModDependencyItem *dep = remaining.firstObject;
        [remaining removeObjectAtIndex:0];

        void (^pickAndDownload)(NSArray<ModVersion *> *, NSError *) = ^(NSArray<ModVersion *> *versions, NSError *error) {
            __strong typeof(weakSelf) strongSelfPick = weakSelf;
            if (!strongSelfPick) return;
            ModVersion *picked = nil;
            NSString *ame227_gv = [strongSelfPick ame_profileMinecraftVersion];
            NSString *ame230_loader = [strongSelfPick ame_profileLoader];
            BOOL (^ame230_loaderOK)(ModVersion *) = ^BOOL(ModVersion *v) {
                if (ame230_loader.length == 0 || v.loaders.count == 0) return YES;
                NSString *ame230_lower = ame230_loader.lowercaseString;
                for (NSString *l in v.loaders) {
                    if ([[l lowercaseString] containsString:ame230_lower] ||
                        [ame230_lower containsString:[l lowercaseString]]) return YES;
                }
                return NO;
            };
            ModVersion *ame230_loaderOnly = nil;
            ModVersion *ame230_gvOnly = nil;
            for (ModVersion *v in versions) {
                BOOL ame230_gvOK = (ame227_gv.length == 0) || [v.gameVersions containsObject:ame227_gv];
                BOOL ame230_ldOK = ame230_loaderOK(v);
                if (ame230_gvOK && ame230_ldOK) { picked = v; break; }
                if (ame230_ldOK && ame230_loaderOnly == nil) ame230_loaderOnly = v;
                if (ame230_gvOK && ame230_gvOnly == nil) ame230_gvOnly = v;
            }
            BOOL ame230_loaderMismatch = NO;
            if (picked == nil) picked = ame230_loaderOnly;   // ② 仅加载器匹配
            if (picked == nil) { picked = ame230_gvOnly; ame230_loaderMismatch = (picked != nil); }  // ③ 仅版本匹配
            if (picked == nil && versions.count > 0) {       // ④ 全失配：跳过，不装错加载器
                NSLog(@"[ZL2AssetSearch] Task230 dep skipped (no version matches loader=%@ gv=%@): %@",
                      ame230_loader, ame227_gv, dep.projectId);
                [failures addObject:[NSString stringWithFormat:@"%@ (loader mismatch)", dep.projectId ?: @"?"]];
                nextStep();
                return;
            }
            if (ame230_loaderMismatch) {
                NSLog(@"[ZL2AssetSearch] Task230 dep loader-mismatch fallback (loader=%@ has no matching build; installing gv-matched %@)",
                      ame230_loader, picked.name);
            }
            NSDictionary *pf = picked.primaryFile;
            if (error || ![pf[@"url"] isKindOfClass:[NSString class]]) {
                [failures addObject:dep.projectId ?: @"?"];
                nextStep();
                return;
            }
            ModItem *depItem = [[ModItem alloc] init];
            depItem.displayName = picked.name ?: dep.projectId;
            depItem.fileName = pf[@"filename"] ?: [NSString stringWithFormat:@"%@.jar", dep.projectId];
            depItem.selectedVersionDownloadURL = pf[@"url"];
            depItem.fileSHA1 = ZL2AssetSha1FromPrimaryFile(pf);
            [[ModService sharedService] downloadMod:depItem
                                          toProfile:profileName
                                       expectedSHA1:depItem.fileSHA1
                                           progress:nil
                                         completion:^(NSError * _Nullable dlError) {
                if (dlError) [failures addObject:dep.projectId ?: @"?"];
                nextStep();
            }];
        };

        if (dep.apiSource == 1) {
            [[ModrinthAPI sharedInstance] getVersionsForModWithID:dep.projectId completion:pickAndDownload];
        } else {
            [[CurseForgeAPI sharedInstance] getVersionsForModWithID:dep.projectId completion:pickAndDownload];
        }
    };
    nextStep();
}

#pragma mark - 光影域选版分流（★Task436；原旧页 delegate 名随 Task440 退役摘除）

// ★Task436：光影域选版分流（原 shaderVersionViewController:didSelectVersion:
// 方法体收编；ModVersion 形参统一承载——ShaderVersion 同字段面动态派发兼容）
// 旧页 shaderVersionViewController:didSelectVersion:（L5816-5833）等价移植
- (void)ame436_handleShaderDomainVersion:(ModVersion *)version shaderItem:(ShaderItem *)shaderItem {
    ShaderItem *itemToDownload = shaderItem;

    NSDictionary *primaryFile = version.primaryFile;
    if (!primaryFile || ![primaryFile[@"url"] isKindOfClass:[NSString class]]) {
        [self ame_showError:localize(@"i18n_str_265", nil)];
        return;
    }

    itemToDownload.selectedVersionDownloadURL = primaryFile[@"url"];
    itemToDownload.fileName = primaryFile[@"filename"] ?: [NSString stringWithFormat:@"%@.zip", itemToDownload.displayName];
    itemToDownload.fileSHA1 = ZL2AssetSha1FromPrimaryFile(primaryFile);

    // 子页面已 push 到导航栈，选完版本后 pop 回搜索列表
    [self ame_popVersionPage];
    [self ame_startDownloadForShaderItem:itemToDownload];
}

// ★Task440：旧页兼容面 shaderVersionViewController:didSelectVersion: 摘除
// （ShaderVersionViewController 整链退役；ame436_handleShaderDomainVersion
// 活链由 ZL2VersionListPage Shader 域 delegate 继续消费）

// 旧页 startDownloadForShaderItem:（L5837-5857）等价移植
- (void)ame_startDownloadForShaderItem:(ShaderItem *)item {
    NSString *profileName = self.lockedProfileName ?: @"default";
    __weak typeof(self) weakSelf = self;
    [[ShaderService sharedService] downloadShader:item
                                        toProfile:profileName
                                     expectedSHA1:item.fileSHA1
                                         progress:nil
                                       completion:^(NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (error) {
                [strongSelf ame_showError:error.localizedDescription];
            } else {
                [strongSelf ame_showSuccess:[NSString stringWithFormat:localize(@"i18n_str_266", nil), item.displayName]];
            }
        });
    }];
}

#pragma mark - AssetVersionViewControllerDelegate（资源包 / 存档分流）/ ★Task436

// ★Task436：资产域选版分流（原 assetVersionViewController:didSelectVersion:
// 方法体收编；分流完全走 self.pending*——新页/旧页同链）
// 旧页 assetVersionViewController:didSelectVersion:（L5564-5602）等价移植
- (void)ame436_handleAssetDomainVersion:(ModVersion *)version {
    NSDictionary *primaryFile = version.primaryFile;
    if (!primaryFile || ![primaryFile[@"url"] isKindOfClass:[NSString class]]) {
        [self ame_showError:localize(@"i18n_str_265", nil)];
        return;
    }

    NSString *downloadType = self.pendingDownloadType;
    self.pendingDownloadType = nil;

    // 子页面已 push 到导航栈，选完版本后 pop 回搜索列表
    [self ame_popVersionPage];

    if ([downloadType isEqualToString:@"resourcepack"]) {
        ResourcePackItem *item = self.pendingResourcePackItem;
        self.pendingResourcePackItem = nil;
        if (!item) return;
        item.selectedVersionDownloadURL = primaryFile[@"url"];
        item.fileName = primaryFile[@"filename"] ?: [NSString stringWithFormat:@"%@.zip", item.displayName];
        item.fileSHA1 = ZL2AssetSha1FromPrimaryFile(primaryFile);
        [self ame_startDownloadForResourcePackItem:item];
    } else if ([downloadType isEqualToString:@"world"]) {
        WorldItem *item = self.pendingWorldItem;
        self.pendingWorldItem = nil;
        if (!item) return;
        item.selectedVersionDownloadURL = primaryFile[@"url"];
        [self ame_startDownloadForWorldItem:item];
    } else if ([downloadType isEqualToString:@"datapack"]) {
        // ★ Task323：数据包回填（旧页 assetVersionViewController 分支等价；
        //   SHA 提取与资源包同源 ZL2AssetSha1FromPrimaryFile）
        DataPackItem *item = self.pendingDataPackItem;
        self.pendingDataPackItem = nil;
        if (!item) return;
        item.selectedVersionDownloadURL = primaryFile[@"url"];
        item.fileName = primaryFile[@"filename"] ?: [NSString stringWithFormat:@"%@.zip", item.displayName];
        item.fileSHA1 = ZL2AssetSha1FromPrimaryFile(primaryFile);
        [self ame_startDownloadForDataPackItem:item];
    }
}

// ★Task440：旧页兼容面 assetVersionViewController:didSelectVersion: 摘除
// （AssetVersionViewController 整链退役；ame436_handleAssetDomainVersion 活链
// 由 ZL2VersionListPage Asset 域 delegate 继续消费）

// Task323：旧页 startDownloadForDataPackItem:（L6391-6414）等价移植；
// 进度由 Service 内部注册的下载任务驱动统一进度页，本页只报结果。
- (void)ame_startDownloadForDataPackItem:(DataPackItem *)item {
    NSString *profileName = self.lockedProfileName ?: @"default";
    __weak typeof(self) weakSelf = self;
    [[DataPackService sharedService] downloadDataPack:item
                                            toProfile:profileName
                                            worldName:nil
                                         expectedSHA1:item.fileSHA1
                                             progress:nil
                                           completion:^(BOOL success, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (success && !error) {
                [strongSelf ame_showSuccess:[NSString stringWithFormat:localize(@"i18n_str_269", nil), item.displayName]];
            } else {
                [strongSelf ame_showError:error.localizedDescription ?: localize(@"i18n_str_270", nil)];
            }
        });
    }];
}

// 旧页 startDownloadForResourcePackItem:（L5742-5762）等价移植
- (void)ame_startDownloadForResourcePackItem:(ResourcePackItem *)item {
    NSString *profileName = self.lockedProfileName ?: @"default";
    __weak typeof(self) weakSelf = self;
    [[ResourcePackService sharedService] downloadResourcePack:item
                                                    toProfile:profileName
                                                 expectedSHA1:item.fileSHA1
                                                     progress:nil
                                                   completion:^(BOOL success, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (success && !error) {
                [strongSelf ame_showSuccess:[NSString stringWithFormat:localize(@"i18n_str_267", nil), item.displayName]];
            } else {
                [strongSelf ame_showError:error.localizedDescription ?: localize(@"i18n_str_268", nil)];
            }
        });
    }];
}

// 旧页 startDownloadForWorldItem:（L5793-5812）等价移植
- (void)ame_startDownloadForWorldItem:(WorldItem *)item {
    NSString *profileName = self.lockedProfileName ?: @"default";
    __weak typeof(self) weakSelf = self;
    [[WorldService sharedService] downloadWorld:item
                                      toProfile:profileName
                                       progress:nil
                                     completion:^(BOOL success, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (success && !error) {
                [strongSelf ame_showSuccess:[NSString stringWithFormat:localize(@"i18n_str_271", nil), item.displayName]];
            } else {
                [strongSelf ame_showError:error.localizedDescription ?: localize(@"i18n_str_272", nil)];
            }
        });
    }];
}

#pragma mark - 整合包安装流（旧页 startModpackInstallation:modpack: L4737-4946 1:1）

// zip 下载（3 次重试 / 1.5s 退避）→ 6 阶段任务注册（autoPresentDetail 自动弹
// 统一进度页）→ 解析 → 原版预装 → 导入。阶段映射：0=解析整合包(含 zip 下载)
// 1=解压文件(parse 内部完成) 2=下载依赖文件 3=安装加载器 4=下载游戏文件(原版预装) 5=完成配置
- (void)ame_startModpackInstallation:(ModVersion *)version modpack:(NSDictionary *)modpack {
    NSString *downloadURL = version.primaryFile[@"url"];
    if (!downloadURL) {
        [self ame_showError:localize(@"i18n_str_254", nil)];
        return;
    }

    NSURL *url = [NSURL URLWithString:downloadURL];
    // Task218：来源标签收敛到 PLMirrorCenter（整合包下载任务）
    NSString *downloadSource = [PLMirrorCenter legacySourceTokenForType:PLMirrorResourceTypeAssetDownload];
    __block DownloadTaskItem *taskItem = nil;

    // 关键修复（参照 FCL/ZL2 整合包下载容错）：单次下载无重试会因网络偶发
    // 抖动/镜像 5xx 整体失败——最多 3 次重试（旧页同款）。
    __block NSInteger downloadAttempt = 0;
    __block NSURL *downloadLocation = nil;
    __block NSError *downloadError = nil;
    __weak typeof(self) weakSelf = self;

    // Task231：递归（失败重试）block 必须 __block——非 __block 自引用捕获
    // 赋值前的 nil（ARC 零初始化），重试分支 nil->invoke EXC_BAD_ACCESS（旧页同款判例）
    __block void (^attemptDownload)(void) = ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        downloadAttempt++;
        NSLog(@"[ModpackDownload] Modpack download attempt %ld: %@", (long)downloadAttempt, downloadURL);
        NSURLSessionDownloadTask *task = [[NSURLSession sharedSession] downloadTaskWithURL:url completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) strongSelf2 = weakSelf;
                if (!strongSelf2) return;
                if (error || !location) {
                    downloadError = error ?: [NSError errorWithDomain:@"DownloadError" code:1 userInfo:@{NSLocalizedDescriptionKey: @"Download returned empty data"}];
                    NSLog(@"[ModpackDownload] Attempt %ld failed: %@", (long)downloadAttempt, downloadError.localizedDescription);
                    if (downloadAttempt < 3) {
                        // 间隔 1.5s 后重试，避免连续请求触发限流
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                                       dispatch_get_main_queue(), ^{
                            attemptDownload();
                        });
                    } else {
                        [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                                 stageAtIndex:0
                                                                     status:PLTaskStageStatusFailed];
                        [[DownloadTaskManager sharedManager] setTaskWithId:taskItem.taskId completedWithError:downloadError];
                        [strongSelf2 ame_showError:[NSString stringWithFormat:@"Modpack download failed (retried %ld times): %@",
                                                    (long)downloadAttempt, downloadError.localizedDescription ?: @"Unknown error"]];
                    }
                    return;
                }
                downloadLocation = location;
                downloadError = nil;

                // 移动到临时文件
                NSString *tempPath = [NSTemporaryDirectory() stringByAppendingPathComponent:
                                      [NSString stringWithFormat:@"%@_%@.mrpack", modpack[@"id"] ?: @"modpack", [[NSUUID UUID] UUIDString]]];
                [[NSFileManager defaultManager] removeItemAtPath:tempPath error:nil];
                NSError *moveError = nil;
                [[NSFileManager defaultManager] moveItemAtPath:downloadLocation.path toPath:tempPath error:&moveError];
                if (moveError) {
                    if (downloadAttempt < 3) {
                        NSLog(@"[ModpackDownload] File move failed, retrying: %@", moveError.localizedDescription);
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                                       dispatch_get_main_queue(), ^{
                            attemptDownload();
                        });
                        return;
                    }
                    [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                             stageAtIndex:0
                                                                 status:PLTaskStageStatusFailed];
                    [[DownloadTaskManager sharedManager] setTaskWithId:taskItem.taskId completedWithError:moveError];
                    [strongSelf2 ame_showError:moveError.localizedDescription];
                    return;
                }

                // zip 下载完成 → 进入解析阶段（任务整体保持 Downloading，导入完成才标记 Completed）
                [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                         stageAtIndex:0
                                                             progress:-1
                                                              message:localize(@"i18n_str_255", nil)];
                ModpackImportService *importService = [[ModpackImportService alloc] init];
                dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                    NSError *parseError = nil;
                    // ★Task434 C3：构造性畸形 mrpack（dependencies 为字符串、minecraft 为数字等）
                    //   会让解析抛 NSException 直接硬崩；只网住解析这一段调用，异常转 parseError
                    //   交由下方既有 !modpackInfo 失败分支（标 Failed + completedWithError +
                    //   ame_showError）收尾（家法对齐 ModpackImportViewController.m:401-419）
                    NSDictionary *modpackInfo = nil;
                    @try {
                        modpackInfo = [importService parseModpackAtURL:[NSURL fileURLWithPath:tempPath] error:&parseError];
                    } @catch (NSException *ame434_ex) {
                        NSLog(@"[ModpackDownload] Task434 C3 parse threw: %@ (%@)\n%@",
                              ame434_ex.name, ame434_ex.reason, ame434_ex.callStackSymbols);
                        parseError = [NSError errorWithDomain:@"DownloadError" code:2
                                                     userInfo:@{NSLocalizedDescriptionKey: ame434_ex.reason ?: ame434_ex.name}];
                    }
                    if (!modpackInfo) {
                        dispatch_async(dispatch_get_main_queue(), ^{
                            [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                                     stageAtIndex:0
                                                                         status:PLTaskStageStatusFailed];
                            [[DownloadTaskManager sharedManager] setTaskWithId:taskItem.taskId completedWithError:parseError];
                            [weakSelf ame_showError:parseError.localizedDescription ?: localize(@"i18n_str_256", nil)];
                        });
                        return;
                    }
                    // 用在线 modpack 信息补充（title、icon 等）
                    NSMutableDictionary *mutableInfo = [modpackInfo mutableCopy];
                    // ★Task439 P0 候选收窄（第 10 期报告 2.3 节）：本行原样对 name 调
                    //   isEqualToString:，构造性 mrpack 的 index.name 为数字/容器时
                    //   unrecognized selector SIGABRT（本行运行在解析网之外的全局队列）。
                    //   parse 层已收窄（ModpackImportService 双点位），此处再判类兜底；
                    //   在线 title 同判类防 API 异常响应喂入非字符串。
                    id ame439_nameVal = mutableInfo[@"name"];
                    id ame439_titleVal = modpack[@"title"];
                    if (!ame439_nameVal
                        || ![ame439_nameVal isKindOfClass:[NSString class]]
                        || [(NSString *)ame439_nameVal length] == 0
                        || [(NSString *)ame439_nameVal isEqualToString:[tempPath.lastPathComponent stringByDeletingPathExtension]]) {
                        mutableInfo[@"name"] = ([ame439_titleVal isKindOfClass:[NSString class]] && [(NSString *)ame439_titleVal length] > 0)
                            ? ame439_titleVal
                            : ([ame439_nameVal isKindOfClass:[NSString class]] ? ame439_nameVal : nil);
                    }
                    if (modpack[@"imageUrl"]) {
                        // 不强制下载 icon，保留原整合包内的（旧页同款注释）
                    }

                    // 阶段14增强（参照 FCL/ZL2/HMCL）：安装整合包前先安装对应的原版
                    // Minecraft——否则启动时 Java 端 Tools.getVersionInfo() 因
                    // FileNotFoundException 崩溃（旧页同款）
                    NSString *mcVersion = mutableInfo[@"minecraftVersion"];
                    // ★Task441（第 11 期报告 2.3 节）：原此处还有 mcVersion 为空时回落
                    //   mutableInfo[@"dependencies"][@"minecraft"] 的死分支——parse 产物
                    //   无 dependencies 键，恒 nil，摘除（短路写法见下）。
                    if ([mcVersion isKindOfClass:[NSString class]] && mcVersion.length > 0) {
                        dispatch_async(dispatch_get_main_queue(), ^{
                            __strong typeof(weakSelf) strongSelf3 = weakSelf;
                            if (!strongSelf3) return;
                            // 解析 + 解压完成，进入原版预装（阶段4 下载游戏文件）
                            [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                                     stageAtIndex:0 status:PLTaskStageStatusCompleted];
                            [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                                     stageAtIndex:1 status:PLTaskStageStatusCompleted];
                            [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                                     stageAtIndex:4 status:PLTaskStageStatusRunning];
                            [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                                     stageAtIndex:4
                                                                         progress:-1
                                                                          message:[NSString stringWithFormat:localize(@"i18n_str_257", nil), mcVersion]];
                            [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId currentStageIndex:4];

                            // 原版预装（已安装则直接跳过）
                            NSDictionary *vanillaVersion = @{@"id": mcVersion};
                            [strongSelf3 ame_ensureVanillaInstalled:vanillaVersion completion:^(BOOL vanillaSuccess) {
                                __strong typeof(weakSelf) strongSelf4 = weakSelf;
                                if (!strongSelf4) return;
                                if (!vanillaSuccess) {
                                    dispatch_async(dispatch_get_main_queue(), ^{
                                        [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                                                 stageAtIndex:4
                                                                                     status:PLTaskStageStatusFailed];
                                        [[DownloadTaskManager sharedManager] setTaskWithId:taskItem.taskId
                                                                          completedWithError:[NSError errorWithDomain:@"DownloadError" code:-1
                                                                                                               userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:localize(@"i18n_str_258", nil), mcVersion]}]];
                                        [strongSelf4 ame_showError:[NSString stringWithFormat:localize(@"i18n_str_194", nil), mcVersion]];
                                    });
                                    return;
                                }
                                // 原版安装完成，继续导入整合包（进入阶段2 下载依赖文件）
                                dispatch_async(dispatch_get_main_queue(), ^{
                                    [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                                             stageAtIndex:4 status:PLTaskStageStatusCompleted];
                                    [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                                             stageAtIndex:2 status:PLTaskStageStatusRunning];
                                    [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                                             stageAtIndex:2
                                                                                 progress:-1
                                                                                message:localize(@"i18n_str_259", nil)];
                                    [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId currentStageIndex:2];
                                });
                                // 在后台线程执行整合包导入
                                dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                                    [weakSelf ame_importModpackWithService:importService info:mutableInfo taskId:taskItem.taskId tempPath:tempPath];
                                });
                            }];
                        });
                    } else {
                        // 无法提取游戏版本，跳过原版预安装（阶段4 标记 Skipped），直接导入
                        dispatch_async(dispatch_get_main_queue(), ^{
                            [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                                     stageAtIndex:0 status:PLTaskStageStatusCompleted];
                            [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                                     stageAtIndex:1 status:PLTaskStageStatusCompleted];
                            [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                                     stageAtIndex:4 status:PLTaskStageStatusSkipped];
                            [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                                     stageAtIndex:2 status:PLTaskStageStatusRunning];
                            [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId currentStageIndex:2];
                        });
                        [weakSelf ame_importModpackWithService:importService info:mutableInfo taskId:taskItem.taskId tempPath:tempPath];
                    }
                });
            });
        }];

        // 注册到下载任务管理器（每次重试均重新注册，taskId 不变因 taskItem 是外层 __block）
        if (!taskItem) {
            taskItem = [[DownloadTaskManager sharedManager]
                registerTaskWithResourceType:DownloadTaskResourceTypeModpack
                                resourceName:modpack[@"title"] ?: @"modpack"
                                 displayName:modpack[@"title"] ?: localize(@"i18n_str_118", nil)
                              downloadSource:downloadSource
                                     rawTask:task
                              supportsResume:YES
                                     iconURL:modpack[@"imageUrl"]];
            [[DownloadTaskManager sharedManager] setTaskWithId:taskItem.taskId stages:PLTaskStagesModpack()];
            [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                     stageAtIndex:0
                                                         status:PLTaskStageStatusRunning];
            [[DownloadTaskManager sharedManager] updateTaskWithId:taskItem.taskId
                                                     stageAtIndex:0
                                                         progress:-1
                                                          message:localize(@"i18n_str_260", nil)];
            taskItem.autoPresentDetail = YES;
            [[DownloadTaskManager sharedManager] setTaskWithId:taskItem.taskId state:DownloadTaskStateDownloading];
        }

        [task resume];
    };

    // 启动首次下载尝试
    attemptDownload();
}

// 阶段14：整合包导入辅助（旧页 importModpackWithService:info:taskId:tempPath:
// L4955-5034 1:1）。应在后台线程调用；进度区间：0.1-0.3=下载mods(阶段2)，
// 0.3-0.7=安装加载器(阶段3)，0.7-1.0=写配置(阶段5)。
- (void)ame_importModpackWithService:(ModpackImportService *)importService
                                info:(NSDictionary *)info
                              taskId:(NSString *)taskId
                            tempPath:(NSString *)tempPath {
    NSError *importError = nil;
    __weak typeof(self) weakSelf = self;
    // ★Task434 C3：导入链（解压依赖/装 loader/写 profile）遇构造性畸形数据会抛 NSException
    //   直接硬崩；只网住 importModpack: 这一调用，异常转 importError 交由下方既有失败分支
    //   （阶段 2/3/5 标 Failed + completedWithError + ame_showError）收尾
    BOOL success = NO;
    @try {
        success = [importService importModpack:info
                                      progress:^(double p, NSString *stage) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                DownloadTaskManager *manager = [DownloadTaskManager sharedManager];
                if (p < 0.3) {
                    // 阶段2 下载依赖文件进行中
                    [manager updateTaskWithId:taskId
                                 stageAtIndex:2
                                     progress:p / 0.3
                                      message:stage];
                } else if (p < 0.7) {
                    // 阶段2 完成，阶段3 安装加载器进行中
                    [manager updateTaskWithId:taskId stageAtIndex:2 status:PLTaskStageStatusCompleted];
                    [manager updateTaskWithId:taskId
                                 stageAtIndex:3
                                     progress:(p - 0.3) / 0.4
                                      message:stage];
                    [manager updateTaskWithId:taskId currentStageIndex:3];
                } else if (p < 1.0) {
                    // 阶段3 完成，阶段5 完成配置进行中
                    [manager updateTaskWithId:taskId stageAtIndex:3 status:PLTaskStageStatusCompleted];
                    [manager updateTaskWithId:taskId
                                 stageAtIndex:5
                                     progress:(p - 0.7) / 0.3
                                      message:stage];
                    [manager updateTaskWithId:taskId currentStageIndex:5];
                } else {
                    // 全部阶段完成
                    [manager updateTaskWithId:taskId stageAtIndex:2 status:PLTaskStageStatusCompleted];
                    [manager updateTaskWithId:taskId stageAtIndex:3 status:PLTaskStageStatusCompleted];
                    [manager updateTaskWithId:taskId stageAtIndex:5 status:PLTaskStageStatusCompleted];
                }
            });
        } error:&importError];
    } @catch (NSException *ame434_ex) {
        NSLog(@"[ModpackImport] Task434 C3 import threw: %@ (%@)\n%@",
              ame434_ex.name, ame434_ex.reason, ame434_ex.callStackSymbols);
        importError = [NSError errorWithDomain:@"ModpackImportError" code:9999
                                      userInfo:@{NSLocalizedDescriptionKey: ame434_ex.reason ?: ame434_ex.name}];
    }

    // 清理临时文件
    [[NSFileManager defaultManager] removeItemAtPath:tempPath error:nil];

    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        DownloadTaskManager *manager = [DownloadTaskManager sharedManager];
        if (success) {
            [manager setTaskWithId:taskId completedWithError:nil];
            // 关键修复（Task 72，"找不到版本信息"根因）：整合包在线安装成功后
            // 必须补发 ReloadProfileList——版本卡片列表扫描快照不含刚写入的
            // 唯一化版本（旧页 L5007-5018 同款）
            [[NSNotificationCenter defaultCenter] postNotificationName:@"ReloadProfileList" object:nil];
            NSLog(@"[ModpackImport] Task72 ReloadProfileList posted after online modpack install");
            NSString *loader = info[@"loader"];
            NSString *msg = [NSString stringWithFormat:localize(@"i18n_str_261", nil), info[@"name"]];
            if ([loader isEqualToString:@"Forge"] || [loader isEqualToString:@"NeoForge"]) {
                msg = [msg stringByAppendingFormat:localize(@"i18n_str_262", nil), loader, info[@"loaderVersion"]];
            }
            [strongSelf ame_showSuccess:msg];
        } else {
            // 失败时将当前运行中的阶段（2/3/5）标记为 Failed
            [manager updateTaskWithId:taskId stageAtIndex:2 status:PLTaskStageStatusFailed];
            [manager updateTaskWithId:taskId stageAtIndex:3 status:PLTaskStageStatusFailed];
            [manager updateTaskWithId:taskId stageAtIndex:5 status:PLTaskStageStatusFailed];
            [manager setTaskWithId:taskId completedWithError:importError];
            [strongSelf ame_showError:importError.localizedDescription ?: localize(@"i18n_str_263", nil)];
        }
    });
}

// 旧页 ensureVanillaInstalled:completion:（L3161-3286）+ ensureVanillaVersionJSONExists:
// （L3111-3152）合并等价移植：JSON 缺失时走 ForgeDirectInstaller.ensureParentVersionExists
// （与 Forge 直装/ModpackImportService 同一条已验证路径），再 MinecraftResourceDownloadTask
// 下载完整原版（轮询等待，进度页由任务内部阶段上报自动弹出）
- (void)ame_ensureVanillaInstalled:(NSDictionary *)version completion:(void (^)(BOOL success))completion {
    if (![version isKindOfClass:[NSDictionary class]]) {
        if (completion) completion(NO);
        return;
    }
    // ★ Task318：预装语义键——本链是整合包触发的自动预装（下方 ensureParentVersionExists
    //   刚写出 versions/<id>/<id>.json json-only 半成品），同版本复用续传禁弹改名窗
    //   （ame300_preinstall 门禁放行，见 MinecraftResourceDownloadTask downloadVersion:）
    NSMutableDictionary *ame318_preinstallVersion = [version mutableCopy];
    ame318_preinstallVersion[@"ame300_preinstall"] = @YES;
    version = ame318_preinstallVersion;
    NSString *versionId = version[@"id"];
    if (![versionId isKindOfClass:[NSString class]] || versionId.length == 0) {
        if (completion) completion(NO);
        return;
    }

    // 用 POJAV_GAME_DIR（与 MinecraftResourceDownloadTask 一致），而非 POJAV_HOME
    NSString *gameDir = @(getenv("POJAV_GAME_DIR"));
    if (gameDir.length == 0) {
        gameDir = @(getenv("POJAV_HOME"));
    }
    NSString *versionJsonPath = [gameDir stringByAppendingPathComponent:
                                 [NSString stringWithFormat:@"versions/%@/%@.json", versionId, versionId]];

    // 精细化跳过（旧页同款）：JSON 存在不代表安装完整——client.jar 缺失则继续
    // 预装补全；MinecraftResourceDownloadTask 对已存在且 SHA1 正确的文件自动跳过
    if ([NSFileManager.defaultManager fileExistsAtPath:versionJsonPath]) {
        NSString *clientJarPath = [[gameDir stringByAppendingPathComponent:
                                    [NSString stringWithFormat:@"versions/%@", versionId]]
                                   stringByAppendingPathComponent:
                                   [NSString stringWithFormat:@"%@.jar", versionId]];
        if ([NSFileManager.defaultManager fileExistsAtPath:clientJarPath]) {
            NSLog(@"[ZL2AssetSearch] Vanilla %@ already installed (JSON + jar exist), skip preinstall", versionId);
            if (completion) completion(YES);
            return;
        }
        NSLog(@"[ZL2AssetSearch] Vanilla %@ JSON exists but client.jar missing, resuming preinstall", versionId);
    }

    NSLog(@"[ZL2AssetSearch] Vanilla %@ not installed, preinstalling...", versionId);

    // 1. 确保 version JSON 存在（Task70 收敛路径：PLMirrorCenter GameFile 候选 + 重试）
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSError *fetchError = nil;
        BOOL ok = [ForgeDirectInstaller ensureParentVersionExists:versionId error:&fetchError];
        if (!ok) {
            NSLog(@"[ZL2AssetSearch] ensureVanillaVersionJSONExists: %@ failed: %@",
                  versionId, fetchError.localizedDescription ?: @"unknown");
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(NO);
            });
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) s = weakSelf;
            if (!s) {
                if (completion) completion(NO);
                return;
            }

            // 2. 创建下载任务（进度页由任务内部阶段上报自动弹出）
            MinecraftResourceDownloadTask *task = [MinecraftResourceDownloadTask new];
            task.maxRetryCount = 3;
            s.vanillaPreinstallTask = task;

            task.handleError = ^{
                dispatch_async(dispatch_get_main_queue(), ^{
                    __strong typeof(weakSelf) ss = weakSelf;
                    if (!ss) return;
                    ss.vanillaPreinstallTask = nil;
                    if (completion) completion(NO);
                });
            };

            // 3. 后台线程启动下载 + 轮询等待完成（最长 30 分钟；旧页同款——
            //    downloadVersion: 内部 prepareForDownload 会重建 progress，KVO 会悬空，
            //    轮询访问最新 progress.finished 才可靠）
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                __strong typeof(weakSelf) ss2 = weakSelf;
                if (!ss2) {
                    if (completion) completion(NO);
                    return;
                }
                MinecraftResourceDownloadTask *waitTask = ss2.vanillaPreinstallTask;
                [waitTask downloadVersion:version];

                NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:30 * 60];
                BOOL succeeded = NO;
                while ([deadline timeIntervalSinceNow] > 0) {
                    NSProgress *p = waitTask.progress;
                    if (p && p.finished) {
                        succeeded = !p.cancelled;
                        break;
                    }
                    [NSThread sleepForTimeInterval:0.5];
                }
                dispatch_async(dispatch_get_main_queue(), ^{
                    __strong typeof(weakSelf) ss3 = weakSelf;
                    if (!ss3) return;
                    ss3.vanillaPreinstallTask = nil;
                    if (completion) completion(succeeded);
                });
            });
        });
    });
}

#pragma mark - 空态 / 加载 / 提示

// 空态派生：初始未搜索 → 类型引导；已搜索无结果 → 类型无结果文案；
// 结果非空 → 隐藏。加载指示仅在"加载中且无结果"时显示（分页追加不打断列表）
- (void)ame_refreshEmptyAndLoading {
    BOOL hasResults = (self.results.count > 0);
    self.emptyContainer.hidden = hasResults;
    if (!hasResults) {
        // 进门即搜后 hasSearched 恒 YES（收藏模式构造即 YES）；
        // 空态只剩"暂无 X"（含收藏页空仓库）
        NSString *key = nil;
        if (self.favoritesMode) {
            [self ame_showEmptyStateWithIcon:@"heart" fallback:@"heart.fill"
                                        text:localize(@"dl.asset.favorites.empty", nil)];
        } else {
            switch (self.assetType) {
                case ZL2AssetSearchTypeMod:          key = @"i18n_str_180"; break;   // 暂无模组
                case ZL2AssetSearchTypeModpack:      key = @"i18n_str_182"; break;   // 暂无整合包
                case ZL2AssetSearchTypeResourcePack: key = @"i18n_str_183"; break;   // 暂无资源包
                case ZL2AssetSearchTypeWorld:        key = @"i18n_str_186"; break;   // 暂无世界
                case ZL2AssetSearchTypeShader:       key = @"i18n_str_181"; break;   // 暂无光影
                case ZL2AssetSearchTypeDataPack:     key = @"i18n_str_184"; break;   // 暂无数据包（Task323 既有键复用）
            }
            [self ame_showEmptyStateWithIcon:@"magnifyingglass" fallback:@"search"
                                        text:localize(key ?: @"i18n_str_180", nil)];
        }
    }

    if (self.inFlight && !hasResults) {
        [self.loadingIndicator startAnimating];
    } else {
        [self.loadingIndicator stopAnimating];
    }
}

- (void)ame_showEmptyStateWithIcon:(NSString *)symbol fallback:(NSString *)fallback text:(NSString *)text {
    // 68pt 矢量渲染（UIImageSymbolConfiguration 为 iOS13 档 API，部署目标 14.0 内；
    // 符号名异常时降级旧名 + 默认点尺寸兜底）
    UIImage *icon = [UIImage systemImageNamed:symbol
                             withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:68]];
    if (!icon) icon = ZL2AssetSystemImage(symbol, fallback);
    self.emptyIconView.image = [icon imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    self.emptyLabel.text = text;
    self.emptyContainer.hidden = NO;
}

// 旧页 showError:/showSuccessMessage: 同款 InlineMessageView（错误红/成功绿）
- (void)ame_showError:(NSString *)message {
    [InlineMessageView showInViewController:self
                                      title:localize(@"i18n_str_42", nil)
                                   message:message
                                      type:InlineMessageTypeError];
}

- (void)ame_showSuccess:(NSString *)message {
    [InlineMessageView showInViewController:self
                                      title:localize(@"i18n_str_253", nil)
                                   message:message
                                      type:InlineMessageTypeSuccess];
}

@end

