# Avenize Tax Policy

## Nigeria

- Country: NG
- Tax type: VAT
- Standard display rate: 7.5%
- The previously discussed ₦2,000 amount is not an additional Avenize tax or platform fee.

## Other countries

Avenize must not hard-code a single global rate in the browser. Tax is determined from the customer's billing jurisdiction and applicable product/tax rules at checkout.

The billing layer should persist, per transaction:

- billing country and jurisdiction
- tax type
- tax rate returned by the provider/rules engine
- taxable subtotal
- tax amount
- total charged
- currency
- tax registration status where relevant
- provider calculation/reference where available

## Display rule

Before checkout, show the base price in the customer's selected currency and a clear message that applicable taxes are calculated from the billing country. Do not invent a tax rate where the tax provider has not supplied one.

## Accounting rule

The authoritative payment ledger stores the tax calculation used for the completed transaction. A browser-side estimate can never determine payment success or override the server/provider calculation.
