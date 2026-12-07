#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Task495-A 自检 —— 渲染器插件 dlopen 失败根治 + MobileGL 后端收敛两档

断言面：
    A 线  JavaLauncher.m 发射前自探/依赖预载/回退链（mclo.gs/htus71C 行 811
          "UnsatisfiedLinkError ... libOSMesa26.dylib(error = null)" 病历链）
    A2    预载句柄常驻表（绝不 dlclose——句柄保活，LWJGL dlopen 按 inode 去重）
    A3    main_hook.m 双 endpoint 复验（orig_dlopen + sys_dlopen RTLD_NEXT）+
          musttail 退役（error=null 黑洞形状的第一嫌疑通路改造）
    A4    dlerror 一次性消息由本层转记（取证归位）
    A5    回退链：自探失败 = 本会话回落内置 Mesa25 osm 档（pluginDylibAbs 置空
          + AME429 插件 env 卸载，Task493 P0-1 判例同族）
    B 线  MobileGL 后端收敛：ZL2SettingPages 仅 DirectVulkan/DirectGLES 两项 +
          ame495_normalizeRendererBackend 共享规范化器（旧名 auto/vulkan/gles
          兼容映射，消费链三处同收）+ PLPreferences 缺省终值 DirectVulkan
    C 线  守护面：libMobileGL.dylib 代际指纹（Task496 换代后 sha256 前 8 位 9eafd764）、
          renderer-repo/ 零 diff、两插件 zip sha256 与 index.json 实锚一致、
          BuildTag.h 未被本轮触碰（重锚由集成轮统一执行）

用法: python3 scripts/task495a_selfcheck.py [--selftest]
"""
import hashlib
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
JL = ROOT / 'Natives' / 'JavaLauncher.m'
MH = ROOT / 'Natives' / 'main_hook.m'
SP = ROOT / 'Natives' / 'ZL2SettingPages.m'
LP_H = ROOT / 'Natives' / 'LauncherPreferences.h'
LP_M = ROOT / 'Natives' / 'LauncherPreferences.m'
PP = ROOT / 'Natives' / 'PLPreferences.m'
BT = ROOT / 'Natives' / 'BuildTag.h'
MGL = ROOT / 'Natives' / 'resources' / 'Frameworks' / 'libMobileGL.dylib'
IDX = ROOT / 'renderer-repo' / 'index.json'
ZIP_MG = ROOT / 'renderer-repo' / 'plugins' / 'mobileglues-2.0.22.zip'
ZIP_ZK = ROOT / 'renderer-repo' / 'plugins' / 'zink26-26.3.1.zip'


def rd(p: Path) -> str:
    return p.read_text(encoding='utf-8', errors='replace') if p.exists() else ''


def main():
    selftest = '--selftest' in sys.argv
    fails = []

    def check(name, ok, detail=''):
        if selftest:
            ok = not ok
        if not ok:
            fails.append(f'{name}: {detail}')
        print(f'  {"OK  " if ok else "FAIL"} {name}' + ('' if ok else f' -- {detail}'))
        return ok

    jl = rd(JL)
    mh = rd(MH)
    sp = rd(SP)
    lph = rd(LP_H)
    lpm = rd(LP_M)
    pp = rd(PP)
    bt = rd(BT)

    print('══ A 线：发射前自探 + 依赖预载 + 回退链（JavaLauncher.m）══')
    fns = ['ame495_preflightPluginDylibs', 'ame495_probeDlopenEndpoints',
           'ame495_readMachOSummary', 'ame495_preloadHandles', 'ame495_preloadCount']
    missing = [f for f in fns if f not in jl]
    check('A1 自探/预载/Mach-O 摘要函数族齐备', not missing, f'缺席 {missing}')

    check('A2 预载句柄常驻（无 dlclose 保活面）',
          'ame495_preloadHandles' in jl
          and 'dlclose(ame495_preloadHandles' not in jl
          and 'LWJGL dlopen will dedupe by inode' in jl,
          '预载表存在性或保活语义缺席')

    probe_dual = ('orig_dlopen' in jl and 'RTLD_NEXT' in jl)
    check('A3 双 endpoint 自探（orig_dlopen + sys_dlopen RTLD_NEXT）', probe_dual,
          '双 endpoint 锚缺席')

    check('A3b main_hook musttail-尾返 sys_dlopen 退役（error=null 黑洞通路改造）',
          'return sys_dlopen' not in mh and 'orig_dlopen' in mh and 'RTLD_NEXT' in mh,
          'main_hook 仍残留 return sys_dlopen 尾返或缺双 endpoint 复验')

    # A3c：每一处 sys_dlopen 调用（fixup 臂 + 非 fixup 臂）其后必须紧跟
    # orig_dlopen rescue——插件 dylib（needsZinkRebind 命中 libOSMesa26.dylib）
    # 走 fixup 臂，htus71C "(error = null)" 的精确形状。
    m_lines = mh.splitlines()
    all_rescued = True
    bad_idx = -1
    for i, ln in enumerate(m_lines):
        if 'handle = sys_dlopen(path, mode);' in ln:
            window = [x for x in m_lines[i + 1:i + 30]
                      if x.strip() and not x.strip().startswith('//')]
            if not any('orig_dlopen(path, mode)' in x for x in window[:8]):
                all_rescued = False
                bad_idx = i + 1
    check('A3c sys_dlopen 每处调用均有 orig_dlopen rescue（含 fixup 臂）',
          all_rescued, f'无 rescue 的调用点行号 {bad_idx}')

    check('A4 dlerror 一次性消息本层转记（JavaLauncher + main_hook 双落）',
          'dlerror=%s' in jl and 'dlerror=%s' in mh,
          'dlerror 转记 NSLog 缺席')

    fallback = ('★Task495-A' in jl
                and 'ame494_pluginDylibAbs = nil' in jl
                and 'unsetenv("AME429_RENDERER_PLUGIN")' in jl
                and '内置 Mesa25 osm 档' in jl)
    check('A5 回退链（自探失败回落内置 Mesa25 osm，插件 env 卸载）', fallback,
          '回退链锚不齐')

    n_anchors = len(re.findall(r'\[Task495-A\]', jl))
    check('A6 [Task495-A] 日志锚 ≥ 8（取证面足够）', n_anchors >= 8, f'count={n_anchors}')

    print('══ B 线：MobileGL 后端收敛 DirectVulkan/DirectGLES ══')
    check('B1 ZL2SettingPages 后端列表恒两项',
          'familyKeys = @[@"DirectVulkan", @"DirectGLES"]' in sp,
          'familyKeys 两档字面量缺席')

    check('B2 共享规范化器声明+定义',
          'ame495_normalizeRendererBackend' in lph and 'ame495_normalizeRendererBackend' in lpm,
          '声明（.h）或定义（.m）缺席')

    if lpm:
        mfn = re.search(r'NSString\* ame495_normalizeRendererBackend\(.*?\{(.{0,2400}?)\n\}', lpm, re.S)
        body = mfn.group(1) if mfn else ''
        body_all = body or lpm
        mapping_ok = (all(k in body_all for k in ('DirectVulkan', 'DirectGLES', 'auto', 'gles'))
                      and 'vulkan' in body_all.lower())
        check('B3 规范化映射覆盖旧名 auto/vulkan/gles → canonical 两档', mapping_ok,
              '映射字面量缺席')
    else:
        check('B3 规范化映射覆盖旧名 auto/vulkan/gles → canonical 两档', False, 'LauncherPreferences.m 缺席')

    consumers = [f for f in (sp, lpm) if 'ame495_normalizeRendererBackend(' in f]
    apb = rd(ROOT / 'Natives' / 'AmePluginBridge.m')
    consumers.append(apb) if 'ame495_normalizeRendererBackend(' in apb else None
    check('B4 消费链三处同收（设置页/偏好链/插件桥）', len(consumers) >= 3,
          f'命中 {len(consumers)} 处')

    check('B5 PLPreferences 缺省终值 = DirectVulkan',
          'DirectVulkan' in pp, '缺省终值锚缺席')

    print('══ C 线：守护面 ══')
    sha8 = hashlib.sha256(MGL.read_bytes()).hexdigest()[:8] if MGL.exists() else 'MISSING'
    check('C1 libMobileGL.dylib 代际指纹（Task496 dev261101 前 8 位 = 9eafd764）',
          sha8 == '9eafd764', f'sha8={sha8}')

    try:
        dirty = subprocess.run(['git', 'diff', '--name-only', '--', 'renderer-repo'],
                               cwd=str(ROOT), capture_output=True, text=True).stdout.strip()
        check('C2 renderer-repo/ 零 diff（插件包与 index.json 未触碰）',
              dirty == '', f'被触碰: {dirty}')
    except Exception as e:  # noqa: BLE001
        check('C2 renderer-repo/ 零 diff（插件包与 index.json 未触碰）', False, f'git 不可用 {e}')

    idx = rd(IDX)
    expect = {
        ZIP_MG: 'b3b4d12235f5f54c3cc17f609368791cc5dafd9582c186bcd8e9c45d7a603a97',
        ZIP_ZK: '7768656ed7dce75568a8a7daac3a424ee731897430079395a9556b945c7bb72d',
    }
    for z, want in expect.items():
        got = hashlib.sha256(z.read_bytes()).hexdigest() if z.exists() else 'MISSING'
        check(f'C3 插件包字节级未动 {z.name}', got == want and want in idx,
              f'sha={got[:16]}…')

    check('C4 BuildTag.h 未被本轮触碰（重锚由集成轮统一执行）',
          '★Task495-A' not in bt, 'BuildTag 被本轮触碰')

    print()
    if selftest:
        print(f'task495a_selfcheck --selftest(反向探针): {"RED(正确,样本必红)" if fails else "GREEN(错误!反向探针不应绿)"}')
        return 0 if fails else 1
    if fails:
        print(f'FAIL ({len(fails)} 项):')
        for f in fails:
            print(f'  - {f}')
        return 1
    print('PASS —— Task495-A 全部门禁通过'
          + ('（--selftest 反向探针全红 = 断言有效性自证）' if selftest else ''))
    return 0


if __name__ == '__main__':
    sys.exit(main())
