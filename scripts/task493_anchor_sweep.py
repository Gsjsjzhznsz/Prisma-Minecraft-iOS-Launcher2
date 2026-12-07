#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task493 收官 anchor sweep（2026-12-07，留档重放——task492_anchor_sweep 家法）。

背景：Task493 收敛轮把 BuildTag.h 翻代 → `Task493 · 2026-12-07`（重制版报告
P0-1/P1-1/2/3/P1-5 + P2-1/6/8/12/14 + 包名 prisma2 + 官网 MD3 文档站），
历史门的 Task492 正锚需顺延。本轮一并清偿 Task492 轮遗留幽灵门：task492_selfcheck.py
门体在库而电池未登记（Task439 判例「门在库不在电池 = 静默漂移」）——本轮补登记
（+task492 +task492_self 两行）。

  ① 全形 `Task492 · 2026-12-06` → `Task493 · 2026-12-07`
     （正锚 in tag / 检查名标签 / docstring / selftest 变异 lambda 换源——
      变异语义 = 把 BuildTag 翻离当前代即可咬人，靶值旧代保持）
  ② task492_selfcheck.py 含在内（本轮起入电池，非排除项）

排除（不动）：
  - task492_anchor_sweep.py（Task491→492 sweep 的历史留档，pair 记录不可改写）
  - task493_anchor_sweep.py（本脚本自身）
  - task493_selfcheck.py（Task493 代新门，直接锚 Task493，无旧代全形残留）
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

SWEEP_FILES = [
    "scripts/task451_selfcheck.py",
    "scripts/task452_selfcheck.py",
    "scripts/task457_selfcheck.py",
    "scripts/task461_selfcheck.py",
    "scripts/task462_selfcheck.py",
    "scripts/task464_selfcheck.py",
    "scripts/task465_selfcheck.py",
    "scripts/task466_selfcheck.py",
    "scripts/task467_selfcheck.py",
    "scripts/task471_selfcheck.py",
    "scripts/task473_selfcheck.py",
    "scripts/task479_selfcheck.py",
    "scripts/task480_selfcheck.py",
    "scripts/task482_selfcheck.py",
    "scripts/task484_selfcheck.py",
    "scripts/task485_selfcheck.py",
    "scripts/task486_selfcheck.py",
    "scripts/task487_selfcheck.py",
    "scripts/task488_selfcheck.py",
    "scripts/task489_selfcheck.py",
    "scripts/task490_selfcheck.py",
    "scripts/task491_selfcheck.py",
    "scripts/task492_selfcheck.py",
]

OLD, NEW = "Task492 · 2026-12-06", "Task493 · 2026-12-07"



PREFIX_FILES = [
    "scripts/ame468_selfcheck.py",
    "scripts/task475_selfcheck.py",
    "scripts/task476_selfcheck.py",
    "scripts/task477_selfcheck.py",
    "scripts/task478_selfcheck.py",
]

PREFIX_OLD, PREFIX_NEW = 'Task492 · ', 'Task493 · '

def main() -> int:
    total = 0
    for rel in SWEEP_FILES:
        p = ROOT / rel
        text = p.read_text(encoding="utf-8")
        n = text.count(OLD)
        if n == 0:
            print(f"  SKIP {rel}（零命中）")
            continue
        p.write_text(text.replace(OLD, NEW), encoding="utf-8")
        total += n
        print(f"  {n}× {rel}")
    print(f"sweep done: {total} 处 Task492 · 2026-12-06 → Task493 · 2026-12-07")

    # ② 前缀形态（ame415_buildTag = @"Task492 · 无日期）——task475/476/477/478/ame468
    #    五门的历史锚形态，492 sweep 全形家法未覆盖的残留面
    ptotal = 0
    for rel in PREFIX_FILES:
        p = ROOT / rel
        text = p.read_text(encoding="utf-8")
        n = text.count(PREFIX_OLD)
        if n == 0:
            print(f"  SKIP {rel}（前缀零命中）")
            continue
        p.write_text(text.replace(PREFIX_OLD, PREFIX_NEW), encoding="utf-8")
        ptotal += n
        print(f"  {n}× {rel}（前缀）")
    print(f"prefix sweep done: {ptotal} 处 Task492 · → Task493 ·")

    # 复核：除排除清单外零残留
    residue = []
    for p in (ROOT / "scripts").glob("task4*.py"):
        if p.name in ("task492_anchor_sweep.py", "task493_anchor_sweep.py",
                      "task493_selfcheck.py"):
            continue
        txt = p.read_text(encoding="utf-8")
        if OLD in txt or ('Task492 · ' in txt and p.name not in ("task492_anchor_sweep.py",)):
            residue.append(p.name)
    if residue:
        print(f"FAIL 残留: {residue}")
        return 1
    print("复核零残留 OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
