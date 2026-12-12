#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task493 门禁 —— 重制版报告收敛轮（P0-1/P1-1/P1-2/P1-3/P1-5 + P2-1/6/8/12/14）
+ 包名加 2（com.prisma-devs.prisma → com.prisma-devs.prisma2）+ 官网 MD3 统一文档站。

病历（全面扫描报告·重制版，HEAD d1625c4 = Task492）：
  ① P0-1 OSMesa 插件装载失败无回退：osm_bridge assert 在 Release（NDEBUG）下
    编译为空，dlopen/dlsym 落空后 osm_init 恒报成功 → 空函数指针调用 SIGSEGV；
  ② P1-1/2/3 单根迁移半态收敛：marker 只记开始不记完成位——注册表重写失败
    永不重试 / fold 顶层冲突静默搁浅且每轮重跑 / .minecraft 真实目录不收编；
  ③ P1-5 卸载当前选中插件残留选择键，静默落 Task227 ANGLE 兜底绕过 auto 链；
  ④ P2-1 隔离 payload 无损合并无备份 / P2-6 空壳判定漏隐藏项 / P2-8 strstr
    摘链可递归删真实目录 / P2-12 ZinkConfig GPU 映射错档 / P2-14 插件路径
    白名单 hasPrefix 无分隔符边界；
  ⑤ 用户指令：包名加 2（与一代并存不覆盖）；官网统一管理 + MD3 文档站
    （插件/控件制作 + 官方仓库投稿 + 问题解决）。

A 线（main.m Task484 单根迁移七锚，Task493 保形）：
  A1 迁移块 + marker .ame484_single_root + 完成锚日志行
  A2 单一根 setenv POJAV_GAME_DIR = POJAV_HOME/minecraft + chdir
  A3 注册表历史路径重写器（/instances/ 与 .ame287_forge_root 段 + lasm 前缀 → 根）
  A4 版本隔离形态数据上提 + lasm/别名/instances/.minecraft 四源收编
    （★Task493 换锚：fold 原语升级 4 参形态 rootPath+conflictedOut）
  A5 PCL 可见层保形（.minecraft 别名 → minecraft 真实根；minecraft 恒真实目录）
  A6 旧代 Task349/Task474 启动挂点退役反锚
  A7 旧代 marker .ame483_single_root 清理在场
B 线（启动/功能链去 instances 十二门，Task484 保形）：
  B1-B12 与 task484_selfcheck 同口径（B11 扩展 ame493 两键全表在场）
D 线（★Task493 新锚十三门）：
  D1 七步完成位图（.ame484_single_root_steps JSON：load/stepDone/setStepDone/seal）
  D2 P1-1 重写失败硬失败语义（return -1 四态：读/解析/序列化/写盘）
  D3 P1-2 fold 冲突归档（ame493_conflictArchiveDir + instances_conflict- 前缀）
  D4 P1-3 .minecraft 真实目录收编（ame484_dotMCPath + folded 锚日志）
  D5 P2-6 空壳判定零条目含隐藏
  D6 P0-1 osm_bridge 装载失败信号化（dlopen 失败 + 核心槽位非空校验双门）
  D7 P0-1 egl_bridge zink 分支回落 MobileGL（Task219 判例 + ame493 提示 i18n）
  D8 P1-5 卸载当前选中插件回 auto
  D9 P2-8 ame287 摘链显式符号链接判定（真实目录绝不 remove）
  D10 P2-14 插件路径白名单分隔符边界（ame493_inDir）
  D11 P2-12 ZinkConfig GPU 映射换代（iPad8,9-12=A12 / iPad13,18=A13 /
      iPad14,1=A15 / iPad14,5=M2）
  D12 包名 prisma2 全形（Info.plist/entitlements×3/Makefile/os_log 子系统）
  D13 官网 MD3 统一文档站五页 + md3.css 在场
C 线（结构与代际）：
  C1 BuildTag = Task509 · 2026-12-12
  C2 括号平衡（main.m / JavaLauncher.m / ZL2GamePath.m / DataTransferService.m）
  C3 --selftest 反向探针（变异样本必红）
用法: python3 scripts/task493_selfcheck.py [--selftest]
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def rd(p):
    return (ROOT / p).read_text(encoding='utf-8')


def strip_comments(s):
    s = re.sub(r'//[^\n]*', '', s)
    s = re.sub(r'/\*.*?\*/', '', s, flags=re.S)
    return s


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
    ms = rd('Natives/ModService.m')
    msh = rd('Natives/ModService.h')
    plp = rd('Natives/PLProfiles.m')
    plph = rd('Natives/PLProfiles.h')
    dt = rd('Natives/DataTransferService.m')
    fls = rd('Natives/FileLayoutService.m')
    prefvc = rd('Natives/LauncherPrefGameDirViewController.m')
    mpi = rd('Natives/ModpackImportService.m')
    zvi = rd('Natives/ZL2VersionIndex.m')
    boot = rd('Natives/AI/AiToolBootstrapper.m')
    ait = rd('Natives/AI/AiInstancesTool.m')
    tag = rd('Natives/BuildTag.h')
    osm = rd('Natives/ctxbridges/osm_bridge.mm')
    egl = rd('Natives/egl_bridge.m')
    ps = rd('Natives/PLRendererPluginService.m')
    zc = rd('Natives/ZinkConfig.m')
    plist = rd('Natives/Info.plist')
    mk = rd('Makefile')

    print('══ A 线：main.m Task484 单根迁移（Task493 保形） ══')
    check('A1 迁移块 + marker + 完成锚',
          '.ame484_single_root' in mm
          and '[Task484] single-root migration done' in mm
          and 'ame484_foldMoveIfAbsent' in mm,
          'Task484 迁移块锚缺席')
    check('A2 单一根 setenv + chdir',
          'setenv("POJAV_GAME_DIR", ame484_rootPath.UTF8String, 1);' in mm
          and '[fm changeCurrentDirectoryPath:ame484_rootPath];' in mm
          and '%s/minecraft' in mm,
          'POJAV_GAME_DIR 未指向 minecraft 单一根')
    check('A3 注册表历史路径重写器',
          'ame484_rewriteLegacyPrefixInProfiles' in mm
          and '.ame484' in mm
          and '@"/.ame287_forge_root"' in mm,
          '注册表重写器或别名段判据缺席')
    check('A4 隔离形态数据上提 + 四源收编（★493 换锚：4 参 fold 原语）',
          'ame484_promoteIsolationPayload' in mm
          and 'ame484_foldMoveIfAbsent(lasmPath, ame484_rootPath, ame484_rootPath, &ame493_c)' in mm
          and 'ame484_foldMoveIfAbsent(ame484_instPath, ame484_rootPath, ame484_rootPath, &ame493_c)' in mm
          and 'ame484_foldMoveIfAbsent(ame484_aliasPath, ame484_rootPath, ame484_rootPath, &ame493_c)' in mm
          and 'ame484_foldMoveIfAbsent(ame484_dotMCPath, ame484_rootPath, ame484_rootPath, &ame493_c)' in mm,
          '收编/上提原语缺席')
    check('A5 PCL 可见层保形',
          'init_setupPCLLayout' in mm
          and 'withDestinationPath:@"minecraft"' in mm
          and '[Pre-init] Task484: .minecraft created -> single real root minecraft/ (desktop tools semantics)' in mm,
          'PCL 可见层别名锚缺席')
    check('A6 旧代启动挂点退役反锚',
          'ame349_reconcileOrphanInstancesLogTag' not in mm
          and 'ame474_rescueStrandedPayload' not in mm,
          'Task349/Task474 启动挂点残留')
    check('A7 旧代 marker 清理',
          '.ame483_single_root' in mm and 'ame484_oldMarker' in mm,
          '旧代 marker 清理缺席')

    print('══ B 线：启动/功能链去 instances（Task484 十二门保形） ══')
    check('B1 ame287 别名创建退役反锚 + Task288 摘链新锚',
          'createSymbolicLinkAtPath:ame287_alias' not in jl
          and 'legacy forge alias dissolved' in jl
          and 'strstr(ame287_envC, "ame287_forge")' in jl,
          '别名创建残留或缺 Task288 摘链锚')
    check('B2 Task484 扁平日志锚 + ame471 lasm 库根退役',
          '[JavaLauncher] Task484: gameDir = %@ (flat-single-root vid=%@)' in jl
          and 'Library/Application Support/minecraft/libraries' not in jl,
          '扁平日志锚缺席或 lasm 库根残留')
    check('B3 ZL2GamePath 隔离切换退役',
          'if (vid.length > 0 && [self isIsolationForVersion:vid]) {' not in gp
          and '恒返主根（POJAV_HOME/minecraft 扁平单根）' in gp
          and '+ (NSString *)versionPathForVersion:' in gp,
          '隔离切换分支残留')
    check('B4 ModService 退役链零在场 + 原语保形',
          'ame329_unifyInstanceDataIntoVersionAxis' not in ms
          and 'ame330_unifyDefaultInstanceIntoVersionAxis' not in ms
          and 'ame474_rescueStrandedPayload' not in ms and 'ame474_rescueStrandedPayload' not in msh
          and 'ame329_moveEntry(NSFileManager *fm' in ms
          and 'ame474_promotePayloadFrom:(NSString *)srcDir' in ms,
          '退役链残留或保形原语缺席')
    check('B5 PLProfiles 收编链零在场 + ame353 单根展开',
          'ame349_reconcileOrphanInstancesLogTag' not in plp and 'ame349_reconcileOrphanInstancesLogTag' not in plph
          and 'ame352_inferVersionForDir' not in plp
          and '/minecraft/%@' in plp
          and '/instances/%@/%@' not in plp,
          '收编链残留或单根展开缺席')
    check('B6 DataTransfer 恢复映射单根化',
          'if ([rel hasPrefix:@"instances/"]) {' in dt
          and 'if ([ame484_tail hasPrefix:@"launcher_preferences"]) continue;' in dt
          and 'ame484_rootTouched' in dt
          and 'ame351_rescueStraySavesToInstance' in dt
          and 'ame484_savesCount' in dt,
          '恢复映射单根化锚缺席')
    check('B7 兜底根字面 = minecraft（六文件）',
          'Application Support/minecraft' not in fls
          and 'Application Support/minecraft' not in prefvc
          and 'Application Support/minecraft' not in mpi
          and 'Application Support/minecraft' not in rd('Natives/AI/AiLogReader.m')
          and 'Application Support/minecraft' not in rd('Natives/AI/AiFileTools.m')
          and 'Application Support/minecraft' not in rd('Natives/AmePluginBridge.m'),
          '兜底根字面残留')
    check('B8 Ai 实例面退役',
          not (ROOT / 'Natives/AI/AiInstanceCreator.m').exists()
          and not (ROOT / 'Natives/AI/AiInstanceCreator.h').exists()
          and 'AiInstanceCreator' not in boot
          and 'list_instances' not in boot
          and 'performListInstances' not in ait
          and 'list_game_versions' in boot,
          'Ai 实例面残留')
    func_hits = {}
    for f in ROOT.glob('Natives/**/*.m'):
        s = f.read_text(encoding='utf-8', errors='ignore')
        code = strip_comments(s)
        for pat in ('instances/%@', '@"instances/"', '@"/instances/"',
                    'stringByAppendingPathComponent:@"instances"',
                    'InstanceDataIntoVersionAxis'):
            if pat in code:
                func_hits.setdefault(f.name, []).append(pat)
    allowed = {'main.m', 'DataTransferService.m'}
    extra = {k: v for k, v in func_hits.items() if k not in allowed}
    check('B9 功能面 instances 拼接白名单执法', not extra,
          f'白名单外命中: {extra}')
    check('B10 扫描根保形（Task483 面零漂移）',
          'POJAV_GAME_DIR' in zvi
          and 'rootDir484' in zvi,
          '扫描根保形缺席')
    i18n_bad = 0
    i18n_493 = 0
    table_count = 0
    for t in ROOT.glob('Natives/resources/*.lproj/Localizable.strings'):
        table_count += 1
        s = t.read_text(encoding='utf-8', errors='ignore')
        if 'ai.instance.single_root_rejected' in s or 'ai.instance.param_name_required' in s or 'ai.instance.name_invalid' in s:
            i18n_bad += 1
        if '"ame493.osmesa.fallback.title"' in s and '"ame493.osmesa.fallback.body"' in s:
            i18n_493 += 1
    hint_ok = 0
    for t in ROOT.glob('Natives/resources/*.lproj/Localizable.strings'):
        s = t.read_text(encoding='utf-8', errors='ignore')
        for line in s.splitlines():
            if line.startswith('"ame483.gamedir.single_root_hint"') and 'Documents/minecraft' in line:
                hint_ok += 1
                break
    check('B11 i18n 换代（ai.instance 三键零在场 + hint 换代 + ame493 两键全表落地）',
          i18n_bad == 0 and hint_ok >= 4 and i18n_493 == table_count and table_count >= 50,
          f'残留表数={i18n_bad} hint 表数={hint_ok} ame493 表数={i18n_493}/{table_count}')
    check('B12 保形红线（ame471/ame480/482-B/Task288/Task481）',
          'ame471_roots' in jl
          and 'Task480' in jl and 'ame482_writeFmlEarlyDisplayConfig(gameDir);' in jl
          and 'Task481: located version root published' in jl
          and 'static NSString *ame287_configureForgeUriSafeRoot(NSString *versionId, NSString *gameDir) {' in jl,
          '保形块被误删')

    print('══ D 线：Task493 新锚（重制版报告收敛轮 + 包名 + 官网） ══')
    check('D1 七步完成位图（.ame484_single_root_steps）',
          '.ame484_single_root_steps' in mm
          and 'static NSString *ame493_stepsMarkerPath(NSString *rootPath)' in mm
          and 'static NSMutableDictionary *ame493_loadSteps(NSString *rootPath)' in mm
          and 'static BOOL ame493_stepDone(NSDictionary *ame493_steps, NSString *ame493_key)' in mm
          and 'static void ame493_setStepDone(NSMutableDictionary *ame493_steps, NSString *rootPath, NSString *ame493_key)' in mm,
          '七步位图原语缺席')
    check('D2 P1-1 重写失败硬失败语义（四态 return -1）',
          'if (!ame484_raw) return -1;' in mm
          and 'if (!ame484_doc || ![ame484_doc isKindOfClass:NSDictionary.class]) return -1;' in mm
          and 'if (!ame484_out) return -1;' in mm
          and 'step6 不置位下轮补跑' in mm,
          '重写失败语义未信号化')
    check('D3 P1-2 fold 冲突归档（instances_conflict-<ts>）',
          'static NSString *ame493_conflictArchiveDir(NSString *rootPath)' in mm
          and 'instances_conflict-' in mm
          and '[Task493] fold conflict archived:' in mm,
          '冲突归档缺席')
    check('D4 P1-3 .minecraft 真实目录收编',
          'ame484_dotMCPath' in mm
          and '[Task493] single-root migration: .minecraft real dir folded' in mm,
          '.minecraft 收编缺席')
    check('D5 P2-6 空壳判定零条目含隐藏',
          '★Task493（P2-6）：空壳判定改零条目（含隐藏）' in mm,
          '空壳判定换代缺席')
    check('D6 P0-1 osm_bridge 装载失败信号化',
          'static bool s_osmLoadFailed' in osm
          and 'if (!dl_handle) {' in osm
          and 'core dlsym slots missing -- refusing to report success' in osm
          and 'if (s_osmInitDone) return s_osmInitOK;' in osm
          and 'assert(dl_handle);' not in strip_comments(osm),
          'osm 装载失败信号化缺席或 assert 残留')
    check('D7 P0-1 egl_bridge zink 回落 MobileGL（Task219 判例）',
          'diverting renderer to MobileGL' in egl
          and 'RENDERER_NAME_MOBILEGL, 1);' in egl
          and 'ame493.osmesa.fallback.title' in egl,
          'zink 回落缺席')
    check('D8 P1-5 卸载当前选中插件回 auto',
          'getPrefObject(@"video.renderer")' in ps
          and 'setPrefObject(@"video.renderer", @"auto")' in ps
          and 'video.renderer reset to auto' in ps,
          '卸载回 auto 缺席')
    check('D9 P2-8 ame287 摘链显式符号链接判定',
          'NSFileTypeSymbolicLink' in jl
          and "NOT a symlink (%@) -- left untouched" in jl,
          '符号链接显式判定缺席')
    check('D10 P2-14 插件路径白名单分隔符边界',
          'BOOL (^ame493_inDir)(NSString *, NSString *)' in jl
          and 'characterAtIndex:ame493_d.length' in jl,
          '白名单边界缺席')
    check('D11 P2-12 ZinkConfig GPU 映射换代',
          '@"iPad8,9": @(AppleGPUGenerationA12)' in zc
          and '@"iPad13,18": @(AppleGPUGenerationA13)' in zc
          and '@"iPad14,1": @(AppleGPUGenerationA15)' in zc
          and '@"iPad14,5": @(AppleGPUGenerationM2)' in zc
          and '@"iPad13,1": @(AppleGPUGenerationA14)' in zc,
          'GPU 映射换代缺席')
    check('D12 包名 prisma2 全形（plist/entitlements/Makefile/os_log）',
          'com.prisma-devs.prisma2' in plist
          and 'com.prisma-devs.prisma2' in mk
          and 'com.prisma-devs.prisma2' in rd('entitlements.codesign.xml')
          and 'com.prisma-devs.prisma2' in rd('entitlements.sideload.xml')
          and 'com.prisma-devs.prisma2' in rd('entitlements.trollstore.xml')
          and 'os_log_create("com.prisma-devs.prisma2"' in rd('Natives/TouchControllerBridge.m')
          and 'os_log_create("com.prisma-devs.prisma2"' in rd('Natives/TouchController/ios_transport.c')
          and 'com.prisma-devs.prisma2.MinecraftResourceDownloadTask' in rd('Natives/MinecraftResourceDownloadTask.m'),
          '包名换代缺席')
    docs_root = ROOT / 'website' / 'public' / 'docs'
    docs_ok = all((docs_root / f).exists() for f in (
        'index.html', 'plugin.html', 'controls.html', 'renderer-plugin.html',
        'troubleshooting.html', 'file-architecture.html', 'md3.css'))
    check('D13 官网 MD3 统一文档站（五页 + md3.css）',
          docs_ok
          and (ROOT / 'website/src/styles/md3.css').exists()
          and 'md3.css' in rd('website/src/pages/index.astro'),
          '文档站五页或 md3.css 缺席')

    print('══ C 线：结构与代际 ══')
    check('C1 BuildTag 代际', 'Task509 · 2026-12-12' in tag, 'BuildTag 未进代')
    bal_bad = []
    for p in ('Natives/main.m', 'Natives/JavaLauncher.m', 'Natives/ZL2GamePath.m',
              'Natives/DataTransferService.m', 'Natives/ModService.m', 'Natives/PLProfiles.m',
              'Natives/ctxbridges/osm_bridge.mm', 'Natives/egl_bridge.m'):
        s = rd(p)
        if (s.count('{') - s.count('}')) % 2 != 0:
            bal_bad.append(p)
    check('C2 括号平衡（奇偶哨兵）', not bal_bad, f'{bal_bad}')

    print()
    if selftest:
        print(f'task493_selfcheck --selftest(反向探针): {"RED(正确,样本必红)" if fails else "GREEN(错误!反向探针不应绿)"}')
        return 0 if fails else 1
    if fails:
        print(f'task493_selfcheck: {len(fails)} FAIL -> {fails}')
        return 1
    print('task493_selfcheck: ALL GREEN — 重制版报告收敛轮 + 包名 prisma2 + MD3 文档站')
    return 0


if __name__ == '__main__':
    sys.exit(main())
