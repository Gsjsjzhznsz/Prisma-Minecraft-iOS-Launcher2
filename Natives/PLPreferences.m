#import "LauncherPreferences.h"
#import "PLPreferences.h"
#import "UIKit+hook.h"
#import "config.h"
#import "utils.h"

NSString *const PREF_DOWNLOAD_SOURCE_MOD = @"general.download_source_mod";
NSString *const PREF_DOWNLOAD_SOURCE_SHADER = @"general.download_source_shader";
NSString *const PREF_DOWNLOAD_SOURCE_RESOURCEPACK = @"general.download_source_resourcepack";
NSString *const PREF_DOWNLOAD_SOURCE_DATAPACK = @"general.download_source_datapack";
NSString *const PREF_DOWNLOAD_SOURCE_MODPACK = @"general.download_source_modpack";
NSString *const PREF_DOWNLOAD_SOURCE_WORLD = @"general.download_source_world";
NSString *const PREF_DOWNLOAD_SOURCE_SERVER = @"general.download_source_server";
NSString *const PREF_CURSEFORGE_API_KEY = @"general.curseforge_api_key";
NSString *const PREF_MOD_UPDATE_KEEP_OLD = @"general.mod_update_keep_old";
NSString *const PREF_MOD_MIRROR = @"general.mod_mirror";

@interface PLPreferences()
@end

@implementation PLPreferences

+ (id)defaultPrefForGlobal:(BOOL)global {
    // Preferences that can be isolated
    NSMutableDictionary<NSString *, NSMutableDictionary *> *defaults = @{
        @"general": @{
            @"check_sha": @YES,
            // ★ Task428（PDF v5 P0 批次）：设置新行/运行时同名键注册（Setter 静默丢弃
            //   判例家族——未注册键 setObject: 不落盘）。默认值与 ZL2SettingPages.m
            //   文件头「★Task428 注册注记」逐字对齐。
            //   下载并发：0=自动（16-64 自适应）；>0 手动 8-64（MinecraftResourceDownloadTask 消费）
            @"download_threads": @(0),
            //   手势动作（SurfaceViewController tap/longPress 分发）：0=左键 1=右键 2=无操作
            @"gesture_tap_action": @(0),
            @"gesture_longpress_action": @(1),
            //   长按延迟（秒；未写入时运行时回退旧键 control.press_duration）
            @"gesture_longpress_delay": @(0.30),
            //   陀螺仪补齐三参（GyroInput 滑动均值/阈值/Y 反转/采样率）
            @"gyro_invert_y": @(NO),
            @"gyro_sample_rate": @(20.0),
            @"gyro_smoothing": @(30),
            //   ★ Task436（平滑双控件化）：平滑改「开关+窗口」双键（ZL2
            //   口径）——旧 gyro_smoothing 0-100 单键退役读写（注册保留）；
            //   契约默认（开+窗口 4）与旧默认 smoothing=30 映射窗口逐位
            //   等价，未动过平滑的设备升级手感零漂移。消费面：GyroInput
            //   垫片/热应用 + ZL2SettingPages 控制屏 +
            //   ZL2GyroTunerViewController 实时调参浮层。
            @"gyro_smooth_enable": @(YES),
            @"gyro_smooth_window": @(4),
            // ★ Task432（陀螺仪键族单族化）：旧族 control.gyroscope_*（三键）
            //   并入本节单族 general.gyro_*——迁移器 GyroInput
            //   ame432_migrateGyroKeyFamilyIfNeeded 一次性拷贝（幂等哨兵见下），
            //   读写点：ZL2SettingPages 控制屏六行 + SurfaceViewController
            //   applyInGamePreferenceChanges + GyroInput 兼容垫片。
            @"gyro_enable": @(NO),
            @"gyro_invert_x": @(NO),
            @"gyro_sensitivity": @(100),
            //   迁移哨兵：YES 后迁移器跳过（跨启动幂等；重置偏好后自然重跑，
            //   重置态旧族=默认值，拷贝等价无副作用）
            @"gyro_family_migrated": @(NO),
            //   节日彩蛋粒子层总开关（ZL2FestivalEffects 消费；缺省视为开）
            @"festival_effects": @(YES),
            @"cosmetica": @YES,
            @"debug_logging": @(!CONFIG_RELEASE),
            // Task 125：启动时自动检测更新（默认开；关闭后仅保留手动检查入口）
            @"auto_update_check": @YES,
            // ★ Task286（PocketJ 对标）：经典/远古版本（rd-/c0./inf-/indev-/
            //   a1./b1.）独立内存兼容轨总开关——ON=192MB 堆帽 + 64M Xms +
            //   16M CodeCache，防 iOS 虚拟地址空间受限设备上远古版启动
            //   失败（Java 8 默认 128MB 编译堆连续预留对远古版纯属浪费）；
            //   OFF=与现役版本同参。
            @"legacy_compatibility": @YES,
            // ★Task436（新闻/公告域孤儿清理）：news_url 键定义摘除——唯一
            //   消费方 AnnouncementService 已随 Task432 退役批次一物理删除，
            //   MinecraftNewsService/MinecraftNewsItem/AnnouncementItem/
            //   ServerService/ServerItem 孤儿件亦随 Task436 删除（grep 全仓
            //   零代码消费证据见 Task436 报告）；存量 plist 残值无读者自然
            //   失活。i18n 旧词条（preference.title.news_url 等）按
            //   「旧键不删」家法留待后续轮。
            // Task218：旧版全局下载源键的默认值退役（注释化——本键已无任何
            // 写入方，键不存在不影响任何读写）。旧默认 "bmclapi" 会被
            // setDefaultsForPref 播种并落盘：① 让 Task138 声明的 speed_first
            // 出厂默认在首次启动即被迁移翻成 mirror_first；② 偏好重置后
            // 重新背上旧值。存量 plist 里已物化的值继续经 PLMirrorCenter
            // policyForType 的回退链生效（读侧兼容零变动）。
            // @"download_source": @"bmclapi",   // retired by Task218
            // 各资源类型独立下载源（未显式设置时回退到 modrinth）
            @"download_source_mod": @"modrinth",
            @"download_source_shader": @"modrinth",
            @"download_source_resourcepack": @"modrinth",
            @"download_source_datapack": @"modrinth",
            @"download_source_modpack": @"modrinth",
            @"download_source_world": @"modrinth",
            @"download_source_server": @"modrinth",
            // CurseForge API Key：空串代表使用编译时内置的默认 key
            @"curseforge_api_key": @"",
            // Task211：CF 源一次性迁移哨兵（ame211_migrateCfSourceToModrinth，
            // 见 LauncherPreferences.h 的 Task211 注释——无有效 Key 的设备把
            // 存量的 curseforge 源拨回 modrinth，用户定案"默认源改为 Modrinth"）
            @"task211_cf_source_migrated": @NO,
            // Mod 更新时是否保留旧文件（默认 YES）
            @"mod_update_keep_old": @YES,
            // 模组镜像源（Task138：设置行已移入 download 分区，选择写
            // download.assetSearchSource / assetDownloadSource；此键自此无
            // 消费方，仅为存量 plist 兼容保留默认值）
            @"mod_mirror": @"official",
            // profile 写入的强制内存分配，0=使用 java.allocated_memory/auto_ram 逻辑
            @"ram_allocation": @(0),
            // ★Task440 曾摘（退役收尾批：唯一消费方公告磁贴随 Task436 退役 +
            //   Welcome 向导链随 Task436 A3 断链物理删除，grep 全仓零代码消费）。
            // ★Task467（欢迎UI恢复轮）：用户指令「把欢迎UI重新恢复」——
            //   WelcomeViewController 双文件自 Task439 删除态回注 + SceneDelegate
            //   0.8s 呈现位回填，哨兵键同步回注（未完成 = 首次启动弹向导；
            //   存量已完成设备残值 YES = 永不打扰，语义无迁移成本）。
            @"welcome_completed": @NO,
        }.mutableCopy,
        // ★ Task392：regiongate 偏好分区整体退役（用户指令「彻底清除确认非中国
        //   大陆用户的弹窗」）——Task312/313 服务地区门连同 RegionGate.m 全链
        //   拆除；存量设备 plist 中的残留 regiongate.* 键无消费方，自然失活。
        // 分类镜像策略（值 official_first / mirror_first / speed_first，
        // 由 PLMirrorCenter 统一读取，未迁移时回退旧键 general.download_source）。
        // Task138：默认改为 speed_first（加载速度快优先，用户指令，参考 FCL
        // 测速策略）——显式设置过其它值的设备不受影响，仅"从未选择"的
        // 设备落到新默认。
        @"download": @{
            @"fileSource": @"speed_first",
            @"assetSearchSource": @"speed_first",
            @"assetDownloadSource": @"speed_first",
            @"modLoaderSource": @"speed_first",
            // 一次性迁移哨兵：YES 表示旧键 download_source 已迁移到上述 4 键，
            // 防止用户手动改新键后被重复迁移覆盖（见 LauncherPreferences.m migrateDownloadSourcePreferences）
            @"sourceMigrated": @NO,
            // ★ Task334：测速赢家 memo 键注册（Task259 漏注册 = Setter 静默
            //   丢弃，装机 1d0dfbe latestlog 实锤 "Setter could not find
            //   preference download.speed_probe.*" ×2 + Getter ×4 → 每次启动
            //   双体系重测、结果永不持久）。空字典默认 = "无 memo" 语义
            //   （ame138_cachedWinnerForFamily 对缺 winner/ts 回落 nil），
            //   注册后写读双向生效，TTL 内不再重复探测。
            @"speed_probe": @{
                @"bmclapi": [NSDictionary new],
                @"mcim": [NSDictionary new],
            }.mutableCopy,
        }.mutableCopy,
        // ★ Task334：三段新节注册（Setter 静默丢弃族）——
        //   controlrepo.mirror_idx：控件仓库镜像记忆（漏注册 = 每次启动
        //   从 0 号源重新探测）；ame217.autoRendererBlacklist：auto 渲染器
        //   黑名单（漏注册 = 崩溃记忆丢失，同一崩溃渲染器反复自动选中）；
        //   launcher.account_selected_name：Terracotta 多人页回显账号名。
        @"controlrepo": @{
            @"mirror_idx": @(0),
        }.mutableCopy,
        @"ame217": @{
            @"autoRendererBlacklist": @"",
        }.mutableCopy,
        // ★Task495-B（用户指令："刘海屏安全区应该是开启就必须有，关闭就必须
        //   没有，只有第一次启动的时候会识别机型确认开不开启"）：首启机型
        //   识别哨兵。@NO = 尚未识别；识别完成后写 @YES，之后 video.notch_
        //   safe_area 以用户开关为运行期唯一权威，机型二次判定永不覆盖。
        //   写入点 = LauncherPreferences ame495b_notchFirstRunInitIfNeeded
        //   （SceneDelegate sceneDidBecomeActive 挂载：窗口已布局、safeArea
        //   Insets 可读；GameMenuOverlayView init 处懒兜底，幂等）。
        //   键名注记：只取两段（ame494 组 + notch_initialized 标量）——本表
        //   按 valueForUndefinedKey 路径逐跳解析（Task239 判例），三段点分
        //   标量键会落到中间字典上，不注册。
        @"ame494": @{
            @"notch_initialized": @NO,
        }.mutableCopy,
        @"launcher": @{
            @"account_selected_name": @"",
        }.mutableCopy,
        @"video": @{ // Video & Audio
            @"renderer": @"auto",
            @"resolution": @(100),
            // max_framerate 选项已移除：CADisplayLink 始终采用 30-120Hz 自适应范围，
            // 由屏幕硬件能力决定实际帧率。保留 disable_game_vsync 作为唯一帧率解锁开关。
            // 解锁帧率（关闭垂直同步）：默认开启。
            // MC 默认 enableVsync=true，会把帧率锁在屏幕刷新率（60Hz 锁 60、120Hz ProMotion 锁 120）。
            // 开启后启动器会在三层联动关闭 VSync：options.txt 强制 enableVsync=false、
            // pojavSwapInterval 强制 interval=0、CAMetalLayer 三缓冲。详见各修改点注释。
            @"disable_game_vsync": @YES,
            @"performance_hud": @NO,
            @"fullscreen_airplay": @YES,
            // ★Task494（用户指令：自动识别刘海屏机型，为悬浮菜单预留安全区）：
            //   布尔开关注册必须先行——本类 setObject: 只写【已存在键】
            //   （Task142/143/230 同族病历：未注册键 Setter 静默丢弃，
            //   "Setter could not find preference"），默认 @YES = 刘海机型
            //   升级装机即刻获得安全区布局（悬浮条默认位/钳位/dock 边缘
            //   计入 window.safeAreaInsets 对应方向；关闭 = 恢复贴边布局）。
            //   消费点 = GameMenuOverlayView ame494_effectiveSafeAreaInsets
            //   （ZL2SettingPages 渲染器页开关行经 Ame494NotchSafeAreaChanged
            //   通知广播，悬浮层重铺收口）。不改 control.control_safe_area
            //   虚拟按键机制，不裁游戏画面 frame。
            @"notch_safe_area": @YES,
            @"silence_other_audio": @NO,
            @"silence_with_switch": @NO,
            @"fix_simple_voice_chat_mod": @NO,
            @"allow_microphone": @NO,
            // MC 26.2+ 游戏内 OpenGL/Vulkan 切换，空串=默认（由 JavaLauncher 处理）
            @"graphics_api": @""
        }.mutableCopy,
        @"control": @{
            // Task 77：默认触控布局改为 custom.json（用户需求“默认控件选择 custom”）。
            // 出厂保障链：main.m 启动时 generateAndSaveCustomControl() 从 App Bundle
            // 拷入 controlmap/custom.json（仅当缺失）；若极端情况下文件仍缺失/解析
            // 失败，ControlLayout.loadControlFile 的 Task64 防御性回落会加载
            // default.json 保住可玩性。已显式选择过布局的设备不受影响（存储值优先）。
            @"default_ctrl": @"custom.json",
            // Task 77 迁移哨兵：YES = default.json -> custom.json 出厂值切换已
            // 处理过（老安装一次性改写，见 LauncherPreferences.m migrateDefaultControlPref）。
            // 必须在此注册默认值：setPrefObject 只能写已存在的键。
            @"default_ctrl_migrated_custom": @NO,
            @"control_safe_area": UIApplication.sharedApplication ? NSStringFromUIEdgeInsets(getDefaultSafeArea()) : @"",
            @"default_gamepad_ctrl": @"default.json",
            @"controller_type": @"xbox",
            // ★ Task310（Switch 手柄）：任天堂布局交换——Switch/Pro/Joy-Con
            //   键面标签与 GCController 位置语义（Xbox 位）相反，开启后
            //   面键 A↔B、X↔Y 交换后再查映射（ControllerInput ame310）。
            @"nintendo_layout": @NO,
            @"hardware_hide": @YES,
            @"recording_hide": @YES,
            @"gesture_mouse": @YES,
            @"gesture_hotbar": @YES,
            @"disable_haptics": @NO,
            // ★ Task287（PocketJ 对标移植）：Fluid 八方向 WASD 移动垫总开关
            //   （SurfaceViewController ame287_* 消费；默认 OFF 与上游一致，
            //   开启后 W/A/S/D 四键中心构成八方向连续滑动垫）
            @"fluid_button_slide": @NO,
            @"slideable_hotbar": @NO,
            @"press_duration": @(400),
            @"button_scale": @(100),
            @"mouse_scale": @(100),
            @"mouse_speed": @(100),
            // ★ Task310（键鼠优化）：模拟滚轮速度（%）——作用面 = 触屏布局
            //   滚动按钮 + 手柄滚动键的固定 ±1 步进；GCMouse 真滚轮与惯性
            //   甩动不走此系数。默认 100 = 与旧版完全一致。
            @"scroll_speed": @(100),
            @"virtmouse_enable": @NO,
            // ★ Task230（反馈 #10：自动打开输入法（SDL）开关无效）：Task229
            // 加开关时漏注册默认值——PLPreferences 只能读写已注册的键
            //（Task142/143 mobileglues.renderer_backend 同款病历）：装机日志
            // .1:62-74 实锤 Setter 写入被静默丢弃（"Setter could not find
            // preference control.auto_keyboard_sdl"）→ Getter 恒回落默认
            // false → SurfaceVC 的 auto-keyboard 分支永不触发。注册后写读
            // 双向生效。
            @"auto_keyboard_sdl": @YES,   // Task247（T8）：默认改为 YES——开关语义落地后 ON=Start 自动弹（Task172 默认体验），OFF=不自动弹仅 ✎/T 键唤起；存量安装未显式写过此键，跟随新默认后行为不变
            @"auto_control_update_check": @NO,   // ★ Task255（清单 8）：自动检查控件更新——ON=启动后静默拉仓库 index 对比本地控件版本，可更新时 toast 提示（不自动下载，用户在控件仓库页自取）；默认 OFF 与启动器更新检查（general.auto_update_check）的旧默认观感解耦
            // ★ Task432：旧族三键注册保留（防迁移器读不到）——迁移完成后
            //   不再写入本节（唯一写点 = 迁移器读旧→写新），读写面全部走
            //   general.gyro_* 单族（见 general 节 Task432 注记）
            @"gyroscope_enable": @NO,
            @"gyroscope_invert_x_axis": @NO,
            @"gyroscope_sensitivity": @(100),
            @"mod_touch_enable": @NO,
            @"mod_touch_mode": @0,
            @"mod_touch_vibrate_enable": @YES,
            @"mod_touch_vibrate_intensity": @2,
            @"mod_touch_moveview_enable": @YES,
            // Task 134：屏蔽控件——隐藏 mod 全部屏幕控件（写入空布局
            // 预设到 <游戏目录>/config/touchcontroller/，下次启动游戏生效）
            @"mod_touch_hide_controls": @NO,
            // ★ Task334：控制面三键注册（Setter 静默丢弃族）——
            //   mod_touch_user_off：用户关改 mod 触控的覆盖标记（
            //   TouchControllerPreferencesViewController 三处写点）；
            //   two_finger_keyboard：双指键盘开关（设置页写点，关改不
            //   持久）；mod_touch_prev_preset_json：预设覆盖前备份。
            @"mod_touch_user_off": @NO,
            @"two_finger_keyboard": @NO,
            @"mod_touch_prev_preset_json": @"",
            // UI 子面板占位 key（LauncherPreferencesViewController 的 getPreference 回调
            // 会对每个设置项按 "section.key" 查询，包括 button/childPane 类型）。
            // 提供空串默认值避免触发 "Getter could not find preference control.custom_controls" 日志。
            @"custom_controls": @"",
            // ★ Task441（编辑器五件对标 ZL2，批次三①）：触控布局拖拽编辑器
            //   三键注册（Setter 静默丢弃判例家族——未注册键 setObject: 不落
            //   盘）。读写点唯一：ZL2ControlLayoutEditorViewController.m。
            //   editor_snap_enabled：吸附总开关（默认 YES = 既有 8pt 行为零
            //   漂移）；editor_snap_mode：吸附模式（0=8pt 网格 / 1=元素边缘，
            //   ZL2 基准 SnapMode 两档映射）；editor_coach_done：编辑器新手
            //   引导已读哨兵（Ame223CoachMarksView 首进判定，读完落盘）。
            @"editor_snap_enabled": @YES,
            @"editor_snap_mode": @0,
            @"editor_coach_done": @NO
        }.mutableCopy,
        @"java": @{
            @"java_homes": @{
                // Task159：新增 1_26_newer 预选槽位（26.0+ 默认 Java 25，
                // 与 Manage JRE 页新预选行配套；25 runtime 为内置捆绑）
                @"0": @{
                    @"1_16_5_older": @"8",
                    @"1_17_newer": @"17",
                    @"1_26_newer": @"25",
                    @"execute_jar": @"8"
                }.mutableCopy,
                @"8": @"internal",
                @"17": @"internal",
                @"21": @"internal",
                @"25": @"internal"
            }.mutableCopy,
            @"java_args": @"",
            @"env_variables": @"",
            @"auto_ram": @(!getEntitlementValue(@"com.apple.private.memorystatus")),
            @"allocated_memory": [NSNumber numberWithFloat:roundf((NSProcessInfo.processInfo.physicalMemory / 1048576) * 0.25)],
            // profile 写入的强制 Java 版本，auto=根据游戏版本自动选择
            @"java_version": @"auto",
            // ★ Task334：JVM 预设两键注册（Task256 引入设置页"JVM 预设"行时
            //   漏注册 = Setter 静默丢弃，装机 latestlog 实锤 "Getter could
            //   not find preference java.jvm_preset" ×3；用户选 memory/
            //   performance 每次启动静默回退 normal）。默认值与消费方
            //   ame256 解析链的回退值逐字对齐（缺键 → "normal"）。
            @"jvm_preset": @"normal",
            @"jvm_preset_custom_args": @"",
        }.mutableCopy,
        // MobileGlues 渲染器偏好
        // 当渲染器选择为 MobileGlues 或 Vulkan 时，由 init_loadMobileGluesConfig() 写入
        // <POJAV_HOME>/MG/config.json，控制 GL 版本、ANGLE 后端、FSR 等。
        // Vulkan 渲染器的 OpenGL 回退使用 MobileGlues（对齐 Ynnyny 仓库），设置生效。
        // Auto 渲染器实际使用 ANGLE，不会加载 MobileGlues，这些设置不生效。
        @"mobileglues": @{
            // Task 133：enable_angle 默认删除——独立 "ANGLE ES 驱动" 开关已随
            // 用户指令退役（与 renderer_backend 的 GLES 后端重复冲突；且 MG
            // 源码 iOS 分支的 ES 路径无视该配置，属死配置）。ES/ANGLE 路径的
            // 唯一入口 = renderer_backend 选 GLES 后端。
            // Task 120：MobileGL 渲染后端单一选项（设置-视频-MobileGlues 区，
            // 与"ANGLE ES 驱动"并排）。上游的三个 MobileGL 家族列表条目
            // （MobileGL / MobileGL-gles / Mithril）合并进此选项：
            //   0=关闭（跟随渲染器选择） 1=Vulkan（默认） 2=GLES 3=Mithril。
            // 仅在渲染器为 auto（默认）时生效——显式渲染器选择永远优先
            // （旧 mobilegl_vulkan 布尔开关退役，见 Task120 注释）。
            // 默认 1（Vulkan）：用户实测上游 DirectVulkan 后端流畅度最高
            // （CAMetalLayer 直呈 + IMMEDIATE 呈现 + 无逐帧回读）。
            // Task 142：mg 后端独立存储键（渲染器层只存 "mg"，后端由此键
            // 决定，默认 Vulkan 直连）。Task 143 注册默认值——Task142 漏注册，
            // 而 PLPreferences 只能读写已存在的键（本函数头注释同款规矩），
            // 装机日志 4ecc256 实锤两向皆哑：
            //   "[PLPreferences] Setter could not find preference
            //    mobileglues.renderer_backend"（用户选 GLES 后端写入被静默
            //    丢弃）→ 启动永远回落默认 libMobileGL.dylib —— 用户反馈
            //    "无论切换什么渲染器都会变成mg" 的根因。
            // 默认值刻意为空串而非实体值：ame142_effective_
            // backend_key 的解析链（新键 → legacy 全局家族键 → legacy 档位
            // → 默认 Vulkan）依赖"键未设"语义落到 legacy 档位层——存量设备
            // renderer=auto + mobilegl_backend=2/3 的 GLES/Mithril 选择必须
            // 继续生效；注册成实体默认值会让空键恒命中第一层、legacy 档位
            // 永久失明。空串同样消除每帧 "Getter could not find" 日志噪音。
            // ★Task495-B：缺省终值 = DirectVulkan（解析链 (d) 层缺省
            // libMobileGL.dylib = Vulkan 直连，用户指定"默认vulkan"）。设置页
            // 后端选项已收敛为 DirectVulkan/DirectGLES 两项（ZL2SettingPages
            // Task495-B 块），写入 canonical 键；读取回显/消费链统一经
            // ame495_normalizeRendererBackend 规范化（旧名 auto/vulkan/gles/
            // 迁移期物理键兼容映射，大小写不敏感，规范化时落
            // "[Task495-B] renderer_backend normalized" 日志），本键存量旧值
            // 存储层零改写（不丢用户旧值）。
            @"renderer_backend": @"",
            @"mobilegl_backend": @(1),
            @"enable_no_error": @(0),
            @"enable_ext_timer_query": @YES,
            @"enable_ext_compute_shader": @NO,
            // Task 166：DSA 默认改为【关】（Task129d 的 @YES 曾把 MC 26.x
            // 推进 DSA 路径——MobileGlues 2.0.17 的 DSAWrapper 模拟层在 FSR1
            // fb0 重定向下自洽性不足，三会话 A/B 实锤黑屏；性能依据本就
            // 来自 zink（Mesa 原生 DSA）而非 MobileGlues）。用户仍可在偏好
            // 分区强制开回；zink 会话的 DSA 由 Mesa 自身暴露，不经此键。
            // Task129d 原注释（"意图与现实不符的纯 bug"）的历史现场见
            // LauncherPreferences.m 的 ame130 迁移函数与 Task166 反向迁移。
            @"enable_ext_direct_state_access": @NO,
            // Task 129d：着色器缓存 128MB（对齐代码内"安全默认值"；旧默认 32MB
            // 对重型整合包偏小，缓存逐出意味着着色器重编译卡顿）。
            @"max_glsl_cache_size": @(128),
            @"multidraw_mode": @(0),
            @"angle_depth_clear_fix_mode": @(0),
            @"custom_gl_version": @(0),
            @"fsr1_setting": @(0),
            // Task 130：FSR1 RCAS 锐化强度（mpv 口径 [0,1] 越大越锐）。
            // 0.2 = mpv 默认轻度锐化；负值 = 关闭 RCAS（仅 EASU）。
            // 消费链：JavaLauncher ame130_export_rcas_env -> config.json
            // fsr1RcasSharpness（MobileGlues）+ AMETHYST_FSR_RCAS_SHARPNESS
            // 环境变量（MobileGL/zink 的 mgl_fsr/osm_bridge）。
            @"fsr_rcas_sharpness": @0.2,
            // Task 130：性能默认值治愈迁移哨兵（ame130_migrateMgPerfDefaults，
            // 见 LauncherPreferences.h 根因注释——v5.1.0 持久化的旧默认 0/32
            // 压制 Task129d 新默认 1/128，本哨兵保证迁移只跑一次）
            @"task130_perf_defaults_migrated": @NO,
            // Task 166：DSA 黑屏反向迁移哨兵（ame166_migrateMgDsaBlackScreen，
            // 持久化 1 -> 0 一次性归零；见 LauncherPreferences.h 的 Task166 注释）
            @"task166_dsa_blackscreen_migrated": @NO
        }.mutableCopy,
        // 游戏内覆盖层（GameMenuOverlayView）的位置持久化与开关
        // 位置以屏幕宽高百分比存储（0.0~1.0），哨兵值 -1 表示未设置，
        // GameMenuOverlayView 的 restorePositions 会回退到硬编码默认位置。
        @"game": @{
            @"menu_button_x": @(-1.0),
            @"menu_button_y": @(-1.0),
            @"stats_label_x": @(-1.0),
            @"stats_label_y": @(-1.0),
            @"stats_label_visible": @YES,
            // ★ Task238（用户："在默认边边没有贴边"+装机日志
            //   "[PLPreferences] Setter could not find preference
            //    game.gear.docked"）：Task227 的吸边状态键从未注册——
            //   PLPreferences 只能读写已注册键（Task142/143 病历同款），
            //   setPrefBool 写入被静默丢弃 → 每次启动吸边状态丢失，齿轮
            //   以"贴边但不吸住"的悬浮球形态恢复。注册后写读双向生效。
            //   valueForKeyPath: 语义：game.gear.docked = game→gear→docked，
            //   内层字典必须可变（setValue:forKeyPath: 最后一跳落在它上面）。
            @"gear": [@{
                @"docked": @NO,
                @"docked_left": @NO
            } mutableCopy]
        }.mutableCopy,
        @"internal": @{
            @"isolated": @NO,
            // ★ Task334：自动启动链两键注册（Setter 静默丢弃族）——
            //   autolaunch_profile：右栏「重启并启动」目标 profile（漏注册
            //   = 选定后冷启不自动进游戏）；internal_launch_on_boot：开屏
            //   自启逃生舱（plist-only，注册仅消噪音）。
            @"autolaunch_profile": @"",
            @"internal_launch_on_boot": @NO,
            @"latest_version": [NSDictionary new]
        }.mutableCopy
    }.mutableCopy;

    if (global) {
        // Preferences that cannot be isolated
        NSDictionary *general = @{
            @"game_directory": @"default",
            // Task 129g：默认值改由 UIDevice.model 推导（不受 UIKit+hook 的
            // idiom 改写影响，与 hook 的 iPad 机型直通 Pad 同口径）。
            @"hidden_sidebar": @([[[UIDevice currentDevice].model lowercaseString] containsString:@"iphone"]),
            @"appicon": @"AppIcon-Light",
            // Task343：general.ui_layout 死偏好退役——根选择自 7.0-UI-8 起恒
            // ZL2 壳（SceneDelegate 不再读本键），注册与 12 表词条一并清场。
            // Task161：初次使用默认"跟随系统"（用户指令"外观模式默认跟随系统"，
            // 推翻 Task160 的 light 缺省；SceneDelegate 读 general.ui_theme，
            // auto -> UIUserInterfaceStyleUnspecified）。
            // 仅新装/重置偏好生效，存量用户已保存的值不变（设置页"外观模式"三档随时可改）。
            @"ui_theme": @"auto",
            // Task161：外观显式选择标记——用户在设置页亲手选过主题后置 YES；
            // SceneDelegate 的一次性迁移（历史默认值 dark/light → auto）只
            // 对未显式选择的设备生效，选过的永不覆盖。注册本键是
            // PLPreferences "只能读写已注册键" 规矩的硬要求（Task143 病历）。
            @"ui_theme_explicit": @NO,
            // 应用语言："system"=跟随系统，"zh-Hans"=简体中文，"en"=English
            @"app_language": @"system",
            @"multi_threaded": @NO,
            // 自定义外观颜色（hex 字符串，空串=使用默认深色毛玻璃/白色文字）
            @"text_color": @"",
            @"card_color": @"",
            // 主题强调色（hex 字符串，空串=回退到默认蓝 #429CF5，见 LauncherPreferences.m accentColor()）
            // 提供默认值避免每次访问触发 "Getter could not find preference general.accent_color" 日志
            @"accent_color": @"",
            // ★ Task334：杂项三键注册（Setter 静默丢弃族 + 日志噪音族）——
            //   thirdparty_servers：第三方登录已存服务器列表（Task129b 漏注册
            //   = 用户保存的地址每次启动全部丢失）；
            //   translation_notice_dismissed：翻译提示关闭记忆（漏注册 =
            //   每次启动重新弹）；disable_window_rotation_shim：旋转垫片
            //   逃生舱（plist-only，注册仅消 Getter 噪音，默认与回退语义逐字一致）。
            @"thirdparty_servers": [NSArray new],
            @"translation_notice_dismissed": @NO,
            @"disable_window_rotation_shim": @NO,
            // Task472：全局版本隔离默认档 isolation_default 随体系退役，注册项移除。
            // ★Task473（上游 GameSettings.versionIsolation 同构）：ZL2 版本隔离
            //   全局默认档（版本详情页三态 FOLLOW_GLOBAL 折叠此档）。
            //   ★注册位置实锚：本键物理位于本 if(global) 块的 general 字典
            //   → 真键路径 = general.versionIsolation。
            // ★Task496（用户指令："版本隔离开关默认开启（还有手动开启之后重启
            //   启动器又关闭了）"）默认值 NO → YES（用户钦定"默认开启"）。
            // ★Task499 纠偏（用户复诉"点开就被关闭"实锤闭环）：Task496 病灶
            //   判断错误——注释曾宣称"注册在 internal 子字典（真键路径 =
            //   internal.versionIsolation）"，实锚本键注册在 general 字典；
            //   Task496 把读写两侧换到 internal.versionIsolation = 换到不存在
            //   的键：Setter 静默丢弃 + Getter 恒 NO，开关从未落盘。修复 =
            //   读写两侧统一 general.versionIsolation（ZL2SettingPages ame473
            //   行 + ZL2GamePath globalIsolationDefault），注册嵌套结构不动，
            //   默认 @YES 延续；设置侧已补回读校验（写被拒当场落日志）。
            @"versionIsolation": @YES,
            // ★Task503：匿名信息收集总开关（IndieFeedback 通道；用户钦定「欢迎
            //   界面和设置要搞个关闭选项，但是默认开启」）——默认 @YES，关闭入口
            //   双面 = 欢迎⑥完成页开关（WelcomeViewController ame503 行）+
            //   设置→通用→隐私与诊断组行（ZL2SettingPages ame503 行），两处读写
            //   同键互为镜像。消费面：AmeTelemetry 启动 ping/崩溃回填发送前闸门
            //   （ame503_isEnabled；未注册/读失败回落 YES）。Task428 家法：新键
            //   必先注册（Setter 静默丢弃判例家族）。
            @"telemetry_enabled": @YES,
            // ★Task429 主控合流（工位片段注册，防 Setter 静默丢弃族）：
            //   mirror_mode：下载镜像三态（int 0=自动大陆探测/1=官方/2=手动 BMCLAPI，
            //   默认 0=Task428 存量语义原样）。读侧 PLMirrorCenter +policyForType:
            //   唯一读点，写侧 ZL2SettingPages 三态行。
            @"mirror_mode": @(0),
            //   theme_mode/custom_seed_color/custom_palette_style：主题动态取色
            //   三键（int 0=embermire/1=跟随背景/2..7=预设/8=CUSTOM；hex 种子串；
            //   int 0/1/2=自然/鲜活/柔和）。读侧 ZL2DynamicPalette，写侧
            //   ZL2ThemeCustomSheet/ZL2SettingPages 主题行。
            @"theme_mode": @(0),
            @"custom_seed_color": @"",
            @"custom_palette_style": @(0),
            //   proxy_mode/proxy_host/proxy_port：下载代理两级（int 0=关/1=HTTP/
            //   2=SOCKS5；host/port 字符串，port 运行期 1-65535 校验）。读侧
            //   PLDownloadClient +ame429_s1_* 单一事实源，写侧 ZL2SettingPages 代理行。
            @"proxy_mode": @(0),
            @"proxy_host": @"",
            @"proxy_port": @"",
            // ★Task475 主页侧边栏形态（int 0=精简侧边栏 ZL2 rail【默认】/1=转盘
            //   封面流）。读侧 ZL2HomeViewController ame477_styleIndex（★Task477-r3 rail 退役后单一读点）
            //   单一读点，写侧 ZL2SettingPages 外观进阶组 ame475_styleRow。
            @"home_sidebar_style": @(0),
        };
        [defaults[@"general"] addEntriesFromDictionary:general];

        defaults[@"java"][@"manage_runtime"] = @""; // stub
        defaults[@"debug"] = @{
            @"debug_universal_script_jit": @NO,
            @"debug_always_attached_jit": @NO,
            @"debug_skip_wait_jit": @NO,
            // Task 134：JIT 开启工具选择（auto = 原自动判定：TrollStore
            // 检测 → apple-magnifier；iOS>=17.4 → stikjit；16.7-17.3.1 →
            // sidestore）与 iOS 26 JS 脚本 JIT 开关（默认携带脚本）
            @"jit_enabler": @"auto",
            @"jit26_script_disable": @NO,
            // ★ Task342：JIT 镜像代码缓存退役自救开关（默认关零行为变化；
            //   SIGBUS@call_stub 装机实弹的自救通道，崩溃弹窗一键开启）
            @"mirror_codecache_disable": @NO,
            // ★Task452：启动器自身 JSC 解释器钉死逃生阀（默认关 = 钉死；
            //   议题#3 JIT26 空壳 RX 通道下插件 JIT'd 函数首取指硬崩的开机面
            //   摘除，见 main.m Task452 注记；ON = 恢复历史 JIT 行为，仅诊断
            //   对照用）
            @"plugin_jit_allow": @NO,
            @"debug_hide_home_indicator": @NO,
            // Task 129g：同 hidden_sidebar——model 推导，避免求值时机依赖。
            @"debug_ipad_ui": @([[[UIDevice currentDevice].model lowercaseString] containsString:@"ipad"]),
            @"debug_auto_correction": @YES,
            @"debug_show_layout_bounds": @NO,
            @"debug_show_layout_overlap": @NO,
            // ★ Task334：plist-only 逃生舱两键注册（仅消 Getter 噪音；默认
            //   与读侧回退语义逐字一致，注册不改变行为）。
            @"ame259_quic_guard": @NO,
            @"ame280_kw_batch": @NO
        }.mutableCopy;
        defaults[@"warnings"] = @{
            @"local_warn": @YES,
            @"mem_warn": @YES,
            @"auto_ram_warn": @YES,
            @"limited_ram_warn": @YES
        }.mutableCopy;
        // TODO: isolate this or add account picker into profile editor(?)
        defaults[@"internal"][@"selected_account"] = @"";
    }

    return defaults;
}

+ (id)getPreference:(NSString *)key from:(NSDictionary *)pref {
    for (NSDictionary *section in pref.allValues) {
        if ([section isKindOfClass:NSDictionary.class] && section[key]) {
            return section[key];
        }
    }
    return nil;
}

+ (id)getOldLayoutPreference:(NSString *)key from:(NSDictionary *)pref {
    // Find preference in the root dictionary first
    if (pref[key]) {
        return pref[key];
    }
    // Find preference in subdictionaries
    id value = [self getPreference:key from:pref];
    if (!value) {
        NSLog(@"[PLPreferences] Migrator could not find preference %@", key);
    }
    return value;
}

- (id)initWithGlobalPath:(NSString *)path {
    self = [super init];
    self.globalPath = path;
    self.globalPref = [NSMutableDictionary dictionaryWithContentsOfFile:path];
    [self saveGlobalPref];
    return self;
}

- (id)initWithAutomaticMigrator {
    self = [super init];
    self.globalPath = [@(getenv("POJAV_HOME")) stringByAppendingPathComponent:@"launcher_preferences_v2.plist"];
    NSMutableDictionary *pref = [NSMutableDictionary dictionaryWithContentsOfFile:self.globalPath];

    NSString *oldPath = [@(getenv("POJAV_HOME")) stringByAppendingPathComponent:@"launcher_preferences.plist"];
    NSMutableDictionary *oldPref = [NSMutableDictionary dictionaryWithContentsOfFile:oldPath];

    if (pref || !oldPref[@"env_vars"]) {
        // Initialize or load existing v2 layout
        self.globalPref = pref;
    } else {
        NSDebugLog(@"[PLPreferences] Migrating to %@", self.globalPath.lastPathComponent);
        // Perform migration from v1 layout
        self.globalPref = [NSMutableDictionary new];
        for (NSString *section in self.globalPref.allKeys) {
            for (NSString *key in self.globalPref[section].allKeys) {
                id value = [PLPreferences getOldLayoutPreference:key from:oldPref];
                if (value) {
                    self.globalPref[section][key] = value;
                }
            }
        }
    }

    [self saveGlobalPref];
    return self;
}

// ★ Task366：注册键路径枚举（递归走嵌套字典；global+instance 并集去重）。
// 产物形态 = getObject: 的 valueForKeyPath 寻址面（"general.ram_allocation"），
// 逐键可直接喂 getPrefObject/setPrefObject。
- (NSArray<NSString *> *)ame366_registeredDottedKeys {
    NSMutableOrderedSet<NSString *> *out = [NSMutableOrderedSet orderedSet];
    for (NSDictionary *root in @[self.globalPref ?: @{}, self.instancePref ?: @{}]) {
        [self ame366_walkKeys:root prefix:@"" into:out];
    }
    return [out array];
}

- (void)ame366_walkKeys:(NSDictionary *)dict prefix:(NSString *)prefix into:(NSMutableOrderedSet<NSString *> *)out {
    for (NSString *key in dict) {
        if (![key isKindOfClass:[NSString class]] || key.length == 0) continue;
        NSString *path = prefix.length ? [NSString stringWithFormat:@"%@.%@", prefix, key] : key;
        id value = dict[key];
        if ([value isKindOfClass:[NSDictionary class]]) {
            [self ame366_walkKeys:value prefix:path into:out];
        } else {
            [out addObject:path];
        }
    }
}

- (id)setDefaultsForPref:(NSMutableDictionary *)pref global:(BOOL)global {
    NSMutableDictionary<NSString *, NSMutableDictionary *> *defaults = [PLPreferences defaultPrefForGlobal:global];
    if (!pref) {
        NSLog(@"[PLPreferences] Initializing default values for %@ preferences", global ? @"global" : @"isolated");
        return defaults;
    }

    for (NSString *section in defaults.allKeys) {
        if (!pref[section]) {
            NSDebugLog(@"[PLPreferences] Set default values for section %@", section);
            pref[section] = defaults[section];
            continue;
        }
        // 关键修复：从 plist 加载的嵌套字典是不可变 NSDictionary（NSMutableDictionary
        // dictionaryWithContentsOfFile: 只保证顶层可变，嵌套字典仍为 NSDictionary）。
        // 如果不转为 NSMutableDictionary，后续 setValue:forKeyPath: 调用会抛出异常，
        // 导致用户修改的设置无法保存（mobileglues、video 等所有 section 均受影响）。
        if (![pref[section] isKindOfClass:[NSMutableDictionary class]]) {
            pref[section] = [pref[section] mutableCopy];
        }
        for (NSString *key in defaults[section].allKeys) {
            if (pref[section][key]) continue;
            id value = defaults[section][key];
            NSDebugLog(@"[PLPreferences] Set default vaule: %@", key, value);
            pref[section][key] = value;
        }
    }
    return pref;
}

- (void)setGlobalPref:(NSMutableDictionary *)pref {
    _globalPref = [self setDefaultsForPref:pref global:YES];
}

- (void)setInstancePref:(NSMutableDictionary *)pref {
    _instancePref = [self setDefaultsForPref:pref global:NO];
}

- (void)toggleIsolationForced:(BOOL)force {
    NSMutableDictionary *instancePref = [NSMutableDictionary dictionaryWithContentsOfFile:self.instancePath];
    if (force || [instancePref[@"internal"][@"isolated"] boolValue]) {
        NSLog(@"[PLPreferences] Using isolated preferences from %@", self.instancePath.stringByResolvingSymlinksInPath);
        self.instancePref = instancePref;
        if (!instancePref) {
            // Copy preferences from the global one
            for (NSString *section in self.instancePref) {
                for (NSString *key in self.instancePref[section].allKeys) {
                    self.instancePref[section][key] = self.globalPref[section][key];
                }
            }
        }

        // Declare that itself is isolated
        self.instancePref[@"internal"][@"isolated"] = @YES;

        [self saveInstancePref];
    } else if (self.instancePref) {
        NSLog(@"[PLPreferences] Using global preferences");
        _instancePref = nil;
    }
}

// ★ Task239（装机日志 4db827cf：全部游戏启动崩溃）：valueForKeyPath: 在
//   中间一跳落到【非字典】（标量/布尔/数组）时会对它继续 KVC 取下一键 →
//   NSUnknownKeyException 直接炸进程（Task238 的 game.gear.docked.left 踩中：
//   game→gear→docked(布尔)→left）。本类偏好键全部是"点分字典路径"语义，
//   逐跳 objectForKey: 行走 + 每跳校验 NSDictionary，等价于健康路径上的
//   valueForKeyPath:，病态路径返回 nil（= 键不存在，走 Getter/Setter
//   "could not find" 的既有回退链），从此这一整类崩溃被构造性根除
//   （Task142/143 "只能读写已注册键"家族的最后一颗雷）。
static id Ame239_SafeValueForPath(NSString *key, NSDictionary *root) {
    if (key.length == 0 || ![root isKindOfClass:[NSDictionary class]]) return nil;
    NSArray *comps = [key componentsSeparatedByString:@"."];
    if (comps.count == 0) return nil;
    id current = root;
    for (NSString *hop in comps) {
        if (![current isKindOfClass:[NSDictionary class]]) return nil;
        current = ((NSDictionary *)current)[hop];
        if (current == nil) return nil;
    }
    return current;
}

- (id)getObject:(NSString *)key {
    // Task239：安全行走替换 valueForKeyPath:（中间跳非字典 = nil，不再炸）
    id value = Ame239_SafeValueForPath(key, self.instancePref);
    if (!value) {
        value = Ame239_SafeValueForPath(key, self.globalPref);
    }
    if (!value) {
        NSLog(@"[PLPreferences] Getter could not find preference %@", key);
    }
    return value;
}

- (BOOL)setObject:(NSString *)key value:(id)value {
    // Task239：存在性检查改安全行走（原 valueForKeyPath: 会因中间跳落到
    // 布尔/标量而抛 NSUnknownKeyException——写入路径的同类崩溃源）。
    if (Ame239_SafeValueForPath(key, self.instancePref)) {
        @try {
            [self.instancePref setValue:value forKeyPath:key];
        } @catch (NSException *ame239_e) {
            NSLog(@"[PLPreferences] Task239 instance write guarded (%@: %@)", key, ame239_e.name);
            return NO;
        }
        [self saveInstancePref];
        return YES;
    } else if (Ame239_SafeValueForPath(key, self.globalPref)) {
        @try {
            [self.globalPref setValue:value forKeyPath:key];
        } @catch (NSException *ame239_e) {
            NSLog(@"[PLPreferences] Task239 global write guarded (%@: %@)", key, ame239_e.name);
            return NO;
        }
        [self saveGlobalPref];
        return YES;
    }
    NSLog(@"[PLPreferences] Setter could not find preference %@", key);
    return NO;
}

- (void)reset {
    if (self.instancePref) {
        [NSFileManager.defaultManager removeItemAtPath:self.instancePath error:nil];
        [self toggleIsolationForced:YES];
        // Only reset isolated values
        return;
    }

    self.globalPref = nil;
    [self saveGlobalPref];
}

// ★ Task347（zip 导入"数据不行"第六轮 · 一代备份设置救援）：v1 旧布局偏好
//   字典 -> v2 全局偏好字典。语义与 initWithAutomaticMigrator 迁移分支逐位
//   同构：defaults 为骨架（defaultPrefForGlobal:YES，保证 v2 读侧键面完整），
//   再按骨架键位从 v1 旧布局（根位直查 -> getPreference: 递归子字典）回填
//   旧值——defaults 没有的键不收（与启动期迁移完全同口径，避免僵尸键）。
//   消费方：DataTransferService 导入侧——备份包内 v2 脉柱空/坏时用包内
//   v1 launcher_preferences.plist 迁移恢复，老备份的设置不再二次丢失。
+ (NSMutableDictionary<NSString *, NSMutableDictionary *> *)ame347_migratedGlobalPrefsFromV1:(NSDictionary *)oldPref {
    if (![oldPref isKindOfClass:[NSDictionary class]] || oldPref.count == 0) return nil;
    NSMutableDictionary<NSString *, NSMutableDictionary *> *skeleton =
        [self defaultPrefForGlobal:YES];
    if (!skeleton) return nil;
    NSInteger ame347_filled = 0;
    for (NSString *section in skeleton.allKeys) {
        for (NSString *key in skeleton[section].allKeys) {
            id value = [self getOldLayoutPreference:key from:oldPref];
            if (value) {
                skeleton[section][key] = value;
                ame347_filled++;
            }
        }
    }
    NSLog(@"[PLPreferences] Task347: v1 prefs migrated -> v2 layout (%ld key(s) filled from legacy backup)", (long)ame347_filled);
    return skeleton;
}

- (void)saveGlobalPref {
    [self.globalPref writeToFile:self.globalPath atomically:YES];
}

- (void)saveInstancePref {
    [self.instancePref writeToFile:self.instancePath atomically:YES];
}

// 下载源管理（按类型独立持久化）
+ (NSString *)currentDownloadSourceForType:(NSString *)type {
    NSString *key = [self downloadSourceKeyForType:type];
    NSString *source = getPrefObject(key);
    return source ?: @"modrinth";
}

+ (void)setDownloadSource:(NSString *)source forType:(NSString *)type {
    NSString *key = [self downloadSourceKeyForType:type];
    setPrefObject(key, source);
}

+ (NSString *)downloadSourceKeyForType:(NSString *)type {
    if ([type isEqualToString:@"mod"]) return PREF_DOWNLOAD_SOURCE_MOD;
    if ([type isEqualToString:@"shader"]) return PREF_DOWNLOAD_SOURCE_SHADER;
    if ([type isEqualToString:@"resourcepack"]) return PREF_DOWNLOAD_SOURCE_RESOURCEPACK;
    if ([type isEqualToString:@"datapack"]) return PREF_DOWNLOAD_SOURCE_DATAPACK;
    if ([type isEqualToString:@"modpack"]) return PREF_DOWNLOAD_SOURCE_MODPACK;
    if ([type isEqualToString:@"world"]) return PREF_DOWNLOAD_SOURCE_WORLD;
    if ([type isEqualToString:@"server"]) return PREF_DOWNLOAD_SOURCE_SERVER;
    return PREF_DOWNLOAD_SOURCE_MOD;
}

// CurseForge API Key（运行时配置，覆盖编译时默认值）
+ (NSString *)curseForgeAPIKey {
    return getPrefObject(PREF_CURSEFORGE_API_KEY);
}

+ (void)setCurseForgeAPIKey:(NSString *)key {
    if (key && key.length > 0) {
        setPrefObject(PREF_CURSEFORGE_API_KEY, key);
    } else {
        // 注意：传 nil 会被 setValue:forKeyPath: 当作 remove，导致下次再写时
        // setObject:value: 因键不存在而静默失败。这里改写为空串以保留键。
        setPrefObject(PREF_CURSEFORGE_API_KEY, @"");
    }
}

// Mod 更新旧文件保留（默认 YES）
+ (BOOL)modUpdateKeepOld {
    NSNumber *value = getPrefObject(PREF_MOD_UPDATE_KEEP_OLD);
    return value ? value.boolValue : YES;
}

+ (void)setModUpdateKeepOld:(BOOL)keepOld {
    setPrefObject(PREF_MOD_UPDATE_KEEP_OLD, @(keepOld));
}

@end
