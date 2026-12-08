package com.prisma.irisbridge;

import java.lang.reflect.Field;
import java.util.concurrent.ConcurrentHashMap;

/**
 * ★Task500-A：GpuTexture.iris$getGlId() 桥实现（纯 Java，异常零外抛）。
 *
 * 职责：对 RenderPearl 的具体纹理实现实例反射取 GL 纹理 id（int），供 Iris
 * 的纹理覆盖链消费。查找策略（按优先级，命中即缓存 Field）：
 *   1) 类层级（深度 ≤8）中首个名字含 "gl"（大小写不敏感）且类型为 int/long
 *      的实例字段（RenderPearl GL 后端的 glId/glTextureId 形态）；
 *   2) 名为 id/textureId/handle/texture 且类型为 int/long 的实例字段；
 *   3) 都没有 → 0（Iris 纹理绑定降级为默认纹理，视觉降级不崩会话）。
 *
 * 安全设计：
 *   - 本类必须绝不抛异常：NoSuchMethodError 的崩溃面已由桥方法关闭，这里
 *     任何反射/访问异常一律吞掉落 0；
 *   - setAccessible(true) 失败（模块封印等）同样吞掉，换下一候选；
 *   - 缓存键 = 具体实现类（ConcurrentHashMap，MISS 也缓存防每帧反射扫描）；
 *   - long 字段按 (int) 截断（GL id 实际 32 位有效）。
 */
public final class IrisBridge {

    private static final Object MISS = new Object();

    private static final ConcurrentHashMap<Class<?>, Object> FIELD_CACHE =
            new ConcurrentHashMap<Class<?>, Object>();

    private IrisBridge() {
    }

    public static int glId(Object texture) {
        if (texture == null) {
            return 0;
        }
        try {
            Class<?> cls = texture.getClass();
            Object cached = FIELD_CACHE.get(cls);
            if (cached == MISS) {
                return 0;
            }
            Field f;
            if (cached instanceof Field) {
                f = (Field) cached;
            } else {
                f = findGlIdField(cls);
                Object toCache = (f != null) ? (Object) f : MISS;
                Object prev = FIELD_CACHE.putIfAbsent(cls, toCache);
                if (prev instanceof Field) {
                    f = (Field) prev;
                } else if (f == null) {
                    return 0;
                }
            }
            if (f.getType() == long.class) {
                return (int) f.getLong(texture);
            }
            return f.getInt(texture);
        } catch (Throwable t) {
            return 0;
        }
    }

    private static Field findGlIdField(Class<?> cls) {
        Class<?> c = cls;
        for (int depth = 0; c != null && depth < 8; depth++, c = c.getSuperclass()) {
            Field[] fields;
            try {
                fields = c.getDeclaredFields();
            } catch (Throwable t) {
                continue;
            }
            // 第一遍：名字含 "gl"（glId / glTextureId / GLID ...）
            for (Field f : fields) {
                String n = f.getName().toLowerCase();
                Class<?> t = f.getType();
                if (n.contains("gl") && (t == int.class || t == long.class)
                        && !java.lang.reflect.Modifier.isStatic(f.getModifiers())) {
                    if (makeAccessible(f)) return f;
                }
            }
            // 第二遍：常见通用名（id / textureId / handle / texture）
            for (Field f : fields) {
                String n = f.getName().toLowerCase();
                Class<?> t = f.getType();
                if ((n.equals("id") || n.equals("textureid") || n.equals("handle")
                        || n.equals("texture"))
                        && (t == int.class || t == long.class)
                        && !java.lang.reflect.Modifier.isStatic(f.getModifiers())) {
                    if (makeAccessible(f)) return f;
                }
            }
        }
        return null;
    }

    private static boolean makeAccessible(Field f) {
        try {
            f.setAccessible(true);
            return true;
        } catch (Throwable t) {
            return false;
        }
    }
}
