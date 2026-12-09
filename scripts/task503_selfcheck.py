#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""★Task503 自检 —— A: AmeTelemetry 匿名遥测模块（令牌 containment / 白名单纪律 /
发送闸门 / 匿名面） / B: 开关双面接线（注册/欢迎页/设置页/启动链） /
C: i18n + 公告 + 代际档案。

病历（用户指令原文）：「最后再检查一下（特别是国际化语言支持，越南语等也挺重要的）。
我们发2代1.0正式版，并调整1代公告，双语提示2代正式发布。还有搞一个匿名信息收集系统，
记得在欢迎界面和设置要搞个关闭选项，但是默认开启，我们要匿名收集设置项，还有环境还有
语言，还有各种崩溃记录，通过IndieFeedback」。

匿名红线（本轮执法核心）：随机 UUID 匿名 ID + 设置项白名单采集（无枚举无泛扫）+
路径消毒（POJAV_HOME 打码）+ hs_err 只出站 CrashAnalyzer 结构化摘要（原文不出站）
+ 令牌单文件 containment（ift_f77e 令牌前缀段全仓唯一 AmeTelemetry.m）+ 发送前闸门
（用户随时关 = 停发 + 队列清空）。
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FAILED = []

TEL = ROOT / "Natives/AmeTelemetry.m"
TELH = ROOT / "Natives/AmeTelemetry.h"
CMAKE = ROOT / "Natives/CMakeLists.txt"
PLPREF = ROOT / "Natives/PLPreferences.m"
WELCOME = ROOT / "Natives/WelcomeViewController.m"
SETTING = ROOT / "Natives/ZL2SettingPages.m"
MAINM = ROOT / "Natives/main.m"
TAG = ROOT / "Natives/BuildTag.h"
BATTERY = ROOT / "scripts/task432_gate_battery.sh"
ANN_ROOT = ROOT / "announcements.json"
ANN_SITE = ROOT / "website/src/data/announcements.json"
RES = ROOT / "Natives/resources"


def check(name, cond):
    ok = bool(cond)
    print(("  [PASS] " if ok else "  [FAIL] ") + name)
    if not ok:
        FAILED.append(name)
    return ok


def rd(p):
    return p.read_text(encoding="utf-8", errors="replace") if p.exists() else ""


def gate_a(tel, telh, cmake):
    ok = True
    ok &= check("A1 模块三件套：AmeTelemetry.h/.m 落盘 + CMakeLists 注册行在位",
                tel and telh and "  AmeTelemetry.m" in cmake)
    # 令牌 containment：ift_f77e 令牌前缀段全仓唯一 AmeTelemetry.m（防泄漏 worklog/公告/脚本；
    #   probe 取 8 字符防第三方源码 shift_/softfloat 类 4 字符子串撞车）
    leak = []
    token_probe = "ift_f77e"
    for p in ROOT.rglob("*"):
        rel = str(p.relative_to(ROOT))
        if ".git/" in rel or rel.startswith("work/"):
            continue
        if p.is_file() and rel != "Natives/AmeTelemetry.m" and not rel.startswith(
                "scripts/task503_selfcheck.py") and not rel.endswith(
                "scripts/task503_l10n_append.py") and not rel.endswith(
                "scripts/task503_announce.py") and not rel.endswith(
                "scripts/task504_selfcheck.py") and not rel.endswith(
                "scripts/task504_anchor_sweep.py"):
            try:
                if p.stat().st_size < 4_000_000 and token_probe in p.read_text(
                        encoding="utf-8", errors="ignore"):
                    leak.append(rel)
            except Exception:
                pass
    ok &= check("A2 令牌 containment：ift_f77e 全仓唯一 AmeTelemetry.m（泄漏面 = 0）",
                token_probe in tel and not leak)
    if leak:
        print(f"         leak: {leak}")
    ok &= check("A3 服务契约位：端点常量 + Bearer/X-IndieFeedback-Token 双头",
                "kAme503Endpoint" in tel and "https://feedback.mysv.dpdns.org/ingest" in tel
                and "Bearer " in tel and "X-IndieFeedback-Token" in tel)
    ok &= check("A4 白名单纪律：NumKeys/StrKeys 常量在位 + 无枚举无泛扫（零 ame366/curseforge/accounts）",
                "kAme503NumKeys" in tel and "kAme503StrKeys" in tel
                and "ame366" not in tel and "curseforge" not in tel.lower()
                and '"accounts"' not in tel)
    ok &= check("A5 发送前闸门：isEnabled 定义 + postJSON 首行读键 + 关闭态 purge 队列（consent 消费 ≥2）",
                "ame503_isEnabled" in tel and tel.count("ame503_isEnabled") >= 3
                and "[AmeTelemetry ame503_isEnabled]" in tel
                and "ame503_purgeQueue" in tel
                and "if (![AmeTelemetry ame503_isEnabled]) return NO;" in tel)
    ok &= check("A6 匿名面：随机 UUID 匿名 ID + POJAV_HOME 路径消毒",
                "NSUUID UUID].UUIDString" in tel and "ame503_sanitize" in tel
                and 'withString:@"~"' in tel)
    ok &= check("A7 崩溃回填：hs_err 结构化摘要（CrashAnalyzer，原文不出站）+ fatal_trace 增量偏移",
                "analyzeHsErrFile" in tel and "kind\"] = @\"hs_err\"" in tel
                and "kAme503FatalUD" in tel and "kAme503HsErrUD" in tel)
    return ok


def gate_b(plpref, welcome, setting, mainm, tel):
    ok = True
    ok &= check("B1 PLPreferences 注册：telemetry_enabled 默认 @YES + Task503 注记锚",
                '@"telemetry_enabled": @YES' in plpref and "Task503" in plpref)
    ok &= check("B2 欢迎完成页开关卡：UISwitch + addTarget + live persist + 回读校验锚",
                "ame503_sw" in welcome and "ame503_telemetryToggled" in welcome
                and 'setPrefBool(@"general.telemetry_enabled", sw.isOn)' in welcome
                and "readback OK" in welcome and "UIControlEventValueChanged" in welcome)
    ok &= check("B3 设置页隐私与诊断组：开关行 + 同键读写 + readback + 双 localize 键",
                "ame503_telGroup" in setting and "ame503_telRow" in setting
                and 'localize(@"ame503.telemetry.title"' in setting
                and 'localize(@"ame503.telemetry.settings.detail"' in setting
                and 'localize(@"ame503.telemetry.group"' in setting
                and 'setPrefBool(ame503_telKey, on)' in setting
                and "readback OK" in setting)
    ok &= check("B4 main.m 启动链：import + bootstrap 在 init_hookUIKitConstructor 之后",
                '#import "AmeTelemetry.h"' in mainm
                and "[AmeTelemetry ame503_bootstrap];" in mainm
                and mainm.find("init_hookUIKitConstructor();") <
                mainm.find("[AmeTelemetry ame503_bootstrap];"))
    ok &= check("B5 关闭入口双面同键：general.telemetry_enabled 在欢迎页/设置页/遥测模块三面对齐",
                welcome.count('@"general.telemetry_enabled"') >= 2
                and setting.count('@"general.telemetry_enabled"') >= 1
                and 'kAme503PrefKey  = @"general.telemetry_enabled"' in tel)
    return ok


def gate_c(tag, battery, res, ann_root, ann_site):
    ok = True
    ok &= check("C1 i18n 四键 × 五基准表（en/zh-Hans/zh-Hant/zh-CN/vi）全在场",
                all(self_key_in_table(res, lang, key)
                    for lang in ["en", "zh-Hans", "zh-Hant", "zh-CN", "vi"]
                    for key in ["ame503.telemetry.title", "ame503.telemetry.detail",
                                "ame503.telemetry.settings.detail", "ame503.telemetry.group"]))
    ok &= check("C2 公告入库：v1-0-official-2026-12-09 双面（根 announcements.json + website）",
                "v1-0-official-2026-12-09" in ann_root
                and "v1-0-official-2026-12-09" in ann_site)
    ok &= check("C3 代际锚：BuildTag = Task505 · 2026-12-09（旧代负锚清零）",
                'ame415_buildTag = @"Task505 · 2026-12-09"' in tag
                and "Task502 · 2026-12-09" not in tag)
    ok &= check("C4 电池扩行：task503 + task503_self 双行在位",
                "run_py task503     scripts/task503_selfcheck.py" in battery
                and "run_py task503_self scripts/task503_selfcheck.py --selftest" in battery)
    return ok


def self_key_in_table(res, lang, key):
    f = res / f"{lang}.lproj" / "Localizable.strings"
    if not f.exists():
        return False
    text = f.read_text(encoding="utf-8", errors="replace")
    return f'"{key}" = ' in text


def main():
    print("── Gate A：AmeTelemetry 匿名遥测模块 ──")
    gate_a(rd(TEL), rd(TELH), rd(CMAKE))
    print("── Gate B：开关双面接线 ──")
    gate_b(rd(PLPREF), rd(WELCOME), rd(SETTING), rd(MAINM), rd(TEL))
    print("── Gate C：i18n + 公告 + 代际 ──")
    gate_c(rd(TAG), rd(BATTERY), RES, rd(ANN_ROOT), rd(ANN_SITE))

    if FAILED:
        print(f"\ntask503_selfcheck RED —— {len(FAILED)} 门失败: {FAILED}")
        return 1
    print("\ntask503_selfcheck ALL GREEN")
    return 0


# ── selftest 反向探针（mutation 驱动，全必红 ✓）──
def selftest():
    print("── task503 selftest（三探针全必红）──")
    mutations = [
        ("S1 翻代变异（BuildTag Task503 → Task502）→ C3 必红",
         lambda: rd(TAG).replace("Task505 · 2026-12-09", "Task502 · 2026-12-09")),
        ("S2 摘 CMake 注册行 → A1 必红",
         lambda: rd(CMAKE).replace("  AmeTelemetry.m\n", "")),
        ("S3 摘发送前闸门行 → A5 必红",
         lambda: rd(TEL).replace("if (![AmeTelemetry ame503_isEnabled]) return NO;", "")),
    ]
    for name, mut in mutations:
        try:
            mutated = mut()
            if name.startswith("S1"):
                ok = not _c3_single(mutated, rd(BATTERY), RES, rd(ANN_ROOT), rd(ANN_SITE))
            elif name.startswith("S2"):
                ok = not _a1_single(mutated, rd(TELH))
            else:
                ok = not _a5_single(mutated)
            print(("  [PASS] " if ok else "  [FAIL] ") + name)
            if not ok:
                FAILED.append(name)
        except Exception as e:
            print(f"  [FAIL] {name} (exception {e})")
            FAILED.append(name)
    if FAILED:
        print(f"\nselftest RED: {FAILED}")
        return 1
    print("\ntask503 selftest ALL RED-EXPECTED (3 探针)")
    return 0


def _c3_single(tag, battery, res, ann_root, ann_site):
    failed_before = list(FAILED)
    FAILED.clear()
    gate_c(tag, battery, res, ann_root, ann_site)
    mutated_fails = list(FAILED)
    FAILED.clear()
    FAILED.extend(failed_before)
    return len(mutated_fails) == 0


def _a1_single(cmake, telh):
    failed_before = list(FAILED)
    FAILED.clear()
    tel = rd(TEL)
    ok = bool(tel and telh and "  AmeTelemetry.m" in cmake)
    FAILED.extend(failed_before)
    return ok


def _a5_single(tel):
    failed_before = list(FAILED)
    FAILED.clear()
    ok = ("ame503_isEnabled" in tel and "ame503_purgeQueue" in tel
          and "if (![AmeTelemetry ame503_isEnabled]) return NO;" in tel)
    FAILED.extend(failed_before)
    return ok


if __name__ == "__main__":
    import sys
    if "--selftest" in sys.argv:
        raise SystemExit(selftest())
    raise SystemExit(main())
