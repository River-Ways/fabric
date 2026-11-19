(() => {
  const toggle = document.querySelector('.home-nav-toggle');
  const navigation = document.querySelector('#home-primary-navigation');

  const closeNavigation = ({ restoreFocus = false } = {}) => {
    if (!toggle || !navigation) return;
    toggle.setAttribute('aria-expanded', 'false');
    toggle.setAttribute('aria-label', 'Open navigation');
    navigation.classList.remove('is-open');
    if (restoreFocus) toggle.focus();
  };

  if (toggle && navigation) {
    toggle.addEventListener('click', () => {
      const isOpen = toggle.getAttribute('aria-expanded') === 'true';
      toggle.setAttribute('aria-expanded', String(!isOpen));
      toggle.setAttribute('aria-label', isOpen ? 'Open navigation' : 'Close navigation');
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
  }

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
