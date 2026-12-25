import { defineConfig, loadEnv, type Plugin } from 'vite';
import react from '@vitejs/plugin-react';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

/** Los archivos de public/ no pasan por Vite: aqui se les pone la clave publica (anon) al compilar. */
function publicAnonKey(): Plugin {
  let outDir = '';
  let key = '';
  return {
    name: 'public-anon-key',
    apply: 'build',
    configResolved(c) {
      outDir = resolve(c.root, c.build.outDir);
      key = loadEnv(c.mode, c.root, 'VITE_').VITE_SUPABASE_ANON_KEY || '';
    },
    closeBundle() {
      if (!key) throw new Error('Falta VITE_SUPABASE_ANON_KEY');
      for (const f of ['imp-extra-v1.js', 'aprobar-retiros/panel-v1.js']) {
        const p = resolve(outDir, f);
        if (existsSync(p)) writeFileSync(p, readFileSync(p, 'utf8').replace('@@ANON@@', key));
      }
    },
  };
}

// https://vitejs.dev/config/
export default defineConfig({
  plugins: [react(), publicAnonKey()],
  define: {
    __BUILD_TIMESTAMP__: JSON.stringify(new Date().toISOString()),
  },
  build: {
    chunkSizeWarningLimit: 1300,
    rollupOptions: {
      output: {
        manualChunks(id) {
          if (!id.includes('node_modules')) return;

          if (id.includes('react') || id.includes('scheduler')) {
            return 'vendor-react';
          }

          if (id.includes('@supabase')) {
            return 'vendor-supabase';
          }

          if (id.includes('lucide-react')) {
            return 'vendor-icons';
          }

          if (id.includes('recharts')) {
            return 'vendor-charts';
          }

          if (id.includes('framer-motion')) {
            return 'vendor-motion';
          }

          return 'vendor-misc';
        },
      },
    },
  },
  optimizeDeps: {
    exclude: ['lucide-react'],
  },
});
