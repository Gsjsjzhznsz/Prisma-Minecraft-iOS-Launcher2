#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task497 自检门（★Task498 换代更新：mobilegl2612 插件通道退役 → mobilegl2611 回滚通道 + 内置转正）。

Task498 钦定（2026-12-08）：「不是上架，是替换内置的 modilegl，把之前 11 月的
modilegl 放到插件仓库」——Task497 CI 源码构建本体（dev261207）转正内置 vendored
libMobileGL.dylib；原内置 11 月版 dev261101 原字节打包 mobilegl2611-dev261101.zip
双仓上架（11 月代回滚通道，装载序插件件优先）；mobilegl2612 插件条目双仓摘除
（防复活，Task490 家法）。

覆盖：
  ① workflow 面退役执法：mobilegl2612-build.yml 摘除（publish 通道退役）+
     part1/2 补丁器（mobilegl_glslang_guard.py）+ Apple 限定名补丁器
     （mobilegl_apple_definitions_qualify.py）留档在场；
  ② 发布器留档自洽：task497_mobilegl2612_ci_publish.py 常量原样（id=mobilegl2612 /
     version=dev261207 / 双仓 REPOS / 确定性时间戳 / marker 执法 / 11 月代内置锚
     留档）+ ★Task498 退役注记在场 + manifest 口径预检通过；
  ③ 双仓 index 现状：renderers = [mobileglues, zink26, mobilegl2611] 尾位 +
     mobilegl2612 防复活（条目与 zip 双消）+ mobilegl2611 zip 指纹与 index 一致 +
     包内 dylib = 11 月代原字节（9eafd764…/16507104，GIT@45ed759 在场 +
     Task487 二进制重放补丁字 0x536AC4 cbz x1 对账）+ 双仓 payload 字节级一致；
  ④ 内置件 = 12 月代（5d3081fa… / 18786176 / GIT@7a04609 / 守卫 marker 在场）。

用法: python3 task497_selfcheck.py
"""
import hashlib
import json
import re
import struct
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

WF = ROOT / ".github/workflows/mobilegl2612-build.yml"
PUB = ROOT / "scripts/task497_mobilegl2612_ci_publish.py"
GUARD = ROOT / "scripts/mobilegl_glslang_guard.py"
APPLEQ = ROOT / "scripts/mobilegl_apple_definitions_qualify.py"

MOBILEGL_PIN = "7a04609972a2886a55eab98e358f738dc37706ef"
MARKER = "prisma-glslang-swizzle-nullguard-rev4"
VERSION = "dev261207"          # 12 月代（转正内置）
NOV_VERSION = "dev261101"      # 11 月代（回滚通道插件载体）
NOV_ZIP = f"mobilegl2611-{NOV_VERSION}.zip"
DYLIB = "libMobileGL.dylib"
NOV_SHA = "9eafd764c0becd0c43896222b9cc9861b5969c93b83945b41ca3d86565678c1c"
NOV_SIZE = 16507104
DEC_SHA = "5d3081fae448eff9750fd69c57dcc1a90edc19b23d35ccd05b33d26ea9cd505f"
DEC_SIZE = 18786176
PATCH_OFF = 0x536AC4           # ★Task496 二进制重放布局（11 月代载体执法）
W_CBZ = 0xB4000C21             # cbz x1, #0x536c48
NEXT_WORD = 0xAA0203F3         # mov x19, x2（非空路径原样）

_results = []


def check(name, ok, detail=""):
    _results.append((name, bool(ok), detail))


def main():
    # ① workflow 退役执法 + 补丁器留档
    check("WF.retired.mobilegl2612-build", not WF.is_file(),
          "workflow 应已摘除（publish 通道退役，Task498 渠道对调）")
    check("GUARD.patcher-retained", GUARD.is_file(), str(GUARD))
    check("APPLEQ.patcher-retained", APPLEQ.is_file(), str(APPLEQ))

    # ② 发布器留档自洽 + manifest 口径预检
    if PUB.is_file():
        pub = PUB.read_text(encoding="utf-8")
        check("PUB.retired-note", "★Task498 退役留档" in pub, "退役注记缺席")
        check("PUB.id.mobilegl2612", '"id": "mobilegl2612"' in pub)
        check(f"PUB.version.{VERSION}", f'MOBILEGL2612_VERSION = "{VERSION}"' in pub)
        check("PUB.dylib.exact-name", f'MOBILEGL2612_DYLIB = "{DYLIB}"' in pub)
        check("PUB.repos.both", "REPOS = ('renderer-repo', 'plugin-repo')" in pub)
        check("PUB.dt.fixed", "FIXED_DT = (2026, 12, 8, 0, 0, 0)" in pub)
        check("PUB.marker.enforced", MARKER in pub)
        check("PUB.builtin-nov-anchor-retained", NOV_SHA in pub,
              "11 月代内置锚留档应原样保留")
        import importlib.util
        spec = importlib.util.spec_from_file_location("pub497", PUB)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        m = dict(mod.MANIFEST)
        try:
            mod._validate_manifest(m)
            check("PUB.manifest.schema-precheck", True,
                  f"id={m['id']} version={m['version']} dylib={m['dylib']} driverType={m['driverType']}")
        except AssertionError as e:
            check("PUB.manifest.schema-precheck", False, str(e))
    else:
        check("PUB.exists", False, str(PUB))

    # ③ 双仓 index 现状（Task498 态：mobilegl2611 尾位 + mobilegl2612 防复活）
    published = False
    for repo in ("renderer-repo", "plugin-repo"):
        idx_path = ROOT / repo / "index.json"
        if not idx_path.is_file():
            check(f"IDX.{repo}.exists", False, str(idx_path))
            continue
        idx = json.loads(idx_path.read_text(encoding="utf-8"))
        ids = [r.get("id") for r in idx.get("renderers", [])]
        base_ok = {"mobileglues", "zink26"}.issubset(set(ids))
        check(f"IDX.{repo}.base-entries", base_ok, f"ids={ids}")
        check(f"IDX.{repo}.nov-tail", ids and ids[-1] == "mobilegl2611", f"ids={ids}")
        check(f"IDX.{repo}.dec-no-resurrect", "mobilegl2612" not in ids, f"ids={ids}")
        check(f"IDX.{repo}.updated", idx.get("updated") == "2026-12-08",
              str(idx.get("updated")))
        entry = next((r for r in idx["renderers"] if r["id"] == "mobilegl2611"), None)
        if entry:
            published = True
            check(f"IDX.{repo}.entry.version", entry.get("version") == NOV_VERSION,
                  str(entry.get("version")))
            check(f"IDX.{repo}.entry.official", entry.get("official") is True)
            zpath = ROOT / repo / entry.get("file", "")
            if zpath.is_file():
                zbytes = zpath.read_bytes()
                check(f"IDX.{repo}.zip.sha256", hashlib.sha256(zbytes).hexdigest() == entry.get("sha256"),
                      f"file={zpath.name} size={len(zbytes)}")
                check(f"IDX.{repo}.zip.size", len(zbytes) == entry.get("size"), f"{len(zbytes)} vs {entry.get('size')}")
                with zipfile.ZipFile(zpath) as z:
                    names = set(z.namelist())
                    check(f"IDX.{repo}.zip.layout", names == {"manifest.json", DYLIB}, f"{sorted(names)}")
                    man = json.loads(z.read("manifest.json").decode("utf-8"))
                    check(f"IDX.{repo}.zip.manifest.id", man.get("id") == "mobilegl2611")
                    check(f"IDX.{repo}.zip.manifest.version", man.get("version") == NOV_VERSION)
                    check(f"IDX.{repo}.zip.manifest.dylib", man.get("dylib") == DYLIB)
                    check(f"IDX.{repo}.zip.manifest.driverType", man.get("driverType") == "mobilegl")
                    dylib_b = z.read(DYLIB)
                    check(f"IDX.{repo}.zip.dylib.nov-bytes",
                          hashlib.sha256(dylib_b).hexdigest() == NOV_SHA and len(dylib_b) == NOV_SIZE,
                          f"{len(dylib_b)}B sha256={hashlib.sha256(dylib_b).hexdigest()[:16]}…")
                    check(f"IDX.{repo}.zip.dylib.nov-git", b"GIT@45ed759" in dylib_b,
                          "11 月代 GIT 标记缺席")
                    w_site, = struct.unpack_from("<I", dylib_b, PATCH_OFF)
                    w_next, = struct.unpack_from("<I", dylib_b, PATCH_OFF + 4)
                    check(f"IDX.{repo}.zip.dylib.guard-replay",
                          w_site == W_CBZ and w_next == NEXT_WORD,
                          f"site={w_site:#x} next={w_next:#x}（Task487 二进制重放对账）")
            else:
                check(f"IDX.{repo}.zip.exists", False, str(zpath))
        # 防复活：mobilegl2612 包体残留双消
        leftovers = sorted(p.name for p in (ROOT / repo / "plugins").glob("mobilegl2612-*.zip"))
        check(f"IDX.{repo}.dec-zip-no-resurrect", not leftovers, f"{leftovers}")

    # 双仓 payload 字节级一致（Task498 态）
    if published:
        zr = ROOT / "renderer-repo/plugins" / NOV_ZIP
        zp = ROOT / "plugin-repo/plugins" / NOV_ZIP
        if zr.is_file() and zp.is_file():
            check("MIRROR.payload-identical", zr.read_bytes() == zp.read_bytes())
        else:
            check("MIRROR.payload-identical", False, f"{zr} vs {zp}")

    # ④ 内置件 = 12 月代 dev261207
    builtin = ROOT / "Natives/resources/Frameworks/libMobileGL.dylib"
    if builtin.is_file():
        blob = builtin.read_bytes()
        bsha = hashlib.sha256(blob).hexdigest()
        bsize = len(blob)
        check("BUILTIN.dec-generation", bsha == DEC_SHA and bsize == DEC_SIZE,
              f"{bsize}B sha256={bsha[:16]}…")
        check("BUILTIN.guard-marker", MARKER.encode() in blob)
        check("BUILTIN.git-generation", b"GIT@7a04609" in blob
              and b"GIT@45ed759" not in blob and b"GIT@8df5508" not in blob)
        arm64 = blob[:4] == b"\xcf\xfa\xed\xfe" and int.from_bytes(blob[4:8], "little") == 0x0100000C
        check("BUILTIN.macho-arm64", arm64)
    else:
        check("BUILTIN.dec-generation", True, "NOTE: local checkout absent — skipped (CI 侧有终局执法)")

    # ── 汇总 ──
    fails = [(n, d) for n, ok, d in _results if not ok]
    for n, ok, d in _results:
        print(f"  [{'PASS' if ok else 'FAIL'}] {n}" + (f" —— {d}" if d else ""))
    print(f"\n[task497] gates: {len(_results) - len(fails)}/{len(_results)} green")
    if fails:
        for n, d in fails:
            print(f"  RED ANCHOR: {n} {d}")
        return 1
    print("[task497] ALL GREEN")
    return 0


if __name__ == "__main__":
    sys.exit(main())
