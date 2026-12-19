/* Avenize pre-paint theme resolver.
 *
 * Runs before first paint so the approved identity never flashes a neutral
 * white page. External (not inline) to satisfy the ASAL-5 root-document
 * contract, and dependency-free so it cannot fail on a slow network.
 *
 * It resolves PERSONAL APPEARANCE only (light | dark | system). It never
 * writes a palette token: both themes are fully specified by
 * avenize-design-constitution.css.
 */
(function () {
  var mode = 'system';
  try {
    var stored = localStorage.getItem('avenize-appearance');
    if (stored === 'light' || stored === 'dark' || stored === 'system') mode = stored;
  } catch (e) { /* storage blocked: fall back to system */ }
  var dark = mode === 'dark' || (mode === 'system' && window.matchMedia &&
    window.matchMedia('(prefers-color-scheme: dark)').matches);
  var root = document.documentElement;
  root.setAttribute('data-theme', dark ? 'dark' : 'light');
  root.setAttribute('data-appearance', mode);
  if (dark) root.classList.add('dark');
  var meta = document.querySelector('meta[name="theme-color"]');
  if (meta) meta.setAttribute('content', dark ? '#08070C' : '#FAFAF8');
})();
