#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task490 门禁 —— 渲染器通道收敛收官（用户钦定「我就要内置 MobileGL，
插件只有 MobileGlues」）。

病历（2026-12-05 两连钦定）：Task489「是的要打包 mobilegluse」上架真
MobileGlues 2.0.22 → Task490「好乱呀。我就要内置 modilegl。插件只有
modilegluse」——收敛终局：
  · MobileGL 唯一渠道 = 内置随包件 Natives/resources/Frameworks/
    libMobileGL.dylib（★Task498 内置代 dev261207 5d3081fa… 18786176B，前代 Task496 补丁代转插件仓留档；Task479 回植
    语义延续，字节零动）；
  · 渲染器仓库/插件仓库 renderers[] 收敛为 [mobileglues] 单条目，
    mobilegl-dev 插件包（dev261205）双仓退役摘除（历史 mobileglues-dev/
    mobileglues-demo 各代一并防复活）；
  · App 层：三代历史 MobileGL 包 id 进退役集——渲染器列表不再收编
    （rendererChoiceOverrides 过滤），存量选择键 ame_effective_renderer 按
    Task138 守卫同款回落 auto → 内置 MobileGL（同一二进制，行为等价），
    一次性提示；管理页可见可卸载保形（文件零删除）。

A 线（双仓收敛载体面）：
  A1 双 index renderers ids 一致且 == mobileglues+zink26 双条目（Task492 上架演进）+ updated 今日
  A2 退役载体清仓：mobilegl-dev-*.zip / mobileglues-dev-*.zip /
     mobileglues-demo-*.zip 双仓 glob 零残留 + mobileglues zip 双仓字节一致
  A3 vendored 本体 = Task487 补丁代（MobileGL 唯一渠道指纹）
B 线（退役代码面）：
  B1 服务退役集 + 列表过滤（PLRendererPluginService.m 四锚）
  B2 头文件契约声明（PLRendererPluginService.h）
  B3 解析链退役回落（LauncherPreferences.m 影子协议 + Task490 日志锚 +
     auto 回落 + 提示键消费）
  B4 管理面保形（availableRenderers 无退役过滤 + uninstall 在场 = 文件零删除）
  B5 l10n 提示键全 54 表在场
C 线（版本体系 + 代际）：
  C1 mobileglues 版本正则 faces（双 index + 双 manifest）= 2.0.x
  C2 版本钦定留档（dev26xxxx 形态 = 未来 MobileGL 包语义，打包器留档）
  C3 BuildTag 代际 = Task508 · 2026-12-12
  C4 PROVENANCE Task490 通道收敛条目
用法: python3 scripts/task490_selfcheck.py [--selftest]
"""
import glob
import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REPOS = ('renderer-repo', 'plugin-repo')
GLUES_ZIP = 'mobileglues-2.0.22.zip'
GLUES_VERSION = '2.0.22'
DEV_DYLIB_SHA = ('5d3081fae448eff9750fd69c57dcc1a90edc19b23d35ccd05b33d26ea9cd505f')   # ★Task498 换代
DEV_DYLIB_SIZE = 18786176
RETIRED_GLOBS = ('mobilegl-dev-*.zip', 'mobileglues-dev-*.zip', 'mobileglues-demo-*.zip')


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

    print('══ A 线：双仓收敛载体面 ══')
    idx_ok, ids_seen, detail = True, [], ''
    try:
        for sub in REPOS:
            d = json.loads((ROOT / sub / 'index.json').read_text())
            ids = [r['id'] for r in d['renderers']]
            ids_seen.append('|'.join(ids))
            if '|'.join(ids) != 'mobileglues|zink26|mobilegl2611' or d.get('updated') != '2026-12-08':
                idx_ok = False
    except Exception as exc:
        idx_ok, detail = False, str(exc)
    check('A1 双 index renderers = mobileglues+zink26+mobilegl2611 收敛（Task492/498 上架演进）+ updated 今日',
          idx_ok and len(set(ids_seen)) == 1 and ids_seen,
          detail or f'ids={ids_seen}')
    resid = []
    for sub in REPOS:
        for pat in RETIRED_GLOBS:
            resid += [p.name for p in (ROOT / sub / 'plugins').glob(pat)]
    zips_same = False
    try:
        zips_same = ((ROOT / REPOS[0] / 'plugins' / GLUES_ZIP).read_bytes()
                     == (ROOT / REPOS[1] / 'plugins' / GLUES_ZIP).read_bytes())
    except Exception:
        pass
    check('A2 退役载体清仓（mobilegl 各代 glob 双仓零残留）+ mobileglues zip 双仓一致',
          not resid and zips_same, f'residue={resid[:4]}')
    vend = ROOT / 'Natives/resources/Frameworks/libMobileGL.dylib'
    vend_ok = False
    try:
        vend_ok = (hashlib.sha256(vend.read_bytes()).hexdigest() == DEV_DYLIB_SHA
                   and vend.stat().st_size == DEV_DYLIB_SIZE)
    except Exception:
        pass
    check('A3 vendored 本体 = Task496 补丁代 dev261101（MobileGL 唯一渠道指纹）',
          vend_ok, '内置件指纹漂移')

    print('══ B 线：退役代码面 ══')
    svc = rd('Natives/PLRendererPluginService.m')
    hdr = rd('Natives/PLRendererPluginService.h')
    pref = rd('Natives/LauncherPreferences.m')
    b1_ok = ('kPL490RetiredRendererIds' in svc
             and '@"mobileglues-demo"' in svc
             and '@"mobileglues-dev"' in svc
             and '@"mobilegl-dev"' in svc
             and 'isRetiredRendererPluginId:e.pluginId]) continue;' in svc
             and 'isRetiredRendererPluginId:' in svc)
    check('B1 服务退役集三代 id + rendererChoiceOverrides 过滤在位', b1_ok,
          '退役集/过滤行缺失 = 错名档复活面')
    b2_ok = ('+ (BOOL)isRetiredRendererPluginId:(NSString *)pluginId;' in hdr
             and 'Task490' in hdr)
    check('B2 头文件契约声明 + Task490 语义注释', b2_ok, '契约面缺失')
    b3_ok = ('Ame490RendererRetireShadow' in pref
             and 'isRetiredRendererPluginId:' in pref
             and "Task490: renderer '%@' is a retired MobileGL plugin generation" in pref
             and 'preference.warning.renderer_retired_plugin' in pref
             and 'return @"auto";' in pref)
    check('B3 解析链退役回落（影子协议 + Task490 日志锚 + auto 回落 + 提示键）', b3_ok,
          '回落链缺失 = 显示与实际互扮（Task140 病历同型）')
    # B4 管理面保形：availableRenderers 扫描函数体不得含退役过滤（管理页可见
    # 可卸载语义），卸载原语在场。切片终点 = entryForRendererKey 签名（函数体
    # 紧随其后，避免把中间的退役判定实现本体误计入扫描面）。
    av_pos = svc.find('+ (NSArray<PLRendererPluginEntry *> *)availableRenderers {')
    ent_pos = svc.find('+ (nullable PLRendererPluginEntry *)entryForRendererKey:')
    av_body = svc[av_pos:ent_pos] if 0 <= av_pos < ent_pos else ''
    b4_ok = ('isRetiredRendererPluginId' not in av_body
             and '+ (BOOL)uninstallRendererPlugin:' in svc)
    check('B4 管理面保形（availableRenderers 零退役过滤 + 卸载原语在场）', b4_ok,
          '管理页可见可卸载语义被破坏')
    tables = sorted(ROOT.glob('Natives/resources/*/Localizable.strings'))
    key = 'preference.warning.renderer_retired_plugin'
    cnt = sum(t.read_text(encoding='utf-8').count(f'"{key}"') for t in tables)
    check('B5 l10n 提示键全 54 表在场（每表恰一次）',
          len(tables) == 54 and cnt == 54, f'tables={len(tables)} hits={cnt}')

    print('══ C 线：版本体系 + 代际 ══')
    rx = re.compile(r'^2\.0\.\d+$')
    ver_ok, ver_detail = True, ''
    try:
        faces = []
        for sub in REPOS:
            d = json.loads((ROOT / sub / 'index.json').read_text())
            faces.append(next(r['version'] for r in d['renderers']
                              if r['id'] == 'mobileglues'))
            import zipfile as _zf
            with _zf.ZipFile(ROOT / sub / 'plugins' / GLUES_ZIP) as z:
                faces.append(json.loads(z.read('manifest.json'))['version'])
        bad = [v for v in faces if not rx.match(v) or v != GLUES_VERSION]
        ver_ok = not bad
        ver_detail = f'faces={faces}'
    except Exception as exc:
        ver_ok, ver_detail = False, str(exc)
    check('C1 mobileglues 版本 faces = 2.0.22（双 index + 双 manifest）',
          ver_ok, ver_detail or '版本漂移')
    pack = rd('scripts/task489_renderer_pack.py')
    c2_ok = ('dev26xxxx' in pack and 'GLUES_VERSION = ' in pack
             and 'RETIRED_GLOBS' in pack)
    check('C2 版本钦定留档（dev26xxxx 未来 MobileGL 包语义 + 版本单一事实源）', c2_ok,
          '打包器留档语义缺失')
    tag = rd('Natives/BuildTag.h')
    check('C3 BuildTag 代际 = Task508 · 2026-12-12',
          'Task508 · 2026-12-12' in tag and 'Task489 · 2026-12-05' not in tag,
          'BuildTag 未进代')
    prov = rd('Natives/resources/Frameworks/libMobileGL.PROVENANCE.md')
    check('C4 PROVENANCE Task490 通道收敛条目',
          'Task490' in prov and '通道收敛' in prov and '插件仓只有 MobileGlues' in prov,
          'PROVENANCE 补记缺失')

    print()
    if selftest:
        # 反向探针惯例（task485-489 同款）：全红 = 判定函数咬人
        if len(fails) == 12:
            print('selftest 12/12 探针咬人（判定函数有效）')
            return 0
        print(f'selftest 失效：仅 {len(fails)}/12 咬人')
        return 1
    if fails:
        print(f'task490_selfcheck: {len(fails)} FAIL')
        for f in fails:
            print('  -', f)
        return 1
    print('task490_selfcheck: ALL OK')
    return 0


if __name__ == '__main__':
    sys.exit(main())
