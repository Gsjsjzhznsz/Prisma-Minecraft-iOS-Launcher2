#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Task496-A/Task499-A 自检 —— 版本隔离开关持久化根修 + 默认开启（用户指令）

病历（两代）：versionIsolation 注册在 PLPreferences if(global) 块 general 字典
（真键路径 = general.versionIsolation，默认 @YES）。第一代病灶（Task473）：
读写两侧用顶层裸键 @"versionIsolation" —— Getter 永远 miss + Setter 静默丢弃
（Task334 "Setter 静默丢弃族"）。第二代病灶（Task496）：误判注册在 internal
子字典，把读写换到 internal.versionIsolation = 换到同样不存在的键，bug 原样
保留（用户复诉"点开就被关闭"）。终修（Task499）：读写两侧统一
general.versionIsolation + 设置侧回读校验（写被拒当场落日志）+ 默认 @YES。

断言面：
    A1 注册默认 = @YES + Task499 纠偏注记锚（PLPreferences.m）
    A2 设置页 ame473 开关行读写 general.versionIsolation + 回读校验日志锚
    A3 ZL2GamePath globalIsolationDefault 读侧 general.versionIsolation
    A4 顶层裸键形态清零（getPrefBool/setPrefBool 直呼面）
    B1 括号平衡（三触面文件）
    B2 libMobileGL.dylib 代际哨兵（Task498 dev261207 前 8 位 = 5d3081fa）
用法: python3 scripts/task496a_selfcheck.py [--selftest]
"""
import hashlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PP = ROOT / 'Natives' / 'PLPreferences.m'
SP = ROOT / 'Natives' / 'ZL2SettingPages.m'
GP = ROOT / 'Natives' / 'ZL2GamePath.m'
MGL = ROOT / 'Natives' / 'resources' / 'Frameworks' / 'libMobileGL.dylib'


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

    pp, sp, gp = rd(PP), rd(SP), rd(GP)

    print('══ A 线：真键路径换代（Task499 纠偏 general.）+ 默认开启 ══')
    check('A1 注册默认 @YES + Task499 纠偏注记（真键路径 general. 实锚）',
          '"versionIsolation": @YES' in pp
          and 'Task499' in pp
          and 'general.versionIsolation' in pp
          and 'Task496' in pp,
          '注册默认或纠偏注记缺席')

    check('A2 设置页开关行读写真键路径 + 回读校验日志锚',
          'getPrefBool(ame499_isoKey)' in sp
          and 'setPrefBool(ame499_isoKey, on)' in sp
          and 'general.versionIsolation' in sp
          and '[Task499-A] versionIsolation pref ->' in sp,
          '开关行键路径或日志锚缺席')

    check('A3 globalIsolationDefault 读侧真键路径',
          'return getPrefBool(@"general.versionIsolation");' in gp,
          '读侧键路径未换代')

    bare = []
    for src, nm in ((sp, 'ZL2SettingPages.m'), (gp, 'ZL2GamePath.m')):
        for m in re.finditer(r'(getPrefBool|setPrefBool)\(@"versionIsolation"\)', src):
            bare.append(f'{nm}@{src[:m.start()].count(chr(10)) + 1}')
    check('A4 顶层裸键读写形态清零（病灶根除）', not bare, f'残留 {bare}')

    print('══ B 线：结构与守护 ══')
    import subprocess
    for path, name in ((PP, 'PLPreferences.m'), (SP, 'ZL2SettingPages.m'), (GP, 'ZL2GamePath.m')):
        t = rd(path)
        # 括号平衡 = 相对 HEAD 增量为零（仓库家法 task495b D3 同款口径；
        #   基线字面量内既有半角括号差为历史事实，不纳入绝对断言）
        try:
            base = subprocess.run(['git', 'show', f'HEAD:Natives/{name}'],
                                  capture_output=True, text=True, cwd=str(ROOT)).stdout
            cb, cbc, ob, obc = t.count('{'), t.count('}'), base.count('{'), base.count('}')
            cp, cpc, op, opc = t.count('('), t.count(')'), base.count('('), base.count(')')
            ok = (cb - cbc == ob - obc and cp - cpc == op - opc)
            detail = 'delta brace %d vs %d, paren %d vs %d' % (cb - cbc, ob - obc, cp - cpc, op - opc)
        except Exception as e:  # noqa: BLE001
            ok, detail = False, f'git 基线不可得 {e}'
        check(f'B1 括号平衡（{name}，相对 HEAD 增量为零）', ok, detail)

    sha8 = hashlib.sha256(MGL.read_bytes()).hexdigest()[:8] if MGL.exists() else 'MISSING'
    check('B2 libMobileGL.dylib 代际哨兵（Task498 dev261207 = 5d3081fa）',
          sha8 == '5d3081fa', f'sha8={sha8}')

    print()
    if selftest:
        print(f'task496a_selfcheck --selftest(反向探针): {"RED(正确,样本必红)" if fails else "GREEN(错误!反向探针不应绿)"}')
        return 0 if fails else 1
    if fails:
        print(f'FAIL ({len(fails)} 项):')
        for f in fails:
            print(f'  - {f}')
        return 1
    print('PASS —— Task496-A 全部门禁通过')
    return 0


if __name__ == '__main__':
    sys.exit(main())
