#!/bin/bash
# Task432 门禁电池 —— 全量本地复跑（Task439 修幽灵门：run_sh 补定义，声明门数 =
#   实跑门数，每轮 RESULT 汇总行即真实门数；Task466 轮 = 44 门（Task465 41 门 +
#   ame341 正反双门幽灵门清偿登记（Task439 判例同族：门在库不在电池 = 静默漂移，
#   HEAD 实测 ame341 锚 3≠2 / fui v2.6.2≠2.2.0 已红而电池视而不见）+
#   task466 新门）+ Task467 轮 = 46 门（+task467 新门 + selftest 反向门）且总裁决移至全部门之后（461/462/464 历史追加越线修复；27 既有 runner +
#   task439 双新门 + task440/task442 自检门 + 括号审计 + ame366 自检门（★Task441/442 入册，
#   第 11 期报告 5.3 节验收项），历史头注「16 门」自第 9 期起已失实，Task439 校正）
#   Task468 轮 = 48 门（+ame468 MobileGL 旋钮门 + selftest 反向门）
#   Task469 轮 = 48 门（ame468 门内扩展：16 旋钮 + 幽灵清单翻转 + S10 升代产物代际锚；门数不变）
#   Task470 轮 = 50 门（+task470 运行时伴侣对门 + selftest 反向门——9gW8EeL 判例：
#     libMobileGL@8df5508 的 libc++_cxx23/libc++abi_cxx23 未随包 dlopen 崩，伴侣对
#     随包 + 全 Frameworks Mach-O 依赖闭包执法）
#   Task471 轮 = 52 门（+task471 保环盲区收口门 + selftest 反向门——MnPXaJV
#     判例：门查 POJAV_GAME_DIR 基础根 clean 而 FML 查实例轴根死于
#     client-26.3-1-srg.jar 缺失 = 双根脱节 + child-only 扫描 + URL 豁免三盲；
#     门调用移至 gameDir 终解析后显式传根 + inheritsFrom 链合并扫描 +
#     processor 三类 URL 豁免撤销 + 搁浅源补基础根）
#   Task475 轮 = 56 门（+task475 主页侧边栏双形态/渲染器在线仓库双面门 + selftest 反向门）
#   Task476/477 轮 = 58→60 门（task475/476/477 三代导航面门随裁决反转逐轮重锚）
#   Task478 轮 = 62 门
#   Task479 轮 = 64 门（+task479 裸调清雷四卫/vendored MobileGL 回植门 + selftest 反向门）（+task478 闪退根修/首帧直显双面门 + selftest 反向门——88d96bc
#     装机 'data parameter is nil' 判例：Task473 隔离布局下 ame225/ame471 裸调 JSON
#     必缺路径抛主线程未捕获异常；MobileGL DirectVulkan 四路首帧信号全灭遮罩干等 90s）
#   Task484 轮 = 69 门（task483 门换代 task484 + 九红门转锚：473/219/353/482/330/349）
#   Task480 轮 = 66 门（+task480 Java 层第五雷几何候选门 + selftest 反向门——
#     f9c9205 装机 yslnZnW 判例：ame287 alias 形态下 JVM 内 Tools.getVersionInfo
#     经典拼串 alias/versions/<vid>/<vid>.json 双层嵌套必缺 → exit(1)）
#   Task485 轮 = 71 门（+task485 glslang 崩溃守卫门 + selftest 反向门——
#     hs_err_pid15831/15874 两实例三连必现判例：libMobileGL GIT@8df5508
#     GlslangToSpv+0x1e640 空指针（asio 编译线程/DirectVulkan/首批着色器），
#     ladder stage1 async OFF → stage2 DirectGLES 降档 → stage3 穷尽劝换 Metal）
#   Task486 轮 = 73 门（+task486 zink 键归一门 + smoke harness 两修复门 +
#     selftest 反向门——12-02 第四连定谳：stage2 DirectGLES 假设被证伪，
#     Espryt 设备创建翻译仍过 GlslangToSpv；fp 无显式 renderer 补读实例键
#     AME_LAUNCH_VID 让版本页 zink 选择生效 = 结构性离开 libMobileGL/glslang；
#     ui_fluent_smoke.sh BSD grep 255 上限取证面恒空 + 3×1s 存活哨兵冷启假阴性）
#   Task487 轮 = 75 门（+task487 convertSwizzle 空判补丁产物面门 + 守卫代际
#     归属门 + selftest 反向门——装机五连定谳：崩点 +0x52c8c0 =
#     convertSwizzle 内部对 null TIntermAggregate 的 getSequence() 虚调用；
#     修复 = 0x52c8bc 四字节 cbz 空判补丁（vendored + 1.0.1 插件包同落，
#     sha fd907f65…→28490080…），守卫 eval/commit 收 activeDylibSha +
#     marker dylibSha 归属 + generation reset（旧代证据对新代不再起梯，
#     MobileGlues DirectVulkan 全功能档不再被旧代 stage 残留压档））
#   Task488 轮 = 77 门（+task488 名称纠错门 + selftest 反向门——用户钦定
#     MobileGL ≠ MobileGlues 两渲染器：历史 MobileGlues-cpp 5.1.0 ≠ 现
#     vendored MobileGL@8df5508；显示名面 56 文件 1256 处纠回 MobileGL
#     （54 表值面 + 依赖表 + 崩溃建议），插件包改名换代 mobileglues-dev
#     1.0.1 → mobilegl-dev 1.0.2（渲染器本体不内置，需要走渲染器仓库在线
#     下载 = Task475 架构延续；确定性构建双仓同指纹判例），内部键
#     （driverType/mobileglues.* 偏好键/i18n 键名）零动 = 行为零变化）
#   Task489 轮 = 79 门（+task489 渲染器双包换代门 + selftest 反向门——用户
#     钦定「打包 mobileglues」+ 版本体系：真 MobileGlues 上架 mobileglues
#     2.0.22（Task483 CI 锚代，26.3 适配代 2.0.18 血统延续，REVISION 8 起
#     自带 swizzle 空判）；mobilegl 换代 dev261205（版本体系 dev26xxxx 每次
#     重打随日期，dylib 本体字节零动 = Task487 补丁代））
#   Task490 轮 = 81 门（+task490 通道收敛门 + selftest 反向门——用户钦定
#   Task493 轮 = 85 门（task484 门换代 task493：重制版报告收敛轮 D 线十三门新锚 + B11 ame493 两键全表面 + D12 包名 prisma2 全形；+task492 幽灵门补登记两行）
#   Task494 轮 = 87 门（+task494 容器重托管同源/PDF 余项清偿/安全区·分辨率·泡泡糖/CI 电池入 CI 门 + selftest 反向门；task484 A4 换锚 4 参 fold 保形补齐）
#   Task495 轮 = 95 门（+task495a/b/c/d 四线四自检 + selftest 反向门——渲染器 dlopen 根治/后端两档/安全区严格权威/分辨率真值/滚动收口/旧容器数据物理迁移/网页文档/PPT 泡泡糖刘海）
#   Task496 轮 = 101 门（+task496a/b/c 三线三自检 + selftest 反向门——MobileGL dev261101 升级/隔离开关持久化/界面滚动二轮收口）
#   Task500 轮 = 105 门（+task500 irisbridge 六门/B UI 四门/C 代际四门 + selftest 反向门——Iris GpuTexture glId 桥 + 全局越界自愈网 + 两页滚动结构手术；MobileGL 本体零动轮）
#   Task501 轮 = 107 门（+task501 ASM 升级八门/B 网口径升级六门/C 代际四门 + selftest 反向门——内嵌 ASM 9.7→9.11.1（Java 25 major 69 实锤修复）+ 自愈网逐块自滚判定 + 遮挡探针；MobileGL 本体零动轮）
#     「内置只有 MobileGL，插件只有 MobileGlues」：双仓收敛 mobileglues 单
#     条目 + mobilegl 包双仓退役 + 三代历史包 id 退役集（列表过滤 + 解析链
#     回落 auto 同一二进制）+ 管理面保形 + dev26xxxx 版本体系留档）
# 用法: bash scripts/task432_gate_battery.sh
cd "$(dirname "$0")/.." || exit 1

RUN1() { echo "══ $* ══"; }
PY() { python3 "$1" "${@:2}" 2>&1; tail -4; }

declare -A RESULT

run_py() {
  local name="$1"; shift
  local out
  out=$(python3 "$@" 2>&1)
  local rc=$?
  if [ $rc -eq 0 ]; then RESULT[$name]="PASS"; else RESULT[$name]="FAIL(rc=$rc)"; fi
  echo "── $name (rc=$rc) ──"
  echo "$out" | tail -6
}

# ★Task439 幽灵门清偿（第 10 期报告 6.2 节）：run_sh 与 run_py 同形态的 rc 捕获
#   登记器。此前 task158_base 仅被声明从未定义，每轮 bash 报 command not found、
#   RESULT 永不登记，「27/27 ALL GREEN」被缺席精确凑齐——本定义落地后
#   task158_baseline_compare 门首次真实实跑。
run_sh() {
  local name="$1"; shift
  local out
  out=$(bash "$@" 2>&1)
  local rc=$?
  if [ $rc -eq 0 ]; then RESULT[$name]="PASS"; else RESULT[$name]="FAIL(rc=$rc)"; fi
  echo "── $name (rc=$rc) ──"
  echo "$out" | tail -6
}

run_py ame378       scripts/ame378_selfcheck.py
run_py ame378_self  scripts/ame378_selfcheck.py --selftest
run_py ame369       scripts/ame369_selfcheck.py
run_py ame379       scripts/ame379_selfcheck.py
run_py ame330       scripts/ame330_selfcheck.py
run_py ame339       scripts/ame339_selfcheck.py
run_py ame341       scripts/ame341_selfcheck.py
run_py ame341_self  scripts/ame341_selfcheck.py --selftest
run_py ame343       scripts/ame343_selfcheck.py
run_py ame348       scripts/ame348_selfcheck.py
run_py ame349       scripts/ame349_selfcheck.py
run_py ame353       scripts/ame353_selfcheck.py
run_py ame365       scripts/ame365_selfcheck.py
run_py ame366       scripts/ame366_selfcheck.py
run_py ame335       scripts/ame335_selfcheck.py
run_py task139      scripts/task139_syntax_gate.py
run_py task240_syn  scripts/task240_syntax_gate.py
run_py task240_imp  scripts/task240_import_sweep.py
run_py task158_bal  scripts/task158_objc_balance.py
run_sh task158_base scripts/task158_baseline_compare.sh
run_py task191      scripts/task191_validate_strings.py
run_py task248      scripts/task248_i18n_audit.py
run_py task250      scripts/task250_i18n_audit.py
run_py task393_r3   scripts/task393_r3_audit.py
run_py task433      scripts/task433_selfcheck.py
run_py task435      scripts/task435_renderer_hook_audit.py
run_py verify161    scripts/verify_task161.py
run_py verify219    scripts/verify_task219.py
run_py verify255    scripts/verify_task255.py
run_py i18n430      scripts/task430_i18n_audit.py
run_py task439      scripts/task439_selfcheck.py
run_py task439_tag  scripts/task439_buildtag_anchor.py
run_py task440      scripts/task440_selfcheck.py
run_py task442      scripts/task442_selfcheck.py
# ★Task452 收编轮：447/449/450/451 四门此前仅单跑未入电池（worklog 声称绿
#   但电池面缺失 = 覆盖口径诚实化），452 新门同步入列
run_py task447      scripts/task447_selfcheck.py
run_py task451      scripts/task451_selfcheck.py
run_py task452      scripts/task452_selfcheck.py
run_py task457      scripts/task457_selfcheck.py

# 括号审计：本轮全部编辑文件逐个过状态机（file args 契约，Task431 判例口径）
EDITED=$(git diff --name-only HEAD --diff-filter=d -- 'Natives/*.m' 'Natives/*.h' 'Natives/**/*.m' 'Natives/**/*.h' 2>/dev/null | grep -v '^Natives/external/' | tr '\n' ' ')
local_rc=0
echo "── bracket (rc=$?) ──"
python3 scripts/ame_bracket_audit.py $EDITED > /tmp/task432_bracket.log 2>&1
local_rc=$?
tail -3 /tmp/task432_bracket.log
if [ $local_rc -eq 0 ]; then RESULT[bracket]="PASS"; else RESULT[bracket]="FAIL(rc=$local_rc)"; fi

# ★Task461 回退树组合执法（重应用四件防线 + 退役面归零 + 粉色钦定形态）
run_py task461     scripts/task461_selfcheck.py

# ★Task462 「其他修改找回」轮执法（449/450/455/460 修改面外科重应用 + 锁定面继承归零 + i18n 54 表回归）
run_py task462     scripts/task462_selfcheck.py
run_py task464     scripts/task464_selfcheck.py
run_py task465     scripts/task465_selfcheck.py

# ★Task466 metallum agent -cp 暴露条件化（Task341 排除面演进：26 会话 Knot
#   白名单恢复 agent jar 在场；旧会话排除保留；headless 不变）
run_py task466     scripts/task466_selfcheck.py

# ★Task467 双线轮（启动链 srg 保环 + 欢迎UI恢复）：ame158 门 BOOL 化 +
#   ame467 三层保环（搁浅回收/processor 自愈/指引弹窗）；Welcome 双文件
#   回注 + SceneDelegate 0.8s 呈现位回填 + 哨兵键回册
run_py task467     scripts/task467_selfcheck.py
run_py task467_self scripts/task467_selfcheck.py --selftest

# ★Task470 渲染器 C++ 运行时伴侣对门（9gW8EeL 装机判例制度化）：伴侣对在场+
#   sha256 互证 + 全 Frameworks Mach-O 依赖闭包（19 份手解 load commands）+
#   PROVENANCE 伴侣对段 + 装机日志锚双行 + selftest 三态反向
run_py task470     scripts/task470_runtime_verify.py
run_py task470_self scripts/task470_runtime_verify.py --selftest

# ★Task471 NeoForge processor 保环盲区收口（MnPXaJV 装机判例制度化）：
#   双根脱节根修（门调用 gameDir 显式传根 + 终解析后位置执法）+
#   链合并扫描 + URL 豁免撤销 + 搁浅源补基础根 + 链合并口径单一化
run_py task471     scripts/task471_selfcheck.py
run_py task471_self scripts/task471_selfcheck.py --selftest
run_py task473     scripts/task473_selfcheck.py
run_py task473_self scripts/task473_selfcheck.py --selftest

# ★Task475 主页侧边栏双形态（精简 rail 默认/转盘设置开启）+ 渲染器真插件化
#   （在线仓库单一获取面 + egl_bridge 插件目录真装载 + 内置包出包反锚）
run_py task475     scripts/task475_selfcheck.py
run_py task475_self scripts/task475_selfcheck.py --selftest

# ★Task476 主页侧边栏 ZL2 图标化（纯图标 rail 二代）+ 插件仓库并入渲染器区
#   （plugin-repo renderers[] 同源解析 + 仓库面实体对表 + 代际 Task476）
run_py task476     scripts/task476_selfcheck.py
run_py task476_self scripts/task476_selfcheck.py --selftest
run_py task477     scripts/task477_selfcheck.py
run_py task477_self scripts/task477_selfcheck.py --selftest

# ★Task478 装机 88d96bc 一启动闪退根修（Task473 隔离布局三裸调 JSON = 主线程
#   未捕获异常）+ MoltenVK 直呈首帧直显（四路信号全灭 → nextDrawable 无条件
#   发 PojavFirstFrameRendered，GL 会话先到先占不变；90s 兜底保留）
run_py task478     scripts/task478_selfcheck.py
run_py task478_self scripts/task478_selfcheck.py --selftest

# ★Task479 f03e3c9 双日志定谳修复：①Task428 resolveContext 三处裸调 JSON
#   （ame287 alias 双层嵌套路径 → data nil → 'data parameter is nil'，崩前零
#   Task428 日志）+ ForgeProcessorExecutor 同族一卫；②Task475 出包判例反悔
#   ——vendored libMobileGL.dylib 回植（renderer-repo 插件可选下载未装 =
#   现代 MC 开箱 GL4ES 必崩 renderpearl createBuffer），插件通道保留
run_py task479     scripts/task479_selfcheck.py
run_py task479_self scripts/task479_selfcheck.py --selftest

# ★Task480 第五雷：Task473 隔离布局 × ame287 forge alias 的 JVM 内 Java 层
#   经典布局假设（f9c9205 装机 yslnZnW 实锚 Tools.getVersionInfo:926 双层嵌套
#   必缺 → exit(1)）——Java 侧 ame480 几何候选四消费点（自读/父读/jar/assets，
#   全候选落空回落经典读保 Task173 报错语义）+ 原生 ame471 共享根候选去截断
run_py task480     scripts/task480_selfcheck.py
run_py task480_self scripts/task480_selfcheck.py --selftest

# ★Task468 MobileGL/Magma 引擎性能旋钮层（抄 Witch-Launcher 调优面）+ 内置渲染器
#   上游更新扫描轮：12 个 MOBILEGL_* setenv（strings 反锚逐名验证 vendored dylib
#   真支持）+ 3 个上游新变量幽灵零引入 + unsetenv 对称清偿 + Task156/158 口径
#   零回归 + Task463 折叠面零污染 + MVK 参数缓冲偏好透传
run_py task468     scripts/ame468_selfcheck.py
run_py task468_self scripts/ame468_selfcheck.py --selftest

# ★Task482 去 instances 化单一真实根 + FML 早显真退役：lasmPath 链接层退役
#   （整树 rename 回扁平根 + .ame482_flat_root 三态保护：main.m 迁移跳过/链接
#   不重建 + 切换入口绝不 remove）+ fml.toml earlyWindowControl=false 官方
#   开关（FMLConfig 无 sysprop 桥实证；旧三条 -D 死属性保形）
run_py task482     scripts/task482_selfcheck.py
run_py task482_self scripts/task482_selfcheck.py --selftest

# ★Task484 单根落位 Documents/minecraft（游戏文件夹只能在 Documents/minecraft）
#   + 命中 instances 的代码第二轮全量删除（ame329/330/474rescue/349/371④/
#   AiInstanceCreator/list_instances 面）+ Task473 隔离切换与 Task287 别名
#   机制退役（FML 12 game locator versions 根硬要求，x9rnO7v 定谳 exit(1)）
run_py task493     scripts/task493_selfcheck.py

# ★Task485 MobileGL glslang 崩溃守卫（两实例三连必现 GlslangToSpv 空指针；
#   ladder stage1 async OFF → stage2 DirectGLES 降档 → stage3 穷尽劝换 Metal；
#   marker .ame485_glslang_guard.plist 持久化，用户显式偏好恒胜出）
run_py task485     scripts/task485_selfcheck.py
run_py task485_self scripts/task485_selfcheck.py --selftest

# ★Task486 zink 键归一（fp 无显式 renderer 时补读实例键 AME_LAUNCH_VID，
#   版本页 zink 选择对解析链生效 = 结构性离开 libMobileGL/glslang；12-02
#   第四连 stage2 证伪定谳）+ smoke harness 两修复（BSD grep 255 上限 +
#   30s 等进程存活哨兵）
run_py task486     scripts/task486_selfcheck.py
run_py task486_self scripts/task486_selfcheck.py --selftest

# ★Task487 glslang convertSwizzle 空对象二进制补丁（装机五连定谳 +0x52c8c0；
#   vendored + 1.0.1 插件包同落四字节 cbz 空判，用户钦定「我就是要 MobileGlues」
#   = 修 dylib 本体；守卫代际归属 generation reset 解旧代 stage 残留压档）
run_py task487     scripts/task487_selfcheck.py
run_py task487_self scripts/task487_selfcheck.py --selftest

# ★Task488 名称纠错（用户钦定 MobileGL ≠ MobileGlues 两渲染器）：显示名面
#   56 文件 1256 处纠回 MobileGL + 插件包改名换代（渲染器本体不内置，需要走
#   渲染器仓库在线下载；内部键零动 = 行为零变化）
run_py task488     scripts/task488_selfcheck.py
run_py task488_self scripts/task488_selfcheck.py --selftest

# ★Task489 渲染器双包换代（用户钦定「打包 mobileglues」+ 版本体系 mobilegl=
#   dev26xxxx 每次重打随日期 / mobileglues=2.0.x）：真 MobileGlues 上架
#   mobileglues 2.0.22（Task483 CI 锚代 8e782710…）+ mobilegl 换代
#   dev261205（dylib 本体字节零动 = Task487 补丁代 28490080…）
run_py task489     scripts/task489_selfcheck.py
run_py task489_self scripts/task489_selfcheck.py --selftest

# ★Task490 渲染器通道收敛（用户钦定「内置只有 MobileGL，插件只有 MobileGlues」）：
#   双仓 renderers 收敛 [mobileglues] 单条目 + mobilegl 插件包双仓退役；
#   三代历史 MobileGL 包 id 进退役集（列表过滤 + 解析链回落 auto = 同一二进制）；
#   管理页可见可卸载保形；MobileGL 内置唯一渠道（Task487 补丁代指纹执法移住
#   vendored 本体）；dev26xxxx 版本体系留档未来 MobileGL 包
run_py task490     scripts/task490_selfcheck.py
run_py task490_self scripts/task490_selfcheck.py --selftest

# ★Task491 主页版本卡闪退根修 + 幽灵实例四路根修（装机 0x1034fbe70 unrecognized
#   selector 实锚：Task400 退役 versionCardTapped 残留 addTarget 注册 = 点版本卡
#   必崩；IMG_0840/0841 主页幽灵档 = Task302 下载前预登记残骸 + addons 无条件
#   预登记 + 畸形整合包空 versionId）：注册摘除 + self-target selector 全量对账
#   门 + MRDT/addons 终态清理 + 整合包守卫 + PLProfiles 注册表卫生自愈
run_py task491     scripts/task491_selfcheck.py
run_py task491_self scripts/task491_selfcheck.py --selftest

# ★Task493 幽灵门清偿（Task439 判例「门在库不在电池 = 静默漂移」）：task492_selfcheck
#   上轮门体在库未登记，本轮补入（zink26 上架双条目面 + D1 代际负锚 Task491）
run_py task492     scripts/task492_selfcheck.py
run_py task492_self scripts/task492_selfcheck.py --selftest

# ★Task494 PDF 余项清偿 + 线上四连修复（死容器 gameDir 重托管同源 mclo.gs/IgDIMHE
#   hs_err 实锚 / zink26 SIGBUS 定谳 / P1-4/P2-3/4/5/7/10 + P2-11/13 + P3-a~e /
#   刘海屏安全区 + 分辨率即时调节 + 泡泡糖预设 / i18n 全表 / ResourceList 退役 /
#   CI gates job + 语法腿白名单 + PPT 泡泡糖页）
run_py task494     scripts/task494_selfcheck.py
run_py task494_self scripts/task494_selfcheck.py --selftest

# ★Task495 渲染器插件 dlopen 根治 + 后端两档收敛 + 安全区开关严格权威 +
#   分辨率真值回显 + 界面可滚动审计收口 + 旧容器实例数据物理迁移 +
#   网页文档扩充 + PPT 泡泡糖换装与刘海安全区视觉（四线四自检 + selftest 反向门）
run_py task495a     scripts/task495a_selfcheck.py
run_py task495a_self scripts/task495a_selfcheck.py --selftest
run_py task495b     scripts/task495b_selfcheck.py
run_py task495b_self scripts/task495b_selfcheck.py --selftest
run_py task495c     scripts/task495c_selfcheck.py
run_py task495c_self scripts/task495c_selfcheck.py --selftest
run_py task495d     scripts/task495d_selfcheck.py
run_py task495d_self scripts/task495d_selfcheck.py --selftest

# ★Task496 内置 MobileGL 升级 dev261101（Witch 45ed759 blob + Task487 守卫
#   新布局重放 0x536AC4）/ 版本隔离开关持久化根修（internal.versionIsolation
#   真键路径 + 默认 YES）/ 界面自适应可滚动第二轮收口（8 页 + 键盘避让三处）
run_py task496a     scripts/task496a_selfcheck.py
run_py task496a_self scripts/task496a_selfcheck.py --selftest
run_py task496b     scripts/task496b_selfcheck.py
run_py task496b_self scripts/task496b_selfcheck.py --selftest
run_py task496c     scripts/task496c_selfcheck.py
run_py task496c_self scripts/task496c_selfcheck.py --selftest

# ★Task498 MobileGL 渠道对调（内置 ← 12 月最新 dev261207 = Task497 CI 源码构建
#   转正；11 月版 dev261101 原字节 → 双仓插件包 mobilegl2611 回滚通道；
#   mobilegl2612 条目退役摘除防复活；电池 101→103）
run_py task498     scripts/task498_selfcheck.py
run_py task498_self scripts/task498_selfcheck.py --selftest

# ★Task500 Iris/renderpearl GpuTexture glId 桥 agent（PW2Cduc 病历：Iris mixin
#   调用 iris$getGlId 缺席 → Initializing game NoSuchMethodError）+ UI 全局
#   越界自愈网（用户钦定「全局只要有 UI 超出边界都可以上下滑动」）+ 两页结构
#   手术（IMG_0856 下载详情页矮窗不可达）；MobileGL 本体零动轮；电池 103→105
run_py task500     scripts/task500_selfcheck.py
run_py task500_self scripts/task500_selfcheck.py --selftest

# ★Task501 双 agent 内嵌 ASM 9.7→9.11.1（Seg1BMv 病历：9.7 不识 Java 25
#   major 69 → transform 当场拒 → 桥未注入 NoSuchMethodError 回归；ASM 9.8
#   起支持 V25，取 9.11.1 至 Java 28）+ 自愈网 Task501-B 口径升级（逐越界
#   块自滚判定 + 遮挡探针 log-only + 页面族 ZL2/PL）；MobileGL 本体零动轮；电池 105→107
run_py task501     scripts/task501_selfcheck.py
run_py task501_self scripts/task501_selfcheck.py --selftest

# ★Task502 版本详情页头卡自高 hug@996（IMG_0854/Zp77dRj 病历：头卡自高悬空
#   被引擎整屏拉满、左轨被压灭，Task499-C 只修宽度未修高度；整页不出界 =
#   越界/遮挡双口径零感知）+ 自愈网饿死探针 log-only（胖块不出界+兄弟被挤
#   死形态取证）；MobileGL 本体零动轮；电池 107→109
run_py task502     scripts/task502_selfcheck.py
run_py task502_self scripts/task502_selfcheck.py --selftest

# ★Task503 匿名信息收集系统（IndieFeedback 通道；默认开 + 欢迎页/设置页双关闭
#   入口）+ i18n 终检 + 1.0 正式版发布链；电池 109→111
# ★Task504：网站正式版文案（公测退役）+ 双仓 README（一代停止维护/二代 1.0）+
#   一代公告双语置顶 + 遥测后端接通（Worker+D1+ift_ 换发）；电池 111→113
run_py task503     scripts/task503_selfcheck.py
run_py task503_self scripts/task503_selfcheck.py --selftest
run_py task504     scripts/task504_selfcheck.py
run_py task504_self scripts/task504_selfcheck.py --selftest
run_py task505     scripts/task505_selfcheck.py
run_py task505_self scripts/task505_selfcheck.py --selftest

# ★Task506 zink26 SPV 崩溃双根修（MC 26.4 renderpearl PipelineValidator
#   spvSoftwareVersionString NPE → SPIRV-Tools C API 55 符号内嵌 libshaderc_impl
#   + JavaLauncher 钉 org.lwjgl.shaderc.spirv_tools.libname）+ Task499 播种出主
#   线程（模组页 ~1min 冻结根修：串行种子队列 + per-vid 去重 + 空目录合并补种）
#   + 模组扫描隔离收口（串页根修：影子根禁共享根回退 + ③⑤ 豁免 + 解析路径
#   去重）；MobileGL 本体零动轮；电池 115→117
run_py task506     scripts/task506_selfcheck.py
run_py task506_self scripts/task506_selfcheck.py --selftest
#   Task507 轮 = 119 门（+task507 四线门 + selftest 反向门——zO7aZjW 判例：
#     spvValidate NULL 诊断指针误杀（AME_SPV_ERROR_INVALID_DIAGNOSTIC(13) =
#     'Unknown(13)'）→ pDiagnostic 可选化；版本隔离失效（用户清空复活）→
#     播种台账 .ame499_seeded；zink26 dlopen 挂死 → preflight 35s 看门狗
#     回落 Task495-A 内置 osm 链；崩溃分析双通道收集（ame273_popup/plcrashview
#     → worker analysis 信封 + 后台可视化 + 契约）；MobileGL 本体零动轮）
run_py task507     scripts/task507_selfcheck.py
run_py task507_self scripts/task507_selfcheck.py --selftest

# ★Task508 zink26「35s 后永远未响应」家族根治（Dec 12 latestlog e285e63 判例：
#   Task507 看门狗超时后回落链撞孤儿 probe 线程持有的 dyld runtime lock——
#   Mesa 静态初始化器不返回 = 锁永持 = 本会话一切后续 dlopen 连环冻死。
#   修法：verdict 缓存（hang/inflight-stale 零 dlopen 跳探）+ dyld 毒锁探测
#   （5s 探 libz.1；毒锁 = 判决落账 + 干净 exit(0)，绝不带毒会话发射）+
#   完成侧判决落账（fast-fail 清账可重试 + 迟到完成补记）+ step②③④ 耗时锚）；
#   MobileGL 本体零动轮；电池 119→121
run_py task508     scripts/task508_selfcheck.py
run_py task508_self scripts/task508_selfcheck.py --selftest

# ★Task509 匿名崩溃数据修复闭环（Dec 12 后台全量扫描判例：1336 crash 行
#   environment 100% null = 客户端四路 crash 载荷漏挂，worker 透传早已就绪；
#   hs_err.signal 225/225 (unknown) = CrashAnalyzer 信号键 @"n" 旧读
#   @"signal" 恒落兜底。修法：hs_err/fatal_trace/postCrashAnalysis 三路
#   补挂 environment + signal 读 n 键回退链保形；MobileGL 本体零动轮；
#   电池 121→123）
run_py task509     scripts/task509_selfcheck.py
run_py task509_self scripts/task509_selfcheck.py --selftest

# ★Task510 zink26 挂死分型定界 + 版本隔离收窄 + 模组页风暴根修（Dec 12 双日志
#   + IMG_0870 + 7 条 mclo.gs 合并分诊判例：step② 解析挂死 vs dlopen 挂死
#   无法分型 → 8s 有界化 + ame510_pfHangKind 分型落账 + 主探针 LAZY 先行；
#   跨版本播种把主根 mods 克隆进每个新隔离版本 = 「版本隔离依旧」行为根因
#   → mods/shaderpacks 版本局部化收窄；模组页 99 jar × 4 回调全量 rebuildCards
#   ≈400 次主线程重排 = 1min 冻结另一半真身 → 150ms 尾随合并 + 重复 modId
#   (duplicate) 尾标 + 双源反查豁免；CurseForge keyless 告警 ~250 行洪泛 →
#   每会话一行；MobileGL 本体零动轮；电池 123→125）
run_py task510     scripts/task510_selfcheck.py
run_py task510_self scripts/task510_selfcheck.py --selftest

# ★Task511 zink26 判决分型衰减 + 预检可见性 + 版本感知播种（Dec 12 用户复诉
#   「zink26 加载失败 + 模组不见」装机 2fd042f 双日志判例：parse-hang 判决误入
#   7 天禁用面 → parsehang 10min 衰减重试（hang 7d 保形）+ toast 携带预检原因
#   + ame511_preflight 判决出站遥测（blamedRenderer 全空可见性缺口根修）；
#   Task510 收窄把同 MC 版本合法 jar 一并带走 = 新隔离实例天生空 mods →
#   播种粒度 vid 细化到 MC 版本（源池 jar 声明依赖求值，同 modId 去重，
#   mods_v2 台账换代一次性迁移治愈）；MobileGL 本体零动轮；电池 125→127）
run_py task511     scripts/task511_selfcheck.py
run_py task511_self scripts/task511_selfcheck.py --selftest

# ★Task512 zink26 判决代际绑定 + 播种依赖闭包 + staging 旁路（Dec 13 装机
#   f205407 双日志判例：NOW 时代 hang 判决在 LAZY 时代继续生效 = 两轮复诉
#   探针从未重跑（cache HIT probe SKIPPED 实锤，同代 mobileglues LAZY 探针
#   mode=0x9 一次成功）→ 判决 key 携代际后缀 pf3 + hang 衰减 7d→30min；
#   Task511 播种无依赖闭包 = zoomify 播进而 kotlin 适配器缺席 = GUI 崩溃
#   家族（Failed to setup mod Zoomify 实锤）→ 池 jar 清单四元组 + 依赖闭包
#   不动点选种（提供者拉入/不可满足剔除）+ mods_v3 台账换代一次性迁移
#   （补缺席提供者 + 不可满足池名克隆置 .disabled）；profile gameDir 停留
#   modrinth_<UUID> 导入临时目录直通 = 扫描/ensure/下载落点全带偏（「模组
#   不见了」第一根）→ gameDirForProfile staging 旁路 + 扫描根纵深防线；
#   MobileGL 本体零动轮；电池 127→129）
run_py task512     scripts/task512_selfcheck.py
run_py task512_self scripts/task512_selfcheck.py --selftest

echo
echo "════════ 电池总裁决 ════════"
fails=0
for k in "${!RESULT[@]}"; do
  [ "${RESULT[$k]}" != "PASS" ] && { echo "FAIL  $k  ${RESULT[$k]}"; fails=$((fails+1)); }
done
echo "PASS $((${#RESULT[@]} - fails)) / ${#RESULT[@]}  FAIL $fails"
[ $fails -eq 0 ] && echo "Task432 gate battery ALL GREEN"
