#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task500 换代 sweep（留档重放）—— BuildTag 代际锚顺延（Task499 → Task500）。

本轮为 Java agent（irisbridge）+ UI 全局越界自愈网轮，无渲染器包版本换代对
（MobileGL 本体零动轮，Task499 同族），历代门翻转向仅限 BuildTag/PROVENANCE 代：
  ① 全形 `Task499 · 2026-12-08` → `Task500 · 2026-12-08`
     （正锚 in tag；前代负锚 not in tag 语义 = 旧代残留清零执法）；
  ② 前缀形态 `ame415_buildTag = @"Task499 · ` → `@"Task500 · `
     （task475/476/477/478/ame468 形态，前缀漏网教训延续）；
  ③ selftest 翻代 mutation 锚 `replace('Task499 · '` → `replace('Task500 · '`
     （task476 S3 探针/task491 C1 变异源，靶值旧代保持，变异源随代顺延）。
禁扫面（历史判例字面量）：worklog.md / worklog-archive.md（历史段留档）、
历代 *_anchor_sweep.py（留档重放本体）、libMobileGL.PROVENANCE.md（Task499 代
条目 = 历史留档，Task500 代条目以追加形式落盘，非 sweep）。
task499 前历代 sweep 脚本为各轮留档重放，本脚本不触碰。
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

FILES_TAG = [
    "Natives/BuildTag.h",
    "scripts/ame468_selfcheck.py",
    "scripts/task451_selfcheck.py", "scripts/task452_selfcheck.py",
    "scripts/task457_selfcheck.py", "scripts/task461_selfcheck.py",
    "scripts/task462_selfcheck.py", "scripts/task464_selfcheck.py",
    "scripts/task465_selfcheck.py", "scripts/task466_selfcheck.py",
    "scripts/task467_selfcheck.py", "scripts/task471_selfcheck.py",
    "scripts/task473_selfcheck.py", "scripts/task475_selfcheck.py",
    "scripts/task476_selfcheck.py", "scripts/task477_selfcheck.py",
    "scripts/task478_selfcheck.py", "scripts/task479_selfcheck.py",
    "scripts/task480_selfcheck.py", "scripts/task482_selfcheck.py",
    "scripts/task484_selfcheck.py", "scripts/task485_selfcheck.py",
    "scripts/task486_selfcheck.py", "scripts/task487_selfcheck.py",
    "scripts/task488_selfcheck.py", "scripts/task489_selfcheck.py",
    "scripts/task490_selfcheck.py", "scripts/task491_selfcheck.py",
    "scripts/task492_selfcheck.py", "scripts/task493_selfcheck.py",
    "scripts/task494_selfcheck.py", "scripts/task498_mobilegl_builtin_swap.py",
    "scripts/task498_selfcheck.py",
]
PAIRS_TAG = [
    ("Task499 · 2026-12-08", "Task500 · 2026-12-08"),
    ('ame415_buildTag = @"Task499 · ', 'ame415_buildTag = @"Task500 · '),
    ("replace('Task499 · '", "replace('Task500 · '"),
]


def sweep(paths, pairs):
    for rel in paths:
        p = ROOT / rel
        if not p.exists():
            print(f"  MISSING {rel}")
            continue
        t = p.read_text(encoding="utf-8")
        orig = t
        for old, new in pairs:
            t = t.replace(old, new)
        if t != orig:
            p.write_text(t, encoding="utf-8")
            print(f"  swept {rel}")
        else:
            print(f"  no-op {rel}")


def main():
    print("── BuildTag 代际锚顺延（Task499 → Task500）──")
    sweep(FILES_TAG, PAIRS_TAG)
    resid = []
    for rel in FILES_TAG:
        p = ROOT / rel
        if p.exists() and "Task499 · 2026-12-08" in p.read_text(encoding="utf-8"):
            resid.append(rel)
    if resid:
        print(f"  [FAIL] 旧代残留: {resid}")
        return 1
    print("  residual-zero OK（全形旧代残留 = 0）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
