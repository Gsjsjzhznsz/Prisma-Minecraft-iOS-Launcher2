#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task505 自检 —— 匿名遥测平台 v3（模块化多项目）仓库存档门。

病历（用户指令原文）：「再升级一下匿名收集网站，模块化设计，也要更多功能，
方便我后面接入其他项目」。

执法核心：① worker.js v3 单文件模块 Worker 随仓存档（M0-M10 模块段标记 +
路由总表 + /api/v1 + projects/ingest_tokens 注册表 + 登录会话 + 清理工具 +
接入文档）；② 密钥零入仓（legacy ift_ 令牌 / cfat_ Cloudflare 令牌 / 后台密码
三面全零字面量）；③ 多项目内核（注册表建表 + events 加列 + 令牌→项目解析 +
回填 prisma2 + 默认项目删除保护）；④ 电池接线 task505 双门在位。

活体链（部署/迁移/E2E 为本地脚本，不入电池）：task505_worker_harness.mjs
（node:sqlite 模拟 D1，55 断言双场景）+ task505_e2e_test.py（活体 34 门），
二者含凭据字面量仅存本地 scripts/，绝不入仓。
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FAILED = []

#  legacy 令牌 8 字符前缀段（分段装配：task503 A2 全仓唯一性门锚 —— 本文件零字面量）
TOK8 = "ift_" "f77e"

WORKER = ROOT / "scripts/telemetry_worker/worker.js"
BATTERY = ROOT / "scripts/task432_gate_battery.sh"


def check(name, cond):
    ok = bool(cond)
    print(("  [PASS] " if ok else "  [FAIL] ") + name)
    if not ok:
        FAILED.append(name)
    return ok


def rd(p):
    return p.read_text(encoding="utf-8", errors="replace") if p.exists() else ""


def gate_t1(wj):
    ok = True
    ok &= check("T1-1 worker.js v3 存档在位（模块段 M0-M10 全标记）",
                all(f"M{i}" in wj for i in range(11)) and "Task505" in wj)
    ok &= check("T1-2 路由总表（ingest/health/admin/api v1）",
                "/api/v1/summary" in wj and "/admin/login" in wj and "/ingest" in wj and "/health" in wj)
    ok &= check("T1-3 分析台六视图（总览/事件流/崩溃/设备/项目/接入文档）",
                "tabOverview" in wj and "tabEvents" in wj and "tabCrashes" in wj
                and "tabDevices" in wj and "tabProjects" in wj and "tabDocs" in wj)
    ok &= check("T1-4 密钥零入仓三面（legacy 令牌 / Cloudflare 令牌 / 后台密码值零字面量）",
                TOK8 not in wj and "cfat_" not in wj and "AyGZEr15" not in wj
                and "272001" not in wj)
    return ok


def gate_t2(wj):
    ok = True
    ok &= check("T2-1 多项目注册表（projects + ingest_tokens 建表）",
                "CREATE TABLE IF NOT EXISTS projects" in wj
                and "CREATE TABLE IF NOT EXISTS ingest_tokens" in wj)
    ok &= check("T2-2 events v3 加列迁移（project/app/build_tag + 幂等 ALTER）",
                "ALTER TABLE events ADD COLUMN project" in wj
                and "ALTER TABLE events ADD COLUMN app" in wj
                and "ALTER TABLE events ADD COLUMN build_tag" in wj)
    ok &= check("T2-3 令牌→项目解析（legacy env 令牌 = prisma2；表令牌按项目归属）",
                "resolveProject" in wj and "DEFAULT_PROJECT" in wj and "UPDATE events SET project" in wj)
    ok &= check("T2-4 默认项目删除保护（prisma2 不可删）",
                "DEFAULT_PROJECT + \" 不可删除\"" in wj or "不可删除" in wj)
    ok &= check("T2-5 鉴权三通道（?key= / Bearer / 登录 Cookie 会话）",
                "authCtx" in wj and "ame_admin" in wj and "Bearer" in wj)
    return ok


def gate_t3(wj):
    ok = True
    ok &= check("T3-1 管理面 POST（创建项目/签发/吊销令牌/删除项目/清理）",
                "/admin/project/create" in wj and "/admin/project/token/new" in wj
                and "/admin/project/token/revoke" in wj and "/admin/project/delete" in wj
                and "/admin/purge" in wj)
    ok &= check("T3-2 JSON API v1 四端点（summary/events/devices/projects）",
                all(f"api{f}" in wj for f in ("Summary", "Events", "Devices", "Projects")))
    ok &= check("T3-3 接入文档（契约表 + 五语言片段 + 匿名红线）",
                "上报契约" in wj and "匿名红线" in wj and "Bearer <项目令牌>" in wj)
    ok &= check("T3-4 崩溃信封合并（crash 对象 + 顶层同名字段收敛）",
                "crashEnvelope" in wj and "blamedRenderer" in wj and "problematicFrame" in wj)
    ok &= check("T3-5 清理工具（selftest 前缀清除 + 按期清理 + 清空项目事件）",
                "selftest%" in wj and "DELETE FROM events WHERE received_at < " in wj
                and "DELETE FROM events WHERE project = " in wj)
    return ok


def gate_t4(bat):
    ok = True
    ok &= check("T4-1 电池接线 task505 双门在位",
                "run_py task505     scripts/task505_selfcheck.py" in bat
                and "run_py task505_self scripts/task505_selfcheck.py --selftest" in bat)
    return ok


def main():
    print("── Gate T1：worker v3 存档与密钥零入仓 ──")
    gate_t1(rd(WORKER))
    print("── Gate T2：多项目内核 ──")
    gate_t2(rd(WORKER))
    print("── Gate T3：功能面 ──")
    gate_t3(rd(WORKER))
    print("── Gate T4：电池接线 ──")
    gate_t4(rd(BATTERY))

    if FAILED:
        print(f"\ntask505_selfcheck RED —— {len(FAILED)} 门失败: {FAILED}")
        return 1
    print("\ntask505_selfcheck ALL GREEN")
    return 0


# ── selftest 反向探针（mutation 驱动，全必红 ✓）──
def selftest():
    print("── task505 selftest（三探针全必红）──")
    wj = rd(WORKER)
    mutations = [
        ("S1 worker v3 模块段抹除 → T1-1 必红",
         lambda: wj.replace("M5 · pages", "M? · pages").replace("Task505", "Task50X"),
         lambda txt: _single(gate_t1, txt)),
        ("S2 注册表 SQL 抹除 → T2-1 必红",
         lambda: wj.replace("CREATE TABLE IF NOT EXISTS projects", "CREATE TABLE IF NOT EXISTS pr0jects"),
         lambda txt: _single(gate_t2, txt)),
        ("S3 密钥字面量注入 → T1-4 必红",
         lambda: wj + "\n// const probe = '" + TOK8 + "probe';",
         lambda txt: _single(gate_t1, txt)),
    ]
    for name, mut, gate in mutations:
        try:
            ok = not gate(mut())
            print(("  [PASS] " if ok else "  [FAIL] ") + name)
            if not ok:
                FAILED.append(name)
        except Exception as e:
            print(f"  [FAIL] {name} (exception {e})")
            FAILED.append(name)
    if FAILED:
        print(f"\nselftest RED: {FAILED}")
        return 1
    print("\ntask505 selftest ALL RED-EXPECTED (3 探针)")
    return 0


def _single(gate, txt):
    failed_before = list(FAILED)
    FAILED.clear()
    gate(txt)
    mutated_fails = list(FAILED)
    FAILED.clear()
    FAILED.extend(failed_before)
    return len(mutated_fails) == 0


if __name__ == "__main__":
    import sys
    if "--selftest" in sys.argv:
        raise SystemExit(selftest())
    raise SystemExit(main())
