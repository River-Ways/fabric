(function () {
  'use strict';
  var id = 'G-Y3Z19CEEP8', key = 'cookie_consent';
  var pixelMeta = document.querySelector('meta[name="meta-pixel-id"]');
  var pixelId = pixelMeta && /^\d+$/.test(pixelMeta.content || '') ? pixelMeta.content : '';
  window.dataLayer = window.dataLayer || [];
  if (typeof window.gtag !== 'function') window.gtag = function () { window.dataLayer.push(arguments); };
  window.gtag('consent', 'default', { analytics_storage: 'denied', functionality_storage: 'denied', personalization_storage: 'denied', security_storage: 'granted', ad_storage: 'denied', ad_user_data: 'denied', ad_personalization: 'denied', wait_for_update: 500 });
  window.gtag('js', new Date());

  function read() {
    try {
      var v = JSON.parse(localStorage.getItem(key) || 'null');
      return v && typeof v === 'object' ? { analytics: v.analytics === true, marketing: v.marketing === true, functional: v.functional === true } : null;
    } catch (_) { return null; }
  }
  function loadTag() {
    if (window.__avenizeGoogleTagLoaded || window.__avenizeGoogleTagLoading || document.querySelector('script[data-avenize-google-tag]')) return;
    var s = document.createElement('script');
    if (!window.__avenizeGoogleTagConfigured) { window.gtag('config', id); window.__avenizeGoogleTagConfigured = true; }
    s.async = true; s.src = '/metrics/?id=' + id;
    s.dataset.avenizeGoogleTag = 'true';
    s.onload = function () { window.__avenizeGoogleTagLoaded = true; window.__avenizeGoogleTagLoading = false; };
    s.onerror = function () { window.__avenizeGoogleTagLoading = false; s.remove(); };
    window.__avenizeGoogleTagLoading = true; document.head.appendChild(s);
  }
  function isSafeMetaPageView() {
    var host = window.location.hostname;
    if (host !== 'avenize.com' && host !== 'www.avenize.com') return false;
    if (window.location.search || window.location.hash) return false;
    var path = window.location.pathname;
    if (/^\/(sign|join|portal|quote|lead|auth|app)(\/|$)/i.test(path)) return false;
    var segments = path.split('/').filter(Boolean);
    return !segments.some(function (segment) {
      return segment.indexOf('@') !== -1 ||
        /^\+?\d{7,15}$/.test(segment) ||
        /^[a-f0-9]{8}-[a-f0-9]{4}-[1-5][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/i.test(segment) ||
        /^[A-Za-z0-9_-]{24,}$/.test(segment);
    });
  }
  function loadMetaPixel() {
    // Meta automatically collects the current page URL. Suppress its PageView
    // entirely on query-bearing, token-bearing, auth and internal routes.
    if (!pixelId || !isSafeMetaPageView() || window.__avenizeMetaPixelLoaded || window.__avenizeMetaPixelLoading) return;
    if (!window.fbq) {
      var n = window.fbq = function () { n.callMethod ? n.callMethod.apply(n, arguments) : n.queue.push(arguments); };
      if (!window._fbq) window._fbq = n;
      n.push = n; n.loaded = true; n.version = '2.0'; n.queue = [];
    }
    window.fbq('init', pixelId);
    window.fbq('track', 'PageView');
    var script = document.createElement('script');
    script.async = true;
    script.src = 'https://connect.facebook.net/en_US/fbevents.js';
    script.onload = function () { window.__avenizeMetaPixelLoaded = true; window.__avenizeMetaPixelLoading = false; };
    script.onerror = function () { window.__avenizeMetaPixelLoading = false; script.remove(); };
    window.__avenizeMetaPixelLoading = true;
    document.head.appendChild(script);
  }
  function apply(p) {
    window.gtag('consent', 'update', {
      analytics_storage: p.analytics ? 'granted' : 'denied',
      functionality_storage: p.functional ? 'granted' : 'denied',
      personalization_storage: p.functional ? 'granted' : 'denied',
      security_storage: 'granted',
      ad_storage: 'denied',
      ad_user_data: 'denied',
      ad_personalization: 'denied'
    });
    if (p.analytics) loadTag();
    if (p.marketing) loadMetaPixel();
  }
  var banner = null, settings = null;
  function removeBanner() { if (banner) banner.remove(); banner = null; }
  function addSettingsButton() {
    if (settings) return;
    settings = document.createElement('button'); settings.type = 'button';
    settings.className = 'avz-cookie-settings'; settings.textContent = 'Cookie settings';
    settings.addEventListener('click', function () { show(true); });
    document.body.appendChild(settings);
  }
  function save(p) {
    var previous = read(), next = { essential: true, analytics: !!p.analytics, marketing: !!p.marketing, functional: !!p.functional, timestamp: new Date().toISOString() };
    try { localStorage.setItem(key, JSON.stringify(next)); } catch (_) {}
    apply(next);
    if (previous && ((previous.analytics && !next.analytics) || (previous.marketing && !next.marketing))) { location.reload(); return; }
    removeBanner(); addSettingsButton();
  }
  function showPanel() {
    banner.querySelector('[data-panel]').hidden = false;
    banner.querySelectorAll('[data-action="customize"],[data-action="reject"],[data-action="accept"]').forEach(function (b) { b.hidden = true; });
  }
  function show(openSettings) {
    if (banner) { banner.hidden = false; if (openSettings) showPanel(); return; }
    var p = read() || { analytics: false, marketing: false, functional: false };
    banner = document.createElement('aside'); banner.className = 'avz-cookie-banner';
    banner.setAttribute('role', 'dialog'); banner.setAttribute('aria-labelledby', 'avz-cookie-title');
    banner.innerHTML = '<div class="avz-cookie-card"><p class="avz-cookie-eyebrow">YOUR PRIVACY</p><h2 id="avz-cookie-title">We value your privacy</h2><p>Choose whether Avenize may use optional analytics and marketing technologies. Essential storage is always on.</p><div class="avz-cookie-actions"><button type="button" data-action="customize" class="avz-cookie-button avz-cookie-secondary">Customize</button><button type="button" data-action="reject" class="avz-cookie-button avz-cookie-secondary">Reject all</button><button type="button" data-action="accept" class="avz-cookie-button avz-cookie-primary">Accept all</button></div><div class="avz-cookie-panel" data-panel hidden><label><input type="checkbox" checked disabled> Essential — required</label><label><input type="checkbox" data-pref="analytics"> Analytics</label><label><input type="checkbox" data-pref="marketing"> Marketing</label><label><input type="checkbox" data-pref="functional"> Functional</label><div class="avz-cookie-actions"><button type="button" data-action="save" class="avz-cookie-button avz-cookie-primary">Save preferences</button><button type="button" data-action="cancel" class="avz-cookie-button avz-cookie-secondary">Cancel</button></div></div></div>';
    document.body.appendChild(banner);
    var a = banner.querySelector('[data-pref="analytics"]'), m = banner.querySelector('[data-pref="marketing"]'), f = banner.querySelector('[data-pref="functional"]');
    a.checked = p.analytics; m.checked = p.marketing; f.checked = p.functional;
    banner.querySelector('[data-action="accept"]').addEventListener('click', function () { save({ analytics: true, marketing: true, functional: true }); });
    banner.querySelector('[data-action="reject"]').addEventListener('click', function () { save({ analytics: false, marketing: false, functional: false }); });
    banner.querySelector('[data-action="customize"]').addEventListener('click', showPanel);
    banner.querySelector('[data-action="save"]').addEventListener('click', function () { save({ analytics: a.checked, marketing: m.checked, functional: f.checked }); });
    banner.querySelector('[data-action="cancel"]').addEventListener('click', function () {
      if (read()) { removeBanner(); return; }
      banner.querySelector('[data-panel]').hidden = true;
      banner.querySelectorAll('[data-action="customize"],[data-action="reject"],[data-action="accept"]').forEach(function (button) { button.hidden = false; });
    });
    if (openSettings) showPanel();
  }
  var saved = read();
  if (saved) { apply(saved); if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', addSettingsButton, { once: true }); else addSettingsButton(); }
  else if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', function () { show(false); }, { once: true });
  else show(false);
})();
