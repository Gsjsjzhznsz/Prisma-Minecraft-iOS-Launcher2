#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task490 渲染器通道收敛打包器（确定性 zip；双仓同 payload 字节级一致）。

用户钦定（2026-12-05 两连）：
  ① Task489「是的要打包 mobilegluse。modilegl 后面版本号通常是 dev26xxxx，
     modilegluse 我之前修改适配 26.3 的版本是 2.0.18」——真·MobileGlues 以
     mobileglues 2.0.22 上架（2.0.x 血统）。
  ② Task490「我就要内置 modilegl。插件只有 modilegluse」——渲染器通道收敛
     终局：MobileGL 唯一渠道 = 内置随包件（Natives/resources/Frameworks/
     libMobileGL.dylib，Task487 补丁代 28490080…），mobilegl-dev 插件包双仓
     退役摘除；本打包器收敛为 mobileglues 单包（渲染器仓库/插件仓库唯一
     现役渲染器档）。

版本体系两分（钦定留档，后续发版每次要改一下）：
  · MobileGlues = 2.0.x（用户 26.3 适配代 2.0.18 = REVISION 18 血统；现行
    REVISION 22 = 2.0.22）——每次重打升 2.0.x 末位并同步 manifest/index/门禁。
  · MobileGL = dev26xxxx（dev+YYMMDD）——仅为未来若重新为 MobileGL 出插件
    包时启用（Task489 语义留档）；现行内置渠道版本随 app 构建代际（BuildTag）。

产物面（每次运行全量重打）：
  · mobileglues-<VER>.zip 双仓写盘（manifest + dylib 真身；driver.json 不随包
    = MG config 纯透传语义）
  · 双 index renderers[] = [mobileglues] 单条目（指纹实测回填 + updated 今日）
  · 退役载体防复活：mobilegl-dev-*.zip / mobileglues-dev-*.zip 双仓清场

确定性判例（Task488/489 延续）：ZipInfo.date_time 固定——writestr 默认时间戳
头使每仓落盘 sha 必漂，双仓字节级一致唯一靠固定时间戳。
"""
import hashlib
import io
import json
import sys
import zipfile
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REPOS = ('renderer-repo', 'plugin-repo')

# ── 版本面（每次发版改这里：mobileglues 升 2.0.x；dev26xxxx 留档未来 MobileGL 包）──
GLUES_VERSION = "2.0.22"
GLUES_ZIP = f"mobileglues-{GLUES_VERSION}.zip"
FIXED_DT = (2026, 12, 5, 0, 0, 0)   # 与首发代一致 = 同 payload 复打字节级稳定

# ── 本体指纹锚（Makefile dep_mg CI 源码构建产物，Task483 轮 IPA 实锚提取）──
MGLUES_DYLIB_SHA = ("8e782710b125828c1b0dd5cbceca099bb92def3f1563c96bc5809a8b349c3822")
MGLUES_DYLIB_SIZE = 4142128
MGLUES_DYLIB_SRC = Path("/home/z/my-project/download/task483_dl/inner/"
                        "com.prisma-devs.prisma2-ios.ipa/Payload/"
                        "AngelAuraAmethyst.app/Frameworks/libmobileglues.dylib")

# ── 退役载体通配（Task490 收敛防复活）──
RETIRED_GLOBS = ('mobilegl-dev-*.zip', 'mobileglues-dev-*.zip', 'mobileglues-demo-*.zip')

MANIFEST_GLUES = {
    "id": "mobileglues",
    "name": "MobileGlues（iOS 适配档）渲染器插件",
    "version": GLUES_VERSION,
    "rendererName": "MobileGlues (iOS)",
    "driverType": "mobileglues",
    "abi": ["arm64"],
    "dylib": "libmobileglues.dylib",
    "description": (
        "MobileGlues（MobileGlues-cpp 源码树 iOS 构建，LGPL-2.1）渲染器插件包，"
        "2.0.22 代 = 用户钦定 26.3 适配代 2.0.18（REVISION 18，Task190-213 渲染器"
        "修复纪）血统延续至现行源码树 REVISION 22（18→22：bundle id 重编 / identity "
        "缓存代际 / 上游 sync，Task214-223 判例链）。REVISION 8 起自带 glslang 发射侧 "
        "swizzle 空判（Task487 同族 convertSwizzle 空指针崩溃自带免疫，2.0.7 装机实锚 "
        "后源码级根治）。经典 MobileGlues 会话语义：config.json 生效（FSR1 / 分辨率 / "
        "backend 全量偏好联动，Task83/130/166 判例），driver.json 不随包 = MG config "
        "纯透传（init_loadMobileGluesConfig 零覆盖层）。本体 = Makefile dep_mg CI "
        "源码构建产物（Task483 轮 CI 实锚，arm64 4142128B sha256 8e782710…，"
        "MobileGlues-cpp REVISION 22 代）；安装后在设置→渲染器选择该档位"
        "（renderer key = mobileglues）。Task490 通道收敛：本包 = 渲染器仓库唯一"
        "现役档，MobileGL 走内置随包件不再出包。"),
}

SUMMARY_GLUES = (
    "MobileGlues 渲染器插件包（真·MobileGlues 本体，MobileGlues-cpp 源码树 CI 构建，"
    "REVISION 22 = 2.0.22）：经典 MobileGlues 会话，config.json 全量偏好生效"
    "（FSR1 / 分辨率 / 后端）；用户 26.3 适配代 2.0.18（REVISION 18）血统延续；"
    "REVISION 8 起自带 glslang 发射侧 swizzle 空判（Task487 同族崩溃自带免疫）。"
    "MobileGL 为内置随包组件（Task490 通道收敛，无需安装）。"
    "安装后在设置→渲染器选择该档位。")

SUMMARY_GLUES_MIRROR = (
    "MobileGlues 渲染器插件包（真·MobileGlues 本体，MobileGlues-cpp 源码树 CI 构建，"
    "REVISION 22 = 2.0.22）：经典 MobileGlues 会话，config.json 全量偏好生效"
    "（FSR1 / 分辨率 / 后端）；用户 26.3 适配代 2.0.18 血统延续。"
    "MobileGL 为内置随包组件（Task490 通道收敛，无需安装）。"
    "（插件仓库同源镜像：安装走「渲染器仓库」页安装链）")


def sha256(b):
    return hashlib.sha256(b).hexdigest()


def deterministic_zip(files):
    """files: [(arcname, bytes)] —— 顺序写入，固定时间戳，DEFLATED。"""
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, 'w', zipfile.ZIP_DEFLATED) as z:
        for name, data in files:
            zi = zipfile.ZipInfo(name, date_time=FIXED_DT)
            zi.external_attr = 0o644 << 16
            zi.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(zi, data)
    return buf.getvalue()


def main():
    errs = []

    # ── ① 源载体收集 ──
    if not MGLUES_DYLIB_SRC.is_file():
        print(f'FATAL: MobileGlues CI 产物缺席: {MGLUES_DYLIB_SRC}')
        return 1
    glues_dylib = MGLUES_DYLIB_SRC.read_bytes()
    if sha256(glues_dylib) != MGLUES_DYLIB_SHA or len(glues_dylib) != MGLUES_DYLIB_SIZE:
        print('FATAL: MobileGlues dylib 指纹/尺寸非 CI 锚代（源树换代未同步指纹？）')
        return 1

    # ── ② 打包（同 payload 双写字节级一致）──
    glues_files = [
        ('manifest.json', (json.dumps(MANIFEST_GLUES, ensure_ascii=False,
                                      indent=2) + '\n').encode('utf-8')),
        ('libmobileglues.dylib', glues_dylib),
    ]
    glues_zip = deterministic_zip(glues_files)
    glues_sha = sha256(glues_zip)
    print(f'[pack] {GLUES_ZIP}  size={len(glues_zip)} sha256={glues_sha}')

    # ── ③ 双仓落盘 + 退役载体清场 ──
    for sub in REPOS:
        (ROOT / sub / 'plugins' / GLUES_ZIP).write_bytes(glues_zip)
        for pat in RETIRED_GLOBS:
            for old in (ROOT / sub / 'plugins').glob(pat):
                old.unlink()
                print(f'[retire] {sub}/plugins/{old.name} 摘除')

    # ── ④ 双 index renderers[] 收敛为单条目（指纹实测回填）──
    today = date.today().isoformat()
    for sub, summary in (('renderer-repo', SUMMARY_GLUES),
                         ('plugin-repo', SUMMARY_GLUES_MIRROR)):
        ip = ROOT / sub / 'index.json'
        d = json.loads(ip.read_text(encoding='utf-8'))
        d['renderers'] = [{
            'id': 'mobileglues',
            'name': 'MobileGlues（iOS 适配档）',
            'version': GLUES_VERSION,
            'author': 'Prisma',
            'summary': summary,
            'file': f'plugins/{GLUES_ZIP}',
            'size': len(glues_zip),
            'sha256': glues_sha,
            'official': True,
        }]
        d['updated'] = today
        ip.write_text(json.dumps(d, ensure_ascii=False, indent=2) + '\n',
                      encoding='utf-8')
        print(f'[index] {sub}/index.json renderers={[r["id"] for r in d["renderers"]]}')

    # ── ⑤ 自检面 ──
    for sub in REPOS:
        zp = ROOT / sub / 'plugins' / GLUES_ZIP
        if not zp.is_file() or sha256(zp.read_bytes()) != glues_sha:
            errs.append(f'{sub}/{GLUES_ZIP} 落盘缺席或指纹漂移')
        for pat in RETIRED_GLOBS:
            if list((ROOT / sub / 'plugins').glob(pat)):
                errs.append(f'{sub} 退役载体残留（{pat}）')
        d = json.loads((ROOT / sub / 'index.json').read_text(encoding='utf-8'))
        ids = [r['id'] for r in d['renderers']]
        if ids != ['mobileglues']:
            errs.append(f'{sub} renderers 收敛失败: {ids}')
    with zipfile.ZipFile(io.BytesIO(glues_zip)) as z:
        if 'driver.json' in z.namelist():
            errs.append('driver.json 混入（MG config 纯透传语义破坏）')
        if sha256(z.read('libmobileglues.dylib')) != MGLUES_DYLIB_SHA:
            errs.append('包内 dylib 指纹自检失败')
    if errs:
        for e in errs:
            print('FAIL', e)
        return 1
    print('task489_renderer_pack: ALL OK')
    return 0


if __name__ == '__main__':
    sys.exit(main())
