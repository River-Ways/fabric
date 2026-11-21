(() => {
  const setupNavigation = (toggleSelector, navigationSelector) => {
    const toggle = document.querySelector(toggleSelector);
    const navigation = document.querySelector(navigationSelector);
    if (!toggle || !navigation) return;
    const icon = toggle.querySelector('[aria-hidden="true"]');

    const closeNavigation = ({ restoreFocus = false } = {}) => {
      toggle.setAttribute('aria-expanded', 'false');
      toggle.setAttribute('aria-label', 'Open navigation');
      if (icon) icon.textContent = '☰';
      navigation.classList.remove('is-open');
      if (restoreFocus) toggle.focus();
    };

    toggle.addEventListener('click', () => {
      const isOpen = toggle.getAttribute('aria-expanded') === 'true';
      toggle.setAttribute('aria-expanded', String(!isOpen));
      toggle.setAttribute('aria-label', isOpen ? 'Open navigation' : 'Close navigation');
      if (icon) icon.textContent = isOpen ? '☰' : '×';
      navigation.classList.toggle('is-open', !isOpen);
    });

    navigation.addEventListener('click', (event) => {
      if (event.target instanceof Element && event.target.closest('a')) closeNavigation();
    });

    document.addEventListener('keydown', (event) => {
      if (event.key === 'Escape' && navigation.classList.contains('is-open')) {
        closeNavigation({ restoreFocus: true });
      }
    });

    window.addEventListener('resize', () => {
      if (window.innerWidth > 650) closeNavigation();
    });
  };

  setupNavigation('.home-nav-toggle', '#home-primary-navigation');
  setupNavigation('.site-nav-toggle', '#site-primary-navigation');

  const relationshipData = {
    customer: [
      'Every relationship has a next step.',
      'Keep customer context connected to the work, ownership and outcome that follow.',
    ],
    work: [
      'Projects reveal their dependencies.',
      'Connect milestones, blockers and owners without losing the customer context.',
    ],
    people: [
      'Accountability travels with the work.',
      'Make clear who owns an action, who can approve it and what happens next.',
    ],
    money: [
      'Financial impact stays connected.',
      'Relate invoices and commitments to the work and decisions behind them.',
    ],
  };

  const relationshipButtons = [...document.querySelectorAll('.relationship-node')];
  const insightTitle = document.querySelector('#insight-title');
  const insightCopy = document.querySelector('#insight-copy');

  relationshipButtons.forEach((button) => {
    button.addEventListener('click', () => {
      const selectedTopic = relationshipData[button.dataset.topic];
      if (!selectedTopic || !insightTitle || !insightCopy) return;

      relationshipButtons.forEach((item) => {
        const selected = item === button;
        item.classList.toggle('is-selected', selected);
        item.setAttribute('aria-pressed', String(selected));
      });

      insightTitle.textContent = selectedTopic[0];
      insightCopy.textContent = selectedTopic[1];
    });
  });
})();
