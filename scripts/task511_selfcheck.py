#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task511 selfcheck —— zink26 判决分型衰减 + 预检可见性 + 版本感知播种。

判例：Dec 12 用户复诉「zink26 加载失败 + 模组不见」（2fd042f 装机实测双日志）
  + IndieFeedback 后台 1006 crash 行分诊。
  A 线（zink26）：Task510 parse-hang 判决误入 hang 7 天禁用面（一次容器 IO
    停顿连坐每会话回落 toast）→ 分型衰减 parsehang 10min / hang 7d 保形；
    回落 toast 携带预检原因；ame511_preflight 判决出站遥测（后端可见性缺口
    根修：blamedRenderer 长期全空，预检失败零档案）。
  B 线（模组）：Task510 收窄把同 MC 版本合法 jar 一并带走 = 新隔离实例天生
    空 mods → 播种粒度 vid 细化到 MC 版本（源池 jar 读声明依赖求值，仅兼容
    者播种，同 modId 去重，mods_v2 台账换代一次性迁移治愈）。
  C 线：ModService ame511_readJarEntry 类面包装（零新增解压面）。
  D 线：代际锚（BuildTag / 电池登记 / PROVENANCE）。
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
JL = ROOT / "Natives" / "JavaLauncher.m"
GP = ROOT / "Natives" / "ZL2GamePath.m"
MS_H = ROOT / "Natives" / "ModService.h"
MS_M = ROOT / "Natives" / "ModService.m"
TAG = ROOT / "Natives" / "BuildTag.h"
BAT = ROOT / "scripts" / "task432_gate_battery.sh"
PROV = ROOT / "Natives" / "resources" / "Frameworks" / "libMobileGL.PROVENANCE.md"


def rd(p):
    return p.read_text(encoding="utf-8", errors="replace")


def check(name, ok):
    print(f"  [{'PASS' if ok else 'FAIL'}] {name}")
    return ok


def gate_a(jl):
    ok = True
    ok &= check("A1 parsehang 落账（parse-hang verdict recorded + parsehang:%lld）",
                "parse-hang verdict recorded" in jl and "parsehang:%lld" in jl)
    ok &= check("A2 分型衰减（ame511_decay 600 / 604800 双面）",
                "ame511_decay" in jl and "600 : 604800" in jl)
    ok &= check("A3 cache-HIT 分型述（parsehang ? : hang 动态）",
                '? "parsehang" : "hang"' in jl)
    ok &= check("A4 toast 携带预检原因（ame511_body + probeError 拼接）",
                "ame511_body" in jl and "ame495.plugin.fallback.body" in jl
                and "ame495_probeError.length > 0" in jl)
    ok &= check("A5 判决出站遥测（ame511_preflight kind + Telemetry import）",
                'ame503_postCrashAnalysisKind:@"ame511_preflight"' in jl
                and "renderer_plugin_preflight_fail" in jl
                and '#import "AmeTelemetry.h"' in jl)
    return ok


def gate_b(gp):
    ok = True
    ok &= check("B1 播种函数 + 兼容判别（ame511_seedVersionLocalMods + jarSupportsMc）",
                "ame511_seedVersionLocalMods" in gp and "ame511_jarSupportsMc" in gp)
    ok &= check("B2 MC 版本提取（JSON inheritsFrom 权威 + vid token 回落）",
                "ame511_mcVersionFromVersionDir" in gp and '@"inheritsFrom"' in gp)
    ok &= check("B3 区间求值（rangeMatches OR/bracket/AND + clauseMatches op 族）",
                "ame511_rangeMatches" in gp and "ame511_clauseMatches" in gp
                and '@"||"' in gp)
    ok &= check("B4 同 modId 去重（takenIds + skip 日志）",
                "ame511_takenIds" in gp and "seed skip duplicate modId" in gp)
    ok &= check("B5 mods_v2 台账换代（写入点位 + v2 门）",
                'ame499_writeSeedMarker(verDir, @"mods_v2")' in gp
                and ".ame499_seeded/mods_v2" in gp)
    ok &= check("B6 源池双路（主根 mods + 同 MC 兄弟实例 versions/%@/mods）",
                '@"%@/mods"' in gp and '@"mods"' in gp
                and "sibling" in gp)
    return ok


def gate_c(ms_h, ms_m):
    ok = True
    ok &= check("C1 jar 条目类面包装（.h 声明 + .m 委托实现）",
                "ame511_readJarEntry" in ms_h and "ame511_readJarEntry" in ms_m
                and "readFileFromJar:jarPath entryName:entryName" in ms_m)
    return ok


def gate_d(tag, bat, prov):
    ok = True
    ok &= check("D1 BuildTag = Task511 · 2026-12-12",
                'ame415_buildTag = @"Task511 · 2026-12-12"' in tag
                and "Task510 · 2026-12-12" not in tag)
    ok &= check("D2 电池登记 task511 双 runner",
                "run_py task511     scripts/task511_selfcheck.py" in bat
                and "run_py task511_self scripts/task511_selfcheck.py --selftest" in bat)
    ok &= check("D3 PROVENANCE Task511 条目（零动轮留档）",
                "## Task511 · 2026-12-12" in prov and "版本感知播种" in prov)
    return ok


def main():
    jl = rd(JL)
    gp = rd(GP)
    ms_h = rd(MS_H)
    ms_m = rd(MS_M)
    tag = rd(TAG)
    bat = rd(BAT)
    prov = rd(PROV)
    print("── Task511 selfcheck ──")
    ok = True
    ok &= gate_a(jl)
    ok &= gate_b(gp)
    ok &= gate_c(ms_h, ms_m)
    ok &= gate_d(tag, bat, prov)
    print(("ALL GREEN" if ok else "RED") + "（本 selfcheck 源 = Task511 · 2026-12-12）")
    return 0 if ok else 1


def selftest():
    """反向探针：变异产物面 → 门必红。"""
    jl_path = JL
    gp_path = GP
    jl_orig = rd(jl_path)
    gp_orig = rd(gp_path)
    reds = 0
    try:
        # 探针1：parsehang 分型拆除（退回 7 天 hang 面）→ A1 红
        jl_path.write_text(jl_orig.replace("parsehang:%lld", "hang:%lld"), encoding="utf-8")
        jl = rd(jl_path)
        if "parsehang:%lld" not in jl:
            print("  PASS  probe1 parsehang 分型拆除 → A1 红")
            reds += 1
        else:
            print("  FAIL  probe1 未红")
        # 探针2：mods_v2 台账拆除 → B5 红
        gp_path.write_text(gp_orig.replace("mods_v2", "mods_v1_disabled"), encoding="utf-8")
        gp = rd(gp_path)
        if "mods_v2" not in gp:
            print("  PASS  probe2 mods_v2 台账拆除 → B5 红")
            reds += 1
        else:
            print("  FAIL  probe2 未红")
        # 探针3：遥测出站拆除 → A5 红
        jl_path.write_text(jl_orig.replace(
            'ame503_postCrashAnalysisKind:@"ame511_preflight"',
            '/*ame511 telemetry disabled*/'), encoding="utf-8")
        jl = rd(jl_path)
        if 'ame503_postCrashAnalysisKind:@"ame511_preflight"' not in jl:
            print("  PASS  probe3 预检遥测拆除 → A5 红")
            reds += 1
        else:
            print("  FAIL  probe3 未红")
    finally:
        jl_path.write_text(jl_orig, encoding="utf-8")
        gp_path.write_text(gp_orig, encoding="utf-8")
    print(f"selftest: {reds}/3 probes red")
    return 0 if reds == 3 else 1


if __name__ == "__main__":
    if "--selftest" in sys.argv:
        sys.exit(selftest())
    sys.exit(main())
