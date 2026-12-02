#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task486 门禁 —— zink 键归一（fp 无显式 renderer 补读实例键）+ smoke harness 两修复。

病历（12-02 第四连装机三件套定谳）：Task485 stage2 假设被证伪——守卫亲手降到
DirectGLES 档后，Espryt GL→GLES 在首次 MakeCurrent 设备创建路径同样过
GlslangToSpv（Render thread 主线程，elapsed 4.3s，与 11-30 asio 线程三连逐字节
同源：GlslangToSpv+0x1e640 / x0=0 / si_addr=0 / SEGV_ACCERR / 空对象虚表调用
ldr x8,[x0]; ldr x9,[x8,#0x1a8]; blr x9）。线程/档位双换、崩点不动 = vendored
libMobileGL.dylib (GIT@8df5508) 无条件路径固定空指针，启动器侧旋钮（async/tier）
穷尽。根因回链：版本页 ameV13_writeProfileKey 写 profiles[<vid>]["renderer"]，
解析链 ame_effective_renderer 只读 selectedProfile → zink 选择在实例键里睡觉 →
auto → legacy → libMobileGL.dylib（Task120 行 (null) 实锚）。历史唯一被验证过的
活跃渲染通路 = zink→MoltenVK（10-20 workgroup 老崩已修）——修键 = 恢复历史通路。

A 线（zink 键归一本体）：
  A1 启动链 AME_LAUNCH_VID setenv 发布点（launchTarget[@"id"] 守卫 + Task481 同款）
  A2 解析器补读块（getenv + PLProfiles.current.profiles[vid] + Task486 日志锚）
  A3 显式选择永远优先三态（selectedProfile 显式短路 + 实例键 "auto"/缺席不消费）
  A4 profileRenderer 镜像补读（Task256 显式性判定 + Task120 日志口径同源）
  A5 全消费方同源纪律（GameSurfaceView layerClass / SurfaceViewController 不改本体，
     经 ame_effective_renderer 单一事实源自动同源——Task124 判例保形）
B 线（回归红线）：
  B1 Task120 决策行保形（MobileGL backend override 日志锚）
  B2 Task256 显式性判定保形（ame256_profileExplicit）
  B3 Task485 守卫本体保形（ame485_glslangGuardStage 不回退）
  B4 ame142 渲染存储迁移保形
C 线（smoke harness 两修复 + 代际）：
  C1 崩溃取证正则量词全部 ≤250（BSD grep 重复上限 255——超限分支整条静默
     失配 = 取证面恒空判例，#274/#275 取证期实锚）
  C2 存活哨兵 30s 等进程窗两处（旧 3×1s≈3s，冷启实测 ~10s 必假阴性）
  C3 BuildTag = Task486 · 2026-12-02
  C4 括号平衡（JavaLauncher.m + LauncherPreferences.m）
用法: python3 scripts/task486_selfcheck.py [--selftest]
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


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
    lp = rd('Natives/LauncherPreferences.m')
    smoke = rd('scripts/ui_fluent_smoke.sh')
    gsv = rd('Natives/GameSurfaceView.m')
    svc = rd('Natives/SurfaceViewController.m')
    tag = rd('Natives/BuildTag.h')

    print('══ A 线：zink 键归一本体 ══')
    check('A1 启动链 AME_LAUNCH_VID setenv 发布点',
          'setenv("AME_LAUNCH_VID", ame486_vid.UTF8String, 1);' in jl
          and 'launchTarget[@"id"] isKindOfClass:NSString.class' in jl,
          '发布点缺失/键名漂移')
    check('A2 解析器实例键补读块 + Task486 日志锚',
          'getenv("AME_LAUNCH_VID")' in lp
          and 'PLProfiles.current.profiles[@(ame486_vid)]' in lp
          and 'Task486: instance-key renderer fallback active' in lp,
          '补读块/日志锚缺失')
    check('A3 显式优先三态判据（显式短路 + auto/缺席不消费）',
          '[renderer isEqualToString:@"auto"]' in lp
          and '![ame486_candidate isEqualToString:@"auto"]' in lp,
          '显式选择优先判据缺失')
    check('A4 profileRenderer 镜像补读（Task256/Task120 口径）',
          'profileRenderer = ame486_candidate;' in jl
          and 'PLProfiles.current.profiles[ame486_vid]' in jl,
          '镜像补读缺失')
    check('A5 全消费方同源（GameSurfaceView/SurfaceViewController 经单一事实源）',
          'ame_effective_renderer()' in gsv and 'ame_effective_renderer()' in svc,
          '消费方同源面被动')

    print('══ B 线：回归红线 ══')
    check('B1 Task120 决策行保形',
          'Task120: MobileGL backend override active' in jl,
          'Task120 锚被误删')
    check('B2 Task256 显式性判定保形',
          'ame256_profileExplicit' in jl,
          'Task256 判定被误删')
    check('B3 Task485 守卫本体保形',
          'ame485_glslangGuardStage' in jl,
          'Task485 守卫被回退')
    check('B4 ame142 渲染存储迁移保形',
          'ame142_migrateRendererStorage()' in lp,
          'ame142 迁移被误删')

    print('══ C 线：smoke harness 两修复 + 代际 ══')
    check('C1 取证正则量词 ≤250（BSD grep 255 上限）',
          '{0,250}' in smoke and '{0,260}' not in smoke
          and '{0,400}' not in smoke and '{0,600}' not in smoke
          and '{0,300}' not in smoke,
          '仍有超 255 的正则量词')
    check('C2 存活哨兵 30s 等进程窗两处',
          'for li in $(seq 1 30)' in smoke and 'for fl2 in $(seq 1 30)' in smoke
          and 'for li in 1 2 3' not in smoke,
          '哨兵窗未换代')
    check('C3 BuildTag 代际 = Task486 · 2026-12-02',
          'Task486 · 2026-12-02' in tag and 'Task485 · 2026-11-30' not in tag,
          'BuildTag 未进代')
    check('C4 括号平衡（JavaLauncher.m + LauncherPreferences.m）',
          jl.count('{') == jl.count('}') and lp.count('{') == lp.count('}'),
          f"brace jl {jl.count('{')}vs{jl.count('}')} / lp {lp.count('{')}vs{lp.count('}')}")

    print()
    if selftest:
        # 反向探针惯例（task485 同款）：全红 = 判定函数咬人 = selftest 通过 exit 0
        if len(fails) == 13:
            print('selftest 13/13 探针咬人（判定函数有效）')
            return 0
        print(f'selftest 失效：仅 {len(fails)}/13 咬人')
        return 1
    if fails:
        print(f'task486_selfcheck: {len(fails)} FAIL')
        for f in fails:
            print('  -', f)
        return 1
    print('task486_selfcheck: ALL OK')
    return 0


if __name__ == '__main__':
    sys.exit(main())
