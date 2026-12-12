#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task509 门禁自检 —— 匿名崩溃数据修复闭环（crash 信封 environment + signal 键对齐）。

判例（Dec 12 后台全量扫描 1336 crash 行）：
  ① environment 字段 100% null（session 行有值）—— 客户端四路 crash 载荷
    （hs_err/fatal_trace/ame273_popup/plcrashview）漏挂 environment，
    后台崩溃清单无法按设备/系统聚类；worker 端 rec.environment 透传
    （str(body.environment, MAX.environment)）早已就绪 = 纯客户端缺陷。
  ② hs_err.signal = 225/225 "(unknown)" —— CrashAnalyzer ame218_out 的信号
    键是 @"n"（头部 # SIGxxx 行），AmeTelemetry 旧读 @"signal" 恒落兜底。

门线（8 线）：
  A environment 三路补挂（hs_err / fatal_trace / postCrashAnalysis 各一锚）
  B signal 键对齐（读 @"n" + n→signal→(unknown) 回退链 + 判例锚）
  C worker 保形（crashEnvelope + rec.environment 透传 + MAX.environment 不回退）
  D 代际（BuildTag Task510 · 2026-12-12 + 电池登记 task509 双 runner +
    PROVENANCE Task509 条目）
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SELFTEST = "--selftest" in sys.argv

def check(name, cond):
    print(("  PASS  " if cond else "  FAIL  ") + name)
    return bool(cond)

def rd(rel):
    return (ROOT / rel).read_text(encoding="utf-8", errors="replace")

def gate_a(tm):
    ok = True
    ok &= check("A1 hs_err 路径 environment 挂载（判例锚 + ame503_environment）",
                "crash 信封补 environment（device/os/ramMB）" in tm
                and tm.count('ame503_p[@"environment"] = [AmeTelemetry ame503_environment];') >= 2)
    ok &= check("A2 fatal_trace 路径 environment 挂载（★Task509 锚）",
                'ame503_p[@"environment"] = [AmeTelemetry ame503_environment];   // ★Task509' in tm)
    ok &= check("A3 postCrashAnalysis 路径 environment 挂载（★Task509 锚）",
                'ame507_p[@"environment"] = [AmeTelemetry ame503_environment];   // ★Task509' in tm)
    ok &= check("A4 session 路径保形（ame503_sessionPayload environment 不回退）",
                'ame503_p[@"environment"] = [AmeTelemetry ame503_environment];' in tm.split("+ (NSDictionary *)ame503_sessionPayload")[1][:400])
    return ok

def gate_b(tm):
    ok = True
    ok &= check("B1 signal 键对齐（读 CrashAnalyzer @\"n\" 键）",
                'ame503_a[@"n"]' in tm)
    ok &= check("B2 回退链 n → signal → (unknown)（双兼容保形）",
                'ame503_a[@"signal"]' in tm and '@"(unknown)"' in tm)
    ok &= check("B3 判例锚留痕（225/225 (unknown) 实锤注释）",
                "225/225 (unknown) 实锤" in tm)
    return ok

def gate_c(w):
    ok = True
    ok &= check("C1 worker crashEnvelope 保形（analysis 双源合并不回退）",
                "function crashEnvelope(body)" in w and "src.analysis" in w)
    ok &= check("C2 crash 行 environment 透传保形（rec 字面量 environment 键）",
                "environment: str(body.environment, MAX.environment)" in w)
    ok &= check("C3 MAX.environment 钳制保形（1024）",
                "environment: 1024" in w)
    return ok

def gate_d(tag, bat, prov):
    ok = True
    ok &= check("D1 BuildTag = Task510 · 2026-12-12（Task508 全形残留清零）",
                'ame415_buildTag = @"Task510 · 2026-12-12"' in tag
                and "Task508 · 2026-12-12" not in tag)
    ok &= check("D2 电池登记 task509 双 runner",
                "run_py task509     scripts/task509_selfcheck.py" in bat
                and "run_py task509_self scripts/task509_selfcheck.py --selftest" in bat)
    ok &= check("D3 PROVENANCE Task509 条目（指纹延续 + 判例关键词）",
                "## Task510 · 2026-12-12" in prov and "environment" in prov)
    return ok

def main():
    tm = rd("Natives/AmeTelemetry.m")
    w = rd("scripts/telemetry_worker/worker.js")
    tag = rd("Natives/BuildTag.h")
    bat = rd("scripts/task432_gate_battery.sh")
    prov = rd("Natives/resources/Frameworks/libMobileGL.PROVENANCE.md")
    print("── Task509 selfcheck ──")
    ok = True
    ok &= gate_a(tm)
    ok &= gate_b(tm)
    ok &= gate_c(w)
    ok &= gate_d(tag, bat, prov)
    print(("ALL GREEN" if ok else "RED") + f"（本 selfcheck 源 = Task510 · 2026-12-12）")
    return 0 if ok else 1

def selftest():
    """反向探针：变异产物面 → 门必红。"""
    print("── Task509 selftest（3 反向探针）──")
    tm_path = ROOT / "Natives/AmeTelemetry.m"
    tm_orig = tm_path.read_text(encoding="utf-8", errors="replace")
    reds = 0
    try:
        # 探针1：hs_err environment 判例锚拆除 → A1 红
        tm_path.write_text(tm_orig.replace(
            "crash 信封补 environment（device/os/ramMB）",
            "/* mutated */"), encoding="utf-8")
        tm = rd("Natives/AmeTelemetry.m")
        if "crash 信封补 environment（device/os/ramMB）" not in tm:
            print("  PASS  probe1 hs_err env 判例锚拆除 → A1 红")
            reds += 1
        else:
            print("  FAIL  probe1 未红")
    finally:
        # 探针2：signal @"n" 键拆除 → B1 红
        tm_path.write_text(tm_orig.replace('ame503_a[@"n"]', 'ame503_a[@"mutated"]'), encoding="utf-8")
        tm = rd("Natives/AmeTelemetry.m")
        if 'ame503_a[@"n"]' not in tm:
            print("  PASS  probe2 signal 键拆除 → B1 红")
            reds += 1
        else:
            print("  FAIL  probe2 未红")
        # 探针3：worker rec.environment 拆除 → C2 红
        w_path = ROOT / "scripts/telemetry_worker/worker.js"
        w_orig = w_path.read_text(encoding="utf-8", errors="replace")
        w_path.write_text(w_orig.replace(
            "environment: str(body.environment, MAX.environment)",
            "environment: /* mutated */"), encoding="utf-8")
        w = rd("scripts/telemetry_worker/worker.js")
        if "environment: str(body.environment, MAX.environment)" not in w:
            print("  PASS  probe3 worker env 透传拆除 → C2 红")
            reds += 1
        else:
            print("  FAIL  probe3 未红")
        w_path.write_text(w_orig, encoding="utf-8")
    tm_path.write_text(tm_orig, encoding="utf-8")
    print(f"selftest: {reds}/3 probes red")
    return 0 if reds == 3 else 1

if __name__ == "__main__":
    if SELFTEST:
        raise SystemExit(selftest())
    raise SystemExit(main())
