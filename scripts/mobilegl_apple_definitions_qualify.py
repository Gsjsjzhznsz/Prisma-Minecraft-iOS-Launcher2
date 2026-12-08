#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""mobilegl_apple_definitions_qualify.py -- 上游 MobileGL __APPLE__ 分支限定名修复（Task497-r1）。

背景（mobilegl2612-build 首跑实锚，job 147285496540，5 连错）：
  上游 7a046099（2026-12-07 快照）MG_Impl/GLImpl/Exporting/Definitions.cpp 的
  glGetAttachedObjectsARB 新增 __APPLE__ 分支用了未限定的 Vector/SizeT——这两个
  别名定义在 namespace MobileGL（MG_Util/Types.h:52/69），而该文件全程在全局
  作用域且风格全限定（MobileGL::…），clang 报
  「use of undeclared identifier 'Vector'/'SizeT'」。上游自述 macOS/iOS 不在
  CI 覆盖内（README: Not covered by CI），12 月 Apple 分支从未被编译过。

修复 = 等价语义源码级限定（与文件既有全限定风格一致）：
  Vector<GLuint> names(...)                    -> MobileGL::Vector<GLuint> names(...)
  static_cast<SizeT>(maxCount)                 -> static_cast<MobileGL::SizeT>(maxCount)
  names[static_cast<SizeT>(i)]                 -> names[static_cast<MobileGL::SizeT>(i)]

用法: python3 mobilegl_apple_definitions_qualify.py <path/to/Definitions.cpp>
幂等：MobileGL::Vector<GLuint> names( 在场即跳过；上游漂移响亮失败（防静默漏补）。
"""
import sys
from pathlib import Path

OLD1 = "Vector<GLuint> names(maxCount > 0 ? static_cast<SizeT>(maxCount) : 0);"
NEW1 = "MobileGL::Vector<GLuint> names(maxCount > 0 ? static_cast<MobileGL::SizeT>(maxCount) : 0);"
OLD2 = "ArbHandle(names[static_cast<SizeT>(i)]);"
NEW2 = "ArbHandle(names[static_cast<MobileGL::SizeT>(i)]);"


def main():
    if len(sys.argv) != 2:
        print("usage: mobilegl_apple_definitions_qualify.py <path/to/Definitions.cpp>")
        return 2
    p = Path(sys.argv[1])
    if not p.is_file():
        print("[FAIL] source not found: %s" % p)
        return 2
    text = p.read_text(encoding="utf-8", errors="replace")

    if NEW1 in text:
        print("[OK] Apple-branch names already qualified (idempotent re-run)")
        return 0

    n1 = text.count(OLD1)
    n2 = text.count(OLD2)
    if n1 != 1 or n2 != 1:
        print("[FAIL] expected exactly 1 occurrence of each Apple-branch pattern, "
              "found OLD1=%d OLD2=%d —— 上游源码漂移，补丁拒落（响亮失败，人工复核）"
              % (n1, n2))
        return 2

    text = text.replace(OLD1, NEW1).replace(OLD2, NEW2)
    if NEW1 not in text or NEW2 not in text:
        print("[FAIL] post-replace verification failed")
        return 2
    p.write_text(text, encoding="utf-8")
    print("[OK] qualified 2 statement(s) in __APPLE__ branch (Vector/SizeT -> MobileGL::*)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
