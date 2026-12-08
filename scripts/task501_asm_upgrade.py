#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task501-A：双 agent 内嵌 ASM 9.7 → 9.11.1 升级（python 字节手术，家法执法）。

病历（用户 latestlog mclo.gs/Seg1BMv，L681 实锚）：
  [Task500-A] iris bridge FAILED for com/mojang/renderpearl/api/textures/GpuTexture
  (original bytes kept): java.lang.IllegalArgumentException:
  Unsupported class file major version 69
  → ASM 9.7 仅支持到 Java 23（major 67）；MC 26.3 类文件 = Java 25（major 69）
  → transformer 解析当场拒绝 → 桥未注入 → PW2Cduc 病历 NoSuchMethodError
  ('int com.mojang.renderpearl.api.textures.GpuTexture.iris$getGlId()') 全文回归。
  ASM 自 9.8 起支持 Java 25（asm.ow2.io/versions.html 判例：9.8 = new
  Opcodes.V25 constant for Java 25）；本轮取 9.11.1（2026-10-17 当前最新，
  支持到 Java 28，class major 69 覆盖有余量）。
  showdown_agent（Task263）同吃同款 ClassReader(classfileBuffer) 路径，同轮升级。

手法：r2 家法（task500r2_makefile_tabs.py 留档）——Makefile 一律 python 字节
手术、Edit 工具禁用于 Makefile；recipe 行 \t 原字节保形，替换对全部等长无关
（jar 文件名行非 recipe 语义面，纯字面替换）。
"""
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MK = ROOT / "JavaApp" / "Makefile"

# ① jar 引用行 ×2（irisbridge 规则 + showdown 规则）
OLD_JAR = "libs/asm/asm-9.7-relocated.jar"
NEW_JAR = "libs/asm/asm-9.11.1-relocated.jar"

# ② showdown 注记段（版本与病历换代）
OLD_SHOWDOWN_COMMENT = (
    "# 磁盘文件不动；无 Cobblemon 会话零影响。ASM 9.7（class major 49）内嵌自\n"
    "# src/libs/asm/asm-9.7-relocated.jar，agent 类本体按 javac(BOOTJDK) 默认 target 输出，"
)
NEW_SHOWDOWN_COMMENT = (
    "# 磁盘文件不动；无 Cobblemon 会话零影响。ASM 9.11.1（class major 49）内嵌自\n"
    "# src/libs/asm/asm-9.11.1-relocated.jar，agent 类本体按 javac(BOOTJDK) 默认 target 输出，"
)

# ③ irisbridge 注记段（Task500-A 块内 ASM 9.7 描述换代 + Task501 病历注记）
OLD_IB_COMMENT = (
    "# ASM 9.7 relocated 内嵌（com/prisma/shaded，与 showdown 同款——裸\n"
    "# org/objectweb/asm 会触发 Fabric Knot \"duplicate ASM\" 拒启，\n"
    "# Task263 判例），manifest 双键（Premain-Class/Agent-Class）。"
)
NEW_IB_COMMENT = (
    "# ASM 9.11.1 relocated 内嵌（com/prisma/shaded，与 showdown 同款——裸\n"
    "# org/objectweb/asm 会触发 Fabric Knot \"duplicate ASM\" 拒启，\n"
    "# Task263 判例），manifest 双键（Premain-Class/Agent-Class）。\n"
    "# ★Task501-A：9.7 → 9.11.1——9.7 不识 Java 25（major 69）类文件，MC 26.3\n"
    "# 会话 transform 当场 IllegalArgumentException（Seg1BMv L681 实锚）→\n"
    "# 桥未注入 NoSuchMethodError 回归；ASM 9.8 起支持 V25，取 9.11.1（至 Java 28）。"
)


def main():
    t = MK.read_text(encoding="utf-8")
    # ① 先换注记段（各含一处 asm-9.7-relocated 字面量，先消耗掉）
    assert t.count(OLD_SHOWDOWN_COMMENT) == 1, "showdown comment anchor missing"
    t = t.replace(OLD_SHOWDOWN_COMMENT, NEW_SHOWDOWN_COMMENT)
    assert t.count(OLD_IB_COMMENT) == 1, "irisbridge comment anchor missing"
    t = t.replace(OLD_IB_COMMENT, NEW_IB_COMMENT)
    # ② 剩余 jar 引用行 = 恰两条 recipe（irisbridge + showdown）
    n_jar = t.count(OLD_JAR)
    assert n_jar == 2, f"jar ref hits={n_jar} (expect 2)"
    t = t.replace(OLD_JAR, NEW_JAR)
    MK.write_bytes(t.encode("utf-8"))
    print("  JavaApp/Makefile: jar refs x2 + 2 comment blocks re-applied (byte surgery)")

    # 自校验：TAB 血统不动（r2 判例执法）——diff 对 4f91d6fb 基线的 recipe 行
    # 不得出现 tab→8 空格损坏对
    d = subprocess.run(
        ["git", "diff", "4f91d6fb", "--", "JavaApp/Makefile"],
        cwd=ROOT, capture_output=True, text=True).stdout
    minus = [l for l in d.splitlines() if l.startswith("-") and not l.startswith("---")]
    plus = [l for l in d.splitlines() if l.startswith("+") and not l.startswith("+++")]
    damage = [l for l in minus if l.startswith("-\t") and
              ("+" + l[1:].replace("\t", "        ")) in plus]
    assert not damage, f"tab damage pairs: {len(damage)}"
    print("  verify: tab bloodline intact (damage pairs = 0), diff whitelist only")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
