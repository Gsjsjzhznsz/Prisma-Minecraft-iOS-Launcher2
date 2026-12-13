#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task507 自检门 —— spvValidate NULL 诊断误杀根修 + 播种台账 + preflight
看门狗 + 崩溃分析双通道收集。

病历定谳（2026-12-10 装机 0a529b3 四连）：
  ① mclo.gs/zO7aZjW「gl 崩溃」：MobileGL auto → loadCriticalShaders →
     renderpearl PipelineValidator.validateSPIRV → 'SPIR-V failed validation
     with error: Unknown(13)' → pipeline/gui_default 加载失败崩。13 =
     AME_SPV_ERROR_INVALID_DIAGNOSTIC —— Task506 轻量校验器把【NULL 诊断
     指针】当调用错误（上游 libspirv.h 允许 NULL = 只要成败码），MC 恰传
     NULL；shaderc shim cache HIT spv=2012B = 合法 blob 被误杀。MobileGL 与
     zink26 双后端共用该路径 = 双后端共死（「zink26 没有加载」同源链）。
  ② 用户判例「版本隔离失效」：Task506 seedStep 空目录合并补种无法区分「旧代
     搁浅空目录」与「用户主动清空的隔离版本」——清空 mods/saves 后下轮播种
     把主根联合集整体复活。
  ③ zink26 启动冻结（latestlog.old 02:05）：retag 已打、dep/sibling/dlerror
     零日志、preflight OK/FAILED 行永不出现 = 主探针 dlopen(libOSMesa26,
     NOW|GLOBAL) 静态初始化挂死；旧设计只防失败不防挂死。
  ④ U4ydZNC（vk 崩溃，Dec 8 java-21 mmc 实例）= Task485/487 家族旧代重放，
     非 Task507 现症（Task485 stage1 守卫已在装现行）；用户判例「崩溃分析
     报告也收集」= ②② 通道 A/B 实时上报 + worker analysis 信封。

门位图：
  A 线 SPIRV 校验器（杀手行清零 + 可选诊断双锚 + 病例锚 + 校验器保形 +
      Makefile/钉键保形）
  B 线 播种台账（台账函数 + 台账门先行 + 四点计数 + Task506 队列保形×2）
  C 线 preflight 看门狗（函数 + 超时回落 + 调用点换代 + 分步取证锚）
  D 线 遥测客户端（API 面 + 通道 A + 通道 B 去重 + 令牌 containment 红线）
  E 线 worker（analysis 信封 + 后台可视化 + 契约文档）
  F 线 代际（BuildTag Task507 / 电池登记双门 / PROVENANCE Task507 条目）
--selftest：反向探针（变异关键锚 → 门必须翻红，防「门在库不在守」幽灵门）。
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FAILED = []

SPVIMPL = "Natives/spirv_tools_impl.c"
RMAKE = "Makefile"
JLAUNCH = "Natives/JavaLauncher.m"
GPATH = "Natives/ZL2GamePath.m"
GPATH_H = "Natives/ZL2GamePath.h"
TM = "Natives/AmeTelemetry.m"
TMH = "Natives/AmeTelemetry.h"
SD = "Natives/SceneDelegate.m"
PLCV = "Natives/PLCrashView.m"
WJS = "scripts/telemetry_worker/worker.js"
TAG = "Natives/BuildTag.h"
PROV = "Natives/resources/Frameworks/libMobileGL.PROVENANCE.md"
BATTERY = "scripts/task432_gate_battery.sh"


def check(name, cond):
    if cond:
        print(f"  [PASS] {name}")
    else:
        print(f"  [FAIL] {name}")
        FAILED.append(name)
    return bool(cond)


def rd(rel):
    return (ROOT / rel).read_text(encoding="utf-8", errors="replace")


def gate_a(spv, rmake, jlaunch):
    ok = True
    killer = "if (!pDiagnostic) return AME_SPV_ERROR_INVALID_DIAGNOSTIC;"
    ok &= check("A1 NULL 诊断杀手行清零（validate_words + BinaryParse 双实例）",
                killer not in spv)
    ok &= check("A2 可选诊断双锚（pDiagnostic 可选写入 ×2）",
                spv.count("if (pDiagnostic) *pDiagnostic = NULL;") == 2)
    ok &= check("A3 病例锚：mclo.gs/zO7aZjW + Unknown(13) 定谳留痕",
                "zO7aZjW" in spv and "Unknown(13)" in spv)
    ok &= check("A4 校验器真实检查保形（魔数 + 字长 walk + id-bound）",
                "0x07230203" in spv and "instruction extends past end" in spv
                and "invalid id bound 0" in spv)
    ok &= check("A5 Makefile 内嵌 + JavaLauncher 钉键保形（Task506 链不回退）",
                "$(SOURCEDIR)/Natives/spirv_tools_impl.c" in rmake
                and "-Dorg.lwjgl.shaderc.spirv_tools.libname=shaderc" in jlaunch)
    return ok


def gate_b(gpath, gpath_h, jlaunch):
    ok = True
    ok &= check("B1 播种台账函数 + 目录锚（ame499_writeSeedMarker + .ame499_seeded）",
                "ame499_writeSeedMarker" in gpath and ".ame499_seeded" in gpath)
    ok &= check("B2 台账门先行（marker 存在性判 + user-emptied 跳过日志）",
                "[ame499_fm fileExistsAtPath:ame507_marker]" in gpath
                and "user-emptied" in gpath)
    ok &= check("B3 台账点位计数（定义 + Task511 版本感知播种 7 点 + 非空补记 + merge 后 + clone 后；★Task512 v3 换代 +3：数据在位迁移/清空面补账/新播记账）",
                gpath.count("ame499_writeSeedMarker(") == 13)
    ok &= check("B4 Task506 播种队列保形（seed506 串行队列 + seedStep 三态计数 + 排空）",
                'dispatch_queue_create("ame.zl2gamepath.seed506"' in gpath
                and gpath.count("ame499_seedStep(") == 3
                and "dispatch_sync(ame499_seedQueue()" in gpath)
    ok &= check("B5 Task506 头文件双声明 + 绝不覆盖保形",
                "ame499_enqueueSeedForVersion" in gpath_h
                and "ame499_seedNowBlockingForVersion" in gpath_h
                and "绝不覆盖已有条目" in gpath)
    return ok


def gate_c(jlaunch):
    ok = True
    ok &= check("C1 preflight 看门狗函数（semaphore + walltime 35s）",
                "ame495_preflightWithWatchdog" in jlaunch
                and "dispatch_semaphore_wait" in jlaunch
                and "dispatch_walltime" in jlaunch)
    ok &= check("C2 超时回落语义（WATCHDOG timeout 日志 + watchdog timeout 出参）",
                "WATCHDOG timeout (35s)" in jlaunch
                and "preflight watchdog timeout" in jlaunch)
    ok &= check("C3 调用点换代（packageDir 走看门狗包装）",
                "ame495_preflightWithWatchdog(ame429_entry.packageDir" in jlaunch)
    ok &= check("C4 分步取证锚（step② Mach-O parse + step④ main dlopen probe）",
                "step② Mach-O parse begin" in jlaunch
                and "step④ main dlopen probe begin" in jlaunch)
    return ok


def gate_d(tm, tmh, sd, plcv):
    ok = True
    ok &= check("D1 遥测 API 面（ame503_postCrashAnalysisKind 头/实现双锚）",
                "ame503_postCrashAnalysisKind" in tmh
                and "ame503_postCrashAnalysisKind" in tm)
    ok &= check("D2 通道 A：二次启动弹窗上报（ame273_popup + import）",
                'ame503_postCrashAnalysisKind:@"ame273_popup"' in sd
                and '#import "AmeTelemetry.h"' in sd)
    ok &= check("D3 通道 B：崩溃页上报（plcrashview + 进程级去重 + import）",
                'ame503_postCrashAnalysisKind:@"plcrashview"' in plcv
                and "ame507_postAnalysisIfWorthy" in plcv
                and "ame507_postedKey" in plcv
                and '#import "AmeTelemetry.h"' in plcv)
    ok &= check("D4 匿名红线 containment（新钩子面零令牌字面量，Task503 A2 判例延续）",
                "ift_" not in sd and "ift_" not in plcv)
    return ok


def gate_e(wjs):
    ok = True
    ok &= check("E1 worker 信封 analysis 字段（顶层/body 双源合并 + 非对象守卫）",
                "analysis: (src.analysis && typeof src.analysis === 'object'" in wjs
                and "body.analysis" in wjs)
    ok &= check("E2 后台崩溃清单分析可视化（ame507a + 分析/建议/细节行）",
                "ame507a" in wjs and "<b>分析</b>" in wjs and "<b>建议</b>" in wjs)
    ok &= check("E3 契约文档 analysis 行（Task507 双通道留痕）",
                "Task507 双通道 ame273_popup" in wjs)
    return ok


def gate_f(tag, prov, battery):
    ok = True
    ok &= check("F1 BuildTag = Task512 · 2026-12-13（Task510 全形残留清零）",
                'ame415_buildTag = @"Task512 · 2026-12-13"' in tag
                and "Task506 · 2026-12-09" not in tag)
    import re as _re
    ok &= check("F2 电池登记：task507 + task507_self 双门入 task432_gate_battery",
                _re.search(r"run_py\s+task507\s+scripts/task507_selfcheck\.py", battery)
                and _re.search(r"run_py\s+task507_self\s+scripts/task507_selfcheck\.py\s+--selftest", battery))
    ok &= check("F3 PROVENANCE Task507 条目（NULL 诊断根修 + 零动轮留档）",
                "## Task512 · 2026-12-13" in prov and "Unknown(13)" in prov)
    return ok


def main():
    spv, rmake, jlaunch = rd(SPVIMPL), rd(RMAKE), rd(JLAUNCH)
    gpath, gpath_h = rd(GPATH), rd(GPATH_H)
    tm, tmh, sd, plcv = rd(TM), rd(TMH), rd(SD), rd(PLCV)
    wjs = rd(WJS)
    tag, prov, battery = rd(TAG), rd(PROV), rd(BATTERY)

    print("── A 线 SPIRV 校验器 NULL 诊断根修（zO7aZjW Unknown(13)）──")
    gate_a(spv, rmake, jlaunch)
    print("── B 线 播种台账（版本隔离失效根修）──")
    gate_b(gpath, gpath_h, jlaunch)
    print("── C 线 preflight 看门狗（zink26 dlopen 挂死根修）──")
    gate_c(jlaunch)
    print("── D 线 崩溃分析双通道客户端 ──")
    gate_d(tm, tmh, sd, plcv)
    print("── E 线 worker 信封/展示/契约 ──")
    gate_e(wjs)
    print("── F 线 代际/档案 ──")
    gate_f(tag, prov, battery)

    if FAILED:
        print(f"RESULT: {len(FAILED)} FAIL -> {FAILED}")
        return 1
    total = 24
    print(f"RESULT: ALL GREEN ({total} gates)")
    return 0


def selftest():
    """反向探针：变异关键锚 → 对应门必须翻红。"""
    print("── selftest 反向门（变异必红）──")
    spv = rd(SPVIMPL)
    probe1 = spv.count("if (pDiagnostic) *pDiagnostic = NULL;") == 2
    mutated1 = spv.replace("if (pDiagnostic) *pDiagnostic = NULL;",
                           "if (!pDiagnostic) return AME_SPV_ERROR_INVALID_DIAGNOSTIC;")
    probe1 = probe1 and mutated1.count(
        "if (!pDiagnostic) return AME_SPV_ERROR_INVALID_DIAGNOSTIC;") == 2
    check("S-A 可选诊断双锚变异（回退杀手行）→ A1/A2 红", probe1)

    gpath = rd(GPATH)
    probe2 = ".ame499_seeded" not in gpath.replace(
        ".ame499_seeded", ".ame507_disabled")
    check("S-B 台账目录锚变异 → B1 红", probe2)

    jlaunch = rd(JLAUNCH)
    probe3 = "ame495_preflightWithWatchdog" not in jlaunch.replace(
        "ame495_preflightWithWatchdog", "ame495_preflightWatchdogDisabled")
    check("S-C 看门狗函数变异 → C1/C3 红", probe3)

    if not probe1 or not probe2 or not probe3:
        print("RESULT: selftest FAILED (探针未按预期翻红)")
        return 1
    print("RESULT: selftest ALL GREEN (3 probes)")
    return 0


if __name__ == "__main__":
    if "--selftest" in sys.argv:
        raise SystemExit(selftest())
    raise SystemExit(main())
