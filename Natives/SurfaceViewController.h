#import <UIKit/UIKit.h>
#import "UIKit+hook.h"

#import "customcontrols/ControlLayout.h"
#import "GameSurfaceView.h"
#import "PLLogOutputView.h"

BOOL canAppendToLog;
dispatch_group_t fatalExitGroup;

CGRect virtualMouseFrame;
CGPoint lastVirtualMousePoint;

@interface SurfaceViewController : UIViewController

@property(nonatomic) ControlLayout *ctrlView;
@property(nonatomic) GameSurfaceView* surfaceView;
@property(nonatomic) UIView *touchView;
@property UIImageView* mousePointerView;
@property(nonatomic) UIPanGestureRecognizer* scrollPanGesture;

@property(nonatomic) UIView* rootView;

- (instancetype)initWithMetadata:(NSDictionary *)metadata;
- (void)sendTouchPoint:(CGPoint)location withEvent:(int)event;
- (void)updateSavedResolution;
- (void)updateGrabState;
// ★ Task328：会话内分辨率即时生效（Navigation 菜单跨文件调用点；实现见
//   SurfaceViewController.m ame328_applyResolutionInSession:——自由窗走
//   ame328 核心重算+信箱溶解，全屏走 updateSavedResolution+Task250 强制
//   通道；返回 NO = 会话未建立回落"重启后生效"旧语义）。
//   （CI r0 教训：跨文件 selector 必须在 .h 可见，Task256 同族盲区第六例）
- (BOOL)ame328_applyResolutionInSession:(CGFloat)ame328_res;

// ★ Task338：非SDL 两段式分辨率应用的第二段（几何提交端点）。input_bridge_v3
//   泵尾（MC 消费尺寸宣告后）与 ame328 看门狗（2s 兜底）调用；主队列串行化
//   执行 updateSavedResolution 全链重算（profile resolution 键已由菜单动作
//   落盘 → 新 res 生效 + drawableSize/contentsScale 同帧翻转 + 幂等重宣告）。
- (void)ame338_commitPendingResolutionGeometry;

// ★Task495-B（问题 2："分辨率在游戏中调整之后，界面仍显示 100%"）：当前
//   生效分辨率的实时真值（整数百分比）。优先以 CAMetalLayer.drawableSize
//   对 surfaceView 点宽 × screenScale 反解（Task255 对账后的呈现面真值），
//   自由窗冻结态/真值不可读时回退信念 resolutionScale。消费面：Task339
//   分辨率面板副题+勾选档（Navigation category 跨文件调用，CI r0 教训：
//   跨文件 selector 必须在 .h 可见）、HUD RES 段真值推送。
- (NSInteger)ame495b_liveResolutionPercent;
// ★Task495-B：真值变化广播（Ame495BResolutionTruthChanged，object=NSNumber
//   百分比；内置变更检测去重）。挂在 in-session apply 完成 / Task255
//   AUTO-CORRECT / ame338 提交 / 回前台 / 朝向变化链上（updateSavedResolution
//   尾部 + 三处 ame33x 端点），HUD 与设置页回显即时跟随，不重启会话。
- (void)ame495b_broadcastResolutionTruthIfNeeded;

+ (GameSurfaceView *)surface;
+ (BOOL)isRunning;
// 获取当前显示的 SurfaceViewController 实例
// 支持作为 rootViewController 或以模态方式呈现两种情况
+ (instancetype)currentInstance;

// LogView category
@property(nonatomic) PLLogOutputView* logOutputView;

// Navigation category
@property(nonatomic) NSArray *menuArray;
// ★ Task237：游戏内菜单面板重写为自定义 UIView（原 UITableView + “往表里
// 塞玻璃层”的补丁路线退役——分层自控：底色永不清空、内容恒在磨砂之上）。
@property(nonatomic) UIView *menuView;
// ★ Task285：游戏内菜单转置容器——menuView/menuDimView 的宿主，⊥ 旋转态
//   由 ame267_rescaleViewStackToSize 与 gameMenuOverlay 同参跟转（同角
//   transform + 转置逻辑 bounds + center 对齐），菜单面板在容器内按逻辑
//   口径铺排 = 与游戏内容同向（"菜单设置不跟随方向"根修）；非 ⊥ 恒等
//   复位 + frame 铺满，全屏语义与直挂 self.view 逐字节一致。
@property(nonatomic) UIView *menuCanvas;
@property(nonatomic) UIScreenEdgePanGestureRecognizer* edgeGesture;
@property(nonatomic) UIView *gameMenuOverlay; // FCL 风格悬浮按钮 + FPS/内存显示

@end

@interface SurfaceViewController(ExternalDisplay)

- (void)switchToExternalDisplay;
- (void)switchToInternalDisplay;

@end

@interface SurfaceViewController(LogView)

- (void)viewWillTransitionToSize_LogView:(CGRect)frame;

@end

@interface SurfaceViewController(Navigation)<UIGestureRecognizerDelegate, UITableViewDataSource, UITableViewDelegate>

- (void)actionOpenNavigationMenu;
- (void)didSelectMenuItem:(int)item;
- (void)viewWillTransitionToSize_Navigation:(CGRect)frame;
// FCL 风格游戏内菜单动作
- (void)actionToggleControls;        // 隐藏/显示控制按钮
- (void)actionToggleVirtualMouse;    // 虚拟鼠标开关
- (void)actionToggleKeyboard;        // 游戏内键盘开关
- (void)actionAdjustResolution;      // 分辨率调整
- (void)actionOpenMultiplayer;       // 联机（ZeroTier）

@end
