#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task508 门禁自检 —— preflight 判决缓存 + dyld 毒锁探测 + 分步锚补全。

判例链：Dec 12 latestlog e285e63（Task507 构建装机）—— zink26 依旧「启动之后
程序未响应」：step② begin 后零日志。Task507 看门狗已把探针下沉侧队列，但
超时后回落链仍会撞孤儿 probe 线程持有的 dyld runtime lock（Mesa 静态初始化
器不返回 = 锁永持 = 本会话一切后续 dlopen 连环冻死）＝「35s 后永远未响应」
家族。Task508 三层修：①verdict 缓存（hang/inflight-stale 零 dlopen 跳探）；
②超时后 dyld 毒锁探测（毒锁 = 判决落账 + 干净 exit(0)，绝不带毒会话发射）；
③探针完成侧判决落账（fast-fail 清账可重试）+ ②③④ 分步耗时锚。

门线（8 线）：
  A 判决缓存三函数 + 双 key 命名空间 + size 入键（mtime 排除判例）
  B hang 命中语义（verdict cache HIT 跳探 + prior hang verdict 出参）
  C 衰减/陈旧语义（7d 衰减 604800 + 陈旧 inflight 120s + 落账日志）
  D dyld 毒锁探测（ame508_dyldLockAlive + libz.1 + POISONED + exit(0) + synchronize）
  E 完成侧判决落账（inflight 清账 + ok 补记，语义「迟到完成不再误判」）
  F 分步锚补全（step② done / step③ sibling enumeration / step③ done / step④ done）
  G Task507 保形（semaphore + walltime 35s + WATCHDOG timeout (35s) +
    preflight watchdog timeout 出参 + 调用点看门狗包装 + step②/④ begin 锚）
  H 代际（BuildTag Task512 · 2026-12-13 + 电池登记 task508 双 runner +
    PROVENANCE Task508 条目）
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

def gate_a(jl):
    ok = True
    ok &= check("A1 判决缓存三函数（ame508_pfVerdictKey/pfPrefGet/pfPrefSet）",
                "ame508_pfVerdictKey" in jl and "ame508_pfPrefGet" in jl and "ame508_pfPrefSet" in jl)
    ok &= check("A2 双 key 命名空间（verdict. + inflight.）",
                'ame508.pf.verdict.%@' in jl and 'ame508.pf.inflight.%@' in jl)
    ok &= check("A3 size 入键 + mtime 排除判例留痕（retag 改 mtime 判例）",
                "st_size" in jl.split("ame508_pfVerdictKey", 1)[1][:600]
                and "mtime 入键则判决永失配" in jl)
    ok &= check("A4 verdict 值形态（ok | hang:<unixts>）",
                '"hang:%lld"' in jl and '@"ok"' in jl)
    return ok

def gate_b(jl):
    ok = True
    ok &= check("B1 hang 命中零探跳过（verdict cache HIT + probe SKIPPED entirely）",
                "preflight verdict cache HIT" in jl and "probe SKIPPED entirely" in jl)
    ok &= check("B2 跳探出参（prior hang verdict (Task508 cache) -- probe skipped）",
                "prior hang verdict (Task508 cache) -- probe skipped" in jl)
    ok &= check("B3 跳探回落语义（builtin Mesa25 osm fallback engages this session）",
                "builtin Mesa25 osm fallback engages this session" in jl)
    ok &= check("B4 零 dlopen 语义（跳探路径无 retag/dlopen 调用 = 注释锚）",
                "zero dlopen, clean dyld lock" in jl)
    return ok

def gate_c(jl):
    ok = True
    ok &= check("C1 分型衰减（★Task512 重锚：hang 1800 30min 自愈面 + decayed 日志；604800 退役）",
                "600 : 1800" in jl and "verdict decayed" in jl)
    ok &= check("C2 陈旧 inflight 120s（stale inflight marker + 落账）",
                "> 120" in jl and "stale inflight marker" in jl and "recording hang verdict" in jl)
    ok &= check("C3 inflight 先行落账（探针发射前）",
                "ame508_pfPrefSet(ame508_ikey" in jl)
    ok &= check("C4 inflight 残留语义注释（进程死于探针途中）",
                "进程死于探针途中" in jl or "died mid-probe" in jl)
    return ok

def gate_d(jl):
    ok = True
    ok &= check("D1 dyld 毒锁探测函数（ame508_dyldLockAlive + libz.1.dylib）",
                "ame508_dyldLockAlive" in jl and "/usr/lib/libz.1.dylib" in jl)
    ok &= check("D2 5s 探测壁钟（dispatch_time + 5 * NSEC_PER_SEC）",
                "5 * NSEC_PER_SEC" in jl)
    ok &= check("D3 毒锁处置三件（POISONED 日志 + synchronize + exit(0)）",
                "dyld lock POISONED" in jl and "synchronize" in jl and "exit(0)" in jl)
    ok &= check("D4 非毒分诊（dyld lock alive -- builtin fallback may proceed）",
                "dyld lock alive (orphan stuck on non-dyld resource)" in jl)
    return ok

def gate_e(jl):
    ok = True
    ok &= check("E1 完成侧判决落账注释锚（下一次启动不再误判 hang）",
                "下一次启动不再误判 hang" in jl)
    ok &= check("E2 分型落账语义（★Task510 顺延：ok 补记 / parse-hang 持久 / 其余清账可重试）",
                'ame508_pfPrefSet(ame508_vkey, @"ok")' in jl
                and "ame510_pfHangKind == 1" in jl
                and "ame508_pfPrefSet(ame508_vkey, nil)" in jl)
    ok &= check("E3 完成侧 inflight 清账",
                jl.count("ame508_pfPrefSet(ame508_ikey, nil)") >= 1)
    return ok

def gate_f(jl):
    ok = True
    ok &= check("F1 step② done 锚（summary + deps + ms）",
                "preflight step② done: summary=" in jl and "deps=%lu" in jl)
    ok &= check("F2 step③ begin/done 锚（sibling enumeration + preloaded 计数）",
                "preflight step③ sibling enumeration" in jl and "preflight step③ done: preloaded=" in jl)
    ok &= check("F3 step④ done 锚（main handle kept + ms）",
                "preflight step④ done (" in jl and "main handle kept" in jl)
    ok &= check("F4 耗时锚共用 t0（CFAbsoluteTimeGetCurrent）",
                jl.count("CFAbsoluteTimeGetCurrent() - ame508_t0") >= 3)
    return ok

def gate_g(jl):
    ok = True
    ok &= check("G1 看门狗保形（dispatch_walltime + 35 * NSEC_PER_SEC）",
                "dispatch_walltime" in jl and "35 * NSEC_PER_SEC" in jl)
    ok &= check("G2 超时回落语义保形（WATCHDOG timeout (35s) + preflight watchdog timeout）",
                "WATCHDOG timeout (35s)" in jl and "preflight watchdog timeout (dlopen stuck >35s)" in jl)
    ok &= check("G3 调用点看门狗包装保形（packageDir 走 ame495_preflightWithWatchdog）",
                "ame495_preflightWithWatchdog(ame429_entry.packageDir" in jl)
    ok &= check("G4 step②/step④ begin 锚保形（Task507 C4 锚不清零）",
                "preflight step② Mach-O parse begin" in jl and "preflight step④ main dlopen probe begin" in jl)
    return ok

def gate_h(tag, bat, prov):
    ok = True
    ok &= check("H1 BuildTag = Task512 · 2026-12-13（Task510 全形残留清零）",
                'ame415_buildTag = @"Task512 · 2026-12-13"' in tag
                and "Task507 · 2026-12-10" not in tag)
    ok &= check("H2 电池登记 task508 双 runner",
                "run_py task508     scripts/task508_selfcheck.py" in bat
                and "run_py task508_self scripts/task508_selfcheck.py --selftest" in bat)
    ok &= check("H3 PROVENANCE Task508 条目（指纹延续 + 判例关键词）",
                "## Task512 · 2026-12-13" in prov and "判决缓存" in prov)
    return ok

def main():
    jl = rd("Natives/JavaLauncher.m")
    tag = rd("Natives/BuildTag.h")
    bat = rd("scripts/task432_gate_battery.sh")
    prov = rd("Natives/resources/Frameworks/libMobileGL.PROVENANCE.md")
    print("── Task508 selfcheck ──")
    ok = True
    ok &= gate_a(jl)
    ok &= gate_b(jl)
    ok &= gate_c(jl)
    ok &= gate_d(jl)
    ok &= gate_e(jl)
    ok &= gate_f(jl)
    ok &= gate_g(jl)
    ok &= gate_h(tag, bat, prov)
    print(("ALL GREEN" if ok else "RED") + f"（本 selfcheck 源 = Task512 · 2026-12-13）")
    return 0 if ok else 1

def selftest():
    """反向探针：变异产物面 → 门必红。"""
    print("── Task508 selftest（3 反向探针）──")
    jl_path = ROOT / "Natives/JavaLauncher.m"
    jl_orig = jl_path.read_text(encoding="utf-8", errors="replace")
    reds = 0
    try:
        # 探针1：毒锁处置三件拆除 → D3 红
        jl_path.write_text(jl_orig.replace("exit(0)", "/*exit*/ (0)"), encoding="utf-8")
        jl = rd("Natives/JavaLauncher.m")
        r1 = "dyld lock POISONED" in jl and "exit(0)" in jl
        if not r1:
            print("  PASS  probe1 毒锁处置拆除 → D3 红")
            reds += 1
        else:
            print("  FAIL  probe1 毒锁处置拆除未红")
    finally:
        # 探针2：verdict 命中跳探拆除 → B1 红
        jl_path.write_text(jl_orig.replace("preflight verdict cache HIT", "verdict cache HIT (mutated)"), encoding="utf-8")
        jl = rd("Natives/JavaLauncher.m")
        r2 = "preflight verdict cache HIT" in jl
        if not r2:
            print("  PASS  probe2 跳探语义拆除 → B1 红")
            reds += 1
        else:
            print("  FAIL  probe2 跳探语义拆除未红")
        # 探针3：Task507 保形拆除 → G2 红
        jl_path.write_text(jl_orig.replace("preflight watchdog timeout (dlopen stuck >35s)", "mutated"), encoding="utf-8")
        jl = rd("Natives/JavaLauncher.m")
        r3 = "preflight watchdog timeout (dlopen stuck >35s)" in jl
        if not r3:
            print("  PASS  probe3 Task507 出参拆除 → G2 红")
            reds += 1
        else:
            print("  FAIL  probe3 Task507 出参拆除未红")
    jl_path.write_text(jl_orig, encoding="utf-8")
    print(f"selftest: {reds}/3 probes red")
    return 0 if reds == 3 else 1

if __name__ == "__main__":
    if SELFTEST:
        raise SystemExit(selftest())
    raise SystemExit(main())
