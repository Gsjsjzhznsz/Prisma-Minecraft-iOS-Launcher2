#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task507 换代 sweep（留档重放）—— BuildTag 代际锚顺延（Task506 → Task507）。

本轮 = spvValidate NULL 诊断误杀根修 + 版本隔离失效（播种复活）根修 +
zink26 dlopen 挂死看门狗 + 崩溃分析双通道收集轮：
  ① spirv_tools_impl.c pDiagnostic 可选化（mclo.gs/zO7aZjW 判例：MC
     PipelineValidator 传 NULL 诊断 → 旧实现返 INVALID_DIAGNOSTIC(13) →
     'Unknown(13)' → pipeline/gui_default 崩，MobileGL/zink26 双后端共死）。
  ② ZL2GamePath.m 播种台账 .ame499_seeded（用户判例「版本隔离失效」：Task506
     空目录合并补种把用户清空的隔离版本复活成主根联合集）。
  ③ JavaLauncher.m preflight 35s 看门狗（zink26 冻结判例：dlopen
     libOSMesa26 静态初始化挂死；超时走 Task495-A 内置 osm 回落链）。
  ④ AmeTelemetry ame503_postCrashAnalysisKind（SceneDelegate 通道 A +
     PLCrashView 通道 B）+ worker.js analysis 信封/展示/契约。

换代日期取 2026-12-10（全形字面量含日期 = 各代门残留扫描天然按代隔离）。
BuildTag 与 git log max Task 严格等号（Task505-r1 判例）。

历代门翻转向仅限 BuildTag/PROVENANCE 代：
  ① 全形 `Task506 · 2026-12-09` → `Task507 · 2026-12-10`
  ② 前缀形态 `ame415_buildTag = @"Task506 · ` → `@"Task507 · `
  ③ selftest 翻代 mutation 锚 `replace('Task506 · '` → `replace('Task507 · '`
  ④ 双引号前缀形态（task501_selfcheck P1 变异源补漏判例延续）
禁扫面：worklog.md / worklog-archive.md、历代 *_anchor_sweep.py、
libMobileGL.PROVENANCE.md（Task507 代条目追加落盘非 sweep）、
task507_anchor_sweep.py / task507_selfcheck.py（本轮本体）。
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
    "scripts/task506_selfcheck.py",   # ★Task507：前代门靶值顺延（T 随代 Task507）
]
PAIRS_TAG = [
    ("Task506 · 2026-12-09", "Task507 · 2026-12-10"),
    ('ame415_buildTag = @"Task506 · ', 'ame415_buildTag = @"Task507 · '),
    ("replace('Task506 · '", "replace('Task507 · '"),
    ('replace("Task506 · ", "Task505 · ")', 'replace("Task507 · ", "Task506 · ")'),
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
    print("── BuildTag 代际锚顺延（Task506 → Task507）──")
    sweep(FILES_TAG, PAIRS_TAG)
    resid = []
    for rel in FILES_TAG:
        p = ROOT / rel
        if p.exists() and "Task506 · 2026-12-09" in p.read_text(encoding="utf-8"):
            resid.append(rel)
    if resid:
        print(f"  [FAIL] 旧代残留: {resid}")
        return 1
    print("  residual-zero OK（全形旧代残留 = 0）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
