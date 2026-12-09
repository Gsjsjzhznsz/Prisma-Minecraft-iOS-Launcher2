#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task506 换代 sweep（留档重放）—— BuildTag 代际锚顺延（Task505 → Task506）。

本轮 = zink26 崩溃双根修 + 模组页冻结/串页根修轮：
  ① SPIRV-Tools C API 55 符号内嵌 libshaderc_impl（Natives/spirv_tools_impl.c，
     MC 26.4 renderpearl PipelineValidator spvSoftwareVersionString NPE 定谳
     mclo.gs/eIVBKcO）；JavaLauncher 钉 org.lwjgl.shaderc.spirv_tools.libname。
  ② Task499 播种出主线程（串行种子队列 + per-vid 去重 + 空目录合并补种；
     mclo.gs/eIVBKcO 判例「点模组页冻结 ~1min」）。
  ③ 模组扫描隔离收口（影子根禁共享根回退 + ③⑤ 隔离豁免 + 解析路径去重；
     mclo.gs/1KFH8ep 判例「所有模组都串了」）。

换代日期取 2026-12-09（与 Task501-505 同日跨轮；全形字面量含日期 =
各代门残留扫描天然按代隔离）。BuildTag 与 git log max Task 严格等号
（Task505-r1 判例：task439 B3 anchor-behind 提交即必翻代）。

历代门翻转向仅限 BuildTag/PROVENANCE 代：
  ① 全形 `Task505 · 2026-12-09` → `Task506 · 2026-12-09`
  ② 前缀形态 `ame415_buildTag = @"Task505 · ` → `@"Task506 · `
  ③ selftest 翻代 mutation 锚 `replace('Task505 · '` → `replace('Task506 · '`
  ④ 双引号前缀形态（task501_selfcheck P1 变异源补漏判例延续）
禁扫面：worklog.md / worklog-archive.md、历代 *_anchor_sweep.py、
libMobileGL.PROVENANCE.md（Task506 代条目追加落盘非 sweep）、
task506_anchor_sweep.py / task506_selfcheck.py（本轮本体）。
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
]
PAIRS_TAG = [
    ("Task505 · 2026-12-09", "Task506 · 2026-12-09"),
    ('ame415_buildTag = @"Task505 · ', 'ame415_buildTag = @"Task506 · '),
    ("replace('Task505 · '", "replace('Task506 · '"),
    ('replace("Task505 · ", "Task504 · ")', 'replace("Task506 · ", "Task505 · ")'),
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
    print("── BuildTag 代际锚顺延（Task505 → Task506）──")
    sweep(FILES_TAG, PAIRS_TAG)
    resid = []
    for rel in FILES_TAG:
        p = ROOT / rel
        if p.exists() and "Task505 · 2026-12-09" in p.read_text(encoding="utf-8"):
            resid.append(rel)
    if resid:
        print(f"  [FAIL] 旧代残留: {resid}")
        return 1
    print("  residual-zero OK（全形旧代残留 = 0）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
