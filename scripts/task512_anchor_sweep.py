#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task512 换代 sweep（留档重放）—— BuildTag 代际锚顺延（Task511 → Task512）。

本轮 = zink26 判决代际绑定 + 播种依赖闭包 + staging 旁路轮：
  ① JavaLauncher.m 判决 key 携探针代际后缀 pf3（NOW 时代 hang 判决在 LAZY
     时代继续生效 = 两轮复诉探针从未重跑，latestlog.txt line245 判例）+
     hang 衰减 7d → 30min。
  ② ZL2GamePath.m 池 jar 清单（ame512_jarManifest）+ 依赖闭包不动点选种
     （ame512_dependencyClosedPlan：提供者拉入 / 不可满足剔除）+ mods_v3
     台账换代一次性迁移（ame512_closureRepairVersionMods）——「Could not
     find adapter 'kotlin'」GUI 崩溃家族根修。
  ③ ZL2GamePath.m gameDirForProfile staging 旁路（ame512_isImportStagingPath）
     + ModService.m 扫描根纵深防线——「模组不见了」第一根（profile gameDir
     停留 modrinth_<UUID> 导入临时目录直通）。

换代日期取 2026-12-13（全形字面量含日期 = 各代门残留扫描天然按代隔离）。
BuildTag 与 git log max Task 严格等号（Task505-r1 判例）。

历代门翻转向仅限 BuildTag/PROVENANCE 代：
  ① 全形 `Task511 · 2026-12-12` → `Task512 · 2026-12-13`
  ② 前缀形态 `ame415_buildTag = @"Task511 · ` → `@"Task512 · `
  ③ selftest 翻代 mutation 锚 `replace('Task511 · '` → `replace('Task512 · '`
  ④ 双引号前缀形态（task501_selfcheck P1 变异源补漏判例延续）
禁扫面：worklog.md / worklog-archive.md、历代 *_anchor_sweep.py、
libMobileGL.PROVENANCE.md（Task512 代条目追加落盘非 sweep）、
task512_anchor_sweep.py / task512_selfcheck.py（本轮本体）。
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
    "scripts/task509_selfcheck.py",
    "scripts/task510_selfcheck.py",
    "scripts/task511_selfcheck.py",   # ★Task512：前代门靶值顺延（T 随代 Task512；A2 已随本轮 1800 重锚）
]
PAIRS_TAG = [
    ("Task511 · 2026-12-12", "Task512 · 2026-12-13"),
    ('ame415_buildTag = @"Task511 · ', 'ame415_buildTag = @"Task512 · '),
    ("replace('Task511 · '", "replace('Task512 · '"),
    ('replace("Task511 · ", "Task510 · ")', 'replace("Task512 · ", "Task511 · ")'),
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
    print("── BuildTag 代际锚顺延（Task511 → Task512）──")
    sweep(FILES_TAG, PAIRS_TAG)
    resid = []
    for rel in FILES_TAG:
        p = ROOT / rel
        if p.exists() and "Task511 · 2026-12-12" in p.read_text(encoding="utf-8"):
            resid.append(rel)
    if resid:
        print(f"  [FAIL] 旧代残留: {resid}")
        return 1
    print("  residual-zero OK（全形旧代残留 = 0）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
