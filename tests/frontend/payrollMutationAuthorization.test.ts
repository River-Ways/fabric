import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const payroll = readFileSync('src/pages/Payroll.tsx', 'utf8')

describe('Payroll mutation authorization', () => {
  it('checks the active business, role and legal status transition before updating', () => {
    expect(payroll).toMatch(/run\.business_id !== staff\.business_id/)
    expect(payroll).toMatch(/allowedTransitions: Record<PayrollRun\['status'\], string\[]>/)
    expect(payroll).toMatch(/newStatus === 'approved' \? !canApprove : !canManage/)
  })

  it('uses tenant and current-status predicates for status changes', () => {
    expect(payroll).toMatch(
      /\.update\(updateData\)[\s\S]*?\.eq\('id', run\.id\)[\s\S]*?\.eq\('business_id', staff\.business_id\)[\s\S]*?\.eq\('status', run\.status\)/,
    )
  })

  it('restricts deletion to manageable draft runs in the active business', () => {
    expect(payroll).toMatch(/if \(!staff\?\.business_id \|\| !canManage\) return/)
    expect(payroll).toMatch(
      /\.delete\(\)[\s\S]*?\.eq\('id', id\)[\s\S]*?\.eq\('business_id', staff\.business_id\)[\s\S]*?\.eq\('status', 'draft'\)/,
    )
  })
})
