package com.prisma.irisbridge;

import java.lang.instrument.ClassFileTransformer;
import java.lang.instrument.Instrumentation;
import java.security.ProtectionDomain;

// ★Task500-A：Iris/renderpearl GpuTexture glId 桥 agent。
//
// 病历（PW2Cduc，2026-12-08 21:07 NeoForge 26.3.0.51-beta 整合包）：
//   Initializing game 阶段，字体纹理烘焙链（FontTexture.add <- GlyphStitcher
//   <- FontSet.reload <- FontManager.<init> <- Minecraft.<init>）触发
//   java.lang.NoSuchMethodError: 'int
//   com.mojang.renderpearl.api.textures.GpuTexture.iris$getGlId()'
//   调用点 = Iris 的 mixin texture.MixinAbstractTexture 注入进
//   AbstractTexture.getTexture 的 handler$caa000$iris$afterGenerateId。
//   该方法本应由 Iris 自己的 GpuTexture mixin 注入到 renderpearl 的
//   GpuTexture 上；在本环境（iOS JVM + MobileGL 渲染底座）该 mixin 链
//   断裂（方法缺席），调用点解析失败即崩溃。
//
// 修复（launcher 侧，不动用户 mod jar）：premain 注册 ClassFileTransformer，
// 在 GpuTexture 首次 define 前给该类补一个 public int iris$getGlId() 桥
// 方法，直连体三指令（ALOAD 0 / INVOKESTATIC IrisBridge.glId / IRETURN）：
//   - 无分支无帧 → COMPUTE_MAXS 即可（Task263 ShowdownAgent 同哲学，
//     "no branches -> no stack map frames needed at any class file version"）；
//   - 反射查 GL id 的 try/catch 全部写在 IrisBridge 的 Java 源码里
//     （javac 自己生成 StackMapTable），绕开 COMPUTE_FRAMES 跨 loader
//     super-class 解析坑；
//   - 桥描述符引用 java/lang/Object（不引用游戏类型），agent 类由系统
//     classloader（-cp libs/ 收集）即可解析，对 FML/Knot 双 loader 形态
//     均零依赖（Task341/465 判例：agent jar 在 -cp 上即可）。
//   - 若类上已存在 iris$getGlId()I（未来 Iris 自带/已修复），幂等跳过。
//   - GpuTexture 是接口时按 default method 形态注入（ACC_PUBLIC 无
//     ABSTRACT + 方法体），类文件版本 61+（MC 26.x 为 69）合法。
//   - GL id 反射查不到时回落 0：Iris 纹理绑定降级为默认纹理（着色器
//     视觉降级），绝不抛异常（NoSuchMethodError 崩溃面就此关闭）。
//
// 安全性：transform 按 FQCN 白名单单类门控，其余类一律原样返回 null；
// transform 抛错时返回 null 回退原始字节（绝不阻断游戏类加载）；
// 内存织入，mod jar 与游戏 jar 磁盘文件零改动。非 26.x 会话该类永不
// 加载 = transformer 零匹配 no-op（Task251 patchsvc 无条件注入同款先例）。
//
// 装机锚点：会话日志应见
//   "[Task500-A] irisbridge-agent armed (GpuTexture glId bridge ready)"
// 以及命中时
//   "[Task500-A] iris bridge: injected iris$getGlId() -> com/mojang/renderpearl/api/textures/GpuTexture (...)"
public class IrisBridgeAgent {

    static final String TARGET_CLASS =
            "com/mojang/renderpearl/api/textures/GpuTexture";

    public static void premain(String args, Instrumentation inst) {
        System.out.println("[Task500-A] irisbridge-agent armed (GpuTexture glId bridge ready)");
        inst.addTransformer(new IrisBridgeTransformer(), false);
    }

    static final class IrisBridgeTransformer implements ClassFileTransformer {

        public byte[] transform(ClassLoader loader, String className,
                Class<?> classBeingRedefined, ProtectionDomain protectionDomain,
                byte[] classfileBuffer) {
            if (className == null || !TARGET_CLASS.equals(className)) {
                return null;
            }
            try {
                return inject(classfileBuffer);
            } catch (Throwable t) {
                System.out.println("[Task500-A] iris bridge FAILED for " + className
                        + " (original bytes kept): " + t);
                return null;
            }
        }

        private byte[] inject(byte[] classfileBuffer) {
            com.prisma.shaded.ClassReader cr = new com.prisma.shaded.ClassReader(classfileBuffer);
            com.prisma.shaded.ClassWriter cw =
                    new com.prisma.shaded.ClassWriter(cr, com.prisma.shaded.ClassWriter.COMPUTE_MAXS);
            final boolean[] hasMethod = new boolean[1];
            final int[] classAccess = new int[1];
            com.prisma.shaded.ClassVisitor cv = new com.prisma.shaded.ClassVisitor(
                    com.prisma.shaded.Opcodes.ASM9, cw) {
                @Override
                public void visit(int version, int access, String name, String signature,
                        String superName, String[] interfaces) {
                    classAccess[0] = access;
                    super.visit(version, access, name, signature, superName, interfaces);
                }

                @Override
                public com.prisma.shaded.MethodVisitor visitMethod(int access, String name,
                        String desc, String signature, String[] exceptions) {
                    if ("iris$getGlId".equals(name) && "()I".equals(desc)) {
                        hasMethod[0] = true;
                    }
                    return super.visitMethod(access, name, desc, signature, exceptions);
                }

                @Override
                public void visitEnd() {
                    if (!hasMethod[0]) {
                        boolean isInterface = (classAccess[0] & com.prisma.shaded.Opcodes.ACC_INTERFACE) != 0;
                        // default method on interface / public instance method on class：
                        // 两者均为 ACC_PUBLIC + 方法体（接口形态不得带 ACC_ABSTRACT）。
                        com.prisma.shaded.MethodVisitor mv = super.visitMethod(
                                com.prisma.shaded.Opcodes.ACC_PUBLIC,
                                "iris$getGlId", "()I", null, null);
                        mv.visitCode();
                        mv.visitVarInsn(com.prisma.shaded.Opcodes.ALOAD, 0);
                        mv.visitMethodInsn(com.prisma.shaded.Opcodes.INVOKESTATIC,
                                "com/prisma/irisbridge/IrisBridge", "glId",
                                "(Ljava/lang/Object;)I", false);
                        mv.visitInsn(com.prisma.shaded.Opcodes.IRETURN);
                        mv.visitMaxs(1, 1);
                        mv.visitEnd();
                        System.out.println("[Task500-A] iris bridge: injected iris$getGlId() -> "
                                + TARGET_CLASS.replace('/', '.')
                                + " (interface=" + isInterface + ", bridge=IrisBridge.glId, fallback=0)");
                    } else {
                        System.out.println("[Task500-A] iris bridge: iris$getGlId()I already present on "
                                + TARGET_CLASS.replace('/', '.') + " (idempotent skip)");
                    }
                    super.visitEnd();
                }
            };
            cr.accept(cv, 0);
            return cw.toByteArray();
        }
    }
}
