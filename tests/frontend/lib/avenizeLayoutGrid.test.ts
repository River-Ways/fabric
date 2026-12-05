import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { describe, expect, it } from 'vitest'

const root = process.cwd()
const gridCss = readFileSync(join(root, 'src/styles/avenize-layout-grid.css'), 'utf8')
const entrypoint = readFileSync(join(root, 'src/styles/avenize.css'), 'utf8')
const gridDocs = readFileSync(join(root, 'docs/design/AVENIZE_LAYOUT_GRID_SYSTEM.md'), 'utf8')
const businessHome = readFileSync(join(root, 'src/pages/BusinessHomeExperience.tsx'), 'utf8')
const commandCenter = readFileSync(join(root, 'src/components/BusinessCommandCenter.tsx'), 'utf8')
const workspaceSettings = readFileSync(join(root, 'src/pages/WorkspaceSettings.tsx'), 'utf8')
const dashboard = readFileSync(join(root, 'src/pages/Dashboard.tsx'), 'utf8')
const crm = readFileSync(join(root, 'src/pages/CRM.tsx'), 'utf8')
const finance = readFileSync(join(root, 'src/pages/FinanceCenter.tsx'), 'utf8')
const cashFlow = readFileSync(join(root, 'src/pages/CashFlow.tsx'), 'utf8')
const inventory = readFileSync(join(root, 'src/pages/InventoryNigeria.tsx'), 'utf8')
const projects = readFileSync(join(root, 'src/pages/ProjectsNigeria.tsx'), 'utf8')
const reports = readFileSync(join(root, 'src/pages/Reports.tsx'), 'utf8')

describe('Avenize responsive layout grid contract', () => {
  it('loads the grid layer from the single canonical stylesheet entrypoint', () => {
    expect(entrypoint).toContain('@import "./avenize-layout-grid.css";')
    expect(entrypoint).toContain('@import "./avenize-editorial-system.css";')
  })

  it('defines the 12-column desktop, 8-column tablet and 4-column phone model', () => {
    expect(gridCss).toContain('.av-page-container--guttered')
    expect(gridCss).toContain('padding-inline: var(--av-layout-page-gutter)')
    expect(gridCss).toContain('grid-template-columns: repeat(12, minmax(0, 1fr));')
    expect(gridCss).toContain('@media (min-width: 768px) and (max-width: 1199px)')
    expect(gridCss).toContain('grid-template-columns: repeat(8, minmax(0, 1fr));')
    expect(gridCss).toContain('@media (max-width: 767px)')
    expect(gridCss).toContain('grid-template-columns: repeat(4, minmax(0, 1fr));')
  })

  it('provides responsive spans, auto-fit grids and container-query primitives', () => {
    expect(gridCss).toContain('.av-grid-span-12')
    expect(gridCss).toContain('.av-grid-span-tablet-8')
    expect(gridCss).toContain('.av-grid-span-mobile-4')
    expect(gridCss).toContain('.av-layout-grid.av-layout-grid--auto')
    expect(gridCss).toContain('.av-layout-grid.av-layout-grid--metrics')
    expect(gridCss).toContain('.av-layout-grid.av-layout-grid--compact')
    expect(gridCss).toContain('.av-layout-grid.av-layout-grid--compact { grid-template-columns: repeat(2, minmax(0, 1fr)); }')
    expect(gridCss).toContain('repeat(auto-fit, minmax(')
    expect(gridCss).toContain('container-name: av-layout')
    expect(gridCss).toContain('@container av-layout')
  })

  it('protects grid children and data visualisations from intrinsic-width overflow', () => {
    expect(gridCss).toContain('min-width: 0')
    expect(gridCss).toContain('.av-grid-table-region')
    expect(gridCss).toContain('.av-grid-chart-region')
    expect(gridCss).toContain('overscroll-behavior-inline: contain')
  })


  it('adopts the shared page frame and adaptive grid in the executive workspace', () => {
    expect(businessHome).toContain('av-page-container')
    expect(commandCenter).toContain('av-layout-grid av-layout-grid--auto')
    expect(workspaceSettings).toContain('av-readable-container')
    expect(workspaceSettings).toContain('av-layout-grid av-layout-grid--auto')
  })

  it('adopts shared page frames and responsive metric grids across core workspaces', () => {
    for (const page of [dashboard, crm, finance, cashFlow, inventory, projects, reports]) {
      expect(page).toContain('av-page-container')
    }
    for (const page of [dashboard, crm, finance, cashFlow, inventory, projects]) {
      expect(page).toContain('av-layout-grid av-layout-grid--metrics')
    }
  })

  it('documents layout adoption and accessibility constraints', () => {
    expect(gridDocs).toContain('Do not globally flatten every grid to one column')
    expect(gridDocs).toContain('keyboard focus')
    expect(gridDocs).toContain('visual certification')
  })
})
