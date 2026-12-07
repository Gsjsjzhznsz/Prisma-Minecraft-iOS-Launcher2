#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task495D：showcase.html / scrolly.html 泡泡糖主题换装 + 刘海/灵动岛 + 安全区视觉。

对两份 PPT 做同一组「替换操作」，每条替换先断言出现次数再落刀，任何一条不匹配即
整体中止不写盘（两文件内容骨架一致，Task494 已同轮换代）。
色源：Natives/ZL2DynamicPalette.m 预设 mode 9 泡泡糖（seed 0xE06C9F），
沿用 Task494 色卡页口径：主色 #E06C9F / 次色 #E8A8C8 / 三级色 #C2186B / 中性面 #FFF0F5。
"""
import re
import sys

from pathlib import Path
BASE = str(Path(__file__).resolve().parent.parent)
SHOWCASE = f'{BASE}/website/public/showcase.html'
SCROLLY = f'{BASE}/website/public/scrolly.html'

# ---------------------------------------------------------------- overlays --
OVERLAY_ISLAND = (
    '<!-- ★ Task495D：灵动岛 + 安全区留白视觉（顶部晕带=安全区外，虚线框=内容安全区） -->\n'
    '{I}<div class="ame495-notch" data-notch="island" aria-hidden="true">'
    '<span class="ame495-sa-tint"></span>'
    '<span class="ame495-sa-island"></span>'
    '<span class="ame495-sa-band"></span>'
    '<span class="ame495-sa-band-b"></span>'
    '<span class="ame495-sa-rect"></span>'
    '<span class="ame495-sa-tag ame495-sa-tag-t">安全区 SAFE AREA</span>'
    '<span class="ame495-sa-tag ame495-sa-tag-b">底部留白</span></div>'
)
OVERLAY_CUTOUT_SM = (
    '<!-- ★ Task495D：刘海（cutout）+ 安全区留白视觉（小尺寸卡） -->\n'
    '{I}<div class="ame495-notch ame495-notch--sm" data-notch="cutout" aria-hidden="true">'
    '<span class="ame495-sa-tint"></span>'
    '<span class="ame495-sa-island"></span>'
    '<span class="ame495-sa-band"></span>'
    '<span class="ame495-sa-band-b"></span>'
    '<span class="ame495-sa-rect"></span>'
    '<span class="ame495-sa-tag ame495-sa-tag-t">安全区 SAFE AREA</span>'
    '<span class="ame495-sa-tag ame495-sa-tag-b">底部留白</span></div>'
)
OVERLAY_MOCK = (
    '<!-- ★ Task495D：Mock UI 同样带灵动岛与安全区标注（顶部 56px 预留=安全区间距） -->\n'
    '{I}<div class="ame495-notch" data-notch="island" aria-hidden="true">'
    '<span class="ame495-sa-island"></span>'
    '<span class="ame495-sa-band"></span>'
    '<span class="ame495-sa-band-b"></span>'
    '<span class="ame495-sa-rect"></span>'
    '<span class="ame495-sa-tag ame495-sa-tag-t">顶部预留安全区</span>'
    '<span class="ame495-sa-tag ame495-sa-tag-b">底部留白</span></div>'
)

CSS_BLOCK = '''
/* ============================================================
   ★ Task495D 泡泡糖主题换装 + 刘海/灵动岛 + 安全区视觉（预览通用）
   色源：Natives/ZL2DynamicPalette.m 预设 mode 9（泡泡糖，seed 0xE06C9F）
   → 主色 #E06C9F / 次色 #E8A8C8 / 三级色 #C2186B / 中性面 #FFF0F5，
     与第 10 页纯 CSS 色卡页（Task494）同源。
   安全区视觉：ame495-notch 系列类——灵动岛/刘海造型 + 顶部晕带 +
   虚线安全区框 + 角标，让「内容避让区」肉眼可见。
   ============================================================ */
.frame-card, .cover-card { position: relative; }
.ame495-notch { position: absolute; inset: 0; z-index: 7; pointer-events: none; font-family: var(--font-num); }
.ame495-notch .ame495-sa-tint {
  position: absolute; inset: 0;
  background: linear-gradient(135deg, rgba(224,108,159,0.14) 0%, rgba(194,24,107,0.10) 100%);
  mix-blend-mode: multiply;
}
.ame495-notch .ame495-sa-island {
  position: absolute; top: 9px; left: 50%; transform: translateX(-50%);
  width: 118px; height: 28px; border-radius: 15px; background: #0A0A12;
  box-shadow: 0 2px 10px rgba(10,10,18,0.38), inset 0 0 0 1px rgba(255,255,255,0.06);
}
.ame495-notch .ame495-sa-island::after {
  content: ''; position: absolute; right: 8px; top: 50%; transform: translateY(-50%);
  width: 10px; height: 10px; border-radius: 50%; background: #17171F;
  box-shadow: inset 0 0 3px rgba(96,76,110,0.45), 0 0 0 1.5px rgba(255,255,255,0.05);
}
.ame495-notch[data-notch="cutout"] .ame495-sa-island { top: 0; width: 44%; height: 24px; border-radius: 0 0 16px 16px; }
.ame495-notch[data-notch="cutout"] .ame495-sa-island::after { right: 18%; }
.ame495-notch .ame495-sa-band {
  position: absolute; top: 0; left: 0; right: 0; height: 56px;
  background: linear-gradient(180deg, rgba(224,108,159,0.22) 0%, rgba(224,108,159,0.10) 55%, rgba(224,108,159,0) 100%);
}
.ame495-notch .ame495-sa-band-b {
  position: absolute; bottom: 0; left: 0; right: 0; height: 38px;
  background: linear-gradient(0deg, rgba(224,108,159,0.16) 0%, rgba(224,108,159,0) 100%);
}
.ame495-notch .ame495-sa-rect {
  position: absolute; top: 56px; left: 16px; right: 16px; bottom: 38px;
  border: 1.5px dashed rgba(194,24,107,0.50); border-radius: 14px;
}
.ame495-notch .ame495-sa-tag {
  position: absolute; padding: 3px 9px; border-radius: 999px;
  background: rgba(255,240,245,0.92); border: 1px solid rgba(194,24,107,0.40);
  color: #C2186B; font-size: 9px; font-weight: 700; letter-spacing: 0.08em;
}
.ame495-notch .ame495-sa-tag-t { top: 61px; left: 22px; }
.ame495-notch .ame495-sa-tag-b { bottom: 43px; right: 22px; }
.ame495-notch.ame495-notch--sm .ame495-sa-island { width: 92px; height: 22px; top: 7px; border-radius: 12px; }
.ame495-notch.ame495-notch--sm .ame495-sa-band { height: 44px; }
.ame495-notch.ame495-notch--sm .ame495-sa-rect { top: 44px; left: 12px; right: 12px; bottom: 30px; }
.ame495-notch.ame495-notch--sm .ame495-sa-tag { font-size: 8px; padding: 2px 7px; }
.ame495-notch.ame495-notch--sm .ame495-sa-tag-t { top: 48px; left: 17px; }
.ame495-notch.ame495-notch--sm .ame495-sa-tag-b { bottom: 34px; right: 17px; }
'''

# ------------------------------------------------- global color swizzle map --
COLOR_SWIZZLE = [
    # indigo → bubblegum
    ('rgba(99, 102, 241', 'rgba(224, 108, 159'),
    ('rgba(99,102,241', 'rgba(224,108,159'),
    ('#6366F1', '#E06C9F'), ('#6366f1', '#E06C9F'),
    ('#4F46E5', '#C2186B'),
    ('#818CF8', '#E8A8C8'),
    ('#A78BFA', '#E8A8C8'),
    ('#C7D2FE', '#F8D3E3'),
    ('#FFE5F0', '#FFE9F1'),
    # hot pink → bubblegum pink
    ('rgba(236, 72, 153', 'rgba(224, 108, 159'),
    ('rgba(236,72,153', 'rgba(224,108,159'),
    ('#EC4899', '#E06C9F'),
    ('#DB2777', '#A31059'),
    ('#F9A8D4', '#F8D3E3'),
    # pastel washes → bubblegum pastel
    ('rgba(199, 210, 254', 'rgba(248, 211, 227'),
    ('rgba(255, 229, 240', 'rgba(255, 233, 241'),
    # dark slides → plum dark
    ('#1A1A2E', '#2A0E1D'),
    ('#2D2B55', '#47142F'),
]


def apply_ops(text, ops, label):
    """ops: list of (old, new, expected_count). exact string replace with assert."""
    for old, new, exp in ops:
        n = text.count(old)
        if n != exp:
            raise SystemExit(f'[{label}] 锚点计数不符 exp={exp} got={n}: {old[:96]!r}')
        text = text.replace(old, new)
    return text


def line_swizzle(text, label):
    """逐行做色彩替换；跳过长行（>500 字符）保护 base64 图片数据。"""
    out = []
    hits = 0
    for line in text.split('\n'):
        if len(line) <= 500:
            for old, new in COLOR_SWIZZLE:
                if old in line:
                    hits += line.count(old)
                    line = line.replace(old, new)
        out.append(line)
    if hits < 20:
        raise SystemExit(f'[{label}] 色彩替换命中过少 hits={hits}')
    print(f'[{label}] 色彩替换命中 {hits} 处')
    return '\n'.join(out)


def retheme(text, label):
    ops = []

    # ---------- 0) 全局色彩换装（保护 base64 长行） ----------
    text = line_swizzle(text, label)

    # ---------- 1) 变量与渐变收尾修正（换装后去同色化） ----------
    ops += [
        ('--accent: #E06C9F;', '--accent: #C2186B;', 1),
        ('.blob-indigo { background: radial-gradient(circle, #E06C9F 0%, transparent 70%); }',
         '.blob-indigo { background: radial-gradient(circle, #C2186B 0%, transparent 70%); }', 1),
        ('background: linear-gradient(90deg, #E06C9F 0%, #E06C9F 100%);',
         'background: linear-gradient(90deg, #E06C9F 0%, #C2186B 100%);', 1),
    ]

    # ---------- 2) 注入 Task495D CSS（刘海/灵动岛 + 安全区） ----------
    ops += [('\n</style>', '\n' + CSS_BLOCK + '</style>', 1)]

    # ---------- 3) 所有截图卡片补刘海/灵动岛 + 安全区视觉 ----------
    n_img = len(re.findall(r'<img src="data:image/jpeg;base64,', text))
    if n_img != 8:
        raise SystemExit(f'[{label}] img 数量异常 {n_img}')
    # 封面卡（第 1 页）：刘海形态 + 小尺寸
    def _cover(m):
        indent = m.group(2)
        return m.group(1) + OVERLAY_CUTOUT_SM.replace('{I}', indent) + '\n' + indent + '</div>'
    text, n = re.subn(
        r'(<img src="data:image/jpeg;base64,[^"]*"(?: alt="[^"]*")?>\n)(\s*)</div>',
        _cover, text, count=1)
    if n != 1:
        raise SystemExit(f'[{label}] 封面卡 overlay 注入失败')
    # 其余 7 张 frame-card：灵动岛形态
    def _frame(m):
        indent = m.group(2)
        return m.group(1) + OVERLAY_ISLAND.replace('{I}', indent) + '\n' + indent + '</div>'
    text, n = re.subn(
        r'(<img src="data:image/jpeg;base64,[^"]*"(?: alt="[^"]*")?>\n)(\s*)</div>',
        _frame, text)
    if n != 7:
        raise SystemExit(f'[{label}] frame-card overlay 注入 {n}/7')

    # ---------- 4) 第 10 页 Mock UI：灵动岛 + 安全区间距演示 ----------
    ops += [
        ('background:#FFF0F5; padding:26px; display:flex; flex-direction:column; gap:18px;',
         'background:#FFF0F5; padding:58px 38px 36px; display:flex; flex-direction:column; gap:18px;', 1),
        ('height:128px', 'height:112px', 4),
        ('Bubblegum · Preset 7/7</span>\n          </div>\n        </div>',
         'Bubblegum · Preset 7/7</span>\n          </div>\n'
         '          ' + OVERLAY_MOCK.replace('{I}', '').strip().split('\n')[-1] + '\n'
         '        </div>', 1),
    ]

    # ---------- 5) 文案：第 3/6/7/10/12/13 页 ----------
    ops += [
        # 第 3 页章节页
        ('7 张真实 iPad 横屏截图 — 主页、设置、FSR 视频设置、启动进度、游戏内 HUD、沙漠光影游玩，外加官网预览',
         '7 张真实 iPad 横屏截图 — 主页、设置、FSR 视频设置、启动进度、游戏内 HUD、沙漠光影游玩，外加官网预览；'
         '本轮起预览统一换装泡泡糖主题，并补齐灵动岛与安全区留白标注', 1),
        # 第 6 页 FSR：MobileGL 高级后端两项
        ('Prisma 在 MobileGL 三后端（Vulkan 直连 / GLES / OpenGL 4.0）全部支持 FSR 1.0 + RCAS 锐化双管线 — 这是上游 Air 没有的独家能力。',
         'MobileGL 高级后端收敛为 DirectVulkan / DirectGLES 两项，直连档支持 FSR 1.0 + RCAS 锐化双管线 — 这是上游 Air 没有的独家能力。', 1),
        ('>3 后端</div>', '>2 后端</div>', 1),
        ('Vulkan 直连 / GLES / OpenGL 4.0</div>', 'DirectVulkan / DirectGLES 高级后端</div>', 1),
        ('>5 档预设</div>', '>4 档预设</div>', 1),
        ('分辨率与帧率间取舍</div>', '77% / 67% / 59% / 50%</div>', 1),
        # 第 7 页 启动进度：游戏内分辨率调节实时刷新
        ('右上角设置齿轮可临时调整参数；左上角悬浮显示 FPS / 内存占用性能监控。JIT 等待最长 120 秒后弹重试窗',
         '右上角设置齿轮可临时调整参数；左上角悬浮显示 FPS / 内存占用性能监控。'
         '游戏内菜单调分辨率即时生效，数值显示实时刷新（无需重启会话）。JIT 等待最长 120 秒后弹重试窗', 1),
        # 第 10 页 泡泡糖页：眉标 / 正文 / 脚注
        ('NEW · PRISMA 2 · TASK494 · 2026-12-07', 'NEW · PRISMA 2 · 泡泡糖 × 刘海安全区', 1),
        ('强调色、按钮、开关、进度条随预设整体换肤；设置 → 外观即刻切换，与已有六套预设并列可选。',
         '强调色、按钮、开关、进度条随预设整体换肤；设置 → 外观即刻切换，与已有六套预设并列可选。'
         '本轮预览统一补齐刘海 / 灵动岛与安全区留白视觉：设置 → 外观的「刘海屏安全区」开关语义严格——'
         '开 = 界面必须有避让、关 = 必须没有避让；初始值仅由首次启动时的机型识别决定一次。', 1),
        ('※ 本页为纯 CSS 色卡示意（无截图）；截图将在下一次 CI 预览（泡泡糖预设）后刷新。',
         '※ 本页为纯 CSS 示意（无截图）：泡泡糖色卡 + Mock UI，已带灵动岛与安全区留白标注；'
         '截图将在下一次 CI 预览（泡泡糖预设）后刷新。', 1),
        # 第 12 页 差异对照：插件回退 + 后端两项
        ('mg 三后端全支持 FSR 1.0 + RCAS 锐化双管线 · Vulkan 直连 Metal 呈现层拦截方案（MobileGL/MoltenVK 二进制零改动）· '
         'Zink (Mesa 25.0.7) + OSMesa 桥接 · 渲染器仓库插件上架：zink26 26.3.1（Mesa 26 OSMesa 复活）+ MobileGlues 2.0.22 + '
         '内置 MobileGL · 每游戏强制单选渲染器 · 崩溃自学降档 · 插件系统开放官方仓库投稿（Pull Request）',
         'MobileGL 高级后端两项（DirectVulkan / DirectGLES），直连档支持 FSR 1.0 + RCAS 锐化双管线 · '
         'Vulkan 直连 Metal 呈现层拦截方案（MobileGL/MoltenVK 二进制零改动）· Zink (Mesa 25.0.7) + OSMesa 桥接 · '
         '渲染器插件仓库：zink26 26.3.1（Mesa 26 OSMesa 复活，单文件插件形态）+ MobileGlues 2.0.22 · '
         '插件装载失败自动回退内置 Mesa25（会话不崩）· 每游戏强制单选渲染器 · 崩溃自学降档 · '
         '插件系统开放官方仓库投稿（Pull Request）', 1),
        ('>崩溃降档</span>',
         '>Mesa25 自动回退</span>\n'
         '          <span class="num-mono" style="background:rgba(224,108,159,0.08); color:var(--primary-deep); '
         'font-size:10px; font-weight:600; padding:4px 9px; border-radius:99px;">崩溃降档</span>', 1),
    ]

    # ---------- 6) 第 13 页章节页：容器数据自动搬迁 ----------
    ops += [(
        '三步开始玩 — 选设备 · 侧载 · 启用 JIT\n      </p>',
        '三步开始玩 — 选设备 · 侧载 · 启用 JIT\n      </p>\n\n'
        '      <p style="font-size:15px; color:rgba(255,255,255,0.55); max-width:640px; line-height:1.6; margin-top:12px;">\n'
        '        更新 / 重装也无需搬档 — mods / saves 等旧容器实例数据会自动搬迁，一次都不丢\n'
        '      </p>', 1)]

    text = apply_ops(text, ops, label)
    return text


def main():
    for path in (SHOWCASE, SCROLLY):
        label = path.rsplit('/', 1)[-1]
        with open(path, encoding='utf-8') as f:
            src = f.read()
        out = retheme(src, label)
        # 落盘前健全性：标签配平粗查
        for tag in ('div', 'section', 'span'):
            o = len(re.findall(r'<' + tag + r'[\s>]', out))
            c = len(re.findall(r'</' + tag + r'>', out))
            if o != c:
                raise SystemExit(f'[{label}] <{tag}> 配平失败 open={o} close={c}')
        with open(path, 'w', encoding='utf-8') as f:
            f.write(out)
        print(f'[{label}] OK  bytes {len(src)} -> {len(out)}  (+{len(out)-len(src)})')
    print('Task495D PPT 换装完成')


if __name__ == '__main__':
    main()
