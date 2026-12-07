#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task495 收官 anchor sweep（2026-12-07，留档重放——task493_anchor_sweep 家法）。

背景：Task495 四线批次（渲染器插件 dlopen 根治 / MobileGL 后端两档收敛 /
刘海屏安全区开关严格权威 / 分辨率真值回显 / 界面滚动收口 / 旧容器实例数据
物理迁移 / 网页文档扩充 / PPT 泡泡糖换装与刘海安全区视觉）把 BuildTag.h
翻代 → `Task495 · 2026-12-07`，历史门的 Task494 正锚需顺延。

  ① 全形 `Task494 · 2026-12-07` → `Task495 · 2026-12-07`
     （正锚 in tag / 检查名标签 / docstring / selftest 变异 lambda 换源——
      变异语义 = 把 BuildTag 翻离当前代即可咬人，靶值随代顺延）

排除（不动）：
  - task4NN_anchor_sweep.py / task4NN_reanchor*.py / *_generation_sweep.py
    （历史 sweep 留档，pair 记录不可改写）
  - task439_buildtag_anchor.py（代际锚门自身）
  - task495_anchor_sweep.py（本脚本自身）
  - task495a/b/c/d_selfcheck.py（Task495 代新门，不锚代际字面量——
    A/C 守护面锚 sha256，B 锚 ★Task495-B 不在场，D 锚站点内容）
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPTS = ROOT / 'scripts'

OLD = 'Task494 · 2026-12-07'
NEW = 'Task495 · 2026-12-07'

EXCLUDE_PAT = re.compile(
    r'(task\d{3}_(anchor_sweep|reanchor\d*|generation_sweep|name_sweep|l10n\w*sweep|import_sweep)\.py'
    r'|task439_buildtag_anchor\.py'
    r'|task495_anchor_sweep\.py)')


def main():
    targets = sorted(
        f for f in SCRIPTS.glob('*_selfcheck.py')
        if not EXCLUDE_PAT.search(f.name))
    changed, total_pairs = [], 0
    for f in targets:
        t = f.read_text(encoding='utf-8')
        n = t.count(OLD)
        # 前缀形态（task475/476/477/478 进代门 + ame468 S 门）：字面量只有
        # 代号无日期，与全形同轮顺延。
        pfx_old, pfx_new = 'ame415_buildTag = @"Task494 · ', 'ame415_buildTag = @"Task495 · '
        n_pfx = t.count(pfx_old)
        # task494 E5：PPT 构建标注字面量随代顺延（TASK494 → TASK495）——
        # 该文件可能无全形/前缀残留（首轮已换），此项必须独立于 continue。
        e5_hit = False
        if f.name == 'task494_selfcheck.py' and "'TASK494' in show" in t:
            assert t.count("'TASK494' in show") == 1, 'E5 字面量锚漂移'
            t = t.replace("'TASK494' in show", "'TASK495' in show")
            t = t.replace('E5 二代站 PPT 泡泡糖 + Task494 标注',
                          'E5 二代站 PPT 泡泡糖 + Task495 标注')
            t = t.replace('E5 二代站 PPT 泡泡糖幻灯 + Task494 构建标注',
                          'E5 二代站 PPT 泡泡糖幻灯 + Task495 构建标注')
            e5_hit = True
        # selftest 变异源换代（task493 家法「变异源随代顺延，靶值旧代保持」）：
        # tag.replace('Task494 · '  →  tag.replace('Task495 · '
        mut_old, mut_new = "tag.replace('Task494 · '", "tag.replace('Task495 · '"
        n_mut = t.count(mut_old)
        t = t.replace(mut_old, mut_new)
        n += n_mut
        if n == 0 and n_pfx == 0 and not e5_hit:
            continue
        t = t.replace(OLD, NEW).replace(pfx_old, pfx_new)
        f.write_text(t, encoding='utf-8')
        changed.append(f'{f.name}×{n + n_pfx + (1 if e5_hit else 0)}')
        total_pairs += n + n_pfx + (1 if e5_hit else 0)
    print(f'[Task495] anchor sweep: {len(changed)} files, {total_pairs} pairs replaced')
    for c in changed:
        print(f'  - {c}')
    # 残留复验：电池登记面（*_selfcheck.py，排除 sweep 留档）不得再有旧代
    # 全形/前缀/E5 标注三种字面量。
    residual = [f.name for f in SCRIPTS.glob('*_selfcheck.py')
                if not EXCLUDE_PAT.search(f.name)
                and (OLD in (t := f.read_text(encoding='utf-8'))
                     or 'ame415_buildTag = @"Task494 · ' in t
                     or "'TASK494' in show" in t)]
    if residual:
        print(f'[Task495] anchor sweep FAIL: residual old-tag in {residual}')
        return 1
    # 新代字面量在场自证（BuildTag.h 已由集成轮先行重锚）
    bt = (ROOT / 'Natives' / 'BuildTag.h').read_text(encoding='utf-8')
    if NEW not in bt:
        print('[Task495] anchor sweep FAIL: BuildTag.h 未锚新代')
        return 1
    print('[Task495] anchor sweep ALL GREEN')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
