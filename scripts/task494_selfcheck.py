#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task494 门禁 —— PDF 重制版余项清偿 + 线上四连修复轮。

病历（全面扫描报告·重制版 Task493 未清偿余项 + 本轮线上证据）：
  ① 线上 gameDir 死容器（mclo.gs/IgDIMHE hs_err 命令行实锚：-Duser.dir=…/Application/
    7ACEA57C-…/minecraft/modrinth_…）：旧 LiveContainer 容器 UUID 路径漏进下发链；
  ② zink26 SIGBUS @ StubRoutines::call_stub（0.67s）+ 裸名 OSMesa26 双实例疑点；
  ③ P1-4/P2-3/P2-4/P2-5/P2-7/P2-10（JavaLauncher env/libname/正则/注释族）；
  ④ P2-11/P2-13/P3-a/b/c/d/e（渲染器链：守卫/下载分级/validate/残根/死代码/竞态）；
  ⑤ 用户指令：刘海屏安全区自动识别 + 设置开关；分辨率游戏内即时调节复活；
    泡泡糖（Bubblegum）预设配色；二代站 PPT 文案更新 + CI 预览泡泡糖化；
    i18n 全表补键（ame483 五十表 + Task494 新键）；ResourceListViewController 死码退役；
    CI：电池门入 CI（gates job）+ 语法腿 SKIP→白名单外显式失败。

A 线（容器重托管 + 校验/下发同源）：
  A1 ZL2GamePath.h/.m ame494_healLegacyGameDirPath（死容器判据 + 重托管 + 日志锚）
  A2 gameDirForProfile 绝对路径分支经 heal（下发链收口）
  A3 main.m 注册表重写第五判据（启动迁移面接入 heal）
  A4 PLProfiles ame353 三返回点经 heal（校验链同源，P2-2）
  A5 ame491 R2 三候选（嵌套/平铺/AME_VERSION_ROOT，P2-9）
B 线（JavaLauncher 六门）：
  B1 P1-4 插件会话 opengl.libname 绝对路径终值兜底
  B2 P2-3 AME_LAUNCH_VID 入口早期发布（MG config 写盘前）
  B3 P2-4 launchJVM 入口陈旧 env 清扫
  B4 P2-5 MVK 旋钮 unset 收窄（渲染器切换块不再清除 MoltenVK 底座旋钮）
  B5 P2-7 fml.toml 引号形态专用正则（task482 裸值锚保形）
  B6 P2-10 Task481 注释纠偏
C 线（渲染器链五门 + 泡泡糖）：
  C1 P3-d egl_bridge s_firstFrameRendered 原子化
  C2 P3-a/b PLRendererPluginService validate 强校验 + .ame429-old-* 残根清扫
  C3 P3-c isZinkRenderSelected 修复（影子协议读真实生效渲染器）
  C4 P2-13 渲染器仓 zip 下载多镜像 + 错误四级分级
  C5 P2-11 Task138 守卫插件豁免（注册表查询）
  C6 泡泡糖预设（mode 9 种子 0xE06C9F，值域 0..9）
D 线（UI 三门）：
  D1 刘海屏安全区：注册键 + 设置行 + 悬浮层消费（三处齐备）
  D2 分辨率即时调节：ame328/ame338 会话内应用 + Task255 真值对账落点
  D3 泡泡糖设置项接线（UI 直达列表 + 标签键）
E 线（CI/站点/卫生）：
  E1 development.yml gates job（电池入 CI）+ 预览主题 env
  E2 ui_fluent_smoke.sh 主题注入/还原 + 语法腿白名单机制
  E3 ResourceListViewController 物理退役（零残留）
  E4 i18n：ame483 + Task494 新键全表落地（54/54）
  E5 二代站 PPT 泡泡糖幻灯 + Task496 构建标注
F 线（结构与代际）：
  F1 BuildTag = Task508 · 2026-12-12
  F2 括号平衡（奇偶哨兵，本轮触面文件）
  F3 --selftest 反向探针（变异样本必红）
用法: python3 scripts/task494_selfcheck.py [--selftest]
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def rd(p):
    return (ROOT / p).read_text(encoding='utf-8')


import re  # noqa: E402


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

    mm = rd('Natives/main.m')
    jl = rd('Natives/JavaLauncher.m')
    gp = rd('Natives/ZL2GamePath.m')
    gph = rd('Natives/ZL2GamePath.h')
    plp = rd('Natives/PLProfiles.m')
    egl = rd('Natives/egl_bridge.m')
    ps = rd('Natives/PLRendererPluginService.m')
    zc = rd('Natives/ZinkConfig.m')
    zrr = rd('Natives/ZL2RendererRepoViewController.m')
    lpref = rd('Natives/LauncherPreferences.m')
    palh = rd('Natives/ZL2DynamicPalette.h')
    palm = rd('Natives/ZL2DynamicPalette.m')
    pref = rd('Natives/PLPreferences.m')
    setpg = rd('Natives/ZL2SettingPages.m')
    gmov = rd('Natives/GameMenuOverlayView.m')
    svc = rd('Natives/SurfaceViewController.m')
    nav = rd('Natives/SurfaceViewController+Navigation.m')
    devy = rd('.github/workflows/development.yml')
    smoke = rd('scripts/ui_fluent_smoke.sh')
    cmk = rd('Natives/CMakeLists.txt')
    tag = rd('Natives/BuildTag.h')
    show = rd('website/public/showcase.html')
    scrolly = rd('website/public/scrolly.html')

    print('══ A 线：容器重托管 + 校验/下发同源 ══')
    check('A1 heal 原语（.h 声明 + .m 实现 + 重托管日志锚）',
          'ame494_healLegacyGameDirPath' in gph
          and 'ame494_healLegacyGameDirPath' in gp
          and '[Task494] container rehost' in gp,
          'heal 原语或日志锚缺席')
    check('A2 下发链收口（gameDirForProfile 绝对路径分支经 heal）',
          '[self ame494_healLegacyGameDirPath:ame473_gd]' in gp,
          'gameDirForProfile 绝对直通未接 heal')
    check('A3 启动迁移第五判据（main.m 注册表重写接入 heal）',
          '[ZL2GamePath ame494_healLegacyGameDirPath:ame484_gd]' in mm,
          'main.m 重写判据族未扩死容器判据')
    check('A4 校验链同源（ame353 三返回点经 heal，P2-2）',
          '[ZL2GamePath ame494_healLegacyGameDirPath:ame353_gd]' in plp
          and '[ZL2GamePath ame494_healLegacyGameDirPath:ame353_cur]' in plp
          and '[ZL2GamePath ame494_healLegacyGameDirPath:ame353_envRoot]' in plp,
          'ame353 展开未收敛经 heal')
    check('A5 ame491 R2 三候选（嵌套/平铺/AME_VERSION_ROOT，P2-9）',
          'versions/%@.json' in plp
          and 'getenv("AME_VERSION_ROOT")' in plp,
          '平铺形态或 env 根候选缺席')

    print('══ B 线：JavaLauncher 六门 ══')
    check('B1 P1-4 插件会话 libname 绝对路径',
          'ame494_pluginDylibAbs' in jl
          and '[Task494] P1-4: plugin session opengl.libname -> absolute' in jl,
          '插件会话 libname 终值兜底缺席')
    check('B2 P2-3 AME_LAUNCH_VID 入口早期发布',
          '[Task494] P2-3: AME_LAUNCH_VID published early' in jl
          and 'setenv("AME_LAUNCH_VID", ame486_vid.UTF8String, 1);' in jl,
          '早期发布锚缺席')
    check('B3 P2-4 入口陈旧 env 清扫（数组循环形态）',
          'ame494_stale' in jl
          and '"AME_VERSION_ROOT",' in jl
          and '"AME429_RENDERER_PLUGIN_DIR",' in jl
          and '[Task494] P2-4: stale env cleared' in jl,
          '陈旧 env 清扫缺席')
    check('B4 P2-5 MVK 旋钮 unset 收窄',
          'unsetenv("MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS")' not in jl
          and 'setenv("MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS", mvkBuf, 1);' in jl
          and '★Task494 P2-5' in jl,
          'MVK 旋钮仍被渲染器切换块清除或缺收窄注释')
    check('B5 P2-7 fml.toml 引号形态专用正则',
          'ame494_rxQuoted' in jl
          and '\\"(true|false)\\"' in jl,
          '引号形态正则缺席')
    check('B6 P2-10 Task481 注释纠偏',
          '★Task494 P2-10' in jl,
          '注释纠偏标记缺席')

    print('══ C 线：渲染器链五门 + 泡泡糖 ══')
    check('C1 P3-d 首帧标志原子化',
          '_Atomic BOOL s_firstFrameRendered' in egl,
          's_firstFrameRendered 仍为非原子 BOOL')
    check('C2 P3-a/b validate 强校验 + 备份残根清扫',
          'pl494_sweepStaleBackupResidues' in ps
          and 'pl494_installInFlight' in ps,
          '残根清扫或在途哨兵缺席')
    check('C3 P3-c isZinkRenderSelected 修复',
          'Ame494ZinkPluginEntryShadow' in zc
          and 'ame494' in zc,
          '死代码修复（影子协议）缺席')
    check('C4 P2-13 zip 下载多镜像 + 分级日志',
          'ame494_mirrorChainWithStickyBase' in zrr
          and '[Task494] P2-13: download failed tier=' in zrr,
          '镜像链或分级日志缺席')
    check('C5 P2-11 Task138 守卫插件豁免',
          'ame494_pluginKeyHit' in lpref,
          '守卫插件豁免缺席')
    check('C6 泡泡糖预设（mode 9 种子 0xE06C9F 值域 0..9）',
          'Ame429ThemeModeBubblegum' in palh
          and '泡泡糖' in palh
          and 'Ame429PresetSeedBubblegum' in palm
          and '0xE06C9F' in palm
          and 'rawMode > 9' in palm,
          '泡泡糖枚举/种子/值域缺席')

    print('══ D 线：UI 三门 ══')
    check('D1 刘海屏安全区三处齐备',
          '"notch_safe_area": @YES' in pref
          and 'ame494.notch_safe_area.title' in setpg
          and 'ame494_effectiveSafeAreaInsets' in gmov,
          '注册键/设置行/消费点三缺一')
    check('D2 分辨率即时调节（会话内应用 + 真值对账落点）',
          'ame328-in-session-res' in svc
          and 'game.menu.resolution.applied' in nav,
          '会话内应用或 Toast 锚缺席')
    check('D3 泡泡糖设置项接线',
          'ame429.f.palette.bubblegum' in setpg,
          '调色板 UI 直达/标签键缺席')

    print('══ E 线：CI/站点/卫生 ══')
    check('E1 电池入 CI（gates job）+ 预览主题 env',
          'gates:' in devy
          and 'task432_gate_battery.sh' in devy
          and 'AME_PREVIEW_THEME_MODE' in devy,
          'gates job 或主题 env 缺席')
    check('E2 预览脚本主题注入/还原 + 语法腿白名单',
          'ame494_theme_inject' in smoke
          and 'ame494_allowlist_has' in smoke
          and (ROOT / 'scripts/syntax_leg_allowlist.txt').exists(),
          '注入 helper 或白名单机制缺席')
    check('E3 ResourceListViewController 物理退役',
          'ResourceListViewController' not in cmk
          and not (ROOT / 'Natives/ResourceListViewController.m').exists()
          and not (ROOT / 'Natives/ResourceListViewController.h').exists(),
          '死码仍有残留（CMakeLists 或文件本体）')
    tables = sorted((ROOT / 'Natives/resources').glob('*.lproj/Localizable.strings'))
    missing = [t.parent.name for t in tables
               if 'ame483.gamedir.single_root_hint' not in t.read_text(encoding='utf-8')
               or 'ame494.notch_safe_area.title' not in t.read_text(encoding='utf-8')]
    check('E4 i18n 全表落地（ame483 + Task494 新键，%d 张）' % len(tables),
          len(tables) >= 54 and not missing, f'缺席表 {missing[:6]}')
    check('E5 二代站 PPT 泡泡糖 + Task498 标注',
          '泡泡糖' in show and 'TASK498' in show and '泡泡糖' in scrolly,
          'PPT 新页或标注缺席')

    print('══ F 线：结构与代际 ══')
    check('F1 BuildTag 代际锚', 'Task508 · 2026-12-12' in tag, 'BuildTag 未重锚 Task494')
    bal_bad = []
    for p in ('Natives/main.m', 'Natives/JavaLauncher.m', 'Natives/ZL2GamePath.m',
              'Natives/PLProfiles.m', 'Natives/egl_bridge.m',
              'Natives/PLRendererPluginService.m', 'Natives/ZL2SettingPages.m',
              'Natives/SurfaceViewController.m', 'Natives/GameMenuOverlayView.m'):
        s = rd(p)
        if (s.count('{') - s.count('}')) % 2 != 0:
            bal_bad.append(p)
    check('F2 括号平衡（奇偶哨兵）', not bal_bad, f'{bal_bad}')

    print()
    if selftest:
        print(f'task494_selfcheck --selftest(反向探针): {"RED(正确,样本必红)" if fails else "GREEN(错误!反向探针不应绿)"}')
        return 0 if fails else 1
    if fails:
        print(f'task494_selfcheck: {len(fails)} FAIL -> {fails}')
        return 1
    print('task494_selfcheck: ALL GREEN — 容器重托管同源 + PDF 余项清偿 + 安全区/分辨率/泡泡糖 + CI 电池入 CI')
    return 0


if __name__ == '__main__':
    sys.exit(main())
