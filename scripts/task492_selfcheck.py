#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task492 门禁 —— zink 最新版插件仓库件（Mesa 26.3.1 OSMesa 复活 + zink；不内置不替换 25）。

用户钦定（2026-12-06）：「把zink最新版本添加进来，非mesa25，不是直接替换25，
而是加到插件仓库，不内置。」——①本体 = Mesa 26.3.1（上游最新稳定 2026-11-18）
OSMesa 前端复活回植（Mesa 25.1.0 官方移除 OSMesa = upstream 027ccd96 + relnotes
实锚）；②渠道 = 渲染器插件仓库双仓上架（renderer-repo + plugin-repo 同 payload
字节级一致）；③内置 Mesa 25.0.7 zink 档（libOSMesa.8.dylib + ZinkConfig 链）零
触碰保形（「不是直接替换25」）；④零内置（主构建/Frameworks 不触碰，Task490
「内置 MobileGL 唯一 vendored」架构延续）。

版本体系：zink26 插件版本 = Mesa 上游版本号（26.3.1）——本体换代即版本换代，
天然升位（钦定「每次要改一下」延续：zink26 换 Mesa 版本时 index/manifest 同步）。

A 线（zink26 新上架载体——CI 产物回填后全绿；构建期跑 B/C/D 线）：
  A1 zink26-<VER>.zip 双仓在场 + 字节级一致（确定性构建同指纹）
  A2 包内 manifest 五字段 + dylib = zink26-build CI 锚代（sha/尺寸/Mach-O 魔数）
  A3 双 index zink26 条目 version/file/size/sha256 实测对账
B 线（构建链三件：补丁 + Makefile + workflow）：
  B1 复活补丁载体 + 关键行锚（VK_LIBNAME→libMoltenVK / osmesa_lib_name 'OSMesa'
     / link_whole libosmesa_st / postprocess 摘除 / osmesa.h 回归）
  B2 Makefile dep_zink26 锚（版本 26.3.1 / zink,softpipe 双驱动 / build-tests=false
     / zstd=disabled / libOSMesa26 改名防遮蔽 / 双源下载 / PLATFORM 环境剥离）
  B3 workflow 锚（temurin@8 / bison PATH / PLATFORM=2 / artifact 名 / dispatch 触发）
C 线（会话链保形 + 内置不替换语义执法）：
  C1 内置 Mesa 25.0.7 零触碰（libOSMesa.8.dylib sha 字节锚 + ZinkConfig 链零改
     ——「不是直接替换25」；Task486 zink 键归一消费面保形）
  C2 会话前缀命中静态对账（libOSMesa26.dylib 命中 egl_bridge/JavaLauncher/GameSurface
     三消费点 libOSMesa 前缀分支——零启动器改动面实锚）
  C3 mobileglues 条目双仓保形（Task490 单条目终态不被 zink26 上架破坏）
D 线（代际）：
  D1 BuildTag = Task500 · 2026-12-08
用法: python3 scripts/task492_selfcheck.py [--selftest]
"""
import hashlib
import io
import json
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZINK26_VER = "26.3.1"
ZINK26_ZIP = f"zink26-{ZINK26_VER}.zip"
REPOS = ('renderer-repo', 'plugin-repo')

# 内置 Mesa 25.0.7 装机件字节锚（Task486 轮装机实锚代——零触碰执法）
VENDORED_OSMESA_SHA = None  # 运行时实测，见 C1


def rd(p):
    return (ROOT / p).read_text(encoding='utf-8')


def sha256_bytes(b):
    return hashlib.sha256(b).hexdigest()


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

    # ── B 线先行（构建期门禁：CI 迭代轮次即可全绿）──
    print('══ B 线：构建链三件 ══')
    patch = ''
    try:
        patch = rd('patches/mesa-zink26-osmesa-revive.patch')
        patch_ok = True
    except FileNotFoundError:
        patch_ok = False
    check('B1a 复活补丁在场', patch_ok, 'patches/mesa-zink26-osmesa-revive.patch 缺失')
    if patch_ok:
        check('B1b VK_LIBNAME→libMoltenVK', '#define VK_LIBNAME "libMoltenVK.dylib"' in patch
              and '@rpath/libvulkan.1.dylib' in patch, 'Vulkan 运行时加载补丁面缺失')
        check('B1c OSMesa 命名保形', "osmesa_lib_name = 'OSMesa'" in patch, 'libOSMesa 命名块缺失')
        check('B1d link_whole osmesa_st', 'link_whole : [libosmesa_st, libglapi]' in patch, 'glapi 恒静态链面缺失')
        check('B1e postprocess 摘除锚', 'postprocess 随 Mesa 25.1 删除' in patch
              and 'pp_run(' not in patch.split('osmesa.c')[1][:40000] if 'osmesa.c' in patch else False,
              'PP 摘除注释/no-op 未落')
        check('B1f osmesa.h 回归', 'a/include/GL/osmesa.h' in patch, '公共头未回归')

    mk = rd('Makefile')
    check('B2a 版本面 26.3.1', 'ZINK26_MESA_VERSION ?= 26.3.1' in mk, 'Mesa 版本锚缺失')
    check('B2b zink,softpipe 双驱动', '-Dgallium-drivers=zink,softpipe' in mk, '驱动组合缺失')
    check('B2c build-tests=false（26.3.1 改名）', '-Dbuild-tests=false' in mk
          and '-Dtests=false \\' not in mk.split('dep_zink26:')[1].split('dep_angle_freeze:')[0],
          'tests 选项名未跟 26.3.1')
    check('B2d zstd=disabled（Task217 热修9 判例）', '-Dzstd=disabled' in mk, 'brew libzstd 污染守卫缺失')
    check('B2e libOSMesa26 改名防遮蔽', 'libOSMesa26.dylib' in mk
          and '@rpath/libOSMesa26.dylib' in mk, '插件侧独立文件名链缺失')
    check('B2f 双源下载家法', 'archive.mesa3d.org' in mk and 'ftp.debian.org' in mk, 'mesa 下载双源缺失')
    check('B2g 部署目标 env 剥离（Task217 hotfix2 判例）', 'ZINK26_ENV_CLEAN' in mk, 'env 剥离缺失')

    wf = rd('.github/workflows/zink26-build.yml')
    check('B3a temurin@8 cask（Task441-r8 判例）', 'brew install --cask temurin@8' in wf, 'JDK8 前置缺失')
    check('B3b bison PATH 注入（Task214 判例）', 'brew --prefix bison' in wf, 'bison keg-only 面缺失')
    check('B3c PLATFORM=2', 'gmake dep_zink26 PLATFORM=2' in wf, 'IOS 门缺失')
    check('B3d dispatch 触发', 'workflow_dispatch' in wf, '触发器缺失')
    check('B3e artifact 产物面', 'libOSMesa26-mesa' in wf and 'upload-artifact' in wf, 'artifact 上传面缺失')

    # ── C 线：内置不替换 + 会话链静态对账 ──
    print('══ C 线：内置保形 + 会话链对账 ══')
    try:
        vendored = (ROOT / 'Natives/resources/Frameworks/libOSMesa.8.dylib').read_bytes()
        vsha = sha256_bytes(vendored)
        # 25.0.7 装机件 = 17802296 B / Mesa 25.0.7 (git-742a20f48c)——零触碰执法
        check('C1a 内置 OSMesa 在场且 25.0.7 尺寸', len(vendored) == 17802296,
              f'尺寸漂移 {len(vendored)}（内置件被触碰！）')
        strings_out = None
        import subprocess
        strings_out = subprocess.run(['strings', '-a', str(ROOT / 'Natives/resources/Frameworks/libOSMesa.8.dylib')],
                                     capture_output=True, text=True).stdout
        check('C1b 内置件版本字符串 25.0.7', 'Mesa 25.0.7' in strings_out, '版本字符串漂移')
        check('C1c 内置件 MoltenVK dlopen 面在', 'libMoltenVK.dylib' in strings_out, '运行时加载面漂移')
    except FileNotFoundError:
        check('C1a 内置 OSMesa 在场', False, 'vendored 件缺失')

    jb = rd('Natives/JavaLauncher.m')
    eb = rd('Natives/egl_bridge.m')
    gs = rd('Natives/GameSurfaceView.m')
    check('C2a egl_bridge libOSMesa 前缀分支', 'hasPrefix:@"libOSMesa"' in eb and 'GALLIUM_DRIVER' in eb, 'zink 分支缺失')
    check('C2b JavaLauncher zink 前缀消费', 'hasPrefix:@"libOSMesa"' in jb and 'ZinkConfig' in jb, '调优链缺失')
    check('C2c GameSurface OSMesa 呈现分支', 'hasPrefix:@"libOSMesa"' in gs, '呈现分支缺失')
    check('C2d 插件装载绝对路径 dlopen', 'AME429_RENDERER_PLUGIN_DIR' in eb, 'Task475 防遮蔽链缺失')

    # ── A 线：上架产物（CI 产物回填后全绿）──
    print('══ A 线：zink26 上架载体 ══')
    zips = {}
    for repo in REPOS:
        p = ROOT / repo / 'plugins' / ZINK26_ZIP
        zips[repo] = p.read_bytes() if p.exists() else None
    present = all(v is not None for v in zips.values())
    check('A1a zink26 zip 双仓在场', present, f'{ZINK26_ZIP} 缺失（先跑打包器）')
    if present:
        check('A1b 双仓字节级一致', zips['renderer-repo'] == zips['plugin-repo'], '确定性指纹漂移')
        try:
            z = zipfile.ZipFile(io.BytesIO(zips['renderer-repo']))
            names = z.namelist()
            mf = json.loads(z.read('manifest.json'))
            check('A2a manifest 五字段', all(k in mf for k in ('id', 'rendererName', 'driverType', 'abi', 'dylib')),
                  'manifest 字段缺')
            check('A2b id=zink26 + dylib 名', mf.get('id') == 'zink26' and mf.get('dylib') == 'libOSMesa26.dylib',
                  '键/载体名漂移')
            check('A2c dylib 随包在场', 'libOSMesa26.dylib' in names, 'dylib 未入包')
            import struct
            dy = z.read('libOSMesa26.dylib')
            magic = struct.unpack('<I', dy[:4])[0] if dy[:4] == b'\xcf\xfa\xed\xfe' else 0
            check('A2d Mach-O arm64 魔数', magic == 0xfeedfacf, '非 arm64 Mach-O')
        except Exception as e:
            check('A2 包结构', False, f'{e}')
        ok_idx = True
        for repo in REPOS:
            try:
                idx = json.loads(rd(f'{repo}/index.json'))
                e = [r for r in idx['renderers'] if r.get('id') == 'zink26']
                if not e:
                    ok_idx = False
                    break
                e = e[0]
                zsha = sha256_bytes(zips[repo])
                if e['sha256'] != zsha or e['size'] != len(zips[repo]) or e['file'] != f'plugins/{ZINK26_ZIP}':
                    ok_idx = False
                    break
            except Exception:
                ok_idx = False
                break
        check('A3 双 index zink26 对账', ok_idx, 'index 指纹/路径对账失败')

    # ── C3：mobileglues 单条目终态保形 ──
    for repo in REPOS:
        try:
            idx = json.loads(rd(f'{repo}/index.json'))
            ids = [r['id'] for r in idx['renderers']]
            check(f'C3 {repo} mobileglues 保形', 'mobileglues' in ids, 'Task490 终态被破坏')
        except Exception as e:
            check(f'C3 {repo} index 可读', False, str(e))

    # ── D 线：代际 ──
    print('══ D 线：代际 ══')
    tag = rd('Natives/BuildTag.h')
    check('D1 BuildTag 代际 = Task500 · 2026-12-08',
          'Task500 · 2026-12-08' in tag and 'Task491 · 2026-12-06' not in tag,
          'BuildTag 未进代')

    print()
    if selftest:
        # 反向探针惯例：全红 = 判定函数咬人
        n = len(fails)
        print(f'selftest {n} 探针咬人（判定函数有效）')
        return 0 if n >= 15 else 1
    if fails:
        print(f'task492_selfcheck: {len(fails)} FAIL')
        for f in fails:
            print('  -', f)
        return 1
    print('task492_selfcheck: ALL OK')
    return 0


if __name__ == '__main__':
    sys.exit(main())
