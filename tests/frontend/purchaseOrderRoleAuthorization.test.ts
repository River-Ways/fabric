import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const purchaseOrders = readFileSync('src/pages/PurchaseOrders.tsx', 'utf8')

describe('Purchase order role authorization', () => {
  it('derives create and manage controls from the canonical purchases permission matrix', () => {
    expect(purchaseOrders).toMatch(/hasPermission\(staff\.role \|\| 'staff', 'purchases', 'create'\)/)
    expect(purchaseOrders).toMatch(/hasPermission\(staff\.role \|\| 'staff', 'purchases', 'manage'\)/)
  })

  it('requires create permission for PO creation and goods receipt submission', () => {
    expect(purchaseOrders).toMatch(/if \(!canCreatePurchases\) return/)
    expect(purchaseOrders).toMatch(/!canCreatePurchases \|\| !receivingPO/)
    expect(purchaseOrders).toMatch(/canReceive && canCreatePurchases/)
  })


  it('does not send an unsupported status column when creating a goods receipt', () => {
    const receiptInsert = purchaseOrders.match(/\.from\('goods_receipts'\)[\s\S]*?\.insert\(\{([\s\S]*?)\}\)/)
    expect(receiptInsert).not.toBeNull()
    expect(receiptInsert?.[1]).not.toMatch(/\bstatus\s*:/)
    expect(receiptInsert?.[1]).toMatch(/received_by:\s*staff\.id/)
  })

  it('requires manager-level permission for PO status changes, edits and deletion', () => {
    expect(purchaseOrders).toMatch(/!canManagePurchases \|\| !\['sent','closed'\]\.includes\(newStatus\)/)
    expect(purchaseOrders).toMatch(/if \(!canManagePurchases\) return/)
    expect(purchaseOrders).toMatch(/po\.status === 'draft' && canManagePurchases/)
  })
})
