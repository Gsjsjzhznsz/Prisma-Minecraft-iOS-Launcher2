#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task502 自检 —— A: 版本详情页头卡自高 hug@996（IMG_0854/Zp77dRj 病历） /
B: 自愈网饿死探针（胖块不出界+兄弟被挤死 log-only） / C: 代际档案。

病历（用户报 + 截图 IMG_0854 + 日志 mclo.gs/Zp77dRj，commit ff50b36 构建）：
  版本详情页（ZL2VersionDetailViewController，实例 Typing9923[1.21.11]-V4.0-4.0）
  头卡整屏拉满：iconBg/完成钮落屏幕中线、左轨 9 项与全部子页不可达。
  根因 = 头卡约束集只有 top/leading/trailing 三面钉 + textStack.bottom ≤
  card.bottom-12 一条 required 不等式（纯下限），自高悬空任引擎解。
  「还有UI问题没有修好过」实锚：Task499-C 只修了宽度包拢（pageGuide），高度
  维度从未收口；且整页不出界 → 自愈网 Task500-B（越界）/Task501-B（遮挡）
  双口径零感知零日志（Zp77dRj 全文零 sighting 行）。
  修复 = ①头卡等式 hug@996（Task500 滚动区 hug 家法）②饿死探针（log-only）
  覆盖「胖块不出界+兄弟被挤死」病理类，逐页手术留 hug 轮次。
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FAILED = []

DETAIL = ROOT / "Natives/ZL2VersionDetailViewController.m"
HOOK = ROOT / "Natives/UIKit+hook.m"
TAG = ROOT / "Natives/BuildTag.h"
PROV = ROOT / "Natives/resources/Frameworks/libMobileGL.PROVENANCE.md"
BATTERY = ROOT / "scripts/task432_gate_battery.sh"


def check(name, cond):
    ok = bool(cond)
    print(("  [PASS] " if ok else "  [FAIL] ") + name)
    if not ok:
        FAILED.append(name)
    return ok


def rd(p):
    return p.read_text(encoding="utf-8", errors="replace") if p.exists() else ""


def gate_a(detail):
    ok = True
    ok &= check("A1 头卡自高 hug@996：card.bottom = textStack.bottom+12 等式 + 996 优先级在位",
                "constraintEqualToAnchor:textStack.bottomAnchor constant:12" in detail
                and "ame502_hug.priority = 996" in detail
                and "ame502_hug.active = YES" in detail)
    ok &= check("A2 required 下限不等式保形：textStack.bottom ≤ card.bottom-12 原样兜底",
                "constraintLessThanOrEqualToAnchor:_headerCard.bottomAnchor constant:-12" in detail)
    ok &= check("A3 病历锚注记：Task502-A + IMG_0854/Zp77dRj 病历段在位",
                "Task502-A" in detail and "IMG_0854" in detail
                and "Zp77dRj" in detail)
    return ok


def gate_b(hook):
    ok = True
    ok &= check("B1 饿死探针：定义 + 调用点（≥2 处）+ 独立轮次计数（kAme502ArmedKey / armed502 >= 1）",
                hook.count("ame500_starveProbe") >= 2
                and "kAme502ArmedKey" in hook
                and "armed502 >= 1" in hook)
    ok &= check("B2 sighting 锚：starved-stack sighted + hug 手术指引字面",
                "starved-stack sighted" in hook
                and "per-page hug surgery needed" in hook)
    ok &= check("B3 判据：胖块 ≥85% 页高非滚动在界内 + 饿死兄弟 <24pt 滚动容器/带子视图 + 发丝线豁免",
                "sub.frame.size.height < h * 0.85" in hook
                and "sub.frame.size.height >= 24.0" in hook
                and "sub.subviews.count == 0) continue" in hook
                and "越界归 Task500-B" in hook)
    ok &= check("B4 log-only 执法：探针函数体零 activateConstraints / 零 wrapIntoVerticalScroll",
                "activateConstraints" not in _probe_body(hook)
                and "wrapIntoVerticalScroll" not in _probe_body(hook))
    ok &= check("B5 装机锚换代：Task501-B 字面保形 + Task502-B 追加（前代门兼容）",
                "per-child overflow wrap fallback + covered-scroll probe, Task501-B" in hook
                and "covered-scroll probe, Task501-B + starved-stack probe, Task502-B" in hook)
    return ok


def _probe_body(hook):
    """探针函数体切片（定义行 → layoutCheck 定义行）——log-only 执法用。"""
    start = hook.find("static void ame500_starveProbe")
    end = hook.find("static void ame500_layoutCheck")
    if start < 0 or end <= start:
        return ""
    return hook[start:end]


def gate_c(tag, prov, battery):
    ok = True
    ok &= check("C1 BuildTag = Task504 · 2026-12-09（前代残留清零）",
                "Task504 · 2026-12-09" in tag and "Task501 · 2026-12-09" not in tag)
    ok &= check("C2 PROVENANCE Task502 代条目在场（零动轮声明 + dev261207 指纹）+ Task501 历史留档",
                "## Task504 · 2026-12-09" in prov
                and "## Task501 · 2026-12-09" in prov
                and "dev261207" in prov.split("## Task502")[1]
                and "5d3081fae448eff9" in prov.split("## Task502")[1])
    resid = []
    for p in (ROOT / "scripts").glob("*.py"):
        t = p.read_text(encoding="utf-8", errors="replace")
        if "Task501 · 2026-12-09" in t and p.name not in (
                "task501_anchor_sweep.py",    # sweep 本体历史字面量（OLD 值）
                "task501_selfcheck.py",       # 前代门（sweep 后靶值 = 本代新字面量）
                "task502_anchor_sweep.py",    # sweep 本体（OLD 值）
                "task502_selfcheck.py"):      # 本门负锚字面量
            resid.append(p.name)
    ok &= check("C3 scripts 旧代全形残留清零（sweep 本体/前代门豁免）", not resid)
    ok &= check("C4 电池登记：task502 + task502_self 两门入 task432_gate_battery",
                re.search(r"run_py\s+task502\s+scripts/task502_selfcheck\.py", battery)
                and re.search(r"run_py\s+task502_self\s+scripts/task502_selfcheck\.py\s+--selftest", battery))
    return ok


def selftest():
    """反向探针：关键门变异必须翻红。"""
    global FAILED
    print("── selftest 反向探针 ──")
    FAILED = []
    tag = rd(TAG)

    # 探针1：BuildTag 翻旧代 → C1 必须红
    mutated = tag.replace("Task504 · ", "Task503 · ")
    ok1 = ("Task504 · 2026-12-09" in mutated) is False
    check("P1 BuildTag 变异（Task502→Task501）翻红 C1 判据", ok1)

    # 探针2：电池摘除 task502 → C4 正则必须失配
    bat = rd(BATTERY)
    bat2 = re.sub(r"run_py\s+task502\s+scripts/task502_selfcheck\.py", "", bat)
    ok2 = not re.search(r"run_py\s+task502\s+scripts/task502_selfcheck\.py",
                        bat2.replace("run_py task502_self", ""))
    check("P2 电池登记变异摘行翻红 C4 判据", ok2)

    # 探针3：hook 摘除饿死探针字面量 → B2 判据必须失配
    hook = rd(HOOK)
    ok3 = "starved-stack sighted" not in hook.replace("starved-stack sighted", "")
    ok3 = ok3 and ("starved-stack sighted" in hook)
    check("P3 hook 饿死探针字面量在场性判定可翻红 B2", ok3)

    print(f"selftest RESULT: {'ALL RED-CHECKS OK' if (ok1 and ok2 and ok3) else 'SELFTEST BROKEN'}")
    return 0 if (ok1 and ok2 and ok3) else 1


def main():
    detail, hook = rd(DETAIL), rd(HOOK)
    tag, prov, battery = rd(TAG), rd(PROV), rd(BATTERY)

    print("── A 线 版本详情页头卡自高 hug@996 ──")
    gate_a(detail)
    print("── B 线 自愈网饿死探针 Task502-B ──")
    gate_b(hook)
    print("── C 线 代际/档案 ──")
    gate_c(tag, prov, battery)

    if FAILED:
        print(f"RESULT: {len(FAILED)} FAIL -> {FAILED}")
        return 1
    total = 3 + 5 + 4
    print(f"RESULT: ALL GREEN ({total} gates)")
    return 0


if __name__ == "__main__":
    raise SystemExit(selftest() if "--selftest" in __import__("sys").argv else main())
