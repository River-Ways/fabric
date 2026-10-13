#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const helper = readFileSync('src/lib/auditLogger.ts', 'utf8')
const page = readFileSync('src/pages/CurrencyExchange.tsx', 'utf8')
const validity = readFileSync('src/lib/exchangeRateValidity.ts', 'utf8')
const validityTest = readFileSync('tests/frontend/lib/exchangeRateValidity.test.ts', 'utf8')
const migration = readFileSync('supabase/migrations/20261011160000_currency_conversion_fail_closed.sql', 'utf8')
const failures = []

if (/return data \|\| amount/.test(helper)) failures.push('convertCurrency must not silently return the unconverted amount when the RPC fails')
if (/return data \|\| 1/.test(helper)) failures.push('getExchangeRate must not fabricate a 1:1 rate when the RPC fails')
if (!/Promise<number \| null>/.test(helper.slice(helper.indexOf('export async function convertCurrency'), helper.indexOf('export default'))) ||
    !/Promise<number \| null>/.test(helper.slice(helper.indexOf('export async function getExchangeRate'), helper.indexOf('export default')))) {
  failures.push('currency helper return types must represent an unavailable conversion')
}
if (!/return null/.test(helper.slice(helper.indexOf('export async function convertCurrency'), helper.indexOf('export default'))) ||
    !/return null/.test(helper.slice(helper.indexOf('export async function getExchangeRate'), helper.indexOf('export default')))) {
  failures.push('currency helper errors and missing rates must fail closed')
}
if (/RETURN COALESCE\(v_rate,\s*1\)/i.test(migration)) failures.push('get_exchange_rate must not default a missing pair to 1')
if (!/RETURN v_rate;/i.test(migration)) failures.push('get_exchange_rate must return NULL when no effective rate exists')
if (!/IF v_rate IS NULL OR v_rate <= 0 THEN\s+RETURN NULL;/i.test(migration)) failures.push('convert_currency must refuse missing or nonpositive rates')
if (!/exchange_rates_rate_positive_check/.test(migration) ||
    !/CHECK \(rate IS NULL OR rate > 0\)/.test(migration) ||
    /ALTER COLUMN rate SET NOT NULL/.test(migration)) {
  failures.push('database must reject nonpositive rates without making legacy NULL rows block migration')
}
if (!/newRate\.rate <= 0/.test(page) || !/newRate\.base_currency === newRate\.target_currency/.test(page)) failures.push('rate editor must reject nonpositive rates and identical currency pairs')
if (!/if \(error\) throw error/.test(page) || !/setRatesLoadError\(true\)/.test(page) || !/no conversion rate has been assumed/.test(page)) failures.push('rate loading errors must be visible and must not be presented as a normal empty-rate state')
if (!/catch \(e\) \{[\s\S]*?setRates\(\[\]\)[\s\S]*?setRatesLoadError\(true\)/.test(page)) failures.push('a failed refresh must clear stale rates so old values cannot continue to drive conversions')
if (!/setRates\(\[\]\)[\s\S]*?setConvertedAmount\(null\)/.test(page)) failures.push('rate refresh and business-context changes must clear stale conversion output')
if (!/if \(!staff\?\.business_id\) \{[\s\S]*?setRates\(\[\]\)[\s\S]*?setLoading\(false\)/.test(page) || !/Never show the previous business's snapshot/.test(page)) failures.push('business-context changes must clear prior rates and end the loading state')
if (!/isEffectiveExchangeRate/.test(page) || !/effective_from <= asOf/.test(validity) || !/effective_to >= asOf/.test(validity)) failures.push('converter must ignore rates outside their effective date window')
if (!/rejects a future-dated rate/.test(validityTest) || !/rejects an expired rate/.test(validityTest) || !/rejects zero, negative, null, and non-finite rates/.test(validityTest)) failures.push('effective-date and invalid-rate regression tests must cover future, expired, and invalid rates')
if (!/min="0\.00000001"/.test(page)) failures.push('rate editor must expose a positive minimum')

if (failures.length) {
  console.error('SECURITY: currency conversion audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: currency conversion audit passed — missing rates fail closed; legacy NULL rows do not block migration; new rates must be positive and distinct-currency.')
