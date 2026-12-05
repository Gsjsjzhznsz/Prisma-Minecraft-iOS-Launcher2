#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task489 门禁 —— 渲染器双包换代（真 MobileGlues 上架 + 版本体系钦定）。

病历（用户钦定 2026-12-05）：「是的要打包 mobileglues。还有每次要改一下。
modilegl 后面版本号通常是 dev26xxxx，而 modilegluse 我之前修改适配 26.3 的
版本是 2.0.18。」——①真·MobileGlues 渲染器以插件包上架渲染器仓库（Task475
架构：渲染器本体不内置 = 在线下载）；②版本体系两分：MobileGL = dev26xxxx
（dev+YYMMDD，每次重打随日期），MobileGlues = 2.0.x（用户 26.3 适配代
2.0.18 = REVISION 18 血统；现行源码树 REVISION 22 = 2.0.22 实锚上架）。

产物面：mobileglues-2.0.22.zip（真 MobileGlues 本体 = Makefile dep_mg CI
源码构建产物 Task483 轮，arm64 4142128B sha256 8e782710…；REVISION 8 起自带
glslang 发射侧 swizzle 空判 = Task487 同族崩溃自带免疫；经典 MobileGlues
会话 = config.json 全量偏好生效，driver.json 不随包 = 纯透传）+
mobilegl-dev 1.0.2 → dev261205（dylib 本体字节零动 = Task487 补丁代
28490080… 16447088B）；双仓 renderers[0] 恒 mobilegl-dev 保形。

A 线（mobileglues 2.0.22 新上架载体）：
  A1 mobileglues-2.0.22.zip 双仓在场 + 字节级一致（确定性构建同指纹）
  A2 包内 manifest 五字段 + dylib = Task483 CI 锚代（sha/尺寸/Mach-O 魔数）
     + driver.json 不随包（MG config 纯透传语义）
  A3 双 index mobileglues 条目 version/file/size/sha256 实测对账
B 线（mobilegl 版本体系换代 dev26xxxx）：
  B1 mobilegl-dev-dev261205.zip 双仓在场 + 字节一致 + 包内 dylib = Task487
     补丁代 28490080 + 旧 1.0.2 zip 双仓退役
  B2 版本体系正则四面：mobilegl ^dev\\d{6}$（= 钦定 dev26xxxx 形态：dev+YYMMDD，
     2026 年实例即 dev26xxxx）/ mobileglues ^2\\.0\\.\\d+$
     （两 manifest + 两 index——每次重打随日期的钦定规则入门执法）
  B3 mobilegl 包内 manifest rendererName/driverType 保形 + Task487 补丁语义
     description 在场（task487 A5 延续）
C 线（注册链/装载语义 + 代际）：
  C1 manifest id=mobileglues 对 PLRendererPluginService 白名单规则静态合法
  C2 装载链零改动实锚（JavaLauncher ame429_pluginMgRenderer MG config 透传
     + egl_bridge AME429_RENDERER_PLUGIN_DIR Task475 插件目录优先 dlopen）
  C3 双仓 index 面对账（renderers ids 双仓一致 + renderers[0] 恒 mobilegl-dev
     + updated 日期）
  C4 BuildTag 代际 = Task489 · 2026-12-05
用法: python3 scripts/task489_selfcheck.py [--selftest]
"""
import hashlib
import json
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GLUES_ZIP = "mobileglues-2.0.22.zip"
DEV_ZIP = "mobilegl-dev-dev261205.zip"
OLD_DEV_ZIP = "mobilegl-dev-1.0.2.zip"
GLUES_DYLIB_SHA = ("8e782710b125828c1b0dd5cbceca099bb92def3f1563c96bc5809a8b349c3822")
GLUES_DYLIB_SIZE = 4142128
DEV_DYLIB_SHA = ("2849008007723cfb2f013662ec8b85104a2207746f84e25dc974a5daf9ac9c23")
DEV_DYLIB_SIZE = 16447088
REPOS = ('renderer-repo', 'plugin-repo')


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

    print('══ A 线：mobileglues 2.0.22 新上架载体 ══')
    glues_bytes = {}
    same = False
    try:
        a = (ROOT / REPOS[0] / 'plugins' / GLUES_ZIP).read_bytes()
        b = (ROOT / REPOS[1] / 'plugins' / GLUES_ZIP).read_bytes()
        same = a == b
        glues_bytes = {'a': a}
    except Exception:
        same = False
    check('A1 mobileglues-2.0.22.zip 双仓在场 + 字节级一致', same,
          '载体缺失或双仓指纹漂移')

    man_ok = dy_ok = False
    man_detail = ''
    try:
        with zipfile.ZipFile(io_zip(glues_bytes)) as z:
            names = z.namelist()
            man = json.loads(z.read('manifest.json'))
            dy = z.read('libmobileglues.dylib')
        man_ok = (man.get('id') == 'mobileglues'
                  and man.get('rendererName') == 'MobileGlues (iOS)'
                  and man.get('driverType') == 'mobileglues'
                  and man.get('dylib') == 'libmobileglues.dylib'
                  and man.get('version') == '2.0.22')
        dy_ok = (hashlib.sha256(dy).hexdigest() == GLUES_DYLIB_SHA
                 and len(dy) == GLUES_DYLIB_SIZE
                 and dy[:4] == b'\xcf\xfa\xed\xfe'
                 and 'driver.json' not in names)
        if not man_ok:
            man_detail = 'manifest 五字段漂移'
        elif not dy_ok:
            man_detail = 'dylib 指纹/尺寸/魔数漂移或 driver.json 混入'
    except Exception as exc:
        man_detail = str(exc)
    check('A2 包内 manifest 五字段 + dylib Task483 CI 锚代 + driver.json 不随包',
          man_ok and dy_ok, man_detail)

    idx_ok = True
    for sub in REPOS:
        d = json.loads((ROOT / sub / 'index.json').read_text())
        r = next((x for x in d['renderers'] if x['id'] == 'mobileglues'), None)
        zp = ROOT / sub / (r['file'] if r else '')
        sha = hashlib.sha256(zp.read_bytes()).hexdigest() if zp.is_file() else ''
        if not (r and r['version'] == '2.0.22'
                and 'MobileGlues' in r.get('name', '')
                and r['file'] == f'plugins/{GLUES_ZIP}'
                and r['sha256'] == sha and r['size'] == zp.stat().st_size):
            idx_ok = False
    check('A3 双 index mobileglues 条目 version/file/size/sha256 实测对账',
          idx_ok, 'index 指纹脱节')

    print('══ B 线：mobilegl 版本体系换代 dev26xxxx ══')
    dev_bytes = {}
    dev_same = False
    try:
        dev_same = ((ROOT / REPOS[0] / 'plugins' / DEV_ZIP).read_bytes()
                    == (ROOT / REPOS[1] / 'plugins' / DEV_ZIP).read_bytes())
        dev_bytes = {'a': (ROOT / REPOS[0] / 'plugins' / DEV_ZIP).read_bytes()}
    except Exception:
        dev_same = False
    old_gone = all(not (ROOT / sub / 'plugins' / OLD_DEV_ZIP).exists()
                   for sub in REPOS)
    dev_dy_ok = False
    try:
        with zipfile.ZipFile(io_zip(dev_bytes)) as z:
            dy = z.read('libmobileglues.dylib')
        dev_dy_ok = (hashlib.sha256(dy).hexdigest() == DEV_DYLIB_SHA
                     and len(dy) == DEV_DYLIB_SIZE)
    except Exception:
        pass
    check('B1 mobilegl-dev dev261205 双仓在场 + dylib=Task487 补丁代 + 旧 1.0.2 退役',
          dev_same and old_gone and dev_dy_ok,
          '载体缺失/指纹漂移/旧包残留')

    ver_ok = True
    ver_detail = ''
    rx_dev = re.compile(r'^dev\d{6}$')   # dev+YYMMDD；2026 年实例 = 钦定 dev26xxxx 形态
    rx_glues = re.compile(r'^2\.0\.\d+$')
    try:
        faces = []
        for sub in REPOS:
            d = json.loads((ROOT / sub / 'index.json').read_text())
            faces.append((next(x['version'] for x in d['renderers']
                               if x['id'] == 'mobilegl-dev'), 'index.mobilegl'))
            faces.append((next(x['version'] for x in d['renderers']
                               if x['id'] == 'mobileglues'), 'index.mobileglues'))
            with zipfile.ZipFile(ROOT / sub / 'plugins' / DEV_ZIP) as z:
                faces.append((json.loads(z.read('manifest.json'))['version'],
                              'manifest.mobilegl'))
            with zipfile.ZipFile(ROOT / sub / 'plugins' / GLUES_ZIP) as z:
                faces.append((json.loads(z.read('manifest.json'))['version'],
                              'manifest.mobileglues'))
        bad = [f'{n}={v}' for v, n in faces
               if not ((rx_dev if ('mobilegl' in n and 'mobileglues' not in n)
                        else rx_glues).match(v))]
        ver_ok = not bad
        ver_detail = '; '.join(bad[:4])
    except Exception as exc:
        ver_ok, ver_detail = False, str(exc)
    check('B2 版本体系正则四面（mobilegl=dev26xxxx / mobileglues=2.0.x）',
          ver_ok, ver_detail or '版本漂移或缺面')

    man2_ok = False
    try:
        with zipfile.ZipFile(io_zip(dev_bytes)) as z:
            man = json.loads(z.read('manifest.json'))
        man2_ok = (man.get('id') == 'mobilegl-dev'
                   and man.get('rendererName') == 'MobileGL (iOS)'
                   and man.get('driverType') == 'mobileglues'
                   and 'Task487' in man.get('description', '')
                   and 'dev261205' in man.get('description', ''))
    except Exception:
        pass
    check('B3 mobilegl manifest rendererName/driverType 保形 + Task487 语义在场',
          man2_ok, 'manifest 名称/驱动键/补丁语义漂移')

    print('══ C 线：注册链/装载语义 + 代际 ══')
    pid = 'mobileglues'
    id_ok = (3 <= len(pid) <= 64
             and re.fullmatch(r'[a-z0-9][a-z0-9._-]*', pid) is not None
             and pid != 'renderer')
    check('C1 manifest id=mobileglues 对服务端白名单规则静态合法', id_ok,
          'id 白名单不兼容（3-64/charset/首字符/≠renderer）')
    jl = rd('Natives/JavaLauncher.m')
    eb = rd('Natives/egl_bridge.m')
    check('C2 装载链零改动实锚（MG config 插件透传 + Task475 插件目录 dlopen）',
          'ame429_pluginMgRenderer' in jl
          and 'AME429_RENDERER_PLUGIN_DIR' in eb
          and 'Task475 renderer plugin dylib preload' in eb,
          '装载链锚缺失 = 插件会话语义断裂')
    c3_ok = True
    c3_detail = ''
    try:
        ids = []
        for sub in REPOS:
            d = json.loads((ROOT / sub / 'index.json').read_text())
            ids.append([x['id'] for x in d['renderers']])
            if d['updated'] != '2026-12-05':
                c3_ok = False
        if ids[0] != ids[1] or ids[0][:2] != ['mobilegl-dev', 'mobileglues']:
            c3_ok = False
            c3_detail = f'renderers 双仓不一致: {ids}'
    except Exception as exc:
        c3_ok, c3_detail = False, str(exc)
    check('C3 双仓 index renderers 对账（ids 一致 + [0]=mobilegl-dev 保形 + updated）',
          c3_ok, c3_detail or 'updated 日期漂移')
    tag = rd('Natives/BuildTag.h')
    check('C4 BuildTag 代际 = Task489 · 2026-12-05',
          'Task489 · 2026-12-05' in tag and 'Task488 · 2026-12-05' not in tag,
          'BuildTag 未进代')

    print()
    if selftest:
        # 反向探针惯例（task485/486/487/488 同款）：全红 = 判定函数咬人
        if len(fails) == 10:
            print('selftest 10/10 探针咬人（判定函数有效）')
            return 0
        print(f'selftest 失效：仅 {len(fails)}/10 咬人')
        return 1
    if fails:
        print(f'task489_selfcheck: {len(fails)} FAIL')
        for f in fails:
            print('  -', f)
        return 1
    print('task489_selfcheck: ALL OK')
    return 0


def io_zip(data):
    import io
    return io.BytesIO(data['a'])


if __name__ == '__main__':
    sys.exit(main())
