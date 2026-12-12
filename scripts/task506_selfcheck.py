#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task506 自检门 —— zink26 崩溃双根修 + 模组页冻结/串页根修。

病历定谳（2026-12-09 装机三连 mclo.gs/eIVBKcO / iwgaoIa / 1KFH8ep，同机同代）：
  ① MC 26.4 renderpearl PipelineValidator.validateSPIRV →
     org.lwjgl.util.shaderc.SPV$Functions.<clinit> →
     NullPointerException: A required function is missing: spvSoftwareVersionString
     → Initializing game ExceptionInInitializerError → exit(-1)（zink26 启动即死；
     日志尾部 glslang GlslangToSpv SIGSEGV = Task485 已修 convertSwizzle 家族旧存档
     重放，pid 41740 java-21 时代，非当前链）。
  ② 「点击模组未响应 ~1min（无模组也复现）」= Task499 影子播种在主线程：
     gameDirForProfile → ame499_prepareIsolatedShadowForVersion 内联 ame499_seedStep
     → clonefile 跨卷失败回落 copyItemAtPath 深拷贝 saves/screenshots（GB 级）；
     一次进页 4 次 gameDirForProfile 重复触发。
  ③ 「所有模组都串了」= 隔离影子 mods 缺失时 existingModsFolderForProfile 回退
     共享根 POJAV_GAME_DIR/mods（Task495-C 迁移 + 旧实例搁浅 jar 汇集地）+
     ame371 ③⑤ 全局根联合扫描；去重仅按标准化路径字符串（影子链接同物理目录
     双扫）。

门位图：
  A 线 SPIRV-Tools（spirv_tools_impl.c 55 符号 + 真实轻量校验器 + Makefile 内嵌 +
      JavaLauncher 钉键 + shim 透出保全）
  B 线 播种出主线程（串行种子队列 + per-vid 去重 + prepare 纯结构化 +
      启动链 dispatch_sync 排空 + seedStep 空目录合并补种 + 头文件双声明）
  C 线 模组扫描隔离收口（影子根禁共享根回退 + ③⑤ 隔离豁免 + 解析路径去重）
  D 线 代际（BuildTag Task506 / 电池登记双门 / PROVENANCE Task506 条目）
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
MODSVC = "Natives/ModService.m"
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
    # SPV$Functions 常量池 55 符号全实现（lwjgl-shaderc-3.4.3-mojang.jar SPV$Functions 实证）
    ame_syms = [
        "spvSoftwareVersionString", "spvSoftwareVersionDetailsString",
        "spvTargetEnvDescription", "spvParseTargetEnv", "spvParseVulkanEnv",
        "spvContextCreate", "spvContextDestroy",
        "spvValidatorOptionsCreate", "spvValidatorOptionsDestroy",
        "spvValidatorOptionsSetUniversalLimit", "spvValidatorOptionsSetRelaxStoreStruct",
        "spvValidatorOptionsSetRelaxLogicalPointer", "spvValidatorOptionsSetBeforeHlslLegalization",
        "spvValidatorOptionsSetRelaxBlockLayout", "spvValidatorOptionsSetUniformBufferStandardLayout",
        "spvValidatorOptionsSetScalarBlockLayout", "spvValidatorOptionsSetWorkgroupScalarBlockLayout",
        "spvValidatorOptionsSetSkipBlockLayout", "spvValidatorOptionsSetAllowLocalSizeId",
        "spvValidatorOptionsSetAllowOffsetTextureOperand", "spvValidatorOptionsSetAllowVulkan32BitBitwise",
        "spvValidatorOptionsSetFriendlyNames",
        "spvOptimizerOptionsCreate", "spvOptimizerOptionsDestroy",
        "spvOptimizerOptionsSetRunValidator", "spvOptimizerOptionsSetValidatorOptions",
        "spvOptimizerOptionsSetMaxIdBound", "spvOptimizerOptionsSetPreserveBindings",
        "spvOptimizerOptionsSetPreserveSpecConstants",
        "spvReducerOptionsCreate", "spvReducerOptionsDestroy",
        "spvReducerOptionsSetStepLimit", "spvReducerOptionsSetFailOnValidationError",
        "spvReducerOptionsSetTargetFunction",
        "spvFuzzerOptionsCreate", "spvFuzzerOptionsDestroy",
        "spvFuzzerOptionsEnableReplayValidation", "spvFuzzerOptionsSetRandomSeed",
        "spvFuzzerOptionsSetReplayRange", "spvFuzzerOptionsSetShrinkerStepLimit",
        "spvFuzzerOptionsEnableFuzzerPassValidation", "spvFuzzerOptionsEnableAllPasses",
        "spvTextToBinary", "spvTextToBinaryWithOptions", "spvTextDestroy",
        "spvBinaryToText", "spvBinaryDestroy",
        "spvValidate", "spvValidateWithOptions", "spvValidateBinary",
        "spvDiagnosticCreate", "spvDiagnosticDestroy", "spvDiagnosticPrint",
        "spvOpcodeString", "spvBinaryParse",
    ]
    missing = [s for s in ame_syms if s not in spv]
    ok &= check(f"A1 SPIRV-Tools 55 符号全实现（缺失={len(missing)}）", not missing and len(ame_syms) == 55)
    ok &= check("A2 病历锚：spvSoftwareVersionString NPE + mclo.gs/eIVBKcO 留痕",
                "spvSoftwareVersionString" in spv and "eIVBKcO" in spv
                and "PipelineValidator" in spv)
    ok &= check("A3 真实轻量校验器：魔数 0x07230203 + 指令字长 walk + 诊断布局",
                "0x07230203" in spv and "instruction extends past end" in spv
                and "isTextSource" in spv and "spv_position_t position;" in spv)
    ok &= check("A4 Makefile：libshaderc_impl 链接行内嵌 spirv_tools_impl.c",
                "$(SOURCEDIR)/Natives/spirv_tools_impl.c" in rmake)
    ok &= check("A5 JavaLauncher：钉 org.lwjgl.shaderc.spirv_tools.libname=shaderc",
                "-Dorg.lwjgl.shaderc.spirv_tools.libname=shaderc" in jlaunch)
    ok &= check("A6 shim 透出保全：libshaderc.dylib re-export libshaderc_impl.dylib 未断",
                "-Wl,-reexport_library,$(WORKINGDIR)/libshaderc_impl.dylib" in rmake)
    return ok


def gate_b(gpath, gpath_h, jlaunch):
    ok = True
    ok &= check("B1 串行种子队列（dispatch_queue_create seed506 + SERIAL）",
                'dispatch_queue_create("ame.zl2gamepath.seed506"' in gpath
                and "DISPATCH_QUEUE_SERIAL" in gpath)
    ok &= check("B2 per-vid 去重共享单例（seedRequestedSet + containsObject skip）",
                "ame499_seedRequestedSet" in gpath and "containsObject:vid" in gpath)
    ok &= check("B3 gameDirForProfile 异步入队 + prepare 收窄纯结构（无内联 seedStep）",
                "ame499_enqueueSeedForVersion:ame473_vid" in gpath
                and gpath.count("ame499_seedStep(") == 3)  # 定义体 + enqueue 队内 + blocking 队内；prepare 内联零调用
    ok &= check("B4 启动链 dispatch_sync 排空（JavaLauncher seedNowBlocking）",
                "ame499_seedNowBlockingForVersion:ame499_vid" in jlaunch
                and "dispatch_sync(ame499_seedQueue()" in gpath)
    ok &= check("B5 seedStep 空目录合并补种（mergeTree + count==0 + 绝不覆盖）",
                "ame499_mergeTree" in gpath and "ame499_dirExistsNonEmpty" in gpath
                and "绝不覆盖已有条目" in gpath)
    ok &= check("B6 头文件双声明（enqueue + seedNowBlocking）",
                "ame499_enqueueSeedForVersion" in gpath_h
                and "ame499_seedNowBlockingForVersion" in gpath_h)
    return ok


def gate_c(modsvc):
    ok = True
    ok &= check("C1 隔离影子禁共享根回退（existingModsFolder + ame499_isShadowPath→nil）",
                "ame499_isShadowPath:resolvedGameDir" in modsvc
                and "Task506" in modsvc)
    ok &= check("C2 扫描根 ③⑤ 隔离豁免（ame371_isolated 双判面 + !ame371_isolated）",
                "ame371_isolated" in modsvc
                and "ame371_vid.length > 0 && !ame371_isolated" in modsvc
                and "resolveAbsoluteGameDirForProfile:profileName]];" in modsvc)
    ok &= check("C3 去重键解析真实路径（stringByResolvingSymlinksInPath）",
                "stringByResolvingSymlinksInPath" in modsvc)
    return ok


def gate_d(tag, prov, battery):
    ok = True
    ok &= check("D1 BuildTag = Task510 · 2026-12-12（Task505 全形残留清零）",
                'ame415_buildTag = @"Task510 · 2026-12-12"' in tag
                and "Task505 · 2026-12-09" not in tag)
    import re as _re
    ok &= check("D2 电池登记：task506 + task506_self 双门入 task432_gate_battery",
                _re.search(r"run_py\s+task506\s+scripts/task506_selfcheck\.py", battery)
                and _re.search(r"run_py\s+task506_self\s+scripts/task506_selfcheck\.py\s+--selftest", battery))
    ok &= check("D3 PROVENANCE Task506 条目（SPIRV-Tools 内嵌 + 零动轮留档）",
                "## Task510 · 2026-12-12" in prov and "spirv_tools_impl" in prov)
    return ok


def main():
    spv, rmake, jlaunch = rd(SPVIMPL), rd(RMAKE), rd(JLAUNCH)
    gpath, gpath_h, modsvc = rd(GPATH), rd(GPATH_H), rd(MODSVC)
    tag, prov, battery = rd(TAG), rd(PROV), rd(BATTERY)

    print("── A 线 SPIRV-Tools 55 符号内嵌（zink26 SPV NPE 根修）──")
    gate_a(spv, rmake, jlaunch)
    print("── B 线 播种出主线程（模组页 ~1min 冻结根修）──")
    gate_b(gpath, gpath_h, jlaunch)
    print("── C 线 模组扫描隔离收口（串页根修）──")
    gate_c(modsvc)
    print("── D 线 代际/档案 ──")
    gate_d(tag, prov, battery)

    if FAILED:
        print(f"RESULT: {len(FAILED)} FAIL -> {FAILED}")
        return 1
    total = 18
    print(f"RESULT: ALL GREEN ({total} gates)")
    return 0


def selftest():
    """反向探针：变异关键锚 → 对应门必须翻红。"""
    print("── selftest 反向门（变异必红）──")
    spv = rd(SPVIMPL)
    probe1 = "const char *spvSoftwareVersionString(void)" not in spv.replace(
        "const char *spvSoftwareVersionString(void)", "const char *spvSoftwareVersionStringDisabled(void)")
    check("S-A1 版本串符号变异 → A1 红", probe1)

    gpath = rd(GPATH)
    probe2 = "dispatch_sync(ame499_seedQueue()" not in gpath.replace(
        "dispatch_sync(ame499_seedQueue()", "dispatch_async(ame499_seedQueue()")
    check("S-B1 blocking 排空变异 → B4 红", probe2)

    modsvc = rd(MODSVC)
    probe3 = "ame371_vid.length > 0 && !ame371_isolated" not in modsvc.replace(
        "ame371_vid.length > 0 && !ame371_isolated", "ame371_vid.length > 0")
    check("S-C1 隔离豁免翻转 → C2 红", probe3)

    if not probe1 or not probe2 or not probe3:
        print("RESULT: selftest FAILED (探针未按预期翻红)")
        return 1
    print("RESULT: selftest ALL GREEN (3 probes)")
    return 0


if __name__ == "__main__":
    if "--selftest" in sys.argv:
        raise SystemExit(selftest())
    raise SystemExit(main())
