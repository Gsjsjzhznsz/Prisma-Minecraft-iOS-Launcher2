#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task509 换代 sweep（留档重放）—— BuildTag 代际锚顺延（Task508 → Task509）。

本轮 = zink26 「35s 后永远未响应」家族根治轮：
  ① JavaLauncher.m preflight 判决缓存（verdict cache：hang/inflight-stale
     零 dlopen 跳探——Dec 12 latestlog e285e63 判例：Task507 看门狗超时后
     回落链撞孤儿 probe 线程持有的 dyld runtime lock，回落/求JVM链连环冻死）。
  ② dyld 毒锁探测（ame508_dyldLockAlive：5s 探 libz.1 缓存路；毒锁 = hang
     判决落账 + 干净 exit(0)，绝不带毒会话发射；非毒照常回落）。
  ③ 探针完成侧判决落账（fast-fail 清账可重试 + 迟到完成补记不再误判）。
  ④ 分步取证锚补全（step② done / step③ sibling enumeration+done /
     step④ done 全带耗时 ms——下一份冻结日志精确定界）。

换代日期取 2026-12-12（全形字面量含日期 = 各代门残留扫描天然按代隔离）。
BuildTag 与 git log max Task 严格等号（Task505-r1 判例）。

历代门翻转向仅限 BuildTag/PROVENANCE 代：
  ① 全形 `Task507 · 2026-12-10` → `Task508 · 2026-12-12`
  ② 前缀形态 `ame415_buildTag = @"Task507 · ` → `@"Task508 · `
  ③ selftest 翻代 mutation 锚 `replace('Task507 · '` → `replace('Task508 · '`
  ④ 双引号前缀形态（task501_selfcheck P1 变异源补漏判例延续）
禁扫面：worklog.md / worklog-archive.md、历代 *_anchor_sweep.py、
libMobileGL.PROVENANCE.md（Task508 代条目追加落盘非 sweep）、
task509_anchor_sweep.py / task509_selfcheck.py（本轮本体）。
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
    "scripts/task505_selfcheck.py",
    "scripts/task506_selfcheck.py",
    "scripts/task507_selfcheck.py",
    "scripts/task508_selfcheck.py",   # ★Task509：前代门靶值顺延（T 随代 Task509）
]
PAIRS_TAG = [
    ("Task508 · 2026-12-12", "Task509 · 2026-12-12"),
    ('ame415_buildTag = @"Task508 · ', 'ame415_buildTag = @"Task509 · '),
    ("replace('Task508 · '", "replace('Task509 · '"),
    ('replace("Task508 · ", "Task507 · ")', 'replace("Task509 · ", "Task508 · ")'),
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
    print("── BuildTag 代际锚顺延（Task508 → Task509）──")
    sweep(FILES_TAG, PAIRS_TAG)
    resid = []
    for rel in FILES_TAG:
        p = ROOT / rel
        if p.exists() and "Task508 · 2026-12-12" in p.read_text(encoding="utf-8"):
            resid.append(rel)
    if resid:
        print(f"  [FAIL] 旧代残留: {resid}")
        return 1
    print("  residual-zero OK（全形旧代残留 = 0）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
