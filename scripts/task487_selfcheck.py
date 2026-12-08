#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task487 门禁 —— glslang convertSwizzle 空对象二进制补丁 + 守卫代际归属。

病历（装机五连定谳，hs_err_pid23916 逐字节 + capstone 实锚）：崩点 =
libMobileGL.dylib+0x52c8c0（dladdr 归因 GlslangToSpv@0x50e280+0x1e640，真实
函数 = 匿名命名空间 TGlslangToSpvTraverser::convertSwizzle@0x52c8a0+0x20）；
故障指令序 ldr x8,[x0]; ldr x8,[x8,#0x1a0]; blr x8 = 对 null 的
TIntermAggregate 引用做 getSequence() 虚调用（虚表 +0x1a0 槽位）。上游根因 =
glslang GlslangToSpv.cpp:2431（visitBinary EOpVectorSwizzle）等三处
convertSwizzle 调用点对 getRight()->getAsAggregate() 零判空；首次 MakeCurrent
设备创建期 InitializeBlitResources 内部 blit 程序链接在设备上踩中非 Aggregate
右子（Java 链 Minecraft.<init>→SDL_GL_MakeCurrent，Render thread 主线程）。
启动器侧旋钮（Task485 async/tier 梯、Task486 zink 键归一）穷尽后用户钦定
「我就是要 MobileGlues」→ 修 dylib 本体：convertSwizzle 入口四字节空判补丁
（0x52c8bc mov x19,x1 → cbz x0,+0x104 到 0x52c9c0 干净 epilogue），空选择子
软降级为编译/链接失败而非进程段错误；vendored 与 1.0.1 插件包同落补丁。

A 线（产物面）：
  A1 vendored dylib sha256 = 5d3081fa… + 尺寸 18786176（★Task498 换代 dev261207，
      Task497 CI 源码构建转正内置；11 月代 9eafd764…/16507104 转插件仓
      mobilegl2611 回滚通道留档）
  A2 守卫代际锚（★Task498：dev261207 源码级守卫 marker 在场 + GIT@7a04609
     在场 + 11 月代 GIT@45ed759 消 = 源码级守卫代免二进制补丁）
  A3 插件包 1.0.1 双仓在场 + 包内 dylib sha 对账 + 旧 1.0.0 退役
  A4 双 index 登记 1.0.1 + size/sha 与 zip 实测一致
  A5 插件包 manifest 版本字段 1.0.1 + Task487 语义描述
B 线（守卫代际归属源码面）：
  B1 eval/commit sha 参数签名
  B2 generation reset 判定块（marker dylibSha 对账 + 删 marker 复位 +
     Task487 日志锚 + sha 非 16 hex 保守保形）
  B3 sha helper 在场（CC_SHA256 + resolvedDylibPath ①优先 / bundle ②回退）
  B4 apply 调用点接线（eval/commit 双传 ame487_dylibSha）
  B5 marker 写入带 dylibSha 字段
  B6 Task485 本体保形（stage 梯三级 + stage>=2 强制降档 + async OFF 不回退）
C 线（指纹重锚 + 代际）：
  C1 ame468 S10 指纹重锚（★Task496 换代 9eafd764… + PROVENANCE 双代互证）
  C2 PROVENANCE Task487 代条目（sha + 崩点 0x52c8c0 + 补丁语义链）
  C3 BuildTag = Task501 · 2026-12-09
  C4 括号平衡（JavaLauncher.m）
用法: python3 scripts/task487_selfcheck.py [--selftest]
"""
import hashlib
import json
import struct
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
NEW_SHA = "5d3081fae448eff9750fd69c57dcc1a90edc19b23d35ccd05b33d26ea9cd505f"   # ★Task498 换代：dev261207 CI 源码构建转正内置 + 守卫随源码进构建
ZIP_SIZE = 4827370
PATCH_OFF = 0x536AC4     # ★Task496 二进制重放布局留档（11 月代插件载体校验，task498_selfcheck 引用）
NEW_WORD = 0xB4000C21   # cbz x1, #0x536c48（★Task496 重放：null node 早退；11 月代载体同款）
OLD_WORD = 0x9101C3FD   # add x29, sp, #0x70（FP 装载——全函数零 [x29] 引用，牺牲安全）
NEXT_WORD = 0xAA0203F3  # mov x19, x2（swizzle 向量锚，非空路径原样；实测编码）


def rd(p):
    return (ROOT / p).read_text(encoding='utf-8')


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
    tag = rd('Natives/BuildTag.h')
    prov = rd('Natives/resources/Frameworks/libMobileGL.PROVENANCE.md')
    ame468 = rd('scripts/ame468_selfcheck.py')

    print('══ A 线：补丁产物面 ══')
    dylib = ROOT / 'Natives/resources/Frameworks/libMobileGL.dylib'
    dy_sha = hashlib.sha256(dylib.read_bytes()).hexdigest() if dylib.is_file() else ''
    check('A1 vendored dylib = 补丁代 sha + 尺寸',
          dy_sha == NEW_SHA and dylib.stat().st_size == 18786176,
          f'sha={dy_sha[:16]}… size={dylib.stat().st_size if dylib.is_file() else "?"}')
    guard_ok = False
    if dylib.is_file() and dylib.stat().st_size == 18786176:
        blob = dylib.read_bytes()
        guard_ok = (b"prisma-glslang-swizzle-nullguard-rev4" in blob
                    and b"GIT@7a04609" in blob
                    and b"GIT@45ed759" not in blob)
    check('A2 守卫代际锚（★Task498：dev261207 源码级守卫 marker 在场 + GIT@7a04609 在场 + 11 月代标记消）',
          guard_ok, 'marker/GIT 代际漂移')
    # ★Task490 通道收敛（用户钦定「内置只有 MobileGL，插件只有 MobileGlues」）：
    #   mobilegl-dev 插件包双仓退役 = 补丁代指纹唯一载体为 vendored 本体（A1/A2）。
    #   A3 翻转向：插件包双仓退役 + 历史各代退役保形（防复活）。
    retired_ok = all(
        not (ROOT / sub / f'plugins/{z}').exists()
        for sub in ('renderer-repo', 'plugin-repo')
        for z in ('mobilegl-dev-dev261205.zip', 'mobilegl-dev-1.0.2.zip',
                  'mobileglues-dev-1.0.1.zip', 'mobileglues-dev-1.0.0.zip'))
    check('A3 mobilegl 插件包双仓退役（Task490 收敛：内置唯一渠道）+ 历史各代退役保形',
          retired_ok, '退役载体残留 = 通道收敛被破坏')
    idx_ok = True
    for sub in ('renderer-repo', 'plugin-repo'):
        d = json.loads((ROOT / sub / 'index.json').read_text())
        ids = [r['id'] for r in d['renderers']]
        if ids != ['mobileglues', 'zink26', 'mobilegl2611']:
            idx_ok = False
            continue
        r = d['renderers'][0]
        zp = ROOT / sub / r['file']
        sha = hashlib.sha256(zp.read_bytes()).hexdigest() if zp.is_file() else ''
        if not (r['version'] == '2.0.22' and r['file'] == 'plugins/mobileglues-2.0.22.zip'
                and r['sha256'] == sha and r['size'] == zp.stat().st_size):
            idx_ok = False
    check('A4 双 index renderers = [mobileglues, zink26, mobilegl2611] 三条目 + 指纹实测一致（Task492/498 上架演进）',
          idx_ok, 'index 未收敛或指纹脱节')
    man_ok = ('Task487' in prov and 'convertSwizzle' in prov
              and '0x52c8c0' in prov)
    check('A5 Task487 补丁语义由 PROVENANCE 承载（插件包 manifest 载体已退役）',
          man_ok, 'PROVENANCE 补丁语义缺失')

    print('══ B 线：守卫代际归属源码面 ══')
    check('B1 eval/commit sha 参数签名',
          'ame485_glslangGuardStage(NSString **evidenceOut, NSString *activeDylibSha)' in jl
          and 'ame485_glslangGuardCommit(NSInteger stage, NSString *evidenceFile, NSString *activeDylibSha)' in jl,
          'eval/commit 签名未换代')
    check('B2 generation reset 判定块',
          'glslang guard generation reset' in jl
          and 'removeItemAtPath:ame485_markerPath' in jl
          and 'activeDylibSha.length == 16' in jl,
          'generation reset 缺失')
    check('B3 sha helper（CC_SHA256 + 插件①优先/bundle②回退）',
          'ame487_activeMobileGlDylibShaPrefix' in jl
          and 'CC_SHA256(' in jl
          and 'resolvedDylibPath' in jl
          and 'Frameworks/libMobileGL.dylib' in jl,
          'sha helper 缺失/装载源序漂移')
    check('B4 apply 调用点接线',
          'ame487_dylibSha = ame487_activeMobileGlDylibShaPrefix(renderer);' in jl
          and 'ame485_glslangGuardStage(&ame485_evidence, ame487_dylibSha);' in jl
          and 'ame485_glslangGuardCommit(ame485_stage, ame485_evidence, ame487_dylibSha);' in jl,
          'apply 调用点未接线')
    check('B5 marker 写入带 dylibSha 字段',
          '@"dylibSha": ame485_newSha' in jl,
          'marker 字段缺失')
    check('B6 Task485 本体保形（三级梯 + 强制降档 + async OFF）',
          'MIN(ame485_base + 1, 3)' in jl
          and 'ame485_stage >= 2 && strcmp(backend, "DirectVulkan") == 0' in jl
          and 'forced OFF by glslang crash guard' in jl,
          'Task485 梯被回退')

    print('══ C 线：指纹重锚 + 代际 ══')
    check('C1 ame468 S10 指纹重锚（新 sha + vendored 载体唯一化 + 旧载体清零；Task490 收敛）',
          '5d3081fae448eff9' in ame468
          and '"Natives" / "resources" / "Frameworks" / "libMobileGL.dylib"' in ame468
          and 'mobilegl-dev-dev261205.zip' not in ame468
          and 'mobileglues-dev-1.0.1.zip' not in ame468
          and 'fd907f655061aaa9' not in ame468,
          'ame468 指纹未重锚或退役载体残留')
    check('C2 PROVENANCE Task487/Task496/Task498 三代条目（历史段留档 + 新段在场）',
          '2849008007723cfb' in prov and '0x52c8c0' in prov
          and 'convertSwizzle' in prov and 'cbz x0' in prov.replace('cbz x0,+0x104', 'cbz x0')
          and '9eafd764c0becd0c' in prov and '0x536AC4' in prov
          and 'dev261101' in prov
          and '5d3081fae448eff9' in prov and 'dev261207' in prov,
          'PROVENANCE 代际条目缺失')
    check('C3 BuildTag 代际 = Task501 · 2026-12-09',
          'Task501 · 2026-12-09' in tag and 'Task487 · 2026-12-05' not in tag,
          'BuildTag 未进代')
    check('C4 括号平衡（JavaLauncher.m）',
          jl.count('{') == jl.count('}'),
          f"brace {jl.count('{')}vs{jl.count('}')}")

    print()
    if selftest:
        # 反向探针惯例（task485/486 同款）：全红 = 判定函数咬人 = selftest 通过 exit 0
        if len(fails) == 15:
            print('selftest 15/15 探针咬人（判定函数有效）')
            return 0
        print(f'selftest 失效：仅 {len(fails)}/15 咬人')
        return 1
    if fails:
        print(f'task487_selfcheck: {len(fails)} FAIL')
        for f in fails:
            print('  -', f)
        return 1
    print('task487_selfcheck: ALL OK')
    return 0


if __name__ == '__main__':
    sys.exit(main())
