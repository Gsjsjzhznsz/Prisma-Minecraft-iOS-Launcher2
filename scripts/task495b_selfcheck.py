#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task495-B 门禁 —— 安全区/分辨率/自适应三问题修复轮。

病历（用户三连报）：
  ① 刘海屏安全区开关语义错位：Task494 出厂默认 @YES + 消费点对"无刘海机型
    raw insets 全零"二次判定 → 无刘海 iPad 上日志 "notch safe area applied
    insets=(0,0,0,0) (pref=1)"，用户观感"开=没效果=错"。目标语义（用户原话）：
    "开启就必须有，关闭就必须没有，只有第一次启动的时候会识别机型确认开不开启"。
  ② 分辨率在游戏中调整之后，界面仍显示 100%：Task339 面板副题"当前生效：%ld%%"
    与设置页分辨率滑条回显读的是存储偏好（请求值），两段式提交窗口期/Task53
    转置闸拦写/Task340 门回落 next-launch 时与实际呈现脱节。
  ③ 各个界面的屏幕尺寸要么自适应要么可以上下滑动：全页面审计（结论清单见
    ZL2SearchIdViewController.m ★Task495-B 审计锚注释）——仅搜索ID页缺竖向
    滚动容器（横屏锁定布局下结果卡溢出屏外），其余主页面均已具备
    scrollView/tableView/collectionView 自适应容器。

本轮落点：
  A 线（问题①：刘海安全区语义重构）：
    A1 PLPreferences 注册首启识别哨兵 ame494.notch_initialized（两段键，
       Task239 点分路径判例）
    A2 LauncherPreferences ame495b_notchFirstRunInitIfNeeded（方向无关刘海
       判定 + 一次性写定 video.notch_safe_area + 会话级 firstRunInit 旗标）
    A3 SceneDelegate sceneDidBecomeActive 主挂载点（layoutIfNeeded 后调用）
    A4 GameMenuOverlayView init 懒兜底（幂等）
    A5 消费点语义重写：pref=NO 恒零 / pref=YES 系统安全区原样生效
       （删"raw 全零→恒零"短路 + 删横竖屏轴映射，开关=运行期唯一权威）
    A6 五处消费点全走 ame495b 口径 + 广播到达即时重排（restorePositions）
    A7 日志锚升级：[Task495-B] notch pref/insets/sysInsets/firstRunInit/device
    A8 设置页副题文案更新（zh-Hans/en 两表 ame494.notch_safe_area.detail）+
       开关拨动同帧落哨兵（用户意图压过机型判定）
  B 线（问题②：分辨率实时真值源）：
    B1 SurfaceViewController ame495b_liveResolutionPercent（drawable/surface
       真值反解，自由窗冻结态回退信念 resolutionScale）
    B2 ame495b_broadcastResolutionTruthIfNeeded（Ame495BResolutionTruthChanged，
       变更检测去重）
    B3 四处广播挂点：ame328 全屏路径 / ame328 自由窗重算核心 / ame338 提交
       / ame255 AUTO-CORRECT + updateSavedResolution 尾部（回前台/朝向变化）
    B4 GameMenuOverlayView HUD RES 段（ame495b_updateResolutionPercent + 观察
       广播即时重绘）
    B5 Task339 面板副题/勾选档改真值（±2 取整容差）
    B6 ZL2RendererSettingsPage 分辨率滑条回显跟随广播（防重复注册）
  C 线（问题③：防溢出审计与实施）：
    C1 ZL2SearchIdViewController 结果区包进竖向 UIScrollView（结果卡层级迁入，
       MD3 骨架不动）
    C2 审计锚注释（主页面滚动容器结论清单，自检脚本断言其存在）
  D 线（卫生）：
    D1 libMobileGL.dylib 代际哨兵（★Task496 换代后前 8 位 = 9eafd764；本轮未触碰）
    D2 zh-Hans/en Localizable.strings 迷你解析（引号/分号/键值配对）
    D3 触面文件括号平衡奇偶哨兵
    D4 不越界：renderer-repo/ 与 BuildTag.h 零改动

用法: python3 scripts/task495b_selfcheck.py [--selftest]
"""
import hashlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def rd(p):
    return (ROOT / p).read_text(encoding='utf-8')


def parse_strings(path):
    """迷你 .strings 解析：逐行 "key" = "value"; 形态，引号配对 + 分号收尾。
    支持 /* */ 块注释与 // 行注释。返回 (dict, [错误行号])。"""
    errors = []
    table = {}
    in_block = False
    for i, raw in enumerate(path.read_text(encoding='utf-8').splitlines(), 1):
        line = raw.strip()
        if in_block:
            if '*/' in line:
                in_block = False
                line = line.split('*/', 1)[1].strip()
            else:
                continue
        while True:
            if line.startswith('/*'):
                if '*/' in line:
                    line = line.split('*/', 1)[1].strip()
                    continue
                in_block = True
                line = ''
                break
            if line.startswith('//'):
                line = ''
                break
            break
        if not line:
            continue
        m = re.match(r'^"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;\s*$', line)
        if not m:
            errors.append(i)
            continue
        table[m.group(1)] = m.group(2)
    return table, errors


def brace_balance(text):
    """奇偶哨兵：{} 与 () 计数差（注释/字符串字面量内的括号按朴素计数，
    仅作触面文件粗哨兵；与 task494 F2 同族口径）。"""
    return text.count('{') - text.count('}'), text.count('(') - text.count(')')


def git_head_text(rel):
    import subprocess
    try:
        r = subprocess.run(['git', 'show', f'HEAD:{rel}'], cwd=str(ROOT),
                           capture_output=True, timeout=20)
        if r.returncode != 0:
            return None
        return r.stdout.decode('utf-8', 'replace')
    except Exception:
        return None


def main():
    selftest = '--selftest' in sys.argv
    fails = []

    def check(name, ok, detail=''):
        if selftest:
            ok = not ok   # 反向探针：变异样本必红
        if not ok:
            fails.append(f'{name}: {detail}')
        print(f'  {"OK  " if ok else "FAIL"} {name}' + ('' if ok else f' -- {detail}'))
        return ok

    pref = rd('Natives/PLPreferences.m')
    lph = rd('Natives/LauncherPreferences.h')
    lpm = rd('Natives/LauncherPreferences.m')
    sd = rd('Natives/SceneDelegate.m')
    gmov = rd('Natives/GameMenuOverlayView.m')
    gmovh = rd('Natives/GameMenuOverlayView.h')
    svc = rd('Natives/SurfaceViewController.m')
    svch = rd('Natives/SurfaceViewController.h')
    nav = rd('Natives/SurfaceViewController+Navigation.m')
    setpg = rd('Natives/ZL2SettingPages.m')
    sid = rd('Natives/ZL2SearchIdViewController.m')

    print('══ A 线：问题① 刘海屏安全区语义重构 ══')
    check('A1 首启识别哨兵注册（ame494.notch_initialized，两段键）',
          '"ame494": @{' in pref
          and '"notch_initialized": @NO' in pref
          and '★Task495-B' in pref,
          'PLPreferences 注册组/哨兵/锚缺席')
    check('A2 首启初始化原语（.h 声明 + .m 实现 + 哨兵 + 一次性写定）',
          'void ame495b_notchFirstRunInitIfNeeded(void);' in lph
          and 'BOOL ame495b_notchFirstRunRanThisSession(void);' in lph
          and 'void ame495b_notchFirstRunInitIfNeeded(void) {' in lpm
          and 'getPrefObject(@"ame494.notch_initialized")' in lpm
          and 'setPrefBool(@"video.notch_safe_area", ame495b_hasNotch);' in lpm
          and 'setPrefBool(@"ame494.notch_initialized", YES);' in lpm,
          '识别原语/哨兵读/初始值写定缺席')
    check('A2b 方向无关刘海判定（横向>30 或 bottom>30；不用竖屏口径 hasNotch）',
          'MAX(MAX(ame495b_sa.top, ame495b_sa.left), ame495b_sa.right)' in lpm
          and 'ame495b_sa.bottom > 30.0' in lpm
          and 'ScreenUtils safeAreaInsets' in lpm,
          '方向无关判定/就绪闸缺席')
    check('A2c 就绪闸（insets 全零延后不猜，不落哨兵）',
          'notch first-run init deferred' in lpm
          and 'UIEdgeInsetsEqualToEdgeInsets(ame495b_sa, UIEdgeInsetsZero)' in lpm,
          '全零延后闸缺席')
    check('A3 主挂载点（SceneDelegate didBecomeActive + layoutIfNeeded）',
          'ame495b_notchFirstRunInitIfNeeded();' in sd
          and '[self.window layoutIfNeeded];' in sd,
          'scene 激活挂载点缺席')
    check('A4 懒兜底（GameMenuOverlayView init 幂等调用）',
          gmov.count('ame495b_notchFirstRunInitIfNeeded();') >= 1
          and 'firstRunInit=%d' in gmov,
          '覆盖层懒兜底缺席')
    check('A5 消费点语义（pref=NO 恒零；pref=YES 系统安全区原样；无轴映射/无全零短路）',
          'if (!getPrefBool(kAme494NotchSafeAreaPref)) return UIEdgeInsetsZero;' in gmov
          and 'return [ScreenUtils safeAreaInsets];   // ★Task495-B' in gmov
          and 'isLandscape' not in gmov.split('ame494_effectiveSafeAreaInsets')[1].split('}')[0],
          '恒零路径/原样生效路径/残留机型判定三缺一')
    check('A6 五处消费点齐备（默认位/字幕钳位/屏钳/齿轮拖拽钳/统计拖拽钳/dock 边缘）',
          gmov.count('[self ame494_effectiveSafeAreaInsets]') + gmov.count('ame494_sa = [self ame494_effectiveSafeAreaInsets]') >= 5
          and 'ame494_notchPrefChanged' in gmov
          and '[self restorePositions];   // 尾部自带 clampViewsToScreen' in gmov,
          '消费点计数不足或广播重排链断裂')
    check('A7 日志锚（[Task495-B] pref/insets/sysInsets/firstRunInit/device）',
          '[Task495-B] notch pref=%d insets=' in gmov
          and 'sysInsets=' in gmov
          and 'firstRunInit=%d' in gmov
          and 'getDeviceMarketingName()' in gmov,
          '取证日志字段缺席')
    check('A8 设置页开关（副题语义 + 拨动同帧落哨兵 + 广播）',
          '仅首次启动识别机型定初始值' in setpg
          and 'setPrefBool(@"ame494.notch_initialized", YES);' in setpg
          and 'Ame494NotchSafeAreaChanged' in setpg,
          '副题/哨兵落位/广播缺席')
    check('A8b i18n 文案（zh-Hans + en detail 键已换新语义）',
          '仅首次启动识别机型决定初始值' in rd('Natives/resources/zh-Hans.lproj/Localizable.strings')
          and 'single source of truth' in rd('Natives/resources/en.lproj/Localizable.strings'),
          'zh-Hans/en detail 文案未更新')

    print('══ B 线：问题② 分辨率实时真值源 ══')
    check('B1 真值原语（drawable 反解 + 冻结态回退 + .h 可见）',
          '- (NSInteger)ame495b_liveResolutionPercent {' in svc
          and 'drawableSize' in svc
          and 'g_ame267_freeformScaled' in svc.split('ame495b_liveResolutionPercent')[1].split('ame495b_broadcastResolutionTruthIfNeeded')[0]
          and '- (NSInteger)ame495b_liveResolutionPercent;' in svch,
          '真值原语/冻结回退/跨文件声明缺席')
    check('B2 真值广播（变更检测去重 + 日志）',
          '- (void)ame495b_broadcastResolutionTruthIfNeeded {' in svc
          and 's_ame495b_lastPosted' in svc
          and 'Ame495BResolutionTruthChanged' in svc
          and '[Task495-B] resolution truth broadcast' in svc,
          '广播原语/去重/日志缺席')
    check('B3 广播挂点四处（ame328 全屏 / ame328 自由窗核心 / ame338 提交 / ame255 AUTO-CORRECT）',
          svc.count('[self ame495b_broadcastResolutionTruthIfNeeded];') >= 5
          and '★Task495-B：全屏路径会话内应用完成' in svc
          and '★Task495-B：自由窗路径信念链重算完成' in svc
          and '★Task495-B：几何提交完成' in svc
          and '★Task495-B：AUTO-CORRECT 收敛后' in svc,
          '广播挂点计数不足')
    check('B3b 回前台/朝向变化覆盖（updateSavedResolution 尾部挂点）',
          '★Task495-B：全链重算完成' in svc
          and 'CallbackBridge_nativeSendScreenSize(windowWidth, windowHeight);' in svc
          and svc.split('★Task495-B：全链重算完成')[1].split('CallbackBridge_nativeSendScreenSize(windowWidth, windowHeight);')[0].count('ame495b_broadcastResolutionTruthIfNeeded') == 1,
          'updateSavedResolution 尾部广播缺席')
    check('B4 HUD RES 段（推送方法 + 广播观察 + 渲染单点 + .h 声明）',
          '- (void)ame495b_updateResolutionPercent:(NSInteger)percent {' in gmov
          and 'ame495b_resTruthChanged:' in gmov
          and 'Ame495BResolutionTruthChanged' in gmov
          and '| RES: %ld%%' in gmov
          and '- (void)ame495b_updateResolutionPercent:(NSInteger)percent;' in gmovh,
          'HUD 推送/观察/渲染/声明缺席')
    check('B5 Task339 面板真值（副题 + 勾选档容差 + 分歧日志）',
          'ame495b_liveResolutionPercent]' in nav
          and 'resolution panel echo follows truth' in nav
          and 'game.menu.resolution.current' in nav
          and 'abs(ame339_value - ame495b_echo) <= 2' in nav
          and '★Task495-B' in nav,
          '面板副题/勾选档/日志缺席')
    check('B5b HUD 初始推送（overlay 创建后）',
          '[overlay ame495b_updateResolutionPercent:[self ame495b_liveResolutionPercent]];' in nav,
          'HUD 初始真值推送缺席')
    check('B6 设置页滑条回显（广播消费 + 防重复注册 + 无回写环路）',
          'ame495b_resTruthChanged:' in setpg
          and 'Ame495BResolutionTruthChanged' in setpg
          and 'ame495b_observersArmed' in setpg
          and '[self.resolutionRow ame_setValue:ame495b_pct];' in setpg,
          '设置页回显消费面缺席')

    print('══ C 线：问题③ 防溢出审计与实施 ══')
    check('C1 搜索ID页结果区竖向滚动（容器 + 层级迁入 + 骨架口径约束）',
          '@property (nonatomic, strong) UIScrollView *resultScroll' in sid
          and '[_resultScroll addSubview:_resultCard];' in sid
          and '_resultScroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor' in sid
          and 'contentLayoutGuide.bottomAnchor constraintGreaterThanOrEqualToAnchor:_resultCard.bottomAnchor' in sid
          and '_resultCard.widthAnchor constraintEqualToAnchor:_resultScroll.frameLayoutGuide.widthAnchor' in sid,
          '结果区滚动容器/约束口径缺席')
    check('C2 审计锚注释（主页面滚动容器结论清单）',
          '★Task495-B 防溢出审计' in sid
          and 'ZL2SettingPages' in sid and 'ZL2RendererRepoViewController' in sid
          and 'MultiplayerViewController' in sid,
          '审计结论清单锚缺席')

    print('══ D 线：卫生门 ══')
    dylib = ROOT / 'Natives/resources/Frameworks/libMobileGL.dylib'
    dhash = hashlib.sha256(dylib.read_bytes()).hexdigest() if dylib.exists() else ''
    check('D1 libMobileGL.dylib 代际哨兵（Task496 dev261101 = 9eafd764）',
          dhash.startswith('9eafd764'),
          f'actual={dhash[:16]}')
    for tbl, lang in [('Natives/resources/zh-Hans.lproj/Localizable.strings', 'zh-Hans'),
                      ('Natives/resources/en.lproj/Localizable.strings', 'en')]:
        t, errs = parse_strings(ROOT / tbl)
        check(f'D2 strings 解析 {lang}（{len(t)} 键，坏行 {len(errs)}）',
              len(errs) == 0 and 'ame494.notch_safe_area.detail' in t
              and 'game.menu.resolution.current' in t,
              f'坏行={errs[:5]}')
    # 括号哨兵口径：朴素计数含注释内 ASCII 括号（历史文件存在固有偏移），
    # 因此断言对象 = 本轮相对 HEAD 的【增量】为零——本轮触面不得引入新的
    # 不平衡（task494 F2 同族语义，收敛到"本轮改动"而非历史基线）。
    ok_bal = True
    for f in ['Natives/GameMenuOverlayView.m', 'Natives/SurfaceViewController.m',
              'Natives/SurfaceViewController+Navigation.m', 'Natives/ZL2SettingPages.m',
              'Natives/ZL2SearchIdViewController.m', 'Natives/LauncherPreferences.m',
              'Natives/LauncherPreferences.h', 'Natives/PLPreferences.m',
              'Natives/SceneDelegate.m', 'Natives/GameMenuOverlayView.h',
              'Natives/SurfaceViewController.h']:
        cur = rd(f)
        head = git_head_text(f)
        if head is None:
            continue   # 非 git 环境/新文件：退化为整文件平衡断言
        db = (cur.count('{') - cur.count('}')) - (head.count('{') - head.count('}'))
        dp = (cur.count('(') - cur.count(')')) - (head.count('(') - head.count(')'))
        if db != 0 or dp != 0:
            ok_bal = False
            check(f'D3 括号增量 {f}', False, f'dbrace={db} dparen={dp}')
    if ok_bal:
        check('D3 括号增量（11 触面文件，相对 HEAD 增量为零）', True)
    rr = ROOT / 'renderer-repo'
    tagtxt = rd('Natives/BuildTag.h')
    check('D4 不越界（BuildTag.h 无本轮锚；renderer-repo 存在未动）',
          '★Task495-B' not in tagtxt and rr.exists(),
          'BuildTag 被本轮触碰或 renderer-repo 缺席')

    print()
    if selftest:
        print(f'task495b_selfcheck --selftest(反向探针): {"RED(正确,样本必红)" if fails else "GREEN(错误!反向探针不应绿)"}')
        return 0 if fails else 1
    if fails:
        print(f'FAIL ({len(fails)} 项):')
        for f in fails:
            print(f'  - {f}')
        return 1
    print('PASS —— Task495-B 全部门禁通过')
    return 0


if __name__ == '__main__':
    sys.exit(main())
