import { defineConfig } from 'vite'
import baseConfig from './vite.config.ts'

const { visualizer } = await import('rollup-plugin-visualizer')

export default defineConfig({
  ...baseConfig,
  // Keep the profiling build separate: the launch smoke test previews the production dist.\n  build: { ...baseConfig.build, outDir: 'artifacts/perf/flamegraph-dist', emptyOutDir: true, sourcemap: true },
  plugins: [
    ...(baseConfig.plugins ?? []),
    visualizer({
      filename: 'artifacts/perf/avenize-flamegraph.html',
      template: 'flamegraph',
      open: false,
      gzipSize: true,
      brotliSize: true,
      sourcemap: true,
      title: 'Avenize Launch Bundle Flamegraph',
    }),
  ],
})
