#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task498 MobileGL 渠道对调器：内置 ← 12 月最新版 dev261207；11 月版 dev261101 → 双仓插件包。

用户钦定（2026-12-08）：「不是上架，是替换内置的 modilegl，把之前 11 月的
modilegl 放到插件仓库」——Task497 的 mobilegl2612 插件条目（12 月版
dev261207，mobilegl2612-build workflow 三轮真红 CI 源码构建产物）转正为
内置 vendored 本体（Natives/resources/Frameworks/libMobileGL.dylib）；
原内置 11 月版 dev261101（Task496 代，Task487 守卫二进制重放 0x536AC4）
原字节打包为 mobilegl2611-dev261101.zip 双仓上架 = 11 月代回滚通道
（装载序插件件优先，并存不替换）；mobilegl2612 插件条目双仓摘除（防复活，
Task490 家法）。

版本体系（钦定规则「MobileGL = dev26xxxx；每次发版必须改版本号」）：
  内置 = dev261207（GIT@7a04609）；插件仓库 = mobilegl2611 / dev261101。

确定性 zip 家法（Task489/492/497 延续）：manifest.json 0644 + dylib 0755，
FIXED_DT 固定时间戳 = 同 payload 重跑字节级稳定。
幂等：内置件已是 dev261207 时跳过换装，zip/index/PROVENANCE 重算重建。
"""
import hashlib
import io
import json
import struct
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FW = ROOT / "Natives" / "resources" / "Frameworks"
MGL = FW / "libMobileGL.dylib"
PROV = FW / "libMobileGL.PROVENANCE.md"
REPOS = ("renderer-repo", "plugin-repo")

# ── 11 月代（Task496 内置代 → 本轮转出为插件载体）──
NOV_SHA = "9eafd764c0becd0c43896222b9cc9861b5969c93b83945b41ca3d86565678c1c"
NOV_SIZE = 16507104
NOV_ZIP = "mobilegl2611-dev261101.zip"
NOV_VERSION = "dev261101"
FIXED_DT = (2026, 12, 8, 0, 0, 0)   # 首发代固定时间戳 = 同 payload 复打字节级稳定
BUILTIN_REL = "Natives/resources/Frameworks/libMobileGL.dylib"

# ── 12 月代（Task497 CI 源码构建本体 → 本轮转正为内置）──
DEC_ZIP = "mobilegl2612-dev261207.zip"
DEC_VERSION = "dev261207"
DEC_DYLIB_SHA = "5d3081fae448eff9750fd69c57dcc1a90edc19b23d35ccd05b33d26ea9cd505f"
DEC_SIZE = 18786176
GUARD_MARKER = b"prisma-glslang-swizzle-nullguard-rev4"
DEC_GIT = b"GIT@7a04609"

NOV_MANIFEST = {
    "id": "mobilegl2611",
    "name": "MobileGL（11 月版 dev261101）渲染器插件",
    "version": NOV_VERSION,
    "rendererName": "MobileGL dev261101 (iOS)",
    "driverType": "mobilegl",
    "abi": ["arm64"],
    "dylib": "libMobileGL.dylib",
    "description": (
        "MobileGL 渲染器插件包（11 月版留档 dev261101 = MobileGL-Dev/MobileGL "
        "GIT@45ed759，2026-11-01 dev 快照，经 Witch-Launcher main Frameworks blob "
        "取件；Task487 glslang convertSwizzle 判空守卫二进制重放代 0x536AC4）。"
        "Task498 起内置 MobileGL 升为 12 月最新版 dev261207（GIT@7a04609），本包为 "
        "11 月代回滚通道：安装后按装载序优先于内置（并存不替换），需要回退 11 月"
        "行为时安装本包并重启会话即可。后端 DirectVulkan / DirectGLES 两档"
        "（设置→MobileGL 高级后端）。本体指纹：arm64 16507104 B sha256 9eafd764…。"
    ),
}

NOV_SUMMARY_BASE = (
    "MobileGL 渲染器插件包（11 月版留档 dev261101 = MobileGL-Dev/MobileGL@45ed759，"
    "2026-11-01；Task487 守卫二进制重放代）：Task498 起内置 MobileGL 已升 12 月最新版 "
    "dev261207（GIT@7a04609），本包为 11 月代回滚通道，按装载序插件件优先于内置"
    "（并存不替换）。安装后在设置→渲染器选择该档位。"
)
MIRROR_SUFFIX = "（插件仓库同源镜像：安装走「渲染器仓库」页安装链）"

PROV_SECTION = """
## Task500 · 2026-12-08 —— MobileGL 渠道对调：内置升 12 月最新 dev261207，11 月版 dev261101 转插件仓回滚通道

- 钦定: 用户原话「不是上架，是替换内置的 modilegl，把之前 11 月的 modilegl 放到
  插件仓库」——Task497 的 mobilegl2612 插件条目（12 月版）转正为内置 vendored
  本体；原内置 11 月版转插件仓 = 回滚通道；mobilegl2612 插件条目双仓摘除
  （防复活，Task490 家法）。
- libMobileGL.dylib（Task498 内置代 = Task497 CI 源码构建本体转正）
  - sha256: `5d3081fae448eff9750fd69c57dcc1a90edc19b23d35ccd05b33d26ea9cd505f`
  - size: 18786176 B（Task496 补丁代 9eafd764… = 16507104 B 同轮转出插件仓留档）
  - 版本: **dev261207** = MobileGL-Dev/MobileGL @ 7a046099（2026-12-07 上游最新
    快照，mobilegl2612-build workflow 三轮真红 CI 源码构建产物，zip 载体原样取件）
  - Task487 血统守卫 = 源码级（scripts/mobilegl_glslang_guard.py part1/2 补丁器
    随源码进构建，marker `prisma-glslang-swizzle-nullguard-rev4` 二进制在场执法），
    本代免二进制 cbz 补丁；GIT@7a04609 内嵌实锚，GIT@45ed759 / GIT@8df5508 双消
  - 依赖闭包（Mach-O 手解）: @rpath/libc++_cxx23.dylib + @rpath/libc++abi_cxx23.dylib
    + @rpath/libMoltenVK.dylib + 系统框架组 —— 伴侣对全零动（Task469 MoltenVK
    3378bf8d… 14769224B / Task470 libc++ 对 7243bc68… + bfb6ddab…）
- libMobileGL.dylib（11 月版插件载体 = Task496 内置代原字节转出，零变化）
  - sha256: `9eafd764c0becd0c43896222b9cc9861b5969c93b83945b41ca3d86565678c1c`
  - 双仓上架: renderer-repo / plugin-repo plugins/mobilegl2611-dev261101.zip
    （manifest id=mobilegl2611 / version=dev261101 / rendererName="MobileGL dev261101 (iOS)"）
  - 语义: 回滚通道——安装后按装载序优先于内置 dev261207（并存不替换），11 月代
    行为（Task487 守卫二进制重放 0x536AC4 cbz x1）随包复活
- 门禁: scripts/task498_selfcheck.py（内置 12 月代指纹 + 插件包 11 月代指纹 +
  双仓镜像一致 + mobilegl2612 防复活）入电池；ame468 S10 / task435 S4b /
  task470 R4 / task475 C1 / task479 B1 / task487 A1 / task488 留档 /
  task489 B3 / task490 DEV 锚 / task495a C1 / task495b D1 / task495c A4.2-A4.3 /
  task496a B2 / task496b B2 / task496c A1 指纹换代（9eafd764→5d3081fa，
  16507104→18786176，GIT@45ed759→GIT@7a04609）
- 装机锚点: 首启日志 `[JavaLauncher] Task487: glslang guard generation reset --
  marker dylibSha=… vs active=5d3081fae448eff9`（守卫代际归属机制对新代自动复位）
"""


def _sha(b):
    return hashlib.sha256(b).hexdigest()


def _macho_arm64(blob):
    if blob[:4] != b"\xcf\xfa\xed\xfe":
        return False
    return int.from_bytes(blob[4:8], "little") == 0x0100000C


def _extract_dec_dylib():
    src = ROOT / REPOS[0] / "plugins" / DEC_ZIP
    if not src.is_file():
        print(f"FATAL: 12 月代 zip 缺席: {src}")
        sys.exit(1)
    with zipfile.ZipFile(src) as z:
        blob = z.read("libMobileGL.dylib")
    if len(blob) != DEC_SIZE or _sha(blob) != DEC_DYLIB_SHA:
        print(f"FATAL: 12 月代本体指纹漂移 ({len(blob)}B sha256={_sha(blob)[:16]}…)")
        sys.exit(1)
    if not _macho_arm64(blob):
        print("FATAL: 12 月代本体非 thin arm64 Mach-O")
        sys.exit(1)
    if GUARD_MARKER not in blob:
        print("FATAL: Task487 守卫 marker 缺席（源码级守卫未进构建？）")
        sys.exit(1)
    if DEC_GIT not in blob or b"GIT@45ed759" in blob or b"GIT@8df5508" in blob:
        print("FATAL: GIT 代际标记不对（须 GIT@7a04609 在场 + 旧代双消）")
        sys.exit(1)
    return blob


def _load_nov_bytes():
    """11 月代原字节：优先取自现内置件（尚未换装时），否则取自已上架插件包，
    最后从 git HEAD 兑底（换装后首次重跑场景）。"""
    if MGL.is_file():
        blob = MGL.read_bytes()
        if len(blob) == NOV_SIZE and _sha(blob) == NOV_SHA:
            return blob, "builtin"
    for repo in REPOS:
        p = ROOT / repo / "plugins" / NOV_ZIP
        if p.is_file():
            with zipfile.ZipFile(p) as z:
                blob = z.read("libMobileGL.dylib")
            if len(blob) == NOV_SIZE and _sha(blob) == NOV_SHA:
                return blob, f"{repo}/{NOV_ZIP}"
    try:
        blob = subprocess.run(
            ["git", "-C", str(ROOT), "show", f"HEAD:{BUILTIN_REL}"],
            check=True, capture_output=True).stdout
        if len(blob) == NOV_SIZE and _sha(blob) == NOV_SHA:
            return blob, "git HEAD"
    except Exception:
        pass
    print("FATAL: 11 月代原字节不可得（内置已换装且插件包/HEAD 均缺席）")
    sys.exit(1)


def _build_nov_zip(nov_bytes):
    manifest = dict(NOV_MANIFEST)
    manifest["description"] += (
        f" 本体指纹：arm64 {len(nov_bytes)} B sha256 {_sha(nov_bytes)[:16]}…"
        f"（Task496 内置代原字节转出 + Task487 守卫二进制重放代）。"
    )
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
        m = json.dumps(manifest, ensure_ascii=False, indent=2) + "\n"
        zi = zipfile.ZipInfo("manifest.json", date_time=FIXED_DT)
        zi.compress_type = zipfile.ZIP_DEFLATED
        zi.external_attr = 0o644 << 16
        z.writestr(zi, m)
        zi2 = zipfile.ZipInfo("libMobileGL.dylib", date_time=FIXED_DT)
        zi2.compress_type = zipfile.ZIP_DEFLATED
        zi2.external_attr = 0o755 << 16
        z.writestr(zi2, nov_bytes)
    return buf.getvalue()


def main():
    dec = _extract_dec_dylib()
    print(f"[task498] 12 月代本体取证通过: {len(dec)}B sha256={_sha(dec)[:16]}… "
          f"(dev261207 / GIT@7a04609 / guard marker 在场)")

    nov, nov_src = _load_nov_bytes()
    print(f"[task498] 11 月代原字节取自 {nov_src}: {len(nov)}B sha256={_sha(nov)[:16]}…")

    # ── ① 11 月代插件包先打（换装前锁定原字节）──
    payload = _build_nov_zip(nov)
    zip_sha = _sha(payload)
    print(f"[task498] 11 月代插件包: {NOV_ZIP} {len(payload)}B sha256={zip_sha[:16]}…")

    # ── ② 内置换装（内置已是 12 月代则跳过）──
    cur = MGL.read_bytes() if MGL.is_file() else b""
    if _sha(cur) == DEC_DYLIB_SHA:
        print("[task498] 内置已是 dev261207（幂等跳过换装）")
    else:
        if not (_sha(cur) == NOV_SHA and len(cur) == NOV_SIZE):
            print(f"FATAL: 内置件指纹非 11 月代，拒绝盲换 "
                  f"({len(cur)}B sha256={_sha(cur)[:16] if cur else 'absent'}…)")
            sys.exit(1)
        MGL.write_bytes(dec)
        print(f"[task498] 内置换装完成: dev261101 → dev261207 "
              f"({NOV_SIZE}B → {len(dec)}B)")

    # ── ③ 11 月代插件包双仓上架 + mobilegl2612 摘除 ──
    for repo in REPOS:
        pdir = ROOT / repo / "plugins"
        pdir.mkdir(exist_ok=True)
        (pdir / NOV_ZIP).write_bytes(payload)
        # 12 月代插件包摘除（本体已转正内置，防复活家法）
        for old in pdir.glob("mobilegl2612-*.zip"):
            old.unlink()
            print(f"[task498] retired {repo}/plugins/{old.name}")

        idx_path = ROOT / repo / "index.json"
        idx = json.loads(idx_path.read_text(encoding="utf-8"))
        ids_before = [r.get("id") for r in idx.get("renderers", [])]
        idx["renderers"] = [r for r in idx.get("renderers", [])
                            if r.get("id") not in ("mobilegl2612", "mobilegl2611")]
        entry = {
            "id": "mobilegl2611",
            "name": "MobileGL（11 月版 dev261101）",
            "version": NOV_VERSION,
            "author": "Prisma",
            "summary": NOV_SUMMARY_BASE + (MIRROR_SUFFIX if repo == "plugin-repo" else ""),
            "file": f"plugins/{NOV_ZIP}",
            "size": len(payload),
            "sha256": zip_sha,
            "official": True,
        }
        idx["renderers"].append(entry)
        idx["updated"] = "2026-12-08"
        idx_path.write_text(json.dumps(idx, ensure_ascii=False, indent=2) + "\n")
        print(f"[task498] {repo}/index.json: {ids_before} -> "
              f"{[r['id'] for r in idx['renderers']]}")

    # ── ④ PROVENANCE 留档（幂等）──
    prov_text = PROV.read_text(encoding="utf-8")
    if "## Task500 · 2026-12-08" not in prov_text:
        PROV.write_text(prov_text.rstrip("\n") + "\n" + PROV_SECTION,
                        encoding="utf-8")
        print("[task498] PROVENANCE Task498 代条目已追加")
    else:
        print("[task498] PROVENANCE Task498 代条目已在场（幂等跳过）")

    # ── ⑤ 终局自证 ──
    final = MGL.read_bytes()
    assert _sha(final) == DEC_DYLIB_SHA and len(final) == DEC_SIZE
    with zipfile.ZipFile(ROOT / REPOS[0] / "plugins" / NOV_ZIP) as z:
        assert _sha(z.read("libMobileGL.dylib")) == NOV_SHA
    with zipfile.ZipFile(ROOT / REPOS[1] / "plugins" / NOV_ZIP) as z:
        assert _sha(z.read("libMobileGL.dylib")) == NOV_SHA
    print("[task498] 终局自证通过：内置 = 12 月代 dev261207；双仓插件包 = 11 月代 "
          "dev261101 原字节。DONE.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
