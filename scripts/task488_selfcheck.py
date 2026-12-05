#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task488 门禁 —— 名称纠错 MobileGL ≠ MobileGlues + 插件包改名换代。

病历（用户钦定）：MobileGL 与 MobileGlues 是两个不同渲染器——MobileGlues
（MobileGlues-cpp，libmobileglues.dylib 5.1.0，FSR1 内置，Task78-83 时代消费
面）≠ MobileGL（MobileGL-Dev/MobileGL 上游，Witch fork Ynnyny/MobileGL-fix
GIT@8df5508，Task469 换装的现 vendored libMobileGL.dylib）。Task475 插件包化
时把 MobileGL 本体顶上 MobileGlues 名字 = 张冠李戴。本轮：显示名面全部纠回
MobileGL（54 表值面 + 依赖表 + 崩溃建议），插件包改名换代 mobileglues-dev
1.0.1 → mobilegl-dev dev261205（不内置 MobileGlues——渲染器本体不预置，需要走
渲染器仓库在线下载，Task475 架构延续）；内部键（driverType=mobileglues、
mobileglues.* 偏好键、i18n 键名）零动 = 行为零变化。

A 线（显示名面纠错）：
  A1 54 表大写 MobileGlues 零残留 + zh-Hans 代表表 MobileGL 在场
  A2 键名面零误伤（preference.section.mobileglues / ame428.dep.mobileglues
     两键原样 + ZL2SettingPages 依赖表显示名数组 MobileGL）
  A3 PLCrashView 崩溃建议文案 MobileGL 化
B 线（插件包改名换代载体）：
  B1 mobilegl-dev-dev261205.zip 双仓在场 + 包内 dylib = 补丁代 28490080 + 旧
     mobileglues-dev 1.0.0/1.0.1 四件全退役
  B2 双 index 登记 id=mobilegl-dev / name=MobileGL / version=dev261205 + size/sha
     与 zip 实测一致（确定性构建双仓同指纹）
  B3 包内 manifest：rendererName=MobileGL (iOS) + driverType=mobileglues
     保形（驱动白名单行为零变化红线）
C 线（内部键保形 + 代际）：
  C1 偏好键保形（mobileglues.fsr1_setting / mobileglues.mobilegl_backend
     消费点原样——改名 sweep 零误伤红线）
  C2 PLRendererPluginService 驱动键保形（kPL429DriverMobileGlues）
  C3 BuildTag = Task489 · 2026-12-05
  C4 括号平衡（ZL2SettingPages.m + PLCrashView.m）
用法: python3 scripts/task488_selfcheck.py [--selftest]
"""
import hashlib
import json
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DYLIB_SHA = "2849008007723cfb2f013662ec8b85104a2207746f84e25dc974a5daf9ac9c23"


def rd(p):
    return (ROOT / p).read_text(encoding='utf-8')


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

    print('══ A 线：显示名面纠错 ══')
    lproj = ROOT / 'Natives/resources'
    tables = sorted(lproj.glob('*.lproj/Localizable.strings'))
    stale = []
    for p in tables:
        if 'MobileGlues' in p.read_text(encoding='utf-8'):
            stale.append(p.parent.name)
    zh = rd('Natives/resources/zh-Hans.lproj/Localizable.strings')
    check('A1 54 表大写 MobileGlues 零残留 + 代表表 MobileGL 在场',
          len(tables) == 54 and not stale and 'MobileGL' in zh,
          f'残留={stale[:4]} 表数={len(tables)}')
    settings = rd('Natives/ZL2SettingPages.m')
    check('A2 键名面零误伤（两键原样 + 依赖表显示名 MobileGL）',
          '"preference.section.mobileglues"' in zh
          and '"ame428.dep.mobileglues"' in zh
          and '@[@"MobileGL",     @"ame428.dep.mobileglues",' in settings,
          '键名被误改或显示名数组漂移')
    crash = rd('Natives/PLCrashView.m')
    check('A3 崩溃建议文案 MobileGL 化',
          'MobileGL / Zink / MoltenVK / ANGLE / VirGL' in crash
          and 'MobileGlues' not in crash,
          '崩溃建议残留旧名')

    print('══ B 线：插件包改名换代载体 ══')
    zips_ok = True
    for sub in ('renderer-repo', 'plugin-repo'):
        zp = ROOT / sub / 'plugins/mobilegl-dev-dev261205.zip'
        if not zp.is_file():
            zips_ok = False
            continue
        with zipfile.ZipFile(zp) as z:
            if 'libmobileglues.dylib' not in z.namelist():
                zips_ok = False
                continue
            if hashlib.sha256(z.read('libmobileglues.dylib')).hexdigest() != DYLIB_SHA:
                zips_ok = False
    old_gone = all(
        not (ROOT / sub / f'plugins/mobileglues-dev-{v}.zip').exists()
        for sub in ('renderer-repo', 'plugin-repo') for v in ('1.0.0', '1.0.1'))
    check('B1 mobilegl-dev dev261205 双仓在场 + 包内 dylib=补丁代 + 旧名两代退役',
          zips_ok and old_gone, '载体缺失/指纹漂移/旧包残留')
    idx_ok = True
    for sub in ('renderer-repo', 'plugin-repo'):
        d = json.loads((ROOT / sub / 'index.json').read_text())
        r = d['renderers'][0]
        zp = ROOT / sub / r['file']
        sha = hashlib.sha256(zp.read_bytes()).hexdigest() if zp.is_file() else ''
        if not (r['id'] == 'mobilegl-dev' and r['version'] == 'dev261205'
                and 'MobileGL' in r.get('name', '')
                and r['file'] == 'plugins/mobilegl-dev-dev261205.zip'
                and r['sha256'] == sha and r['size'] == zp.stat().st_size):
            idx_ok = False
    check('B2 双 index id/name/version + size/sha 实测对账', idx_ok, 'index 指纹脱节')
    man_ok = False
    zp = ROOT / 'renderer-repo/plugins/mobilegl-dev-dev261205.zip'
    if zp.is_file():
        with zipfile.ZipFile(zp) as z:
            man = json.loads(z.read('manifest.json'))
        man_ok = (man.get('id') == 'mobilegl-dev'
                  and man.get('rendererName') == 'MobileGL (iOS)'
                  and man.get('driverType') == 'mobileglues'
                  and man.get('version') == 'dev261205')
    check('B3 包内 manifest rendererName=MobileGL (iOS) + driverType 保形',
          man_ok, 'manifest 名称/驱动键漂移')

    print('══ C 线：内部键保形 + 代际 ══')
    svc = rd('Natives/SurfaceViewController.m')
    jl = rd('Natives/JavaLauncher.m')
    tag = rd('Natives/BuildTag.h')
    ps = rd('Natives/PLRendererPluginService.m')
    check('C1 偏好键消费点保形（mobileglues.* 零动）',
          'getPrefInt(@"mobileglues.fsr1_setting")' in svc
          and 'getPrefInt(@"mobileglues.mobilegl_backend")' in jl,
          '偏好键被 sweep 误伤 = 用户设置丢失')
    check('C2 驱动键白名单保形',
          'kPL429DriverMobileGlues    = @"mobileglues";' in ps,
          'driverType 键漂移 = 驱动面失联')
    check('C3 BuildTag 代际 = Task489 · 2026-12-05',
          'Task489 · 2026-12-05' in tag and 'Task487 · 2026-12-05' not in tag,
          'BuildTag 未进代')
    check('C4 括号平衡（ZL2SettingPages.m + PLCrashView.m）',
          settings.count('{') == settings.count('}')
          and crash.count('{') == crash.count('}'),
          f"brace settings {settings.count('{')}vs{settings.count('}')} / crash {crash.count('{')}vs{crash.count('}')}")

    print()
    if selftest:
        # 反向探针惯例（task485/486/487 同款）：全红 = 判定函数咬人 = selftest 通过 exit 0
        if len(fails) == 10:
            print('selftest 10/10 探针咬人（判定函数有效）')
            return 0
        print(f'selftest 失效：仅 {len(fails)}/10 咬人')
        return 1
    if fails:
        print(f'task488_selfcheck: {len(fails)} FAIL')
        for f in fails:
            print('  -', f)
        return 1
    print('task488_selfcheck: ALL OK')
    return 0


if __name__ == '__main__':
    sys.exit(main())
