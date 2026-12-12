#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task511 换代 sweep（留档重放）—— BuildTag 代际锚顺延（Task510 → Task511）。

本轮 = zink26 判决分型衰减 + 预检可见性 + 版本感知播种轮：
  ① JavaLauncher.m verdict 分型衰减（parsehang 10min 重试 / hang 7d 保形；
     Task510 判例：一次容器 IO 停顿被 hang 判成 7 天禁用 = 「zink26 加载
     失败」每会话连坐）。
  ② 回落 toast 携带预检原因 + ame511_preflight 判决出站遥测（后端
     blamedRenderer 长期全空 = 预检失败零可见性缺口根修）。
  ③ ZL2GamePath.m mods 播种粒度 vid → MC 版本（版本感知播种：源池 jar 读
     fabric.mod.json depends.minecraft / mods.toml versionRange，仅兼容者
     播种，同 modId 去重，mods_v2 台账换代一次性迁移治愈；shaderpacks
     Task510 收窄保形）——「模组不见」复诉行为根修。
  ④ ModService ame511_readJarEntry 类面包装（零新增解压面）。

换代日期取 2026-12-12（全形字面量含日期 = 各代门残留扫描天然按代隔离）。
BuildTag 与 git log max Task 严格等号（Task505-r1 判例）。

历代门翻转向仅限 BuildTag/PROVENANCE 代：
  ① 全形 `Task510 · 2026-12-12` → `Task511 · 2026-12-12`
  ② 前缀形态 `ame415_buildTag = @"Task510 · ` → `@"Task511 · `
  ③ selftest 翻代 mutation 锚 `replace('Task510 · '` → `replace('Task511 · '`
  ④ 双引号前缀形态（task501_selfcheck P1 变异源补漏判例延续）
禁扫面：worklog.md / worklog-archive.md、历代 *_anchor_sweep.py、
libMobileGL.PROVENANCE.md（Task511 代条目追加落盘非 sweep）、
task511_anchor_sweep.py / task511_selfcheck.py（本轮本体）。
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
    "scripts/task510_selfcheck.py",   # ★Task511：前代门靶值顺延（T 随代 Task511）
]
PAIRS_TAG = [
    ("Task510 · 2026-12-12", "Task511 · 2026-12-12"),
    ('ame415_buildTag = @"Task510 · ', 'ame415_buildTag = @"Task511 · '),
    ("replace('Task510 · '", "replace('Task511 · '"),
    ('replace("Task510 · ", "Task509 · ")', 'replace("Task511 · ", "Task510 · ")'),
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
    print("── BuildTag 代际锚顺延（Task510 → Task511）──")
    sweep(FILES_TAG, PAIRS_TAG)
    resid = []
    for rel in FILES_TAG:
        p = ROOT / rel
        if p.exists() and "Task510 · 2026-12-12" in p.read_text(encoding="utf-8"):
            resid.append(rel)
    if resid:
        print(f"  [FAIL] 旧代残留: {resid}")
        return 1
    print("  residual-zero OK（全形旧代残留 = 0）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
