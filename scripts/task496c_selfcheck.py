#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Task496-C 自检 —— 内置 MobileGL 升级 dev 最新（dev261101）+ Task487 守卫重放

用户钦定「把内置 mobilegl 更新到 dev 最新版本」。换代事实链：
  源 = MobileGL-Dev/MobileGL GIT@45ed759（2026-11-01 dev 快照，iOS 侧最新
  可得构建，经 Witch-Launcher/Witch_launcher main Frameworks blob 取件）；
  版本 = dev261101（dev+YYMMDD 用户钦定形态）；上游 glslang fork 三处
  convertSwizzle 调用点至今零判空 → Task487 守卫按新布局重放：
  0x536AC4 add x29,sp,#0x70 → cbz x1,#0x536c48（FP 装载全函数零引用，
  牺牲安全；一补罩三调用点）。MoltenVK / libc++ 伴侣对零动。

断言面：
    A1 vendored sha/size/GIT 标记代际（45ed759 在场 + 8df5508 双消）
    A2 补丁字对账（cbz x1 在场 + 旧 FP 装载消 + vtable trio / sp 槽非空路径原样）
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

NEW_SHA = '9eafd764c0becd0c43896222b9cc9861b5969c93b83945b41ca3d86565678c1c'
NEW_SIZE = 16507104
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
        check('A1 vendored = Task496 补丁代（sha + size + GIT 标记代际）',
              sha == NEW_SHA and len(blob) == NEW_SIZE
              and b'GIT@45ed759' in blob and b'GIT@8df5508' not in blob,
              f'sha={sha[:16]}… size={len(blob)}')
        w_site, = struct.unpack_from('<I', blob, PATCH_OFF)
        w_next, = struct.unpack_from('<I', blob, PATCH_OFF + 4)
        w_vt, w_slot, w_mov, w_blr = struct.unpack_from('<IIII', blob, 0x536AD0)
        check('A2 补丁字对账（cbz x1 在场 + 旧 FP 装载消 + 非空路径五字原样）',
              w_site == W_CBZ and w_next == W_MOV19
              and w_vt == W_LDR_X1 and w_slot == W_LDR_SLOT
              and w_mov == W_MOV_X0 and w_blr == W_BLR,
              f'site={w_site:#x} next={w_next:#x} trio={w_vt:#x}/{w_slot:#x}/{w_blr:#x}')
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
        check('A1 vendored = Task496 补丁代', False, str(e))
        check('A2 补丁字对账', False, str(e))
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
    check('B2 门禁指纹换代一致（ame468 S10 / task487 A1 → 9eafd764 + 16507104）',
          '9eafd764c0becd0c' in a468 and '16507104' in a468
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
