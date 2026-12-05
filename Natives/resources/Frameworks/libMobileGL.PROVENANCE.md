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
