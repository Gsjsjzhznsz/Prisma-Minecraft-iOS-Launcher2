#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task489 换代 sweep（留档重放）—— BuildTag 代际锚顺延 + 渲染器包版本体系换代。

两族替换：
  ① BuildTag 代际锚：`Task488 · 2026-12-05` → `Task489 · 2026-12-05`（全形，
     正锚 in tag 与前代负锚 not in tag 同对顺延；前代负锚 Task484/487 语义 =
     旧代残留清零执法随全形对天然翻代）+ 前缀形态 `ame415_buildTag = @"Task488 · `
     → `Task489 · `（task475/477/478/476-W1 形态，task487 轮 475/476/478 漏网教训）。
  ② 渲染器包版本换代：`mobilegl-dev-1.0.2.zip` → `mobilegl-dev-dev261205.zip`、
     `'1.0.2'` → `'dev261205'`（版本断言字面量）、check 名/文档注释同形顺延。
     task487_anchor_sweep.py 为 487/488 轮留档重放，本脚本不触碰（今日重放已天然
     no-op：现行门禁锚恒当前代）。
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent / "scripts"

FILES_TAG = [
    "ame468_selfcheck.py",
    "task451_selfcheck.py", "task452_selfcheck.py", "task457_selfcheck.py",
    "task461_selfcheck.py", "task462_selfcheck.py", "task464_selfcheck.py",
    "task465_selfcheck.py", "task466_selfcheck.py", "task467_selfcheck.py",
    "task471_selfcheck.py", "task473_selfcheck.py", "task475_selfcheck.py",
    "task476_selfcheck.py", "task477_selfcheck.py", "task478_selfcheck.py",
    "task479_selfcheck.py", "task480_selfcheck.py", "task482_selfcheck.py",
    "task484_selfcheck.py", "task485_selfcheck.py", "task486_selfcheck.py",
    "task487_selfcheck.py", "task488_selfcheck.py",
]
FILES_PKG = [
    "ame468_selfcheck.py", "task470_runtime_verify.py",
    "task476_selfcheck.py", "task479_selfcheck.py",
    "task487_selfcheck.py", "task488_selfcheck.py",
]
PAIRS_TAG = [
    ("Task488 · 2026-12-05", "Task489 · 2026-12-05"),
    ('ame415_buildTag = @"Task488 · ', 'ame415_buildTag = @"Task489 · '),
]
PAIRS_PKG = [
    ("mobilegl-dev-1.0.2.zip", "mobilegl-dev-dev261205.zip"),
    ("'1.0.2'", "'dev261205'"),
    ("mobilegl-dev 1.0.2", "mobilegl-dev dev261205"),
    ("version=1.0.2", "version=dev261205"),
    ("1.0.2（不内置", "dev261205（不内置"),
    ("登记 1.0.2", "登记 dev261205"),
]


def sweep(files, pairs):
    for fn in files:
        p = ROOT / fn
        t = p.read_text(encoding="utf-8")
        orig = t
        for old, new in pairs:
            t = t.replace(old, new)
        if t != orig:
            p.write_text(t, encoding="utf-8")
            print(f"  swept {fn}")
        else:
            print(f"  no-op {fn}")


def main():
    print("── BuildTag 代际锚顺延（Task488 → Task489）──")
    sweep(FILES_TAG, PAIRS_TAG)
    print("── 渲染器包版本体系换代（1.0.2 → dev261205）──")
    sweep(FILES_PKG, PAIRS_PKG)
    resid_tag = [f for f in FILES_TAG
                 if "Task488 · 2026-12-05" in (ROOT / f).read_text(encoding="utf-8")]
    resid_zip = [f for f in FILES_PKG
                 if "mobilegl-dev-1.0.2" in (ROOT / f).read_text(encoding="utf-8")]
    resid_ver = [f for f in FILES_PKG
                 if "'1.0.2'" in (ROOT / f).read_text(encoding="utf-8")]
    bad = []
    if resid_tag:
        bad.append(f"BuildTag 锚残留: {resid_tag}")
    if resid_zip:
        bad.append(f"旧 zip 字面量残留: {resid_zip}")
    if resid_ver:
        bad.append(f"旧版本断言残留: {resid_ver}")
    if bad:
        for b in bad:
            print("FAIL", b)
        return 1
    print("task489_anchor_sweep: ALL OK（残留清零）")
    return 0


if __name__ == "__main__":
    import sys
    sys.exit(main())
