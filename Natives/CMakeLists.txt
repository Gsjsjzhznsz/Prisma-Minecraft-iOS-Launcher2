cmake_minimum_required(VERSION 3.6)
project(AngelAuraAmethyst)

# 从环境变量读取 CurseForge API Key
# 不能通过 Makefile 的 -D 参数传递，因为 Make 会对环境变量值进行递归展开，
# 导致 bcrypt 哈希格式（$2a$10$...）中的 $2、$1、$Q 被 Make 解释为变量引用并替换为空，
# 最终生成损坏的 Key（如 a06bVFEP... 而非 $2a$10$Q6bVFEP...）
if(DEFINED ENV{CONFIG_CURSEFORGE_API_KEY})
    set(CONFIG_CURSEFORGE_API_KEY "$ENV{CONFIG_CURSEFORGE_API_KEY}")
endif()

configure_file(${CMAKE_CURRENT_LIST_DIR}/config.h.in ${CMAKE_CURRENT_LIST_DIR}/config.h)

# Task432：追加 -miphoneos-version-min=14.0（部署目标证据：Makefile 多处
#   -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 / development.yml IPHONEOS_DEPLOYMENT_TARGET=14.0
#   / meson objc_args -miphoneos-version-min=14.0 / 冒烟脚本 ios14.0-simulator）
set(CMAKE_C_FLAGS "${CMAKE_C_FLAGS} -target arm64-apple-ios -mcpu=apple-a8 -fcommon -fobjc-arc -ObjC -miphoneos-version-min=14.0 -F'${CMAKE_OSX_SYSROOT}/System/Cryptexes/OS/System/Library/Frameworks'")
set(CMAKE_C_FLAGS_DEBUG "-funwind-tables -g")

if("${CMAKE_HOST_SYSTEM_NAME}" MATCHES "Linux|^GNU$|Android")
  set(GLOBAL_LDFLAGS "-isysroot ${CMAKE_OSX_SYSROOT} -Wl,-syslibroot,${CMAKE_OSX_SYSROOT} -fuse-ld=lld")
  set(CMAKE_EXE_LINKER_FLAGS "${CMAKE_EXE_LINKER_FLAGS} ${GLOBAL_LDFLAGS}")
  set(CMAKE_SHARED_LINKER_FLAGS "${CMAKE_SHARED_LINKER_FLAGS} ${GLOBAL_LDFLAGS}")
endif()

include_directories(
  "."
  "external/AFNetworking/AFNetworking"
  "external/AFNetworking/UIKit+AFNetworking"
  "external/DBNumberedSlider/Classes"
  "external/NRFileManager"
  "external/UnzipKit"
  "external/fishhook"
  "external/lzma"
  "external/mesa"
  "external/AltKit"
  "external/Apple"
  "external/ballpa1n"
  "external/ballpa1n/wrapped"
  "external/mach"
  # ★ [MP-RESTORE] Task222：ZeroTier framework headers（联机恢复；
  #   子模块在 CI checkout 时自动拉取，本地静态验证不依赖）
  "external/ZeroTierFramework/ios-example-app/zt.framework/Headers"
)

# ============================================================================
# ZeroTier Apple Framework 集成 —— ★ [MP-RESTORE] Task222 恢复联机
#   （上游同日恢复；框架经子模块拉取，与上游 gitlink 同 commit b8e672f5）
# ============================================================================
set(ZT_FRAMEWORK_DIR "${CMAKE_CURRENT_LIST_DIR}/external/ZeroTierFramework/ios-example-app")
set(ZT_FRAMEWORK_LIB "${ZT_FRAMEWORK_DIR}/zt.framework/zt")
if(EXISTS "${ZT_FRAMEWORK_LIB}")
  message(STATUS "Found ZeroTier framework binary: ${ZT_FRAMEWORK_LIB}")
  set(ZT_FRAMEWORK_SEARCH_PATH "-F'${ZT_FRAMEWORK_DIR}'")
  set(ZT_FRAMEWORK_LINK "-framework zt")
  set(ZT_CXX_LIB "-lc++")
else()
  message(FATAL_ERROR "ZeroTier framework not found at ${ZT_FRAMEWORK_LIB}. Please run: git submodule update --init --recursive")
endif()

# ============================================================================
# libterracotta.xcframework 集成（陶瓦联机）—— ★ [MP-RESTORE] Task222 恢复联机
#   （上游同日恢复；lazy init 设计：启动路径不创建 Manager/不触发
#    terracotta_ios_start，首次进联机页才 init，不会带回旧启动崩溃）
# ============================================================================
set(TERRACOTTA_LIB_DIR "${CMAKE_CURRENT_LIST_DIR}/terracotta")
set(TERRACOTTA_XCFW "${TERRACOTTA_LIB_DIR}/libterracotta.xcframework")
set(TERRACOTTA_LIB "")
set(TERRACOTTA_AVAILABLE OFF)
if(EXISTS "${TERRACOTTA_XCFW}/ios-arm64/libterracotta.a")
  set(_TC_LIB_PATH "${TERRACOTTA_XCFW}/ios-arm64/libterracotta.a")
  set(TERRACOTTA_LIB "-Wl,-force_load,${_TC_LIB_PATH}")
  set(TERRACOTTA_AVAILABLE ON)
elseif(EXISTS "${TERRACOTTA_LIB_DIR}/libterracotta.a")
  set(_TC_LIB_PATH "${TERRACOTTA_LIB_DIR}/libterracotta.a")
  set(TERRACOTTA_LIB "-Wl,-force_load,${_TC_LIB_PATH}")
  set(TERRACOTTA_AVAILABLE ON)
endif()

# For cacio support library
set(CMAKE_SHARED_LINKER_FLAGS "${CMAKE_SHARED_LINKER_FLAGS} -rpath @loader_path -rpath @executable_path/java_runtimes/java-8-openjdk/lib -rpath /usr/lib/jvm/java-8-openjdk/lib")

# EXT: stub library, delete after compile awt_xawt
add_library(awt_headless SHARED
  awt_xawt/empty.m
)
target_link_libraries(awt_headless)

# EXT: cacio support library
add_library(awt_xawt SHARED
  awt_xawt/xawt_fake.m
)
target_link_libraries(awt_xawt
  "-L'${CMAKE_CURRENT_LIST_DIR}/build'"
  awt_headless
)

# TouchController iOS native library
# Provides JNI / C API for touch control communication between Minecraft mod and launcher
#
# 四级回退检测逻辑（按优先级从高到低）：
#   Level 0 — 源码编译（Task 134 起的最高优先级）：Natives/TouchController/
#             ios_transport.c 是双 ABI（旧句柄制 + 新单例制）兼容实现，
#             随 Task 134 引入——修复 MC 26.2 世代 mod 的 Transport 单例
#             ABI 与旧 xcframework 句柄 ABI 的 JNI 同名异签名错位。
#             XCFramework（旧 ABI）保留在仓库仅作历史参考，不再参与构建。
#   Level 1 — 预编译 XCFramework：检测 TouchController.xcframework/，从 ios-arm64
#             子目录提取设备静态库链接（由 build_xcframework.sh 生成）
#   Level 2 — 预编译独立 .a：检测 libproxy_server_ios.a (device) 或
#             libproxy_server_ios_simulator.a (simulator)，保持向后兼容
#   Level 3 — 源码编译回退：检测 ios_transport.c 源文件，CMake 直接编译为对象库
#   禁用   — 以上都不存在时，TOUCHCONTROLLER_LIB 置空并打印警告
#
# 重要：TouchControllerBridge.m 通过 dlsym(RTLD_DEFAULT, "touchcontroller_ios_*")
# 运行时查找符号，编译期没有任何直接引用。Apple ld 处理静态库（.a）时按需加载，
# 只提取被直接引用的对象文件——未被引用的对象文件会被丢弃，导致 dlsym 找不到符号。
# 因此：
#   - Level 1/2（预编译 .a）：必须用 -Wl,-force_load,<path> 强制加载整个静态库
#   - Level 0/3（源码编译）：改用 OBJECT 库，对象文件直接链接到可执行文件，
#     所有符号自动保留，无需 -force_load
set(TOUCHCONTROLLER_LIB_DIR "${CMAKE_CURRENT_LIST_DIR}/TouchController")
set(TOUCHCONTROLLER_XCFW "${TOUCHCONTROLLER_LIB_DIR}/TouchController.xcframework")
set(TOUCHCONTROLLER_LIB "")

# Level 0: 源码编译（Task 134 起最高优先级——双 ABI 修复版）
if(EXISTS "${TOUCHCONTROLLER_LIB_DIR}/ios_transport.c")
  message(STATUS "Building TouchController from source (Level 0: Task134 dual-ABI transport)")
  # 使用 OBJECT 库而非 STATIC 库：对象文件直接链接到可执行文件，
  # 所有符号自动保留，避免 dlsym 找不到符号的问题
  add_library(proxy_server_ios OBJECT
    ${TOUCHCONTROLLER_LIB_DIR}/ios_transport.c
    ${TOUCHCONTROLLER_LIB_DIR}/ring_buffer.c
  )
  # jni.h 位于 Natives/ 根目录（OpenJDK 自包含头）
  target_include_directories(proxy_server_ios PRIVATE
    ${TOUCHCONTROLLER_LIB_DIR}
    ${CMAKE_CURRENT_LIST_DIR}
  )
  set(TOUCHCONTROLLER_LIB proxy_server_ios)
# Level 1: 预编译 XCFramework
elseif(EXISTS "${TOUCHCONTROLLER_XCFW}/ios-arm64/libproxy_server_ios.a")
  set(_TC_LIB_PATH "${TOUCHCONTROLLER_XCFW}/ios-arm64/libproxy_server_ios.a")
  message(STATUS "Found TouchController XCFramework (Level 1: prebuilt xcframework) at ${_TC_LIB_PATH}")
  # 强制加载整个静态库，确保 dlsym 能找到所有 touchcontroller_ios_* 符号
  set(TOUCHCONTROLLER_LIB "-Wl,-force_load,${_TC_LIB_PATH}")
# Level 2: 预编译独立 .a（保持兼容）
elseif(EXISTS "${TOUCHCONTROLLER_LIB_DIR}/libproxy_server_ios.a")
  set(_TC_LIB_PATH "${TOUCHCONTROLLER_LIB_DIR}/libproxy_server_ios.a")
  message(STATUS "Found TouchController device library (Level 2: prebuilt .a) at ${_TC_LIB_PATH}")
  set(TOUCHCONTROLLER_LIB "-Wl,-force_load,${_TC_LIB_PATH}")
elseif(EXISTS "${TOUCHCONTROLLER_LIB_DIR}/libproxy_server_ios_simulator.a")
  set(_TC_LIB_PATH "${TOUCHCONTROLLER_LIB_DIR}/libproxy_server_ios_simulator.a")
  message(STATUS "Found TouchController simulator library (Level 2: prebuilt .a) at ${_TC_LIB_PATH}")
  set(TOUCHCONTROLLER_LIB "-Wl,-force_load,${_TC_LIB_PATH}")
# Level 3: 源码编译回退（使用 OBJECT 库确保所有符号被保留）
elseif(EXISTS "${TOUCHCONTROLLER_LIB_DIR}/ios_transport.c")
  message(STATUS "Building TouchController from source (Level 3: source compilation)")
  # 使用 OBJECT 库而非 STATIC 库：对象文件直接链接到可执行文件，
  # 所有符号自动保留，避免 dlsym 找不到符号的问题
  add_library(proxy_server_ios OBJECT
    ${TOUCHCONTROLLER_LIB_DIR}/ios_transport.c
    ${TOUCHCONTROLLER_LIB_DIR}/ring_buffer.c
  )
  target_include_directories(proxy_server_ios PRIVATE ${TOUCHCONTROLLER_LIB_DIR})
  set(TOUCHCONTROLLER_LIB proxy_server_ios)
# 全部未命中：禁用 TouchController 支持
else()
  message(STATUS "TouchController library not found, TouchController support will be disabled")
  set(TOUCHCONTROLLER_LIB "")
endif()

set(CMAKE_FRAMEWORK_PATH "${CMAKE_CURRENT_LIST_DIR}/resources/Frameworks")

set(CMAKE_EXE_LINKER_FLAGS "${CMAKE_EXE_LINKER_FLAGS} -rpath @executable_path/Frameworks -rpath @loader_path/Frameworks")
set(CMAKE_SHARED_LINKER_FLAGS "${CMAKE_SHARED_LINKER_FLAGS} -rpath @executable_path/Frameworks -rpath @loader_path/Frameworks")

# ANGLE wrapper for 1.17+
add_library(tinygl4angle SHARED
  external/gl4es/string_utils.c
  external/gl4es/tinygl4angle.c
)
target_link_libraries(tinygl4angle
  "${GLOBAL_LDFLAGS}"
  "-F'${CMAKE_CURRENT_LIST_DIR}/resources/Frameworks'"
  "-framework libEGL"
  "-framework libGLESv2"
)
# Task173：桌面 GL 补全层（tinygl4angle.c 的 ANGLE pipeline/gui 崩溃根修）
# 用到 NSArray/NSLog/`dispatch_once`（取证日志），把该文件强制 objective-c
# 方言 + ARC（与 osm_bridge.mm 的 set_source_files_properties 同款先例，
# 但 .c 目标默认走纯 C）。string_utils.c 保持纯 C。
set_source_files_properties(external/gl4es/tinygl4angle.c PROPERTIES
  COMPILE_OPTIONS "-x;objective-c;-fobjc-arc")

# ============================================================================
# Task173: VGPU 渲染器（PojavLauncherTeam/VGPU，gl4es 分支 + 强化的着色器
# 语法转换器——GLSL120 兼容 → ESSL3.x，隐式类型转换，gl_FragData 等
# 内建变量在 shader 里改写）。面向旧版 MC（<1.13 生态；FCL 同款可选
# 渲染器）。iOS 移植补丁（见各文件 Task173 标记）：
#   - src/gl/pack/load.c: dlopen 库名 → iOS 框架名（libGLESv2.framework/
#     libGLESv2，经 @executable_path/Frameworks rpath 解析）
#   - src/glx/glx.c + src/gl/pack/printf_def.h: android/log.h 移除
#     （iOS 无 bionic 日志；printf 路由到启动器重定向的 stdout）
# 构建口径与 Android.mk 一致：-DNOX11 -DNO_GBM -DDEFAULT_ES=3 -DSHAREDLIB。
# __APPLE__ 在 loader.h 触发 NO_LOADER（gl4es 运行时 dlopen 装载器退役，
# VGPU 自己的 pack/load_all() 惰性装载接管）。双重 basename（pack/shader.c
# vs gl/shader.c、pack/shaderconv.c vs gl/shaderconv.c）会撞 Makefile 生成器
# 的目标文件名——拆两个 OBJECT 库再链接（.o 全路径互不冲突）。
# ============================================================================
set(VGPU_DIR "${CMAKE_CURRENT_LIST_DIR}/external/vgpu")
set(VGPU_PACK_SRC
  "${VGPU_DIR}/src/gl/pack/pack.c"
  "${VGPU_DIR}/src/gl/pack/load.c"
  "${VGPU_DIR}/src/gl/pack/Initialization.c"
  "${VGPU_DIR}/src/gl/pack/shaderconv.c"
  "${VGPU_DIR}/src/gl/pack/shader.c"
)
set(VGPU_CORE_SRC
  "${VGPU_DIR}/src/glx/hardext.c"
  "${VGPU_DIR}/src/glx/glx.c"
  "${VGPU_DIR}/src/glx/lookup.c"
  "${VGPU_DIR}/src/glx/gbm.c"
  "${VGPU_DIR}/src/glx/streaming.c"
  "${VGPU_DIR}/src/gl/arbconverter.c"
  "${VGPU_DIR}/src/gl/arbgenerator.c"
  "${VGPU_DIR}/src/gl/arbhelper.c"
  "${VGPU_DIR}/src/gl/arbparser.c"
  "${VGPU_DIR}/src/gl/array.c"
  "${VGPU_DIR}/src/gl/blend.c"
  "${VGPU_DIR}/src/gl/blit.c"
  "${VGPU_DIR}/src/gl/buffers.c"
  "${VGPU_DIR}/src/gl/build_info.c"
  "${VGPU_DIR}/src/gl/debug.c"
  "${VGPU_DIR}/src/gl/decompress.c"
  "${VGPU_DIR}/src/gl/depth.c"
  "${VGPU_DIR}/src/gl/directstate.c"
  "${VGPU_DIR}/src/gl/drawing.c"
  "${VGPU_DIR}/src/gl/enable.c"
  "${VGPU_DIR}/src/gl/envvars.c"
  "${VGPU_DIR}/src/gl/eval.c"
  "${VGPU_DIR}/src/gl/face.c"
  "${VGPU_DIR}/src/gl/fog.c"
  "${VGPU_DIR}/src/gl/fpe.c"
  "${VGPU_DIR}/src/gl/fpe_cache.c"
  "${VGPU_DIR}/src/gl/fpe_shader.c"
  "${VGPU_DIR}/src/gl/framebuffers.c"
  "${VGPU_DIR}/src/gl/gl_lookup.c"
  "${VGPU_DIR}/src/gl/getter.c"
  "${VGPU_DIR}/src/gl/gl4es.c"
  "${VGPU_DIR}/src/gl/glstate.c"
  "${VGPU_DIR}/src/gl/hint.c"
  "${VGPU_DIR}/src/gl/init.c"
  "${VGPU_DIR}/src/gl/light.c"
  "${VGPU_DIR}/src/gl/line.c"
  "${VGPU_DIR}/src/gl/list.c"
  "${VGPU_DIR}/src/gl/listdraw.c"
  "${VGPU_DIR}/src/gl/listrl.c"
  "${VGPU_DIR}/src/gl/loader.c"
  "${VGPU_DIR}/src/gl/logs.c"
  "${VGPU_DIR}/src/gl/matrix.c"
  "${VGPU_DIR}/src/gl/oldprogram.c"
  "${VGPU_DIR}/src/gl/pixel.c"
  "${VGPU_DIR}/src/gl/planes.c"
  "${VGPU_DIR}/src/gl/pointsprite.c"
  "${VGPU_DIR}/src/gl/preproc.c"
  "${VGPU_DIR}/src/gl/program.c"
  "${VGPU_DIR}/src/gl/queries.c"
  "${VGPU_DIR}/src/gl/raster.c"
  "${VGPU_DIR}/src/gl/render.c"
  "${VGPU_DIR}/src/gl/shader.c"
  "${VGPU_DIR}/src/gl/shaderconv.c"
  "${VGPU_DIR}/src/gl/shader_hacks.c"
  "${VGPU_DIR}/src/gl/stack.c"
  "${VGPU_DIR}/src/gl/stencil.c"
  "${VGPU_DIR}/src/gl/string_utils.c"
  "${VGPU_DIR}/src/gl/stubs.c"
  "${VGPU_DIR}/src/gl/texenv.c"
  "${VGPU_DIR}/src/gl/texgen.c"
  "${VGPU_DIR}/src/gl/texture.c"
  "${VGPU_DIR}/src/gl/texture_compressed.c"
  "${VGPU_DIR}/src/gl/texture_params.c"
  "${VGPU_DIR}/src/gl/texture_read.c"
  "${VGPU_DIR}/src/gl/texture_3d.c"
  "${VGPU_DIR}/src/gl/uniform.c"
  "${VGPU_DIR}/src/gl/vertexattrib.c"
  "${VGPU_DIR}/src/gl/wrap/gl4eswraps.c"
  "${VGPU_DIR}/src/gl/wrap/vgpu_darwin_aliases.c"
  "${VGPU_DIR}/src/gl/wrap/gles.c"
  "${VGPU_DIR}/src/gl/wrap/glstub.c"
  "${VGPU_DIR}/src/gl/math/matheval.c"
  "${VGPU_DIR}/src/gl/matvec.c"
)
add_library(vgpu_pack OBJECT ${VGPU_PACK_SRC})
add_library(vgpu_core OBJECT ${VGPU_CORE_SRC})
foreach(ame173_vgpu_tgt vgpu_pack vgpu_core)
  target_include_directories(${ame173_vgpu_tgt} PRIVATE "${VGPU_DIR}/include")
  target_compile_definitions(${ame173_vgpu_tgt} PRIVATE
    # Task179：+NOEGL——GetHardwareExtensions 的临时 EGL 探测上下文路径在
    # iOS 上全灭（装机 38a887d 实锤：egl_eglGetDisplay/eglBindAPI 等 LOAD_EGL
    # 全部 NULL——proc_address 苹果分支的 dlsym(RTLD_NEXT) 在晚加载的 vgpu
    # 里找不到任何东西，宿主早已加载框架），首个 egl_eglGetDisplay(...) 调用
    # = 调 NULL = SIGSEGV pc=0（1.8.9+vgpu 首个 GL 调用即崩）。
    # NOEGL 语义 = "GL 调用来自宿主已绑定的当前上下文"（我们的 gl_bridge 正是
    # 这么工作的：先建好上下文再让 vgpu 转译 GL 调用）——扩展探测改在【当前
    # 游戏上下文】上做，零临时上下文、零 egl_* 依赖。
    NOX11 NO_GBM NOEGL DEFAULT_ES=3 SHAREDLIB
  )
  target_link_libraries(${ame173_vgpu_tgt}
    "${GLOBAL_LDFLAGS}"
  )
endforeach()
add_library(vgpu SHARED
  $<TARGET_OBJECTS:vgpu_pack>
  $<TARGET_OBJECTS:vgpu_core>
)
target_link_libraries(vgpu
  "${GLOBAL_LDFLAGS}"
  "-F'${CMAKE_CURRENT_LIST_DIR}/resources/Frameworks'"
  "-framework libEGL"
  "-framework libGLESv2"
)
# payload 的 "cp $(WORKINGDIR)/*.dylib" 会把 libvgpu.dylib 自动带进 app
# 的 Frameworks（与 libtinygl4angle.dylib 同链路）。

# LTW (Large Thin Wrapper) - OpenGL Core 3.3 → OpenGL ES 3 转译层
# 复刻自官方 MojoLauncher/LTW 仓库（master 分支），iOS 移植修改：
#   - proc.c: 从 libtinygl4angle.dylib 加载 eglGetProcAddress（替代 libEGL.so）
#   - egl.c/egl.h: thread_local → pthread_key_t（更可靠的 TLS）
#   - shader_wrapper.c: 修复 offset 未递增 bug（count > 1 时 shader 源码损坏）
#   - ltw_compat/threads.h: 提供 C11 <threads.h> 兼容（iOS SDK 不提供）
# 功能：
#   - 伪装成 OpenGL 3.3 Core Profile 让 MC 1.17+ 正常运行
#   - 主动声明 GL_ARB_buffer_storage / GL_ARB_texture_buffer_object 等 ARB 扩展
#     让 Sodium 的 persistent mapped buffers / texture buffers 正常工作
#   - 主动声明 GL_ARB_draw_buffers_blend（Iris 必需）
#   - 主动声明 GL_ARB_timer_query（Blaze3D TimerQuery）
#   - Fragment shader 编译失败时忽略错误（shader_wrapper.c HACK），
#     让 BSL/Mellow Shader 等光影包能在 ES 上运行
set(LTW_DIR "${CMAKE_CURRENT_LIST_DIR}/external/LTW/ltw/src/main/tinywrapper")
set(LTW_INCLUDES
  "${LTW_DIR}"
  "${LTW_DIR}/GL"
  "${CMAKE_CURRENT_LIST_DIR}/cmake/ltw_compat"
  "${LTW_DIR}/glsl_optimizer/include"
  "${LTW_DIR}/glsl_optimizer/src"
  "${LTW_DIR}/vgpu_shaderconv"
  "${LTW_DIR}/unordered_map"
  "${CMAKE_CURRENT_LIST_DIR}/external/MobileGlues/src/main/cpp/include"
)

include(cmake/ltw_sources.cmake)

add_library(glsl_optimizer STATIC ${GLSL_OPTIMIZER_SRC})
target_include_directories(glsl_optimizer PRIVATE ${LTW_INCLUDES})
set_target_properties(glsl_optimizer PROPERTIES
  POSITION_INDEPENDENT_CODE ON
  CXX_STANDARD 17
  C_STANDARD 11
)
target_compile_definitions(glsl_optimizer PRIVATE
  _LIB NOMINMAX _USE_MATH_DEFINES __STDC_NO_THREADS__
  __STDC_LIMIT_MACROS __STDC_FORMAT_MACROS __STDC_CONSTANT_MACROS
  UTL_ARCH_LITTLE_ENDIAN UNIX
  HAVE_OPENGL HAVE_OPENGL_ES_1 HAVE_OPENGL_ES_2
  HAVE_TIMESPEC_GET HAVE_STRUCT_TIMESPEC
  VK_DESCRIPTOR_TYPE_INLINE_UNIFORM_BLOCK=VK_DESCRIPTOR_TYPE_INLINE_UNIFORM_BLOCK_EXT
)

add_library(ltw SHARED ${LTW_CORE_SRC})
target_include_directories(ltw PRIVATE ${LTW_INCLUDES})
target_link_libraries(ltw
  "${GLOBAL_LDFLAGS}"
  glsl_optimizer
  "-F'${CMAKE_CURRENT_LIST_DIR}/resources/Frameworks'"
  "-framework libEGL"
  "-framework libGLESv2"
)
set_target_properties(ltw PROPERTIES
  C_STANDARD 11
  C_STANDARD_REQUIRED ON
)
target_compile_definitions(ltw PRIVATE
  _LIB NOMINMAX _USE_MATH_DEFINES __STDC_NO_THREADS__
  __STDC_LIMIT_MACROS __STDC_FORMAT_MACROS __STDC_CONSTANT_MACROS
  UTL_ARCH_LITTLE_ENDIAN UNIX
  HAVE_OPENGL HAVE_OPENGL_ES_1 HAVE_OPENGL_ES_2
  HAVE_TIMESPEC_GET HAVE_STRUCT_TIMESPEC
)

# AFNetworking
add_library(AFNetworking SHARED
  external/AFNetworking/AFNetworking/AFSecurityPolicy.m
  external/AFNetworking/AFNetworking/AFHTTPSessionManager.m
  external/AFNetworking/AFNetworking/AFURLRequestSerialization.m
  external/AFNetworking/AFNetworking/AFURLSessionManager.m
  external/AFNetworking/AFNetworking/AFNetworkReachabilityManager.m
  external/AFNetworking/AFNetworking/AFURLResponseSerialization.m
  external/AFNetworking/UIKit+AFNetworking/AFNetworkActivityIndicatorManager.m
  external/AFNetworking/UIKit+AFNetworking/AFAutoPurgingImageCache.m
  external/AFNetworking/UIKit+AFNetworking/AFImageDownloader.m
  external/AFNetworking/UIKit+AFNetworking/UIButton+AFNetworking.m
  external/AFNetworking/UIKit+AFNetworking/UIImageView+AFNetworking.m
)
target_link_libraries(AFNetworking
  "-framework CoreGraphics"
  "-framework CoreServices"
  "-framework Security"
  "-framework SystemConfiguration"
  "-framework UIKit"
)

# MinecraftAccount JNI
add_library(AmethystAccountJNI SHARED
  authenticator/MinecraftAccountJNI.m
)
target_link_libraries(AmethystAccountJNI)

# Audio capture JNI bridge (SimpleVoiceChat Mod support)
add_library(audio_capture SHARED
  audio_capture_bridge.m
)
target_link_libraries(audio_capture
  "-framework AVFoundation"
)

# Angel Aura Amethyst
add_executable(AngelAuraAmethyst
  dyld_bypass_validation.m
  dyld_patch_platform.m
  main.m
  main_hook.m
  # Task 42：shaderc 编译进程外沙箱（父进程 spawn 本体为 helper 子进程，
  # Unix socket 传输编译请求/响应；详见 Natives/shaderc_sandbox.h 注释）
  shaderc_sandbox.m
  # SDL3 兼容层（移植自 ZalithLauncher2 的 sdl_hook.c）：建窗前强制 ES profile、
  # 主窗口复用、EGL 兼容重试、Vulkan 加载器句柄共享。iOS 无 bytehook，
  # 由 main_hook.m 的 hooked_dlsym 驱动。
  sdl3_hook.m
  # Task309：mg_vsync_hook.m（帧率解锁钩子）整体回退退役——装机定性
  # vkCreateSwapchainKHR GOT 改绑为 WINDOW_IN_USE 双崩元凶，源文件已删除。
  JavaLauncher.m
  external/fishhook/fishhook.c
  UIKit+hook.m
  ScreenUtils.m
  # Task137：新拟态（NeomorphKit）退役，替换为 iOS 原生表面辅助与原生通知卡片
  UIKit+NativeSurface.m
  NMToast.m
  UIViewController+AMEPanel.m

  authenticator/BaseAuthenticator.m
  authenticator/LocalAuthenticator.m
  authenticator/MicrosoftAuthenticator.m
  authenticator/ThirdPartyAuthenticator.m

  ctxbridges/gl_bridge.m
  ctxbridges/osm_bridge.mm
  ctxbridges/mgl_fsr.mm
  ctxbridges/mgl_metal_fsr.mm
  ctxbridges/vk_bridge.m
  # Task 215：VirGLRenderer(≤26.2)（ZL2 移植）—— vtest 服务端引导桥
  # （egl_bridge 渲染器分支调用 ame_virgl_start_server；guest/服务端 dylib
  #  由 Makefile dep_virgl 产出并随 Frameworks 打包）
  ctxbridges/virgl_server.m

  customcontrols/ControlButton.m
  customcontrols/ControlDrawer.m
  customcontrols/ControlJoystick.m
  customcontrols/ControlLayout.m
  customcontrols/ControlSubButton.m
  customcontrols/CustomControlsUtils.m
  customcontrols/NSPredicateUtilitiesExternal.m

  external/DBNumberedSlider/Classes/DBNumberedSlider.m
  external/NRFileManager/NSFileManager+NRFileManager.m
  external/ballpa1n/HostManager.c
  external/ballpa1n/wrapped/HostManagerBridge.m
  external/mach/mach_excServer.c

  installer/ForgeInstallViewController.m
  installer/ForgeInstallSchemeViewController.m
  installer/ForgeDirectInstaller.m
  installer/NeoForgeDirectInstaller.m
  installer/ForgeProcessorExecutor.m
  installer/ModpackInstallViewController.m
  installer/ModLoaderInstallViewController.m
  installer/FabricUtils.m
  installer/NeoForgeVersionFetcher.m
  installer/modpack/ModpackUtils.m
  installer/modpack/ModpackConfiguration.m
  installer/modpack/ModpackAPI.m
  installer/modpack/ModrinthAPI.m
        installer/modpack/CurseForgeAPI.m

  input/ControllerInput.m
  input/GyroInput.m
  input/KeyboardInput.m

  # Task432 退役批次一：AccountListViewController.m 物理删除（ZL2AccountsViewController 接管）
  ThirdPartyLoginViewController.m
  GameMenuOverlayView.m
  AmeFloatingMenu.m
  AmeNativeMenu.m
  AmeTheme.m
  # 7.0-UI-4：Fluent 组件库首批（fluent2_kit 规格 ObjC 重建）
  FluentButton.m
  FluentCard.m
  FluentListCell.m
  FluentTextField.m
  FluentToast.m
  # 7.0-UI-5g：Fluent 组件库第二批
  FluentSegmentedControl.m
  FluentProgress.m
  FluentBanner.m
  # 7.0-UI-8：ZL2 对标重构（M3 令牌层 + NavigationRail 壳 + ZL2 主页）
  ZL2Theme.m
  ZL2RailView.m
  ZL2HomeViewController.m
  ZL2ShellViewController.m
  # 7.0-UI-9：ZL2 四功能页 M3 重写（下载/版本/账户/设置）
  ZL2DownloadViewController.m
  # ★ Task393：iPod 式竖排封面流（账户页/版本选择共用组件）
  AmeFlowSelectView.m
  # 7.0-UI-10-a：下载页六类真语义（ZL2 远程搜索列表，替换本地管理器错配）
  ZL2AssetSearchViewController.m
  # ★ Task428（PDF v5 P0）：聚合搜索服务（双源并行/交错合并/去重降级）+
  #   节日彩蛋粒子层（CAEmitterLayer 六预设）+ logshare/mclo.gs 双端点日志上传
  ZL2AggregatedSearchService.m
  ZL2FestivalEffects.m
  PLLogShareService.m
  ZL2VersionsViewController.m
  ZL2AccountsViewController.m
  # ★ Task429（PDF v5 P2 批 + v6 六版修复 + Horizon S1，主控合流注册）：
  #   MD3 动效四件（转场/触觉/列表入场/Shimmer）+ 动态取色三件（取色/HCT/主题中枢）+
  #   自定义取色弹层 + ZL2 页背景层 + 触控布局拖拽编辑器（7.3 第三层）+
  #   组件自动安装（2.1 LibraryAnalyzer 对标）+ 世界备份恢复（Horizon S1）
  ZL2AnimationKit.m
  AmeUIImageColors.m
  AmeHCTPalette.m
  ZL2DynamicPalette.m
  ZL2ThemeCustomSheet.m
  # ★ Task436：陀螺仪游戏内实时调参浮层（统一进度页式浮层挂载；
  #   +presentFrom: 任意 VC 可拉起——游戏内主入口由主控后续接 SurfaceViewController）
  ZL2GyroTunerViewController.m
  ZL2BackgroundHost.m
  ZL2ControlLayoutEditorViewController.m
  PLComponentService.m
  PLWorldBackupService.m
  ZL2GamePath.m              # ★Task473: ZL2 版本隔离系统单入口（九面路由）
  # ★ Task413：账户页内嵌皮肤 3D 预览视图（纯 CALayer CATransform3D 盒体，
  #   Y 轴翻转根修 + yggdrasil 真皮链 + slim 模型；412f 独立弹窗 VC 退役）
  ZL2SkinPreviewView.m
  ZL2SettingsViewController.m
  # 7.0-UI-11：启动链版本索引服务（FindVersionInRemoteList 契约迁出旧壳）
  ZL2VersionIndex.m
  # 7.0-UI-12：MD3 功能组件库 + 游戏签脱旧（旧 DownloadViewController 退出 ZL2 壳）
  ZL2M3Kit.m
  ZL2GameDownloadViewController.m
  # 7.0-UI-13：全页面全逻辑移植第二轮（设置八屏 / 版本详情域 NBT / 详情容器与子页）
  ZL2SettingCards.m
  ZL2SettingPages.m
  ZL2VersionNBT.m
  ZL2VersionPages.m
  ZL2VersionDetailViewController.m
  # 7.0-UI-14：全页面全逻辑移植第三轮（真机截图对齐：下载左轨 8 项 / Addons
  # 加载器屏 / 按ID搜索 / 收藏仓库 / embermire 色板 / 顶栏 4 项 / 主页单卡）
  ZL2GameAddonsViewController.m
  ZL2SearchIdViewController.m
  ZL2FavoritesStore.m
  # ★Task436 批次二④：三版本列表页统一参数化新页（Asset/Mod/Shader 三域承载）
  ZL2VersionListPage.m
  InlineMessageView.m
  DownloadTaskItem.m
  DownloadTaskManager.m
  PLTaskStage.m
  PLTaskProgressViewController.m
  # Task432 退役批次一：DownloadTasksViewController.m / DownloadHistoryViewController.m
  #   物理删除（统一进度页 PLTaskProgressViewController 接管）；DownloadHistoryStore 留守
  #   （AmePluginBridge / DownloadTaskManager 仍消费）
  DownloadHistoryStore.m
  PLDownloadClient.m
  # ★ Task428（PDF v5 §3.3）：游戏完整性校验与补全服务（启动前快速校验/
  #   交互式校验并补全；JavaLauncher 启动链接入）
  PLGameIntegrityService.m
  PLMirrorCenter.m
  # Task323：启动续链 JIT 门禁共享助手（ZL2 主页断链根修；RP 状态机 1:1）
  PLJITGate.m
  DataTransferService.m
  DataExportViewController.m
  AboutViewController.m
  # Task218：崩溃识别引擎（hs_err 分型/渲染器归因，JavaLauncher 消费）
  CrashAnalyzer.m
  # Task218：首次使用欢迎向导（语言/下载源/数据导入三步引导）
  # Task317：插件系统（JSContext 沙箱 + 桥接 API 面 + 权限中心 + 管理页）
  AmePluginPermissions.m
  AmePluginManager.m
  AmePluginBridge.m
  AmePluginRuntime.m
  # ★ Task429（PDF §11.4）：MobileGlues 渲染器插件服务（manifest 校验/安装/
  #   扫描注册进渲染器列表/启停删除对接；JavaLauncher 三刀口消费）
  PLRendererPluginService.m
  ZL2PluginListViewController.m
  ZL2PluginDetailViewController.m
  # Task318：内置插件仓库页（浏览/一键安装随包预置插件）
  ZL2PluginRepoViewController.m
  ZL2RendererRepoViewController.m  # ★Task475: 在线渲染器仓库（三镜像下载→sha256→安装）
  AppDelegate.m
  CustomControlsViewController.m
  CustomControlsViewController+UndoManager.m
  # ★ Task436（A4 迁移改名）：ControlRepoViewController.m → ZL2ControlRepoViewController.m
  ZL2ControlRepoViewController.m
  FileListViewController.m
  FolderBrowserViewController.m
  Ame223CoachMarksView.m
  # ★ Task467（欢迎UI恢复轮）：WelcomeViewController 双文件回注（Task436 A3 断链 +
  #   Task439 批次一物理删除的用户指令翻转，present 唯一点仍 = SceneDelegate 0.8s 位）
  WelcomeViewController.m
  # ★Task503：匿名信息收集系统（IndieFeedback 通道；设置/环境/语言/崩溃四面
  #   白名单采集，默认开 = general.telemetry_enabled，欢迎页+设置页双关闭入口）
  AmeTelemetry.m
  GameSurfaceView.m
  JavaGUIViewController.m
  # ★ [MP-RESTORE] Task222：ZeroTier 联机恢复
  MultiplayerManager.m
  MultiplayerViewController.m
  LanPortDetector.m
  # ★ Task255：清理垃圾中心（清单 6）
  ZeroTierBridge.m
  SOCKS5Proxy.m
  PortForwarder.m
  # Task432 退役批次一：LauncherNavigationController.m 物理删除（ZL2 壳导航总线接管）
  # ★Task436 退役批次二：DownloadViewController.m 物理删除（消费面仅剩
  #   Shaders/DataPacks 两个旧管理页，随五管理页整链退役一并归零；
  #   ZL2 下载域 = ZL2DownloadViewController / ZL2GameDownloadViewController）
  # Task291: built-in JIT (PocketJ port phase 1)
  StikDebugEngine.m
  StikDebugViewController.m
  LauncherPreferences.m
  LauncherPrefContCfgViewController.m
  LauncherPrefGameDirViewController.m
  LauncherPrefManageJREViewController.m
  # Task432 退役批次一：LauncherProfileEditorViewController.m 物理删除（ProfileSettings 内联编辑接管）
  MinecraftResourceDownloadTask.m
  MinecraftResourceUtils.m
  PickTextField.m
  PLLogOutputView.m
  PLCrashView.m
  PLPickerView.m
  PLPreferences.m
  PLPrefTableViewController.m
  PLProfiles.m
  SceneDelegate.m
  SceneExternalDelegate.m
  SurfaceViewController.m
  SurfaceViewController+ExternalDisplay.m
  SurfaceViewController+LogView.m
  SurfaceViewController+Navigation.m
  TrackedTextField.m
  egl_bridge.m
  ZinkConfig.m
  input_bridge_v3.m
  ios_uikit_bridge.m
  utils.m

  # Version card cell（★Task440 注记：宿主 DownloadViewController 已于批次二退役，本 cell 暂无活消费、暂留编译清单登记——同轮退役候选，家法不静默删）
  VersionCardCell.m

  # Resource management shared base class (card cell, shared by the 6 resource managers)
  ResourceCardTableViewCell.m

  # Mod-related sources (ensure implementations are compiled and linked)
  MarqueeLabel.m
  ModItem.m
  ModService.m
  ModTableViewCell.m
  # ★Task436 退役批次二：ModsManagerViewController.m 物理删除（唯一真实
  #   消费者 = ProfileSettings 资源管理组，该组已改道 ZL2 版本详情容器；
  #   ZL2 对位页 = ZL2VersionModsPage）
  ModVersion.m
  ModVersionTableViewCell.m
  ModDependencyResolver.m   # Task227（issue #10）：依赖（前置）自动解析与安装

  # 通用资源详情页头部视图（Mod/Shader/Asset 版本页共用，展示项目封面图/信息/标签/描述）
  AssetDetailHeaderView.m

  # 模组加载器图标统一工具类（优先 bundle PNG，回退 SF Symbol，统一全项目加载器品牌色与图标）
  ModLoaderIconHelper.m

  # 统一的项目图标加载器（双层缓存+降采样+并发控制+CDN镜像，参照 FCL Glide + ZL2 Coil）
  IconLoader.m

  # Shader-related sources
  ShaderItem.m
  ShaderService.m
  ShaderVersion.m
  ShaderVersionTableViewCell.m
  # ★Task436 退役批次二：ShadersManagerViewController.m 物理删除（同上，
  #   ZL2 对位页 = ZL2VersionShadersPage）

  # Modpack import/export sources
  ModpackImportViewController.m
  ModpackImportService.m
  FileLayoutService.m        # Task316：文件层桌面/安卓同构（共享核心/扁平化/跨启动器导入）
  ModpackExportService.m
  ModpackExportViewController.m

  # CurseForge MurmurHash2 fingerprint tool
  MurmurHash2.m
  # CurseForge MurmurHash2 指纹便捷计算（mod 检测更新反查用，过滤空白字节后计算）
  CurseForgeMurmurHash.m

  # Resource Pack / Data Pack / World management (services, items, version VC, manager VCs)
  ResourcePackItem.m
  DataPackItem.m
  WorldItem.m
  ResourcePackService.m
  DataPackService.m
  WorldService.m
  # ★Task436 退役批次二：ResourcePacks/DataPacks/WorldsManagerViewController.m
  #   物理删除（同上；ZL2 对位页 = ZL2VersionResourcePacksPage / 版本详情
  #   第九子页 ZL2V13DatapacksPage / ZL2VersionSavesPage）

  # Server projects (Modrinth Server Projects + CurseForge server packs)
  # ★Task436 孤儿清理：ServerItem.m / ServerService.m 物理删除
  #   （全仓 grep 零代码消费——Task432 批次一删 ServerList/ServerDetail 后
  #   仅剩自引；CurseForgeAPI.m:1497 / ModrinthAPI.m:725 仅注释提及）

  # CurseForge API Key settings page
  installer/CurseForgeAPIKeyViewController.m

  # Mod update service (dual-source SHA1/MurmurHash2 reverse lookup)
  ModUpdateService.m

  # Custom icon management sources
  CustomIconManager.m
  ImageCropperViewController.m

  # Account custom avatar management sources
  AvatarManager.m

  # Background wallpaper sources
  BackgroundManager.m
  BackgroundSettingsViewController.m

  # Task224: liquid glass compat layer + interface style / ui scale hub
  # (ported from ui/fcl-liquid-glass 23cd527e, extended for prisma.interface_style)
  LiquidGlassCompat.m

  # Task252: Telegram LegacyGlassView recipe port (CABackdropLayer + CAFilter
  # colorMatrix/gaussianBlur + SDF refraction meshTransform + panel fill/rim)
  AmeLiquidGlassView.m

  # Task151: Bing daily wallpaper (HPImageArchive fetch/cache + gallery)
  BingWallpaperManager.m
  BingWallpaperGalleryViewController.m

  # FCL-style interface is implemented in LauncherMenuViewController.m

  # TouchController bridge and preferences
  TouchControllerBridge.m
  TouchControllerPreferencesViewController.m

  # ★ [MP-RESTORE] Task222：Terracotta multiplayer（陶瓦联机）恢复
  TerracottaBridge.m
  TerracottaManager.m
  SilentAudioPlayer.m
  TerracottaViewController.m

  # Update checker（参考 FCL/ZL2，使用 GitHub Releases API 检查正式版更新）
  UpdateChecker.m

  # Minecraft 新闻（参考 PCL-CE，调用 minecraft-services.net 官方新闻 API）
  # ★Task436 孤儿清理：MinecraftNewsItem.m / MinecraftNewsService.m 物理删除
  #   （Task432 批次一已删 MinecraftNewsViewController 消费页，Item/Service
  #   自此零代码消费——仅自引；PLPreferences news_url 键同步摘除）

  # 公告系统（从官网拉取 JSON，支持 Markdown 渲染）
  # Task432 退役批次一：AnnouncementService/AnnouncementList/AnnouncementDetail 三件物理删除
  # ★Task436 孤儿清理：AnnouncementItem.m 物理删除（消费 UI 已全退役，
  #   仅自引；MarkdownParser 留守——AIMessageCell 仍消费）
  MarkdownParser.m

  # Air AI Agent（OpenAI 兼容聊天助手）
  AI/AiProvider.m
  AI/AiProviderStore.m
  AI/AiMessage.m
  AI/AiSession.m
  AI/AiSessionStore.m
  AI/AiSettings.m
  AI/AiAPIClient.m
  AI/AiAgent.m
  AI/AIMessageCell.m
  AI/AIInputBarView.m
  AI/AIViewController.m
  AI/AISessionListViewController.m
  AI/AIProviderConfigViewController.m
  AI/AISystemPromptEditorViewController.m

  # Air AI Agent 工具基础层（3a：注册表 / 安全机制 / 实例 / 日志 / 崩溃 / 文件 / 问答）
  AI/AiToolRegistry.m
  AI/AiSafetyManager.m
  AI/AiToolBootstrapper.m
  AI/AiInstancesTool.m
  AI/AiLogReader.m
  AI/AiCrashAnalyzer.m
  AI/AiFileTools.m
  AI/AiAskTool.m

  # Air AI Agent 资源/网络工具（3b：Modrinth 搜索 + 资源安装/引导）
  AI/AiAssetTools.m

  # Air AI Agent 第二轮增强（enhance-ai-agent：设置 / to-do / sleep / 下载查询）
  AI/AiSettingsTools.m
  AI/AiTodoTool.m
  AI/AiSleepTool.m
  AI/AiDownloadProbe.m
  # Task484-r1：AI/AiInstanceCreator.m 已随 instances 依赖第二轮全量删除退役
  #   （Task484 根修 C）；本清单未同步摘行 → CI run 46168849176 CMake
  #   "Cannot find source file: AI/AiInstanceCreator.m"（add_executable 配置期
  #   失败非编译期，本地预检盲区）——摘行即根修，并留此锚防回归。

  # Task 327：AI 写插件（create_plugin —— manifest+main.js 生成落盘+授权+装载）
  AI/AiPluginWriterTool.m

  # ★ Task365：插件全量 API 参考按需加载工具（get_plugin_docs —— 插件提示词
  #   独立化载体；★r2 CI run 41168821938 链接实锤：CMake 显式源清单与
  #   xcodebuild 目录 glob 双轨不同步，新 .m 漏登 = OBJC_CLASS_$_ undefined）
  AI/AiPluginDocsTool.m
)

# Task 83（FSR 独立化）：osm_bridge.mm 与 mgl_fsr.mm（Task119 新增）是仅有的
# 两个 ObjC++ 源——它们都包含 MobileGlues FSRShaderSource.h（C++ raw string
# 字面量，必须 C++ 方言）与 ObjC 世界头。工程未启用 OBJCXX
# 语言（全部 .m 走 C + "-ObjC" 强制路线），CMake 会把 .mm 当纯 CXX 编译，
# @interface 直接解析失败（CI run 34987233296，28 errors）。单文件强制
# objective-c++ 方言 + ARC + gnu++17（Apple clang 15 的 clang++ 默认 gnu++98，
# 不认 C++11 raw string——FSRShaderSource.h 的 R"fsr_glsl(...)" 需要，
# CI run 34992226284："use of undeclared identifier R"）。与 .m 侧口径对齐。
set_source_files_properties(ctxbridges/osm_bridge.mm PROPERTIES
  COMPILE_OPTIONS "-x;objective-c++;-fobjc-arc;-std=gnu++17")
# Task 119：MobileGL 预交换 FSR1 EASU 模块（与 osm_bridge 同款 FSRShaderSource.h
# 依赖，同方言同标准）。实现见 Natives/ctxbridges/mgl_fsr.mm 头注释。
set_source_files_properties(ctxbridges/mgl_fsr.mm PROPERTIES
  COMPILE_OPTIONS "-x;objective-c++;-fobjc-arc;-std=gnu++17")
# Task 166：MobileGL DirectVulkan 的 Metal 层 FSR1 模块（双 CAMetalLayer
# 交换层拦截 + MSL EASU/RCAS，与 osm_bridge/mgl_fsr 同为 ObjC++ 方言；
# 含 Metal/Metal 依赖与 ObjC 协议实现）。实现见
# Natives/ctxbridges/mgl_metal_fsr.mm 文件头。
set_source_files_properties(ctxbridges/mgl_metal_fsr.mm PROPERTIES
  COMPILE_OPTIONS "-x;objective-c++;-fobjc-arc;-std=gnu++17")

# Add ModLoaderIcons PNG files into the app bundle Resources/ModLoaderIcons so they are available at runtime.
# This will copy all *.png under Natives/ModLoaderIcons into the bundle at Resources/ModLoaderIcons/<name>.png
set(MODLOADER_ICONS_DIR "${CMAKE_CURRENT_LIST_DIR}/ModLoaderIcons")
if(EXISTS "${MODLOADER_ICONS_DIR}")
  file(GLOB MODLOADER_ICON_FILES "${MODLOADER_ICONS_DIR}/*.png")
  if(MODLOADER_ICON_FILES)
    foreach(_icon ${MODLOADER_ICON_FILES})
      get_filename_component(_name ${_icon} NAME)
      message(STATUS "Including mod loader icon in bundle: ${_name}")
      # Place into Resources/ModLoaderIcons inside the .app bundle so your code can find resourcePath/ModLoaderIcons/...
      set_source_files_properties(${_icon} PROPERTIES MACOSX_PACKAGE_LOCATION "Resources/ModLoaderIcons")
    endforeach()
    # Attach the resource files to the main executable target so CMake copies them into the bundle
    target_sources(AngelAuraAmethyst PRIVATE ${MODLOADER_ICON_FILES})
  endif()
else()
  message(STATUS "ModLoaderIcons directory not found: ${MODLOADER_ICONS_DIR}")
endif()

# ★ 7.0-UI-14：ZL2 版本类型图标（草方块/命令方块/钻石块/圆石/老草方块，ZL2
#   drawable 1:1 移植）打包进 bundle Resources/ZL2Assets，运行时
#   resourcePath/ZL2Assets/<name>.png 直读（下载页版本卡 + 主页版本行）。
set(ZL2_ASSETS_DIR "${CMAKE_CURRENT_LIST_DIR}/ZL2Assets")
if(EXISTS "${ZL2_ASSETS_DIR}")
  file(GLOB ZL2_ASSET_FILES "${ZL2_ASSETS_DIR}/*.png")
  if(ZL2_ASSET_FILES)
    foreach(_asset ${ZL2_ASSET_FILES})
      get_filename_component(_aname ${_asset} NAME)
      message(STATUS "Including ZL2 asset in bundle: ${_aname}")
      set_source_files_properties(${_asset} PROPERTIES MACOSX_PACKAGE_LOCATION "Resources/ZL2Assets")
    endforeach()
    target_sources(AngelAuraAmethyst PRIVATE ${ZL2_ASSET_FILES})
  endif()
else()
  message(STATUS "ZL2Assets directory not found: ${ZL2_ASSETS_DIR}")
endif()

if("${CMAKE_HOST_SYSTEM_NAME}" MATCHES "Linux|^GNU$|Android")
  target_sources(AngelAuraAmethyst PUBLIC non_darwin_utils.m)
endif()

# ★ Task222（清单第 18 项）：微信赞赏码图片打包进 bundle（关于页贡献专区展示）。
#   仓库根目录的 donate.png -> Resources/donate.png，运行时
#   [NSBundle mainBundle].resourcePath/donate.png 直读。
set(DONATE_PNG "${CMAKE_CURRENT_LIST_DIR}/../donate.png")
if(EXISTS "${DONATE_PNG}")
  set_source_files_properties(${DONATE_PNG} PROPERTIES MACOSX_PACKAGE_LOCATION "Resources")
  target_sources(AngelAuraAmethyst PRIVATE ${DONATE_PNG})
  message(STATUS "Including WeChat reward code in bundle: donate.png")
else()
  message(STATUS "donate.png not found at repo root, About-page donate card falls back to link-only")
endif()

target_link_libraries(AngelAuraAmethyst
  PUBLIC AFNetworking
  lzma
  # Task 83（FSR 独立化）：目标含 .mm 后 CMake 把链接器从 C 切到 CXX，
  # C 驱动的链接行曾带 CMAKE_C_FLAGS（-fobjc-arc -ObjC）触发 Foundation
  # 自动链接，CXX 驱动不带 → NS*/NSURLSession 全体 undefined（run
  # 35036079381）。显式链接 Foundation（UIKit 的传递依赖不再依赖驱动魔法）。
  "-framework Foundation"
  "-F'${CMAKE_CURRENT_LIST_DIR}/build'"
  "-F'${CMAKE_CURRENT_LIST_DIR}/resources/Frameworks'"
  # ★ [MP-RESTORE] Task222：ZeroTier 联机恢复
  "${ZT_FRAMEWORK_SEARCH_PATH}"
  "${ZT_FRAMEWORK_LINK}"
  "${ZT_CXX_LIB}"
  "-framework AltKit"
  "-framework AuthenticationServices"
  "-framework AVFoundation"
  "-framework CAltKit"
  "-framework CoreFoundation"
  "-framework CoreGraphics"
  # ★Task429-r4：ZL2AnimationKit CoreHaptics 触觉（9.2）——CXX 驱动无模块
  #   自动链接，CHHaptic* 类/常量符号必须显式链接（smoke run 43689520997
  #   链接实录同款；UIKit 传递依赖不含 CoreHaptics）
  "-framework CoreHaptics"
  "-framework CoreImage"
  "-framework CoreMedia"
  "-framework ImageIO"
  # Task151：Bing 壁纸保存到相册（PHPhotoLibrary/PHAssetChangeRequest）
  "-framework Photos"
  "-framework CoreMotion"
  "-framework GameController"
  "-framework IOKit"
  # Task 166：Metal 层 FSR1（mgl_metal_fsr.mm 的 MTLDevice/管线/命令缓冲）。
  "-framework Metal"
  # Task223：应用内文件夹浏览器的 QL 预览（FolderBrowserViewController）。
  "-framework QuickLook"
  "-framework QuartzCore"
  # Task317：插件系统 JS 沙箱（AmePluginBridge/Runtime 的 JSContext/JSValue）
  "-framework JavaScriptCore"
  "-framework UIKit"
  "-framework UniformTypeIdentifiers"
  # ★ Task366：插件 notify 权限面（UNUserNotificationCenter 本地通知，
  #   AmePluginBridge 消费）——run 41176900198 链接实锤：ObjC import 不自动
  #   链接该框架，缺省 = _OBJC_CLASS_$_UN* 三符号 undefined。
  "-framework UserNotifications"
  # ★ Task412 复盘：皮肤 3D 预览原案 SceneKit 在 iPhoneOS 26.2 SDK 头分叉
  #   （lightingModel→lightingModelName / boxWithWidth·rotateByAngle 不识别，
  #   run 42487051782 实锤）——重写为纯 CALayer CATransform3D 盒体，零 SceneKit
  #   依赖 = 零 SDK 分叉风险（iOS 26 SceneKit 软弃用风暴规避判例）
  "-framework UnzipKit"
  "-framework WebKit"
  "-weak_framework SafariServices"
  # Task312：服务地区门运营商角度（CTCarrier MCC=460；weak 容错，类缺失/异常一律降级为无此信号）
  "-weak_framework CoreTelephony"
  ${TOUCHCONTROLLER_LIB}
  # ★ [MP-RESTORE] Task222：Terracotta multiplayer —— libterracotta 是 Rust 静态库，需要 libc++/resolv
  ${TERRACOTTA_LIB}
  "-lc++"
  "-lresolv"
)
set_target_properties(AngelAuraAmethyst PROPERTIES
  MACOSX_BUNDLE TRUE
  MACOSX_FRAMEWORK_IDENTIFIER org.cmake.ExecutableTarget
  MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_LIST_DIR}/Info.plist")
