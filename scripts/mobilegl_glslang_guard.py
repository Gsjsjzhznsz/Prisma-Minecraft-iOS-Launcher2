#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""mobilegl_glslang_guard.py -- glslang convertSwizzle 空指针守卫（Task487 血统）源码级重放。

背景：上游 MobileGL-Dev/glslang fork 的 SPIRV/GlslangToSpv.cpp 的 convertSwizzle
调用点对 getRight()->getAsAggregate() 零判空直接 `*` 解引用。签名是
`void convertSwizzle(const glslang::TIntermAggregate& node, …)`——引用形参绑定
*nullptr 后，函数体内首个虚调用（getSequence，虚表 +0x1a0 槽位）即 SIGSEGV
（Task485/487 装机病历，hs_err 逐字节同签名）。

Task487 曾对 vendored 代做二进制 cbz 补丁（28490080 代 0x52c8bc / dev261101 代
0x536AC4，每代重找偏移）——语义 = aggregate 为 null 时立即返回，留下空 swizzle
交给下游编译/链接优雅失败。本代起守卫随源码进构建，等价语义落在调用点：
null aggregate → 跳过 convertSwizzle（空 swizzle 同样软降级），冷路径挂 marker
存活 sink（r2 修：__attribute__((used)) 直保 marker + 真正的 volatile 指针
sink——r1 版 `static volatile const char*` 只 volatile 所指对象，指针读取本身
可被 -O2 消除 → marker 整链 dead-strip，首跑 strings 执法实锚缺席；本地 clang
-O2 双样复现：旧式 0 命中 / 新式 1 命中），binary strings 可执法，热路径零开销。

用法: python3 mobilegl_glslang_guard.py <path/to/GlslangToSpv.cpp>
幂等：marker 在场即跳过；调用点漂移响亮失败（防静默漏补）。
"""
import re
import sys
from pathlib import Path

MARKER = "prisma-glslang-swizzle-nullguard-rev4"

MARKER_DECL = (
    "// Prisma Task487-lineage guard marker: kept alive via __attribute__((used))\n"
    "// plus the volatile-pointer sinks in the convertSwizzle call-site guards so\n"
    "// binary strings can enforce presence (r2: bare volatile-pointee sink was\n"
    "// dead-stripped at -O2; local clang -O2 A/B repro).\n"
    '__attribute__((used)) static const char kPrismaSwizzleNullGuardMarker[] = "%s";\n\n' % MARKER
)

# 匹配整条语句：convertSwizzle(*<expr>, swizzle);（保留行首缩进组）
CALL_PAT = re.compile(
    r"(?P<indent>[ \t]*)convertSwizzle\(\*(?P<expr>[^,]+?),[ \t]*swizzle[ \t]*\);"
)


def patch_one(m):
    expr = m.group("expr").strip()
    indent = m.group("indent")
    guarded = (
        "{NL}{indent}if (const glslang::TIntermAggregate* prismaSwizzleAgg = {expr}) {{"
        "{NL}{indent}    convertSwizzle(*prismaSwizzleAgg, swizzle);"
        "{NL}{indent}}} else {{"
        "{NL}{indent}    // Prisma Task487-lineage guard: null aggregate soft-degrades to an"
        "{NL}{indent}    // empty swizzle (downstream compile/link failure), never SIGSEGV."
        "{NL}{indent}    static const char* const volatile prismaGuardSink = kPrismaSwizzleNullGuardMarker;"
        "{NL}{indent}    (void)prismaGuardSink;"
        "{NL}{indent}}}"
    ).format(NL="\n", indent=indent, expr=expr)
    return guarded


def main():
    if len(sys.argv) != 2:
        print("usage: mobilegl_glslang_guard.py <path/to/GlslangToSpv.cpp>")
        return 2
    p = Path(sys.argv[1])
    if not p.is_file():
        print("[FAIL] source not found: %s" % p)
        return 2
    text = p.read_text(encoding="utf-8", errors="replace")

    if MARKER in text:
        print("[OK] guard already present (idempotent re-run)")
        return 0

    matches = list(CALL_PAT.finditer(text))
    if len(matches) < 2:
        print("[FAIL] expected >=2 convertSwizzle call sites, found %d "
              "—— glslang 源码漂移，守卫拒落（响亮失败，人工复核）" % len(matches))
        return 2

    # marker 声明必须落文件作用域（两个调用点分属不同函数），插在首个 #include
    # 之后最稳；无 include 则文件顶部。函数内局部 static 会让第二调用点编译红。
    m_inc = re.search(r"(?m)^#include ", text)
    insert_at = (text.index("\n", m_inc.start()) + 1) if m_inc else 0
    out = text[:insert_at] + MARKER_DECL + text[insert_at:]

    # 重新在插入后的文本上做替换（偏移已漂移）。
    out = CALL_PAT.sub(patch_one, out)

    defs = len(re.findall(r"\bTGlslangToSpvTraverser::convertSwizzle\s*\(", out))
    # 裸语句残留 = 行首 convertSwizzle(* 且实参不是守卫指针 prismaSwizzleAgg。
    remain = len(re.findall(
        r"(?m)^[ \t]*convertSwizzle\(\*(?!prismaSwizzleAgg)[^,]+,", out))
    guards = out.count("prismaSwizzleAgg")
    if remain:
        print("[FAIL] %d unguarded call site(s) left after patch" % remain)
        return 2
    if guards != 2 * len(matches):
        print("[FAIL] guard pointer count %d != expected %d" % (guards, 2 * len(matches)))
        return 2
    p.write_text(out, encoding="utf-8")
    print("[OK] guarded %d call site(s), defs=%d, marker=%s" % (len(matches), defs, MARKER))
    return 0


if __name__ == "__main__":
    sys.exit(main())
