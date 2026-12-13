# libMobileGL.dylib / libMoltenVK.dylib 产物出处档案（Task469）

- 升级轮：Task469 · 2026-11-23（用户钦定「继续优化和真正的升级渲染器」）
- libMobileGL.dylib
  - sha256: `fd907f655061aaa919970e372d3514924423cb8213ea6692a11749bd0db68c60`
  - size: 16447088 B（旧代 e7a8043b… = 85757760 B 未剥离构建，同轮退役）
  - 构建: GIT@8df5508 · Timestamp 2026-10-16T06:50:27 · vulkan-sdk-1.4.321.0-49-g07244428 基线
  - 来源: Ynnyny/MobileGL-fix（Witch-Launcher 的 MobileGL fork）@ 8df55081
    「fix(ios): DirectGLES MetalANGLE GLES32 shim + loader/EGL iOS fixes」
    （上游 = MobileGL-Dev/MobileGL，Desktop OpenGL 4.6 over DirectVulkan/DirectGLES，
    Magma = Vulkan 后端 / Espryt = GLES 后端）
  - 自带修复面: MC 26.3 几何/UI 间歇性损坏修复（fff9d639 resident buffer ordering）+
    VMA 块尺寸配置（a5201690）+ iOS loader/EGL 修复 + MetalANGLE GLES32 shim（8df55081）
- libMoltenVK.dylib
  - sha256: `3378bf8d6fd1e5bdc9bb4ae5b6c8157e3f0f9529c0c3719d483d610d2cdceba1`
  - size: 14769224 B（旧代 73cb7379… = 4904816 B 同轮退役）
  - 与新 dylib 同仓配套（Vulkan 1.4 SDK 配套面），@rpath/libMoltenVK.dylib 运行时解析
- 幽灵旋钮转正: MOBILEGL_MAGMA_VMA_BLOCK_SIZE_MB（默认32，钳8..256）/
  MOBILEGL_LARGE_BUFFER_ADOPT_MB（默认4，钳1..64）/ MOBILEGL_ANGLE_BACKEND（tgles|vulkan）
  —— fork 源码级实锚（MobileGL/ConfigLoader.cpp + MG_Util/BackendLoaders/OpenGL/Loader.cpp）
- 门禁: scripts/ame468_selfcheck.py S10（尺寸 + sha256 + GIT@ 标记 + 本档案互证）；
  装机日志锚 [JavaLauncher] Task469: MobileGL perf knobs applied
- 旧代出处（留档）: Amethyst-iOS-MyRemastered vendor 线，sha256 e7a8043b…（85757760 B，
  GIT@874b9e8 · 2026-09-05T02:34:22）

## C++ 运行时伴侣对（Task470 补装）

- 补装轮：Task470 · 2026-11-23（装机判例 mclo.gs/9gW8EeL——Task469 换装后首启
  「Loading library OpenGL」UnsatisfiedLinkError 定谳：dylib 升代了，运行时没跟上）
- libc++_cxx23.dylib
  - sha256: `7243bc688668be68...`（size: 1134848 B）
  - 来源: Witch-Launcher/Witch_launcher@main `Natives/resources/Frameworks/`
    （同仓同构建环境 = fork dylib 的 ABI 伴生面，原仓库按惯例随包）
  - 依赖闭包（Mach-O 手解）: @rpath/libc++abi_cxx23.dylib（伴侣对内闭环）+
    /usr/lib/libSystem.B.dylib（OS）
- libc++abi_cxx23.dylib
  - sha256: `bfb6ddabd3b7aeae...`（size: 349104 B）
  - 来源: 同上
  - 依赖闭包: /usr/lib/libSystem.B.dylib（OS）= 叶子
- 解析链: 主执行档 @executable_path/Frameworks rpath → app Frameworks 目录
  （9gW8EeL 装机日志 dyld tried 列表同族路径实证在场）；libMobileGL.dylib 的
  LC_RPATH `/Volumes/project/...`（构建机残留路径）设备上恒 miss，无害冗余，
  留档不改二进制（签名面稳定性优先）
- 全 Frameworks 目录 Mach-O 依赖闭包门: scripts/task470_runtime_verify.py
  （R3 段——全部 dylib 的 LC_LOAD_DYLIB 逐一判定 OS/bundled/rpath-bundled）
- 装机日志锚: [JavaLauncher] Task470: MobileGL C++ runtime companion pair:
  libc++_cxx23=1 libc++abi_cxx23=1（缺失时附 WARNING + UnsatisfiedLinkError 签名）

## Task487 二进制补丁代（glslang convertSwizzle 空对象守卫）

- 补丁轮：Task487 · 2026-12-05（装机五连 GlslangToSpv 空指针定谳后用户钦定
  「我就是要 MobileGlues」——启动器侧旋钮（async/tier 梯）穷尽于 Task485/486，
  唯一出路是把 dylib 本体修好）
- libMobileGL.dylib（vendored 与 renderer-repo 1.0.1 插件包同源同补丁）
  - sha256: `2849008007723cfb2f013662ec8b85104a2207746f84e25dc974a5daf9ac9c23`
  - size: 16447088 B（不变，size-preserving 四字节补丁；字符串面零变化，
    GIT@8df5508 标记原样在场）
  - 基底: 上一节 fd907f65…（8df5508@2026-10-16）——仅一处指令替换，其余
    逐字节同源
  - 崩点定谳（hs_err_pid23916 逐字节 + capstone 反汇编实锚）: 崩点 =
    libMobileGL.dylib+0x52c8c0（dladdr 归因 GlslangToSpv@0x50e280+0x1e640，
    真实函数 = 匿名命名空间 TGlslangToSpvTraverser::convertSwizzle@0x52c8a0
    +0x20）；故障指令序 `ldr x8,[x0]; ldr x8,[x8,#0x1a0]; blr x8` = 对 null
    的 TIntermAggregate 引用做 getSequence() 虚调用（虚表 +0x1a0 槽位，GCC
    vtable dump 对账）。上游根因 = glslang GlslangToSpv.cpp:2431
    （visitBinary EOpVectorSwizzle）等三处 convertSwizzle 调用点
    （0x518bd0 visitUnary EOpInterpolateAtCentroid / 0x53099c
    createInvertedSwizzle）对 `getRight()->getAsAggregate()` 零判空直接解
    引用；首次 MakeCurrent 设备创建期 VulkanRenderer::InitializeBlitResources
    的内部 blit 程序链接在设备上踩中非 Aggregate 右子（Java 链
    Minecraft.<init>→GlBackend.createDevice→SDL_GL_MakeCurrent，Render
    thread 主线程）→ *nullptr 传入 convertSwizzle 首个虚调用即崩（x0=0
    si_addr=0 SEGV_ACCERR，与五连 hs_err 逐位吻合）
  - 补丁: 0x52c8bc `mov x19,x1`(AA0103F3) → `cbz x0,+0x104`(B4000820)，
    convertSwizzle 入口空判——null swizzle 节点直接跳 0x52c9c0 干净
    epilogue（restore+ret），空选择子软降级为下游编译/链接失败而非进程
    段错误；单一入口守卫覆盖全部三个调用点（验证下游：空 swizzle 向量在
    spv::Builder access-chain 机器内无害）
- 启动器侧配套（守卫代际归属）: Task485 守卫 eval/commit 收 activeDylibSha
  参数，marker 增加 dylibSha 字段；marker 代归属 ≠ 当前装载代（插件
  resolvedDylibPath ①优先 / vendored bundle ②回退，ame487 sha helper 对账）
  → generation reset（删 marker 复位）——旧代 hs_err 对修复代不再起梯，
  MobileGlues DirectVulkan 全功能档不再被旧代 stage 残留压档
- 门禁: scripts/task487_selfcheck.py（插件包 1.0.1 双仓指纹 + vendored
  补丁字 + 守卫源码面 + selftest 反向）入电池；ame468 S10 指纹重锚
  （fd907f65… → 28490080…，zip 载体 1.0.0 → 1.0.1）
- 装机锚点: 首启日志 `[JavaLauncher] Task487: glslang guard generation
  reset -- marker dylibSha=(pre-487 marker, no sha) vs active=2849008007723cfb`
  （存量 stage 残留设备一轮即复位）+ MobileGlues 档 DirectVulkan 会话
  不再段错误；后续新崩照常走 Task485 三级梯（marker 带 dylibSha 归属）

## Task490 · 2026-12-05 —— 渲染器通道收敛（钦定终局：MobileGL 只内置，插件仓只有 MobileGlues）

- 钦定: 用户原话「我就要内置 modilegl。插件只有 modilegluse」——MobileGL
  唯一渠道 = 本内置随包件（Natives/resources/Frameworks/libMobileGL.dylib，
  Task487 补丁代 28490080… 16447088B，字节零动）；渲染器仓库/插件仓库
  renderers[] 收敛为仅 mobileglues 2.0.22（真·MobileGlues，Task489 上架），
  mobilegl-dev 插件包（dev261205）双仓退役摘除。
- 版本体系留档: MobileGL = dev26xxxx（dev+YYMMDD，用户钦定形态）——
  仅在未来重新为 MobileGL 出插件包时启用（task489_renderer_pack.py 留档
  语义）；现行内置渠道版本随 app 构建代际（BuildTag）。
- App 层配套: PLRendererPluginService kPL490RetiredRendererIds 退役集
  （mobileglues-demo/mobileglues-dev/mobilegl-dev 三代历史包 = 同一
  MobileGL 本体的错名/纠名代）——渲染器列表不再收编（rendererChoiceOverrides
  过滤），存量选择键 ame_effective_renderer 按 Task138 守卫同款回落 auto
  → 内置本件（同一二进制行为等价）；管理页可见可卸载保形（文件零删除）。
- 装机锚点: 存量选中 mobileglues-dev/mobilegl-dev 的设备升级后渲染器
  列表只见内置 MobileGL（+可选安装的 MobileGlues 插件档），首启一次性
  提示（preference.warning.renderer_retired_plugin）+ 日志
  `[Prisma] Task490: renderer '…' is a retired MobileGL plugin generation`。

## Task496 · 2026-12-08 —— 内置 MobileGL 升级 dev 最新（用户钦定「把内置 mobilegl 更新到 dev 最新版本」）

- libMobileGL.dylib（Task496 补丁代）
  - sha256: `9eafd764c0becd0c43896222b9cc9861b5969c93b83945b41ca3d86565678c1c`
  - size: 16507104 B（Task487 补丁代 28490080… = 16447088 B 同轮退役）
  - 版本: **dev261101**（MobileGL = dev+YYMMDD 用户钦定形态）= 上游
    MobileGL-Dev/MobileGL dev 快照 GIT@45ed759（2026-11-01，比前代源
    GIT@8df5508 = 2026-09-28 新约 5 周；上游 release v26.11-alpha.1/.2
    仅 Android APK 载体，iOS 侧最新可得构建 = Witch-Launcher/Witch_launcher
    main Frameworks blob——其 0.0.6 预发行（2026-12-04）同源，直接 blob
    取件免 304MB 包下载）
  - 来源: Witch-Launcher/Witch_launcher @ main（Natives/resources/Frameworks/
    libMobileGL.dylib，最后变更 c8525f88b 2026-11-21「feat(ios): add direct
    Metal and ANGLE renderer support」）· 构建源 = MobileGL-Dev/MobileGL
    GIT@45ed759（dylib 内嵌 GIT 标记实锚）· 平台 LC_BUILD_VERSION plat=2
    (iOS) minos 14.0
  - 依赖闭包（Mach-O 手解）: @rpath/libc++_cxx23.dylib + @rpath/libc++abi_cxx23.dylib
    （Task470 伴侣对原样满足，名字逐字一致）+ @rpath/libMoltenVK.dylib
    （见下）+ 系统框架组（CoreGraphics/Foundation/QuartzCore/libobjc/libc++.1/
    libSystem）——**不依赖 libtinygl4angle**（Direct Metal/ANGLE 支持内嵌本体）
- libMoltenVK.dylib: **保持 Task469 代零动**（sha 3378bf8d… 14769224 B）
  ——配对决策：①zink26 插件会话的 MoltenVK 依赖经内置 Frameworks 解析，
  换件将扰动 zink26 已验证面（Task492-r13 装配链）；②新 MobileGL 的
  @rpath/libMoltenVK.dylib 按同名 install_name 解析到现役件（1.4 SDK
  导出面超集覆盖 Witch 配套 4.6MB 构建的 API 面）；③libc++ 伴侣对双零动
  （Task470 代，Witch 仓自 Task470 取件后无变更提交实锚）
- ★Task487 守卫重放（补丁随件换代）：上游 glslang fork（MobileGL-Dev/glslang
  main @ 2026-12-03 push）SPIRV/GlslangToSpv.cpp 三处 convertSwizzle 调用点
  **至今零判空**（L2431 visitBinary EOpVectorSwizzle / L5034 createRvalueSwizzle
  实锚，`*node->getRight()->getAsAggregate()` 裸引用绑定）——新构建不带
  Task487 守卫，装机必复发 SIGSEGV。本轮按符号表精确重放（新件未剥本地符号，
  42167 符号含 TGlslangToSpvTraverser::convertSwizzle 实锚）：
  - 函数: 0x536AA8-0x536C70（`__ZN12_GLOBAL__N_122TGlslangToSpvTraverser14
    convertSwizzleERKN7glslang16TIntermAggregateER…`）
  - 崩点指令序: 0x536AD0 `ldr x8,[x1]`（null node 虚表取）→ 0x536AD4
    `ldr x8,[x8,#0x1a0]`（getSequence 槽）→ 0x536ADC `blr x8`
  - 补丁: 0x536AC4 `add x29,sp,#0x70`（0x9101C3FD）→ `cbz x1,#0x536C48`
    （0xB4000C21）——null node 软降级为 void 早退（0x536C48 epilogue 与
    函数自身 b.lt 短 swizzle 早退同路），非空路径逐字节保形
    （ldr trio / str x0,[sp] / mov x19,x2 全原样）。牺牲指令选型：FP 装载
    全函数零 [x29] 引用（capstone 实锚），epilogue 经 [sp,#0x70] 恢复调用方
    x29/x30 不受影响（Task487 老件牺牲 mov x19,x1 同 spirit，新件寄存器
    分配不同——str x0,[sp] 有 0x536BE8 读槽非死存储、mov x19,x2 为 blr 后
    唯一向量锚均不可牺牲，逐一排除实锚留档）
  - 一补罩三调用点：守卫在 convertSwizzle 函数体内，visitBinary/createRvalueSwizzle
    等全部调用方的 null 引用绑定统一在此软降级（Task487 判例延续）
- 门禁: scripts/task496c_selfcheck.py（sha/size/GIT 标记/补丁字对账/依赖闭包/
  配套零动互证）+ ame468 S10 指纹换代（GIT@45ed759）+ task487 A1/A2 换代；
  装机日志锚 `[JavaLauncher] Task487: glslang guard generation reset --
  marker dylibSha=… vs active=9eafd764c0becd0c`（守卫代际归属机制保形）

## Task498 · 2026-12-08 —— MobileGL 渠道对调：内置升 12 月最新 dev261207，11 月版 dev261101 转插件仓回滚通道

- 钦定: 用户原话「不是上架，是替换内置的 modilegl，把之前 11 月的 modilegl 放到
  插件仓库」——Task497 的 mobilegl2612 插件条目（12 月版）转正为内置 vendored
  本体；原内置 11 月版转插件仓 = 回滚通道；mobilegl2612 插件条目双仓摘除
  （防复活，Task490 家法）。
- libMobileGL.dylib（Task498 内置代 = Task497 CI 源码构建本体转正）
  - sha256: `5d3081fae448eff9750fd69c57dcc1a90edc19b23d35ccd05b33d26ea9cd505f`
  - size: 18786176 B（Task496 补丁代 9eafd764… = 16507104 B 同轮转出插件仓留档）
  - 版本: **dev261207** = MobileGL-Dev/MobileGL @ 7a046099（2026-12-07 上游最新
    快照，mobilegl2612-build workflow 三轮真红 CI 源码构建产物，zip 载体原样取件）
  - Task487 血统守卫 = 源码级（scripts/mobilegl_glslang_guard.py part1/2 补丁器
    随源码进构建，marker `prisma-glslang-swizzle-nullguard-rev4` 二进制在场执法），
    本代免二进制 cbz 补丁；GIT@7a04609 内嵌实锚，GIT@45ed759 / GIT@8df5508 双消
  - 依赖闭包（Mach-O 手解）: @rpath/libc++_cxx23.dylib + @rpath/libc++abi_cxx23.dylib
    + @rpath/libMoltenVK.dylib + 系统框架组 —— 伴侣对全零动（Task469 MoltenVK
    3378bf8d… 14769224B / Task470 libc++ 对 7243bc68… + bfb6ddab…）
- libMobileGL.dylib（11 月版插件载体 = Task496 内置代原字节转出，零变化）
  - sha256: `9eafd764c0becd0c43896222b9cc9861b5969c93b83945b41ca3d86565678c1c`
  - 双仓上架: renderer-repo / plugin-repo plugins/mobilegl2611-dev261101.zip
    （manifest id=mobilegl2611 / version=dev261101 / rendererName="MobileGL dev261101 (iOS)"）
  - 语义: 回滚通道——安装后按装载序优先于内置 dev261207（并存不替换），11 月代
    行为（Task487 守卫二进制重放 0x536AC4 cbz x1）随包复活
- 门禁: scripts/task498_selfcheck.py（内置 12 月代指纹 + 插件包 11 月代指纹 +
  双仓镜像一致 + mobilegl2612 防复活）入电池；ame468 S10 / task435 S4b /
  task470 R4 / task475 C1 / task479 B1 / task487 A1 / task488 留档 /
  task489 B3 / task490 DEV 锚 / task495a C1 / task495b D1 / task495c A4.2-A4.3 /
  task496a B2 / task496b B2 / task496c A1 指纹换代（9eafd764→5d3081fa，
  16507104→18786176，GIT@45ed759→GIT@7a04609）
- 装机锚点: 首启日志 `[JavaLauncher] Task487: glslang guard generation reset --
  marker dylibSha=… vs active=5d3081fae448eff9`（守卫代际归属机制对新代自动复位）

## Task499 · 2026-12-08 —— 版本隔离影子根复活 + 隔离开关真键纠偏（MobileGL 本体零动轮）

- 本轮 libMobileGL.dylib 内置代零动：内置保持 **dev261207**
  `5d3081fae448eff9…` / 18786176 B（Task498 代延续）；插件仓回滚通道
  `mobilegl2611-dev261101.zip`（11 月代 `9eafd764c0becd0c…`）双仓字节零动；
  MoltenVK/libc++ 伴侣对零动。
- 本轮改动面（渲染器分发面零关）：
  ① 隔离消费链复活（Task484 退役的反面收口）——影子根
  `<root>/.prisma_isolated/<vid>/`（versions/libraries/assets 符号链接桥接主根
  = FML 12 game locator 口径满足，versions/versions 嵌套死穴结构性消除；
  mods/saves/config 指向 versions/<vid>/<item> = 版本夹即 .minecraft）；
  ② 隔离开关真键纠偏：internal.versionIsolation → general.versionIsolation
  （Task496 误判注册位置，读写两侧换到不存在键 = 开关从未落盘，用户复诉
  "点开就被关闭"）+ 设置侧回读校验；③ 版本详情页页级包拢 guide（iPad
  自适应）+ 主页版本详情死入口修复。
- 门禁: task496a A1-A3 / task473 A6 重锚（general. 前缀 + 回读校验锚）；
  BuildTag 代际清扫 27 文件 → Task499 · 2026-12-08；task498_selfcheck D1
  PROVENANCE 代条目换代（本条目）。
- 装机锚点: 隔离版本首启日志 `[Task499] isolated shadow created: …
  (vid=…, seeded=N)` + `[JavaLauncher] Task499: gameDir = … (isolated-shadow
  vid=… root=…)`；非隔离版本保持 `[JavaLauncher] Task484: gameDir = …
  (flat-single-root vid=…)`（行为零漂移）。

## Task500 · 2026-12-08 —— Iris/renderpearl GpuTexture glId 桥 agent + 全局越界自愈网（MobileGL 本体零动轮）

- 本轮 libMobileGL.dylib 内置代零动：内置保持 **dev261207**
  `5d3081fae448eff9…` / 18786176 B（Task498 代延续）；插件仓回滚通道
  `mobilegl2611-dev261101.zip`（11 月代 `9eafd764c0becd0c…`）双仓字节零动；
  MoltenVK/libc++ 伴侣对零动；glslang swizzle 判空守卫 marker（源码级 rev4）
  随 12 月代在场不受扰动。
- 本轮改动面（渲染器分发面零关）：
  ① PW2Cduc 崩溃根修（NeoForge 26.3.0.51-beta 整合包 Initializing game
  `NoSuchMethodError: GpuTexture.iris$getGlId()`，Iris mixin 链在 iOS JVM +
  MobileGL 底座环境断裂）——新建 irisbridge_agent（Task263 ShowdownAgent
  模板：premain ClassFileTransformer + ASM 9.7 relocated 内嵌
  com/prisma/shaded + COMPUTE_MAXS 直连体无帧），在 GpuTexture 首次 define
  前补 `public int iris$getGlId()` 桥（反射查 GL id，缺失回落 0 绝不抛，
  接口形态按 default method 注入，幂等跳过已存在方法）；jar 随 libs/ 进
  -cp（Task341/465 判例）+ JavaLauncher.m showdown 块后注册；
  ② UI 全局越界自愈网（用户钦定「全局只要有 UI 超出边界都可以上下滑动」）
  ——UIKit+hook.m viewDidLayoutSubviews 交换点：ZL2 页族越界 >24pt 两轮
  确认且无高覆盖滚动容器（≥70% 页高）→ 自动包竖向 UIScrollView（root 级
  约束快照重建：root/guide → contentLayoutGuide、child → content，幂等
  一次性）；已自滚页只落 sighting 取证日志；ZL2VersionListPage 顶部滚动区
  （hug@996 + 列表 ≥120pt 软下限 @997）与 ZL2AssetSearchViewController
  面板滚动（hug@996 + bottom-fill@995）两页结构手术（PW2Cduc 截图
  IMG_0856 病历）。
- 门禁: task500_selfcheck（A irisbridge 六门 + B UI 四门 + C 代际四门 +
  selftest 反向门）；BuildTag 代际清扫 33 文件 → Task500 · 2026-12-08；
  task498_selfcheck D1 PROVENANCE 代条目换代（本条目）。
- 装机锚点: Iris 整合包会话日志 `[JavaLauncher] Task500-A: irisbridge agent
  enabled (GpuTexture glId bridge armed)` + `[Task500-A] irisbridge-agent
  armed (...)`（+ 命中行 `[Task500-A] iris bridge: injected iris$getGlId() ->
  com.mojang.renderpearl.api.textures.GpuTexture`）——Initializing game
  NoSuchMethodError 崩溃消失；启动器日志 `[Task500-B] global overflow
  self-heal net installed (...)`；矮窗口越界页自动滚动或 sighting 日志在场。

## Task501 · 2026-12-09

- 本轮性质: **零动轮**（MobileGL/MobileGlues 渲染器分发面零触碰）——agent 内嵌
  ASM 升级（9.7 → 9.11.1）+ UI 自愈网 Task501-B 口径升级轮。
- 内置 MobileGL 指纹留档: 12 月版 dev261207
  `5d3081fae448eff9…` / 18786176 B（Task498/500 代延续）；插件仓回滚通道
  `mobilegl2611-dev261101.zip`（11 月代 `9eafd764c0becd0c…`）双仓字节零动；
  MoltenVK/libc++ 伴侣对零动。
- 本轮改动面（渲染器分发面零关）:
  ① Seg1BMv 病历（mclo.gs/Seg1BMv L681/L1000）——irisbridge 与 showdown 双
  agent 内嵌 ASM 9.7 不识 Java 25（major 69）类文件，MC 26.3 会话 transform
  当场 `IllegalArgumentException: Unsupported class file major version 69`
  → 桥未注入 → `NoSuchMethodError: GpuTexture.iris$getGlId()` 全文回归。
  ASM 9.8 起支持 Java 25（asm.ow2.io versions 判例），取 9.11.1（至 Java 28）；
  等长重定位（org/objectweb/asm ↔ com/prisma/shaded 17 字节，task263 判例）
  由 task501_asm_upgrade.py 字节手术落盘（Makefile 家法：Edit 工具禁用，
  TAB 血统校验继承 task500r2 判例）；asm-9.7 双 jar 退役出库。
  ② 自愈网 Task501-B 口径升级（用户复诊「上板块没自适应占满屏幕挡住下板块」）
  ——包裹判据精化：≥70% 页高整页一刀切 → 逐越界块自滚判定（≥60% 自高且
  ≥120pt 滚动容器 = 自滚可达不动，存在不自滚越界块才 wrap）；遮挡探针
  （log-only）：descendant 滚动容器被 z 序更晚兄弟子树遮盖 ≥60% =
  covered-scroll sighting（页类名 + 双方几何），兄弟重叠零越界形态首获感知；
  页面族 ZL2 → ZL2/PL（钦定口径「全局」）；sighting 台账升级为逐块
  类名+frame+自滚判定。
- 门禁: task501_selfcheck（A ASM 升级八门 + B 网口径升级六门 + C 代际四门 +
  selftest 反向门三探针）；BuildTag 代际清扫 33 文件 → Task501 · 2026-12-09；
  电池 105 → 107；task500_selfcheck A5/B3.1 门锚随代同步（ASM 版本锚 + 自愈网
  新口径锚）。
- 装机锚点: Iris 整合包会话日志 `[Task500-A] iris bridge: injected
  iris$getGlId() -> com.mojang.renderpearl.api.textures.GpuTexture` 必现
  （FAILED/Unsupported class file major version 行消失 = 本轮定谳）；启动器
  日志 `[Task500-B] global overflow self-heal net installed (ZL2/PL pages:
  per-child overflow wrap fallback + covered-scroll probe, Task501-B)` +
  病理页 `[Task501-B] covered-scroll sighted: <页类名> ...` 取证行。

## Task502 · 2026-12-09

- 本轮性质: **零动轮**（MobileGL/MobileGlues 渲染器分发面零触碰）——UI 病理
  修复轮（版本详情页头卡自高 hug@996 + 自愈网饿死探针 log-only）。
- 内置 MobileGL 指纹留档: 12 月版 dev261207
  `5d3081fae448eff9…` / 18786176 B（Task497 CI 源码构建产物，Task498 对调
  转正，Task499/500/501 代延续）；插件仓回滚通道 `mobilegl2611-dev261101.zip`
  （11 月代 `9eafd764c0becd0c…`）双仓字节零动；MoltenVK/libc++ 伴侣对零动。
- 本轮改动面（渲染器分发面零关）:
  ① IMG_0854 / mclo.gs/Zp77dRj 病历——ZL2VersionDetailViewController 头卡
  （top/leading/trailing 三面钉 + 内容仅一条 ≤ 下限不等式，自高悬空任引擎解）
  iPad 实测被整屏拉满，左轨/内容容器（双端 required 夹缝）被压成 ~0pt 全灭；
  整页不出界 = Task500-B 越界口径 + Task501-B 遮挡口径双盲区，Zp77dRj 全文
  零 sighting 行。修复 = 头卡等式 hug@996（required ≤ 保留兜底）。
  ② 自愈网扩口径（Task502-B 饿死探针，log-only）——胖块（≥85% 页高、非滚动、
  完整在界内）+ 可见饿死兄弟（<24pt 滚动容器或带子视图；发丝线/纯占位豁免）
  → starved-stack sighting 一次取证，hug 结构修复留逐页手术。
- 门禁: task502_selfcheck（A 页面手术三门 + B 探针五门 + C 代际四门 + selftest
  反向门三探针）；BuildTag 代际清扫 35 文件 → Task502 · 2026-12-09（FILES_TAG
  新增 task501_selfcheck.py 前代门靶值顺延）；电池 107 → 109。
- 装机锚点: 启动器日志 `[Task500-B] global overflow self-heal net installed
  (ZL2/PL pages: per-child overflow wrap fallback + covered-scroll probe,
  Task501-B + starved-stack probe, Task502-B)`；版本详情页头卡恢复单行卡形态
  （图标/完成钮回归卡内中线，左轨 9 项与子页可达）；若他页仍有「胖块占满屏
  幕挤死兄弟」形态，日志必现 `[Task502-B] starved-stack sighted: <页类名> ...`
  取证行 = 下轮 hug 手术靶点。

## Task503 · 2026-12-09

- 本轮性质: **零动轮**（MobileGL/MobileGlues 渲染器分发面零触碰）——匿名信息收集
  系统 + i18n 终检 + 1.0 正式版发布轮。
- 内置 MobileGL 指纹留档: 12 月版 dev261207
  `5d3081fae448eff9…` / 18786176 B（Task497 CI 源码构建产物，Task498 对调
  转正，Task499-503 代延续）；插件仓回滚通道 `mobilegl2611-dev261101.zip`
  原样。
- 变更面: ① AmeTelemetry 新模块（IndieFeedback 匿名上报：设置白名单/环境/
  语言/崩溃四面；随机 UUID 匿名 ID + POJAV_HOME 路径消毒 + hs_err 结构化摘要
  原文不出站 + 发送前闸门 + 离线队列 ≤20 份先进先出 + 关闭态队列清空）；
  ② general.telemetry_enabled 注册默认 @YES（欢迎完成页 + 设置→通用→隐私与
  诊断双关闭入口，回读校验 Task494-r1 判例）；③ i18n 17 表 ame503.telemetry.*
  四键（其余 36 表 en 兜底链回落，vi/ja/ko/ru 等主要语言直落）；④ 公告墙
  v1-0-official-2026-12-09 双语入库（精简至 6 条口径保形，v5-1-0 过气条目
  退役让位）。
- 门禁: task503_selfcheck（A 模块七门 + B 接线五门 + C 代际四门 + selftest
  反向门三探针）；代际清扫 36 文件 → Task503 · 2026-12-09；电池 109 → 111。

## Task504 · 2026-12-09（代际锚）—— 1.0 正式版发布收尾轮（MobileGL 零动轮）

- 病历（用户指令原文）：「为什么网站还是显示公测，好有这个匿名收集系统的后台
  怎么进去。还有更新一下2个仓库的readme，特别是1代要说明不维护了，去二代」。
- 变更面: ① 二代网站 hero 徽章正式版化（🅑 Beta/公测退役 → 🚀 正式版 1.0）+
  hero JS Beta 后缀退役 + 兜底标签 v6.5.0 → v1.0.0；② 双仓 README：二代
  v1.0 发布段 + shields/Releases/Actions/Fork 谱系全锚 Launcher2（一代残链
  清零），一代仓顶部双语停止维护横幅；③ 一代公告墙 gen2-1-0 双语置顶条目
  （根 + website/public 双处同步，旧置顶让位）；④ 遥测后端接通：Cloudflare
  Worker「indie-feedback」（源码随仓 scripts/telemetry_worker/worker.js）+
  D1 库 indie-feedback-db + 自定义域 feedback.mysv.dpdns.org（Zone Workers
  Route），客户端 ift_ 专用上报令牌换发（cfat_ 账户级令牌退役出客户端面，
  ADMIN_KEY 仅存 Cloudflare secret_text 零入仓零分发）。
- 内置 MobileGL 指纹留档: 12 月版 dev261207
  `5d3081fae448eff9…` / 18786176 B（Task497 CI 源码构建产物，Task498 对调
  转正，Task499-504 代延续）；插件仓回滚通道 `mobilegl2611-dev261101.zip`
  原样。
- 门禁: task504_selfcheck（T 网站三探针四门 + README 五门 + 后端接通三门 +
  代际双门 + selftest 反向门三探针）；代际清扫 37 文件 → Task504 · 2026-12-09；
  电池 111 → 113。

## Task505 · 2026-12-09 —— 匿名遥测平台 v3 模块化多项目（MobileGL 本体零动轮，客户端零改动直通）
- 轮次: 匿名遥测平台 v3 模块化多项目（Task505，提交 9e1f8f38a + 重锚轮）。
- 变更面: worker.js 换代 v3（projects/ingest_tokens 注册表 + 令牌→项目归属 +
  分析台六视图 + JSON API v1 + 接入文档 + 清理工具三档）+ D1 幂等迁移加列
  回填（172 行 → prisma2）+ Cloudflare API 活体部署（schema:3 · v3.0.0 ·
  db up）+ 本地 harness 55 断言/活体 E2E 34 门双 ALL GREEN。
- 内置 MobileGL 指纹留档: 12 月版 dev261207
  `5d3081fae448eff9…` / 18786176 B（Task497 CI 源码构建产物，Task498 对调
  转正，Task499-505 代延续）；插件仓回滚通道 `mobilegl2611-dev261101.zip`
  原样。App 本体零动轮（客户端零改动直通遥测 v3）。
- 门禁: task505_selfcheck（T1 存档四门 + T2 多项目内核五门 + T3 功能面五门 +
  T4 电池接线 + selftest 三探针）；代际清扫 38 文件 → Task505 · 2026-12-09
  （CI run 48269058219 task439 B3 anchor-behind 实锤翻代）；电池 113 → 115。

## Task506 · 2026-12-09 —— zink26 SPV 崩溃双根修 + 模组页冻结/串页根修（MobileGL 本体零动轮）
- 轮次: zink26（libOSMesa.8.dylib / Mesa 25.0.7 + MoltenVK，MC 26.4）SPV 绑定
  NPE 定谳根修 + Task499 播种出主线程 + 模组扫描隔离收口（Task506，本记录提交）。
- 变更面: Natives/spirv_tools_impl.c 新落盘（SPIRV-Tools C API 55 符号真实轻量
  校验器：魔数 0x07230203 + 版本 + id-bound + schema + 指令流字长一致 walk；
  上游 ABI 诊断布局 position×3 + char* error + bool isTextSource）→ 内嵌
  libshaderc_impl.dylib（根 Makefile dep_shader_shims 链接行）+ libshaderc.dylib
  shim re-export 透出 + JavaLauncher 钉 -Dorg.lwjgl.shaderc.spirv_tools.libname=
  shaderc（LWJGL SPV 类配置键，piston lwjgl-shaderc-3.4.3-mojang.jar 常量池
  55 符号逐名对照）。MobileGL 本体字节零动轮。
- 病历: mclo.gs/eIVBKcO（Initializing game ExceptionInInitializerError ←
  spvSoftwareVersionString required function missing → exit(-1)；尾部 GlslangToSpv
  SIGSEGV = Task485 convertSwizzle 家族 java-21 旧存档重放非现症）；模组页
  ~1min 冻结 = Task499 播种主线程内联；模组串页 = 隔离影子缺失回退共享根。
- 内置 MobileGL 指纹留档: 12 月版 dev261207
  `5d3081fae448eff9…` / 18786176 B（Task497 CI 源码构建产物，Task498 对调
  转正，Task499-506 代延续）；插件仓回滚通道 `mobilegl2611-dev261101.zip`
  原样。
- 门禁: task506_selfcheck（A SPIRV-Tools 六门 + B 播种队列六门 + C 扫描收口
  三门 + D 代际三门 = 18 门 + selftest 三探针）；换代 sweep 39 文件 →
  Task506 · 2026-12-09；电池 115 → 117。

## Task507 · 2026-12-10 —— spvValidate NULL 诊断误杀根修（Unknown(13)）+ 播种台账 + preflight 看门狗 + 崩溃分析双通道收集（MobileGL 本体字节零动轮）

- 轮次: MC 26.4 renderpearl PipelineValidator NULL 诊断指针误杀定谳根修
  （Task507，本记录提交）+ 版本隔离失效（播种复活）根修 + zink26 dlopen
  挂死看门狗 + 崩溃分析报告收集（ame273_popup / plcrashview 双通道）。
- 变更面: Natives/spirv_tools_impl.c pDiagnostic 可选化（ame_spv_validate_words
  + spvBinaryParse：NULL = 只返成败码不写诊断，非空语义保形——旧实现把
  NULL 当调用错误返 AME_SPV_ERROR_INVALID_DIAGNOSTIC(13)）；ZL2GamePath.m
  播种台账 versions/<vid>/.ame499_seeded/<item>（空目录合并补种加台账门：
  台账在位 = 用户主动清空绝不复活，缺席 = 旧代搁浅补种一次 + 落台账）；
  JavaLauncher.m preflight 35s 看门狗（侧队列 + dispatch_walltime 壁钟，
  超时视同失败走 Task495-A 内置 osm 回落链）+ 分步取证锚（step②/step④）；
  AmeTelemetry ame503_postCrashAnalysisKind 新 API（SceneDelegate 通道 A +
  PLCrashView 通道 B，进程级去重，general.telemetry_enabled 总闸门）+
  worker.js crashEnvelope analysis 字段 + 后台崩溃清单分析可视化 + 契约
  文档行。MobileGL 本体字节零动轮。
- 病历: mclo.gs/zO7aZjW（MobileGL auto → loadCriticalShaders →
  ShaderCompileException VERTEX minecraft:core/gui SPIR-V failed validation
  Unknown(13) → pipeline/gui_default 加载失败崩；shaderc shim cache HIT
  spv=2012B = 合法 blob 被误杀，MobileGL/zink26 双后端共死）；用户判例
  「版本隔离失效」（Task506 空目录合并补种复活主根联合集）；zink26 启动
  冻结（latestlog.old 02:05：retag 后零 dep/dlerror 日志 = 主探针 dlopen
  libOSMesa26 静态初始化挂死）。
- 内置 MobileGL 指纹留档: 12 月版 dev261207
  `5d3081fae448eff9…` / 18786176 B（Task497 CI 源码构建产物，Task498 对调
  转正，Task499-507 代延续）；插件仓回滚通道 `mobilegl2611-dev261101.zip`
  原样。
- 门禁: task507_selfcheck（A 校验器五门 + B 台账五门 + C 看门狗四门 +
  D 遥测四门 + E worker 三门 + F 代际三门 = 24 门 + selftest 三探针）；
  换代 sweep 34 文件四形态 → Task507 · 2026-12-10（residual-zero）；
  电池 117 → 119。

## Task508 · 2026-12-12

- 本轮主题: zink26「35s 后永远未响应」家族根治（preflight 判决缓存 + dyld
  毒锁探测 + 完成侧判决落账 + step②③④ 耗时锚）。判例: Dec 12 latestlog
  e285e63 —— Task507 看门狗超时后回落链撞孤儿 probe 线程持有的 dyld runtime
  lock（Mesa 静态初始化器不返回 = 锁永持 = 本会话一切后续 dlopen 连环冻死；
  亦解 7 条旧日志同段 hs_err_pid41740 家族取证）。
- 内置 MobileGL 指纹留档: 12 月版 dev261207
  `5d3081fae448eff9…` / 18786176 B（Task497 CI 源码构建产物，Task498 对调
  转正，Task499-508 代延续；**本轮零动轮**——libMobileGL 二进制指纹不变）；
  插件仓回滚通道 `mobilegl2611-dev261101.zip` 原样。
- 门禁: task508_selfcheck（A 缓存四门 + B 命中四门 + C 衰减四门 + D 毒锁
  四门 + E 落账三门 + F 锚四门 + G Task507 保形四门 + H 代际三门 = 31 门 +
  selftest 三探针）；换代 sweep 41 文件四形态 → Task508 · 2026-12-12
  （residual-zero）；电池 119 → 121。

## Task509 · 2026-12-12

- 本轮主题: 匿名崩溃数据修复闭环（crash 信封 environment 三路补挂 + hs_err
  signal 键对齐）。判例: Dec 12 后台全量扫描 1336 crash 行 environment 100%
  null（worker rec.environment 透传早已就绪 = 纯客户端四路载荷漏挂）；
  hs_err.signal 225/225 (unknown)（CrashAnalyzer 信号键 @"n" 旧读 @"signal"
  恒落兜底）。
- 内置 MobileGL 指纹留档: 12 月版 dev261207
  `5d3081fae448eff9…` / 18786176 B（Task497 CI 源码构建产物，Task498 对调
  转正，Task499-509 代延续；**本轮零动轮**——libMobileGL 二进制指纹不变）；
  插件仓回滚通道 `mobilegl2611-dev261101.zip` 原样。
- 门禁: task509_selfcheck（A environment 四门 + B signal 三门 + C worker
  保形三门 + D 代际三门 = 13 门 + selftest 三探针）；换代 sweep 42 文件
  四形态 → Task509 · 2026-12-12（residual-zero）；电池 121 → 123。

## Task510 · 2026-12-12

**MobileGL 本体零动轮**（vendored dylib 分毫不动；本轮全为启动器侧治理）。

- 判例：da5b23a latestlog.old（zink26 preflight step② 零回执 35s）+ 7 条
  mclo.gs 合并分诊（eIVBKcO/iwgaoIa/U4ydZNC/zO7aZjW = 同一 GlslangToSpv
  +0x1e670 判例，全部来自 Task506 及更早构建，Task507 修复后无新证 = 待
  复验非在逃；1KFH8ep = 跨版本播种证据）。
- 变更：JavaLauncher.m preflight step② 有界化（8s）+ 挂死分型
  （ame510_pfHangKind）+ 主探针 LAZY 先行；ZL2GamePath.m 跨版本播种收窄
  （mods/shaderpacks no cross-version copy）；ZL2VersionPages.m 模组页
  applyFilter 150ms 尾随合并 + 重复 modId 尾标；CurseForgeAPI.m keyless
  告警每会话一行。
- 指纹延续：dev26xxxx / MobileGlues 2.0.x / 装机锚 Task509 顺延 Task510。

## Task511 · 2026-12-12

**MobileGL 本体零动轮**（vendored dylib 分毫不动；本轮全为启动器侧治理）。

- 判例：Dec 12 用户复诉「zink26 加载失败 + 模组不见」+ 上传双 latestlog
  （2fd042f 装机实测）+ IndieFeedback 后台 1006 crash 行全量分诊。
  zink26 = Task510 parse-hang 判决误入 7 天 hang 禁用面（一次容器 IO 停顿
  连坐每会话回落 toast）+ 预检失败后端零可见性（blamedRenderer 全空）；
  模组 = Task510 收窄把同 MC 版本合法 jar 一并带走（新隔离实例天生空 mods）。
- 变更：JavaLauncher.m verdict 分型衰减（parsehang 10min 重试 / hang 7d
  保形）+ 回落 toast 携带预检原因 + ame511_preflight 判决出站遥测；
  ZL2GamePath.m mods 播种粒度 vid → MC 版本（版本感知播种：源池 jar 读
  fabric.mod.json depends.minecraft / mods.toml versionRange，仅兼容者
  播种，同 modId 去重，mods_v2 台账换代一次性迁移治愈）；r1 = 解压原语
  直用 UZKArchive（ModService.h 新门在 CI 缓存陈旧接口面不可见判例摘除，
  ModService.h/.m 回到 Task510 原样零动）。
- 指纹延续：dev26xxxx / MobileGlues 2.0.x / 装机锚 Task510 顺延 Task511。

## Task512 · 2026-12-13

**MobileGL 本体零动轮**（vendored dylib 分毫不动；本轮全为启动器侧治理）。

- 判例：Dec 13 用户复诉「为什么模组不见了，还有zink26加载失败」+ 装机
  f205407（Task511-r1）双 latestlog 全文分诊。zink26 = NOW 时代（pf1）
  写下的 libOSMesa26.dylib hang 判决在 LAZY 时代（pf2/pf3）继续生效
  （latestlog.txt line245 cache HIT (hang) probe SKIPPED 实锤：两轮复诉
  探针从未重跑；同代 mobileglues LAZY 探针 mode=0x9 一次成功 = 新策略
  无恙）；模组 = 双根：①Task511 播种无依赖闭包（zoomify 播进而 kotlin
  语言适配器缺席 = 游戏 GUI 崩溃家族，latestlog.txt 545-583「Failed to
  setup mod Zoomify / Could not find adapter 'kotlin'」实锤）；②profile
  gameDir 停留 modrinth_<UUID> 导入临时目录直通（Task474 提升后空壳）=
  扫描/ensure/下载落点全带偏（latestlog.old 77-79「模组不见了」第一根）。
- 变更：JavaLauncher.m 判决 key 携探针代际后缀 pf3（ame512_pfGen，代际
  更替旧判决永失配）+ hang 衰减 7d→30min（pf2/pf3 代际零实锤，真 hang
  有 30min 自愈面）；ZL2GamePath.m 池 jar 清单四元组（ame512_jarManifest：
  modId/mcOK/mcDeclared/deps，fabric.mod.json 权威 + forge toml mandatory
  同吃）+ 依赖闭包不动点选种（ame512_dependencyClosedPlan：提供者拉入/
  不可满足依赖者剔除/自依赖与环境键豁免）+ mods_v3 台账换代一次性迁移
  （ame512_closureRepairVersionMods：数据在位补缺席提供者 + 不可满足池名
  克隆置 .jar.disabled，用户手置不碰）+ gameDirForProfile staging 旁路
  （ame512_isImportStagingPath + fall-through 隔离/主根解析）；ModService.m
  扫描根纵深防线（ame371_push staging 过滤）。
- 指纹延续：dev26xxxx / MobileGlues 2.0.x / 装机锚 Task511 顺延 Task512。
