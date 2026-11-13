import { useCallback, useEffect, useRef, useState } from 'react'
import { supabase } from './supabase'
import { useBusiness } from './BusinessContext'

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
  const { activeBusinessId, loading: businessLoading } = useBusiness()
  const [prices, setPrices] = useState<CommercialPrice[]>([])
  const [hasAccess, setHasAccess] = useState(false)
  const [loading, setLoading] = useState(true)
  const requestId = useRef(0)

  const refresh = useCallback(async () => {
    const request = ++requestId.current
    if (businessLoading || !activeBusinessId) {
      setPrices([])
      setHasAccess(false)
      setLoading(businessLoading)
      return
    }

    setLoading(true)
    try {
      const [priceResult, accessResult] = await Promise.all([
        supabase
          .from('commercial_prices')
          .select('id,product_code,currency,billing_cycle,amount_minor,future_amount_minor,region_code,is_sellable')
          .in('product_code', ['marketplace_access', 'marketplace_pro'])
          .eq('currency', 'USD')
          .eq('is_sellable', true),
        supabase.rpc('can_access_marketplace', {
          p_business_id: activeBusinessId,
          p_product_code: 'marketplace_access',
        }),
      ])

      if (request !== requestId.current) return
      if (priceResult.error) throw priceResult.error
      setPrices((priceResult.data || []) as CommercialPrice[])
      setHasAccess(accessResult.data === true)
    } catch (error) {
      if (request !== requestId.current) return
      console.warn('Marketplace commercial state unavailable:', error)
      setPrices([])
      setHasAccess(false)
    } finally {
      if (request === requestId.current) setLoading(false)
    }
  }, [activeBusinessId, businessLoading])

  useEffect(() => {
    void refresh()
  }, [refresh])

  return { prices, hasAccess, loading, refresh }
}
