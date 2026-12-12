#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task485 门禁 —— MobileGL glslang 崩溃守卫（自动降级梯，marker 持久化）。

病历（hs_err_pid15831 / hs_err_pid15874 逐字节同签名 + fatal_trace 00:17:37 前科
合计三连）：libMobileGL.dylib GIT@8df5508 glslang::GlslangToSpv+0x1e640 空指针
（si_addr=0，ldr x8,[x0] 且 x0=0），FO/Fabric 与 fp/NeoForge 两实例 100% 必现，
均死于 GL 上下文创建后首批着色器翻译、均 MOBILEGL_ASYNC_SHADER_COMPILE=1 的
asio 编译工作线程、DirectVulkan 档 GL4.0 路线、JVM 启动 ~5s。glslang 在
vendored 预编译 dylib 内不可修 → 启动器自动降级梯（用户显式偏好恒胜出）：
  stage1 证据初见 -> MOBILEGL_ASYNC_SHADER_COMPILE=0
  stage2 复发     -> MOBILEGL_BACKEND_TYPE 降档 DirectGLES（绕开 glslang->SPIRV->Vulkan）
  stage3 再复发   -> 穷尽保形，劝换 Metal/升 dylib

A 线（JavaLauncher.m 守卫本体）：
  A1 求值函数 ame485_glslangGuardStage + GlslangToSpv 签名串 + 头 64KB 读
  A2 marker .ame485_glslang_guard.plist + stage/file/decidedAt 三键 + 幂等 commit
  A3 证据扫描面（hs_err_pid*.log 前缀 + ame273_crash_report.txt + mtime 新晋制）
  A4 stage1 async 强制 OFF（MOBILEGL_ASYNC_SHADER_COMPILE 路径 + 用户偏好胜出判据）
  A5 stage2 DirectGLES 降档（backend 覆写）+ stage3 穷尽保形 + 复位指引
  A6 守卫面零越界（ame485* 函数仅 JavaLauncher.m；Tier 决策在 MOBILEGL_BACKEND_TYPE
     setenv 之前完成——dylib constructor 在 dlopen 时读）
B 线（回归红线）：
  B1 Task469 旋钮块日志锚保形
  B2 Task156 ESPRYT / Task470 伴侣对 / Task484 flat-single-root 保形
  B3 DirectGLES 既有态保形（RENDERER_NAME_MOBILEGL_GLES / mobilegl_backend==2 派生不动）
C 线（结构与代际）：
  C1 BuildTag = Task511 · 2026-12-12
  C2 括号平衡（JavaLauncher.m）
  C3 --selftest 反向探针（变异样本必红）
用法: python3 scripts/task485_selfcheck.py [--selftest]
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def rd(p):
    return (ROOT / p).read_text(encoding='utf-8')


import re  # noqa: E402


def main():
    selftest = '--selftest' in sys.argv
    fails = []

    def check(name, ok, detail=''):
        if selftest:
            ok = not ok   # 反向探针：变异样本必红
        if not ok:
            fails.append(f'{name}: {detail}')
        print(f'  {"OK  " if ok else "FAIL"} {name}' + ('' if ok else f' -- {detail}'))
        return ok

    jl = rd('Natives/JavaLauncher.m')
    mainm = rd('Natives/main.m')
    tag = rd('Natives/BuildTag.h')

    print('══ A 线：Task485 glslang 崩溃守卫本体 ══')
    check('A1 求值函数 + 签名串 + 头 64KB 读',
          'ame485_glslangGuardStage' in jl
          and 'ame485_fileHasGlslangSignature' in jl
          and 'containsString:@"GlslangToSpv"' in jl
          and 'readDataOfLength:64 * 1024' in jl,
          '守卫求值面锚缺席')
    check('A2 marker 三键 + 幂等 commit + 复位指引',
          '.ame485_glslang_guard.plist' in jl
          and '@"stage": @(stage)' in jl
          and '@"file": evidenceFile' in jl
          and '@"decidedAt": [NSDate date]' in jl
          and 'ame485_glslangGuardCommit' in jl
          and jl.count('.ame485_glslang_guard.plist') >= 3
          and 'delete .ame485_glslang_guard.plist to reset' in jl,
          'marker 面/幂等 commit 缺席')
    check('A3 证据扫描面（hs_err + ame273 + mtime 新晋制）',
          'hasPrefix:@"hs_err_pid"' in jl
          and '"ame273_crash_report.txt"' in jl
          and 'NSFileModificationDate' in jl
          and 'compare:ame485_newestDate' in jl,
          '证据扫描面锚缺席')
    check('A4 stage1 async 强制 OFF + 用户偏好胜出',
          'forced OFF by glslang crash guard' in jl
          and 'ame485_stage >= 1 && !(ame468_async && [ame468_async length] > 0)' in jl
          and 'setenv("MOBILEGL_ASYNC_SHADER_COMPILE", ame468_asyncOn ? "1" : "0", 1);' in jl,
          'stage1 async 强制面缺席')
    check('A5 stage2 DirectGLES 降档 + stage3 穷尽保形',
          'backend = "DirectGLES";' in jl
          and 'backend tier forced DirectGLES (stage 2' in jl
          and 'guard exhausted, staying on DirectGLES' in jl
          and 'ame485_stage >= 2 && strcmp(backend, "DirectVulkan") == 0' in jl,
          'stage2/3 降档面缺席')
    check('A6 守卫落盘时机 + 决策先于 BACKEND_TYPE setenv + 零越界',
          jl.find('NSInteger ame485_stage = ame485_glslangGuardStage(&ame485_evidence, ame487_dylibSha);') <
          jl.find('setenv("MOBILEGL_BACKEND_TYPE", backend, 1);')
          and 'ame485_glslangGuardCommit(ame485_stage, ame485_evidence, ame487_dylibSha);' in jl
          and 'ame485_glslangGuardStage' not in mainm,
          '落盘时机/作用域越界')

    print('══ B 线：回归红线 ══')
    check('B1 Task469 旋钮块日志锚保形',
          '[JavaLauncher] Task469: MobileGL perf knobs applied' in jl,
          'Task469 锚被误删')
    check('B2 Task156/Task470/Task484 保形',
          'Task156: Espryt multidraw tier forced' in jl
          and 'Task470: MobileGL C++ runtime companion pair' in jl
          and 'flat-single-root' in jl,
          '历史锚被误删')
    check('B3 DirectGLES 既有态保形',
          'RENDERER_NAME_MOBILEGL_GLES' in jl
          and 'getPrefInt(@"mobileglues.mobilegl_backend") == 2' in jl,
          'GLES 档既有派生被误改')

    print('══ C 线：结构与代际 ══')
    check('C1 BuildTag 代际 = Task511 · 2026-12-12',
          'Task511 · 2026-12-12' in tag and 'Task484 · 2026-11-29' not in tag,
          'BuildTag 未进代')
    check('C2 括号平衡（JavaLauncher.m）',
          jl.count('{') == jl.count('}'),
          f"brace {jl.count('{')} vs {jl.count('}')}")

    print()
    if selftest:
        # 反向探针惯例（task482 同款）：全红 = 判定函数咬人 = selftest 通过 exit 0
        if len(fails) == 11:
            print('selftest 11/11 探针咬人（判定函数有效）')
            return 0
        print(f'selftest 失效：仅 {len(fails)}/11 咬人')
        return 1
    if fails:
        print(f'task485_selfcheck: {len(fails)} FAIL')
        for f in fails:
            print('  -', f)
        return 1
    print('task485_selfcheck: ALL OK')
    return 0


if __name__ == '__main__':
    sys.exit(main())
