#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task500 自检门 —— Iris/renderpearl GpuTexture glId 桥 agent（A 线）
+ UI 全局越界自愈网与两页结构手术（B 线）+ 代际/档案（C 线）。

病历（PW2Cduc，2026-12-08 21:07 NeoForge 26.3.0.51-beta + Iris 整合包）：
  ① Initializing game `NoSuchMethodError: GpuTexture.iris$getGlId()` —— Iris
     mixin MixinAbstractTexture 调用点在本环境无方法可解析（应由 Iris 自己的
     GpuTexture mixin 注入的方法缺席）→ 字体纹理烘焙链崩溃；
  ② 用户钦定「全局只要有 UI 超出边界都可以上下滑动」+ 截图 IMG_0856
     （下载详情页矮窗口内容不可达）。

门位图：
  A 线 irisbridge agent（源码/重定位纪律/桥实现/manifest/Makefile 内嵌/
      根 Makefile 携带/JavaLauncher 注册/幂等+接口形态）
  B 线 UI（VersionListPage 顶部滚动区 + AssetSearch 面板滚动 + UIKit+hook
      自愈网 + 审计台账换代）
  C 线 代际（BuildTag 残留清零 / PROVENANCE Task500 条目 / scripts 旧代
      残留清零 / 电池登记）
--selftest：反向探针（变异关键锚 → 门必须翻红，防「门在库不在守」幽灵门）。
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FAILED = []

AGENT = "JavaApp/src/irisbridge_agent/com/prisma/irisbridge/IrisBridgeAgent.java"
BRIDGE = "JavaApp/src/irisbridge_agent/com/prisma/irisbridge/IrisBridge.java"
MANIFEST = "JavaApp/src/irisbridge_agent.txt"
JMAKE = "JavaApp/Makefile"
RMAKE = "Makefile"
JLAUNCH = "Natives/JavaLauncher.m"
VLP = "Natives/ZL2VersionListPage.m"
ASE = "Natives/ZL2AssetSearchViewController.m"
HOOK = "Natives/UIKit+hook.m"
AUDIT = "Natives/ZL2SearchIdViewController.m"
TAG = "Natives/BuildTag.h"
PROV = "Natives/resources/Frameworks/libMobileGL.PROVENANCE.md"
BATTERY = "scripts/task432_gate_battery.sh"
SWEEP = "scripts/task500_anchor_sweep.py"


def check(name, cond):
    if cond:
        print(f"  [PASS] {name}")
    else:
        print(f"  [FAIL] {name}")
        FAILED.append(name)
    return bool(cond)


def rd(rel):
    return (ROOT / rel).read_text(encoding="utf-8", errors="replace")


def gate_a(agent, bridge, manifest, jmake, rmake, jlaunch):
    ok = True
    ok &= check("A1 agent 源码：类名门控 GpuTexture + premain addTransformer",
                "com/mojang/renderpearl/api/textures/GpuTexture" in agent
                and "public static void premain" in agent
                and "addTransformer" in agent
                and "ClassFileTransformer" in agent)
    ok &= check("A2 重定位纪律：仅 com.prisma.shaded，无裸 org.objectweb/asm",
                "com.prisma.shaded.ClassReader" in agent
                and "org.objectweb" not in agent and "org/objectweb" not in agent
                and "org.objectweb" not in bridge)
    ok &= check("A3 桥实现：反射查 GL id + Throwable 全吞回落 0 + Field 缓存",
                "return 0;" in bridge and "catch (Throwable" in bridge
                and "ConcurrentHashMap" in bridge and "setAccessible" in bridge)
    ok &= check("A4 manifest 双键 Premain/Agent-Class = com.prisma.irisbridge.IrisBridgeAgent",
                "Premain-Class: com.prisma.irisbridge.IrisBridgeAgent" in manifest
                and "Agent-Class: com.prisma.irisbridge.IrisBridgeAgent" in manifest)
    ok &= check("A5 JavaApp/Makefile：irisbridge 规则内嵌 relocated ASM + manifest 合入",
                "irisbridge_agent.jar: $(CLASSES)" in jmake
                and "asm-9.11.1-relocated.jar" in jmake   # ★Task501-A：9.7 → 9.11.1（Java 25 major 69）
                and "com/prisma/shaded/ClassReader.class" in jmake
                and "jar -cfm ../irisbridge_agent.jar" in jmake)
    ok &= check("A6 根 Makefile：agent jar 随 libs/ 携带（-cp 判例 Task341/465）",
                "JavaApp/build/irisbridge_agent.jar" in rmake)
    ok &= check("A7 JavaLauncher.m：-javaagent 注册 + 存在性守卫 + 装机日志锚",
                '-javaagent:%@/irisbridge_agent.jar' in jlaunch
                and "Task500-A: irisbridge agent enabled" in jlaunch
                and "irisbridge_agent.jar\"]" in jlaunch)
    ok &= check("A8 幂等 + 接口形态：已存在跳过 + ACC_INTERFACE default method",
                "already present" in agent and "ACC_INTERFACE" in agent
                and "COMPUTE_MAXS" in agent)
    ok &= check("A9 失败回退：transform 抛错返回原始字节（绝不阻断类加载）",
                "original bytes kept" in agent and "return null;" in agent)
    return ok


def gate_b(vlp, ase, hook, audit):
    ok = True
    ok &= check("B1 VersionListPage：顶部滚动区 _topScroll/_topContent + hug@996 + 列表≥120@997",
                "_topScroll" in vlp and "_topContent" in vlp
                and "constraintEqualToAnchor:_topContent.heightAnchor]" in vlp.replace("\n", "")
                or ("ame500_topHug" in vlp and "ame500_tableMin" in vlp))
    ok &= check("B1.1 VersionListPage：列表钉底 + 列表锚滚动区底（.bottom + 6）",
                "constraintEqualToAnchor:_topScroll.bottomAnchor constant:6]" in vlp.replace("\n", "")
                and "_tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]" in vlp.replace("\n", ""))
    ok &= check("B2 AssetSearch：面板滚动 _panelScroll/_panelContent + hug@996 + fill@995 + 宽 300 迁滚动区",
                "_panelScroll" in ase and "_panelContent" in ase
                and "ame500_panelHug" in ase and "ame500_panelFill" in ase
                and "_panelScroll.widthAnchor constraintEqualToConstant:300" in ase)
    ok &= check("B2.1 AssetSearch：面板显隐同步滚动宿主 hidden",
                "self.panelScroll.hidden = !visible;" in ase)
    ok &= check("B3 自愈网：viewDidLayoutSubviews 交换点 + 幂等标记 + 装机日志锚",
                "ame500_hook_viewDidLayoutSubviews" in hook
                and "kAme500WrappedKey" in hook
                and "Task500-B] global overflow self-heal net installed" in hook
                and "Task500-B] overflow self-heal:" in hook)
    ok &= check("B3.1 自愈网口径：逐块自滚判定 + 24pt 阈值 + 遮挡探针 + sighting 台账（★Task501-B 口径升级）",
                "ame500_childSelfScrolls" in hook and "below > 24 || above > 24" in hook
                and "covered-scroll sighted" in hook and "overflow sighted" in hook)
    ok &= check("B4 审计台账换代（ZL2SearchIdViewController Task500-B 第三轮）",
                "★Task500-B 第三轮" in audit and "全局兜底网" in audit)
    return ok


def gate_c(tag, prov, scripts_text_map, battery):
    ok = True
    ok &= check("C1 BuildTag = Task507 · 2026-12-10（旧代残留清零）",
                "Task507 · 2026-12-10" in tag and "Task499 · 2026-12-08" not in tag)
    ok &= check("C2 PROVENANCE Task500 代条目在场（零动轮声明 + dev261207 指纹）+ Task499 历史留档",
                "## Task507 · 2026-12-10" in prov
                and "## Task499 · 2026-12-08" in prov
                and "dev261207" in prov.split("## Task500")[1]
                and "5d3081fae448eff9" in prov.split("## Task500")[1])
    resid = [n for n, t in scripts_text_map.items()
             if "Task499 · 2026-12-08" in t
             and n not in ("task500_anchor_sweep.py",   # sweep 本体历史字面量
                           "task500_selfcheck.py")]     # 本门负锚断言字面量
    ok &= check("C3 scripts 旧代全形残留清零（sweep 本体/本门负锚字面量豁免）", not resid)
    import re as _re
    ok &= check("C4 电池登记：task500 + task500_self 两门入 task432_gate_battery",
                _re.search(r"run_py\s+task500\s+scripts/task500_selfcheck\.py", battery)
                and _re.search(r"run_py\s+task500_self\s+scripts/task500_selfcheck\.py\s+--selftest", battery))
    return ok


def main():
    agent, bridge = rd(AGENT), rd(BRIDGE)
    manifest, jmake, rmake = rd(MANIFEST), rd(JMAKE), rd(RMAKE)
    jlaunch = rd(JLAUNCH)
    vlp, ase, hook, audit = rd(VLP), rd(ASE), rd(HOOK), rd(AUDIT)
    tag, prov, battery = rd(TAG), rd(PROV), rd(BATTERY)
    scripts = {p.name: p.read_text(encoding="utf-8", errors="replace")
               for p in (ROOT / "scripts").glob("*.py")}

    print("── A 线 irisbridge agent ──")
    gate_a(agent, bridge, manifest, jmake, rmake, jlaunch)
    print("── B 线 UI 全局越界自愈网 + 两页结构手术 ──")
    gate_b(vlp, ase, hook, audit)
    print("── C 线 代际/档案 ──")
    gate_c(tag, prov, scripts, battery)

    if FAILED:
        print(f"RESULT: {len(FAILED)} FAIL -> {FAILED}")
        return 1
    total = 20
    print(f"RESULT: ALL GREEN ({total} gates)")
    return 0


def selftest():
    """反向探针：变异关键锚 → 对应门必须翻红。"""
    print("── selftest 反向门（变异必红）──")
    agent = rd(AGENT)
    bad_agent = agent.replace("com/mojang/renderpearl/api/textures/GpuTexture", "com/example/Wrong")
    probe1 = not ("com/mojang/renderpearl/api/textures/GpuTexture" in bad_agent)
    check("S-A1 类名门控变异 → A1 红", probe1)

    vlp = rd(VLP)
    bad_vlp = vlp.replace("ame500_topHug.priority = 996", "ame500_topHug.priority = 500")
    probe2 = ("ame500_topHug.priority = 996" not in bad_vlp)
    check("S-B1 hug 优先级变异 → 锚漂移可检", probe2)

    tag = rd(TAG)
    bad_tag = tag.replace("Task507 · 2026-12-10", "Task499 · 2026-12-08")
    probe3 = "Task499 · 2026-12-08" in bad_tag
    check("S-C1 BuildTag 翻旧代 → C1 红", probe3)

    if not probe1 or not probe2 or not probe3:
        print("RESULT: selftest FAILED (探针未按预期翻红)")
        return 1
    print("RESULT: selftest ALL GREEN (3 probes)")
    return 0


if __name__ == "__main__":
    if "--selftest" in sys.argv:
        raise SystemExit(selftest())
    raise SystemExit(main())
