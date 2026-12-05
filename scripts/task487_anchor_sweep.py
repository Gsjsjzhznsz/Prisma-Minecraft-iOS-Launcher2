#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task487/488 换代 sweep(488 轮重放:Task487 · 2026-12-05 → Task488 · 2026-12-05) —— 历史门禁的 BuildTag 代际锚顺延（Task484 轮「九红门
转锚」同惯例：每轮合流清单必含「历史门代际锚重锚当前轮」，锚落后即红）。

范围：18 个历史 selfcheck 门中锚 `Task486 · 2026-12-02` 字面量者，全部顺延
`Task487 · 2026-12-05`；task475 的前缀形态锚 `@"Task486 · ` 同步顺延。
负锚（Task464/478/484/485 not in）不动——负锚语义 = 旧代残留清零执法。
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent / "scripts"
FILES = [
    "task451_selfcheck.py", "task452_selfcheck.py", "task457_selfcheck.py",
    "task461_selfcheck.py", "task462_selfcheck.py", "task464_selfcheck.py",
    "task465_selfcheck.py", "task466_selfcheck.py", "task467_selfcheck.py",
    "task471_selfcheck.py", "task473_selfcheck.py", "task475_selfcheck.py",
    "task476_selfcheck.py", "task477_selfcheck.py", "task478_selfcheck.py",
    "task487_selfcheck.py",
    "ame468_selfcheck.py",
    "task479_selfcheck.py", "task480_selfcheck.py", "task482_selfcheck.py",
    "task484_selfcheck.py", "task485_selfcheck.py", "task486_selfcheck.py",
]
PAIRS = [
    ("Task486 · 2026-12-02", "Task487 · 2026-12-05"),
    ("Task487 · 2026-12-05", "Task488 · 2026-12-05"),
    ('ame415_buildTag = @"Task486 · ', 'ame415_buildTag = @"Task488 · '),
    ("'ame415_buildTag = @\"Task486 · '", "'ame415_buildTag = @\"Task487 · '"),
    ('ame415_buildTag = @"Task487 · ', 'ame415_buildTag = @"Task488 · '),
    ("pidx['updated'] == '2026-11-25'", "pidx['updated'] == '2026-12-05'"),
    ("mobileglues-dev-1.0.0.zip", "mobileglues-dev-1.0.1.zip"),
]

total = 0
for name in FILES:
    p = ROOT / name
    text = p.read_text(encoding="utf-8")
    n = 0
    for old, new in PAIRS:
        c = text.count(old)
        if c:
            text = text.replace(old, new)
            n += c
    if n:
        p.write_text(text, encoding="utf-8")
        print(f"{name}: {n} 处顺延")
        total += n
print(f"done -- {total} 处")
