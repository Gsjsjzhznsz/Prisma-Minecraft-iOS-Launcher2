#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task496 收官 anchor sweep（2026-12-08，留档重放——task495_anchor_sweep 家法）。

背景：Task496 三线批次（内置 MobileGL 升级 dev261101 + Task487 守卫按新布局
重放 / 版本隔离开关持久化根修 + 默认开启 / 界面自适应可滚动第二轮深度收口）
把 BuildTag.h 翻代 → `Task496 · 2026-12-08`，历史门的 Task495 正锚需顺延。

  ① 全形 `Task495 · 2026-12-07` → `Task496 · 2026-12-08`（selfcheck 正锚 /
     检查名标签 / docstring / selftest 变异 lambda 换源）
  ② 前缀形态 `ame415_buildTag = @"Task495 · ` → `@"Task496 · `（进代门）
  ③ task494 E5：PPT 构建标注字面量 TASK495 → TASK496（PPT 同步补 TASK496
     注释，showcase + scrolly 泡泡糖页）
  ④ sha 旧代字面量（Task487 补丁代 28490080 / 尺寸 16447088 / 源标记
     8df5508）残留清零由 Task496-C 集成轮逐门精确换代完成（本 sweep 只
     复验电池登记面无残留）

排除（不动）：历史 *_sweep / *_reanchor* / *_generation_sweep / one-shot
gate 工具（task469_* 等）、task439 锚门自身、本脚本、task496a/b/c（新门）。
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPTS = ROOT / 'scripts'

OLD = 'Task495 · 2026-12-07'
NEW = 'Task496 · 2026-12-08'
PFX_OLD = 'ame415_buildTag = @"Task495 · '
PFX_NEW = 'ame415_buildTag = @"Task496 · '
E5_OLD = "'TASK495' in show"
E5_NEW = "'TASK496' in show"

EXCLUDE_PAT = re.compile(
    r'(task\d{3}_(anchor_sweep|reanchor\d*|generation_sweep|name_sweep|l10n\w*sweep|import_sweep)\.py'
    r'|task439_buildtag_anchor\.py'
    r'|task496_anchor_sweep\.py'
    r'|task496[abc]_selfcheck\.py)')


def main():
    targets = sorted(f for f in SCRIPTS.glob('*_selfcheck.py')
                     if not EXCLUDE_PAT.search(f.name))
    changed, total = [], 0
    for f in targets:
        t = f.read_text(encoding='utf-8')
        n = t.count(OLD) + t.count(PFX_OLD) + t.count("tag.replace('Task495 · '")
        e5 = f.name == 'task494_selfcheck.py' and E5_OLD in t
        if n == 0 and not e5:
            continue
        if e5:
            assert t.count(E5_OLD) == 1, 'E5 锚漂移'
            t = t.replace(E5_OLD, E5_NEW)
            t = t.replace('E5 二代站 PPT 泡泡糖 + Task495 标注',
                          'E5 二代站 PPT 泡泡糖 + Task496 标注')
            t = t.replace('E5 二代站 PPT 泡泡糖幻灯 + Task495 构建标注',
                          'E5 二代站 PPT 泡泡糖幻灯 + Task496 构建标注')
            n += 1
        t = t.replace(OLD, NEW).replace(PFX_OLD, PFX_NEW).replace(
            "tag.replace('Task495 · '", "tag.replace('Task496 · '")
        f.write_text(t, encoding='utf-8')
        changed.append(f'{f.name}×{n}')
        total += n
    print(f'[Task496] anchor sweep: {len(changed)} files, {total} pairs replaced')
    for c in changed:
        print(f'  - {c}')

    # 残留复验（电池登记面 selfcheck 排除 sweep 留档）：旧代全形/前缀/E5 标注
    residual = [f.name for f in SCRIPTS.glob('*_selfcheck.py')
                if not EXCLUDE_PAT.search(f.name)
                and (OLD in (t := f.read_text(encoding='utf-8'))
                     or PFX_OLD in t or E5_OLD in t
                     or "tag.replace('Task495 · '" in t)]
    if residual:
        print(f'[Task496] anchor sweep FAIL: residual old-tag in {residual}')
        return 1
    # 旧 dylib 代字面量复验（task435/ame468/487/488/489/490/495a/495c 换代面）
    # 旧 sha 残留复验：排除 PROVENANCE 历史段断言形态（"'2849008007723cfb' in prov"
    # = 双代互证合法用途，Task487 历史条目留档执法）
    old_sha_files = []
    for f in SCRIPTS.glob('*_selfcheck.py'):
        if EXCLUDE_PAT.search(f.name):
            continue
        lines = [l for l in f.read_text(encoding='utf-8').splitlines()
                 if '2849008007723cfb' in l and 'in prov' not in l]
        if lines:
            old_sha_files.append(f.name)
    if old_sha_files:
        print(f'[Task496] anchor sweep FAIL: old dylib sha residual in {old_sha_files}')
        return 1
    bt = (ROOT / 'Natives' / 'BuildTag.h').read_text(encoding='utf-8')
    if NEW not in bt:
        print('[Task496] anchor sweep FAIL: BuildTag.h 未锚新代（集成轮先重锚再跑本 sweep）')
        return 1
    print('[Task496] anchor sweep ALL GREEN')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
