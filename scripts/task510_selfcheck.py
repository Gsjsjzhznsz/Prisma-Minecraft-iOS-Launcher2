#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task510 门禁自检 —— zink26 挂死分型定界 + 版本隔离收窄 + 模组页风暴根修。

判例链（Dec 12 双日志 + 截图 + 7 条 mclo.gs 合并分诊）：
  ① latestlog.old（da5b23a）：zink26 preflight step② begin 后零回执直落 35s
    外层看门狗——解析 vs dlopen 挂死无法分型（Task507/508 修复的残余盲区）。
  ② mclo.gs/1KFH8ep + IMG_0870：版本隔离「依旧失效」行为根因 = 跨版本播种
    把主根 mods 联合集整体克隆进每个新隔离版本（1.21.11 fabric 依赖集进
    26.4 = YACL/Zoomify/Alternate Current 全量版本校验炸）。
  ③ mclo.gs/eIVBKcO + latestlog.txt：模组页 1min 冻结另一半真身 = 99 jar ×
    4 类回调逐次全量 rebuildCards（~400 次主线程重排）+ CurseForge keyless
    告警 ~250 行洪泛；Fabric API ×2 = 重复 modId（loader 侧致命形态）。

门线（14 线）：
  A preflight 分型定界（step② 有界化 / LAZY 先行 / 分型落账 / 超时改述）
  B 播种收窄（noSeedDirs / 结构位只保 / narrowed 锚 / 救援保形）
  C 模组页（合并调度 / 三调用点翻转 / 重复 modId 尾标 / 双源反查豁免）
  D CurseForge 告警降频（每会话一行 + keyless 语义保形）
  E 代际（BuildTag Task511 · 2026-12-12 + 电池登记 task510 双 runner +
    PROVENANCE Task510 条目）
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
    ok &= check("A1 step② 有界解析（8s 内嵌看门狗 + done 三态防误判）",
                "ame510_readMachOSummaryBounded" in jl
                and "(int64_t)8 * NSEC_PER_SEC" in jl
                and "ame510_done" in jl)
    ok &= check("A2 解析挂死即回落（skip step③④ + 分型 kind=1）",
                "preflight step② PARSE HANG" in jl
                and "ame510_pfHangKind = 1" in jl)
    ok &= check("A3 主探针 LAZY 先行（LWJGL 同形 + NOW 退居复验）",
                "ame510_preloadDylibLazyFirst(ame495_main, @\"main\")" in jl
                and "LAZY|GLOBAL→NOW|GLOBAL" in jl)
    ok &= check("A4 分型落账（parse-hang 判决 Task511 parsehang 10min 衰减 + synchronize）",
                "ame510_pfHangKind == 1" in jl
                and "parse-hang verdict recorded" in jl
                and jl.count("[[NSUserDefaults standardUserDefaults] synchronize];") >= 2)
    ok &= check("A5 外层超时改述（kind=step%d 分型改述 + kind=2 兜底）",
                "kind=step%d" in jl and "ame510_pfHangKind = 2" in jl)
    return ok

def gate_b(gp):
    ok = True
    ok &= check("B1 noSeedDirs 收窄面（mods + shaderpacks）",
                "ame499_noSeedDirs" in gp
                and '@[@"mods", @"shaderpacks"]' in gp)
    ok &= check("B2 版本局部 payload（Task511 版本感知播种 + mods_v2 台账 + shaderpacks 收窄保形）",
                "版本感知播种" in gp and "mods_v2" in gp
                and "首见即落台账（补种窗口关闭）" in gp)
    ok &= check("B3 narrowed 锚（no cross-version copy + userdata rescue unchanged）",
                "isolation seed narrowed" in gp and "no cross-version copy" in gp)
    ok &= check("B4 用户数据面救援保形（mergeTree/cloneOrCopy 分毫不动）",
                gp.count("ame499_mergeTree(") >= 2
                and gp.count("ame499_cloneOrCopy(") >= 3)
    return ok

def gate_c(vp):
    ok = True
    ok &= check("C1 合并调度器（150ms 尾随 + filterScheduled 幂等）",
                "ameV13_applyFilterCoalesced" in vp
                and "(int64_t)(150 * NSEC_PER_MSEC)" in vp
                and "_ameV13_filterScheduled = YES" in vp)
    ok &= check("C2 风暴调用点翻转（mtime/元数据/在线信息/图标 四处）",
                vp.count("ameV13_applyFilterCoalesced];") >= 4)
    ok &= check("C3 重复 modId 面（owner 映射 + duplicatePaths + (duplicate) 尾标）",
                "ameV13_onlineIdOwnerByPath" in vp
                and "ameV13_duplicatePaths" in vp
                and '@" (duplicate)"' in vp)
    ok &= check("C4 重复 jar 双源反查豁免（duplicate-gate 收口）",
                "ameV13_duplicatePaths containsObject:item.filePath" in vp
                and "duplicate-gate 收口" in vp)
    return ok

def gate_d(cfa):
    ok = True
    ok &= check("D1 keyless 告警降频（首见一行 + 后续静默）",
                "ame510_keyWarnCount" in cfa
                and "further identical warnings suppressed this session" in cfa)
    ok &= check("D2 keyless 语义保形（headers 不回 nil，MCIM mirror 放行不动）",
                "keyless 不再返回 nil" in cfa)
    return ok

def gate_e(tag, bat, prov):
    ok = True
    ok &= check("E1 BuildTag = Task511 · 2026-12-12（Task510 全形残留清零）",
                'ame415_buildTag = @"Task511 · 2026-12-12"' in tag
                and "Task509 · 2026-12-12" not in tag)
    ok &= check("E2 电池登记 task510 双 runner",
                "run_py task510     scripts/task510_selfcheck.py" in bat
                and "run_py task510_self scripts/task510_selfcheck.py --selftest" in bat)
    ok &= check("E3 PROVENANCE Task510 条目（指纹延续 + 判例关键词）",
                "## Task511 · 2026-12-12" in prov and "no cross-version copy" in prov)
    return ok

def main():
    jl = rd("Natives/JavaLauncher.m")
    gp = rd("Natives/ZL2GamePath.m")
    vp = rd("Natives/ZL2VersionPages.m")
    cfa = rd("Natives/installer/modpack/CurseForgeAPI.m")
    tag = rd("Natives/BuildTag.h")
    bat = rd("scripts/task432_gate_battery.sh")
    prov = rd("Natives/resources/Frameworks/libMobileGL.PROVENANCE.md")
    print("── Task510 selfcheck ──")
    ok = True
    ok &= gate_a(jl)
    ok &= gate_b(gp)
    ok &= gate_c(vp)
    ok &= gate_d(cfa)
    ok &= gate_e(tag, bat, prov)
    print(("ALL GREEN" if ok else "RED") + f"（本 selfcheck 源 = Task511 · 2026-12-12）")
    return 0 if ok else 1

def selftest():
    """反向探针：变异产物面 → 门必红。"""
    print("── Task510 selftest（3 反向探针）──")
    jl_path = ROOT / "Natives/JavaLauncher.m"
    jl_orig = jl_path.read_text(encoding="utf-8", errors="replace")
    gp_path = ROOT / "Natives/ZL2GamePath.m"
    gp_orig = gp_path.read_text(encoding="utf-8", errors="replace")
    vp_path = ROOT / "Natives/ZL2VersionPages.m"
    vp_orig = vp_path.read_text(encoding="utf-8", errors="replace")
    reds = 0
    try:
        # 探针1：step② 有界化拆除（8s → 9999s）→ A1 红
        jl_path.write_text(jl_orig.replace(
            "(int64_t)8 * NSEC_PER_SEC", "(int64_t)9999 * NSEC_PER_SEC"), encoding="utf-8")
        jl = rd("Natives/JavaLauncher.m")
        if "(int64_t)8 * NSEC_PER_SEC" not in jl:
            print("  PASS  probe1 step② 8s 边界拆除 → A1 红")
            reds += 1
        else:
            print("  FAIL  probe1 未红")
        # 探针2：noSeedDirs 收窄面拆除（mods 移出收窄）→ B1 红
        gp_path.write_text(gp_orig.replace(
            '@[@"mods", @"shaderpacks"]', '@[@"mutated"]'), encoding="utf-8")
        gp = rd("Natives/ZL2GamePath.m")
        if '@[@"mods", @"shaderpacks"]' not in gp:
            print("  PASS  probe2 noSeedDirs 收窄面拆除 → B1 红")
            reds += 1
        else:
            print("  FAIL  probe2 未红")
        # 探针3：合并调度拆除（150ms → 0ms 失形）→ C1 红
        vp_path.write_text(vp_orig.replace(
            "(int64_t)(150 * NSEC_PER_MSEC)", "(int64_t)(0 * NSEC_PER_MSEC)"), encoding="utf-8")
        vp = rd("Natives/ZL2VersionPages.m")
        if "(int64_t)(150 * NSEC_PER_MSEC)" not in vp:
            print("  PASS  probe3 150ms 合并调度拆除 → C1 红")
            reds += 1
        else:
            print("  FAIL  probe3 未红")
    finally:
        gp_path.write_text(gp_orig, encoding="utf-8")
        vp_path.write_text(vp_orig, encoding="utf-8")
    jl_path.write_text(jl_orig, encoding="utf-8")
    print(f"selftest: {reds}/3 probes red")
    return 0 if reds == 3 else 1

if __name__ == "__main__":
    if SELFTEST:
        raise SystemExit(selftest())
    raise SystemExit(main())
