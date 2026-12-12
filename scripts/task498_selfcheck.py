#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task498 自检门 —— MobileGL 渠道对调（内置 ← dev261207；11 月版 dev261101 → 双仓插件包）。

用户钦定（2026-12-08）：「不是上架，是替换内置的 modilegl，把之前 11 月的
modilegl 放到插件仓库」——Task497 的 mobilegl2612 CI 源码构建本体转正内置；
原内置 11 月版原字节转插件仓回滚通道；mobilegl2612 条目退役摘除。

断言面：
  A 线 内置换装：libMobileGL.dylib = dev261207（5d3081fa…/18786176，GIT@7a04609
       在场 + 45ed759/8df5508 双消 + Task487 源码级守卫 marker 二进制在场 +
       thin arm64 Mach-O + LC_BUILD_VERSION platform=2 iOS）
  B 线 伴侣对零动：libMoltenVK 3378bf8d…/14769224B + libc++ 对 7243bc68…/bfb6ddab…
  C 线 双仓插件包：renderers = [mobileglues, zink26, mobilegl2611] 尾位 + updated
       2026-12-08 + mobilegl2612 防复活（条目/zip 双消）+ mobilegl2611 zip 指纹
       与 index 一致 + 包内 dylib = 11 月代原字节（9eafd764…/16507104）+
       Task487 二进制重放补丁字对账（0x536AC4 cbz x1）+ GIT@45ed759 在场 +
       双仓 payload 字节级一致
  D 线 档案与退役：PROVENANCE Task498 代条目 + BuildTag = Task510 · 2026-12-12 +
       mobilegl2612-build.yml workflow 摘除 + 发布器退役注记在场 + 对调器在场

用法: python3 scripts/task498_selfcheck.py [--selftest]
"""
import hashlib
import json
import struct
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FW = ROOT / "Natives" / "resources" / "Frameworks"
MGL = FW / "libMobileGL.dylib"
PROV = FW / "libMobileGL.PROVENANCE.md"

NOV_SHA = "9eafd764c0becd0c43896222b9cc9861b5969c93b83945b41ca3d86565678c1c"
NOV_SIZE = 16507104
NOV_ZIP = "mobilegl2611-dev261101.zip"
NOV_VERSION = "dev261101"
DEC_SHA = "5d3081fae448eff9750fd69c57dcc1a90edc19b23d35ccd05b33d26ea9cd505f"
DEC_SIZE = 18786176
MARKER = "prisma-glslang-swizzle-nullguard-rev4"
PATCH_OFF = 0x536AC4
W_CBZ = 0xB4000C21        # cbz x1, #0x536c48（Task487 二进制重放，11 月代载体）
NEXT_WORD = 0xAA0203F3    # mov x19, x2（非空路径原样）


def main():
    selftest = "--selftest" in sys.argv
    fails = []

    def check(name, ok, detail=""):
        if selftest:
            ok = not ok
        if not ok:
            fails.append(f"{name}: {detail}")
        print(f'  {"OK  " if ok else "FAIL"} {name}' + ("" if ok else f" -- {detail}"))
        return ok

    print("══ A 线：内置换装（dev261101 → dev261207）══")
    try:
        blob = MGL.read_bytes()
        sha = hashlib.sha256(blob).hexdigest()
        check("A1 vendored = dev261207（sha + size）",
              sha == DEC_SHA and len(blob) == DEC_SIZE,
              f"sha={sha[:16]}… size={len(blob)}")
        check("A2 GIT 代际（7a04609 在场 + 45ed759/8df5508 双消）",
              b"GIT@7a04609" in blob and b"GIT@45ed759" not in blob
              and b"GIT@8df5508" not in blob)
        check("A3 Task487 源码级守卫 marker 二进制在场", MARKER.encode() in blob)
        arm64 = blob[:4] == b"\xcf\xfa\xed\xfe" and int.from_bytes(blob[4:8], "little") == 0x0100000C
        ncmds = struct.unpack("<I", blob[16:20])[0]
        plat = None
        p = 32
        for _ in range(ncmds):
            cmd, csize = struct.unpack_from("<II", blob, p)
            if cmd == 0x32:
                plat = struct.unpack_from("<I", blob, p + 8)[0]
            p += csize
        check("A4 Mach-O（thin arm64 + LC_BUILD_VERSION platform=2 iOS）",
              arm64 and plat == 2, f"arm64={arm64} plat={plat}")
    except Exception as e:  # noqa: BLE001
        check("A1 vendored = dev261207", False, str(e))
        check("A2 GIT 代际", False, str(e))
        check("A3 守卫 marker", False, str(e))
        check("A4 Mach-O", False, str(e))

    print("══ B 线：伴侣对零动 ══")
    mvk = FW / "libMoltenVK.dylib"
    mvk_sha = hashlib.sha256(mvk.read_bytes()).hexdigest() if mvk.exists() else ""
    check("B1 libMoltenVK 零动（Task469 代 3378bf8d… 14769224B）",
          mvk_sha.startswith("3378bf8d6fd1e5bd") and mvk.stat().st_size == 14769224,
          f"sha={mvk_sha[:16]}…")
    cxx = FW / "libc++_cxx23.dylib"
    cxxabi = FW / "libc++abi_cxx23.dylib"
    cxx_sha = hashlib.sha256(cxx.read_bytes()).hexdigest() if cxx.exists() else ""
    cxxabi_sha = hashlib.sha256(cxxabi.read_bytes()).hexdigest() if cxxabi.exists() else ""
    check("B2 libc++ 伴侣对零动（Task470 代）",
          cxx_sha.startswith("7243bc688668be68") and cxxabi_sha.startswith("bfb6ddabd3b7aeae"),
          f"cxx={cxx_sha[:16]}… abi={cxxabi_sha[:16]}…")

    print("══ C 线：双仓插件包（mobilegl2611 回滚通道）══")
    published = False
    for repo in ("renderer-repo", "plugin-repo"):
        idx_path = ROOT / repo / "index.json"
        try:
            idx = json.loads(idx_path.read_text(encoding="utf-8"))
        except Exception as e:  # noqa: BLE001
            check(f"C0 {repo} index 可读", False, str(e))
            continue
        ids = [r.get("id") for r in idx.get("renderers", [])]
        check(f"C1 {repo} renderers = 三条目尾位 mobilegl2611",
              ids == ["mobileglues", "zink26", "mobilegl2611"], f"ids={ids}")
        check(f"C2 {repo} mobilegl2612 防复活（条目消）", "mobilegl2612" not in ids)
        check(f"C3 {repo} updated = 2026-12-08", idx.get("updated") == "2026-12-08",
              str(idx.get("updated")))
        leftovers = sorted(p_.name for p_ in (ROOT / repo / "plugins").glob("mobilegl2612-*.zip"))
        check(f"C4 {repo} mobilegl2612 防复活（zip 消）", not leftovers, f"{leftovers}")
        entry = next((r for r in idx["renderers"] if r["id"] == "mobilegl2611"), None)
        if not entry:
            check(f"C5 {repo} mobilegl2611 条目在场", False, "条目缺席")
            continue
        published = True
        zpath = ROOT / repo / entry.get("file", "")
        try:
            zbytes = zpath.read_bytes()
            check(f"C5 {repo} zip 指纹与 index 一致",
                  hashlib.sha256(zbytes).hexdigest() == entry.get("sha256")
                  and len(zbytes) == entry.get("size"),
                  f"{len(zbytes)}B vs index {entry.get('size')}B")
            with zipfile.ZipFile(zpath) as z:
                names = set(z.namelist())
                check(f"C6 {repo} zip 布局", names == {"manifest.json", "libMobileGL.dylib"},
                      f"{sorted(names)}")
                man = json.loads(z.read("manifest.json").decode("utf-8"))
                check(f"C7 {repo} manifest 口径",
                      man.get("id") == "mobilegl2611" and man.get("version") == NOV_VERSION
                      and man.get("dylib") == "libMobileGL.dylib"
                      and man.get("driverType") == "mobilegl"
                      and man.get("rendererName") == "MobileGL dev261101 (iOS)",
                      f"id={man.get('id')} version={man.get('version')}")
                dylib_b = z.read("libMobileGL.dylib")
                check(f"C8 {repo} 包内 dylib = 11 月代原字节",
                      hashlib.sha256(dylib_b).hexdigest() == NOV_SHA and len(dylib_b) == NOV_SIZE,
                      f"{len(dylib_b)}B sha256={hashlib.sha256(dylib_b).hexdigest()[:16]}…")
                check(f"C9 {repo} 包内 GIT@45ed759 在场（11 月代实锚）",
                      b"GIT@45ed759" in dylib_b)
                w_site, = struct.unpack_from("<I", dylib_b, PATCH_OFF)
                w_next, = struct.unpack_from("<I", dylib_b, PATCH_OFF + 4)
                check(f"C10 {repo} Task487 二进制重放补丁字对账（cbz x1 在场 + 非空路径原样）",
                      w_site == W_CBZ and w_next == NEXT_WORD,
                      f"site={w_site:#x} next={w_next:#x}")
        except Exception as e:  # noqa: BLE001
            check(f"C5 {repo} zip 校验", False, str(e))

    if published:
        zr = ROOT / "renderer-repo/plugins" / NOV_ZIP
        zp = ROOT / "plugin-repo/plugins" / NOV_ZIP
        if zr.is_file() and zp.is_file():
            check("C11 双仓 payload 字节级一致", zr.read_bytes() == zp.read_bytes())
        else:
            check("C11 双仓 payload 字节级一致", False, f"{zr} vs {zp}")

    print("══ D 线：档案与退役 ══")
    prov = PROV.read_text(encoding="utf-8") if PROV.exists() else ""
    check("D1 PROVENANCE Task498 代条目（sha + 版本语义 + 回滚通道）",
          "## Task510 · 2026-12-12" in prov
          and "5d3081fae448eff9" in prov and "dev261207" in prov
          and "mobilegl2611-dev261101.zip" in prov
          and "9eafd764c0becd0c" in prov,
          "Task498 代条目锚缺席")
    tag = (ROOT / "Natives/BuildTag.h").read_text(encoding="utf-8")
    check("D2 BuildTag 代际 = Task510 · 2026-12-12",
          "Task510 · 2026-12-12" in tag and "Task496 · 2026-12-08" not in tag,
          "BuildTag 未进代")
    check("D3 mobilegl2612-build.yml workflow 摘除（publish 通道退役）",
          not (ROOT / ".github/workflows/mobilegl2612-build.yml").is_file())
    pub = ROOT / "scripts/task497_mobilegl2612_ci_publish.py"
    pub_text = pub.read_text(encoding="utf-8") if pub.exists() else ""
    check("D4 发布器退役注记在场（留档不删）", "★Task498 退役留档" in pub_text)
    check("D5 渠道对调器在场", (ROOT / "scripts/task498_mobilegl_builtin_swap.py").is_file())

    print()
    if selftest:
        print(f'task498_selfcheck --selftest(反向探针): {"RED(正确,样本必红)" if fails else "GREEN(错误!反向探针不应绿)"}')
        return 0 if fails else 1
    if fails:
        print(f"FAIL ({len(fails)} 项):")
        for f in fails:
            print(f"  - {f}")
        return 1
    print("PASS —— Task498 全部门禁通过")
    return 0


if __name__ == "__main__":
    sys.exit(main())
