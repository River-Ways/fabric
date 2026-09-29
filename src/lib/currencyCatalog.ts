export type CurrencyOption = { code: string; name: string; symbol: string; minorUnits: number }

// Currency is a business preference, not a country lock. A Nigerian business can choose USD, GBP, EUR, NGN, or any supported currency.
export const CURRENCY_CATALOG: readonly CurrencyOption[] = [
  {
    "code": "AED",
    "name": "UAE Dirham",
    "symbol": "د.إ",
    "minorUnits": 2
  },
  {
    "code": "AUD",
    "name": "Australian Dollar",
    "symbol": "A$",
    "minorUnits": 2
  },
  {
    "code": "BDT",
    "name": "Bangladeshi Taka",
    "symbol": "৳",
    "minorUnits": 2
  },
  {
    "code": "BHD",
    "name": "Bahraini Dinar",
    "symbol": "د.ب",
    "minorUnits": 3
  },
  {
    "code": "BRL",
    "name": "Brazilian Real",
    "symbol": "R$",
    "minorUnits": 2
  },
  {
    "code": "CAD",
    "name": "Canadian Dollar",
    "symbol": "CA$",
    "minorUnits": 2
  },
  {
    "code": "CHF",
    "name": "Swiss Franc",
    "symbol": "CHF",
    "minorUnits": 2
  },
  {
    "code": "CNY",
    "name": "Chinese Yuan",
    "symbol": "¥",
    "minorUnits": 2
  },
  {
    "code": "COP",
    "name": "Colombian Peso",
    "symbol": "COL$",
    "minorUnits": 2
  },
  {
    "code": "CZK",
    "name": "Czech Koruna",
    "symbol": "Kč",
    "minorUnits": 2
  },
  {
    "code": "DKK",
    "name": "Danish Krone",
    "symbol": "kr",
    "minorUnits": 2
  },
  {
    "code": "DZD",
    "name": "Algerian Dinar",
    "symbol": "دج",
    "minorUnits": 2
  },
  {
    "code": "EGP",
    "name": "Egyptian Pound",
    "symbol": "E£",
    "minorUnits": 2
  },
  {
    "code": "EUR",
    "name": "Euro",
    "symbol": "€",
    "minorUnits": 2
  },
  {
    "code": "GBP",
    "name": "Pound Sterling",
    "symbol": "£",
    "minorUnits": 2
  },
  {
    "code": "GHS",
    "name": "Ghanaian Cedi",
    "symbol": "GH₵",
    "minorUnits": 2
  },
  {
    "code": "HKD",
    "name": "Hong Kong Dollar",
    "symbol": "HK$",
    "minorUnits": 2
  },
  {
    "code": "IDR",
    "name": "Indonesian Rupiah",
    "symbol": "Rp",
    "minorUnits": 2
  },
  {
    "code": "ILS",
    "name": "Israeli New Shekel",
    "symbol": "₪",
    "minorUnits": 2
  },
  {
    "code": "INR",
    "name": "Indian Rupee",
    "symbol": "₹",
    "minorUnits": 2
  },
  {
    "code": "JPY",
    "name": "Japanese Yen",
    "symbol": "¥",
    "minorUnits": 0
  },
  {
    "code": "KES",
    "name": "Kenyan Shilling",
    "symbol": "KSh",
    "minorUnits": 2
  },
  {
    "code": "KRW",
    "name": "South Korean Won",
    "symbol": "₩",
    "minorUnits": 0
  },
  {
    "code": "KWD",
    "name": "Kuwaiti Dinar",
    "symbol": "د.ك",
    "minorUnits": 3
  },
  {
    "code": "MAD",
    "name": "Moroccan Dirham",
    "symbol": "د.م.",
    "minorUnits": 2
  },
  {
    "code": "MXN",
    "name": "Mexican Peso",
    "symbol": "MX$",
    "minorUnits": 2
  },
  {
    "code": "MYR",
    "name": "Malaysian Ringgit",
    "symbol": "RM",
    "minorUnits": 2
  },
  {
    "code": "NGN",
    "name": "Nigerian Naira",
    "symbol": "₦",
    "minorUnits": 2
  },
  {
    "code": "NOK",
    "name": "Norwegian Krone",
    "symbol": "kr",
    "minorUnits": 2
  },
  {
    "code": "NPR",
    "name": "Nepalese Rupee",
    "symbol": "रू",
    "minorUnits": 2
  },
  {
    "code": "OMR",
    "name": "Omani Rial",
    "symbol": "ر.ع.",
    "minorUnits": 3
  },
  {
    "code": "PHP",
    "name": "Philippine Peso",
    "symbol": "₱",
    "minorUnits": 2
  },
  {
    "code": "PKR",
    "name": "Pakistani Rupee",
    "symbol": "₨",
    "minorUnits": 2
  },
  {
    "code": "PLN",
    "name": "Polish Zloty",
    "symbol": "zł",
    "minorUnits": 2
  },
  {
    "code": "QAR",
    "name": "Qatari Riyal",
    "symbol": "ر.ق",
    "minorUnits": 2
  },
  {
    "code": "RUB",
    "name": "Russian Ruble",
    "symbol": "₽",
    "minorUnits": 2
  },
  {
    "code": "SAR",
    "name": "Saudi Riyal",
    "symbol": "ر.س",
    "minorUnits": 2
  },
  {
    "code": "SEK",
    "name": "Swedish Krona",
    "symbol": "kr",
    "minorUnits": 2
  },
  {
    "code": "SGD",
    "name": "Singapore Dollar",
    "symbol": "S$",
    "minorUnits": 2
  },
  {
    "code": "THB",
    "name": "Thai Baht",
    "symbol": "฿",
    "minorUnits": 2
  },
  {
    "code": "TRY",
    "name": "Turkish Lira",
    "symbol": "₺",
    "minorUnits": 2
  },
  {
    "code": "TZS",
    "name": "Tanzanian Shilling",
    "symbol": "TSh",
    "minorUnits": 2
  },
  {
    "code": "UAH",
    "name": "Ukrainian Hryvnia",
    "symbol": "₴",
    "minorUnits": 2
  },
  {
    "code": "USD",
    "name": "US Dollar",
    "symbol": "$",
    "minorUnits": 2
  },
  {
    "code": "VND",
    "name": "Vietnamese Dong",
    "symbol": "₫",
    "minorUnits": 0
  },
  {
    "code": "ZAR",
    "name": "South African Rand",
    "symbol": "R",
    "minorUnits": 2
  }
] as const
