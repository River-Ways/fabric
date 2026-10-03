# Avenize Country-to-Country Market Intelligence

## Purpose

Avenize can compare a business's current market with a target country by combining:

1. **Internal business evidence** — revenue, pipeline, won/closed deals, CRM contacts, overdue receivables, inventory economics and workforce.
2. **Recorded target-market exposure** — customers, leads, deals and revenue already associated with the target country.
3. **External country evidence** — verified country profiles and market metrics with source, date, methodology and confidence.
4. **Interpretation** — explicit gaps and opportunities, with facts separated from inference.

This is an Avenize Pulse capability, not generic market content.

## What the owner should see

For example:

**Nigeria → United States**

- What the business is doing today.
- What evidence already exists in the target country.
- What is different between the two markets.
- Gaps that must be closed before expansion can be treated as validated.
- Opportunities supported by the business's own evidence or verified external data.
- Currency, pricing, demand, regulatory, operating and competitive context when authoritative data has been loaded.
- Evidence provenance for every external figure.

Avenize must say **"insufficient data"** when evidence is missing. It must not manufacture market size, demand, returns or investment outcomes.

## Data boundaries

The business market exposure store is tenant-scoped and stores explicit country-linked business evidence.

Country profiles and country metrics are shared reference data. They must carry provenance and verification state.

The country market analysis RPC is business-scoped and does not aggregate one customer's private data into another customer's analysis.

## Future Pulse expansion

The same contract can ingest:

- FX rates and volatility.
- Inflation and interest rates.
- GDP and sector growth.
- Import/export and trade indicators.
- Commodity/input prices.
- Market demand and pricing benchmarks.
- Tax, regulatory and compliance indicators.
- Industry and competitor observations.
- Country-specific operating costs.
- Customer and lead demand signals.

These become context for the business rather than standalone news.

## Decision rule

Avenize informs the decision. It does not decide which country a business should enter, what an owner should invest in, or what return they will receive.
