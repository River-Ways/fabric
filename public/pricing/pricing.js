(() => {
  const cards = [...document.querySelectorAll('.pricing-card')];
  const currencyButtons = [...document.querySelectorAll('[data-currency]')];
  const billingButtons = [...document.querySelectorAll('[data-billing]')];
  if (!cards.length) return;

  const params = new URLSearchParams(window.location.search);
  let currency = params.get('currency') === 'USD' ? 'USD' : 'NGN';
  let billing = params.get('billing') === 'yearly' ? 'yearly' : 'monthly';

  const formatMoney = (amount) => new Intl.NumberFormat(
    currency === 'NGN' ? 'en-NG' : 'en-US',
    { style: 'currency', currency, minimumFractionDigits: 0, maximumFractionDigits: 0 },
  ).format(amount);

  const render = () => {
    currencyButtons.forEach((button) => {
      button.setAttribute('aria-pressed', String(button.dataset.currency === currency));
    });
    billingButtons.forEach((button) => {
      button.setAttribute('aria-pressed', String(button.dataset.billing === billing));
    });

    cards.forEach((card) => {
      const monthly = Number(card.dataset[currency.toLowerCase() + 'Monthly']);
      const yearly = Number(card.dataset[currency.toLowerCase() + 'Yearly']);
      const monthlyEquivalent = billing === 'yearly' ? Math.round(yearly / 12) : monthly;
      const price = card.querySelector('[data-price-value]');
      const period = card.querySelector('[data-price-period]');
      const billed = card.querySelector('[data-price-billed]');
      const note = card.querySelector('[data-price-note]');
      if (!Number.isFinite(monthly) || !Number.isFinite(yearly) || !price || !period || !billed || !note) return;

      price.textContent = formatMoney(monthlyEquivalent);
      period.textContent = billing === 'yearly' ? '/month equivalent' : '/month';
      billed.textContent = billing === 'yearly'
        ? 'Billed annually at ' + formatMoney(yearly) + (currency === 'NGN' ? ' + 7.5% VAT' : '') + '. Save 2 months.'
        : 'Billed monthly at ' + formatMoney(monthly) + (currency === 'NGN' ? ' + 7.5% VAT' : '') + '.';
      note.textContent = currency === 'NGN'
        ? 'Price before VAT; checkout confirms the 7.5% VAT-inclusive total.'
        : 'International USD pricing. Paddle handles localized tax where applicable.';
      const choosePlan = card.querySelector('a');
      if (choosePlan) {
        choosePlan.href = 'https://app.avenize.com/pricing?currency=' + encodeURIComponent(currency) + '&billing=' + encodeURIComponent(billing);
        choosePlan.textContent = 'Continue with this pricing';
      }
    });

    const url = new URL(window.location.href);
    url.searchParams.set('currency', currency);
    url.searchParams.set('billing', billing);
    window.history.replaceState({}, '', url.pathname + url.search + url.hash);
  };

  currencyButtons.forEach((button) => {
    button.addEventListener('click', () => {
      if (button.dataset.currency === 'NGN' || button.dataset.currency === 'USD') {
        currency = button.dataset.currency;
        render();
      }
    });
  });

  billingButtons.forEach((button) => {
    button.addEventListener('click', () => {
      if (button.dataset.billing === 'monthly' || button.dataset.billing === 'yearly') {
        billing = button.dataset.billing;
        render();
      }
    });
  });

  render();
})();
