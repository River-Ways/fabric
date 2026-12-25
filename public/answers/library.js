(() => {
  const input = document.getElementById('library-search');
  const cards = [...document.querySelectorAll('.library-card')];
  const count = document.getElementById('library-count');
  const empty = document.getElementById('library-empty');
  const categoryButtons = [...document.querySelectorAll('[data-filter]')];
  const intentButtons = [...document.querySelectorAll('[data-intent-filter]')];
  const audienceButtons = [...document.querySelectorAll('[data-audience-filter]')];
  const queryButtons = [...document.querySelectorAll('[data-query]')];
  if (!input || !count || !empty || cards.length === 0) return;

  let activeCategory = 'all';
  let activeIntent = 'all';
  let activeAudience = 'all';
  const normalize = (value) => value.toLocaleLowerCase().normalize('NFKD').replace(/[\u0300-\u036f]/g, '').trim();
  const includesFilter = (value, filter) => filter === 'all' || (value || '').split(',').includes(filter);

  function setActive(buttons, selected) {
    for (const button of buttons) {
      const active = button === selected;
      button.classList.toggle('is-active', active);
      button.setAttribute('aria-pressed', String(active));
    }
  }

  function render() {
    const query = normalize(input.value);
    let visible = 0;
    for (const card of cards) {
      const categoryMatch = includesFilter(card.dataset.category, activeCategory);
      const intentMatch = includesFilter(card.dataset.intent, activeIntent);
      const audienceMatch = includesFilter(card.dataset.audience, activeAudience);
      const haystack = normalize([
        card.textContent || '', card.dataset.keywords || '',
        card.dataset.intent || '', card.dataset.audience || ''
      ].join(' '));
      const show = categoryMatch && intentMatch && audienceMatch && (!query || haystack.includes(query));
      card.hidden = !show;
      if (show) visible += 1;
    }
    count.textContent = visible === 1 ? '1 resource' : visible + ' resources';
    empty.hidden = visible !== 0;
  }

  input.addEventListener('input', render);
  for (const button of categoryButtons) button.addEventListener('click', () => {
    activeCategory = button.dataset.filter || 'all';
    setActive(categoryButtons, button);
    render();
  });
  for (const button of intentButtons) button.addEventListener('click', () => {
    activeIntent = button.dataset.intentFilter || 'all';
    setActive(intentButtons, button);
    render();
  });
  for (const button of audienceButtons) button.addEventListener('click', () => {
    activeAudience = button.dataset.audienceFilter || 'all';
    setActive(audienceButtons, button);
    render();
  });
  for (const button of queryButtons) button.addEventListener('click', () => {
    activeCategory = 'all';
    activeIntent = 'all';
    activeAudience = 'all';
    setActive(categoryButtons, categoryButtons.find((item) => item.dataset.filter === 'all'));
    setActive(intentButtons, intentButtons.find((item) => item.dataset.intentFilter === 'all'));
    setActive(audienceButtons, audienceButtons.find((item) => item.dataset.audienceFilter === 'all'));
    input.value = button.dataset.query || '';
    input.dispatchEvent(new Event('input', { bubbles: true }));
    input.focus();
  });
  render();
})();
