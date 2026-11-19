(() => {
  const splash = document.querySelector('.av-boot-splash');
  if (!splash) return;

  const seenKey = 'avenize.brand-arrival-seen';
  let returning = false;
  try {
    returning = sessionStorage.getItem(seenKey) === '1';
    if (!returning) sessionStorage.setItem(seenKey, '1');
  } catch {
    // Storage may be unavailable; keep the arrival brief and non-blocking.
  }

  if (!returning && !window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
    splash.classList.add('is-first-arrival');
  }
})();
