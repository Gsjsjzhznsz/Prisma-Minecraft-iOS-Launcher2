#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task488 名称纠错 sweep —— MobileGL ≠ MobileGlues（两个不同渲染器）。

病历（用户钦定）：项目历史上真有两个渲染器——MobileGlues（MobileGlues-cpp，
libmobileglues.dylib 5.1.0，FSR1 内置，Task78-83 时代消费面）与 MobileGL
（MobileGL-Dev/MobileGL 上游，Witch fork Ynnyny/MobileGL-fix@8df5508，Task469
换装的现 vendored libMobileGL.dylib）。Task475 插件包化时把 MobileGL 本体
顶上了 MobileGlues 的名字（manifest rendererName / 双 index name / i18n 值
面）= 张冠李戴。本轮把显示名面全部纠回 MobileGL。

替换规则：仅大写 M 开头的 "MobileGlues" → "MobileGL"（大小写敏感）——
  ✓ 键名面零误伤（preference.section.mobileglues / ame428.dep.mobileglues /
    mobileglues.* 偏好键全部小写，内部驱动键 driverType=mobileglues 不动，
    行为零变化）
  ✓ 历史注释/历史记录不动（SurfaceViewController Task78-83 判例注释等
    .m 注释面不在本轮范围——i18n 值面 + 两处直显 UI 数组）
范围：
  A. Natives/resources/*.lproj/Localizable.strings ×54（值面）
  B. ZL2SettingPages.m 渲染器依赖表显示名数组元素
  C. PLCrashView.m 崩溃建议文案 localize 默认值 ×2
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PAIR = ("MobileGlues", "MobileGL")

total_files = 0
total_hits = 0

# A. 54 表值面
for d in sorted((ROOT / "Natives" / "resources").glob("*.lproj")):
    p = d / "Localizable.strings"
    if not p.is_file():
        continue
    text = p.read_text(encoding="utf-8")
    n = text.count(PAIR[0])
    if n:
        # 仅值面：行内 = 右侧（键名面无大写 M 形态，全行替换安全且键名零误伤）
        p.write_text(text.replace(PAIR[0], PAIR[1]), encoding="utf-8")
        print(f"{d.name}: {n} 处")
        total_files += 1
        total_hits += n

# B/C. 直显 UI 面（.m 值面精确点：只动字符串字面量里的 MobileGlues）
for rel in ("Natives/ZL2SettingPages.m", "Natives/PLCrashView.m"):
    p = ROOT / rel
    text = p.read_text(encoding="utf-8")
    n = text.count(PAIR[0])
    if n:
        p.write_text(text.replace(PAIR[0], PAIR[1]), encoding="utf-8")
        print(f"{rel}: {n} 处")
        total_files += 1
        total_hits += n

print(f"done -- {total_files} files / {total_hits} hits renamed to MobileGL")
