#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task510 换代 sweep（留档重放）—— BuildTag 代际锚顺延（Task509 → Task510）。

本轮 = zink26 加载失败分型定界 + 版本隔离收窄 + 模组页风暴根修轮：
  ① JavaLauncher.m preflight step② 有界化（8s 内嵌看门狗）+ 挂死分型
     （ame510_pfHangKind：1=解析 / 2=dlopen 家族；解析挂死即时持久判决）。
  ② 主探针 LAZY 先行（LWJGL MacOSXLibraryDL 同形；NOW 绑定风暴退居复验）。
  ③ ZL2GamePath.m 跨版本播种收窄（mods/shaderpacks 版本局部化；用户数据
     面救援保形）——「版本隔离问题依旧」行为根修（1KFH8ep + IMG_0870 判例）。
  ④ ZL2VersionPages.m 模组页 applyFilter 150ms 尾随合并（~400 次主线程
     rebuildCards 风暴 → ≤每 150ms 一次）+ 重复 modId (duplicate) 尾标 +
     重复 jar 双源反查豁免（eIVBKcO 冻结另一半真身）。
  ⑤ CurseForgeAPI.m keyless 告警降频（~250 行洪泛 → 每会话一行）。

换代日期取 2026-12-12（全形字面量含日期 = 各代门残留扫描天然按代隔离）。
BuildTag 与 git log max Task 严格等号（Task505-r1 判例）。

历代门翻转向仅限 BuildTag/PROVENANCE 代：
  ① 全形 `Task509 · 2026-12-12` → `Task510 · 2026-12-12`
  ② 前缀形态 `ame415_buildTag = @"Task509 · ` → `@"Task510 · `
  ③ selftest 翻代 mutation 锚 `replace('Task509 · '` → `replace('Task510 · '`
  ④ 双引号前缀形态（task501_selfcheck P1 变异源补漏判例延续）
禁扫面：worklog.md / worklog-archive.md、历代 *_anchor_sweep.py、
libMobileGL.PROVENANCE.md（Task510 代条目追加落盘非 sweep）、
task510_anchor_sweep.py / task510_selfcheck.py（本轮本体）。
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
    "scripts/task508_selfcheck.py",
    "scripts/task509_selfcheck.py",   # ★Task510：前代门靶值顺延（T 随代 Task510）
]
PAIRS_TAG = [
    ("Task509 · 2026-12-12", "Task510 · 2026-12-12"),
    ('ame415_buildTag = @"Task509 · ', 'ame415_buildTag = @"Task510 · '),
    ("replace('Task509 · '", "replace('Task510 · '"),
    ('replace("Task509 · ", "Task508 · ")', 'replace("Task510 · ", "Task509 · ")'),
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
    print("── BuildTag 代际锚顺延（Task509 → Task510）──")
    sweep(FILES_TAG, PAIRS_TAG)
    resid = []
    for rel in FILES_TAG:
        p = ROOT / rel
        if p.exists() and "Task509 · 2026-12-12" in p.read_text(encoding="utf-8"):
            resid.append(rel)
    if resid:
        print(f"  [FAIL] 旧代残留: {resid}")
        return 1
    print("  residual-zero OK（全形旧代残留 = 0）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
