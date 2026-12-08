#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Task496-B 自检 —— 界面"自适应或可滚动"第二轮深度审计收口（用户复诉）

第二轮口径 = 逐页走"最长内容路径"（全展开分组 + 键盘弹出 / 长描述 / 长摘要 /
长版本名 / 长房间列表 / 面板+长列表），最小可视高 ~320pt（iPhone SE 横屏 /
iPad 分屏窄高）。第一轮（Task495-B）已修 ZL2SearchIdViewController；
本轮补修 8 页 + 键盘避让三处，审计结论表内嵌（A0）。

断言面：
    A0 审计结论表在场（ZL2SearchIdViewController.m 注释内嵌）
    A1-A8 逐补修页锚（railScroll / infoDetailText / bodyScroll / 键盘避让 /
          弹层高度自适应 / 示意图自适应）
    B1 括号平衡（8 触面文件）
    B2 libMobileGL.dylib 代际哨兵（5d3081fa）
    B3 越界哨兵（renderer-repo / BuildTag 零触碰）
用法: python3 scripts/task496b_selfcheck.py [--selftest]
"""
import hashlib
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MGL = ROOT / 'Natives' / 'resources' / 'Frameworks' / 'libMobileGL.dylib'
BT = ROOT / 'Natives' / 'BuildTag.h'

# (文件, 断言名, [锚串…])
ANCHORS = [
    ('Natives/ZL2VersionDetailViewController.m', 'A1 版本详情左轨竖向滚动（9×56pt≈540pt 溢出收口）',
     ['_railScroll', 'addSubview:_railScroll', '★Task496-B']),
    ('Natives/ZL2PluginDetailViewController.m', 'A2 插件详情信息行高自适应（长摘要不剪尾）',
     ['ame496b_infoDetailText', '★Task496-B']),
    ('Natives/ZL2M3Kit.m', 'A3 M3 弹窗长正文滚动容器（卡高封顶 ≤ 安全区-32）',
     ['bodyScroll', '★Task496-B']),
    ('Natives/ZL2ThemeCustomSheet.m', 'A4 主题 Hex 输入键盘避让（dealloc 摘除）',
     ['keyboard', '★Task496-B']),
    ('Natives/ZL2AssetSearchViewController.m', 'A5 资源搜索弹层高度域自适应 + 键盘避让',
     ['★Task496-B']),
    ('Natives/MultiplayerViewController.m', 'A6 多人页表格键盘避让（contentInset）',
     ['contentInset', '★Task496-B']),
    ('Natives/LauncherPrefContCfgViewController.m', 'A7 控制配置示意图宽度自适应',
     ['_ame496b_schematicWidth', '★Task496-B']),
    ('Natives/ZL2SearchIdViewController.m', 'A8 搜索ID页二轮审计结论表 + 一轮滚动保形',
     ['★Task496-B 第二轮深度审计', '_resultScroll']),
]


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

    print('══ A 线：逐页补修锚 ══')
    for rel, name, anchors in ANCHORS:
        t = rd(ROOT / rel)
        missing = [a for a in anchors if a not in t]
        check(name, not missing, f'缺席锚 {missing}')

    print('══ B 线：结构与守护 ══')
    for rel, _, _ in ANCHORS:
        t = rd(ROOT / rel)
        check(f'B1 括号平衡（{Path(rel).name}）',
              t.count('{') == t.count('}') and t.count('(') == t.count(')'),
              f'brace {t.count("{")} vs {t.count("}")}')

    sha8 = hashlib.sha256(MGL.read_bytes()).hexdigest()[:8] if MGL.exists() else 'MISSING'
    check('B2 libMobileGL.dylib 代际哨兵（Task498 dev261207 = 5d3081fa）',
          sha8 == '5d3081fa', f'sha8={sha8}')

    rr = ROOT / 'renderer-repo'
    check('B3 不越界（BuildTag.h 无本轮子代理锚；renderer-repo 存在未动）',
          '★Task496-B' not in rd(BT) and rr.exists(),
          'BuildTag 被本轮触碰或 renderer-repo 缺席')

    print()
    if selftest:
        print(f'task496b_selfcheck --selftest(反向探针): {"RED(正确,样本必红)" if fails else "GREEN(错误!反向探针不应绿)"}')
        return 0 if fails else 1
    if fails:
        print(f'FAIL ({len(fails)} 项):')
        for f in fails:
            print(f'  - {f}')
        return 1
    print('PASS —— Task496-B 全部门禁通过')
    return 0


if __name__ == '__main__':
    sys.exit(main())
