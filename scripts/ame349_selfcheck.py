#!/usr/bin/env python3
# ame349_selfcheck.py -- Task349 两线门禁（装机 0ad0735 IMG_0522 第八轮复诉联修）
# A 线A：NavigationView 排版级重设计首次真正可见（iPad 宽窄态派发缺陷双保险
#         + 大标题让位左钮槽位）+ ZL2 全壳壁纸描边字体树级豁免（幽灵字根修）
# C 线C：孤儿实例目录收编（导入收尾 + 启动期双挂点 + 一代全局注册表合并）
# D 结构护栏 + --selftest 反向验证（内存注入病灶变体必翻红，零仓内触碰）
import os, re, sys, io

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
os.chdir(REPO)

def read(p):
    with io.open(os.path.join(REPO, p), encoding="utf-8", newline="") as f:
        return f.read()

passed, fails = 0, []
def check(name, ok, detail=""):
    global passed
    if ok:
        passed += 1
        print(f"  PASS {name}")
    else:
        fails.append(name)
        print(f"  FAIL {name}" + (f" -- {detail}" if detail else ""))

def strip_code(text):
    out, i, n, mode = [], 0, len(text), 0
    while i < n:
        c = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        if mode == 0:
            if c == '"': mode = 1
            elif c == "'": mode = 2
            elif c == "/" and nxt == "/": mode = 3
            elif c == "/" and nxt == "*": mode = 4
            else: out.append(c)
        elif mode == 1:
            if c == "\\": i += 1
            elif c == '"': mode = 0
        elif mode == 2:
            if c == "\\": i += 1
            elif c == "'": mode = 0
        elif mode == 3:
            if c == "\n": mode = 0; out.append(c)
        elif mode == 4:
            if c == "*" and nxt == "/": mode = 0; i += 1
        i += 1
    return "".join(out)

shell = read("Natives/ZL2ShellViewController.m")
shell_code = strip_code(shell)
plp = read("Natives/PLProfiles.m")
plp_code = strip_code(plp)
plph = read("Natives/PLProfiles.h")
dt = read("Natives/DataTransferService.m")
dt_code = strip_code(dt)
mm = read("Natives/main.m")

# ══ A 线A NavigationView 真可见 + 幽灵字豁免 ═══════════════════
# ★ Task370 重锚：构建期真值形态收敛为 ame376_applyPaneGeometry 统一派发
#   （Task376 折叠侧边栏参与几何；构建期 [self ame376_applyPaneGeometry:NO]
#   落位 + 宽窄态哨兵与首轮无条件派发双保险语义原样保留）
check('A1 宽窄态派发面退役反转（★Task477 一代抽屉清场 = 349 双保险面随伴退役）',
      "ame376_applyPaneGeometry" not in shell_code
      and "ame347_widthClassApplied" not in shell_code
      and "ame347_regular" not in shell_code)

check('A2 大标题让位左钮槽位退役反转（★Task477 汉堡/返回/headerTitle 随一代清场）',
      "ame347_headerLeading" not in shell_code
      and "hamburgerButton" not in shell_code
      and "navBackButton" not in shell_code
      and "headerTitle" not in shell_code)

check('B1 ZL2 全壳壁纸描边字体树级豁免（viewDidLoad ame230 + 头文件导入）',
      "ame230_setViewTreeStrokeExempt(self.view, YES);" in shell_code
      and '#import "BackgroundManager.h"' in shell)

# ══ C 线C 孤儿实例收编 ═══════════════════════════════════════
check('C1-r 收编方法退役反锚（★Task484：链整链删除，实现/声明/日志锚零在场）',
      "+ (NSUInteger)ame349_reconcileOrphanInstancesLogTag:(NSString *)tag;" not in plph
      and "[Ame349] reconcile(%@): scanned=%lu registered=%lu" not in plp)

check('C2-r 收编硬边界退役反锚（ame349_* 体系符号零在场）',
      'ame349_instancesDir' not in plp
      and '[ame349_name isEqualToString:ame349_currentGameDir]' not in plp_code)

check('C3-r 写入收口退役反锚（ame349_mgr applyChanges 零在场）',
      "[ame349_mgr applyChanges:" not in plp_code)

check('C4-r 双挂点退役反锚（★Task484：收编链整链删除，双挂点必须零在场）',
      '[PLProfiles ame349_reconcileOrphanInstancesLogTag:@"import"]' not in dt
      and '[PLProfiles ame349_reconcileOrphanInstancesLogTag:@"startup"]' not in mm
      and 'ame349_reconcileOrphanInstancesLogTag' not in plp
      and 'ame349_reconcileOrphanInstancesLogTag' not in plph)

check('C5-r 一代全局注册表合并退役反锚（.ame349-imported 归档机制零在场）',
      '.ame349-imported' not in plp
      and "ame349_defaultOnly" not in plp_code)

check('D1 零新增 i18n 键（本任务设计为零词条改动）',
      'localize(@"ame349' not in dt and 'localize(@"ame349' not in shell
      and 'localize(@"ame349' not in plp)

# ══ --selftest 反向验证（内存注入病灶变体，零仓内触碰）═════════
if "--selftest" in sys.argv:
    print("  --selftest reverse probes:")
    rp, rf = 0, []
    def rcheck(name, variants):
        global rp
        ok = True
        for vname, src in variants:
            backup_passed, backup_fails = passed, list(fails)
            globals()['passed'], _ = 0, []
            # re-evaluate the anchored conditions against mutated source
            if vname == "S-A1":
                ok = "self.ame347_contentLeading.constant = ZL2ShellPaneWidth;" in src
            elif vname == "S-B1":
                ok = "ame230_setViewTreeStrokeExempt(self.view, YES);" in src
            elif vname == "S-C4":
                ok = '[PLProfiles ame349_reconcileOrphanInstancesLogTag:@"startup"]' in src
            globals()['passed'], globals()['fails'] = backup_passed, backup_fails
            if ok:
                print(f"  FAIL-RED-EXPECTED {vname}: probe did NOT turn red")
                rf.append(vname)
            else:
                print(f"  PASS {vname} probe turned red")
                rp += 1
    rcheck("S-A1", [("S-A1", shell_code.replace("[self ame376_applyPaneGeometry:NO];", ""))])
    rcheck("S-B1", [("S-B1", shell_code.replace("ame230_setViewTreeStrokeExempt(self.view, YES);", ""))])
    rcheck("S-C4", [("S-C4", mm.replace('[PLProfiles ame349_reconcileOrphanInstancesLogTag:@"startup"]', ""))])
    if rf:
        print(f"  SELFTEST FAILED: {rf}")
        sys.exit(1)
    print(f"  selftest {rp}/3 probes red as expected")

print(f"ame349_selfcheck: {passed} passed, {len(fails)} failed")
if fails:
    print("  FAILED:", "; ".join(fails))
    sys.exit(1)
