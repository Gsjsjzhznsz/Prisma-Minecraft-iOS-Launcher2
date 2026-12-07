#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task493 收尾 i18n 三修：
1) zh 系三表（zh-Hans/zh-Hant/zh-CN）的 ame493.osmesa.fallback 两键换中文
   （前一轮脚本 skip 语义让 zh 表落了英文基准，违背脚本自身注释意图）；
2) en/zh-CN/zh-Hans/zh-Hant 四表残留的 ai.instance 三键（Task483 四基表
   漏网，task484_selfcheck B11 残留表数=4 实锚）整行摘除——AiInstanceCreator
   整类已随 Task484 根修C 删除，键零消费，退役即物理删除判例；
3) 全表行数/键数守恒打印，供 task191 复核。
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "Natives" / "resources"

ZH_FIX = {
    "zh-Hans": ("渲染器已自动回退",
                "Zink 插件加载失败，本次启动已自动回退到内置 MobileGL 渲染器。"),
    "zh-Hant": ("渲染器已自動回退",
                "Zink 外掛載入失敗，本次啟動已自動回退到內建 MobileGL 渲染器。"),
    "zh-CN": ("渲染器已自动回退",
              "Zink 插件加载失败，本次启动已自动回退到内置 MobileGL 渲染器。"),
}
DEAD_KEYS = ("ai.instance.single_root_rejected",
             "ai.instance.param_name_required",
             "ai.instance.name_invalid")


def main():
    zh_fixed, dead_removed = [], []
    for table in sorted(RES.glob("*/Localizable.strings")):
        lp = table.parent.name.replace(".lproj", "")
        text = table.read_text(encoding="utf-8")
        orig = text

        # 1) zh 系 ame493 两键换中文
        if lp in ZH_FIX:
            title, body = ZH_FIX[lp]
            t2 = re.sub(r'"ame493\.osmesa\.fallback\.title" = "[^"]*";',
                        f'"ame493.osmesa.fallback.title" = "{title}";', text)
            t2 = re.sub(r'"ame493\.osmesa\.fallback\.body" = "[^"]*";',
                        f'"ame493.osmesa.fallback.body" = "{body}";', t2)
            if t2 != text:
                zh_fixed.append(lp)
            text = t2

        # 2) ai.instance 三键整行摘除（含尾随换行）
        lines = text.splitlines(keepends=True)
        kept = [ln for ln in lines if not any(f'"{k}"' in ln for k in DEAD_KEYS)]
        if len(kept) != len(lines):
            dead_removed.append((lp, len(lines) - len(kept)))
            text = "".join(kept)

        if text != orig:
            table.write_text(text, encoding="utf-8")

    print(f"zh ame493 换中文: {zh_fixed}")
    print(f"ai.instance 死键摘除: {dead_removed}")
    # 复核
    bad = []
    for table in sorted(RES.glob("*/Localizable.strings")):
        s = table.read_text(encoding="utf-8")
        if any(f'"{k}"' in s for k in DEAD_KEYS):
            bad.append(table.parent.name)
        for k in ("ame493.osmesa.fallback.title", "ame493.osmesa.fallback.body"):
            if f'"{k}"' not in s:
                bad.append(f"{table.parent.name} MISSING {k}")
    zh_expect = {lp: ZH_FIX[lp][0] for lp in ZH_FIX}
    zh_ok = all(zh_expect[lp] in (RES / f"{lp}.lproj/Localizable.strings").read_text(encoding="utf-8")
                for lp in ZH_FIX)
    print(f"复核: 残留/缺失={bad if bad else '零'} zh中文={zh_ok}")
    assert not bad and zh_ok, "i18n 收尾未达成"
    print("task493_i18n_finalize ALL GREEN")


if __name__ == "__main__":
    main()
