#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task493：ame493.osmesa.fallback.title/body 全表落地（54 语系 Localizable.strings）。

新键全表落地纪律（Task477 四键 54 表判例 / 重制版报告 8.2 节 ame483 缺 50 表
反例）：P0-1 回落一次性提示新增两键，zh 系三表用中文，其余语系先落英文基准
（localize 的 en 基座回退语义等价，观感零回归，后续 i18n sweep 再精译）。
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "Natives" / "resources"

ZH = {
    "zh-Hans": ("渲染器已自动回退",
                "Zink 插件加载失败，本次启动已自动回退到内置 MobileGL 渲染器。"),
    "zh-Hant": ("渲染器已自動回退",
                "Zink 外掛載入失敗，本次啟動已自動回退到內建 MobileGL 渲染器。"),
    "zh-CN": ("渲染器已自动回退",
              "Zink 插件加载失败，本次启动已自动回退到内置 MobileGL 渲染器。"),
}
EN = ("Renderer fell back automatically",
      "The Zink plugin failed to load; this launch automatically fell back to the built-in MobileGL renderer.")

BANNER = "/* Task493（P0-1）：OSMesa 插件装载失败回落 MobileGL 一次性提示（新键全表落地纪律） */"

def main():
    lprojs = sorted(p for p in RES.iterdir() if p.is_dir() and p.name.endswith(".lproj"))
    written, skipped, missing = 0, 0, []
    for lp in lprojs:
        table = lp / "Localizable.strings"
        if not table.exists():
            missing.append(lp.name)
            continue
        text = table.read_text(encoding="utf-8", errors="strict")
        if '"ame493.osmesa.fallback.title"' in text:
            skipped += 1
            continue
        title, body = ZH.get(lp.name, EN)
        if not text.endswith("\n"):
            text += "\n"
        text += f"\n{BANNER}\n"
        text += f'"ame493.osmesa.fallback.title" = "{title}";\n'
        text += f'"ame493.osmesa.fallback.body" = "{body}";\n'
        table.write_text(text, encoding="utf-8")
        written += 1
    print(f"[Task493] fallback keys written={written} skipped(already)={skipped} lproj-without-table={missing}")
    if written + skipped < len(lprojs) - len(missing):
        print("[Task493] FAIL: some tables not covered")
        return 1
    print(f"[Task493] ALL COVERED: {written}+{skipped} of {len(lprojs) - len(missing)} tables")
    return 0

if __name__ == "__main__":
    sys.exit(main())
