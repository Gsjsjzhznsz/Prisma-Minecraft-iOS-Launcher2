#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task495D 自检：PPT 泡泡糖换装 + 刘海/安全区视觉 + 文档扩充 + 文档入口保全。

断言清单：
  A. showcase.html / scrolly.html 存在泡泡糖色值锚（#E06C9F / #E8A8C8 / #C2186B / #FFF0F5）
  B. 两份 PPT 存在刘海/灵动岛 + 安全区视觉锚（ame495-notch 类族 / data-notch / 安全区角标）
  C. 两份 PPT 新功能文案锚（DirectVulkan/DirectGLES 两项、Mesa25 回退、自动搬迁、实时刷新、刘海屏安全区）
  D. docs/troubleshooting.html 至少 5 条新增条目标题/锚（plugin-fallback / mods-migration /
     notch-safe-area / resolution-100 / container-uuid）+ ame495_migrated_archive 说明
  E. docs 其余页扩充锚（plugin 排查表 / renderer 单文件+回退 / controls 投稿清单 / file-architecture 归档行）
  F. index.astro 文档入口未破坏（6 个 docs 链接 + showcase/scrolly + 一代站入口仍在）
  G. 全部改动 HTML 标签配平抽查（div/section/span/table/ul/ol/li/p/h2/h3/article/main）

用法：python3 scripts/task495d_selfcheck.py   （全部通过 exit 0，任一失败 exit 1）
"""
import re
import sys
from html.parser import HTMLParser

# ★Task495 集成轮修复：BASE 从脚本自身位置解析（原硬编码沙盒绝对路径，
#   CI checkout 树 /Users/runner/work/... 下 FileNotFoundError → 电池 task495d
#   与 task495d_self 双 rc=1 的真红根因；与 task495a/b/c 的 ROOT 家法对齐）
from pathlib import Path
BASE = str(Path(__file__).resolve().parent.parent)
SHOWCASE = f'{BASE}/website/public/showcase.html'
SCROLLY = f'{BASE}/website/public/scrolly.html'
DOCS = f'{BASE}/website/public/docs'
INDEX = f'{BASE}/website/src/pages/index.astro'


class BalanceChecker(HTMLParser):
    """自闭合/void 元素白名单之外的标签配平检查。"""
    VOID = {'meta', 'link', 'img', 'br', 'hr', 'input', 'source', 'wbr'}

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.stack = []
        self.errors = []

    def handle_starttag(self, tag, attrs):
        if tag not in self.VOID:
            self.stack.append((tag, self.getpos()))

    def handle_endtag(self, tag):
        if tag in self.VOID:
            return
        if not self.stack:
            self.errors.append(f'多余闭合 </{tag}> @ {self.getpos()}')
            return
        open_tag, pos = self.stack.pop()
        if open_tag != tag:
            self.errors.append(f'配平错位: <{open_tag}>@{pos} 被 </{tag}>@{self.getpos()} 闭合')


def read(path):
    with open(path, encoding='utf-8') as f:
        return f.read()


def check(desc, ok, detail=''):   # noqa: F811 详见上方注释
    # ★Task495 集成轮：--selftest 反向探针（变异样本必红，RED 时 exit 0——
    #   与 task494/495a/495b/495c 家法同约定，电池 _self 门 rc 口径）。
    #   failures 提升为模块级全局（原 main 局部量 + check 全局引用 = 首个
    #   FAIL 即 NameError 的潜伏 bug，反向探针首跑即暴露，顺手清偿）。
    if '--selftest' in sys.argv:
        ok = not ok
    status = 'PASS' if ok else 'FAIL'
    print(f'  [{status}] {desc}' + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        _failures_global.append(desc)


def html_balance(name, text):
    p = BalanceChecker()
    # 去掉脚本内容避免 JS 里的 < 符号干扰
    body = re.sub(r'<script>.*?</script>', '<script></script>', text, flags=re.S)
    p.feed(body)
    leftover = [t for t, _ in p.stack]
    check(f'{name} HTML 标签配平（stack 空）', not p.errors and not leftover,
          f'errors={p.errors[:3]} leftover={leftover[:5]}')


_failures_global: list = []   # ★Task495：check() 与 main() 共享同一份失败账


def main():
    global _failures_global
    _failures_global = []
    failures = _failures_global   # 兼容既有 tail 引用名
    print('== Task495D 自检 ==')

    sc = read(SHOWCASE)
    sr = read(SCROLLY)

    # ---------- A. 泡泡糖色值锚 ----------
    for name, t in (('showcase', sc), ('scrolly', sr)):
        for hexv in ('#E06C9F', '#E8A8C8', '#C2186B', '#FFF0F5'):
            check(f'{name} 泡泡糖色值锚 {hexv}', t.count(hexv) >= 2, f'count={t.count(hexv)}')
        check(f'{name} 泡泡糖主题注释锚（Task495D 泡泡糖主题换装）', 'Task495D 泡泡糖主题换装' in t)
        check(f'{name} 旧主色残留清零（#6366F1/#EC4899/rgba(99,102,241）',
              t.count('#6366F1') == 0 and t.count('#EC4899') == 0 and t.count('rgba(99,102,241') == 0)

    # ---------- B. 刘海/灵动岛 + 安全区视觉锚 ----------
    for name, t in (('showcase', sc), ('scrolly', sr)):
        check(f'{name} ame495-notch 视觉元素锚（>=9 个预览实例）', t.count('class="ame495-notch') >= 9,
              f'count={t.count(chr(34).join(["class=", "ame495-notch"]))}')
        check(f'{name} 灵动岛形态 data-notch="island"（>=7）', t.count('data-notch="island"') >= 7)
        check(f'{name} 刘海形态 data-notch="cutout"（>=1）', t.count('data-notch="cutout"') >= 1)
        check(f'{name} 安全区角标「安全区 SAFE AREA」（>=8）', t.count('安全区 SAFE AREA') >= 8)
        check(f'{name} 安全区虚线框 ame495-sa-rect（>=9）', t.count('ame495-sa-rect') >= 9)
        check(f'{name} 底部留白角标 ame495-sa-tag-b（>=9）', t.count('ame495-sa-tag-b') >= 9)
        check(f'{name} Mock UI 顶部预留安全区标注', '顶部预留安全区' in t)
        check(f'{name} 8 张预览图未被破坏', len(re.findall(r'<img ', t)) == 8)
        check(f'{name} 页码骨架保全（/ 16 计数 =16）', t.count('/ 16') >= 16, f'count={t.count("/ 16")}')

    # ---------- C. 新功能文案锚 ----------
    for name, t in (('showcase', sc), ('scrolly', sr)):
        check(f'{name} MobileGL 高级后端两项（DirectVulkan + DirectGLES）',
              'DirectVulkan' in t and 'DirectGLES' in t)
        check(f'{name} 三后端旧表述清零', 'MobileGL 三后端' not in t and 'mg 三后端' not in t and '>3 后端<' not in t)
        check(f'{name} Mesa25 自动回退文案', 'Mesa25 自动回退' in t and '自动回退内置 Mesa25' in t)
        check(f'{name} 旧容器实例数据自动搬迁文案', '自动搬迁' in t)
        check(f'{name} 游戏内分辨率调节实时刷新文案', '实时刷新' in t)
        check(f'{name} 刘海屏安全区开关语义文案（开=必须有/关=必须没有）',
              '刘海屏安全区' in t and '必须有避让' in t and '必须没有避让' in t)

    # ---------- D. troubleshooting 5 条新条目 ----------
    ts = read(f'{DOCS}/troubleshooting.html')
    new_entries = {
        'plugin-fallback': '渲染器插件加载失败',
        'mods-migration': '更新启动器后模组 / 存档「消失」',
        'notch-safe-area': '刘海屏安全区」开关',
        'resolution-100': '游戏内分辨率调节与「100% 显示」',
        'container-uuid': '两段 Application UUID',
    }
    for anchor, title in new_entries.items():
        check(f'troubleshooting 新条目锚 #{anchor}（{title}）',
              f'id="{anchor}"' in ts and title in ts)
    check('troubleshooting ame495_migrated_archive 归档目录说明', 'ame495_migrated_archive' in ts)
    check('troubleshooting 目录计数更新（13/9/18）',
          '渲染与性能（13 条）' in ts and '安装与数据（9 条）' in ts and '故障排除（18 条）' in ts)
    check('troubleshooting 回退说明指向内置 Mesa25', '自动回退到内置 Mesa25（Mesa 25.0.7）渲染链' in ts)
    check('troubleshooting 日志关键字四件套',
          all(k in ts for k in ('renderer plugin installed', 'plugin session', 'UnsatisfiedLinkError', 'error = null')))
    html_balance('troubleshooting.html', ts)

    # ---------- E. 其余 docs 扩充锚 ----------
    pl = read(f'{DOCS}/plugin.html')
    check('plugin.html 常见加载失败排查章节', '六、常见加载失败排查' in pl)
    check('plugin.html 日志关键字四件套',
          all(k in pl for k in ('renderer plugin installed', 'plugin session', 'UnsatisfiedLinkError', 'error = null')))
    check('plugin.html 章节顺延（七、提交官方仓库）', '七、提交官方仓库' in pl)
    html_balance('plugin.html', pl)

    rp = read(f'{DOCS}/renderer-plugin.html')
    check('renderer-plugin.html zink26 单文件插件形态', '单文件插件' in rp and 'libOSMesa26.dylib' in rp)
    check('renderer-plugin.html 内置 Mesa25 回退机制', '装载失败自动回退内置 Mesa25' in rp)
    check('renderer-plugin.html 日志关键字四件套',
          all(k in rp for k in ('renderer plugin installed', 'plugin session', 'UnsatisfiedLinkError', 'error = null')))
    html_balance('renderer-plugin.html', rp)

    ct = read(f'{DOCS}/controls.html')
    check('controls.html 投稿检查清单', '投稿检查清单' in ct)
    check('controls.html 保持「官方仓库投稿请提交 PR」表述', '官方仓库投稿请提交 PR' in ct)
    html_balance('controls.html', ct)

    fa = read(f'{DOCS}/file-architecture.html')
    check('file-architecture.html ame495_migrated_archive 条目', 'ame495_migrated_archive' in fa)
    html_balance('file-architecture.html', fa)

    di = read(f'{DOCS}/index.html')
    check('docs/index.html 卡片文案同步（单文件/Mesa25/44 条）',
          '单文件插件形态' in di and 'Mesa25' in di and '44 条' in di)
    html_balance('docs/index.html', di)

    # ---------- F. index.astro 文档入口未破坏 ----------
    ix = read(INDEX)
    for key in ('docs/renderer-plugin.html', 'docs/plugin.html', 'docs/controls.html',
                'docs/file-architecture.html', 'docs/troubleshooting.html', 'docs/',
                'showcase.html', 'scrolly.html'):
        check(f'index.astro 关键链接仍在 …/{key}', key in ix)
    check('index.astro 一代站入口未破坏（GEN1_SITE）',
          'GEN1_SITE' in ix and 'gsjsjzhznsz.github.io/Prisma-Minecraft-iOS-Launcher/' in ix)
    check('index.astro 一代区结构未动（gen1-card）', 'gen1-card' in ix and '访问一代宣传页' in ix)
    check('index.astro 新事实文案（DirectVulkan/Mesa25/ame495_migrated_archive）',
          'DirectVulkan' in ix and 'Mesa25' in ix and 'ame495_migrated_archive' in ix)

    # ---------- G. PPT HTML 配平 ----------
    html_balance('showcase.html', sc)
    html_balance('scrolly.html', sr)

    print(f'\n结果：{"PASS" if not failures else "FAIL"}（失败 {len(failures)} 项）')
    if '--selftest' in sys.argv:
        print(f'task495d_selfcheck --selftest(反向探针): {"RED(正确,样本必红)" if failures else "GREEN(错误!反向探针不应绿)"}')
        sys.exit(0 if failures else 1)
    if failures:
        for f in failures:
            print('  - FAIL:', f)
        sys.exit(1)
    sys.exit(0)


if __name__ == '__main__':
    main()
