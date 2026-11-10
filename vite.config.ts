import { defineConfig, type Plugin } from 'vite'
import react from '@vitejs/plugin-react'

const marketingImmersiveDevEntry: Plugin = {
  name: 'avenize-marketing-immersive-dev-entry',
  configureServer(server) {
    server.middlewares.use((request, _response, next) => {
      if (request.url?.startsWith('/marketing/immersive.js')) {
        request.url = request.url.replace('/marketing/immersive.js', '/src/marketing/immersive.tsx')
      }
      next()
    })
  },
}
import tailwindcss from '@tailwindcss/vite'
import { fileURLToPath, URL } from 'node:url'

export default defineConfig({
  plugins: [react(), tailwindcss(), marketingImmersiveDevEntry],
  resolve: {
    alias: {
      '@': fileURLToPath(new URL('./src', import.meta.url)),
    },
  },
  build: {
    sourcemap: false,
    rollupOptions: {
      input: {
        app: fileURLToPath(new URL('./index.html', import.meta.url)),
        marketingImmersive: fileURLToPath(new URL('./src/marketing/immersive.tsx', import.meta.url)),
      },
      output: {
        entryFileNames: (chunk) =>
          chunk.name === 'marketingImmersive'
            ? 'marketing/immersive.js'
            : 'assets/[name]-[hash].js',
        chunkFileNames: 'assets/[name]-[hash].js',
        manualChunks(id) {
          if (id.includes('node_modules')) {
            if (id.includes('@surdeddd/liquidglass')) return 'vendor-liquid-glass'
            if (id.includes('@react-three') || id.includes('/three/')) return 'vendor-three'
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
})
