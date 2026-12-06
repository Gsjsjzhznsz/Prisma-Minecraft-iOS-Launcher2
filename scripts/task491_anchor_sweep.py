#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task491 换代 sweep（留档重放）—— BuildTag 代际锚顺延（Task490 → Task491）。

本轮无渲染器包版本换代对（Task491 = 主页崩溃根修 + 幽灵实例卫生，与渲染器
包/索引零交集，历代门翻转向为零）。仅 BuildTag 代际锚顺延：
  ① 全形 `Task490 · 2026-12-05` → `Task491 · 2026-12-06`（正锚 in tag；
     前代负锚 not in tag 语义 = 旧代残留清零执法，随全形对天然翻代）；
  ② 前缀形态 `ame415_buildTag = @"Task490 · ` → `Task491 · `
     （task475/476-W1/ame468 形态，task487 轮前缀漏网教训延续）；
  ③ task476-S3 翻代 mutation 锚 `replace('Task490 · '` → `replace('Task491 · '`
     （task489/490 轮同形态漏网判例：mutation 锚无日期尾 = 全形对天然漏网，
     必须单列）。
task490_anchor_sweep.py 为 490 轮留档重放，本脚本不触碰（历史判例字面量禁扫）。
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
    "task490_selfcheck.py",
]
PAIRS_TAG = [
    ("Task490 · 2026-12-05", "Task491 · 2026-12-06"),
    ('ame415_buildTag = @"Task490 · ', 'ame415_buildTag = @"Task491 · '),
    ("replace('Task490 · '", "replace('Task491 · '"),
]


def sweep(files, pairs):
    for fn in files:
        p = ROOT / fn
        if not p.exists():
            print(f"  MISSING {fn}")
            continue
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
    print("── BuildTag 代际锚顺延（Task490 → Task491）──")
    sweep(FILES_TAG, PAIRS_TAG)
    resid = [f for f in FILES_TAG
             if (ROOT / f).exists()
             and "Task490 · 2026-12-05" in (ROOT / f).read_text(encoding="utf-8")]
    resid_mut = [f for f in FILES_TAG
                 if (ROOT / f).exists()
                 and "replace('Task490 · '" in (ROOT / f).read_text(encoding="utf-8")]
    bad = []
    if resid:
        bad.append(f"全形残留 {resid}")
    if resid_mut:
        bad.append(f"mutation 锚残留 {resid_mut}")
    if bad:
        print("[FAIL] " + "; ".join(bad))
        return 1
    print("[OK] 顺延零残留")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
