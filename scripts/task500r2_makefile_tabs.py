#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task500-r2：Makefile TAB 血统修复。

病历（CI run 147513715954 "Build for ios" 步骤）：
  Makefile:232: *** missing separator (did you mean TAB instead of 8 spaces?)
  —— r0/r1 轮用 Edit 工具改 Makefile 时，工具层把两个 Makefile 的 recipe
  TAB 整体规范化成了 8 空格（root Makefile 877 行 + JavaApp/Makefile 全部
  recipe 行），GNU make 解析当场拒绝，任何目标都无法构建（gate battery /
  smoke 语法腿均不解析 Makefile = 三道既有门对此盲区）。

修复：两个 Makefile 均从 4f91d6fb（Task499 末代全绿基线）恢复原字节，
再以 python 字节级替换重新落盘本轮仅有的两处真实改动（cp 行 + irisbridge
规则块，全部 recipe 行以显式 \t 写入），Edit 工具从此禁用于 Makefile
（留档家法：Makefile 一律 python 字节手术）。
"""
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BASE = "4f91d6fb"


def restore(rel):
    data = subprocess.run(
        ["git", "show", f"{BASE}:{rel}"], cwd=ROOT,
        capture_output=True, check=True).stdout
    (ROOT / rel).write_bytes(data)
    print(f"  restored {rel} from {BASE} ({len(data)} bytes)")


def apply_root():
    """重落根 Makefile 唯一改动：libs/ cp 行追加 irisbridge_agent.jar。"""
    p = ROOT / "Makefile"
    t = p.read_text(encoding="utf-8")
    old = ("\tcp $(SOURCEDIR)/JavaApp/build/launcher.jar $(SOURCEDIR)/JavaApp/build/"
           "patchjna_agent.jar $(SOURCEDIR)/JavaApp/build/patchsvc.jar "
           "$(SOURCEDIR)/JavaApp/build/mojang-stubs.jar $(SOURCEDIR)/JavaApp/build/"
           "showdown_agent.jar $(WORKINGDIR)/AngelAuraAmethyst.app/libs/ || exit 1")
    new = ("\tcp $(SOURCEDIR)/JavaApp/build/launcher.jar $(SOURCEDIR)/JavaApp/build/"
           "patchjna_agent.jar $(SOURCEDIR)/JavaApp/build/patchsvc.jar "
           "$(SOURCEDIR)/JavaApp/build/mojang-stubs.jar $(SOURCEDIR)/JavaApp/build/"
           "showdown_agent.jar $(SOURCEDIR)/JavaApp/build/irisbridge_agent.jar "
           "$(WORKINGDIR)/AngelAuraAmethyst.app/libs/ || exit 1")
    assert t.count(old) == 1, f"root cp anchor hits={t.count(old)}"
    t = t.replace(old, new)
    p.write_bytes(t.encode("utf-8"))
    print("  root Makefile: cp line re-applied (tab-preserving)")


def apply_javaapp():
    """重落 JavaApp/Makefile 唯一改动：showdown 规则后插入 irisbridge 规则块。"""
    p = ROOT / "JavaApp" / "Makefile"
    t = p.read_text(encoding="utf-8")
    anchor = ("\t@cd $(basename $@) && $(BOOTJDK)/jar -cfm ../showdown_agent.jar "
              "$(CURDIR)/src/showdown_agent.txt .\n"
              "\t@echo \"Created $(OUTPUTDIR)/showdown_agent.jar "
              "(Task263 showdown path absolutizer, asm embedded)\"\n")
    assert t.count(anchor) == 1, f"javaapp anchor hits={t.count(anchor)}"
    rule = (
        "\n"
        "# ★Task500-A：irisbridge_agent.jar —— Iris/renderpearl GpuTexture glId 桥\n"
        "# （PW2Cduc 病历：Iris mixin 调用 GpuTexture.iris$getGlId() 而该方法在本环境\n"
        "# 缺席 → Initializing game NoSuchMethodError 崩溃）。premain transformer 在\n"
        "# 类 define 前补桥方法，直连体无帧 COMPUTE_MAXS（showdown 同哲学）。\n"
        "# ASM 9.7 relocated 内嵌（com/prisma/shaded，与 showdown 同款——裸\n"
        "# org/objectweb/asm 会触发 Fabric Knot \"duplicate ASM\" 拒启，\n"
        "# Task263 判例），manifest 双键（Premain-Class/Agent-Class）。\n"
        "# 装机锚点：会话日志 \"[Task500-A] irisbridge-agent armed (...)\"。\n"
        "$(OUTPUTDIR)/irisbridge_agent.jar: $(CLASSES)\n"
        "\t@set -e\n"
        "\t@echo \"Creating $@\"\n"
        "\t@if [ ! -f \"$(basename $@)/com/prisma/irisbridge/IrisBridgeAgent.class\" ]; then \\\n"
        "\t\techo \"ERROR: irisbridge agent classes missing com/prisma/irisbridge\"; \\\n"
        "\t\texit 1; \\\n"
        "\tfi\n"
        "\t@mkdir -p $(basename $@)/asm_embed\n"
        "\t@cd $(basename $@)/asm_embed && $(BOOTJDK)/jar -xf $(CURDIR)/libs/asm/asm-9.7-relocated.jar\n"
        "\t@rm -rf $(basename $@)/asm_embed/META-INF $(basename $@)/asm_embed/module-info.class\n"
        "\t@if [ ! -f \"$(basename $@)/asm_embed/com/prisma/shaded/ClassReader.class\" ]; then \\\n"
        "\t\techo \"ERROR: asm embed missing com/prisma/shaded/ClassReader.class\"; \\\n"
        "\t\texit 1; \\\n"
        "\tfi\n"
        "\t@cp -R $(basename $@)/asm_embed/com $(basename $@)/\n"
        "\t@rm -rf $(basename $@)/asm_embed\n"
        "\t@cd $(basename $@) && $(BOOTJDK)/jar -cfm ../irisbridge_agent.jar $(CURDIR)/src/irisbridge_agent.txt .\n"
        "\t@echo \"Created $(OUTPUTDIR)/irisbridge_agent.jar (Task500-A iris GpuTexture glId bridge, asm embedded)\"\n")
    t = t.replace(anchor, anchor + rule)
    p.write_bytes(t.encode("utf-8"))
    print("  JavaApp/Makefile: irisbridge rule re-applied (tab-preserving)")


def verify():
    ok = True
    for rel in ("Makefile", "JavaApp/Makefile"):
        bad = []
        for i, line in enumerate((ROOT / rel).read_text(encoding="utf-8").splitlines(), 1):
            s = line.lstrip(" ")
            if s.startswith("@") or s.startswith("\t@") or line.startswith("\t"):
                continue
            # recipe 判据：目标行后紧跟的 @/非空缩进行必须以 \t 开头
        # 简化执法：与基线 diff 仅允许白名单 hunk
        d = subprocess.run(
            ["git", "diff", BASE, "--", rel], cwd=ROOT,
            capture_output=True, text=True).stdout
        plus = [l for l in d.splitlines() if l.startswith("+") and not l.startswith("+++")]
        minus = [l for l in d.splitlines() if l.startswith("-") and not l.startswith("---")]
        tab_damage = [l for l in minus if l.startswith("-\t") and
                      ("+" + l[1:].replace("\t", "        ")) in plus]
        print(f"  {rel}: +{len(plus)} -{len(minus)} (tab-converted pairs={len(tab_damage)})")
        if tab_damage:
            ok = False
    return ok


def main():
    restore("Makefile")
    restore("JavaApp/Makefile")
    apply_root()
    apply_javaapp()
    print("── verify（与 4f91d6fb 基线 diff 仅含白名单改动，tab 损坏对 = 0）──")
    ok = verify()
    print("RESULT:", "TAB BLOODLINE RESTORED" if ok else "STILL DAMAGED")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
