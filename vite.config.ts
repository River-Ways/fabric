import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import tailwindcss from '@tailwindcss/vite'
import { fileURLToPath, URL } from 'node:url'
import { execSync } from 'node:child_process'

// Traceability: the installed artifact must be identifiable against a source
// commit. CI passes GITHUB_SHA; local/offline builds fall back to git, then to
// 'unknown' — never a misleading value.
function resolveGitSha(): string {
  const fromEnv = process.env.VITE_GIT_SHA || process.env.GITHUB_SHA || process.env.CF_PAGES_COMMIT_SHA
  if (fromEnv) return fromEnv.slice(0, 40)
  try {
    return execSync('git rev-parse HEAD', { stdio: ['ignore', 'pipe', 'ignore'] }).toString().trim()
  } catch {
    return 'unknown'
  }
}

export default defineConfig({
  plugins: [react(), tailwindcss()],
  define: {
    'import.meta.env.VITE_GIT_SHA': JSON.stringify(resolveGitSha()),
  },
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
})
