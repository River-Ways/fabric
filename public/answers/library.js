(() => {
  const input = document.getElementById('library-search');
  const filters = [...document.querySelectorAll('[data-filter]')];
  const cards = [...document.querySelectorAll('.library-card')];
  const count = document.getElementById('library-count');
  const empty = document.getElementById('library-empty');
  if (!input || !count || !empty || cards.length === 0) return;

  let activeFilter = 'all';
  const normalize = (value) => value.toLocaleLowerCase().normalize('NFKD').replace(/[\u0300-\u036f]/g, '').trim();

  function render() {
    const query = normalize(input.value);
    let visible = 0;
    for (const card of cards) {
      const categoryMatch = activeFilter === 'all' || card.dataset.category === activeFilter;
      const haystack = normalize([card.textContent || '', card.dataset.keywords || ''].join(' '));
      const queryMatch = !query || haystack.includes(query);
      const show = categoryMatch && queryMatch;
      card.hidden = !show;
      if (show) visible += 1;
    }
    count.textContent = visible === 1 ? '1 resource' : visible + ' resources';
    empty.hidden = visible !== 0;
  }

  input.addEventListener('input', render);
  for (const button of filters) {
    button.addEventListener('click', () => {
      activeFilter = button.dataset.filter || 'all';
      for (const filter of filters) {
        const selected = filter === button;
        filter.classList.toggle('is-active', selected);
        filter.setAttribute('aria-pressed', String(selected));
      }
      render();
    });
  }
  render();
})();
