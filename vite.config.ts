import { defineConfig } from 'vite'
import { getBuildId } from './scripts/lib/build-id.mjs'
import react from '@vitejs/plugin-react'
import tailwindcss from '@tailwindcss/vite'
import { fileURLToPath, URL } from 'node:url'

export default defineConfig(({ mode }) => ({
  define: {
    __AVENIZE_BUILD_ID__: JSON.stringify(mode === 'development' ? 'local' : getBuildId({ required: mode === 'production' })),
  },
  plugins: [react(), tailwindcss()],
  resolve: {
    alias: {
      '@': fileURLToPath(new URL('./src', import.meta.url)),
    },
  },
  build: {
    sourcemap: false,
    rollupOptions: {
      output: {
        manualChunks(id) {
          if (id.includes('node_modules')) {
            if (id.includes('@sentry')) return 'vendor-sentry'
            if (id.includes('react-router') || id.includes('@remix-run')) return 'vendor-router'
            if (id.includes('react')) return 'vendor-react'
            if (id.includes('supabase')) return 'vendor-supabase'
            if (id.includes('lucide')) return 'vendor-icons'
            if (id.includes('otpauth') || id.includes('@simplewebauthn')) return 'vendor-auth'
          }
        },
      },
    },
    chunkSizeWarningLimit: 700,
    modulePreload: {
      resolveDependencies(_filename, deps) {
        return deps.filter(
          (d) => !/vendor-pdf|vendor-sentry|html2canvas|purify|tesseract|index\.es/.test(d),
        )
      },
    },
  },
  server: {
    port: 5173,
    open: false,
  },
  preview: {
    port: 4173,
  },
}))
