#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task504 换代 sweep（留档重放）—— BuildTag 代际锚顺延（Task503 → Task504）。

本轮为 1.0 正式版发布收尾轮：网站正式版文案（公测徽章退役）+ 双仓 README
（一代停止维护横幅 / 二代 1.0 发布段与指向修正）+ 一代公告双语置顶 + 遥测
后端接通（Worker indie-feedback + D1 + 自定义域，客户端 ift_ 令牌换发）。
MobileGL 本体零动轮，Task500-503 同族。换代日期取 2026-12-09（与 Task501/
502/503 同日跨轮；全形字面量含日期 = 各代门 C3 残留扫描天然按代隔离）。
历代门翻转向仅限 BuildTag/PROVENANCE 代：
  ① 全形 `Task503 · 2026-12-09` → `Task504 · 2026-12-09`
  ② 前缀形态 `ame415_buildTag = @"Task503 · ` → `@"Task504 · `
  ③ selftest 翻代 mutation 锚 `replace('Task503 · '` → `replace('Task504 · '`
  ④ 双引号前缀形态（task501_selfcheck P1 变异源补漏判例延续）
★本轮 FILES_TAG 相对 Task503 轮新增 task503_selfcheck.py：其代际门正锚/负锚
随代顺延（前代门翻新代靶值判例——task502 sweep 对 task501_selfcheck 同款）。
禁扫面：worklog.md / worklog-archive.md、历代 *_anchor_sweep.py、
libMobileGL.PROVENANCE.md（Task503 代条目 = 历史留档，Task504 代条目追加落
盘非 sweep）、字节手术留档本体、task504_anchor_sweep.py / task504_selfcheck.py
（本轮本体，落盘即新代字面量）。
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
    "scripts/task500_selfcheck.py",
    "scripts/task501_selfcheck.py",
    "scripts/task502_selfcheck.py",
    "scripts/task503_selfcheck.py",
]
PAIRS_TAG = [
    ("Task503 · 2026-12-09", "Task504 · 2026-12-09"),
    ('ame415_buildTag = @"Task503 · ', 'ame415_buildTag = @"Task504 · '),
    ("replace('Task503 · '", "replace('Task504 · '"),
    ('replace("Task503 · ", "Task502 · ")', 'replace("Task504 · ", "Task503 · ")'),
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
    print("── BuildTag 代际锚顺延（Task503 → Task504）──")
    sweep(FILES_TAG, PAIRS_TAG)
    resid = []
    for rel in FILES_TAG:
        p = ROOT / rel
        if p.exists() and "Task503 · 2026-12-09" in p.read_text(encoding="utf-8"):
            resid.append(rel)
    if resid:
        print(f"  [FAIL] 旧代残留: {resid}")
        return 1
    print("  residual-zero OK（全形旧代残留 = 0）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
