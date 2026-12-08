#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task502 换代 sweep（留档重放）—— BuildTag 代际锚顺延（Task501 → Task502）。

本轮为 UI 病理修复轮（IMG_0854 / mclo.gs/Zp77dRj 病历：版本详情页头卡自高
悬空被引擎整屏拉满、左轨被压灭），无渲染器包版本换代对（MobileGL 本体零动
轮，Task500/501 同族）。换代日期取 2026-12-09（与 Task501 同日跨轮；全形
字面量含日期 = 各代门 C3 残留扫描天然按代隔离）。
历代门翻转向仅限 BuildTag/PROVENANCE 代：
  ① 全形 `Task501 · 2026-12-09` → `Task502 · 2026-12-09`
     （正锚 in tag；前代负锚 not in tag 语义 = 旧代残留清零执法）；
  ② 前缀形态 `ame415_buildTag = @"Task501 · ` → `@"Task502 · `
     （task475/476/477/478/ame468 形态，前缀漏网教训延续）；
  ③ selftest 翻代 mutation 锚 `replace('Task501 · '` → `replace('Task502 · '`
     （task476 S3 探针/task491 C1 变异源/task500_self selftest 变异源，靶值旧代
     保持，变异源随代顺延）。
★本轮 FILES_TAG 相对 Task501 轮新增 task501_selfcheck.py：其 C1 正锚/C3 负锚
随代顺延（Task501 sweep 对 task500_selfcheck 同款先例——前代门翻新代靶值）。
禁扫面（历史判例字面量）：worklog.md / worklog-archive.md（历史段留档）、
历代 *_anchor_sweep.py（留档重放本体，含 task500/501_anchor_sweep.py）、
libMobileGL.PROVENANCE.md（Task501 代条目 = 历史留档，Task502 代条目以追加
形式落盘，非 sweep）、task500r2_makefile_tabs.py（r2 留档重放本体）、
task501_asm_upgrade.py（Task501 字节手术本体）、task502_anchor_sweep.py /
task502_selfcheck.py（本轮本体，落盘即新代字面量，无旧代残留）。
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
]
PAIRS_TAG = [
    ("Task501 · 2026-12-09", "Task502 · 2026-12-09"),
    ('ame415_buildTag = @"Task501 · ', 'ame415_buildTag = @"Task502 · '),
    ("replace('Task501 · '", "replace('Task502 · '"),
    # ★双引号前缀形态（task501_selfcheck P1 变异源，Task502 轮实锤补漏：
    #   原单引号对在双引号文件上零命中 → 前代变异源悬空旧代 = selftest 翻红）；
    #   源/靶双双顺延一代（Task501→Task500 ⇒ Task502→Task501）
    ('replace("Task501 · ", "Task500 · ")', 'replace("Task502 · ", "Task501 · ")'),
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
    print("── BuildTag 代际锚顺延（Task501 → Task502）──")
    sweep(FILES_TAG, PAIRS_TAG)
    resid = []
    for rel in FILES_TAG:
        p = ROOT / rel
        if p.exists() and "Task501 · 2026-12-09" in p.read_text(encoding="utf-8"):
            resid.append(rel)
    if resid:
        print(f"  [FAIL] 旧代残留: {resid}")
        return 1
    print("  residual-zero OK（全形旧代残留 = 0）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
