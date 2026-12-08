#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "LauncherPreferences.h"
#import "UIKit+hook.h"
#import "utils.h"
#import "AmeFloatingMenu.h"   // ★ Task237：悬浮菜单中央路由（钩子实现所在）
#import "AmeTheme.h"   // ★ 7.0-UI-5b：Fluent 设计令牌（颜色/字体单一事实源）

__weak UIWindow *mainWindow, *externalWindow;

void swizzle(Class class, SEL originalAction, SEL swizzledAction) {
    method_exchangeImplementations(class_getInstanceMethod(class, originalAction), class_getInstanceMethod(class, swizzledAction));
}

void swizzleClass(Class class, SEL originalAction, SEL swizzledAction) {
    method_exchangeImplementations(class_getClassMethod(class, originalAction), class_getClassMethod(class, swizzledAction));
}

void swizzleUIImageMethod(SEL originalAction, SEL swizzledAction) {
    Class class = [UIImage class];
    Method originalMethod = class_getInstanceMethod(class, originalAction);
    Method swizzledMethod = class_getInstanceMethod(class, swizzledAction);
    
    if (originalMethod && swizzledMethod) {
        method_exchangeImplementations(originalMethod, swizzledMethod);
    } else {
        NSLog(@"[UIKit+hook] Warning: Could not swizzle UIImage methods (%@ and %@)", 
              NSStringFromSelector(originalAction), 
              NSStringFromSelector(swizzledAction));
    }
}

void init_hookUIKitConstructor(void) {
    // Task 129g：iPad 机型永远使用真实 Pad idiom（用户实测："iPad9 被识别成
    // 小屏幕设备，右边的新侧边栏变成小屏幕专用的简略侧边栏"）。
    // 旧逻辑无条件把 idiom 压成 Phone（除非 debug_ipad_ui），仅靠
    // PLPreferences 里 realUIIdiom==Pad 的默认值兜底——该默认值的求值时机
    // 依赖构造器顺序/历史落盘，一旦求值时 idiom 已被改写或旧版本存过 NO，
    // iPad 就永久落入 Phone 形态（弹窗变底部横条、popover 变全屏、整体
    // "小屏幕专用"观感）。UIDevice.model 不受任何 hook 影响，是最可靠的
    // 形态判据：iPad 机型直接 Pad；iPhone 保留原"解锁 iPad UI"开关语义。
    BOOL ame129g_isIPad = [[[UIDevice currentDevice].model lowercaseString]
        containsString:@"ipad"];
    UIUserInterfaceIdiom idiom;
    if (ame129g_isIPad) {
        idiom = UIUserInterfaceIdiomPad;
    } else {
        idiom = getPrefBool(@"debug.debug_ipad_ui") ? UIUserInterfaceIdiomPad : UIUserInterfaceIdiomPhone;
    }
    [UIDevice.currentDevice _setActiveUserInterfaceIdiom:idiom];
    [UIScreen.mainScreen _setUserInterfaceIdiom:idiom];
    
    swizzle(UIImageView.class, @selector(setImage:), @selector(hook_setImage:));
    if(UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPhone) {
        swizzle(UIPointerInteraction.class, @selector(_updateInteractionIsEnabled), @selector(hook__updateInteractionIsEnabled));
    }

    // ★ Task237（用户指令：“彻底重写所有悬浮菜单样式。不要使用原生
    //   UIAlertController 加魔改，也不要出现原生与液态玻璃混杂”）：
    //   Task235/236 的“UIAlertController 玻璃化”双钩子整体退役——那套
    //   方案把玻璃层塞进系统弹窗的私有视图层级，装机两轮实锤“原生与
    //   玻璃混杂”。新架构：交换 UIViewController 基类自有的
    //   presentViewController:animated:completion:（Task236 已验证该
    //   交换点在本工程可用），玻璃风格下 UIAlertController 【永不上屏】，
    //   由 AmeFloatingMenu 的全自定义液态玻璃悬浮菜单整体接管渲染
    //   （镜像失败/非玻璃风格一律零开销直透 = 原生弹窗逐字节不变）。
    //   实现见 Natives/AmeFloatingMenu.m 尾部的
    //   UIViewController(Ame237FloatingMenuRouter) 分类。
    {
        Method ame237_orig = class_getInstanceMethod([UIViewController class],
                                                      @selector(presentViewController:animated:completion:));
        Method ame237_hook = class_getInstanceMethod([UIViewController class],
                                                      @selector(ame237_hook_presentViewController:animated:completion:));
        if (ame237_orig != NULL && ame237_hook != NULL) {
            method_exchangeImplementations(ame237_orig, ame237_hook);
            NSLog(@"[AmeMenu] Task237 floating-menu router installed (glass style presents custom menus; native style passes through)");
        } else {
            NSLog(@"[AmeMenu] Task237 floating-menu router SKIPPED (base selector missing -- unexpected)");
        }
    }

    // ★ Task275（P1-b1）：dismiss 侧镜像改道钩子（与 Task237 present 钩子配对；
    //   玻璃档下源 alert 的 dismiss 打在从未上屏的对象上 = 镜像永不关 +
    //   completion 死亡，见 AmeFloatingMenu.m 路由分类注释）。
    {
        Method ame275_orig = class_getInstanceMethod([UIViewController class],
                                                      @selector(dismissViewControllerAnimated:completion:));
        Method ame275_hook = class_getInstanceMethod([UIViewController class],
                                                      @selector(ame237_hook_dismissViewControllerAnimated:completion:));
        if (ame275_orig != NULL && ame275_hook != NULL) {
            method_exchangeImplementations(ame275_orig, ame275_hook);
            NSLog(@"[AmeMenu] Task275 dismiss router installed (mirrored alert dismiss re-routed; native style passes through)");
        } else {
            NSLog(@"[AmeMenu] Task275 dismiss router SKIPPED (base selector missing -- unexpected)");
        }
    }

    // ★ Task500-B（用户钦定："全局只要有 UI 超出边界都可以上下滑动"）：
    //   全局越界自愈网 —— viewDidLayoutSubviews 交换点（Task237 present /
    //   Task275 dismiss 同址判例）：页面族在「内容超出可视高度」时自动包一层
    //   竖向 UIScrollView（幂等一次性）；自滚块/已自滚页面落 sighting 取证
    //   日志不触碰。实现与本文件尾部 UIViewController(Ame500OverflowNet) 分类配对。
    // ★ Task501-B 口径升级（Seg1BMv 复诊轮）：
    //   ① 包裹判据精化：原「高覆盖滚动容器 ≥70% 页高」整页一刀切 → 逐越界
    //      子视图自滚判定（ame500_childSelfScrolls）：越界块子树内含 ≥60% 自高
    //      且 ≥120pt 的滚动容器 = 自滚可达不动；存在任何不自滚的越界块才 wrap。
    //   ② 遮挡探针（log-only）：用户病历「上板块占满屏幕挡住下板块」= 兄弟
    //      重叠而非越界，原口径零感知 → descendant 滚动容器被 z 序更晚兄弟
    //      子树遮盖 ≥60% 时 covered-scroll sighting（页类名 + 双方几何）。
    //   ③ 页面族放宽：ZL2 前缀 → ZL2/PL 双前缀（钦定口径是"全局"；PL 家族
    //      进度页/旧页同吃，自滚判定 + 幂等 + 异常吞咽三保险不反噬）。
    {
        Method ame500_orig = class_getInstanceMethod([UIViewController class],
                                                      @selector(viewDidLayoutSubviews));
        Method ame500_hook = class_getInstanceMethod([UIViewController class],
                                                      @selector(ame500_hook_viewDidLayoutSubviews));
        if (ame500_orig != NULL && ame500_hook != NULL) {
            method_exchangeImplementations(ame500_orig, ame500_hook);
            NSLog(@"[Task500-B] global overflow self-heal net installed (ZL2/PL pages: per-child overflow wrap fallback + covered-scroll probe, Task501-B + starved-stack probe, Task502-B)");
        } else {
            NSLog(@"[Task500-B] overflow self-heal net SKIPPED (base selector missing -- unexpected)");
        }
    }

    // Add this line to swizzle the _imageWithSize: method
    swizzleUIImageMethod(NSSelectorFromString(@"_imageWithSize:"), @selector(hook_imageWithSize:));

    if (realUIIdiom == UIUserInterfaceIdiomTV) {
        if (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            // If you are about to test iPadOS idiom on tvOS, there's no better way for this
            class_setSuperclass(NSClassFromString(@"UITableConstants_Pad"), NSClassFromString(@"UITableConstants_TV"));
#pragma clang diagnostic pop
        }
        swizzle(UINavigationController.class, @selector(toolbar), @selector(hook_toolbar));
        swizzle(UINavigationController.class, @selector(setToolbar:), @selector(hook_setToolbar:));
        swizzleClass(UISwitch.class, @selector(visualElementForTraitCollection:), @selector(hook_visualElementForTraitCollection:));
   }
}

@implementation UIDevice(hook)

- (NSString *)completeOSVersion {
    return [NSString stringWithFormat:@"%@ %@ (%@)", self.systemName, self.systemVersion, self.buildVersion];
}

@end

// Patch: emulate scaleToFill for table views
@implementation UIImageView(hook)

- (BOOL)isSizeFixed {
    return [objc_getAssociatedObject(self, @selector(isSizeFixed)) boolValue];
}

- (void)setIsSizeFixed:(BOOL)fixed {
    objc_setAssociatedObject(self, @selector(isSizeFixed), @(fixed), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)hook_setImage:(UIImage *)image {
    if (self.isSizeFixed) {
        UIImage *resizedImage = [image _imageWithSize:self.frame.size];
        [self hook_setImage:resizedImage];
    } else {
        [self hook_setImage:image];
    }
}

@end

// Implementation of UIImage hook for proper sizing across iOS versions
@implementation UIImage(hook)

- (UIImage *)hook_imageWithSize:(CGSize)size {
    if (CGSizeEqualToSize(self.size, size)) {
        return self;
    }
    
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = self.scale;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size format:format];
    
    UIImage *newImage = [renderer imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull context) {
        // Calculate proper proportions
        CGFloat widthRatio = size.width / self.size.width;
        CGFloat heightRatio = size.height / self.size.height;
        CGFloat ratio = MIN(widthRatio, heightRatio);
        
        CGFloat newWidth = self.size.width * ratio;
        CGFloat newHeight = self.size.height * ratio;
        
        // Center the image
        CGFloat x = (size.width - newWidth) / 2;
        CGFloat y = (size.height - newHeight) / 2;
        
        [self drawInRect:CGRectMake(x, y, newWidth, newHeight)];
    }];
    
    return [newImage imageWithRenderingMode:self.renderingMode];
}

@end

// Patch: unimplemented get/set UIToolbar functions on tvOS
@implementation UINavigationController(hook)

- (UIToolbar *)hook_toolbar {
    UIToolbar *toolbar = objc_getAssociatedObject(self, @selector(toolbar));
    if (toolbar == nil) {
        toolbar = [[UIToolbar alloc] initWithFrame:
            CGRectMake(self.view.bounds.origin.x, self.view.bounds.size.height - 100,
            self.view.bounds.size.width, 100)];
        toolbar.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleWidth;
        toolbar.backgroundColor = [AmeTheme bgSecondary];   // 7.0-UI-5b：tvOS 伪工具栏内嵌容器底 → Fluent bg2 令牌
        objc_setAssociatedObject(self, @selector(toolbar), toolbar, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self performSelector:@selector(_configureToolbar)];
    }
    return toolbar;
}

- (void)hook_setToolbar:(UIToolbar *)toolbar {
    objc_setAssociatedObject(self, @selector(toolbar), toolbar, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@end

// Patch: UISwitch crashes if platform == tvOS
@implementation UISwitch(hook)
+ (id)hook_visualElementForTraitCollection:(UITraitCollection *)collection {
    if (collection.userInterfaceIdiom == UIUserInterfaceIdiomTV) {
        UITraitCollection *override = [UITraitCollection traitCollectionWithUserInterfaceIdiom:UIUserInterfaceIdiomPad];
        UITraitCollection *new = [UITraitCollection traitCollectionWithTraitsFromCollections:@[collection, override]];
        return [self hook_visualElementForTraitCollection:new];
    }
    return [self hook_visualElementForTraitCollection:collection];
}
@end

@implementation UITraitCollection(hook)

- (UIUserInterfaceSizeClass)horizontalSizeClass {
    return UIUserInterfaceSizeClassRegular;
}

- (UIUserInterfaceSizeClass)verticalSizeClass {
    return UIUserInterfaceSizeClassRegular;
}

@end

@implementation UIWindow(hook)

+ (UIWindow *)mainWindow {
    return mainWindow;
}

+ (UIWindow *)externalWindow {
    return externalWindow;
}

- (UIViewController *)visibleViewController {
    // 修复上游 Issue #41：防御性检查 ——
    // 如果 self 不是 UIWindow（例如 __weak 全局变量被错误指向了其他对象），
    // 直接返回 nil 而不是访问 rootViewController 触发 unrecognized selector 崩溃。
    if (![self isKindOfClass:[UIWindow class]]) {
        return nil;
    }
    UIViewController *current = self.rootViewController;
    while (current.presentedViewController) {
        if ([current.presentedViewController isKindOfClass:UIAlertController.class] || [current.presentedViewController isKindOfClass:NSClassFromString(@"UIInputWindowController")]) {
            break;
        }
        current = current.presentedViewController;
    }
    if ([current isKindOfClass:UINavigationController.class]) {
        return [(UINavigationController *)current visibleViewController];
    } else {
        return current;
    }
}

@end

// This forces the navigation bar to keep its height (44dp) in landscape
@implementation UINavigationBar(forceFullHeightInLandscape)
- (BOOL)forceFullHeightInLandscape {
    return YES;
    //UIScreen.mainScreen.traitCollection.userInterfaceIdiom == UIUserInterfaceIdiomPhone;
}
@end

// Patch: allow UIHoverGestureRecognizer on iPhone
// from TrollPad (https://github.com/khanhduytran0/TrollPad/commit/8eab1b20315e73ed7d5319ff0833564fe2819b30#diff-98dd369a9e94e4f3a4b45dc0288b6b5ec666b35eae93c9cde4375921cbb20e48)
@implementation UIPointerInteraction(hook)
- (void)hook__updateInteractionIsEnabled {
    UIView *view = self.view;
    BOOL enabled = self.enabled; // && view.traitCollection.userInterfaceIdiom == UIUserInterfaceIdiomPad
    if([self respondsToSelector:@selector(drivers)]) {
        for(id<_UIPointerInteractionDriver> driver in self.drivers) {
            driver.view = enabled ? view : nil;
        }
    } else {
        self.driver.view = enabled ? view : nil;
    }
    // to keep it fast, ivar offset is cached for later direct access
    static ptrdiff_t ivarOff = 0;
    if(!ivarOff) {
        ivarOff = ivar_getOffset(class_getInstanceVariable(self.class, "_observingPresentationNotification"));
    }

    BOOL *observingPresentationNotification = (BOOL *)((uint64_t)(__bridge void *)self + ivarOff);
    if(!enabled && *observingPresentationNotification) {
        [NSNotificationCenter.defaultCenter removeObserver:self name:UIPresentationControllerPresentationTransitionWillBeginNotification object:nil];
        *observingPresentationNotification = NO;
    }
}
@end

UIViewController* currentVC() {
    UIWindow *window = UIWindow.mainWindow;
    if (!window) return nil;
    return window.visibleViewController;
}

// Task237：Task235/236 的 UIAlertController(Ame235GlassAlert) 与
// UIViewController(Ame236GlassPresent) 两个魔改分类已随本轮“悬浮菜单
// 彻底重写”整体退役（玻璃化改由 Natives/AmeFloatingMenu.m 的全自定义
// 液态玻璃悬浮菜单整体接管，原生弹窗在玻璃风格下永不上屏）。

#pragma mark - ★Task500-B：全局越界自愈网（vertical wrap fallback）

// 用户钦定："我们能不能全局只要有UI超出边界都可以上下滑动"。
// 设计（与 Task495/496 逐页手术互补的最后一道兜底网；★Task501-B 口径升级）：
//   - 触发口径：ZL2/PL 页面族 + view.window 在场 + 直接子视图几何相对
//     self.view.bounds 竖向越界 > 24pt（连续两轮布局确认，防转场/瞬时态
//     误判）+ 逐越界子视图自滚判定：越界块自身子树内含 ≥60% 自高（且
//     ≥120pt）的滚动容器 = 自滚可达不动；存在任何不自滚的越界块才整页
//     wrap（越界块获得滚动宿主，自滚块随迁 child/child 约束保形）。
//   - 动作：把直接子视图整体迁入新建 UIScrollView 的 content 并按快照
//     重建 root 级约束（root/根 guide → contentLayoutGuide，child →
//     content，child-child 保持原属性/关系/倍率/常量）；幂等（associated
//     object 一次性标记，包过不再碰）；滚动宿主钉 safeArea 四边。
//   - 遮挡探针（log-only）：descendant 滚动容器（≥120pt）被 z 序更晚的
//     兄弟子树遮盖 ≥60% = 「上板块挡住下板块」病历形态 → covered-scroll
//     sighting（页类名 + 双方几何 + 遮盖率）一次取证；wrap 不解遮挡
//     （重叠约束迁入 content 依旧重叠），结构修复留逐页轮次。
//   - 饿死探针（log-only，★Task502-B）：「胖块不出界、兄弟被挤死」形态——
//     头卡类视图无自高约束时引擎把它拉满整屏（仍在 bounds 内 = 越界口径
//     零感知），钉在胖块底+安全区底之间的兄弟被压成 ~0pt。胖块（≥85% 页
//     高、自身非滚动、完整在界内）+ 可见饿死兄弟（<24pt 的滚动容器或带
//     子视图容器；发丝线/纯占位豁免）→ starved-stack sighting 一次取证，
//     结构修复留逐页 hug 手术（通用动作无法替任意视图定 hug 边界，同
//     遮挡探针口径）。
//   - 已自滚页面（全部越界块自滚）落一次 sighting 取证日志（逐块类名 +
//     frame + 自滚判定 = "哪页哪块不可达"的官方台账）。
//   - 门控代价：未触发页每轮布局仅付 isViewLoaded/window/缓存类查/直接
//     子视图 frame 求和（O(直接子视图数)）；递归滚动容器扫描只在越界时
//     才发生。系统 VC 等非 ZL2/PL 类零触碰。
static void *kAme500WrappedKey = &kAme500WrappedKey;
static void *kAme500ArmedKey = &kAme500ArmedKey;
static void *kAme502ArmedKey = &kAme502ArmedKey;   // ★Task502-B 饿死探针独立轮次计数（首布局跳过防转场瞬时帧）
static NSMutableSet<NSString *> *ame500_sightedClasses = nil;
static NSMutableSet<NSString *> *ame500_coverSighted = nil;
static NSMutableSet<NSString *> *ame500_starveSighted = nil;   // ★Task502-B 饿死探针台账（每页类一次）
// ★Task500-r1：Class 作键不能挂轻量泛型（CI smoke 语法腿实锤：
//   "type argument '__unsafe_unretained Class *' is neither an Objective-C
//   object nor a block type"）——退回裸容器，键值纪律由注释与本门执法。
static NSMutableDictionary *ame500_classEligibility = nil;   // Class -> @(BOOL)

static BOOL ame500_classEligible(UIViewController *vc) {
    Class cls = [vc class];
    NSNumber *cached = ame500_classEligibility[cls];
    if (cached != nil) return cached.boolValue;
    BOOL eligible = NO;
    // ★Task501-B：页面族放宽 ZL2 → ZL2/PL（钦定口径"全局"）；页面自身就是
    // 滚动容器（UITable/Collection 直挂）的一律不算（自滚语义已存在）
    NSString *name = NSStringFromClass(cls);
    if (([name hasPrefix:@"ZL2"] || [name hasPrefix:@"PL"])
            && ![vc.view isKindOfClass:[UIScrollView class]]) {
        eligible = YES;
    }
    if (ame500_classEligibility == nil) ame500_classEligibility = [NSMutableDictionary dictionary];
    ame500_classEligibility[cls] = @(eligible);
    return eligible;
}

// ★Task501-B ①逐块自滚判定：child 子树内存在「高度 ≥ 60% child 自高且
// ≥120pt」的滚动容器 = 该块自身有承载滚动的手段（内容可达），不动。
static BOOL ame500_childSelfScrolls(UIView *child) {
    CGFloat need = child.frame.size.height * 0.6;
    if (need < 120.0) need = 120.0;
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithArray:child.subviews];
    while (queue.count > 0) {
        UIView *v = queue.firstObject;
        [queue removeObjectAtIndex:0];
        if ([v isKindOfClass:[UIScrollView class]]
                && v.frame.size.height > 0
                && v.frame.size.height >= need) {
            return YES;
        }
        [queue addObjectsFromArray:v.subviews];
    }
    return NO;
}

// root 级约束迁移映射（见 ame500_wrapIntoVerticalScroll 内联实现）：
// root 边缘 / 根 guide（safeArea、pageGuide 等）/ nil → contentLayoutGuide
//（sv 钉 safeArea，contentLG 与 safeArea 原点重合，safeArea 语义保形；
// pageGuide 的 ≤1120 收敛在自愈形态放宽为全宽——兜底网只服务越界页，
// 可达性优先）；迁移 child 与其它在册视图一律保持原 item（child-child
// 同视图对原样保形）；toItem nil（常量尺寸约束）保持 nil + notAnAttribute。

static void ame500_wrapIntoVerticalScroll(UIViewController *vc, CGFloat overflow) {
    UIView *root = vc.view;
    NSArray<UIView *> *children = [root.subviews copy];
    if (children.count == 0) return;

    // 快照 root 直接持有的、涉及任一迁移子视图的约束（child-child /
    // child-root / child-guide / child-深代子孙——凡端点含迁移 child 一律
    // 捕获：子视图迁移后原约束被 UIKit 解除，深代对端随所在子树同迁，
    // 重建后仍共享 content 祖先 = 合法）；child 子树内部约束随子树整体
    // 迁移零变动
    NSMutableArray<NSLayoutConstraint *> *snapshot = [NSMutableArray array];
    for (NSLayoutConstraint *c in root.constraints) {
        id f = c.firstItem, s = c.secondItem;
        BOOL fMoved = (f && [children containsObject:f] && ![f isKindOfClass:[UILayoutGuide class]]);
        BOOL sMoved = (s && [children containsObject:s] && ![s isKindOfClass:[UILayoutGuide class]]);
        if (fMoved || sMoved) [snapshot addObject:c];
    }

    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:root.bounds];
    sv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    sv.backgroundColor = [UIColor clearColor];
    sv.alwaysBounceVertical = YES;
    sv.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    sv.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *content = [[UIView alloc] init];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:sv];
    [sv addSubview:content];

    for (UIView *ch in children) {
        [content addSubview:ch];   // 原涉及 child 的 root 级约束随迁移自动解除
    }

    UILayoutGuide *clg = sv.contentLayoutGuide;
    UILayoutGuide *flg = sv.frameLayoutGuide;
    for (NSLayoutConstraint *c in snapshot) {
        // 端点映射：root 边缘 / 根 guide（safeArea、pageGuide 等）/ nil →
        // contentLayoutGuide（sv 钉 safeArea，contentLG 与 safeArea 原点重合，
        // safeArea 语义保形；pageGuide 的 ≤1120 收敛在自愈形态放宽为全宽）；
        // 迁移 child 与其它在册视图一律保持原 item（child-child 同视图对
        // 原样保形；对端深代子孙随子树同迁仍在 content 子树内 = 合法）。
        // toItem == nil（常量尺寸约束）必须保持 nil + notAnAttribute，
        // 否则 constraintWithItem 抛 NSInvalidArgumentException。
        id f = c.firstItem, s = c.secondItem;
        BOOL fOuter = (f == nil) || (f == root) || [f isKindOfClass:[UILayoutGuide class]];
        BOOL sOuter = (s == nil) || (s == root) || [s isKindOfClass:[UILayoutGuide class]];
        id nf = fOuter ? (id)clg : f;
        id ns = sOuter ? (id)clg : s;
        NSLayoutConstraint *nc;
        if (c.secondItem == nil || c.secondAttribute == NSLayoutAttributeNotAnAttribute) {
            nc = [NSLayoutConstraint constraintWithItem:nf
                                             attribute:c.firstAttribute
                                             relatedBy:c.relation
                                                toItem:nil
                                             attribute:NSLayoutAttributeNotAnAttribute
                                             multiplier:c.multiplier
                                               constant:c.constant];
        } else {
            nc = [NSLayoutConstraint constraintWithItem:nf
                                             attribute:c.firstAttribute
                                             relatedBy:c.relation
                                                toItem:ns
                                             attribute:c.secondAttribute
                                             multiplier:c.multiplier
                                               constant:c.constant];
        }
        nc.priority = c.priority;
        nc.active = YES;
    }
    [NSLayoutConstraint activateConstraints:@[
        [sv.topAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.topAnchor],
        [sv.leadingAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.leadingAnchor],
        [sv.trailingAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.trailingAnchor],
        [sv.bottomAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.bottomAnchor],
        [content.topAnchor constraintEqualToAnchor:clg.topAnchor],
        [content.bottomAnchor constraintEqualToAnchor:clg.bottomAnchor],
        [content.leadingAnchor constraintEqualToAnchor:clg.leadingAnchor],
        [content.widthAnchor constraintEqualToAnchor:flg.widthAnchor],
    ]];
    objc_setAssociatedObject(vc, &kAme500WrappedKey, sv, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSLog(@"[Task500-B] overflow self-heal: %@ wrapped into vertical scroll (children=%lu constraints=%lu overflow=%.0fpt)",
          NSStringFromClass([vc class]), (unsigned long)children.count,
          (unsigned long)snapshot.count, overflow);
}

// ★Task501-B ②遮挡探针（log-only）：descendant 滚动容器（≥120pt、可见）
// 被 z 序更晚的兄弟子树遮盖 ≥60% = 用户病历「上板块没自适应占满屏幕挡住
// 下板块」形态 —— 兄弟重叠不产生越界，原口径零感知；wrap 不解遮挡（重叠
// 约束迁入 content 依旧重叠），故只落 covered-scroll sighting 取证
// （页类名 + 滚动容器几何 + 遮盖者几何 + 遮盖率），结构修复留逐页轮次。
// 每页类一次；命中过即静默，BFS + convertRect 代价只在未取证页付。
static void ame500_coverProbe(UIViewController *vc, UIView *root) {
    NSString *pageName = NSStringFromClass([vc class]);
    if (ame500_coverSighted != nil && [ame500_coverSighted containsObject:pageName]) return;
    // 收集可见 descendant 滚动容器（BFS）
    NSMutableArray<UIView *> *scrolls = [NSMutableArray array];
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithArray:root.subviews];
    while (queue.count > 0) {
        UIView *v = queue.firstObject;
        [queue removeObjectAtIndex:0];
        if ([v isKindOfClass:[UIScrollView class]] && !v.hidden && v.alpha > 0.01
                && v.frame.size.height >= 120.0) {
            [scrolls addObject:v];
        }
        [queue addObjectsFromArray:v.subviews];
    }
    if (scrolls.count == 0) return;
    NSArray<UIView *> *subs = root.subviews;
    for (UIView *sc in scrolls) {
        CGRect sr = [sc convertRect:sc.bounds toView:root];
        if (sr.size.height < 120.0 || sr.size.width <= 0) continue;
        // sc 所在的直接子分支（root.subviews 索引 = z 序）
        UIView *branch = sc;
        while (branch.superview != nil && branch.superview != root) branch = branch.superview;
        NSUInteger brIdx = [subs indexOfObject:branch];
        if (brIdx == NSNotFound) continue;
        for (UIView *sib in subs) {
            NSUInteger sibIdx = [subs indexOfObject:sib];
            if (sibIdx == NSNotFound || sibIdx <= brIdx) continue;   // 只认更晚（更高层）兄弟
            if (sib.hidden || sib.alpha <= 0.01) continue;
            // 同一子树（sc 在 sib 子树内）= 包含关系非遮挡
            UIView *a = sc;
            BOOL sameTree = NO;
            while (a != nil) { if (a == sib) { sameTree = YES; break; } a = a.superview; }
            if (sameTree) continue;
            CGRect inter = CGRectIntersection(sr, sib.frame);
            CGFloat selfArea = sr.size.width * sr.size.height;
            CGFloat cov = (selfArea > 0) ? (inter.size.width * inter.size.height) / selfArea : 0;
            if (cov < 0.6) continue;
            if (ame500_coverSighted == nil) ame500_coverSighted = [NSMutableSet set];
            [ame500_coverSighted addObject:pageName];
            NSLog(@"[Task501-B] covered-scroll sighted: %@ scroll=(y=%.0f h=%.0f w=%.0f) covered %.0f%% by sibling %@=(y=%.0f h=%.0f) -- lower block unreachable, per-page surgery needed",
                  pageName, sr.origin.y, sr.size.height, sr.size.width, cov * 100.0,
                  NSStringFromClass([sib class]), sib.frame.origin.y, sib.frame.size.height);
            return;
        }
    }
}

// ★Task502-B ③饿死探针（log-only）：「胖块不出界、兄弟被挤死」形态。
// IMG_0854 / mclo.gs/Zp77dRj 病历实锚：ZL2VersionDetailViewController 头卡
//（top/leading/trailing 钉死 + 内容仅一条 ≤ 下限不等式，自高悬空）被引擎整
// 屏拉满——仍在 bounds 内，越界口径（Task500-B）与遮挡口径（Task501-B：
// 滚动容器 ≥120pt 才认）双双零感知，左轨滚动区被压成 ~0pt 全灭且零日志。
// 判据：胖块 ≥85% 页高、自身非滚动容器、完整在界内（越界形态归 Task500-B
// 管辖）；饿死兄弟 <24pt 且（是滚动容器 或 带子视图）——发丝分隔线/纯占位
// UIView 豁免。只落 starved-stack sighting 取证（页类名 + 双方几何），wrap
// 不解饿死（迁移不改胖块自高），hug 结构修复留逐页手术；每页类一次，独立
// 轮次计数跳过首布局瞬时态。
static void ame500_starveProbe(UIViewController *vc, UIView *root) {
    NSString *pageName = NSStringFromClass([vc class]);
    if (ame500_starveSighted != nil && [ame500_starveSighted containsObject:pageName]) return;
    CGFloat h = root.bounds.size.height;
    if (h <= 0) return;
    UIView *fat = nil;
    for (UIView *sub in root.subviews) {
        if (sub.hidden || sub.alpha <= 0.01) continue;
        if ([sub isKindOfClass:[UIScrollView class]]) continue;   // 满屏自滚块合法形态
        if (sub.frame.size.height < h * 0.85) continue;
        if (sub.frame.origin.y < -24
                || sub.frame.origin.y + sub.frame.size.height > h + 24) continue;  // 越界归 Task500-B
        fat = sub;
        break;
    }
    if (fat == nil) return;
    UIView *starved = nil;
    for (UIView *sub in root.subviews) {
        if (sub == fat || sub.hidden || sub.alpha <= 0.01) continue;
        if (sub.frame.size.height >= 24.0) continue;
        if (![sub isKindOfClass:[UIScrollView class]] && sub.subviews.count == 0) continue;
        starved = sub;
        break;
    }
    if (starved == nil) return;
    if (ame500_starveSighted == nil) ame500_starveSighted = [NSMutableSet set];
    [ame500_starveSighted addObject:pageName];
    NSLog(@"[Task502-B] starved-stack sighted: %@ fat=%@=(y=%.0f h=%.0f %.0f%%page) starved=%@=(h=%.0f subs=%lu) -- big block fills page in-bounds, sibling crushed; per-page hug surgery needed",
          pageName, NSStringFromClass([fat class]), fat.frame.origin.y, fat.frame.size.height,
          fat.frame.size.height / h * 100.0,
          NSStringFromClass([starved class]), starved.frame.size.height,
          (unsigned long)starved.subviews.count);
}

static void ame500_layoutCheck(UIViewController *vc) {
    if (!vc.isViewLoaded) return;
    UIView *root = vc.view;
    if (root.window == nil) return;
    CGFloat h = root.bounds.size.height, w = root.bounds.size.width;
    if (h <= 0 || w <= 0 || root.subviews.count == 0) return;
    if (objc_getAssociatedObject(vc, &kAme500WrappedKey) != nil) return;
    if (!ame500_classEligible(vc)) return;

    // ★Task501-B ②遮挡探针（log-only，覆盖「上板块挡住下板块」零越界形态）
    ame500_coverProbe(vc, root);

    // ★Task502-B ③饿死探针（log-only）：胖块不出界+兄弟被挤死形态；独立轮次
    // 计数跳过首布局（转场/瞬时零帧不取证）
    NSInteger armed502 = [objc_getAssociatedObject(vc, &kAme502ArmedKey) integerValue];
    objc_setAssociatedObject(vc, &kAme502ArmedKey, @(armed502 + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (armed502 >= 1) ame500_starveProbe(vc, root);

    // ★Task501-B ①逐越界子视图判定（原整页一刀切口径退役）
    NSMutableArray<UIView *> *overflowing = [NSMutableArray array];
    CGFloat overflow = 0;
    for (UIView *sub in root.subviews) {
        CGFloat below = (sub.frame.origin.y + sub.frame.size.height) - h;
        CGFloat above = -sub.frame.origin.y;
        if (below > overflow) overflow = below;
        if (above > overflow) overflow = above;
        if (below > 24 || above > 24) [overflowing addObject:sub];
    }
    if (overflowing.count == 0) {
        objc_setAssociatedObject(vc, &kAme500ArmedKey, @0, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    // 连续两轮越界才动手（首轮可能是转场/键盘等瞬时布局态）
    NSInteger armed = [objc_getAssociatedObject(vc, &kAme500ArmedKey) integerValue];
    if (armed < 1) {
        objc_setAssociatedObject(vc, &kAme500ArmedKey, @(armed + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    // 逐块自滚判定 + 逐块取证（类名 + frame + 自滚判定 = 哪页哪块不可达的官方台账）
    BOOL allSelfScroll = YES;
    NSMutableString *detail = [NSMutableString string];
    for (UIView *sub in overflowing) {
        BOOL selfScroll = ame500_childSelfScrolls(sub);
        if (!selfScroll) allSelfScroll = NO;
        [detail appendFormat:@"%@(y=%.0f h=%.0f ov=%@) ", NSStringFromClass([sub class]),
              sub.frame.origin.y, sub.frame.size.height,
              selfScroll ? @"self-scroll" : @"NO-scroll"];
    }
    if (allSelfScroll) {
        if (ame500_sightedClasses == nil) ame500_sightedClasses = [NSMutableSet set];
        NSString *name = NSStringFromClass([vc class]);
        if (![ame500_sightedClasses containsObject:name]) {
            [ame500_sightedClasses addObject:name];
            NSLog(@"[Task500-B] overflow sighted (self-scrolling children only, net skipped): %@ overflow=%.0fpt children: %@-- page owns scroll containers; structural fix needed if content unreachable",
                  name, overflow, detail);
        }
        return;
    }
    ame500_wrapIntoVerticalScroll(vc, overflow);
}

@interface UIViewController (Ame500OverflowNet)
- (void)ame500_hook_viewDidLayoutSubviews;
@end

@implementation UIViewController (Ame500OverflowNet)

- (void)ame500_hook_viewDidLayoutSubviews {
    // method_exchangeImplementations 交换后此处调用同名 selector = 原实现
    [self ame500_hook_viewDidLayoutSubviews];
    @try {
        ame500_layoutCheck(self);
    } @catch (NSException *ignored) {
        // 自愈网绝不反噬页面：任何异常吞掉，下一轮布局自然重试
    }
}

@end
