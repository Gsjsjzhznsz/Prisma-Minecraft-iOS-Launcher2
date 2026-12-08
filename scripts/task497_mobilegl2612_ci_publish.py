#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task497 mobilegl2612 渲染器插件包 CI 上架器（确定性 zip 家法 Task489/492 延续）。

★Task498 退役留档（2026-12-08）：mobilegl2612 插件通道已退役——其 CI 构建本体
（dev261207）转正为内置 vendored libMobileGL.dylib（渠道对调见
task498_mobilegl_builtin_swap.py）；本工具保留仅为历史判例与构建配方留档。
重跑将复活 mobilegl2612 插件条目（task497_selfcheck 防复活门会红），请勿运行。

用户钦定（2026-12-08）：「是把 MobileGL 更新到官方仓库的 12 月最新版本」
  —— ① 本体 = MobileGL-Dev/MobileGL @ 7a04609972a2886a55eab98e358f738dc37706ef
     （2026-12-07 上游最新快照 = 内置 dev261101（45ed759）之后的 12 月新一代）；
  ② 渠道 = 渲染器插件仓库双仓上架（renderer-repo + plugin-repo 同 payload
     字节级一致）；③ 零内置 —— 内置 vendored libMobileGL.dylib（dev261101，
     sha256 9eafd764… / 16507104B）字节零触碰，插件件按装载序优先，与内置并存
     不替换（Task475/494/495 装载链原生消化，零启动器改动面）；④ Task487 血统
     glslang convertSwizzle 判空守卫随源码进构建（part 1/2 源码补丁器），发布前
     marker 二进制在场执法。

版本体系（钦定规则「MobileGL = dev26xxxx；每次发版必须改版本号」）：
  mobilegl2612 插件版本 = 上游快照日期 dev261207（2026-12-07 快照，12-08 CI 构建）。

会话链（零启动器改动面——插件机制原生消化）：
  manifest id=mobilegl2612 / dylib=libMobileGL.dylib（精确 strcmp 路由唯一合法名，
  isMobileGLRenderer）→ AMETHYST_RENDERER=libMobileGL.dylib → ame495 preflight
  插件目录绝对路径 dlopen（先于内置；@rpath 去重 = 插件镜像胜出，Task475/494/495
  链）→ egl_bridge MOBILEGL_BACKEND_TYPE=DirectVulkan（DirectGLES 走设置档）→
  MobileGL 会话（OpenGL 4.6 Core：DirectVulkan→MoltenVK→Metal / DirectGLES）。

用法: python3 task497_mobilegl2612_ci_publish.py <path/to/libMobileGL.dylib>
幂等：同 payload 重跑 → index/zip 无字节变化 → 调用方 git diff 判空跳过提交。
"""
import hashlib
import io
import json
import re
import sys
import zipfile
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REPOS = ('renderer-repo', 'plugin-repo')

# ── 版本面（每次发版改这里：跟随上游快照日期 dev26xxxx）──
MOBILEGL2612_VERSION = "dev261207"
MOBILEGL2612_ZIP = f"mobilegl2612-{MOBILEGL2612_VERSION}.zip"
MOBILEGL2612_DYLIB = "libMobileGL.dylib"
MOBILEGL2612_UPSTREAM = "MobileGL-Dev/MobileGL@7a04609972a2886a55eab98e358f738dc37706ef"
FIXED_DT = (2026, 12, 8, 0, 0, 0)   # 首发代固定时间戳 = 同 payload 复打字节级稳定

# ── Task487 血统守卫 marker（二进制在场执法）──
GUARD_MARKER = b"prisma-glslang-swizzle-nullguard-rev4"

# ── 内置件零触碰锚（审计留档；CI 发布 job 末尾另有 shasum 终局执法）──
BUILTIN_DYLIB_SHA256 = "9eafd764c0becd0c43896222b9cc9861b5969c93b83945b41ca3d86565678c1c"
BUILTIN_DYLIB_SIZE = 16507104

MANIFEST = {
    "id": "mobilegl2612",
    "name": "MobileGL（12 月最新版 dev261207）渲染器插件",
    "version": MOBILEGL2612_VERSION,
    "rendererName": "MobileGL dev261207 (iOS)",
    "driverType": "mobilegl",
    "abi": ["arm64"],
    "dylib": MOBILEGL2612_DYLIB,
    "description": (
        "MobileGL 渲染器插件包（上游 12 月最新快照 dev261207 = "
        "MobileGL-Dev/MobileGL@7a046099，2026-12-07；iOS arm64 源码 CI 构建，"
        "Witch dep_mobilegl 已验证配方：MOBILEGL_IOS=ON + iphoneos SDK + "
        "随包 libMoltenVK/libc++_cxx23/libc++abi_cxx23 链接面）。Task487 血统 "
        "glslang convertSwizzle 判空守卫随源码进构建（marker 二进制在场执法），"
        "Task485/487 装机病历自带免疫。上游 12 月新增：Magma 大写入 device-local "
        "化、monolith 单 renderer 保持、DirectGLES 采样器 '__' 前缀黑屏修复等。"
        "后端 DirectVulkan / DirectGLES 两档（设置→MobileGL 高级后端，"
        "MOBILEGL_BACKEND_TYPE 运行时切换）。安装后在设置→渲染器选择该档位"
        "（renderer key = mobilegl2612）；插件件按装载序优先于内置 MobileGL "
        "dev261101，并存不替换、不内置。"
    ),
}

INDEX_ENTRY_SUMMARY = (
    "MobileGL 渲染器插件包（上游 12 月最新快照 dev261207 = MobileGL-Dev/MobileGL"
    "@7a046099，2026-12-07）：iOS arm64 源码 CI 构建，Task487 血统 glslang swizzle "
    "判空守卫随源码进构建（Task485/487 病历自带免疫）；后端 DirectVulkan/"
    "DirectGLES 两档可选。与内置 MobileGL dev261101 并存，按装载序插件件优先，"
    "不替换、不内置。安装后在设置→渲染器选择该档位。"
)


def _validate_manifest(m):
    """安装器 pl429_validateRendererManifest 同口径预检（响亮失败，防上架即拒）。"""
    assert re.fullmatch(r"[a-z0-9][a-z0-9._-]{2,63}", m["id"]), "id 口径违规"
    assert m["id"] != "renderer", "id 不得为 renderer"
    assert 1 <= len(m["rendererName"]) <= 64, "rendererName 超长"
    assert 1 <= len(m["driverType"]) <= 32, "driverType 超长"
    assert 1 <= len(m["version"]) <= 32, "version 超长"
    assert "arm64" in m["abi"], "abi 必须含 arm64"
    d = m["dylib"]
    assert d.endswith(".dylib") and "/" not in d and not d.startswith(".") and ".." not in d and len(d) <= 128, \
        "dylib 字段必须是包根裸文件名"


def main():
    if len(sys.argv) != 2:
        print("usage: task497_mobilegl2612_ci_publish.py <path/to/libMobileGL.dylib>")
        return 2
    dylib_src = Path(sys.argv[1])
    if not dylib_src.is_file():
        print(f"FATAL: dylib missing: {dylib_src}（mobilegl2612-build workflow 产物）")
        return 1
    dylib_bytes = dylib_src.read_bytes()

    # ── 本体执法：arm64 thin Mach-O + Task487 守卫 marker 二进制在场 ──
    if dylib_bytes[:4] != b"\xcf\xfa\xed\xfe":
        print("FATAL: not a thin MH_MAGIC_64 Mach-O (unexpected header)")
        return 1
    cputype = int.from_bytes(dylib_bytes[4:8], "little")
    if cputype != 0x0100000C:
        print(f"FATAL: not arm64 (cputype=0x{cputype:X})")
        return 1
    if GUARD_MARKER not in dylib_bytes:
        print("FATAL: Task487 guard marker absent from binary —— 守卫未进构建，拒绝上架")
        return 1
    sha = hashlib.sha256(dylib_bytes).hexdigest()
    size = len(dylib_bytes)
    print(f"[mobilegl2612] dylib {MOBILEGL2612_DYLIB}: {size} B sha256={sha[:16]}…")
    print("[mobilegl2612] guard marker present in binary（Task487 血统执法通过）")

    manifest = dict(MANIFEST)
    manifest["description"] += (
        f" 本体指纹：arm64 {size} B sha256 {sha[:16]}…（mobilegl2612-build workflow "
        f"{MOBILEGL2612_UPSTREAM} CI 源码构建 + glslang 判空守卫代）。"
    )
    _validate_manifest(manifest)

    # ── 确定性 zip（manifest.json 0644 + dylib 0755，zink26 家法）──
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
        m = json.dumps(manifest, ensure_ascii=False, indent=2) + "\n"
        zi = zipfile.ZipInfo("manifest.json", date_time=FIXED_DT)
        zi.compress_type = zipfile.ZIP_DEFLATED
        zi.external_attr = 0o644 << 16
        z.writestr(zi, m)
        zi2 = zipfile.ZipInfo(MOBILEGL2612_DYLIB, date_time=FIXED_DT)
        zi2.compress_type = zipfile.ZIP_DEFLATED
        zi2.external_attr = 0o755 << 16
        z.writestr(zi2, dylib_bytes)
    payload = buf.getvalue()
    zip_sha = hashlib.sha256(payload).hexdigest()
    print(f"[mobilegl2612] zip {MOBILEGL2612_ZIP}: {len(payload)} B sha256={zip_sha[:16]}…")

    today = date.today().isoformat()
    for repo in REPOS:
        base = ROOT / repo
        (base / "plugins").mkdir(exist_ok=True)
        (base / "plugins" / MOBILEGL2612_ZIP).write_bytes(payload)

        idx_path = base / "index.json"
        idx = json.loads(idx_path.read_text())
        # 历史 mobilegl2612 代清场（防复活；mobileglues/zink26 等其余条目原样保留）
        idx["renderers"] = [r for r in idx["renderers"]
                            if not str(r.get("id", "")).startswith("mobilegl2612")]
        idx["renderers"].append({
            "id": "mobilegl2612",
            "name": "MobileGL（12 月最新版 dev261207）",
            "version": MOBILEGL2612_VERSION,
            "author": "Prisma",
            "summary": INDEX_ENTRY_SUMMARY,
            "file": f"plugins/{MOBILEGL2612_ZIP}",
            "size": len(payload),
            "sha256": zip_sha,
            "official": True,
        })
        idx["updated"] = today
        idx_path.write_text(json.dumps(idx, ensure_ascii=False, indent=2) + "\n")
        print(f"[mobilegl2612] {repo}/index.json updated -> "
              f"renderers={[r['id'] for r in idx['renderers']]}")

    # 旧代 mobilegl2612 包清场（防复活，Task490/492 家法）
    for repo in REPOS:
        for old in (ROOT / repo / "plugins").glob("mobilegl2612-*.zip"):
            if old.name != MOBILEGL2612_ZIP:
                old.unlink()
                print(f"[mobilegl2612] retired {repo}/plugins/{old.name}")

    # ── 内置件零触碰终局校验（本地/CI checkout 在场时执法）──
    builtin = ROOT / "Natives/resources/Frameworks/libMobileGL.dylib"
    if builtin.is_file():
        bsha = hashlib.sha256(builtin.read_bytes()).hexdigest()
        bsize = builtin.stat().st_size
        if bsha != BUILTIN_DYLIB_SHA256 or bsize != BUILTIN_DYLIB_SIZE:
            print(f"FATAL: builtin libMobileGL.dylib drifted ({bsize}B sha256={bsha[:16]}…) —— 零触碰红线")
            return 1
        print(f"[mobilegl2612] builtin zero-touch verified（{bsize}B sha256={bsha[:16]}…）")

    print("[mobilegl2612] done.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
