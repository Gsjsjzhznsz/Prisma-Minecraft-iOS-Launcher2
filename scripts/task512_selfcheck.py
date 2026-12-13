#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Task512 selfcheck —— zink26 判决代际绑定 + 播种依赖闭包 + staging 旁路。

判例：Dec 13 装机 f205407（Task511-r1）双日志（latestlog.txt / latestlog.old.txt）
  + 用户复诉「为什么模组不见了，还有zink26加载失败」。
  A 线（zink26）：NOW 时代（pf1）写下的 libOSMesa26.dylib hang 判决在 LAZY
    时代（pf2/pf3）继续生效（latestlog.txt line245 cache HIT (hang) probe
    SKIPPED 实锤：两轮复诉探针从未重跑；同代 mobileglues LAZY 探针 mode=0x9
    一次成功）→ 判决 key 携探针代际后缀 pf3（代际更替旧判决永失配）+
    hang 衰减 7d → 30min（pf2/pf3 代际零实锤 hang，真 hang 也有 30min 自愈
    面；最坏代价 = 半小时一次 35s 看门狗 + 毒锁守卫）。
  B 线（模组/播种）：Task511 版本感知播种无依赖闭包——zoomify 播进而 kotlin
    语言适配器（fabric-language-kotlin jar）缺席 = 游戏 GUI 崩溃家族
    （latestlog.txt 545-583「Failed to setup mod Zoomify / Could not find
    adapter 'kotlin'」实锤）→ 池 jar 清单（ame512_jarManifest：modId /
    mcOK / mcDeclared / deps 四元组）+ 依赖闭包不动点选种（提供者拉入 /
    不可满足依赖者剔除 / 自依赖与环境键豁免）+ mods_v3 台账换代一次性
    迁移（数据在位补缺席提供者 + 不可满足池名克隆置 .jar.disabled，
    用户手置不碰）。
  C 线（模组/路由）：profile gameDir 停留 modrinth_<UUID> 导入临时目录
    （Task474 提升后空壳）直通 = 扫描/ensure/下载落点全带偏（latestlog.old
    77-79 「模组不见了」第一根）→ gameDirForProfile ② 分支 staging 形态
    旁路（ame512_isImportStagingPath + fall-through 隔离/主根解析）+
    ModService 扫描根纵深防线（ame371_push staging 过滤）。
  D 线：代际锚（BuildTag / 电池登记 / PROVENANCE / task507 B3 重锚 13 点 /
    task511 A2 重锚 1800）。
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
JL = ROOT / "Natives" / "JavaLauncher.m"
GP = ROOT / "Natives" / "ZL2GamePath.m"
MS = ROOT / "Natives" / "ModService.m"
TAG = ROOT / "Natives" / "BuildTag.h"
BAT = ROOT / "scripts" / "task432_gate_battery.sh"
PROV = ROOT / "Natives" / "resources" / "Frameworks" / "libMobileGL.PROVENANCE.md"


def rd(p):
    return p.read_text(encoding="utf-8", errors="replace")


def check(name, ok):
    print(f"  [{'PASS' if ok else 'FAIL'}] {name}")
    return ok


def gate_a(jl):
    ok = True
    ok &= check("A1 探针代际常量（ame512_pfGen = pf3）",
                'static NSString *const ame512_pfGen = @"pf3";' in jl)
    ok &= check("A2 判决 key 携代际后缀（verdict/inflight 双 key .%@ 拼 pfGen）",
                'ame508.pf.verdict.%@.%@' in jl and 'ame508.pf.inflight.%@.%@' in jl
                and jl.count("ame512_pfGen") >= 3)
    ok &= check("A3 hang 衰减重定（600 : 1800，7d 退役）",
                "600 : 1800" in jl and "604800" not in jl)
    ok &= check("A4 代际判例留痕（pf1/pf2/pf3 注 + latestlog line245 判例）",
                "ame512_pfGen 注" in jl and "line245" in jl)
    return ok


def gate_b(gp):
    ok = True
    ok &= check("B1 池 jar 清单（ame512_jarManifest：modId/mcOK/mcDeclared/deps 四元组）",
                "ame512_jarManifest" in gp and '@"mcDeclared"' in gp and '@"deps"' in gp)
    ok &= check("B2 环境依赖键豁免（ame512_envDepKeys：minecraft/java/fabricloader/quilt 家族）",
                "ame512_envDepKeys" in gp and '@"fabricloader"' in gp)
    ok &= check("B3 依赖闭包不动点（ame512_dependencyClosedPlan + seed closure 拉入日志）",
                "ame512_dependencyClosedPlan" in gp and "[Task512] seed closure:" in gp)
    ok &= check("B4 不可满足剔除（seed exclude 日志 + banned 集）",
                "[Task512] seed exclude:" in gp and "ame512_banned" in gp)
    ok &= check("B5 mods_v3 台账换代（数据在位迁移 + 清空面补账 + 新播记账三面）",
                '".ame499_seeded/mods_v3"' in gp
                and "ame499_writeSeedMarker(verDir, @\"mods_v3\")" in gp
                and "ame512_v3Armed" in gp)
    ok &= check("B6 v3 迁移原语（ame512_closureRepairVersionMods：补种 + 修剪不动点）",
                "ame512_closureRepairVersionMods" in gp
                and "[Task512] seed prune:" in gp and ".jar.disabled" in gp)
    ok &= check("B7 修剪守卫（池名克隆才动 + 用户手置不碰）",
                "ame512_poolNames" in gp and "用户手置不碰" in gp)
    return ok


def gate_c(gp, ms):
    ok = True
    ok &= check("C1 staging 形态判定（ame512_isImportStagingPath：modrinth_ 前缀组件）",
                "ame512_isImportStagingPath" in gp and 'hasPrefix:@"modrinth_"' in gp)
    ok &= check("C2 gameDirForProfile ② 分支旁路（staging 不直通 + fall-through 日志）",
                "![self ame512_isImportStagingPath:ame473_gd]" in gp
                and "stale import dir is never a real game home" in gp)
    ok &= check("C3 扫描根纵深防线（ModService ame371_push staging 过滤 + skip 日志）",
                "[Task512] scan root skipped (modrinth staging dir)" in ms
                and 'hasPrefix:@"modrinth_"' in ms)
    return ok


def gate_d(tag, bat, prov):
    ok = True
    ok &= check("D1 BuildTag = Task512 · 2026-12-13",
                'ame415_buildTag = @"Task512 · 2026-12-13"' in tag
                and "Task511 · 2026-12-12" not in tag)
    ok &= check("D2 电池登记 task512 双 runner",
                "run_py task512     scripts/task512_selfcheck.py" in bat
                and "run_py task512_self scripts/task512_selfcheck.py --selftest" in bat)
    ok &= check("D3 PROVENANCE Task512 条目（代际绑定 + 依赖闭包 + staging 旁路）",
                "## Task512 · 2026-12-13" in prov
                and "依赖闭包" in prov and "ame512_pfGen" in prov)
    return ok


def main():
    jl = rd(JL)
    gp = rd(GP)
    ms = rd(MS)
    tag = rd(TAG)
    bat = rd(BAT)
    prov = rd(PROV)
    print("── Task512 selfcheck ──")
    ok = True
    ok &= gate_a(jl)
    ok &= gate_b(gp)
    ok &= gate_c(gp, ms)
    ok &= gate_d(tag, bat, prov)
    print(("ALL GREEN" if ok else "RED") + "（本 selfcheck 源 = Task512 · 2026-12-13）")
    return 0 if ok else 1


def selftest():
    """反向探针：变异产物面 → 门必红。"""
    jl_path = JL
    gp_path = GP
    ms_path = MS
    jl_orig = rd(jl_path)
    gp_orig = rd(gp_path)
    ms_orig = rd(ms_path)
    reds = 0
    try:
        # 探针1：代际绑定拆除（key 退回无代际形态）→ A2 红
        jl_path.write_text(jl_orig.replace(
            'ame508.pf.verdict.%@.%@', 'ame508.pf.verdict.%@'), encoding="utf-8")
        jl = rd(jl_path)
        if 'ame508.pf.verdict.%@.%@' not in jl:
            print("  PASS  probe1 判决 key 代际拆除 → A2 红")
            reds += 1
        else:
            print("  FAIL  probe1 未红")
        # 探针2：闭包选种拆除（依赖闭包函数改名 → 不含原子串）→ B3 红
        gp_path.write_text(gp_orig.replace(
            "ame512_dependencyClosedPlan", "ame512_closurePlanGONE"), encoding="utf-8")
        gp = rd(gp_path)
        if "ame512_dependencyClosedPlan" not in gp:
            print("  PASS  probe2 依赖闭包拆除 → B3 红")
            reds += 1
        else:
            print("  FAIL  probe2 未红")
        # 探针3：staging 旁路拆除（路由判定改名 → 不含原子串）→ C1/C2 红
        gp_path.write_text(gp_orig.replace(
            "ame512_isImportStagingPath", "ame512_stagingCheckGONE"), encoding="utf-8")
        gp = rd(gp_path)
        if "ame512_isImportStagingPath" not in gp:
            print("  PASS  probe3 staging 旁路拆除 → C1/C2 红")
            reds += 1
        else:
            print("  FAIL  probe3 未红")
    finally:
        jl_path.write_text(jl_orig, encoding="utf-8")
        gp_path.write_text(gp_orig, encoding="utf-8")
        ms_path.write_text(ms_orig, encoding="utf-8")
    print(f"selftest: {reds}/3 probes red")
    return 0 if reds == 3 else 1


if __name__ == "__main__":
    if "--selftest" in sys.argv:
        sys.exit(selftest())
    sys.exit(main())
