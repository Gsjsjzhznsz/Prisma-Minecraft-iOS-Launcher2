#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Task496-C 自检（★Task498 换代更新）—— 内置 MobileGL = 12 月最新 dev261207 + 源码级守卫

Task498 钦定「不是上架，是替换内置的 modilegl，把之前 11 月的 modilegl 放到
插件仓库」。换代事实链：
  内置 = dev261207（MobileGL-Dev/MobileGL @ 7a046099，2026-12-07 快照，
  Task497 mobilegl2612-build CI 源码构建转正；Task487 血统 glslang
  convertSwizzle 判空守卫随源码进构建，marker 二进制在场执法，免二进制
  cbz 补丁）；11 月代 dev261101（9eafd764…/16507104B，0x536AC4 二进制
  重放代）原字节转插件仓 mobilegl2611 回滚通道。MoltenVK / libc++ 伴侣对零动。

断言面：
    A1 vendored sha/size/GIT 标记代际（7a04609 在场 + 45ed759/8df5508 双消）
    A2 守卫代际锚（源码级守卫 marker 在场 + GIT@7a04609）
    A3 配套零动（libMoltenVK 3378bf8d… + libc++ 伴侣对 Task470 代）
    A4 Mach-O 头（MH_MAGIC_64 + LC_BUILD_VERSION platform=2 iOS）
    B1 PROVENANCE Task496 代条目互证
    B2 ame468 S10 / task487 A1 指纹换代一致性
用法: python3 scripts/task496c_selfcheck.py [--selftest]
"""
import hashlib
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FW = ROOT / 'Natives' / 'resources' / 'Frameworks'
MGL = FW / 'libMobileGL.dylib'
MVK = FW / 'libMoltenVK.dylib'
CXX = FW / 'libc++_cxx23.dylib'
CXXABI = FW / 'libc++abi_cxx23.dylib'
PROV = FW / 'libMobileGL.PROVENANCE.md'

NEW_SHA = '5d3081fae448eff9750fd69c57dcc1a90edc19b23d35ccd05b33d26ea9cd505f'
NEW_SIZE = 18786176
# ★Task496 二进制重放布局留档（11 月代插件载体 mobilegl2611 校验用，task498_selfcheck 引用）
PATCH_OFF = 0x536AC4
EP = 0x536C48               # 早退 epilogue（b.lt 短 swizzle 同路）
W_CBZ = 0xB4000C21          # cbz x1, #0x536c48
W_OLD_FP = 0x9101C3FD       # add x29, sp, #0x70（被牺牲的原字）
W_MOV19 = 0xAA0203F3        # mov x19, x2（非空路径原样；实测编码）
W_LDR_X1 = 0xF9400028       # ldr x8, [x1]
W_LDR_SLOT = 0xF940D108     # ldr x8, [x8, #0x1a0]
W_MOV_X0 = 0xAA0103E0       # mov x0, x1
W_BLR = 0xD63F0100          # blr x8


def rd(p):
    return p.read_text(encoding='utf-8', errors='replace')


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

    print('══ A 线：换代事实 + 补丁重放 ══')
    try:
        blob = MGL.read_bytes()
        sha = hashlib.sha256(blob).hexdigest()
        check('A1 vendored = Task498 内置代（sha + size + GIT 标记代际）',
              sha == NEW_SHA and len(blob) == NEW_SIZE
              and b'GIT@7a04609' in blob and b'GIT@45ed759' not in blob
              and b'GIT@8df5508' not in blob,
              f'sha={sha[:16]}… size={len(blob)}')
        check('A2 守卫代际锚（★Task498：dev261207 源码级守卫 marker 在场 + GIT@7a04609 在场）',
              b'prisma-glslang-swizzle-nullguard-rev4' in blob
              and b'GIT@7a04609' in blob,
              'marker/GIT 代际漂移')
        magic, plat = struct.unpack('<I', blob[0:4])[0], None
        ncmds = struct.unpack('<I', blob[16:20])[0]
        p = 32
        for _ in range(ncmds):
            cmd, csize = struct.unpack('<II', blob[p:p+8])
            if cmd == 0x32:
                plat = struct.unpack('<I', blob[p+8:p+12])[0]
            p += csize
        check('A4 Mach-O 头（MH_MAGIC_64 thin + LC_BUILD_VERSION platform=2 iOS）',
              magic == 0xfeedfacf and plat == 2, f'magic={magic:#x} plat={plat}')
    except Exception as e:  # noqa: BLE001
        check('A1 vendored = Task498 内置代', False, str(e))
        check('A2 守卫代际锚', False, str(e))
        check('A4 Mach-O 头', False, str(e))

    mvk_sha = hashlib.sha256(MVK.read_bytes()).hexdigest() if MVK.exists() else ''
    check('A3a libMoltenVK 零动（Task469 代 3378bf8d… 14769224B）',
          mvk_sha.startswith('3378bf8d6fd1e5bd') and MVK.stat().st_size == 14769224,
          f'sha={mvk_sha[:16]}…')
    cxx_sha = hashlib.sha256(CXX.read_bytes()).hexdigest() if CXX.exists() else ''
    cxxabi_sha = hashlib.sha256(CXXABI.read_bytes()).hexdigest() if CXXABI.exists() else ''
    check('A3b libc++ 伴侣对零动（Task470 代）',
          cxx_sha.startswith('7243bc688668be68') and cxxabi_sha.startswith('bfb6ddabd3b7aeae'),
          f'cxx={cxx_sha[:16]}… abi={cxxabi_sha[:16]}…')

    print('══ B 线：档案与门禁互证 ══')
    prov = rd(PROV)
    check('B1 PROVENANCE Task496 代条目（sha + 补丁位 + 版本语义 + 配对决策）',
          NEW_SHA[:16] in prov and '0x536AC4' in prov
          and 'dev261101' in prov and 'GIT@45ed759' in prov
          and 'libMoltenVK.dylib: **保持 Task469 代零动**' in prov,
          'Task496 代条目锚缺席')
    a468 = rd(ROOT / 'scripts' / 'ame468_selfcheck.py')
    t487 = rd(ROOT / 'scripts' / 'task487_selfcheck.py')
    check('B2 门禁指纹换代一致（ame468 S10 / task487 A1 → 5d3081fa + 18786176）',
          '5d3081fae448eff9' in a468 and '18786176' in a468
          and NEW_SHA in t487 and '0x536AC4' in t487,
          '门禁换代漂移')

    print()
    if selftest:
        print(f'task496c_selfcheck --selftest(反向探针): {"RED(正确,样本必红)" if fails else "GREEN(错误!反向探针不应绿)"}')
        return 0 if fails else 1
    if fails:
        print(f'FAIL ({len(fails)} 项):')
        for f in fails:
            print(f'  - {f}')
        return 1
    print('PASS —— Task496-C 全部门禁通过')
    return 0


if __name__ == '__main__':
    sys.exit(main())
