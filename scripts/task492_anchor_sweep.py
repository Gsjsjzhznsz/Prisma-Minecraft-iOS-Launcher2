#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task492 收官 anchor sweep（2026-12-07，留档重放——task491_anchor_sweep 家法）。

背景：Task492 基建轮（65ef291b）已翻代 BuildTag.h → `Task492 · 2026-12-06`，
但 22 个历史门文件的 Task491 正锚未及 sweep（上会话在打包上架前中断）。
本轮 payload 上架（task492_zink26_pack.py 跑批）后一并补齐：

  ① 全形 `Task491 · 2026-12-06` → `Task492 · 2026-12-06`
     （正锚 in tag / in buildtag / in tag_h + 检查名标签 + docstring；
      22 文件全量——grep 实锚其中无 Task491 负锚位，唯一 Task491 负锚在
      task492_selfcheck.py D1 与 task491_anchor_sweep.py 存档对里，二者排除）
  ② task491_selfcheck.py 的 selftest 变异 lambda 同步换源：
     replace('Task491 · 2026-12-06', 'Task490 · 2026-12-05') →
     replace('Task492 · 2026-12-06', 'Task490 · 2026-12-05')
     （变异语义 = 把 BuildTag 翻离当前代即可咬人，靶值 Task490 保持）

排除（不动）：
  - task491_anchor_sweep.py（Task490→491 sweep 的历史留档，pair 记录不可改写）
  - task492_selfcheck.py（D1 负锚 'Task491 · 2026-12-06' not in tag 为活性执法位）

结构门三件（renderers 双条目 + updated 2026-12-07）由本轮 Edit 单独执法，
不属于纯值 sweep 家法，不在此脚本内。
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
]

OLD, NEW = "Task491 · 2026-12-06", "Task492 · 2026-12-06"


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
    print(f"sweep done: {total} 处 Task491 · 2026-12-06 → Task492 · 2026-12-06")

    # 复核：除排除清单外零残留
    residue = []
    for p in (ROOT / "scripts").glob("task4*.py"):
        if p.name in ("task491_anchor_sweep.py", "task492_selfcheck.py"):
            continue
        if OLD in p.read_text(encoding="utf-8"):
            residue.append(p.name)
    if residue:
        print(f"FAIL 残留: {residue}")
        return 1
    print("复核零残留 OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
