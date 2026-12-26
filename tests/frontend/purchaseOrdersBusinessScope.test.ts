import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const purchaseOrders = readFileSync('src/pages/PurchaseOrders.tsx', 'utf8')

describe('Purchase order tenant mutation scope', () => {
  it('scopes draft edits to the active business', () => {
    expect(purchaseOrders).toMatch(
      /\.from\('purchase_orders'\)[\s\S]*?\.update\(\{ vendor_id:[\s\S]*?\.eq\('id', editing\.id\)[\s\S]*?\.eq\('business_id', staff\.business_id\)/,
    )
  })

  it('scopes status changes to the active business', () => {
    expect(purchaseOrders).toMatch(
      /\.update\(\{ status: newStatus \}\)[\s\S]*?\.eq\('id', po\.id\)[\s\S]*?\.eq\('business_id', staff\.business_id\)/,
    )
  })

  it('scopes deletion to the active business', () => {
    expect(purchaseOrders).toMatch(
      /\.delete\(\)[\s\S]*?\.eq\('id', po\.id\)[\s\S]*?\.eq\('business_id', staff\.business_id\)/,
    )
  })
})
