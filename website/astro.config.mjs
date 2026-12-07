import { defineConfig } from 'astro/config';

// Prisma Ⅱ（二代）介绍站 —— 静态输出，GitHub Pages / 任意静态托管皆可
// Task493：base 由一代路径切换为二代仓库路径。
export default defineConfig({
  site: 'https://gsjsjzhznsz.github.io',
  base: '/Prisma-Minecraft-iOS-Launcher2',
  output: 'static',
  compressHTML: true,
});
