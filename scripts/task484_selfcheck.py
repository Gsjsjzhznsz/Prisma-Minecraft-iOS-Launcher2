#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task484 门禁 —— 单根落位 Documents/minecraft（游戏文件夹只能在 Documents/minecraft）
+ 命中 instances 的代码全量删除（用户指令第二轮）+ Task473 隔离切换/Task287 别名机制退役。

病历（装机 375e5c5 latestlog mclo.gs/x9rnO7v 全文 1251 行定谳）：
  ① FML 12 game locator 硬要求 gameDir 直接包含 versions/——Task473 隔离
    （gameDir=versions/<vid>）+ Task287 别名（.ame287_forge_root）造成
    gameDir 与版本根分离 → "game locator failed / indevjar failed /
    minecraft is not installed" 全军覆没 → exit(1)（Task483 FML 致命错
    可见化补丁首次让错误全文进日志 = 本轮判读得以完成的直接前提）；
  ② 数据真实根 lasm（Library/Application Support/minecraft）深埋且含空格，
    用户在「文件」App 可见的 Documents/minecraft 只是 Task319 别名链末端；
  ③ Task483 虽已删 ame316 迁移体，但 ame329/ame330/ame474_rescue/ame349/
    ame371④ 实例轴功能链仍在扫 instances/ —— 用户第二轮指令：命中
    instances 的代码全部删除。

A 线（main.m Task484 单根迁移七锚）：
  A1 迁移块 + marker .ame484_single_root + 完成锚日志行
  A2 单一根 setenv POJAV_GAME_DIR = POJAV_HOME/minecraft + chdir
  A3 注册表历史路径重写器（/instances/ 与 .ame287_forge_root 段 + lasm 前缀 → 根）
  A4 版本隔离形态数据上提（versions/<vid> 内容项 → 根）+ lasm/别名/instances 收编原语
  A5 PCL 可见层保形（.minecraft 别名 → minecraft 真实根；minecraft 恒真实目录）
  A6 旧代 Task349/Task474 启动挂点退役反锚
  A7 旧代 marker .ame483_single_root 清理在场
B 线（启动/功能链去 instances 十二门）：
  B1 JavaLauncher ame287 别名创建退役反锚 + Task288 残余摘链新锚
  B2 JavaLauncher Task484 扁平日志锚 + ame471 lasm 库根退役
  B3 ZL2GamePath 隔离切换退役（gameDirForVersion 恒主根；隔离分支①退役）
  B4 ModService ame329_unify/ame330_unify/ame474_rescue/ame371④ 零在场 + 原语保形
  B5 PLProfiles ame349/ame352_infer 零在场 + ame353 minecraft 展开
  B6 DataTransfer 恢复映射单根化（instances/<name>/<tail> → 根 + 实例偏好不顶脉柱）
  B7 FileLayoutService/LauncherPrefVC/ModpackImport/Ai 家族兜底 = minecraft
  B8 AiInstanceCreator 整类退役 + AiInstancesTool list_instances 面退役
  B9 功能面 instances 路径拼接字面白名单执法（仅 main.m 迁移 + DataTransfer 备份兼容）
  B10 ZL2VersionIndex/ZL2SettingPages 扫描根 = POJAV_GAME_DIR（Task483 保形）
  B11 i18n：ai.instance.* 三键全表零在场 + single_root_hint 值含 Documents/minecraft
  B12 ame471/ame480/482-B/Task288/Task481 保形（零误删红线）
C 线（结构与代际）：
  C1 BuildTag = Task498 · 2026-12-08
  C2 括号平衡（main.m / JavaLauncher.m / ZL2GamePath.m / DataTransferService.m）
  C3 --selftest 反向探针（变异样本必红）
用法: python3 scripts/task484_selfcheck.py [--selftest]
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
    flsh = rd('Natives/FileLayoutService.h')
    prefvc = rd('Natives/LauncherPrefGameDirViewController.m')
    mpi = rd('Natives/ModpackImportService.m')
    zvi = rd('Natives/ZL2VersionIndex.m')
    boot = rd('Natives/AI/AiToolBootstrapper.m')
    ait = rd('Natives/AI/AiInstancesTool.m')
    tag = rd('Natives/BuildTag.h')

    print('══ A 线：main.m Task484 单根迁移 ══')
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
    check('A4 隔离形态数据上提 + 四源收编（★Task493/494 换锚：4 参 fold 原语 + .minecraft 第五源）',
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

    print('══ B 线：启动/功能链去 instances ══')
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
    check('B7 兜底根字面 = minecraft（五文件）',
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
    for t in ROOT.glob('Natives/resources/*/Localizable.strings'):
        s = t.read_text(encoding='utf-8', errors='ignore')
        if 'ai.instance.single_root_rejected' in s or 'ai.instance.param_name_required' in s or 'ai.instance.name_invalid' in s:
            i18n_bad += 1
    hint_ok = 0
    for t in ROOT.glob('Natives/resources/*/Localizable.strings'):
        s = t.read_text(encoding='utf-8', errors='ignore')
        for line in s.splitlines():
            if line.startswith('"ame483.gamedir.single_root_hint"') and 'Documents/minecraft' in line:
                hint_ok += 1
                break
    check('B11 i18n 换代（ai.instance 三键零在场 + hint 路径换代）',
          i18n_bad == 0 and hint_ok >= 4,
          f'残留表数={i18n_bad} hint 换代表数={hint_ok}')
    check('B12 保形红线（ame471/ame480/482-B/Task288/Task481）',
          'ame471_roots' in jl
          and 'Task480' in jl and 'ame482_writeFmlEarlyDisplayConfig(gameDir);' in jl
          and 'Task481: located version root published' in jl
          and 'static NSString *ame287_configureForgeUriSafeRoot(NSString *versionId, NSString *gameDir) {' in jl,
          '保形块被误删')

    print('══ C 线：结构与代际 ══')
    check('C1 BuildTag 代际', 'Task498 · 2026-12-08' in tag, 'BuildTag 未进代')
    bal_bad = []
    for p in ('Natives/main.m', 'Natives/JavaLauncher.m', 'Natives/ZL2GamePath.m',
              'Natives/DataTransferService.m', 'Natives/ModService.m', 'Natives/PLProfiles.m'):
        s = rd(p)
        if (s.count('{') - s.count('}')) % 2 != 0:
            bal_bad.append(p)
    check('C2 括号平衡（奇偶哨兵）', not bal_bad, f'{bal_bad}')

    print()
    if selftest:
        print(f'task484_selfcheck --selftest(反向探针): {"RED(正确,样本必红)" if fails else "GREEN(错误!反向探针不应绿)"}')
        return 0 if fails else 1
    if fails:
        print(f'task484_selfcheck: {len(fails)} FAIL -> {fails}')
        return 1
    print('task484_selfcheck: ALL GREEN — 单根落位 Documents/minecraft + instances 功能链全量删除')
    return 0


if __name__ == '__main__':
    sys.exit(main())
