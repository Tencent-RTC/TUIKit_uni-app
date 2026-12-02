import path from 'path';
import { defineConfig, type Plugin } from 'vite';
import vue from '@vitejs/plugin-vue';

// The shell loads hybrid/html/roomkit/index.html from the app package (file://).
// Module scripts are blocked there as cross-origin, so ship one classic script instead.
function classicScript(): Plugin {
  return {
    name: 'webview-classic-script',
    apply: 'build',
    enforce: 'post',
    transformIndexHtml(html) {
      return html
        .replace(/<script type="module" crossorigin/g, '<script defer')
        .replace(/ crossorigin/g, '');
    },
    // The container query polyfill skips <link> sheets on the null file:// origin, so inline them.
    generateBundle(_, bundle) {
      const page = bundle['index.html'];
      if (!page || page.type !== 'asset') {
        return;
      }
      let html = String(page.source);
      for (const [fileName, chunk] of Object.entries(bundle)) {
        if (chunk.type !== 'asset' || !fileName.endsWith('.css')) {
          continue;
        }
        const link = new RegExp(`<link rel="stylesheet"[^>]*href="\\./${fileName.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}"[^>]*>`);
        if (!link.test(html)) {
          continue;
        }
        const css = String(chunk.source).replace(/<\/style/gi, '<\\/style');
        html = html.replace(link, () => `<style>${css}</style>`);
        delete bundle[fileName];
      }
      page.source = html;
    },
  };
}

export default defineConfig({
  base: './',
  resolve: {
    alias: {
      '@': path.resolve(__dirname, 'src'),
    },
    dedupe: ['vue'],
  },
  css: {
    // Lower range media queries such as `(width <= 767px)` that Chrome 88 ignores.
    lightningcss: {
      targets: { chrome: 88 << 16 },
    },
  },
  build: {
    outDir: path.resolve(__dirname, '../../hybrid/html/roomkit'),
    emptyOutDir: true,
    target: 'chrome88',
    cssMinify: 'lightningcss',
    modulePreload: false,
    cssCodeSplit: false,
    chunkSizeWarningLimit: 20000,
    rollupOptions: {
      output: {
        format: 'iife',
        inlineDynamicImports: true,
      },
    },
  },
  plugins: [vue(), classicScript()],
});
