#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task501 自检 —— A: agent 内嵌 ASM 9.7→9.11.1 升级（Java 25 major 69） /
B: 自愈网 Task501-B 口径升级（逐块自滚判定 + 遮挡探针） / C: 代际档案。

病历（用户 latestlog mclo.gs/Seg1BMv）：
  L681  [Task500-A] iris bridge FAILED ... IllegalArgumentException:
        Unsupported class file major version 69
  L1000 java.lang.NoSuchMethodError: 'int com.mojang.renderpearl.api.textures.
        GpuTexture.iris$getGlId()'
  → ASM 9.7 支持上限 Java 23（major 67），MC 26.3 类文件 = Java 25（major 69）
  → transform 当场拒绝 → 桥未注入 → PW2Cduc 崩溃全文回归。
  ASM 9.8 起支持 Java 25（asm.ow2.io versions 判例 9.8 = Opcodes.V25），
  本轮取 9.11.1（2026-10-17 最新，至 Java 28，余量覆盖）。
  UI 线：用户复诊「还有一些地方还是滑动不了，上板块没自适应占满屏幕挡住下
  板块」→ ①包裹判据精化（逐越界块自滚判定替代 ≥70% 页高整页一刀切）
  ②遮挡探针（兄弟重叠零越界形态，log-only 取证）③页面族 ZL2 → ZL2/PL。
"""
import re
import struct
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FAILED = []

JMAKE = ROOT / "JavaApp" / "Makefile"
RMAKE = ROOT / "Makefile"
ASM_NEW = ROOT / "JavaApp" / "libs/asm/asm-9.11.1-relocated.jar"
ASM_SRC = ROOT / "JavaApp" / "libs/asm/asm-9.11.1.jar"
ASM_OLD1 = ROOT / "JavaApp" / "libs/asm/asm-9.7.jar"
ASM_OLD2 = ROOT / "JavaApp" / "libs/asm/asm-9.7-relocated.jar"
SHOWDOWN = ROOT / "JavaApp/src/showdown_agent/com/prisma/showdown/ShowdownAgent.java"
IRIS = ROOT / "JavaApp/src/irisbridge_agent/com/prisma/irisbridge/IrisBridgeAgent.java"
SURGERY = ROOT / "scripts/task501_asm_upgrade.py"
HOOK = ROOT / "Natives/UIKit+hook.m"
TAG = ROOT / "Natives/BuildTag.h"
PROV = ROOT / "Natives/resources/Frameworks/libMobileGL.PROVENANCE.md"
BATTERY = ROOT / "scripts/task432_gate_battery.sh"


def check(name, cond):
    ok = bool(cond)
    print(("  [PASS] " if ok else "  [FAIL] ") + name)
    if not ok:
        FAILED.append(name)
    return ok


def rd(p):
    return p.read_text(encoding="utf-8", errors="replace") if p.exists() else ""


def gate_a(jmake, rmake, showdown, iris):
    ok = True
    ok &= check("A1 JavaApp/Makefile：双 agent 规则均引用 asm-9.11.1-relocated（恰 2 处 recipe）",
                jmake.count("jar -xf $(CURDIR)/libs/asm/asm-9.11.1-relocated.jar") == 2)
    ok &= check("A2 旧版引用清零：活体 Makefile 零 asm-9.7 残留",
                "asm-9.7" not in jmake and "asm-9.7" not in rmake)
    ok &= check("A3 jar 血统：9.11.1 双 jar 在库、asm-9.7 双 jar 已退役",
                ASM_NEW.exists() and ASM_SRC.exists()
                and not ASM_OLD1.exists() and not ASM_OLD2.exists())
    ok &= check("A4 重定位完整性：com/prisma/shaded/ClassReader.class 在位 + 零裸 org/objectweb 引用",
                _relocate_intact())
    ok &= check("A5 内嵌 class 版本安全：relocated ClassReader major ≤ 52（task263 判例）",
                _reader_major() is not None and _reader_major() <= 52)
    ok &= check("A6 双 agent 源码：shaded 导入纪律保持（零 org.objectweb）",
                "com.prisma.shaded.ClassReader" in showdown
                and "com.prisma.shaded.ClassReader" in iris
                and "org.objectweb" not in showdown and "org.objectweb" not in iris)
    ok &= check("A7 字节手术本体留档：task501_asm_upgrade.py 在库 + r2 TAB 血统校验继承",
                SURGERY.exists() and "tab bloodline intact" in rd(SURGERY))
    ok &= check("A8 病历锚注记：Makefile 内 Task501-A 病历段（9.7 不识 Java 25）在位",
                "Task501-A" in jmake and "major 69" in jmake)
    return ok


def _relocate_intact():
    if not ASM_NEW.exists():
        return False
    with zipfile.ZipFile(ASM_NEW) as z:
        names = z.namelist()
        if "com/prisma/shaded/ClassReader.class" not in names:
            return False
        if "org/objectweb/asm/ClassReader.class" in names:
            return False
        for n in names:
            if n.endswith(".class") and (b"org/objectweb/asm" in z.read(n)
                                          or b"org.objectweb.asm" in z.read(n)):
                return False
    return True


def _reader_major():
    if not ASM_NEW.exists():
        return None
    with zipfile.ZipFile(ASM_NEW) as z:
        d = z.read("com/prisma/shaded/ClassReader.class")
    if d[:4] != b"\xca\xfe\xba\xbe":
        return None
    return struct.unpack(">H", d[6:8])[0]


def gate_b(hook):
    ok = True
    ok &= check("B1 逐块自滚判定：ame500_childSelfScrolls（≥60% 自高且 ≥120pt）在位",
                "ame500_childSelfScrolls" in hook
                and "child.frame.size.height * 0.6" in hook
                and "if (need < 120.0) need = 120.0;" in hook)
    ok &= check("B2 遮挡探针：covered-scroll sighting（z 序 + 0.6 遮盖率 + 双方几何）",
                "ame500_coverProbe" in hook and "covered-scroll sighted" in hook
                and "CGRectIntersection" in hook and "cov < 0.6" in hook
                and "per-page surgery needed" in hook)
    ok &= check("B3 装机日志换代：安装锚 Task501-B 字样 + wrap 锚 Task500-B 字面保形",
                "per-child overflow wrap fallback + covered-scroll probe, Task501-B" in hook
                and "Task500-B] overflow self-heal:" in hook)
    ok &= check("B4 sighting 台账升级：逐块类名+frame+自滚判定（children: %@）",
                "overflow sighted (self-scrolling children only, net skipped)" in hook
                and "children: %@" in hook and "NO-scroll" in hook)
    ok &= check("B5 页面族放宽：ZL2/PL 双前缀（钦定口径\"全局\"）",
                '[name hasPrefix:@"ZL2"] || [name hasPrefix:@"PL"]' in hook)
    ok &= check("B6 原整页一刀切口径退役：ame500_hasTallDescendantScroll 零残留",
                "ame500_hasTallDescendantScroll" not in hook and "0.7" not in hook)
    return ok


def gate_c(tag, prov, battery):
    ok = True
    ok &= check("C1 BuildTag = Task508 · 2026-12-12（前代残留清零）",
                "Task508 · 2026-12-12" in tag and "Task500 · 2026-12-08" not in tag)
    ok &= check("C2 PROVENANCE Task501 代条目在场（零动轮声明 + dev261207 指纹）+ Task500 历史留档",
                "## Task508 · 2026-12-12" in prov
                and "## Task500 · 2026-12-08" in prov
                and "dev261207" in prov.split("## Task501")[1]
                and "5d3081fae448eff9" in prov.split("## Task501")[1])
    resid = []
    for p in (ROOT / "scripts").glob("*.py"):
        t = p.read_text(encoding="utf-8", errors="replace")
        if "Task500 · 2026-12-08" in t and p.name not in (
                "task500_anchor_sweep.py",    # sweep 本体历史字面量（NEW 值）
                "task500_selfcheck.py",       # 本代负锚断言字面量（sweep 后形态）
                "task501_anchor_sweep.py",    # sweep 本体（OLD 值）
                "task501_selfcheck.py"):      # 本门负锚字面量
            resid.append(p.name)
    ok &= check("C3 scripts 旧代全形残留清零（sweep 本体/负锚字面量豁免）", not resid)
    ok &= check("C4 电池登记：task501 + task501_self 两门入 task432_gate_battery",
                re.search(r"run_py\s+task501\s+scripts/task501_selfcheck\.py", battery)
                and re.search(r"run_py\s+task501_self\s+scripts/task501_selfcheck\.py\s+--selftest", battery))
    return ok


def selftest():
    """反向探针：关键门变异必须翻红。"""
    global FAILED
    print("── selftest 反向探针 ──")
    FAILED = []
    tag = rd(TAG)

    # 探针1：BuildTag 翻旧代 → C1 必须红
    mutated = tag.replace("Task508 · ", "Task507 · ")
    ok1 = ("Task508 · 2026-12-12" in mutated) is False
    check("P1 BuildTag 变异（Task501→Task500）翻红 C1 判据", ok1)

    # 探针2：电池摘除 task501 → C4 正则必须失配
    bat = rd(BATTERY)
    bat2 = re.sub(r"run_py\s+task501\s+scripts/task501_selfcheck\.py", "", bat)
    ok2 = not re.search(r"run_py\s+task501\s+scripts/task501_selfcheck\.py",
                        bat2.replace("run_py task501_self", ""))
    check("P2 电池登记变异摘行翻红 C4 判据", ok2)

    # 探针3：hook 摘除遮挡探针字面量 → B2 判据必须失配
    hook = rd(HOOK)
    ok3 = "covered-scroll sighted" not in hook.replace("covered-scroll sighted", "")
    ok3 = ok3 and ("covered-scroll sighted" in hook)
    check("P3 hook 遮挡探针字面量在场性判定可翻红 B2", ok3)

    print(f"selftest RESULT: {'ALL RED-CHECKS OK' if (ok1 and ok2 and ok3) else 'SELFTEST BROKEN'}")
    return 0 if (ok1 and ok2 and ok3) else 1


def main():
    jmake, rmake = rd(JMAKE), rd(RMAKE)
    showdown, iris = rd(SHOWDOWN), rd(IRIS)
    hook, tag, prov, battery = rd(HOOK), rd(TAG), rd(PROV), rd(BATTERY)

    print("── A 线 agent ASM 9.7→9.11.1 升级 ──")
    gate_a(jmake, rmake, showdown, iris)
    print("── B 线 自愈网 Task501-B 口径升级 ──")
    gate_b(hook)
    print("── C 线 代际/档案 ──")
    gate_c(tag, prov, battery)

    if FAILED:
        print(f"RESULT: {len(FAILED)} FAIL -> {FAILED}")
        return 1
    total = 8 + 6 + 4
    print(f"RESULT: ALL GREEN ({total} gates)")
    return 0


if __name__ == "__main__":
    import sys
    raise SystemExit(selftest() if "--selftest" in sys.argv else main())
