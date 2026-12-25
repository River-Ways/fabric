window.dataLayer = window.dataLayer || [];
function gtag(){ window.dataLayer.push(arguments); }
gtag('consent', 'default', {
  analytics_storage: 'denied',
  ad_storage: 'denied',
  ad_user_data: 'denied',
  ad_personalization: 'denied',
  functionality_storage: 'denied',
  personalization_storage: 'denied',
  security_storage: 'granted',
  wait_for_update: 500,
});
gtag('js', new Date());

window.addEventListener('unhandledrejection', function (event) {
  var reason = event && event.reason;
  var message = reason && reason.message ? String(reason.message) : String(reason || '');
  if (!/Failed to fetch dynamically imported module|Importing a module script failed|module script/i.test(message)) return;
  if (sessionStorage.getItem('avenize-stale-shell-recovered') === '1') return;
  sessionStorage.setItem('avenize-stale-shell-recovered', '1');
  var clear = [];
  if ('serviceWorker' in navigator) clear.push(navigator.serviceWorker.getRegistrations().then(function (registrations) {
    return Promise.all(registrations.map(function (registration) { return registration.unregister(); }));
  }));
  if ('caches' in window) clear.push(caches.keys().then(function (names) {
    return Promise.all(names.filter(function (name) { return name.indexOf('avenize-') === 0; }).map(function (name) { return caches.delete(name); }));
  }));
  Promise.all(clear).finally(function () { window.location.reload(); });
});

function bootAvenizeShell() {
  var host = window.location.hostname;
  var isVercelAppHost = /^fabric-[a-z0-9-]+\\.vercel\\.app$/i.test(host);
  var isAppHost = host === 'app.avenize.com' || isVercelAppHost || host === 'localhost' || host === '127.0.0.1';
  if (!isAppHost) {
    var link = document.createElement('a');
    link.id = 'avenize-download-link';
    link.href = '/download/';
    link.textContent = 'Get the Avenize app';
    document.body.appendChild(link);
    return;
  }
  var manifest = document.createElement('link');
  manifest.rel = 'manifest';
  manifest.href = '/manifest.json';
  document.head.appendChild(manifest);
  var robots = document.querySelector('meta[name="robots"]');
  if (robots) robots.setAttribute('content', 'noindex, nofollow');
  var googlebot = document.querySelector('meta[name="googlebot"]');
  if (googlebot) googlebot.setAttribute('content', 'noindex, nofollow');
  var canonical = document.querySelector('link[rel="canonical"]');
  if (canonical) canonical.setAttribute('href', 'https://app.avenize.com/app');
  if ('serviceWorker' in navigator) {
    window.addEventListener('load', function () {
      navigator.serviceWorker.register('/sw.js').catch(function (err) { console.log('SW registration failed:', err); });
    });
  }
  if ('Notification' in window && Notification.permission === 'default') {
    // Permission remains user-initiated; never request automatically.
  }
}
if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', bootAvenizeShell);
else bootAvenizeShell();
