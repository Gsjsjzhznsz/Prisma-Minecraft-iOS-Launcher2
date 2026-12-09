#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task505 换代 sweep（留档重放）—— BuildTag 代际锚顺延（Task504 → Task505）。

本轮为匿名遥测平台 v3 模块化多项目轮（projects/ingest_tokens 注册表 + 分析台
六视图 + JSON API v1 + 接入文档 + 清理工具）。MobileGL 本体零动轮，Task500-504
同族。换代日期取 2026-12-09（与 Task501-504 同日跨轮；全形字面量含日期 =
各代门 C3 残留扫描天然按代隔离）。
翻代实锚（CI run 48269058219 Development 'build failed before producing
build_output.log'）：task439_buildtag_anchor B3 = tag=504 < log=505 —— 提交
Task505 即必翻代，BuildTag 与 git log max Task 严格等号（非 ±1）。
历代门翻转向仅限 BuildTag/PROVENANCE 代：
  ① 全形 `Task504 · 2026-12-09` → `Task505 · 2026-12-09`
  ② 前缀形态 `ame415_buildTag = @"Task504 · ` → `@"Task505 · `
  ③ selftest 翻代 mutation 锚 `replace('Task504 · '` → `replace('Task505 · '`
  ④ 双引号前缀形态（task501_selfcheck P1 变异源补漏判例延续）
★本轮 FILES_TAG 相对 Task504 轮新增 task504_selfcheck.py：其代际门正锚/负锚
随代顺延（前代门翻新代靶值判例——task502/504 sweep 同款）。
禁扫面：worklog.md / worklog-archive.md、历代 *_anchor_sweep.py、
libMobileGL.PROVENANCE.md（Task504 代条目 = 历史留档，Task505 代条目追加落
盘非 sweep）、字节手术留档本体、task505_anchor_sweep.py / task505_selfcheck.py
（本轮本体，落盘即新代字面量或零代字面量）。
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
    "scripts/task504_selfcheck.py",
]
PAIRS_TAG = [
    ("Task504 · 2026-12-09", "Task505 · 2026-12-09"),
    ('ame415_buildTag = @"Task504 · ', 'ame415_buildTag = @"Task505 · '),
    ("replace('Task504 · '", "replace('Task505 · '"),
    ('replace("Task504 · ", "Task503 · ")', 'replace("Task505 · ", "Task504 · ")'),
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
    print("── BuildTag 代际锚顺延（Task504 → Task505）──")
    sweep(FILES_TAG, PAIRS_TAG)
    resid = []
    for rel in FILES_TAG:
        p = ROOT / rel
        if p.exists() and "Task504 · 2026-12-09" in p.read_text(encoding="utf-8"):
            resid.append(rel)
    if resid:
        print(f"  [FAIL] 旧代残留: {resid}")
        return 1
    print("  residual-zero OK（全形旧代残留 = 0）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
