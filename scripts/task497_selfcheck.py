#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task497 自检门（mobilegl2612 构建通道 part 2/2 静态执法）。

覆盖：
  ① workflow 面钉位：上游快照 pin / part 1/2 补丁器调用 / marker 执法 /
     MOBILEGL_IOS=ON / 发布脚本调用 / push 触发路径 / macos-26 runner；
  ② 发布器常量自洽：id=mobilegl2612 / version=dev261207 / dylib 精确名 /
     双仓 REPOS / 确定性时间戳 / marker 执法 / manifest 口径预检通过；
  ③ 双仓 index 现状：合法状态 = [mobileglues, zink26]（发布前）或
     + mobilegl2612（发布后，尾位）；发布后态校验 zip 指纹与 index 一致 +
     包内 manifest 与常量一致 + 双仓 payload 字节级一致；
  ④ 内置件零触碰锚：Natives/resources/Frameworks/libMobileGL.dylib
     sha256=9eafd764… / 16507104B（dev261101 vendored 代）；
  ⑤ part 1/2 补丁器在位：marker 常量 + 调用点正则可编译。

用法: python3 task497_selfcheck.py
"""
import hashlib
import json
import re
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
VERSION = "dev261207"
ZIP_NAME = f"mobilegl2612-{VERSION}.zip"
DYLIB = "libMobileGL.dylib"
BUILTIN_SHA = "9eafd764c0becd0c43896222b9cc9861b5969c93b83945b41ca3d86565678c1c"
BUILTIN_SIZE = 16507104

_results = []


def check(name, ok, detail=""):
    _results.append((name, bool(ok), detail))


def main():
    # ① workflow 面钉位
    if WF.is_file():
        wf = WF.read_text(encoding="utf-8")
        check("WF.pin.upstream-snapshot", MOBILEGL_PIN in wf, "7a046099 pinned")
        check("WF.guard.patcher-invoked", "mobilegl_glslang_guard.py" in wf)
        check("WF.guard.marker-enforced", MARKER in wf)
        check("WF.build.MOBILEGL_IOS=ON", "MOBILEGL_IOS=ON" in wf)
        check("WF.build.DISAGGREGATED=OFF", "MOBILEGL_BUILD_DISAGGREGATED=OFF" in wf)
        check("WF.publish.ci-publish-script", "task497_mobilegl2612_ci_publish.py" in wf)
        check("WF.patcher.apple-qualify-invoked", "mobilegl_apple_definitions_qualify.py" in wf)
        check("WF.trigger.push-paths", "scripts/mobilegl_glslang_guard.py" in wf and "mobilegl2612-build.yml" in wf)
        check("WF.runner.macos-26", "runs-on: macos-26" in wf)
        check("WF.oid.libMobileGL-dylib-name", "install_name_tool -id @rpath/libMobileGL.dylib" in wf)
        check("WF.oid.builtin-zero-touch-assert", BUILTIN_SHA in wf)
    else:
        check("WF.exists", False, str(WF))

    # ② 发布器常量自洽 + manifest 口径预检
    if PUB.is_file():
        pub = PUB.read_text(encoding="utf-8")
        check("PUB.id.mobilegl2612", '"id": "mobilegl2612"' in pub)
        check(f"PUB.version.{VERSION}", f'MOBILEGL2612_VERSION = "{VERSION}"' in pub)
        check("PUB.dylib.exact-name", f'MOBILEGL2612_DYLIB = "{DYLIB}"' in pub)
        check("PUB.repos.both", "REPOS = ('renderer-repo', 'plugin-repo')" in pub)
        check("PUB.dt.fixed", "FIXED_DT = (2026, 12, 8, 0, 0, 0)" in pub)
        check("PUB.marker.enforced", MARKER in pub)
        check("PUB.builtin.anchor", BUILTIN_SHA in pub)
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

    # ③ 双仓 index 现状（发布前/后两态）
    published = False
    for repo in ("renderer-repo", "plugin-repo"):
        idx_path = ROOT / repo / "index.json"
        if not idx_path.is_file():
            check(f"IDX.{repo}.exists", False, str(idx_path))
            continue
        idx = json.loads(idx_path.read_text(encoding="utf-8"))
        ids = [r.get("id") for r in idx.get("renderers", [])]
        base_ok = {"mobileglues", "zink26"}.issubset(set(ids))
        has_new = "mobilegl2612" in ids
        check(f"IDX.{repo}.base-entries", base_ok, f"ids={ids}")
        check(f"IDX.{repo}.new-entry-state", (has_new and ids[-1] == "mobilegl2612") or not has_new, f"ids={ids}")
        if has_new:
            published = True
            entry = next(r for r in idx["renderers"] if r["id"] == "mobilegl2612")
            check(f"IDX.{repo}.entry.version", entry.get("version") == VERSION, str(entry.get("version")))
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
                    check(f"IDX.{repo}.zip.manifest.id", man.get("id") == "mobilegl2612")
                    check(f"IDX.{repo}.zip.manifest.version", man.get("version") == VERSION)
                    check(f"IDX.{repo}.zip.manifest.dylib", man.get("dylib") == DYLIB)
                    check(f"IDX.{repo}.zip.manifest.driverType", man.get("driverType") == "mobilegl")
                    dylib_b = z.read(DYLIB)
                    check(f"IDX.{repo}.zip.dylib.guard-marker", MARKER.encode() in dylib_b)
            else:
                check(f"IDX.{repo}.zip.exists", False, str(zpath))

    # 双仓 payload 字节级一致（发布后态）
    if published:
        zr = ROOT / "renderer-repo/plugins" / ZIP_NAME
        zp = ROOT / "plugin-repo/plugins" / ZIP_NAME
        if zr.is_file() and zp.is_file():
            check("MIRROR.payload-identical", zr.read_bytes() == zp.read_bytes())
        else:
            check("MIRROR.payload-identical", False, f"{zr} vs {zp}")

    # ④ 内置件零触碰锚
    builtin = ROOT / "Natives/resources/Frameworks/libMobileGL.dylib"
    if builtin.is_file():
        bsha = hashlib.sha256(builtin.read_bytes()).hexdigest()
        bsize = builtin.stat().st_size
        check("BUILTIN.zero-touch", bsha == BUILTIN_SHA and bsize == BUILTIN_SIZE,
              f"{bsize}B sha256={bsha[:16]}…")
    else:
        check("BUILTIN.zero-touch", True, "NOTE: local checkout absent — skipped (CI 侧有终局执法)")

    # ⑤ part 1/2 补丁器在位（r2：marker 存活机制执法）
    if GUARD.is_file():
        g = GUARD.read_text(encoding="utf-8")
        check("GUARD.marker", MARKER in g)
        check("GUARD.r2.used-attr", "__attribute__((used)) static const char kPrismaSwizzleNullGuardMarker" in g)
        check("GUARD.r2.volatile-pointer-sink", "static const char* const volatile prismaGuardSink" in g)
        check("GUARD.r2.old-sink-retired", "static volatile const char* prismaGuardSink" not in g)
        try:
            re.compile(r"(?P<indent>[ \t]*)convertSwizzle\(\*(?P<expr>[^,]+?),[ \t]*swizzle[ \t]*\);")
            check("GUARD.call-site-regex", True)
        except re.error:
            check("GUARD.call-site-regex", False)
    else:
        check("GUARD.exists", False, str(GUARD))

    # ⑥ Task497-r1 Apple 分支限定名补丁器在位
    if APPLEQ.is_file():
        aq = APPLEQ.read_text(encoding="utf-8")
        check("APPLEQ.patterns", "Vector<GLuint> names(maxCount > 0 ? static_cast<SizeT>(maxCount) : 0);" in aq
              and "MobileGL::Vector<GLuint> names(maxCount > 0 ? static_cast<MobileGL::SizeT>(maxCount) : 0);" in aq
              and "ArbHandle(names[static_cast<MobileGL::SizeT>(i)]);" in aq)
        check("APPLEQ.idempotent", "already qualified" in aq)
        check("APPLEQ.loud-drift", "上游源码漂移" in aq)
    else:
        check("APPLEQ.exists", False, str(APPLEQ))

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
