import { useCallback, useEffect, useRef, useState } from 'react'
import { supabase } from './supabase'
import { useAuth } from './AuthContext'
import { useActiveBusinessId, useBusiness } from './BusinessContext'

export type CommercialProductCode =
  | 'marketplace_access'
  | 'marketplace_pro'
  | 'pulse'
  | 'country_market_intelligence'

export interface CommercialPrice {
  id: string
  product_code: CommercialProductCode
  currency: string
  billing_cycle: 'monthly' | 'yearly' | 'one_time'
  amount_minor: number
  future_amount_minor: number | null
  region_code: string | null
  is_sellable: boolean
}

export function useMarketplaceCommercials() {
  const { staff } = useAuth()
  const businessId = useActiveBusinessId(staff)
  const { loading: businessLoading } = useBusiness()
  const [prices, setPrices] = useState<CommercialPrice[]>([])
  const [hasAccess, setHasAccess] = useState(false)
  const [loading, setLoading] = useState(true)
  const refreshGenerationRef = useRef(0)

  const refresh = useCallback(async () => {
    const generation = ++refreshGenerationRef.current
    if (businessLoading) { setLoading(true); setPrices([]); setHasAccess(false); return }
    if (!businessId) {
      setPrices([])
      setHasAccess(false)
      setLoading(false)
      return
    }

    setLoading(true)
    setPrices([])
    setHasAccess(false)
    try {
      const [priceResult, accessResult] = await Promise.all([
        supabase
          .from('commercial_prices')
          .select('id,product_code,currency,billing_cycle,amount_minor,future_amount_minor,region_code,is_sellable')
          .in('product_code', ['marketplace_access', 'marketplace_pro'])
          .eq('currency', 'USD')
          .eq('is_sellable', true),
        supabase.rpc('can_access_marketplace', {
          p_business_id: businessId,
          p_product_code: 'marketplace_access',
        }),
      ])

      if (generation !== refreshGenerationRef.current) return
      if (priceResult.error) throw priceResult.error
      setPrices((priceResult.data || []) as CommercialPrice[])
      setHasAccess(accessResult.data === true)
    } catch (error) {
      if (generation !== refreshGenerationRef.current) return
      console.warn('Marketplace commercial state unavailable:', error)
      setPrices([])
      setHasAccess(false)
    } finally {
      if (generation === refreshGenerationRef.current) setLoading(false)
    }
  }, [businessId, businessLoading])

  useEffect(() => {
    void refresh()
  }, [refresh])

  return { prices, hasAccess, loading, refresh }
}
