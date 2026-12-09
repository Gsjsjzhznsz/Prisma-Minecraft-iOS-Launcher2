//  spirv_tools_impl.c
//  AngelAuraAmethyst — Task506 SPIRV-Tools C API surface (linked INTO libshaderc_impl.dylib)
//
//  病历定谳（mclo.gs/eIVBKcO / iwgaoIa / 1KFH8ep，2026-12-09）：
//    MC 26.4 renderpearl PipelineValidator.validateSPIRV →
//      org.lwjgl.util.shaderc.SPV.spvContextCreate → SPV$Functions.<clinit> →
//      NullPointerException: A required function is missing: spvSoftwareVersionString
//    → loadCriticalShaders 阶段 ExceptionInInitializerError → MC 崩溃 exit(-1)。
//  上游事实（piston lwjgl-shaderc-3.4.3-mojang-natives-linux.jar 实证）：
//    Mojang 的 libshaderc 把 SPIRV-Tools 静态链接进去并默认导出全部 spv_* C API
//    （spvContextCreate/spvSoftwareVersionString/spvValidateBinary/...）；LWJGL 的
//    SPV 类（Configuration 键 org.lwjgl.shaderc.spirv_tools.libname）默认加载
//    "shaderc" 同一动态库。本仓 from-source libshaderc_impl.dylib（glslang C
//    接口胶合，无 spirv-tools）缺该符号面 → 装机必崩。
//  修复：在本文件实现 SPV$Functions 绑定要求的全部 54 个符号（逐名对照
//    lwjgl-shaderc-3.4.3-mojang.jar SPV$Functions 常量池，2026-08-23 构建），
//    其中 spvValidateBinary/spvValidate/spvValidateWithOptions/spvBinaryParse
//    为真实轻量校验器（魔数 + 版本 + schema + 指令流字长一致性 + 尾部对齐），
//    其余为功能性安全桩（选项句柄 malloc 不透明、文本互转返错误码、回调可达）。
//    ABI 对齐上游 include/spirv-tools/libspirv.h 结构布局（诊断三 position 字段
//    + char* error + bool isTextSource），失败路径由 MC 读 diag->error。
//  并发安全：全部无共享可变全局（版本串为字面量），多着色器线程安全。
//  链接：根 Makefile dep_shader_shims 的 libshaderc_impl.dylib 链接行加入本
//    文件（同源构建），libshaderc.dylib shim 以 -reexport_library 透出全符号。
//  线程栈：本文件无递归/深栈调用，1MB 栈安全（Task54 32MB-hop 不涉及）。

#include <stdint.h>
#include <stddef.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>

// ---------------------------------------------------------------------------
// 上游 ABI 类型（include/spirv-tools/libspirv.h 同构；枚举以 int 承载）
// ---------------------------------------------------------------------------

typedef int spv_result_t;
typedef int spv_target_env;
typedef int spv_endianness_t;
typedef uint32_t SpvOpcode; // 传参按整型走，内部只用位段

typedef struct spv_context_t { spv_target_env target_env; } spv_context_t;
typedef struct spv_position_t { size_t index; size_t line; size_t column; } spv_position_t;
typedef const spv_position_t *spv_position;
typedef struct spv_diagnostic_t { spv_position_t position; char *error; bool isTextSource; } spv_diagnostic_t;
typedef struct spv_binary_t { uint32_t *code; size_t wordCount; } spv_binary_t;
typedef struct spv_text_t { char *str; size_t length; } spv_text_t;
typedef struct spv_const_binary_t { const uint32_t *code; const size_t wordCount; } spv_const_binary_t;
typedef struct spv_const_text_t { const char *str; const size_t length; } spv_const_text_t;

// 选项句柄全部不透明（桩）
typedef struct spv_validator_options_t { char _ame_reserved[16]; } spv_validator_options_t;
typedef struct spv_optimizer_options_t { char _ame_reserved[16]; } spv_optimizer_options_t;
typedef struct spv_reducer_options_t { char _ame_reserved[16]; } spv_reducer_options_t;
typedef struct spv_fuzzer_options_t { char _ame_reserved[16]; } spv_fuzzer_options_t;

typedef spv_context_t *spv_context;
typedef spv_diagnostic_t *spv_diagnostic;
typedef spv_binary_t *spv_binary;
typedef spv_text_t *spv_text;
typedef const spv_context_t *spv_const_context;
typedef const spv_const_binary_t *spv_const_binary;
typedef const spv_const_text_t *spv_const_text;
typedef const spv_validator_options_t *spv_const_validator_options;
typedef spv_validator_options_t *spv_validator_options;
typedef spv_optimizer_options_t *spv_optimizer_options;
typedef spv_reducer_options_t *spv_reducer_options;
typedef spv_fuzzer_options_t *spv_fuzzer_options;

typedef spv_result_t (*spv_parsed_header_fn)(void *user_data, spv_endianness_t endian,
                                             uint32_t magic, uint32_t version,
                                             uint32_t generator, uint32_t id_bound,
                                             uint32_t schema);
typedef struct spv_parsed_operand_t { char _ame_reserved[8]; } spv_parsed_operand_t;
typedef struct spv_parsed_instruction_t {
    const uint32_t *words;
    uint16_t num_words;
    uint16_t opcode;
    uint16_t ext_inst_type;
    uint16_t type_id;
    uint16_t result_id;
    const spv_parsed_operand_t *operands;
    uint16_t num_operands;
} spv_parsed_instruction_t;
typedef spv_result_t (*spv_parsed_instruction_fn)(void *user_data,
                                                  const spv_parsed_instruction_t *insn);

// SPV$Functions 常量池结果码序（SPV.class strings 实证顺序）
#define AME_SPV_SUCCESS                0
#define AME_SPV_UNSUPPORTED            1
#define AME_SPV_END_OF_STREAM          2
#define AME_SPV_WARNING                3
#define AME_SPV_FAILED_MATCH           4
#define AME_SPV_REQUESTED_TERMINATION  5
#define AME_SPV_ERROR_INTERNAL         6
#define AME_SPV_ERROR_OUT_OF_MEMORY    7
#define AME_SPV_ERROR_INVALID_POINTER  8
#define AME_SPV_ERROR_INVALID_BINARY   9
#define AME_SPV_ERROR_INVALID_TEXT     10
#define AME_SPV_ERROR_INVALID_VALUE    12
#define AME_SPV_ERROR_INVALID_DIAGNOSTIC 13

#define AME_SPV_MAGIC 0x07230203u

// ---------------------------------------------------------------------------
// 诊断
// ---------------------------------------------------------------------------

static spv_diagnostic ame_spv_diag_make(size_t index, const char *msg) {
    spv_diagnostic_t *d = (spv_diagnostic_t *)calloc(1, sizeof(spv_diagnostic_t));
    if (!d) return NULL;
    d->position.index = index;
    d->position.line = 0;
    d->position.column = 0;
    d->isTextSource = false;
    if (msg) {
        size_t n = strlen(msg);
        d->error = (char *)malloc(n + 1);
        if (d->error) memcpy(d->error, msg, n + 1);
    }
    return d;
}

// ---------------------------------------------------------------------------
// 轻量校验器核心（真实检查：魔数 / 版本 / id-bound / schema / 指令流字长一致）
// ---------------------------------------------------------------------------

//  ★Task507 根修（mclo.gs/zO7aZjW 判例）：pDiagnostic 是【可选】出参 —— 上游
//    libspirv.h 语义允许调用方传 NULL（诊断不要了只要成败码）。MC 26.4
//    renderpearl PipelineValidator.validateSPIRV 恰好传 NULL：旧实现把 NULL
//    当成调用错误直接返回 AME_SPV_ERROR_INVALID_DIAGNOSTIC(13)，合法 SPIR-V
//    被误杀 → 'SPIR-V failed validation with error: Unknown(13)' →
//    pipeline/gui_default 加载失败 → loadCriticalShaders 崩溃（MobileGL 与
//    zink26 双后端共死）。修法：pDiagnostic 为 NULL 时只返回码不写诊断；
//    非空时语义不变（成功置 NULL、失败挂诊断）。
static spv_result_t ame_spv_validate_words(const uint32_t *words, size_t num_words,
                                           spv_diagnostic *pDiagnostic) {
    if (pDiagnostic) *pDiagnostic = NULL;
    if (!words) {
        if (pDiagnostic) *pDiagnostic = ame_spv_diag_make(0, "null code pointer");
        return AME_SPV_ERROR_INVALID_POINTER;
    }
    if (num_words < 5) {
        if (pDiagnostic) *pDiagnostic = ame_spv_diag_make(num_words, "truncated SPIR-V header");
        return AME_SPV_ERROR_INVALID_BINARY;
    }
    if (words[0] != AME_SPV_MAGIC) {
        if (pDiagnostic) *pDiagnostic = ame_spv_diag_make(0, "invalid magic number");
        return AME_SPV_ERROR_INVALID_BINARY;
    }
    uint32_t version = words[1] >> 16;
    if (version == 0) {
        if (pDiagnostic) *pDiagnostic = ame_spv_diag_make(1, "invalid SPIR-V version 0");
        return AME_SPV_ERROR_INVALID_BINARY;
    }
    uint32_t id_bound = words[3];
    if (id_bound == 0) {
        if (pDiagnostic) *pDiagnostic = ame_spv_diag_make(3, "invalid id bound 0");
        return AME_SPV_ERROR_INVALID_BINARY;
    }
    uint32_t schema = words[4];
    if (schema != 0) {
        if (pDiagnostic) *pDiagnostic = ame_spv_diag_make(4, "reserved schema word must be 0");
        return AME_SPV_ERROR_INVALID_BINARY;
    }
    size_t idx = 5;
    while (idx < num_words) {
        uint32_t first = words[idx];
        uint32_t wc = first >> 16;
        if (wc == 0) {
            if (pDiagnostic) *pDiagnostic = ame_spv_diag_make(idx, "instruction has zero word count");
            return AME_SPV_ERROR_INVALID_BINARY;
        }
        if (idx + (size_t)wc > num_words) {
            if (pDiagnostic) *pDiagnostic = ame_spv_diag_make(idx, "instruction extends past end of binary");
            return AME_SPV_ERROR_INVALID_BINARY;
        }
        idx += wc;
    }
    return AME_SPV_SUCCESS;
}

// ---------------------------------------------------------------------------
// 版本 / 描述 / 解析
// ---------------------------------------------------------------------------

const char *spvSoftwareVersionString(void) { return "SPIRV-Tools (Prisma Task506 lightweight validator)"; }
const char *spvSoftwareVersionDetailsString(void) { return "ame506 structural validator over glslang-impl shaderc dylib"; }

const char *spvTargetEnvDescription(spv_target_env env) {
    (void)env;
    return "SPIR-V";
}

bool spvParseTargetEnv(const char *text, spv_target_env *pEnv) {
    if (pEnv) *pEnv = 0;
    if (!text || !text[0]) return false;
    return true;
}

bool spvParseVulkanEnv(uint32_t version_number, spv_target_env *pEnv) {
    if (pEnv) *pEnv = 0;
    return version_number != 0;
}

// ---------------------------------------------------------------------------
// 上下文
// ---------------------------------------------------------------------------

spv_context spvContextCreate(spv_target_env env) {
    spv_context_t *ctx = (spv_context_t *)calloc(1, sizeof(spv_context_t));
    if (ctx) ctx->target_env = env;
    return ctx;
}

void spvContextDestroy(spv_context ctx) { free(ctx); }

// ---------------------------------------------------------------------------
// Validator / Optimizer / Reducer / Fuzzer 选项（不透明句柄桩）
// ---------------------------------------------------------------------------

spv_validator_options spvValidatorOptionsCreate(void) {
    return (spv_validator_options_t *)calloc(1, sizeof(spv_validator_options_t));
}
void spvValidatorOptionsDestroy(spv_validator_options o) { free(o); }
void spvValidatorOptionsSetUniversalLimit(spv_validator_options o, int limit_type, size_t limit) { (void)o; (void)limit_type; (void)limit; }
void spvValidatorOptionsSetRelaxStoreStruct(spv_validator_options o, bool v) { (void)o; (void)v; }
void spvValidatorOptionsSetRelaxLogicalPointer(spv_validator_options o, bool v) { (void)o; (void)v; }
void spvValidatorOptionsSetBeforeHlslLegalization(spv_validator_options o, bool v) { (void)o; (void)v; }
void spvValidatorOptionsSetRelaxBlockLayout(spv_validator_options o, bool v) { (void)o; (void)v; }
void spvValidatorOptionsSetUniformBufferStandardLayout(spv_validator_options o, bool v) { (void)o; (void)v; }
void spvValidatorOptionsSetScalarBlockLayout(spv_validator_options o, bool v) { (void)o; (void)v; }
void spvValidatorOptionsSetWorkgroupScalarBlockLayout(spv_validator_options o, bool v) { (void)o; (void)v; }
void spvValidatorOptionsSetSkipBlockLayout(spv_validator_options o, bool v) { (void)o; (void)v; }
void spvValidatorOptionsSetAllowLocalSizeId(spv_validator_options o, bool v) { (void)o; (void)v; }
void spvValidatorOptionsSetAllowOffsetTextureOperand(spv_validator_options o, bool v) { (void)o; (void)v; }
void spvValidatorOptionsSetAllowVulkan32BitBitwise(spv_validator_options o, bool v) { (void)o; (void)v; }
void spvValidatorOptionsSetFriendlyNames(spv_validator_options o, bool v) { (void)o; (void)v; }

spv_optimizer_options spvOptimizerOptionsCreate(void) {
    return (spv_optimizer_options_t *)calloc(1, sizeof(spv_optimizer_options_t));
}
void spvOptimizerOptionsDestroy(spv_optimizer_options o) { free(o); }
void spvOptimizerOptionsSetRunValidator(spv_optimizer_options o, bool v) { (void)o; (void)v; }
void spvOptimizerOptionsSetValidatorOptions(spv_optimizer_options o, spv_validator_options vo) { (void)o; (void)vo; }
void spvOptimizerOptionsSetMaxIdBound(spv_optimizer_options o, size_t v) { (void)o; (void)v; }
void spvOptimizerOptionsSetPreserveBindings(spv_optimizer_options o, bool v) { (void)o; (void)v; }
void spvOptimizerOptionsSetPreserveSpecConstants(spv_optimizer_options o, bool v) { (void)o; (void)v; }

spv_reducer_options spvReducerOptionsCreate(void) {
    return (spv_reducer_options_t *)calloc(1, sizeof(spv_reducer_options_t));
}
void spvReducerOptionsDestroy(spv_reducer_options o) { free(o); }
void spvReducerOptionsSetStepLimit(spv_reducer_options o, uint32_t v) { (void)o; (void)v; }
void spvReducerOptionsSetFailOnValidationError(spv_reducer_options o, bool v) { (void)o; (void)v; }
void spvReducerOptionsSetTargetFunction(spv_reducer_options o, const char *f) { (void)o; (void)f; }

spv_fuzzer_options spvFuzzerOptionsCreate(void) {
    return (spv_fuzzer_options_t *)calloc(1, sizeof(spv_fuzzer_options_t));
}
void spvFuzzerOptionsDestroy(spv_fuzzer_options o) { free(o); }
void spvFuzzerOptionsEnableReplayValidation(spv_fuzzer_options o) { (void)o; }
void spvFuzzerOptionsSetRandomSeed(spv_fuzzer_options o, uint32_t v) { (void)o; (void)v; }
void spvFuzzerOptionsSetReplayRange(spv_fuzzer_options o, uint32_t v) { (void)o; (void)v; }
void spvFuzzerOptionsSetShrinkerStepLimit(spv_fuzzer_options o, uint32_t v) { (void)o; (void)v; }
void spvFuzzerOptionsEnableFuzzerPassValidation(spv_fuzzer_options o) { (void)o; }
void spvFuzzerOptionsEnableAllPasses(spv_fuzzer_options o) { (void)o; }

// ---------------------------------------------------------------------------
// 文本互转（MC 26.4 不走文本面；返错误码 + 置空出参）
// ---------------------------------------------------------------------------

spv_result_t spvTextToBinary(const spv_const_context ctx, const char *text, size_t size,
                             spv_binary *pBinary, spv_diagnostic *pDiagnostic) {
    (void)ctx; (void)text; (void)size;
    if (pBinary) *pBinary = NULL;
    if (pDiagnostic) { *pDiagnostic = ame_spv_diag_make(0, "text-to-binary unsupported in lightweight validator"); }
    return AME_SPV_ERROR_INVALID_TEXT;
}

spv_result_t spvTextToBinaryWithOptions(const spv_const_context ctx, const char *text, size_t size,
                                        uint32_t options, spv_binary *pBinary, spv_diagnostic *pDiagnostic) {
    (void)options;
    return spvTextToBinary(ctx, text, size, pBinary, pDiagnostic);
}

void spvTextDestroy(spv_text t) {
    if (!t) return;
    free(t->str);
    free(t);
}

spv_result_t spvBinaryToText(const spv_const_context ctx, const uint32_t *code, size_t size,
                             uint32_t options, spv_text *pText, spv_diagnostic *pDiagnostic) {
    (void)ctx; (void)code; (void)size; (void)options;
    if (pText) *pText = NULL;
    if (pDiagnostic) { *pDiagnostic = ame_spv_diag_make(0, "binary-to-text unsupported in lightweight validator"); }
    return AME_SPV_ERROR_INVALID_TEXT;
}

void spvBinaryDestroy(spv_binary b) {
    if (!b) return;
    free(b->code);
    free(b);
}

// ---------------------------------------------------------------------------
// 校验（MC 26.4 PipelineValidator 主消费面）
// ---------------------------------------------------------------------------

spv_result_t spvValidateBinary(const spv_const_context ctx, const uint32_t *words, size_t num_words,
                               spv_diagnostic *pDiagnostic) {
    (void)ctx;
    return ame_spv_validate_words(words, num_words, pDiagnostic);
}

spv_result_t spvValidate(const spv_const_context ctx, const spv_const_binary binary,
                         spv_diagnostic *pDiagnostic) {
    (void)ctx;
    if (!binary) return AME_SPV_ERROR_INVALID_POINTER;
    return ame_spv_validate_words(binary->code, binary->wordCount, pDiagnostic);
}

spv_result_t spvValidateWithOptions(const spv_const_context ctx, const spv_const_validator_options opts,
                                    const spv_const_binary binary, spv_diagnostic *pDiagnostic) {
    (void)ctx; (void)opts;
    if (!binary) return AME_SPV_ERROR_INVALID_POINTER;
    return ame_spv_validate_words(binary->code, binary->wordCount, pDiagnostic);
}

// ---------------------------------------------------------------------------
// 诊断（Mojang fork 额外绑定 spvDiagnosticCreate；上游无公开声明，桩齐备）
// ---------------------------------------------------------------------------

spv_diagnostic spvDiagnosticCreate(const spv_position position, const char *message) {
    spv_diagnostic_t *d = (spv_diagnostic_t *)calloc(1, sizeof(spv_diagnostic_t));
    if (!d) return NULL;
    if (position) d->position = *position;
    d->isTextSource = false;
    if (message) {
        size_t n = strlen(message);
        d->error = (char *)malloc(n + 1);
        if (d->error) memcpy(d->error, message, n + 1);
    }
    return d;
}

void spvDiagnosticDestroy(spv_diagnostic d) {
    if (!d) return;
    free(d->error);
    free(d);
}

int spvDiagnosticPrint(const spv_diagnostic d) {
    if (!d) return -1;
    fprintf(stderr, "spv: error at word %zu: %s\n", d->position.index, d->error ? d->error : "");
    return 0;
}

const char *spvOpcodeString(uint16_t opcode) { (void)opcode; return ""; }

// ---------------------------------------------------------------------------
// 二进制解析（真实指令流遍历 + header/指令回调；operands 不展开 = 轻量口径）
// ---------------------------------------------------------------------------

spv_result_t spvBinaryParse(const spv_const_context ctx, const uint32_t *words, size_t num_words,
                            spv_parsed_header_fn parse_header,
                            spv_parsed_instruction_fn parse_instruction,
                            void *user_data, spv_diagnostic *pDiagnostic) {
    (void)ctx;
    // ★Task507：pDiagnostic 可选语义同 ame_spv_validate_words（NULL 诊断 = 只要成败码）。
    if (pDiagnostic) *pDiagnostic = NULL;
    if (!words || num_words < 5) {
        if (pDiagnostic) *pDiagnostic = ame_spv_diag_make(0, "truncated SPIR-V header");
        return AME_SPV_ERROR_INVALID_BINARY;
    }
    if (parse_header) {
        spv_endianness_t endian = 0; // little
        spv_result_t rc = parse_header(user_data, endian, words[0], words[1], words[2], words[3], words[4]);
        if (rc != AME_SPV_SUCCESS) return rc;
    }
    size_t idx = 5;
    while (idx < num_words) {
        uint32_t first = words[idx];
        uint16_t wc = (uint16_t)(first >> 16);
        uint16_t op = (uint16_t)(first & 0xffffu);
        if (wc == 0 || idx + (size_t)wc > num_words) {
            if (pDiagnostic) *pDiagnostic = ame_spv_diag_make(idx, "invalid instruction layout");
            return AME_SPV_ERROR_INVALID_BINARY;
        }
        if (parse_instruction) {
            spv_parsed_instruction_t insn;
            memset(&insn, 0, sizeof(insn));
            insn.words = &words[idx];
            insn.num_words = wc;
            insn.opcode = op;
            // 标准 SPIR-V 布局启发：wc>=3 时 [2]=result_id、[1]=type_id（多数带结果指令）
            if (wc >= 3) { insn.type_id = (uint16_t)(words[idx + 1] & 0xffffu); insn.result_id = (uint16_t)(words[idx + 2] & 0xffffu); }
            else if (wc >= 2) { insn.result_id = (uint16_t)(words[idx + 1] & 0xffffu); }
            spv_result_t rc = parse_instruction(user_data, &insn);
            if (rc != AME_SPV_SUCCESS) return rc;
        }
        idx += wc;
    }
    return AME_SPV_SUCCESS;
}
