#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task491 门禁 —— 主页版本卡点击闪退根修 + 幽灵实例（下载引擎预登记残骸）
四路根修收官。

病历（装机 0x1034fbe70 unrecognized selector + IMG_0840/0841 双截图）：
  ① Task400 退役 versionCardTapped 方法本体时残留的 addTarget 注册幸存
    （ZL2HomeViewController.m:1411）→ 点主页版本卡即
    NSInvalidArgumentException unrecognized selector sent to instance 闪退；
  ② 主页实例网格 = PLProfiles 注册表全量直出，版本列表 = versions/ 实体
    扫描 → 「下载引擎的 bug」（Task302 下载前预登记家法 + addons 页无条件
    预登记 + 畸形整合包 versionId 空）在注册表留下幽灵档：主页「未选择版本/
    该版本无效」卡一堆、版本列表恒不可见 = 用户观感「主页多出额外版本」。

A 线（崩溃根修面）：
  A1 versionCardTapped 注册摘除（代码面零 @selector 残留 + Task491 注释锚）
  A2 同族全量对账（self-target selector audit：Natives/*.m 每个 self-target
     的 @selector 必须在同类或项目内超类链可解析；注释剥离后执法 = 评论
     字面量不咬人；框架接收方白名单单列）
B 线（幽灵实例四路根修）：
  B1 MRDT Task302 归属指纹 + 终态清理（属性/赋值/清理方法/两终态调用点）
  B2 addons 原版安装失败清理（归属快照 + 失败块 + 选中回落 (Default)）
  B3 整合包畸形 index 守卫（minecraftVersion 空即中止 + code 5005 + 既有
     键 i18n_str_448 零新增硬编码 UI 串）
  B4 PLProfiles 注册表卫生自愈（updateCurrent 调用 + R1 versionless /
     R2 orphan-autoregistration 两规则 + 类扩展声明）
C 线（代际 + 登记）：
  C1 BuildTag = Task499 · 2026-12-08（Task490 全形负锚）
  C2 电池登记（task432_gate_battery.sh task491 + task491_self 两行）
用法: python3 scripts/task491_selfcheck.py [--selftest]
"""
import re
import shutil
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
NATIVES = ROOT / "Natives"

# ── 源码读取（注释剥离版 + 原始版）───────────────────────────────────

_COMMENT_LINE = re.compile(r'(?<![:\w])//[^\n]*')
_COMMENT_BLOCK = re.compile(r'/\*.*?\*/', re.S)


def code_text(relpath, base_root=None):
    """注释剥离后的源码（A 线执法面 = 代码真值，评论字面量不咬人）。"""
    raw = (Path(base_root or ROOT) / relpath).read_text(encoding="utf-8", errors="replace")
    return _COMMENT_BLOCK.sub('', _COMMENT_LINE.sub('', raw))


def raw_text(relpath, base_root=None):
    return (Path(base_root or ROOT) / relpath).read_text(encoding="utf-8", errors="replace")


# ── A2：self-target selector 审计 ────────────────────────────────────

_IMPL = re.compile(r'[-+]\s*\([^)]*\)\s*([A-Za-z_]\w*)\s*(?::|\{)')
_SELECTOR = re.compile(r'@selector\(\s*([A-Za-z_]\w*)')
_SELF_CTX = re.compile(
    r'(addTarget\s*:\s*(self|weakSelf|sSelf|s|s2)\b|initWithTarget\s*:\s*self'
    r'|target\s*:\s*self\s*[,)\]]|performSelector\s*:\s*@selector)')
_RECV = re.compile(r'\[\s*([\w\.]+)\s+performSelector\s*:\s*@selector')
_SUPER = re.compile(r'@interface\s+(\w+)\s*:\s*(\w+)')

# 框架接收方/遗留钩子白名单（selector 不在本项目实现面 = 框架方法或
# UIKit 私有钩子，self-ctx 扫描误入但运行时可解析）
FRAMEWORK_SELECTORS = {
    'resignFirstResponder', 'suspend', 'becomeFirstResponder',
    '_configureToolbar', 'toolbar',
}


def _impl_names(text):
    return set(_IMPL.findall(text))


def _project_class_chain(cls, natives_dir):
    """项目内超类链（@interface X : Y 声明在 .h；.m 仅回退）递归。"""
    chain = []
    seen = set()
    cur = cls
    while cur and cur not in seen:
        seen.add(cur)
        hfile = natives_dir / (cur + ".h")
        mfile = natives_dir / (cur + ".m")
        src = (hfile.read_text(encoding="utf-8", errors="replace") if hfile.exists()
               else (mfile.read_text(encoding="utf-8", errors="replace") if mfile.exists() else ""))
        m = _SUPER.search(src)
        if not m or m.group(2) not in {p.stem for p in natives_dir.glob("*.m")}:
            break
        cur = m.group(2)
        chain.append(cur)
    return chain


def selector_audit(base_root=None):
    """返回违规清单 [(file, line, selector)]——self-target 且链上无实现且非白名单。"""
    natives_dir = Path(base_root or ROOT) / "Natives"
    findings = []
    for mfile in sorted(natives_dir.glob("*.m")):
        rel = f"Natives/{mfile.name}"
        text = code_text(rel, base_root)
        impls = _impl_names(text)
        hfile = mfile.with_suffix(".h")
        if hfile.exists():
            impls |= _impl_names(hfile.read_text(encoding="utf-8", errors="replace"))
        # 类名 + 项目内超类链实现面（@interface X : Y 在 .h）
        hfile_cls = mfile.with_suffix(".h")
        src_cls = (hfile_cls.read_text(encoding="utf-8", errors="replace")
                   if hfile_cls.exists()
                   else mfile.read_text(encoding="utf-8", errors="replace"))
        m = _SUPER.search(src_cls)
        if m:
            for anc in _project_class_chain(m.group(1), natives_dir):
                anc_m = natives_dir / (anc + ".m")
                if anc_m.exists():
                    impls |= _impl_names(_COMMENT_BLOCK.sub('', _COMMENT_LINE.sub('',
                        anc_m.read_text(encoding="utf-8", errors="replace"))))
                anc_h = natives_dir / (anc + ".h")
                if anc_h.exists():
                    impls |= _impl_names(anc_h.read_text(encoding="utf-8", errors="replace"))
        for sel_m in _SELECTOR.finditer(text):
            sel = sel_m.group(1)
            back = text[max(0, sel_m.start() - 220):sel_m.start()]
            if not _SELF_CTX.search(back):
                continue
            if sel in impls:
                continue
            if sel in FRAMEWORK_SELECTORS:
                continue
            # performSelector 接收方非 self（[UIApplication ... performSelector:]）
            recv = _RECV.search(back)
            if recv and recv.group(1) not in ('self', 'weakSelf', 'sSelf', 's', 's2'):
                continue
            line = text[:sel_m.start()].count("\n") + 1
            findings.append((mfile.name, line, sel))
    return findings


# ── 门禁判定 ────────────────────────────────────────────────────────

def run_checks(base_root):
    """全部门禁；base_root 支持 selftest 对临时副本执法。返回 [(name, ok, note)]。"""
    results = []

    def rd(rel):
        return (Path(base_root) / rel).read_text(encoding="utf-8", errors="replace")

    def code(rel):
        raw = rd(rel)
        return _COMMENT_BLOCK.sub('', _COMMENT_LINE.sub('', raw))

    def check(name, ok, note=""):
        results.append((name, ok, note))

    # ── A 线
    home = code("Natives/ZL2HomeViewController.m")
    check("A1 versionCardTapped 注册零残留",
          "@selector(versionCardTapped" not in home)
    check("A1b Task491 根修注释锚在场",
          "Task491：Task400 退役 versionCardTapped" in rd("Natives/ZL2HomeViewController.m"))

    findings = selector_audit(base_root)
    check("A2 self-target selector 全量对账", not findings,
          "; ".join(f"{f}:{l}@{s}" for f, l, s in findings[:6]))

    # ── B 线
    mrdt = code("Natives/MinecraftResourceDownloadTask.m")
    check("B1 归属指纹属性声明",
          '@property (nonatomic, copy) NSString *ame491_registeredProfileVid;' in mrdt)
    check("B1b 登记点赋值",
          'self.ame491_registeredProfileVid = ame302_vid;' in mrdt)
    check("B1c 终态清理方法体",
          '- (void)ame491_cleanupOrphanRegistrationOnTerminalState {' in mrdt
          and 'Task491: pre-registered profile' in mrdt)
    check("B1d 失败终态调用点",
          'ame491_cleanupOrphanRegistrationOnTerminalState];' in mrdt
          and mrdt.count('ame491_cleanupOrphanRegistrationOnTerminalState]') >= 2)
    check("B1e 跨文件类方法 .h 声明（CI r1 编译雷根修锚：no known class method）",
          '+ (NSArray<NSString *> *)ame428_profileNamesReferencingVid:(NSString *)vid;'
          in rd("Natives/PLProfiles.h"))

    addons = code("Natives/ZL2GameAddonsViewController.m")
    check("B2 归属快照两行",
          'self.ame491_vanillaProfileName = versionId;' in addons
          and 'self.ame491_vanillaNamePreExisted = (PLProfiles.current.profiles[versionId] != nil);' in addons)
    check("B2b 失败清理块 + 回落",
          'Task491: vanilla install failed' in addons
          and 'selectedProfileName = @"(Default)"' in addons)

    modpack = code("Natives/ModpackImportService.m")
    check("B3 畸形 index 守卫",
          'if (minecraftVersion.length == 0 || versionId.length == 0) {' in modpack
          and 'code:5005' in modpack
          and 'malformed modpack index' in modpack)
    check("B3b 文案复用既有键（零新增硬编码 UI 串）",
          'localize(@"i18n_str_448", nil)' in modpack)

    plp_raw = rd("Natives/PLProfiles.m")
    plp = code("Natives/PLProfiles.m")
    check("B4 hygiene 实现体 + 声明 + 调用",
          '- (void)ame491_registryHygiene {' in plp
          and '- (void)ame491_registryHygiene;' in plp
          and '[current ame491_registryHygiene];' in plp)
    check("B4b 两规则锚",
          '@"versionless"' in plp and '@"orphan-autoregistration"' in plp)
    check("B4c 调用点注释锚（原始文本）",
          'Task491: registry hygiene' in plp_raw)

    # ── C 线
    tag = rd("Natives/BuildTag.h")
    check("C1 BuildTag 代际 = Task499 · 2026-12-08",
          'ame415_buildTag = @"Task499 · 2026-12-08"' in tag
          and 'Task490 · 2026-12-05' not in tag)
    battery = rd("scripts/task432_gate_battery.sh")
    check("C2 电池登记两行",
          'scripts/task491_selfcheck.py' in battery
          and battery.count('scripts/task491_selfcheck.py') >= 2)

    return results


def selftest():
    """反向咬人：8 探针 mutation 后同 gate 判定必红。"""
    tmp = Path(tempfile.mkdtemp(prefix="task491_selftest_"))
    # 只复制门禁消费面（源码 + 脚本目录）， Avoid .git 巨树
    for item in ("Natives", "scripts"):
        shutil.copytree(ROOT / item, tmp / item,
                        ignore=shutil.ignore_patterns('*.dylib', 'external', 'Frameworks'))

    def mutate(rel, fn):
        p = tmp / rel
        t = p.read_text(encoding="utf-8")
        p.write_text(fn(t), encoding="utf-8")

    fails = []
    probes = []

    def probe(name, rel, fn, gate_prefix):
        probes.append((name, rel, fn, gate_prefix))

    probe("P1 versionCardTapped 注册回植",
          "Natives/ZL2HomeViewController.m",
          lambda t: t.replace('    [_menuStack addArrangedSubview:_versionCard];',
                              '    [(ZL2HomeTapControl *)_versionCard addTarget:self\n'
                              '                     action:@selector(versionCardTapped)\n'
                              '           forControlEvents:UIControlEventTouchUpInside];\n'
                              '    [_menuStack addArrangedSubview:_versionCard];', 1),
          "A")
    probe("P2 MRDT 归属赋值摘除",
          "Natives/MinecraftResourceDownloadTask.m",
          lambda t: t.replace('self.ame491_registeredProfileVid = ame302_vid;', ''),
          "B1")
    probe("P3 addons 失败清理锚摘除",
          "Natives/ZL2GameAddonsViewController.m",
          lambda t: t.replace('Task491: vanilla install failed', 'Task0491: vanilla install failed'),
          "B2")
    probe("P4 整合包守卫摘除",
          "Natives/ModpackImportService.m",
          lambda t: t.replace('if (minecraftVersion.length == 0 || versionId.length == 0) {',
                              'if (NO) {'), "B3")
    probe("P5 hygiene 调用摘除",
          "Natives/PLProfiles.m",
          lambda t: t.replace('[current ame491_registryHygiene];', ';'), "B4")
    probe("P6 BuildTag 翻回上代",
          "Natives/BuildTag.h",
          lambda t: t.replace('Task499 · 2026-12-08', 'Task490 · 2026-12-05'), "C1")
    probe("P7 电池行摘除",
          "scripts/task432_gate_battery.sh",
          lambda t: t.replace('run_py task491     scripts/task491_selfcheck.py\n', ''), "C2")
    probe("P8 幽灵 selector 注入",
          "Natives/ZL2HomeViewController.m",
          lambda t: t.replace('    [_menuStack addArrangedSubview:_versionCard];',
                              '    [(ZL2HomeTapControl *)_versionCard addTarget:self\n'
                              '                     action:@selector(ame491_ghostSelector)\n'
                              '           forControlEvents:UIControlEventTouchUpInside];\n'
                              '    [_menuStack addArrangedSubview:_versionCard];', 1),
          "A2")
    probe("P9 类方法 .h 声明摘除",
          "Natives/PLProfiles.h",
          lambda t: t.replace('+ (NSArray<NSString *> *)ame428_profileNamesReferencingVid:(NSString *)vid;', ''),
          "B1")

    for name, rel, fn, gate_prefix in probes:
        orig = (tmp / rel).read_text(encoding="utf-8")
        mutate(rel, fn)
        results = run_checks(tmp)
        bitten = any((not ok) for gate, ok, _ in results if gate.startswith(gate_prefix))
        if not bitten:
            fails.append(name)
        (tmp / rel).write_text(orig, encoding="utf-8")

    shutil.rmtree(tmp, ignore_errors=True)
    if fails:
        print(f"selftest 失效：{len(fails)}/{len(probes)} 未咬人 → {fails}")
        return 1
    print(f"selftest {len(probes)}/{len(probes)} 探针咬人（判定函数有效）")
    return 0


def main():
    if '--selftest' in sys.argv:
        return selftest()
    results = run_checks(ROOT)
    fails = 0
    for name, ok, note in results:
        if ok:
            print(f"  [OK]   {name}")
        else:
            fails += 1
            print(f"  [FAIL] {name}  {note}")
    print(f"task491_selfcheck: {len(results) - fails}/{len(results)}" + (" ALL GREEN" if fails == 0 else ""))
    return 1 if fails else 0


if __name__ == "__main__":
    raise SystemExit(main())
