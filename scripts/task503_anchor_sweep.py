#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task503 换代 sweep（留档重放）—— BuildTag 代际锚顺延（Task502 → Task503）。

本轮为匿名信息收集 + 1.0 正式版发布轮（无渲染器包版本换代对，MobileGL 本体
零动轮，Task500-502 同族）。换代日期取 2026-12-09（与 Task501/502 同日跨轮；
全形字面量含日期 = 各代门 C3 残留扫描天然按代隔离）。
历代门翻转向仅限 BuildTag/PROVENANCE 代：
  ① 全形 `Task502 · 2026-12-09` → `Task503 · 2026-12-09`
     （正锚 in tag；前代负锚 not in tag 语义 = 旧代残留清零执法）；
  ② 前缀形态 `ame415_buildTag = @"Task502 · ` → `@"Task503 · `
     （task475/476/477/478/ame468 形态，前缀漏网教训延续）；
  ③ selftest 翻代 mutation 锚 `replace('Task502 · '` → `replace('Task503 · '`
     （task476 S3 探针/task491 C1 变异源/task500_self selftest 变异源，靶值旧代
     保持，变异源随代顺延）。
★本轮 FILES_TAG 相对 Task502 轮新增 task502_selfcheck.py：其 C3 正锚/负锚
随代顺延（Task502 sweep 对 task501_selfcheck 同款先例——前代门翻新代靶值）。
禁扫面（历史判例字面量）：worklog.md / worklog-archive.md（历史段留档）、
历代 *_anchor_sweep.py（留档重放本体，含 task500/501/502_anchor_sweep.py）、
libMobileGL.PROVENANCE.md（Task502 代条目 = 历史留档，Task503 代条目以追加
形式落盘，非 sweep）、task500r2_makefile_tabs.py / task501_asm_upgrade.py
（字节手术留档本体）、task503_anchor_sweep.py / task503_selfcheck.py（本轮
本体，落盘即新代字面量，无旧代残留）。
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
]
PAIRS_TAG = [
    ("Task502 · 2026-12-09", "Task503 · 2026-12-09"),
    ('ame415_buildTag = @"Task502 · ', 'ame415_buildTag = @"Task503 · '),
    ("replace('Task502 · '", "replace('Task503 · '"),
    # ★双引号前缀形态（task501_selfcheck P1 变异源，Task502 轮实锤补漏先例延续：
    #   源/靶双双顺延一代）
    ('replace("Task502 · ", "Task501 · ")', 'replace("Task503 · ", "Task502 · ")'),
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
    print("── BuildTag 代际锚顺延（Task502 → Task503）──")
    sweep(FILES_TAG, PAIRS_TAG)
    resid = []
    for rel in FILES_TAG:
        p = ROOT / rel
        if p.exists() and "Task502 · 2026-12-09" in p.read_text(encoding="utf-8"):
            resid.append(rel)
    if resid:
        print(f"  [FAIL] 旧代残留: {resid}")
        return 1
    print("  residual-zero OK（全形旧代残留 = 0）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
