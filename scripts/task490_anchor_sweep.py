#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task490 换代 sweep（留档重放）—— BuildTag 代际锚顺延（Task489 → Task490）。

本轮无渲染器包版本换代对（Task490 通道收敛 = mobilegl-dev 插件包双仓退役，
门禁翻转向由 task490 逐门手改——退役 id 字面量必须以「不存在」负锚形态保留，
禁止 sweep 误换）。仅 BuildTag 代际锚顺延：
  ① 全形 `Task489 · 2026-12-05` → `Task490 · 2026-12-05`（正锚 in tag；
     前代负锚 not in tag 语义 = 旧代残留清零执法，随全形对天然翻代）；
  ② 前缀形态 `ame415_buildTag = @"Task489 · ` → `Task490 · `
     （task475/476-W1/ame468 形态，task487 轮前缀漏网教训延续）；
  ③ task476-S3 翻代 mutation 锚 `replace('Task489 · '` → `replace('Task490 · '`
     （task489 轮同形态漏网判例：mutation 锚无日期尾 = 全形对天然漏网，必须单列）。
task489_anchor_sweep.py 为 489 轮留档重放，本脚本不触碰（历史判例字面量禁扫）。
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
    "task487_selfcheck.py", "task488_selfcheck.py", "task489_selfcheck.py",
]
PAIRS_TAG = [
    ("Task489 · 2026-12-05", "Task490 · 2026-12-05"),
    ('ame415_buildTag = @"Task489 · ', 'ame415_buildTag = @"Task490 · '),
    ("replace('Task489 · '", "replace('Task490 · '"),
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
    print("── BuildTag 代际锚顺延（Task489 → Task490）──")
    sweep(FILES_TAG, PAIRS_TAG)
    resid = [f for f in FILES_TAG
             if "Task489 · 2026-12-05" in (ROOT / f).read_text(encoding="utf-8")]
    resid_mut = [f for f in FILES_TAG
                 if "replace('Task489 · '" in (ROOT / f).read_text(encoding="utf-8")]
    bad = []
    if resid:
        bad.append(f"BuildTag 正锚残留: {resid}")
    if resid_mut:
        bad.append(f"S3 mutation 锚残留: {resid_mut}")
    if bad:
        for b in bad:
            print("FAIL", b)
        return 1
    print("task490_anchor_sweep: ALL OK（残留清零）")
    return 0


if __name__ == "__main__":
    import sys
    sys.exit(main())
