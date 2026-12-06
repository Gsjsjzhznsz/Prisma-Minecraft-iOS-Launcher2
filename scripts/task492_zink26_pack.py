#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task492 zink 最新版渲染器插件包打包器（确定性 zip 家法 Task488/489/490 延续）。

用户钦定（2026-12-06）：
  「把zink最新版本添加进来，非mesa25，不是直接替换25，而是加到插件仓库，不内置」
  —— ① 本体 = Mesa 26.3.1（上游最新稳定 2026-11-18；内置 vendored Mesa 25.0.7
     zink 档不替换不回退——「不是直接替换25」）；② 渠道 = 渲染器插件仓库双仓
     上架（renderer-repo + plugin-repo 同 payload 字节级一致）——「加到插件仓库」；
     ③ 零内置——app 主构建/Framewærks 不触碰；④ 非插件渠道的内置 Mesa 25.0.7
     zink 档（libOSMesa.8.dylib + ZinkConfig 链）全链保形。

版本体系（钦定规则延续「每次要改一下」）：
  zink26 插件版本 = Mesa 上游版本号（26.3.1）——本体换代即版本换代，天然升位。

会话链（零启动器改动面——插件机制原生消化）：
  manifest dylib=libOSMesa26.dylib → AMETHYST_RENDERER=libOSMesa26.dylib
  → [renderer hasPrefix:@"libOSMesa"] 前缀命中 zink 分支（egl_bridge
  GALLIUM_DRIVER=zink + set_osm_bridge_tbl；JavaLauncher ZinkConfig 环境变量
  调优 + Task283 MC 版本感知 GL 下限 + Task486 zink 键归一全复用）
  → Ame429 渲染器插件装载（AME429_RENDERER_PLUGIN_DIR 绝对路径 dlopen，
  Task475 名字遮蔽根修：插件目录真身，防被内置 libOSMesa.8.dylib 遮蔽）
  → zink 运行时 dlopen("libMoltenVK.dylib")（补丁 VK_LIBNAME；随包 MoltenVK
  rpath 查找 = vendored 25.0.7 装机语义同源）。

本体来源（血统留档）：
  Mesa 26.3.1 tar.xz（archive.mesa3d.org）+ patches/mesa-zink26-osmesa-revive.patch
  （Task492：25.0.7 osmesa target/frontends 回植——Mesa 25.1.0 官方移除 OSMesa
  upstream 027ccd96；VK_LIBNAME→libMoltenVK.dylib；postprocess 随 25.1 摘除）
  + Makefile dep_zink26（meson cross arm64 iOS；gallium-drivers=zink,softpipe）
  = zink26-build workflow（macos-15）artifact 产物。

确定性判例（Task488/489 延续）：ZipInfo.date_time 固定——writestr 默认时间戳头
使每仓落盘 sha 必漂，双仓字节级一致唯一靠固定时间戳。
"""
import hashlib
import io
import json
import shutil
import sys
import zipfile
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REPOS = ('renderer-repo', 'plugin-repo')

# ── 版本面（每次发版改这里：跟随 Mesa 上游版本号）──
ZINK26_VERSION = "26.3.1"
ZINK26_ZIP = f"zink26-{ZINK26_VERSION}.zip"
ZINK26_DYLIB = "libOSMesa26.dylib"
FIXED_DT = (2026, 12, 6, 0, 0, 0)   # 首发代固定时间戳 = 同 payload 复打字节级稳定

# ── 本体指纹锚（zink26-build workflow artifact 产物；运行前必须存在）──
DYLIB_SRC = Path("/home/z/my-project/download/zink26/libOSMesa26.dylib")

MANIFEST = {
    "id": "zink26",
    "name": "Zink（Mesa 26.3.1）渲染器插件",
    "version": ZINK26_VERSION,
    "rendererName": "Zink 26.3.1 (iOS)",
    "driverType": "zink",
    "abi": ["arm64"],
    "dylib": ZINK26_DYLIB,
    "description": (
        "Zink 渲染器插件包：Mesa 26.3.1（上游最新稳定，2026-11-18）OSMesa 前端 + "
        "zink 驱动（GL→Vulkan→MoltenVK→Metal）。OSMesa 前端随 Mesa 25.1 官方移除"
        "（upstream 027ccd96），本包由 Task492 复活补丁将 25.0.7 的 osmesa "
        "target/frontends 回植 26.3.1 源码树构建（meson cross arm64 iOS，"
        "gallium-drivers=zink,softpipe，llvm=disabled；zink 运行时 dlopen 随包 "
        "libMoltenVK.dylib，构建期零 Vulkan 链接面）。会话链零启动器改动："
        "libOSMesa 前缀命中启动器 zink 分支（GALLIUM_DRIVER=zink + OSMesaMakeCurrent "
        "呈现桥 + ZinkConfig 按机型 GPU 代际自动调优 + MC 26.x 光照引擎 GL 4.5 "
        "自动抬升），Ame429 插件装载绝对路径 dlopen 防内置件遮蔽。安装后在设置→渲染器"
        "选择该档位（renderer key = zink26）。与内置 Mesa 25.0.7 zink 档并存不替换，"
        "装哪档、用哪档，随时可切。"
    ),
}

INDEX_ENTRY_SUMMARY = (
    "Zink 渲染器插件包（Mesa 26.3.1 = 上游最新稳定）：GL→Vulkan→Metal，OSMesa 前端"
    "复活补丁回植构建（Task492；Mesa 25.1 起官方移除 OSMesa）。zink 运行时 dlopen "
    "随包 MoltenVK，ZinkConfig 机型代际自动调优全生效。与内置 Mesa 25.0.7 zink 档并存，"
    "不替换、不内置。安装后在设置→渲染器选择该档位。"
)


def main():
    if not DYLIB_SRC.exists():
        print(f"FATAL: dylib missing: {DYLIB_SRC}（先从 zink26-build artifact 下载放置）")
        return 1

    dylib_bytes = DYLIB_SRC.read_bytes()
    sha = hashlib.sha256(dylib_bytes).hexdigest()
    size = len(dylib_bytes)
    print(f"[zink26] dylib {ZINK26_DYLIB}: {size} B sha256={sha[:16]}…")

    manifest = dict(MANIFEST)
    # 产地指纹回填（血统可审计）
    manifest["description"] += (
        f" 本体指纹：arm64 {size} B sha256 {sha[:16]}…（zink26-build workflow "
        f"Mesa {ZINK26_VERSION} CI 构建，Task492 复活补丁代）。"
    )

    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
        m = json.dumps(manifest, ensure_ascii=False, indent=2) + "\n"
        zi = zipfile.ZipInfo("manifest.json", date_time=FIXED_DT)
        zi.compress_type = zipfile.ZIP_DEFLATED
        zi.external_attr = 0o644 << 16
        z.writestr(zi, m)
        zi2 = zipfile.ZipInfo(ZINK26_DYLIB, date_time=FIXED_DT)
        zi2.compress_type = zipfile.ZIP_DEFLATED
        zi2.external_attr = 0o755 << 16
        z.writestr(zi2, dylib_bytes)
    payload = buf.getvalue()
    zip_sha = hashlib.sha256(payload).hexdigest()
    print(f"[zink26] zip {ZINK26_ZIP}: {len(payload)} B sha256={zip_sha[:16]}…")

    today = date.today().isoformat()
    for repo in REPOS:
        base = ROOT / repo
        (base / "plugins").mkdir(exist_ok=True)
        (base / "plugins" / ZINK26_ZIP).write_bytes(payload)

        idx_path = base / "index.json"
        idx = json.loads(idx_path.read_text())
        # 清理历史 zink26 包（防复活；本次为首发代——防御式保留）
        idx["renderers"] = [r for r in idx["renderers"] if not str(r.get("id", "")).startswith("zink26")]
        idx["renderers"].append({
            "id": "zink26",
            "name": "Zink（Mesa 26.3.1）",
            "version": ZINK26_VERSION,
            "author": "Prisma",
            "summary": INDEX_ENTRY_SUMMARY,
            "file": f"plugins/{ZINK26_ZIP}",
            "size": len(payload),
            "sha256": zip_sha,
            "official": True,
        })
        idx["updated"] = today
        idx_path.write_text(json.dumps(idx, ensure_ascii=False, indent=2) + "\n")
        print(f"[zink26] {repo}/index.json updated -> renderers={[r['id'] for r in idx['renderers']]}")

    # 旧代 zink 包清场（防复活，Task490 家法）
    for repo in REPOS:
        for old in (ROOT / repo / "plugins").glob("zink26-*.zip"):
            if old.name != ZINK26_ZIP:
                old.unlink()
                print(f"[zink26] retired {repo}/plugins/{old.name}")

    print("[zink26] done.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
