#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task489 渲染器双包换代打包器（确定性 zip；双仓同 payload 字节级一致）。

用户钦定（2026-12-05）：
  ① 「是的要打包 mobileglues」——真·MobileGlues 渲染器上架渲染器仓库
     （Task475 架构：渲染器本体不内置 = 在线下载；本轮新增第二个官方渲染器档）。
  ② 版本体系换代：「MobileGL 后面版本号通常是 dev26xxxx（每次重打随日期），
     MobileGlues 我之前修改适配 26.3 的版本是 2.0.18（2.0.x 血统）」。

产物面：
  A. mobilegl-dev 1.0.2 → dev261205（MobileGL 版本体系 dev+YYMMDD 换代；
     dylib 本体字节零动 = Task487 补丁代 28490080…，16447088B）
  B. mobileglues 2.0.22 新上架（真 MobileGlues；本体 = Makefile dep_mg CI
     源码构建产物 Task483 轮 IPA 提取，MobileGlues-cpp 源码树 REVISION 22；
     用户 26.3 适配代 2.0.18 = REVISION 18 血统延续；REVISION 8 起自带
     glslang 发射侧 swizzle 空判 = Task487 同族 convertSwizzle 空指针自带免疫）
  C. 双仓（renderer-repo / plugin-repo）index.json renderers[] 同步：
     mobilegl 条目指纹回填 + mobileglues 条目追加（renderers[0] 恒 mobilegl，
     历史 gate renderers[0] 断言保形）
  D. 旧载体退役：mobilegl-dev-1.0.2.zip 双仓摘除

确定性判例（Task488）：ZipInfo.date_time 固定 (2026,12,5,0,0,0)——writestr
默认时间戳头使每仓落盘 sha 必漂，双仓字节级一致唯一靠固定时间戳。
"""
import hashlib
import io
import json
import shutil
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REPOS = ('renderer-repo', 'plugin-repo')
FIXED_DT = (2026, 12, 5, 0, 0, 0)

# ── 指纹锚 ──
MOBILEGL_DYLIB_SHA = ("2849008007723cfb2f013662ec8b85104a2207746f84e25dc974a5daf9ac9c23")
MOBILEGL_DYLIB_SIZE = 16447088
MGLUES_DYLIB_SHA = ("8e782710b125828c1b0dd5cbceca099bb92def3f1563c96bc5809a8b349c3822")
MGLUES_DYLIB_SIZE = 4142128
# 本体来源：Task483 轮 CI 产物（com.prisma-devs.prisma-ios.ipa/Payload/
# AngelAuraAmethyst.app/Frameworks/libmobileglues.dylib），沙箱留存路径：
MGLUES_DYLIB_SRC = Path("/home/z/my-project/download/task483_dl/inner/"
                        "com.prisma-devs.prisma-ios.ipa/Payload/"
                        "AngelAuraAmethyst.app/Frameworks/libmobileglues.dylib")

OLD_DEV_ZIP = "mobilegl-dev-1.0.2.zip"
NEW_DEV_ZIP = "mobilegl-dev-dev261205.zip"
GLUES_ZIP = "mobileglues-2.0.22.zip"

MANIFEST_DEV = {
    "id": "mobilegl-dev",
    "name": "MobileGL（iOS 适配档）渲染器插件",
    "version": "dev261205",
    "rendererName": "MobileGL (iOS)",
    "driverType": "mobileglues",
    "abi": ["arm64"],
    "dylib": "libmobileglues.dylib",
    "description": (
        "MobileGL（MobileGL-Dev/MobileGL 上游，Witch fork Ynnyny/MobileGL-fix "
        "GIT@8df5508, LGPL-2.1）iOS 适配档渲染器插件包，dev261205 代（版本体系换代 = "
        "用户钦定 MobileGL 版本号 dev26xxxx：dev+YYMMDD 每次重打随当日日期，"
        "1.0.2 → dev261205 = 2026-12-05 打包代，Task489）。本体 = 同一二进制"
        "（GIT@8df5508）+ Task487 四字节补丁：vendored glslang GlslangToSpv.cpp:2431"
        "（visitBinary EOpVectorSwizzle）等三处 convertSwizzle 调用点对非 Aggregate "
        "右子零判空，首次 MakeCurrent 的 InitializeBlitResources blit 程序链接踩中 "
        "*nullptr 虚调用（hs_err_pid23916 逐字节定谳），补丁在 convertSwizzle 入口加 "
        "cbz 空判（0x52c8bc mov x19,x1 -> cbz x0,+0x104 到 epilogue），空 swizzle "
        "选择子软降级为编译/链接失败而非进程段错误；尺寸不变（16447088B），sha256 "
        "fd907f65… → 28490080…。MobileGL ≠ MobileGlues 两个不同渲染器（Task488 "
        "名称纠错；真 MobileGlues 走 mobileglues 插件包）。dylib 真身随包（源①优先"
        "装载；egl_bridge Task475 插件目录绝对路径 dlopen 与 LWJGL java.library.path "
        "同源同文件）。driver.json 仅收录启动链 init_loadMobileGluesConfig 已消费的"
        "真实键。"),
}

MANIFEST_GLUES = {
    "id": "mobileglues",
    "name": "MobileGlues（iOS 适配档）渲染器插件",
    "version": "2.0.22",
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
        "（renderer key = mobileglues）"),
}

SUMMARY_DEV = (
    "MobileGL 渲染器插件包（MobileGL 本体，Witch fork 8df5508 代 + Task487 补丁）："
    "16 旋钮调优面 + 着色器缓存；名称纠错（MobileGL ≠ MobileGlues，两个不同渲染器）；"
    "1.0.1 修复首次 MakeCurrent 设备创建期 glslang convertSwizzle 空对象段错误"
    "（原 1.0.0 在本机启动即崩 hs_err_pid23916 同签名）；版本体系 dev26xxxx"
    "（用户钦定，每次重打随当日日期换代，dev261205 = 2026-12-05 打包代）。"
    "安装后在设置→渲染器选择该档位。")

SUMMARY_DEV_MIRROR = (
    "MobileGL 渲染器插件包（MobileGL 本体，Witch fork 8df5508 代 + Task487 补丁）："
    "16 旋钮调优面 + 着色器缓存；名称纠错（MobileGL ≠ MobileGlues）；"
    "1.0.1 修复 glslang convertSwizzle 空对象段错误（1.0.0 必现崩溃代）；"
    "版本体系 dev26xxxx（dev261205 = 2026-12-05 打包代）。"
    "（插件仓库同源镜像：安装走「渲染器仓库」页安装链）")

SUMMARY_GLUES = (
    "MobileGlues 渲染器插件包（真·MobileGlues 本体，MobileGlues-cpp 源码树 CI 构建，"
    "REVISION 22 = 2.0.22）：经典 MobileGlues 会话，config.json 全量偏好生效"
    "（FSR1 / 分辨率 / 后端）；用户 26.3 适配代 2.0.18（REVISION 18）血统延续；"
    "REVISION 8 起自带 glslang 发射侧 swizzle 空判（Task487 同族崩溃自带免疫）。"
    "安装后在设置→渲染器选择该档位。")

SUMMARY_GLUES_MIRROR = (
    "MobileGlues 渲染器插件包（真·MobileGlues 本体，MobileGlues-cpp 源码树 CI 构建，"
    "REVISION 22 = 2.0.22）：经典 MobileGlues 会话，config.json 全量偏好生效"
    "（FSR1 / 分辨率 / 后端）；用户 26.3 适配代 2.0.18 血统延续。"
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
    old_dev_zp = ROOT / 'renderer-repo' / 'plugins' / OLD_DEV_ZIP
    if not old_dev_zp.is_file():
        print(f'FATAL: 旧包 {OLD_DEV_ZIP} 缺席（打包前状态不符）')
        return 1
    with zipfile.ZipFile(old_dev_zp) as z:
        mg_dylib = z.read('libmobileglues.dylib')
        driver_json = z.read('driver.json')
    if sha256(mg_dylib) != MOBILEGL_DYLIB_SHA or len(mg_dylib) != MOBILEGL_DYLIB_SIZE:
        print('FATAL: 旧包内 MobileGL dylib 指纹非补丁代')
        return 1

    if not MGLUES_DYLIB_SRC.is_file():
        print(f'FATAL: MobileGlues CI 产物缺席: {MGLUES_DYLIB_SRC}')
        return 1
    glues_dylib = MGLUES_DYLIB_SRC.read_bytes()
    if sha256(glues_dylib) != MGLUES_DYLIB_SHA or len(glues_dylib) != MGLUES_DYLIB_SIZE:
        print('FATAL: MobileGlues dylib 指纹/尺寸非 Task483 CI 锚代')
        return 1

    # ── ② 打包（同 payload 双写字节级一致）──
    dev_files = [
        ('manifest.json', (json.dumps(MANIFEST_DEV, ensure_ascii=False,
                                      indent=2) + '\n').encode('utf-8')),
        ('driver.json', driver_json),
        ('libmobileglues.dylib', mg_dylib),
    ]
    glues_files = [
        ('manifest.json', (json.dumps(MANIFEST_GLUES, ensure_ascii=False,
                                      indent=2) + '\n').encode('utf-8')),
        ('libmobileglues.dylib', glues_dylib),
    ]
    dev_zip = deterministic_zip(dev_files)
    glues_zip = deterministic_zip(glues_files)

    dev_sha, glues_sha = sha256(dev_zip), sha256(glues_zip)
    dev_manifest_sha = sha256(mg_dylib)
    glues_manifest_sha = sha256(glues_dylib)
    print(f'[pack] {NEW_DEV_ZIP}  size={len(dev_zip)} sha256={dev_sha}')
    print(f'[pack] {GLUES_ZIP}    size={len(glues_zip)} sha256={glues_sha}')

    for sub in REPOS:
        (ROOT / sub / 'plugins' / NEW_DEV_ZIP).write_bytes(dev_zip)
        (ROOT / sub / 'plugins' / GLUES_ZIP).write_bytes(glues_zip)
        (ROOT / sub / 'plugins' / OLD_DEV_ZIP).unlink(missing_ok=True)

    # ── ③ 双 index renderers[] 换代（renderers[0] 恒 mobilegl 保形）──
    for sub, sum_dev, sum_glues in (
            ('renderer-repo', SUMMARY_DEV, SUMMARY_GLUES),
            ('plugin-repo', SUMMARY_DEV_MIRROR, SUMMARY_GLUES_MIRROR)):
        ip = ROOT / sub / 'index.json'
        d = json.loads(ip.read_text(encoding='utf-8'))
        arr = d['renderers']
        dev_e = next((r for r in arr if r['id'] == 'mobilegl-dev'), None)
        if dev_e is None:
            errs.append(f'{sub}: mobilegl-dev 条目缺席')
            continue
        arr[:] = [r for r in arr if r['id'] != 'mobileglues']
        dev_e['version'] = 'dev261205'
        dev_e['summary'] = sum_dev
        dev_e['file'] = f'plugins/{NEW_DEV_ZIP}'
        dev_e['size'] = len(dev_zip)
        dev_e['sha256'] = dev_sha
        arr.append({
            'id': 'mobileglues',
            'name': 'MobileGlues（iOS 适配档）',
            'version': '2.0.22',
            'author': 'Prisma',
            'summary': sum_glues,
            'file': f'plugins/{GLUES_ZIP}',
            'size': len(glues_zip),
            'sha256': glues_sha,
            'official': True,
        })
        d['updated'] = '2026-12-05'
        ip.write_text(json.dumps(d, ensure_ascii=False, indent=2) + '\n',
                      encoding='utf-8')
        print(f'[index] {sub}/index.json renderers={[r["id"] for r in arr]}')

    # ── ④ 自检面 ──
    if dev_manifest_sha != MOBILEGL_DYLIB_SHA or glues_manifest_sha != MGLUES_DYLIB_SHA:
        errs.append('包内 dylib 指纹自检失败')
    for sub in REPOS:
        for fn, want_sha in ((NEW_DEV_ZIP, dev_sha), (GLUES_ZIP, glues_sha)):
            zp = ROOT / sub / 'plugins' / fn
            if not zp.is_file():
                errs.append(f'{sub}/{fn} 落盘缺席')
            elif sha256(zp.read_bytes()) != want_sha:
                errs.append(f'{sub}/{fn} 双仓指纹不一致')
        if (ROOT / sub / 'plugins' / OLD_DEV_ZIP).exists():
            errs.append(f'{sub}/{OLD_DEV_ZIP} 退役失败')
    if errs:
        for e in errs:
            print('FAIL', e)
        return 1
    print('task489_renderer_pack: ALL OK')
    return 0


if __name__ == '__main__':
    sys.exit(main())
