# ★Task432：第 8 期整改轮（退役批次一/三实锤/布局收敛/72 键四表/BuildTag Task432）。
#   r2/r3 仅 Natives 源码推送未触 smoke 窄路径（r1 经 resources 路径触发过）——
#   workflow_dispatch 需 admin 权限（token 403）→ 按路径触发补腿判例落此注记。
#!/usr/bin/env bash
#
# ui_fluent_smoke.sh — Fluent 前端冒烟 + 模拟器预览（7.0 测试仓专用，7.0-UI-7）
#
# 用法:
#   ★Task442 re-trigger 注记：runner 湍流窗口（17:06-17:22Z）连环 cancelled
#   三 job（含未启动排队件）——本行随重触发推送落卷，无功能变更。
#   scripts/ui_fluent_smoke.sh syntax    # 快速语法门禁：迁移面 .m 全量 -fsyntax-only（约 1 分钟）
#   scripts/ui_fluent_smoke.sh preview   # 编译预览 harness → 模拟器安装启动 → 浅/深两态截图
#   scripts/ui_fluent_smoke.sh all       # 两者依次（CI 默认）
#
# 7.0-UI-10-c：preview 壳为 ZL2 40pt 顶栏镜像 + 横屏（模拟器截图恒横置），
#   逐页冷启动截图 5 页 × 浅/深两态 = 10 张（★ Task400 -versionpicker：
#   版本/账户双滚轮原地驻主页右栏，home 即含）：
#   ame-zl2-{home,download,versions,accounts,settings}-{light,dark}.png
#   （组件页退役，不再产出 components 组图）
#
# 范围红线：本脚本只做"前端迁移面"的快速验证（AmeTheme 令牌层 + Fluent 组件库 +
#   已迁移 VC 的语法与可运行性）；完整出包仍走 gmake package（development.yml）。
# 红线：仅测试验证，不产生任何 release。
# ★Task494 E 线三件：
#   ① syntax 腿收集口径扩为 find Natives 全树（排除 external/ThirdParty/
#      terracotta/Preview 四子树，原 grep 过滤器逐字不动）+ 头链缺失 SKIP→
#      显式失败（仅 scripts/syntax_leg_allowlist.txt 在册 basename 放行，
#      腿尾 SKIP>0 打 WARN 提示收敛 + 补白名单说明）。
#   ② preview/shell 腿每次 harness 启动前注入泡泡糖主题预设 general.
#      theme_mode（env 开关 AME_PREVIEW_THEME_MODE 缺省 9 = 泡泡糖，设 0 回
#      embermire 对照拍），腿毕删除键还原，避免污染后续腿。
#   ③ 本地门禁电池接入 CI：development.yml 新增 gates job 跑
#      task432_gate_battery.sh 全量（电池脚本零改动）。
#
# 依赖：macOS + Xcode（含 iPhone 模拟器 runtime）。非 macOS 直接退出（CI 走 macos-15）。

set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NATIVES="$ROOT/Natives"
OUT="$ROOT/build/ame-preview"
MODE="${1:-all}"
FAIL=0
# ★Task494 预览主题预设开关：AME_PREVIEW_THEME_MODE —— preview/shell 腿每次
#   启动 harness 前写入模拟器 defaults 的 general.theme_mode 值（缺省 9 =
#   泡泡糖预设，ZL2DynamicPalette mode 9 种子 0xE06C9F 由 Theme 侧供给；设为
#   0 可回 embermire 对照拍）。非法值（非非负整数）回落 9；注入/还原实现见
#   ame494_theme_inject / ame494_theme_restore。
AME494_THEME_MODE="${AME_PREVIEW_THEME_MODE:-9}"
# ★Task494 语法腿白名单路径：头链缺失显式失败后的放行面（一行一个 basename）
AME494_ALLOWLIST="$ROOT/scripts/syntax_leg_allowlist.txt"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "✗ ui_fluent_smoke.sh 仅支持 macOS（需要 Xcode / iOS 模拟器）"
  exit 2
fi

SDK_SIM="$(xcrun --sdk iphonesimulator --show-sdk-path)"
ARCH="$(uname -m)"   # arm64（Apple Silicon runner）/ x86_64
COMMON=(-fobjc-arc -I"$NATIVES" -I"$NATIVES/external/UnzipKit" -isysroot "$SDK_SIM" -target "${ARCH}-apple-ios14.0-simulator")
mkdir -p "$OUT"

# ★Task418 截图自动正向（横屏三件套配套）：canvas 竖（高>宽）→ -r 270 转横
#   （UI 已真横屏 = 转后正立）；canvas 已横 → 不动。取代 Task417 固定
#   -r 270（UI 未转时制造假横屏 = iPad 四张侧躺图根因；真横屏后固定反转
#   又会毁图）。Task417-r4 判例：全 ASCII 标识符（macOS bash 3.2 多字节雷）。
ame418_orient_landscape() {
  local ame418_img="$1" ame418_pw ame418_ph
  ame418_pw="$(sips -g pixelWidth "$ame418_img" 2>/dev/null | awk '/pixelWidth/{print $2}')"
  ame418_ph="$(sips -g pixelHeight "$ame418_img" 2>/dev/null | awk '/pixelHeight/{print $2}')"
  if [[ "${ame418_pw:-0}" -gt 0 && "${ame418_ph:-0}" -gt "${ame418_pw:-0}" ]]; then
    sips -r 270 "$ame418_img" >/dev/null 2>&1 || true
  fi
}

# ─────────────────────────────────────────────────────────────
# ★Task494 helpers（语法腿白名单匹配 / 泡泡糖预设注入 / 还原）
#   存储后端结论（读 Natives/PLPreferences.m 实锚）：真 app 偏好实体 =
#   PLPreferences 自管 plist（$POJAV_HOME/launcher_preferences_v2.plist，
#   嵌套 section 字典，initWithAutomaticMigrator / saveGlobalPref），非
#   NSUserDefaults standard。但预览/冒烟 harness 的偏好读侧是
#   Preview/AmeFluentPreviewMain.m 的 getPrefObject/getPrefInt 桩 —— 读
#   NSUserDefaults standardUserDefaults（键 = 全点号字符串
#   "general.theme_mode"，ZL2DynamicPalette.m 消费），故注入面 = `simctl
#   spawn <device> defaults write <harness-bundle-id> general.theme_mode
#   -int <mode>` 与桩读侧同构对齐（真 app 的 POJAV_HOME plist 注入对
#   harness 无效，不采用）。
# ─────────────────────────────────────────────────────────────
# 白名单匹配：一行一个 basename；行内 `#` 起为注释；空白行忽略。
#   文件缺席 = 空册（不在册 → 全部显式失败，逼出收敛动作）。
ame494_allowlist_has() {
  local ame494_base="$1"
  [[ -f "$AME494_ALLOWLIST" ]] || return 1
  sed -e 's/#.*$//' "$AME494_ALLOWLIST" 2>/dev/null \
    | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' \
    | grep -Fxq -- "$ame494_base"
}
# 注入：须在 simctl boot + install 之后、首次 launch 之前调用（install 后
#   harness 容器在位）；一次注入覆盖本腿全部 launch（偏好持久于容器）。
#   先打 log 锚再写值（[Task494] 取证锚，CI 日志可 grep）。
ame494_theme_inject() {
  local ame494_device="$1" ame494_bundle="$2"
  if ! [[ "${AME494_THEME_MODE:-9}" =~ ^[0-9]+$ ]]; then
    echo "  [Task494] ⚠ AME_PREVIEW_THEME_MODE 非法值 '$AME494_THEME_MODE'，回落 9"
    AME494_THEME_MODE="9"
  fi
  echo "[Task494] preview palette forced to bubblegum (mode=${AME494_THEME_MODE})"
  xcrun simctl spawn "$ame494_device" defaults write "$ame494_bundle" general.theme_mode -int "$AME494_THEME_MODE" >/dev/null 2>&1 || true
}
# 还原：腿毕删除注入键（读侧缺键回落 mode 0 默认），避免污染后续腿/后续
#   run。失败 early-return 路径不还原（下一腿/下一轮注入即覆盖，幂等无害）。
ame494_theme_restore() {
  local ame494_device="$1" ame494_bundle="$2"
  xcrun simctl spawn "$ame494_device" defaults delete "$ame494_bundle" general.theme_mode >/dev/null 2>&1 || true
  echo "[Task494] preview palette key deleted (general.theme_mode reset)"
}

# ─────────────────────────────────────────────────────────────
# syntax 模式：迁移面语法门禁
#   入选口径 = Natives 全树 .m（★Task494 扩口径：find 递归，排除 external/
#   ThirdParty/terracotta/Preview 四子树——外部依赖/三方源码/terracotta 桥/
#   预览桩区均非迁移面）且引用了 AmeTheme.h 或 Fluent* 组件
#   （即 7.0-UI 全部迁移成果）；7.0-UI-8 起加入 ZL2Theme.h 面（ZL2 对标系
#   页面全部引用 ZL2Theme 令牌层，不入口径则 3000+ 行新代码零门禁）；
#   游戏域/外部依赖文件不在迁移面，不拖入。
# ─────────────────────────────────────────────────────────────
syntax_mode() {
  echo "== UI Fluent 语法门禁（-fsyntax-only，迁移面）=="
  local files=()
  # ★Task494：收集口径 Natives/*.m → find Natives -name '*.m'（子目录 TU
  #   入门：AI/ authenticator/ installer/ 等今后落地 UI 面文件自动纳管）；
  #   四子树排除面见上注；命中判定仍走原 grep 过滤器（逐字不动）。
  #   sort 保序（原 ls 口径字母序，find 不保序；报告行序稳定可比）。
  while IFS= read -r f; do
    files+=("$f")
  done < <(find "$NATIVES" -name '*.m' \
      -not -path "$NATIVES/external/*" \
      -not -path "$NATIVES/ThirdParty/*" \
      -not -path "$NATIVES/terracotta/*" \
      -not -path "$NATIVES/Preview/*" \
      2>/dev/null | sort | while IFS= read -r f; do
    if grep -lq -e '"AmeTheme\.h"' -e '"Fluent[A-Z]' -e '"ZL2Theme\.h"' "$f" 2>/dev/null; then echo "$f"; fi
  # ★Task340：AMEFluentTheme 面退役（用户澄清 Fluent 重设计只落 fluent-ui 插件，
  #   不落启动器代码；启动器主页回归 ZL2Theme 令牌）
  done)

  echo "迁移面文件数: ${#files[@]}"
  if [[ ${#files[@]} -eq 0 ]]; then
    echo "✗ 未发现迁移面文件（口径失效？）"
    FAIL=1
    return
  fi

  local bad=0 ame494_skip=0
  for f in "${files[@]}"; do
    local base log
    base="$(basename "$f")"
    log="$OUT/syntax-${base}.log"
    if xcrun clang -fsyntax-only "${COMMON[@]}" "$f" 2>"$log"; then
      echo "  ✓ $base"
      rm -f "$log"
    elif grep -q "fatal error: '.*' file not found" "$log" 2>/dev/null; then
      # ★Task494：头链缺失 SKIP→显式失败 + 白名单放行。原分支无条件记 SKIP
      #   不算失败 = 报告判定盲区（"迁移面外的头链缺失（如游戏域 C 头）——
      #   记 SKIP 不算失败"）；新口径：basename 在 scripts/syntax_leg_
      #   allowlist.txt 在册才记 SKIP（迁移面外、出包 job 全量编译覆盖），
      #   不在册 = 与下方真实错误同款失败路径（##[error] [syntax] 直出）。
      if ame494_allowlist_has "$base"; then
        echo "  ⚠ SKIP ${base}（头链缺失在白名单，出包 job 全量编译覆盖）"
        rm -f "$log"
        ame494_skip=$((ame494_skip + 1))
      else
        echo "  ✗ ${base}（头链缺失且未入白名单 scripts/syntax_leg_allowlist.txt）"
        cat "$log" || true
        sed 's/^/##[error] [syntax] /' "$log" || true
        bad=$((bad + 1))
        FAIL=1
      fi
    else
      echo "  ✗ $base"
      cat "$log" || true
      # ★Task414：失败明细以 ##[error] 直出 = check-run annotations 可读（取证通道，
      #   run 42643918763 冒烟失败但产物路由 404 取证不可达的教训）
      sed 's/^/##[error] [syntax] /' "$log" || true
      bad=$((bad + 1))
      FAIL=1
    fi
  done
  echo "== 语法门禁结果: $(( ${#files[@]} - bad - ame494_skip )) 通过 / ${ame494_skip} SKIP(白名单) / ${bad} 失败 =="
  # ★Task494：SKIP>0 打 WARN 提示收敛，同屏输出「如何补白名单」说明
  if [[ "$ame494_skip" -gt 0 ]]; then
    echo "##[warning] [Task494] syntax 腿 SKIP=${ame494_skip}（白名单放行，非零即 WARN 提示收敛）"
    echo "[Task494] 如何补白名单：缺头文件若属迁移面外（头链由出包 job gmake package 全量编译覆盖），把其 basename 追加到 scripts/syntax_leg_allowlist.txt（一行一个，# 为注释）；可补齐头链/加 -I 的优先修编译面，勿扩册。"
  fi
}

# ─────────────────────────────────────────────────────────────
# ★Task429 N8（第六版报告）：桩签名漂移防线（Preview/ZL2PagesStub.m ↔ 真实 .h）
#   语义（grep 级断言，shell 无编译器仲裁的替代口径）：桩 TU 的手写同名类
#   声明"签名照抄真实 .h 逐条对表"（桩文件头分账纪律）此前仅靠人眼——真实
#   头改签名（加参/改 completion 形态/退役选择器）时桩侧静默漂移，而预览
#   harness 照常链接（方法调用运行时动态绑定，链接期只查类名与 C 符号）
#   = 假绿。本门禁做双侧 grep 断言：
#     · 正向对：真实 .h 声明片段在位 + 桩 TU 同片段在位（多行声明用 anchor
#       + 行窗匹配）；
#     · 负向对（WorldService）：真实头与桩都不得出现 expectedSHA1——"无参
#       侧多参"同样是漂移；
#     · respondsToSelector 消费契约面：消费方守卫的选择器必须在真实 .h
#       实名在位（防守卫对象被静默更名 = 守卫恒跳过假绿）。
#   粒度 = 声明行关键片段（grep -F 定长匹配，规避 typedef 与内联 block
#   形态差异的逐字符误报——ModService completion 走 ModDownloadHandler
#   typedef，桩侧内联展开为同 ABI block，属分账纪律许可形态）；完整签名
#   一致性由 preview 腿桩 TU -fsyntax-only 编译期承接。
# ─────────────────────────────────────────────────────────────
stub_signature_gate() {
  echo "== ★Task429 N8 桩签名漂移防线（Preview/ZL2PagesStub.m ↔ 真实 .h）=="
  local stub="$NATIVES/Preview/ZL2PagesStub.m"
  local ame429_bad=0
  # ame429_sig_pair <label> <header-relpath> <anchor-frag> <probe-frag> <window>
  #   window=0 → 真实头与桩各自整文件 grep -F probe-frag；
  #   window=N → 先 grep -F anchor，再在其后 N 行窗内 grep -F probe-frag
  #   （双侧同 anchor/同窗 = 多行声明形态对表）。
  #   ★pipefail 卫生：窗内匹配先落变量再单段 grep（grep|grep -q 在
  #   set -o pipefail 下有 SIGPIPE 141 假阴性雷——小文件虽难触发，仍收口）
  ame429_sig_pair() {
    local ame429_label="$1" ame429_hdr="$2" ame429_anchor="$3" ame429_probe="$4" ame429_win="$5"
    local ame429_hdr_path="$NATIVES/$ame429_hdr"
    if [[ ! -f "$ame429_hdr_path" ]]; then
      echo "  ✗ [$ame429_label] 真实头缺席: $ame429_hdr"
      ame429_bad=$((ame429_bad + 1)); return
    fi
    local ame429_ctx
    if [[ "$ame429_win" -eq 0 ]]; then
      if ! grep -Fq "$ame429_probe" "$ame429_hdr_path"; then
        echo "  ✗ [$ame429_label] 真实头缺片段: $ame429_hdr :: $ame429_probe"
        ame429_bad=$((ame429_bad + 1)); return
      fi
      if ! grep -Fq "$ame429_probe" "$stub"; then
        echo "  ✗ [$ame429_label] 桩 TU 缺片段: $ame429_probe"
        ame429_bad=$((ame429_bad + 1)); return
      fi
    else
      ame429_ctx="$(grep -A"$ame429_win" -F "$ame429_anchor" "$ame429_hdr_path" || true)"
      if ! grep -Fq "$ame429_probe" <<<"$ame429_ctx"; then
        echo "  ✗ [$ame429_label] 真实头 anchor 后 ${ame429_win} 行窗缺片段: $ame429_anchor → $ame429_probe"
        ame429_bad=$((ame429_bad + 1)); return
      fi
      ame429_ctx="$(grep -A"$ame429_win" -F "$ame429_anchor" "$stub" || true)"
      if ! grep -Fq "$ame429_probe" <<<"$ame429_ctx"; then
        echo "  ✗ [$ame429_label] 桩 TU anchor 后 ${ame429_win} 行窗缺片段: $ame429_anchor → $ame429_probe"
        ame429_bad=$((ame429_bad + 1)); return
      fi
    fi
    echo "  ✓ [$ame429_label]"
  }
  # API 双源（桩 §"API 双源 签名照抄"族）
  ame429_sig_pair "ModrinthAPI 异步搜索 searchModWithFilters:completion:" \
    "installer/modpack/ModrinthAPI.h" \
    "searchModWithFilters:(NSDictionary *)filters" "searchModWithFilters:(NSDictionary *)filters" 0
  ame429_sig_pair "CurseForgeAPI 异步搜索 searchModWithFilters:completion:" \
    "installer/modpack/CurseForgeAPI.h" \
    "searchModWithFilters:(NSDictionary *)filters" "searchModWithFilters:(NSDictionary *)filters" 0
  # 下载服务四件（桩 §"下载服务四件 各 download 签名照真实 .h"族）
  ame429_sig_pair "ModService downloadMod 带 expectedSHA1" \
    "ModService.h" "downloadMod:(ModItem *)mod" "expectedSHA1:" 4
  ame429_sig_pair "ShaderService downloadShader 带 expectedSHA1" \
    "ShaderService.h" "downloadShader:(ShaderItem *)shader" "expectedSHA1:" 4
  ame429_sig_pair "ResourcePackService downloadResourcePack 带 expectedSHA1" \
    "ResourcePackService.h" "downloadResourcePack:(ResourcePackItem *)item" "expectedSHA1:" 4
  # 负向对：WorldService 无 expectedSHA1（双侧）——无参侧多参 = 同样漂移
  #   （同款 pipefail 卫生：先落变量再判）
  local ame429_world_hdr ame429_world_stub
  ame429_world_hdr="$(grep -A4 -F "downloadWorld:(WorldItem *)item" "$NATIVES/WorldService.h" || true)"
  ame429_world_stub="$(grep -A4 -F "downloadWorld:(WorldItem *)item" "$stub" || true)"
  if grep -Fq "expectedSHA1:" <<<"$ame429_world_hdr"; then
    echo "  ✗ [WorldService downloadWorld 无 expectedSHA1（负断言）] 真实头多出 expectedSHA1"
    ame429_bad=$((ame429_bad + 1))
  elif grep -Fq "expectedSHA1:" <<<"$ame429_world_stub"; then
    echo "  ✗ [WorldService downloadWorld 无 expectedSHA1（负断言）] 桩 TU 多出 expectedSHA1"
    ame429_bad=$((ame429_bad + 1))
  else
    echo "  ✓ [WorldService downloadWorld 无 expectedSHA1（双侧负断言）]"
  fi
  # 镜像中心（桩 §"镜像中心 桩参数以 NSInteger 承载（同 ABI）"——
  #   枚举参数形态差异属分账纪律许可，selector 级对表）
  ame429_sig_pair "PLMirrorCenter legacySourceTokenForType:" \
    "PLMirrorCenter.h" "legacySourceTokenForType:" "legacySourceTokenForType:" 0
  # ★Task430（一代 issue#24 链接面）：PLComponentService ame430 助手桩签名
  #   对表（ZL2GameAddonsViewController 真壳 TU 新引用类符号——桩 §Task430 族）
  ame429_sig_pair "PLComponentService ame430_launchwrapperLibraryForOptiFineJar:" \
    "PLComponentService.h" "ame430_launchwrapperLibraryForOptiFineJar:" "ame430_launchwrapperLibraryForOptiFineJar:" 0
  # ★Task434 A1（应用图标导入链回归修复）：ZL2SettingPages ame434 流程引用
  #   ImageCropperViewController 真类符号（真 TU 在 CMakeLists 主构建、不在
  #   preview 编译清单）→ 桩 §Task434 族新增；真 .h 单行声明，窗 0 定长匹配。
  ame429_sig_pair "ImageCropperViewController initWithImage:" \
    "ImageCropperViewController.h" "initWithImage:(UIImage *)image" "initWithImage:(UIImage *)image" 0
  ame429_sig_pair "ImageCropperViewController completionHandler 裁剪回调" \
    "ImageCropperViewController.h" "void (^completionHandler)(UIImage * _Nullable croppedImage)" "void (^completionHandler)(UIImage * _Nullable croppedImage)" 0
  # respondsToSelector 消费契约面（★Task429 N6b 消费口：消费方守卫的选择器
  #   必须在真实 .h 实名在位，防守卫对象被静默更名 = 守卫恒跳过假绿；桩侧
  #   不实现该成员、消费方守卫跳过 = 分账纪律既有口径，不做桩侧断言）
  if grep -Fq "ame428_takeLastCategoryFallbackSlug" "$NATIVES/installer/modpack/CurseForgeAPI.h"; then
    echo "  ✓ [CurseForgeAPI ame428_takeLastCategoryFallbackSlug（N6b 消费契约）]"
  else
    echo "  ✗ [CurseForgeAPI ame428_takeLastCategoryFallbackSlug（N6b 消费契约）] 真实头缺声明"
    ame429_bad=$((ame429_bad + 1))
  fi
  if [[ "$ame429_bad" -ne 0 ]]; then
    echo "  == 桩签名防线结果: $ame429_bad 项漂移 =="
    FAIL=1
    return
  fi
  echo "== 桩签名防线结果: 全部对表 =="
}

# ─────────────────────────────────────────────────────────────
# preview 模式：编译 harness → 模拟器安装启动 → 逐页浅/深截图
#   harness = AmeTheme + Fluent 组件 8 件（Task343：LauncherMenuViewController 随旧壳退役摘除）
#   + Preview/AmeFluentPreviewMain.m（服务桩内嵌，见该文件头注释）
#   + Preview/ZL2PagesStub.m（7.0-UI-9 四页桩 TU）。
#   7.0-UI-9-e 起槽位 1-4 换装 ZL2 四功能页真实 VC；7.0-UI-10-c 起壳为
#   40pt 顶栏镜像 + 横屏（组件陈列页退役），逐页冷启动（-zl2page）五页
#   各截浅/深两态共 10 张。
# ─────────────────────────────────────────────────────────────
preview_mode() {
  echo "== UI Fluent 预览（模拟器渲染冒烟）=="

  local sources=(
    AmeTheme   # ★Task340：AMEFluentTheme 退役（重设计只落 fluent-ui 远程插件）
    FluentButton FluentCard FluentListCell FluentTextField
    FluentToast FluentSegmentedControl FluentProgress FluentBanner
    ZL2Theme ZL2RailView ZL2HomeViewController
    AmeFlowSelectView                 # ★ Task393 封面流选择器（★ Task401 更名+横轴化：账户横排/版本竖排共用）
    ZL2DownloadViewController ZL2VersionsViewController
    ZL2AccountsViewController ZL2SettingsViewController
    ZL2SkinPreviewView   # ★Task413：账户页内嵌皮肤 3D 预览（ZL2AccountsViewController 引用其类符号，冒烟固定清单缺席 = _OBJC_CLASS_$ 未定义判例；Y 轴翻转根修版）
    ZL2AssetSearchViewController   # 7.0-UI-10：下载页资产搜索组件（.h+.m，与下载页同轮落地）
    ZL2AggregatedSearchService     # ★Task428（4.3）：聚合档双源并行服务（ZL2AssetSearchViewController
                                   #   import 它——固定清单缺席 = _OBJC_CLASS_$ 未定义，ZL2SkinPreviewView 判例同族）
    ZL2VersionListPage             # ★Task436 批次三：参数化版本列表新页（ZL2AssetSearch/ZL2SearchId push 点
                                   #   消费其类符号——CI 判例 N+14：新 TU 落地必同步本清单，缺席 = 链接腿
                                   #   _OBJC_CLASS_$ 未定义；Task413/428 判例同族第三次触发）。
                                   #   ★Task437-r2/r3/r4 三波实录：其表达式级引用的 IconLoader/
                                   #   InlineMessageView/ModLoaderIconHelper/ModItem/PLMirrorCenter
                                   #   五类 ZL2PagesStub 桩全供（:124/:717/:1082/:1168/:1210）——
                                   #   补真身反而 duplicate symbol（判例 N+16：新 TU 落地先查桩面，
                                   #   桩已供 = 只补真身缺项，引用类走桩）
    ZL2M3Kit                       # 7.0-UI-12：MD3 功能组件库（搜索/chip/开关/对话框/弹层）
    ZL2GameDownloadViewController  # 7.0-UI-12：游戏 M3 下载页（旧 DownloadViewController 退场）
    ZL2GameAddonsViewController    # 7.0-UI-14：Addons 加载器选择屏（选版后加载器组合+安装分发）
    ZL2SearchIdViewController      # 7.0-UI-14：按项目 ID 直查页（下载左轨第 6 项）
    ZL2FavoritesStore              # 7.0-UI-14：收藏仓库（plist 快照，搜索卡心形/收藏页共用）
    installer/FabricUtils          # Task336：Addons 页直装执行器（ame336 页内联安装新依赖）
    ZL2ShellViewController         # ★Task417：真壳本体入预览（-zl2shell real 真类渲染 +
                                   #   probe 页真 ZL2ShellNavItem 字形管线；镜像不可信教训的结构性终点：
                                   #   真机 10pt vs CI 镜像 20pt 两倍差 = 镜像自绘图标从未经过真管线）
    ZL2FestivalEffects            # ★Task428（8.2）：节日粒子层（ZL2ShellViewController import 它；
                                   #   getPrefObject 桩 = AmeFluentPreviewMain 既有服务桩）
    ZL2AnimationKit                  # ★Task429（9.2）：MD3 动效四件（ZL2ShellViewController/ZL2M3Kit import 它）
                                  # ★Task429-r6：ZL2BackgroundHost 不入本清单——ZL2PagesStub.m:1698
                                  #   已有同名类桩（F 工位手写家法），真 TU 并编 = duplicate
                                  #   symbol 判例；真类语法面由 -fsyntax-only 全量腿覆盖。
    AmeUIImageColors              # ★Task429（8.1）：壁纸主色提取（ZL2DynamicPalette import 它）
    AmeHCTPalette                 # ★Task429（8.1）：HCT 色域生成色板（ZL2DynamicPalette import 它）
    ZL2DynamicPalette             # ★Task429（8.1）：主题中枢（+load 向 ZL2Theme 覆盖点注册；
                                   #   mode=0 默认时 overlay 不激活，零观感回归）
  )
  local objs=()
  for s in "${sources[@]}"; do
    local base; base="$(basename "$s")"   # Task336：支持 installer/ 子目录 TU（.o 平铺 OUT）
    echo "  编译 $s.m"
    if ! xcrun clang -c "${COMMON[@]}" "$NATIVES/$s.m" -o "$OUT/$base.o" 2>"$OUT/compile-$base.log"; then
      echo "  ✗ $s.m 编译失败:"
      cat "$OUT/compile-$base.log" || true
      sed 's/^/##[error] [preview-compile] /' "$OUT/compile-$base.log" || true
      FAIL=1
      return
    fi
    objs+=("$OUT/$base.o")
  done

  echo "  编译 Preview/AmeFluentPreviewMain.m"
  if ! xcrun clang -c "${COMMON[@]}" "$NATIVES/Preview/AmeFluentPreviewMain.m" -o "$OUT/AmeFluentPreviewMain.o" 2>"$OUT/compile-main.log"; then
    echo "  ✗ harness 编译失败:"
    cat "$OUT/compile-main.log" || true
    sed 's/^/##[error] [preview-main] /' "$OUT/compile-main.log" || true
    FAIL=1
    return
  fi

  echo "  编译 Preview/ZL2PagesStub.m（ZL2 四页桩 TU，不进 CMakeLists）"
  if ! xcrun clang -c "${COMMON[@]}" "$NATIVES/Preview/ZL2PagesStub.m" -o "$OUT/ZL2PagesStub.o" 2>"$OUT/compile-stub.log"; then
    echo "  ✗ ZL2 桩 TU 编译失败:"
    cat "$OUT/compile-stub.log" || true
    sed 's/^/##[error] [preview-stub] /' "$OUT/compile-stub.log" || true
    FAIL=1
    return
  fi

  # ★Task441-r2：harness 驱动引用导入链真类（ModpackUtils/UZKArchive）——preview
  #   链接面同样补导入链对象（死代码于预览语境，零行为差异）
  ame441_ensure_import_chain
  if [[ "$FAIL" -ne 0 ]]; then return; fi
  echo "  链接 AmeFluentPreview"
  # CoreGraphics/QuartzCore 必须显式链接：CGAffineTransform（Toast/Banner/侧栏弹跳）
  # 与 CALayer/CABasicAnimation（Progress/Card 阴影）符号不在 UIKit 内；
  # 7.0-UI-9-e 补 AuthenticationServices（账户页 ASWebAuthenticationSession MSA 流）
  # 与 UniformTypeIdentifiers（设置页 UTType 文档选择器）——本脚本不用 -fmodules，
  # 无自动链接
  if ! xcrun clang -isysroot "$SDK_SIM" -target "${ARCH}-apple-ios14.0-simulator" \
      -framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore \
      -framework AuthenticationServices -framework UniformTypeIdentifiers \
      -framework CoreHaptics \
      -o "$OUT/AmeFluentPreview" \
      "${objs[@]}" "${AME441_CHAIN_OBJS[@]}" "$OUT/AmeFluentPreviewMain.o" "$OUT/ZL2PagesStub.o" 2>"$OUT/link.log"; then
    echo "  ✗ 链接失败:"
    head -80 "$OUT/link.log" || true
    sed 's/^/##[error] [link] /' "$OUT/link.log" | head -40 || true
    FAIL=1
    return
  fi

  local app="$OUT/AmeFluentPreview.app"
  mkdir -p "$app"
  cp "$OUT/AmeFluentPreview" "$app/AmeFluentPreview"
  cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>com.prisma-devs.ame-fluent-preview</string>
  <key>CFBundleExecutable</key><string>AmeFluentPreview</string>
  <key>CFBundleName</key><string>AmeFluentPreview</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
  <key>MinimumOSVersion</key><string>14.0</string>
  <key>UILaunchScreen</key><dict/>
  <key>UIRequiresFullScreen</key><true/>
  <!-- ★Task418：摘除 Portrait（只横 = iPad 启动必横；Task417 四张 iPad 图
       竖屏 + sips 反转假横屏的根因之一。仅 harness 生效，主 app 不在此） -->
  <key>UISupportedInterfaceOrientations</key>
  <array>
    <string>UIInterfaceOrientationLandscapeLeft</string>
    <string>UIInterfaceOrientationLandscapeRight</string>
  </array>
</dict>
</plist>
PLIST
  codesign --force --sign - "$app" >/dev/null 2>&1 || true

  # ── 选模拟器：优先已 booted，其次可用 iPhone ──
  # ★Task418-r4：优先 Max 机（横屏 956pt ≥ 880 宽幅阈值 = 账户页宽幅
  #   studio 卡+多行在主腿确定性覆盖，零 sim 窗口化变量）；无 Max 回落任意 iPhone。
  local device=""
  device="$(xcrun simctl list devices booted 2>/dev/null | grep -oE '[0-9A-F-]{36}' | head -1 || true)"
  if [[ -z "${device:-}" ]]; then
    device="$(xcrun simctl list devices available 2>/dev/null | grep 'iPhone' | grep 'Max' | grep -oE '[0-9A-F-]{36}' | head -1 || true)"
  fi
  if [[ -z "${device:-}" ]]; then
    device="$(xcrun simctl list devices available 2>/dev/null | grep 'iPhone' | grep -oE '[0-9A-F-]{36}' | head -1 || true)"
  fi
  if [[ -z "$device" ]]; then
    echo "✗ 未找到可用 iPhone 模拟器"
    FAIL=1
    return
  fi
  xcrun simctl terminate "$device" com.prisma-devs.ame-fluent-preview >/dev/null 2>&1 || true
  echo "  模拟器 UDID: $device"

  xcrun simctl boot "$device" 2>/dev/null || true
  xcrun simctl bootstatus "$device" -b >/dev/null 2>&1 || true
  xcrun simctl install "$device" "$app" || { echo "✗ 安装失败"; FAIL=1; return; }

  # ★Task494：harness 启动前注入泡泡糖预设（install 后容器在位；defaults
  #   写 general.theme_mode 与 harness getPrefInt 桩读侧同构；一次注入覆盖
  #   本腿全部 launch，腿毕 ame494_theme_restore 还原）
  ame494_theme_inject "$device" com.prisma-devs.ame-fluent-preview

  # ── 逐页截图（7.0-UI-9-e；7.0-UI-10-c 去组件页收敛五页）：每页冷启动
  #    （-zl2page 预选顶栏镜像页）→ 浅色截 → 深色截 → 还原浅色；
  #    5 页 × 2 态共 10 张，命名 ame-zl2-<page>-<mode>.png。harness 恒横屏
  #    （AppDelegate supportedInterfaceOrientationsForWindow 强制，截图尺寸
  #    随设备/横置方向而定）。桩链路：下载/版本页空注册表空任务（胶囊隐藏/
  #    空态），账户页空沙盒（未登录空列表），设置页静态组卡——均为可验收
  #    的初始视觉。
  # ★ Task400：versionpicker 专用页退役（版本/账户双滚轮原地驻主页右栏，
  #    home 截图即含双滚轮——预览沙盒假账户×4/假实例×4 注入不变）
  local pages=(home download versions accounts settings probe)   # ★Task417 +probe 字形阶梯探针页
  local p page_launch_out
  for p in "${pages[@]}"; do
    xcrun simctl terminate "$device" com.prisma-devs.ame-fluent-preview >/dev/null 2>&1 || true
    # ★Task418-r5：accounts 腿 console-pty 直捕（[Ame418] shell-side 帧报告 =
    #   行高 74 数值仲裁入产物；其余页维持无采捕快路径）
    local ame418_conpid=""
    if [[ "$p" == "accounts" ]]; then
      xcrun simctl launch --console-pty "$device" com.prisma-devs.ame-fluent-preview -zl2page "$p" > "$OUT/console-iphone-$p.log" 2>&1 &
      ame418_conpid=$!
    fi
    if [[ -n "${ame418_conpid:-}" ]]; then
      sleep 4
    elif page_launch_out="$(xcrun simctl launch "$device" com.prisma-devs.ame-fluent-preview -zl2page "$p" 2>&1)"; then
      echo "  启动 OK[$p]: $page_launch_out"
    else
      echo "✗ 启动失败[$p]: $page_launch_out"
      echo "##[error] [launch-$p] $page_launch_out"
      FAIL=1
      return
    fi

    sleep 4
    # 崩溃哨兵（r11 重写）：宿主级 pgrep（模拟器 app=宿主进程，比 simctl spawn
    # launchctl list 稳定——run 39654817069 实证 launchctl 存在漏报 app 的竞态假
    # 阴性：同一 PID 在 console-pty 重挂时仍存活）。
    # ★Task486：等进程出现最长 30s——4 连启冷启实测 ~10s（12-02 取证），旧
    #   3×1s≈3s 窗在冷启下必假阴性（"launch 成功但进程已亡"误判同族再+1）。
    local alive=0 li
    for li in $(seq 1 30); do
      if pgrep -f "AmeFluentPreview.app" >/dev/null 2>&1; then alive=1; break; fi
      sleep 1
    done
    if [ "$alive" -ne 1 ]; then
      echo "✗ 存活检查失败[see-log]：launch 成功但进程已亡（启动即崩）"
      echo "── launchctl list 原始输出（前 15 行，验证命令可用性）:"
      xcrun simctl spawn "$device" launchctl list 2>&1 | head -15
      echo "── DiagnosticReports 最近 13 项:"
      ls -lt ~/Library/Logs/DiagnosticReports/ 2>/dev/null | head -13
      for f in $(ls -t ~/Library/Logs/DiagnosticReports/*.ips 2>/dev/null | head -3); do
        echo "── 崩溃报告(最近): $f"
        # ★Task486：量词全改 ≤250——BSD grep 重复上限 255，超限分支（260/400/600）
        #   整条交替式静默失配 = 取证面恒空（#274/#275 取证期实锚判例）
        grep -aoE '"exception"[^}]{0,250}|"asi":\{[^}]{0,250}|Application Specific Information[^}]{0,250}|unrecognized selector[^"]{0,140}|dyld[^"]{0,200}|"terminationDetails":"[^"]{0,250}' "$f" | head -15
      done
      # console-pty 直捕（取证期临时）：app 的 stdout/stderr 原样落日志，崩溃
      # 栈/NSException reason/dyld 报错直接可见；后台+超时自杀防阻塞
      xcrun simctl launch --console-pty "$device" com.prisma-devs.ame-fluent-preview -zl2page "$p" > "$OUT/console-$p.log" 2>&1 &
      local conpid=$!
      sleep 6
      kill "$conpid" 2>/dev/null || true
      wait "$conpid" 2>/dev/null || true
      echo "── console-pty 直捕[$p]（首 80 行）:"
      head -80 "$OUT/console-$p.log" 2>/dev/null || echo "  （无输出）"
      # ★Task414：崩溃取证走 annotations（产物路由 404 期间唯一稳定通道）
      sed 's/^/##[error] [console-'$p'] /' "$OUT/console-$p.log" 2>/dev/null | head -40 || true
      echo "── 模拟器统一日志（ame-fluent 相关，近 4 分钟）:"
      xcrun simctl spawn "$device" log show --last 4m --style compact --predicate 'eventMessage CONTAINS[c] "ame-fluent" OR processImagePath CONTAINS[c] "ame-fluent"' 2>/dev/null | grep -aiE "exit|kill|crash|terminat|launch|bootstrapp|runningboard" | head -30
      FAIL=1
      return
    fi
    # 截图归正：app 横置渲染于竖屏 framebuffer（LandscapeRight 内容顶边=设备右缘），
    # simctl 抓原生竖屏缓冲 → sips 逆时针 90°（-r 270）归正为真横屏交付图
    xcrun simctl io "$device" screenshot "$OUT/ame-zl2-$p-light.png" >/dev/null 2>&1 \
      && ame418_orient_landscape "$OUT/ame-zl2-$p-light.png" \
      && echo "  ✓ 截图[$p/浅色]: $OUT/ame-zl2-$p-light.png"

    xcrun simctl ui "$device" appearance dark >/dev/null 2>&1 || true
    sleep 2
    xcrun simctl io "$device" screenshot "$OUT/ame-zl2-$p-dark.png" >/dev/null 2>&1 \
      && ame418_orient_landscape "$OUT/ame-zl2-$p-dark.png" \
      && echo "  ✓ 截图[$p/深色]: $OUT/ame-zl2-$p-dark.png"
    # ★Task418-r5：accounts 采捕进程用毕即收（pty 悬挂 = job 墙钟 cancelled
    #   r1 判例同源）
    if [[ -n "${ame418_conpid:-}" ]]; then
      kill "$ame418_conpid" 2>/dev/null || true
      wait "$ame418_conpid" 2>/dev/null || true
      echo "  ✓ console[iphone/$p]: $OUT/console-iphone-$p.log"
    fi
    xcrun simctl ui "$device" appearance light >/dev/null 2>&1 || true
  done

  # ── fui NavigationView 镜像轨（★Task414 第 23 轮复诉⑥「你不会运用预览吗」：
  #    fui 左栏 rail 自本轮起可截图验收——64 折叠窗格 + 图标 24 恒定 + 选中
  #    surfaceContainerHighest 抬升在 fluent-dark 暗板下的真实观感；工作室/
  #    账户页暗板同帧覆盖。★Task416 第 24 轮复诉「折叠侧边栏会把图标大小也
  #    调节了」：新增展开态镜像轨（-zl2pane expanded = 280 宽 + 标签），折叠
  #    /展开同帧对比 = 图标 24pt 两态恒定的直接图证）──
  local fp
  for fp in home accounts; do
    xcrun simctl terminate "$device" com.prisma-devs.ame-fluent-preview >/dev/null 2>&1 || true
    if page_launch_out="$(xcrun simctl launch "$device" com.prisma-devs.ame-fluent-preview -zl2page "$fp" -zl2shell nav -zl2theme fluent-dark 2>&1)"; then
      echo "  启动 OK[nav/$fp]: $page_launch_out"
    else
      echo "✗ 启动失败[nav/$fp]: $page_launch_out"
      FAIL=1
      return
    fi
    sleep 4
    local alive2 fl2
    alive2=0
    # ★Task486：同款 30s 等进程窗（冷启 ~10s，旧 3×1s 必假阴性）
    for fl2 in $(seq 1 30); do
      if pgrep -f "AmeFluentPreview.app" >/dev/null 2>&1; then alive2=1; break; fi
      sleep 1
    done
    if [ "$alive2" -ne 1 ]; then
      echo "✗ 存活检查失败[nav/$fp]：launch 成功但进程已亡（启动即崩）"
      echo "##[error] [alive-nav-$fp] 进程已亡（启动即崩）"
      FAIL=1
      return
    fi
    xcrun simctl ui "$device" appearance dark >/dev/null 2>&1 || true
    sleep 2
    xcrun simctl io "$device" screenshot "$OUT/ame-zl2-nav-fluent-$fp-dark.png" >/dev/null 2>&1 \
      && ame418_orient_landscape "$OUT/ame-zl2-nav-fluent-$fp-dark.png" \
      && echo "  ✓ 截图[nav/$fp/fluent-dark]: $OUT/ame-zl2-nav-fluent-$fp-dark.png"
    xcrun simctl ui "$device" appearance light >/dev/null 2>&1 || true
  done

  # ★Task416 展开态镜像轨（折叠 vs 展开同轮对比：图标 24pt 恒定图证）
  xcrun simctl terminate "$device" com.prisma-devs.ame-fluent-preview >/dev/null 2>&1 || true
  if page_launch_out="$(xcrun simctl launch "$device" com.prisma-devs.ame-fluent-preview -zl2page home -zl2shell nav -zl2theme fluent-dark -zl2pane expanded 2>&1)"; then
    echo "  启动 OK[nav-expanded/home]: $page_launch_out"
  else
    echo "✗ 启动失败[nav-expanded/home]: $page_launch_out"
    FAIL=1
    return
  fi
  sleep 4
  xcrun simctl ui "$device" appearance dark >/dev/null 2>&1 || true
  sleep 2
  xcrun simctl io "$device" screenshot "$OUT/ame-zl2-nav-fluent-home-expanded-dark.png" >/dev/null 2>&1 \
    && ame418_orient_landscape "$OUT/ame-zl2-nav-fluent-home-expanded-dark.png" \
    && echo "  ✓ 截图[nav-expanded/home/fluent-dark]: $OUT/ame-zl2-nav-fluent-home-expanded-dark.png"
  xcrun simctl ui "$device" appearance light >/dev/null 2>&1 || true

  # ── ★Task417 真壳本体腿（-zl2shell real）：真 ZL2ShellViewController +
  #    fui 四族令牌真路径，折叠态（真机用户口径）——CI 截图从此验证真壳
  #    真字形管线（403/405/412/413 四轮修复首次可被截图仲裁）──
  xcrun simctl terminate "$device" com.prisma-devs.ame-fluent-preview >/dev/null 2>&1 || true
  # ★Task417-r5：console-pty 直捕真壳 stdout/stderr（log show 漏采判例：
  #   run 169/170/171 三轮 [Ame417] shell 行均未入 sim 日志库，唯探针行入
  #   = 采样不可靠；console-pty 直捕 = 取证通道确定性，Task414 崩溃取证
  #   同款通道）
  xcrun simctl launch --console-pty "$device" com.prisma-devs.ame-fluent-preview -zl2page home -zl2shell real > "$OUT/console-real.log" 2>&1 &
  local realpid=$!
  sleep 6
  xcrun simctl ui "$device" appearance dark >/dev/null 2>&1 || true
  sleep 2
  xcrun simctl io "$device" screenshot "$OUT/ame-zl2-real-nav-home-dark.png" >/dev/null 2>&1 \
    && ame418_orient_landscape "$OUT/ame-zl2-real-nav-home-dark.png" \
    && echo "  ✓ 截图[real/home/fluent-dark]: $OUT/ame-zl2-real-nav-home-dark.png"
  xcrun simctl ui "$device" appearance light >/dev/null 2>&1 || true
  grep -aE "Ame417|Ame404|Ame388" "$OUT/console-real.log" | head -8 || true
  kill "$realpid" 2>/dev/null || true
  wait "$realpid" 2>/dev/null || true
  # [Ame417]/[ZL2SkinPreview] 日志取证（真类字形读数 + 3D 装配面数数值直出）
  xcrun simctl spawn "$device" log show --last 12m --style compact \
    --predicate 'eventMessage CONTAINS "Ame417" OR eventMessage CONTAINS "ZL2SkinPreview" OR eventMessage CONTAINS "Ame404"' \
    > "$OUT/ame417-diag.log" 2>/dev/null || true
  grep -aE "Ame417|ZL2SkinPreview|Ame404" "$OUT/ame417-diag.log" | tail -20 || true

  xcrun simctl terminate "$device" com.prisma-devs.ame-fluent-preview >/dev/null 2>&1 || true
  # ★Task494：腿毕还原（删注入键，避免污染后续腿/后续 run）
  ame494_theme_restore "$device" com.prisma-devs.ame-fluent-preview
  echo "== 预览冒烟完成（bare 六页浅/深 12 张 + fui nav 镜像 2 张 + 展开态 1 张 + 真壳 1 张 = 16 张截图即视觉验收）=="

  # ── ★Task417 iPad 仿真腿：真机用户是 iPad（IMG_0611/0612 = 1180×820pt
  #    @2x 横屏），而既往冒烟只跑 iPhone 模拟器 = iPad 尺寸类从未被截图验证
  #    ——本轮起 iPad 可用即跑（无可回退跳过，不阻塞门禁）：真壳折叠/展开 +
  #    探针页 + 账户页（写实皮+帽层 3D）四张 iPad 尺寸图 = 尺寸类对勘证据链──
  local ipad_udid=""
  # ★Task418-r2/r3/r4 iPad Wide 现造：iPad sim 默认 Stage Manager 窗口化
  #   （三轮 480×320 实锤，与 runtime 无关）→ devicetype 动态探测（r3 硬编码
  #   12.9-inch-6th-gen 在 Xcode 26 清单缺席 = create 静默失败实锤）+ stderr
  #   落盘存证；仍失败回落选型器（26 窗口化腿仍出图但不覆盖宽幅）。
  local ame418_dt=""
  ame418_dt="$(xcrun simctl list devicetypes 2>/dev/null | grep -oE 'com\.apple\.CoreSimulator\.SimDeviceType\.iPad-Pro-[A-Za-z0-9-]+' | head -1 || true)"
  if [[ -z "${ame418_dt:-}" ]]; then
    ame418_dt="$(xcrun simctl list devicetypes 2>/dev/null | grep -oE 'com\.apple\.CoreSimulator\.SimDeviceType\.iPad-Air-[A-Za-z0-9-]+' | head -1 || true)"
  fi
  local ame418_ipad_created=0
  if [[ -n "${ame418_dt:-}" ]]; then
    # ★r5：create 失败时错误文本打在 stdout（r4 实锤被当 UDID 用）→ 输出
    #   必过 UUID 校验才收；M4 系优先（M5/16GB 不兼容 iOS 18.6 = r4 实锤）
    local ame418_dt_try=""
    for ame418_dt_try in iPad-Pro-13-inch-M4 iPad-Pro-11-inch-M4 iPad-Pro-12-9-inch-6th-generation iPad-Pro-11-inch-4th-generation iPad-Air-11-inch-M2 iPad-Air-5th-generation; do
      ipad_udid="$(xcrun simctl create "Ame418 iPad Wide" \
          "com.apple.CoreSimulator.SimDeviceType.${ame418_dt_try}" \
          "com.apple.CoreSimulator.SimRuntime.iOS-18-6" 2>"$OUT/ame418_ipad_create.log" || true)"
      if [[ "${ipad_udid:-}" =~ ^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$ ]]; then
        ame418_ipad_created=1
        echo "  iPad Wide created: $ipad_udid ($ame418_dt_try)"
        break
      fi
      ipad_udid=""
    done
    [[ "$ame418_ipad_created" != "1" ]] && echo "  ⚠ iPad Wide 创建失败（所有 devicetype 候选，末错: $(head -c 160 "$OUT/ame418_ipad_create.log" 2>/dev/null || true)）"
  fi
  if [[ -z "${ipad_udid:-}" ]]; then
  ipad_udid="$(xcrun simctl list devices available 2>/dev/null | awk '
    /^--/ { rt=$0; next }
    /iPad/ {
      if (match($0, /[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}/)) {
        udid = substr($0, RSTART, RLENGTH)
        if (rt ~ /-- iOS 1[0-8]/ && !found) { print udid; found = 1; exit }
        if (alt == "" && rt !~ /-- iOS 26/) alt = udid
      }
    }
    END { if (!found && alt != "") print alt }
  ' | head -1)"
  fi
  if [[ -n "${ipad_udid:-}" ]]; then
    echo "== iPad leg (UDID: ${ipad_udid}) =="   # ★Task417-r4：纯 ASCII 边界（macOS bash 3.2 多字节名吞并雷：${var}）全角）中被吞入变量名 = unbound 假象）
    xcrun simctl boot "$ipad_udid" 2>/dev/null || true
    xcrun simctl bootstatus "$ipad_udid" -b >/dev/null 2>&1 || true
    xcrun simctl install "$ipad_udid" "$app" || { echo "✗ iPad 安装失败（iPad 腿跳过，不阻塞）"; xcrun simctl delete "$ipad_udid" 2>/dev/null || true; return; }
    # ★Task494：iPad 腿同样注入（另一设备另一容器，须单独写入；截图随
    #   泡泡糖预设出图）
    ame494_theme_inject "$ipad_udid" com.prisma-devs.ame-fluent-preview
    local ip
    for ip in "real-collapsed:home -zl2shell real" \
              "real-expanded:home -zl2shell real -zl2pane expanded" \
              "probe:probe" \
              "accounts:accounts"; do
      local ip_name="${ip%%:*}"
      local ip_args="${ip#*:}"
      xcrun simctl terminate "$ipad_udid" com.prisma-devs.ame-fluent-preview >/dev/null 2>&1 || true
      # ★Task418：console-pty 直捕（[Ame418] 帧诊断/scene bounds/[ZL2SkinPreview]
      #   装配读数落盘 = 截图+数值双证；Task417-r5 真壳腿判例同款）
      xcrun simctl launch --console-pty "$ipad_udid" com.prisma-devs.ame-fluent-preview -zl2page $ip_args > "$OUT/console-ipad-$ip_name.log" 2>&1 &
      local ame418_ptypid=$!   # ★Task418-r2：pty 后台进程截后必 kill（r1 实锤：四条 pty 悬挂持住 job → 25min 墙钟 cancelled，脚本本体其实全 success）
      sleep 5
      xcrun simctl ui "$ipad_udid" appearance dark >/dev/null 2>&1 || true
      sleep 2
      xcrun simctl io "$ipad_udid" screenshot "$OUT/ame-zl2-$ip_name-ipad-dark.png" >/dev/null 2>&1 \
        && ame418_orient_landscape "$OUT/ame-zl2-$ip_name-ipad-dark.png" \
        && echo "  ✓ 截图[ipad/$ip_name]: $OUT/ame-zl2-$ip_name-ipad-dark.png"   # ★Task418 固定 -r 270 退役（自动正向：真横屏 canvas 不动/竖 canvas 转正）
      kill "$ame418_ptypid" 2>/dev/null || true
      wait "$ame418_ptypid" 2>/dev/null || true
    done
    # ★Task494：iPad 腿毕还原（删注入键；现造设备随后 delete，预置设备保持洁净）
    ame494_theme_restore "$ipad_udid" com.prisma-devs.ame-fluent-preview
    xcrun simctl ui "$ipad_udid" appearance light >/dev/null 2>&1 || true
    xcrun simctl terminate "$ipad_udid" com.prisma-devs.ame-fluent-preview >/dev/null 2>&1 || true
    xcrun simctl shutdown "$ipad_udid" >/dev/null 2>&1 || true
    # ★Task418-r3：本轮现造的设备用毕即删（runner 不留残骸；选型器路径的
    #   预置设备不动）
    if [[ "$ame418_ipad_created" == "1" ]]; then
      xcrun simctl delete "$ipad_udid" >/dev/null 2>&1 || true
    fi
  else
    echo "  ⚠ 无可用 iPad 模拟器（iPad 腿跳过）"
  fi
}

# ─────────────────────────────────────────────────────────────
# ★Task441-r2 导入链对象共享构建（preview/shell 两腿共用，幂等——CI 判例
#   N+21：UnzipKit 1.9 布局 = Source/*.m + Lib/MiniZip/*.c，仓库无 UnzipKit/
#   子目录路径；include 面钉 pin 链优先防 vendored 三头与源码版本偏斜）
# ─────────────────────────────────────────────────────────────
ame441_ensure_import_chain() {
  AME441_CHAIN_OBJS=()   # ★Task441-r7（判例 N+25）：函数内重置——all 模式 preview/shell 双调用重复追加 = duplicate symbol 全家桶
  local ame441_uzk="$OUT/UnzipKit-src"
  if [[ ! -f "$ame441_uzk/Source/UZKArchive.m" ]]; then
    rm -rf "$ame441_uzk"
    if ! git clone --quiet --depth 1 --branch "1.9" https://github.com/abbeycode/UnzipKit "$ame441_uzk" 2>"$OUT/unzipkit-clone.log"; then
      git clone --quiet --depth 1 https://github.com/abbeycode/UnzipKit "$ame441_uzk" 2>>"$OUT/unzipkit-clone.log" \
        || { echo "✗ UnzipKit 源码获取失败:"; cat "$OUT/unzipkit-clone.log"; FAIL=1; return; }
    fi
    git -C "$ame441_uzk" rev-parse HEAD > "$OUT/unzipkit-commit.txt" 2>/dev/null || true
  fi
  echo "  UnzipKit 源码 pin: $(cat "$OUT/unzipkit-commit.txt" 2>/dev/null || echo unknown)"

  local ame441_uzinc=(-I"$ame441_uzk/Source" -I"$ame441_uzk/Lib/MiniZip" -I"$NATIVES/external/UnzipKit")
  local ame441_s ame441_base ame441_uzm ame441_uzbase
  local ame441_chain=(
    ZL2GamePath
    ModpackImportService
    installer/modpack/ModpackUtils
    PLDownloadClient
  )
  for ame441_s in "${ame441_chain[@]}"; do
    ame441_base="$(basename "$ame441_s")"
    if [[ ! -f "$OUT/shellobj-$ame441_base.o" ]]; then
      if ! xcrun clang -c "${ame441_uzinc[@]}" "${COMMON[@]}" "$NATIVES/$ame441_s.m" \
          -o "$OUT/shellobj-$ame441_base.o" 2>"$OUT/compile-shell-$ame441_base.log"; then
        echo "  ✗ $ame441_s.m 编译失败:"
        cat "$OUT/compile-shell-$ame441_base.log" || true
        sed 's/^/##[error] [shell-compile] /' "$OUT/compile-shell-$ame441_base.log" | head -20 || true
        FAIL=1
        return
      fi
    fi
    AME441_CHAIN_OBJS+=("$OUT/shellobj-$ame441_base.o")
  done
  # UnzipKit 真源码（Source/**/*.m 含 Extensions 子目录 + Lib/MiniZip C；排除测试/示例）
  while IFS= read -r ame441_uzm; do
    ame441_uzbase="$(basename "$ame441_uzm" .m)"
    if [[ ! -f "$OUT/shellobj-uzk-$ame441_uzbase.o" ]]; then
      # ★Task441-r3（判例 N+22）：UnzipKit 源头 Private.h/Macros.h 用 @import os.log
      #   ——本脚本无模块化编译面，需 -fmodules + 独立缓存路径；Extensions 子目录
      #   include（UZKArchive.m:14 NSURL+UnzipKitExtensions.h）
      if ! xcrun clang -c "${ame441_uzinc[@]}" -I"$ame441_uzk/Source/Extensions" \
          -fmodules -fmodules-cache-path="$OUT/mcache" \
          "${COMMON[@]}" -Wno-deprecated-declarations \
          "$ame441_uzm" -o "$OUT/shellobj-uzk-$ame441_uzbase.o" 2>"$OUT/compile-uzk-$ame441_uzbase.log"; then
        echo "  ✗ UnzipKit TU 编译失败: $ame441_uzm"
        cat "$OUT/compile-uzk-$ame441_uzbase.log" || true
        FAIL=1
        return
      fi
    fi
    AME441_CHAIN_OBJS+=("$OUT/shellobj-uzk-$ame441_uzbase.o")
  done < <(find "$ame441_uzk/Source" -name '*.m' -not -path '*Test*' -not -path '*Demo*' 2>/dev/null)
  while IFS= read -r ame441_uzm; do
    ame441_uzbase="$(basename "$ame441_uzm" .c)"
    if [[ ! -f "$OUT/shellobj-uzkc-$ame441_uzbase.o" ]]; then
      if ! xcrun clang -c "${ame441_uzinc[@]}" -isysroot "$SDK_SIM" -target "${ARCH}-apple-ios14.0-simulator" \
          "$ame441_uzm" -o "$OUT/shellobj-uzkc-$ame441_uzbase.o" 2>>"$OUT/compile-uzkc.log"; then
        echo "  ✗ minizip C 编译失败: $ame441_uzm"
        cat "$OUT/compile-uzkc.log" || true
        FAIL=1
        return
      fi
    fi
    AME441_CHAIN_OBJS+=("$OUT/shellobj-uzkc-$ame441_uzbase.o")
  done < <(find "$ame441_uzk/Lib/MiniZip" -name '*.c' 2>/dev/null)
}

# ─────────────────────────────────────────────────────────────
# ★Task441 批次四：门禁第四腿（真壳冒烟，第五次移交落地）
#   真壳 TU 全量链接（壳层七页 + 版本列表新页 + 整合包导入链全部真 TU 无桩）
#   → 模拟器启动（-zl2shell real -ame441Smoke）→ 七页步进遍历 → 新入口遍历
#   → 五件构造损坏 JSON 回归样本（name 数字/hash 非字典/projectID null/
#   minecraft:123/files:"x"，真实 ModpackImportService parse + installModLoader
#   4001 守卫 + ModpackUtils ame439 取消式 URL 推导）。
#   桩面合规：服务桩三件仅 Preview 目标（ZL2PagesStub.m Ame441ShellSmoke 区）。
#   UnzipKit 预编 framework 为设备片（Mach-O arm64 device slice）——模拟器腿
#   用钉 pin 真 UnzipKit 源码编译（非桩；commit sha 落 unzipkit-commit.txt）。
#   验收 = console-pty 日志 grep "[ame441-smoke] ALL PASS"：CI 红灯拦截
#   「编译过但运行崩」（第 11 期 2.2 节类型缺陷合入前被拦）。
#   TU 清单为 preview_mode 固定清单的同源镜像（判例 N+14 家法：新 TU 落地两处
#   清单必同步）+ 真壳腿追加三件。
# ─────────────────────────────────────────────────────────────
shell_mode() {
  echo "== ★Task441 第四腿：真壳冒烟（simulator）=="

  # ① 导入链对象（共享构建：UnzipKit pin + 三件真 TU；幂等缓存）
  ame441_ensure_import_chain
  if [[ "$FAIL" -ne 0 ]]; then return; fi
  local ame441_objs=("${AME441_CHAIN_OBJS[@]}")

  # ② 编译：preview 固定清单同源镜像（33 TU，N+14 家法两处清单必同步）
  local ame441_sources=(
    AmeTheme FluentButton FluentCard FluentListCell FluentTextField
    FluentToast FluentSegmentedControl FluentProgress FluentBanner
    ZL2Theme ZL2RailView ZL2HomeViewController AmeFlowSelectView
    ZL2DownloadViewController ZL2VersionsViewController
    ZL2AccountsViewController ZL2SettingsViewController ZL2SkinPreviewView
    ZL2AssetSearchViewController ZL2AggregatedSearchService ZL2VersionListPage
    ZL2M3Kit ZL2GameDownloadViewController ZL2GameAddonsViewController
    ZL2SearchIdViewController ZL2FavoritesStore installer/FabricUtils
    ZL2ShellViewController ZL2FestivalEffects ZL2AnimationKit
    AmeUIImageColors AmeHCTPalette ZL2DynamicPalette
  )
  local ame441_s ame441_base
  for ame441_s in "${ame441_sources[@]}"; do
    ame441_base="$(basename "$ame441_s")"
    if [[ ! -f "$OUT/shellobj-$ame441_base.o" ]]; then
      if ! xcrun clang -c "${COMMON[@]}" "$NATIVES/$ame441_s.m" \
          -o "$OUT/shellobj-$ame441_base.o" 2>"$OUT/compile-shell-$ame441_base.log"; then
        echo "  ✗ $ame441_s.m 编译失败:"
        cat "$OUT/compile-shell-$ame441_base.log" || true
        sed 's/^/##[error] [shell-compile] /' "$OUT/compile-shell-$ame441_base.log" | head -20 || true
        FAIL=1
        return
      fi
    fi
    ame441_objs+=("$OUT/shellobj-$ame441_base.o")
  done

  echo "  编译 Preview/AmeFluentPreviewMain.m + ZL2PagesStub.m（shell 腿复用同 harness/桩 TU）"
  for ame441_s in "Preview/AmeFluentPreviewMain" "Preview/ZL2PagesStub"; do
    ame441_base="$(basename "$ame441_s")"
    if [[ ! -f "$OUT/shellobj-$ame441_base.o" ]]; then
      if ! xcrun clang -c "${COMMON[@]}" "$NATIVES/$ame441_s.m" \
          -o "$OUT/shellobj-$ame441_base.o" 2>"$OUT/compile-shell-$ame441_base.log"; then
        echo "  ✗ $ame441_s.m 编译失败:"
        cat "$OUT/compile-shell-$ame441_base.log" || true
        FAIL=1
        return
      fi
    fi
    ame441_objs+=("$OUT/shellobj-$ame441_base.o")
  done


  # ③ 链接（同 preview 框架面 + libz：minizip 原生 zlib 依赖）
  if ! xcrun clang -isysroot "$SDK_SIM" -target "${ARCH}-apple-ios14.0-simulator" \
      -framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore \
      -framework AuthenticationServices -framework UniformTypeIdentifiers \
      -framework CoreHaptics -lz \
      -o "$OUT/AmeShellSmoke" \
      "${ame441_objs[@]}" 2>"$OUT/link-shell.log"; then
    echo "  ✗ shell 腿链接失败:"
    head -80 "$OUT/link-shell.log" || true
    sed 's/^/##[error] [shell-link] /' "$OUT/link-shell.log" | head -40 || true
    FAIL=1
    return
  fi

  local app="$OUT/AmeShellSmoke.app"
  mkdir -p "$app"
  cp "$OUT/AmeShellSmoke" "$app/AmeShellSmoke"
  cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>com.prisma-devs.ame-shell-smoke</string>
  <key>CFBundleExecutable</key><string>AmeShellSmoke</string>
  <key>CFBundleName</key><string>AmeShellSmoke</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
  <key>MinimumOSVersion</key><string>14.0</string>
  <key>UILaunchScreen</key><dict/>
  <key>UISupportedInterfaceOrientations</key>
  <array>
    <string>UIInterfaceOrientationLandscapeLeft</string>
    <string>UIInterfaceOrientationLandscapeRight</string>
    <string>UIInterfaceOrientationPortrait</string>
  </array>
</dict>
</plist>
PLIST
  codesign --force --sign - "$app" >/dev/null 2>&1 || true

  # ④ 模拟器启动 + 标记等待（七页步进 + 样本链全真 TU，冷启动上限 120s）
  local device=""
  device="$(xcrun simctl list devices booted 2>/dev/null | grep -oE '[0-9A-F-]{36}' | head -1 || true)"
  if [[ -z "${device:-}" ]]; then
    device="$(xcrun simctl list devices available 2>/dev/null | grep 'iPhone' | grep 'Max' | grep -oE '[0-9A-F-]{36}' | head -1 || true)"
  fi
  if [[ -z "${device:-}" ]]; then
    device="$(xcrun simctl list devices available 2>/dev/null | grep 'iPhone' | grep -oE '[0-9A-F-]{36}' | head -1 || true)"
  fi
  if [[ -z "$device" ]]; then
    echo "✗ 未找到可用 iPhone 模拟器"
    FAIL=1
    return
  fi
  xcrun simctl terminate "$device" com.prisma-devs.ame-shell-smoke >/dev/null 2>&1 || true
  xcrun simctl boot "$device" 2>/dev/null || true
  xcrun simctl bootstatus "$device" -b >/dev/null 2>&1 || true
  xcrun simctl install "$device" "$app" || { echo "✗ shell 腿安装失败"; FAIL=1; return; }
  # ★Task494：shell 腿 harness 启动前注入泡泡糖预设（AmeShellSmoke 是独立
  #   bundle-id = 独立容器，须单独写；桩读侧 NSUserDefaults 同构，真壳
  #   ZL2DynamicPalette overlay 随 mode 生效）
  ame494_theme_inject "$device" com.prisma-devs.ame-shell-smoke
  echo "  shell 腿模拟器 UDID: ${device}（真壳 -zl2shell real -ame441Smoke）"

  # ★Task441-r10 两段式取证（判例 N+27：--console-pty 后台捕获对启动即亡进程
  #   零输出且无崩溃报告——改非 pty 启动 + 统一日志轮询 + 进程存活哨兵）
  if ! xcrun simctl launch "$device" com.prisma-devs.ame-shell-smoke \
      -zl2shell real -ame441Smoke > "$OUT/shell-launch.log" 2>&1; then
    echo "✗ shell 腿启动失败:"
    cat "$OUT/shell-launch.log" || true
    sed 's/^/##[error] [shell-launch] /' "$OUT/shell-launch.log" | head -10 || true
    FAIL=1
    return
  fi
  echo "  launch OK: $(cat "$OUT/shell-launch.log")"
  local ame441_ok=0 ame441_try ame441_alive=1
  local ame441_logq='eventMessage CONTAINS "ame441-smoke"'
  for ame441_try in $(seq 1 60); do
    if xcrun simctl spawn "$device" log show --last 3m --style compact \
        --predicate "$ame441_logq" 2>/dev/null | grep -q "ALL PASS"; then
      ame441_ok=1
      break
    fi
    if xcrun simctl spawn "$device" log show --last 3m --style compact \
        --predicate "$ame441_logq" 2>/dev/null | grep -q "] FAIL"; then
      break
    fi
    if ! pgrep -f "AmeShellSmoke.app" >/dev/null 2>&1; then
      ame441_alive=0
      # ★Task441-r12（判例 N+28）：进程亡后再做一次统一日志终判——驱动 exit(0)
      #   快于 logd 刷盘+轮询节奏时，ALL PASS 标记在下一轮才可见（r11 实锤：
      #   16:19:44.8 ALL PASS 落日志、16:19:52 pgrep 先断误判失败）
      sleep 3
      if xcrun simctl spawn "$device" log show --last 5m --style compact \
          --predicate "$ame441_logq" 2>/dev/null | grep -q "ALL PASS"; then
        ame441_ok=1
      fi
      break
    fi
    sleep 2
  done
  # 统一日志取证落盘（本 app 全量相关行，成功/失败同路径可审计）
  xcrun simctl spawn "$device" log show --last 6m --style compact \
      --predicate 'processImagePath CONTAINS "AmeShellSmoke"' \
      > "$OUT/console-shell-smoke.log" 2>&1 || true

  if [[ "$ame441_ok" != "1" ]]; then
    echo "✗ 第四腿真壳冒烟失败（ALL PASS 标记未达/进程中途亡；存活=${ame441_alive}）"
    echo "── shell-launch.log:"
    cat "$OUT/shell-launch.log" 2>/dev/null || true
    echo "── 统一日志 [AmeShellSmoke 相关]（尾部 80 行）:"
    tail -80 "$OUT/console-shell-smoke.log" 2>/dev/null | head -80 || echo "  （无输出）"
    sed 's/^/##[error] [shell-smoke] /' "$OUT/console-shell-smoke.log" 2>/dev/null | tail -40 || true
    echo "── DiagnosticReports 全列（近 10）:"
    ls -lt ~/Library/Logs/DiagnosticReports/ 2>/dev/null | head -10
    for f in $(ls -t ~/Library/Logs/DiagnosticReports/AmeShellSmoke*.ips 2>/dev/null | head -2); do
      echo "── 崩溃报告: $f"
      # ★Task486：同款量词 ≤250 收敛（BSD grep 255 上限，取证面恒空同族）
      grep -aoE '"exception"[^}]{0,250}|"asi":\{[^}]{0,250}|Application Specific Information[^}]{0,250}|unrecognized selector[^"]{0,140}|dyld[^"]{0,200}' "$f" | head -15
    done
    FAIL=1
    return
  fi
  echo "  ✓ 第四腿 ALL PASS：$(grep -c 'ame441-smoke] ok' "$OUT/console-shell-smoke.log" 2>/dev/null || echo 0) 步标记"
  xcrun simctl terminate "$device" com.prisma-devs.ame-shell-smoke >/dev/null 2>&1 || true
  # ★Task494：腿毕还原（删注入键，避免污染后续腿/后续 run）
  ame494_theme_restore "$device" com.prisma-devs.ame-shell-smoke
}

case "$MODE" in
  syntax)  syntax_mode; stub_signature_gate ;;   # ★Task429 N8：语法腿同轮跑桩签名防线（无模拟器依赖）
  preview) preview_mode ;;
  shell)   shell_mode ;;    # ★Task441 批次四：真壳冒烟独立腿（可单独跑，UnzipKit 钉 pin 自取）
  all)     syntax_mode; stub_signature_gate; preview_mode; shell_mode ;;
  *) echo "用法: $0 [syntax|preview|shell|all]"; exit 2 ;;
esac

if [[ "$FAIL" -ne 0 ]]; then
  echo "✗ UI Fluent 冒烟存在失败项"
  exit 1
fi
echo "✓ UI Fluent 冒烟全部通过"
