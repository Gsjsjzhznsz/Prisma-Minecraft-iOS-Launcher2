#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task504 自检 —— T1: 网站正式版文案（公测徽章退役） / T2: 双仓 README
（二代 1.0 发布段 + 指向修正；一代横幅在一代仓执法不入本电池） /
T3: 遥测后端接通（Worker 源码存档 + 密钥零入仓 + 端点字面量） /
T4: 代际门。

病历（用户指令原文）：「为什么网站还是显示公测，好有这个匿名收集系统的后台
怎么进去。还有更新一下2个仓库的readme，特别是1代要说明不维护了，去二代」。

执法核心：① 网站零「公测」残留（badge 🚀 正式版 + JS 无 Beta 后缀 + 兜底
v1.0.0）；② 二代 README shields/releases 锚全 Launcher2 + v1.0 发布段；③
worker.js 源码随仓存档且密钥零入仓（ift_f77e 仅 AmeTelemetry.m 唯一）；④
BuildTag 翻代 Task505 · 2026-12-09。
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FAILED = []

ASTRO = ROOT / "website/src/pages/index.astro"
README = ROOT / "README.md"
README_EN = ROOT / "README_EN.md"
TEL = ROOT / "Natives/AmeTelemetry.m"
WORKER = ROOT / "scripts/telemetry_worker/worker.js"
TAG = ROOT / "Natives/BuildTag.h"


def check(name, cond):
    ok = bool(cond)
    print(("  [PASS] " if ok else "  [FAIL] ") + name)
    if not ok:
        FAILED.append(name)
    return ok


def rd(p):
    return p.read_text(encoding="utf-8", errors="replace") if p.exists() else ""


def gate_t1(astro):
    ok = True
    ok &= check("T1-1 hero 徽章正式版化：🚀 正式版 + 1.0 正式发布在位",
                "🚀 正式版" in astro and "1.0 正式发布" in astro)
    ok &= check("T1-2 全站零公测残留（index.astro）", "公测" not in astro)
    ok &= check("T1-3 JS hero 版本零 Beta 后缀（t + ' Beta' 退役）",
                "+ ' Beta'" not in astro)
    ok &= check("T1-4 兜底标签 v1.0.0 双位（FALLBACK_TAG + BUILD_TAG）",
                astro.count("'v1.0.0'") >= 2)
    return ok


def gate_t2(md, mden):
    ok = True
    ok &= check("T2-1 二代 README v1.0 发布段（标题 + v1.0.0 锚）",
                "v1.0 正式版已发布" in md and "releases/tag/v1.0.0" in md)
    ok &= check("T2-2 二代 README EN 同款（Official Release 段）",
                "v1.0 Official Release" in mden)
    ok &= check("T2-3 shields 徽章锚全 Launcher2（零一代残链）",
                all("Prisma-Minecraft-iOS-Launcher2" in u
                    for u in _shields_urls(md) + _shields_urls(mden)))
    ok &= check("T2-4 Fork 谱系：一代已停止维护 + 二代本仓库双行在位",
                "已停止维护" in md and "Prisma-Minecraft-iOS-Launcher2      (本仓库" in md
                and "no longer maintained" in mden)
    ok &= check("T2-5 Releases/Actions 安装链全 Launcher2",
                md.count("Launcher2/releases") >= 2
                and "Launcher2/actions" in md
                and mden.count("Launcher2/releases") >= 2
                and "Launcher2/actions" in mden)
    return ok


def _shields_urls(md):
    import re
    return re.findall(r'https://(?:img\.shields\.io|github\.com/[^/\s"]+/actions)[^\s")\]]*',
                      md)


def gate_t3(tel, wj):
    ok = True
    ok &= check("T3-1 客户端端点字面量 = feedback.mysv.dpdns.org/ingest",
                "https://feedback.mysv.dpdns.org/ingest" in tel
                and "indiefeedback.com" not in tel)
    ok &= check("T3-2 Worker 源码随仓存档（ingest 校验 + D1 入库 + admin 后台）",
                bool(wj) and "X-IndieFeedback-Token" in wj
                and "INSERT INTO events" in wj and "/admin" in wj)
    ok &= check("T3-3 密钥零入仓：ift_f77e 令牌前缀段不出现在 worker.js",
                bool(wj) and "ift_f77e" not in wj)
    return ok


def gate_t4(tag):
    ok = True
    ok &= check("T4-1 BuildTag 翻代 Task505 · 2026-12-09",
                "Task505 · 2026-12-09" in tag)
    ok &= check("T4-2 前代负锚清零（BuildTag.h 无 Task503 残留）",
                "Task503 · 2026-12-09" not in tag)
    return ok


def main():
    print("── Gate T1：网站正式版文案 ──")
    gate_t1(rd(ASTRO))
    print("── Gate T2：双仓 README ──")
    gate_t2(rd(README), rd(README_EN))
    print("── Gate T3：遥测后端接通 ──")
    gate_t3(rd(TEL), rd(WORKER))
    print("── Gate T4：代际 ──")
    gate_t4(rd(TAG))

    if FAILED:
        print(f"\ntask504_selfcheck RED —— {len(FAILED)} 门失败: {FAILED}")
        return 1
    print("\ntask504_selfcheck ALL GREEN")
    return 0


# ── selftest 反向探针（mutation 驱动，全必红 ✓）──
def selftest():
    print("── task504 selftest（三探针全必红）──")
    mutations = [
        ("S1 端点变异回占位旧值 → T3-1 必红",
         lambda: rd(TEL).replace("https://feedback.mysv.dpdns.org/ingest",
                                 "https://indiefeedback.com/api/v1/ingest")),
        ("S2 hero 徽章公测回潮 → T1-2 必红",
         lambda: rd(ASTRO).replace("1.0 正式发布", "二代公测进行中")),
        ("S3 翻代变异（Task504 → Task503）→ T4 必红",
         lambda: rd(TAG).replace("Task505 · 2026-12-09", "Task503 · 2026-12-09")),
    ]
    for name, mut in mutations:
        try:
            mutated = mut()
            if name.startswith("S1"):
                ok = not _t3_single(mutated, rd(WORKER))
            elif name.startswith("S2"):
                ok = not _t1_single(mutated)
            else:
                ok = not _t4_single(mutated)
            print(("  [PASS] " if ok else "  [FAIL] ") + name)
            if not ok:
                FAILED.append(name)
        except Exception as e:
            print(f"  [FAIL] {name} (exception {e})")
            FAILED.append(name)
    if FAILED:
        print(f"\nselftest RED: {FAILED}")
        return 1
    print("\ntask504 selftest ALL RED-EXPECTED (3 探针)")
    return 0


def _t1_single(astro):
    failed_before = list(FAILED)
    FAILED.clear()
    gate_t1(astro)
    mutated_fails = list(FAILED)
    FAILED.clear()
    FAILED.extend(failed_before)
    return len(mutated_fails) == 0


def _t3_single(tel, wj):
    failed_before = list(FAILED)
    FAILED.clear()
    gate_t3(tel, wj)
    mutated_fails = list(FAILED)
    FAILED.clear()
    FAILED.extend(failed_before)
    return len(mutated_fails) == 0


def _t4_single(tag):
    failed_before = list(FAILED)
    FAILED.clear()
    gate_t4(tag)
    mutated_fails = list(FAILED)
    FAILED.clear()
    FAILED.extend(failed_before)
    return len(mutated_fails) == 0


if __name__ == "__main__":
    import sys
    if "--selftest" in sys.argv:
        raise SystemExit(selftest())
    raise SystemExit(main())
