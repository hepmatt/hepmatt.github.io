// Lets the app open without a connection. Online, the newest files always win.
// The cache name is this app's own, because the rest of the website shares the same origin.
const CACHE = 'staff-and-ear-1';
const FILES = ['./', 'style.css', 'glyphs.js', 'music.js', 'staff.js', 'sound.js', 'app.js', 'manifest.webmanifest', 'icon.svg', 'icon-180.png', 'icon-192.png',
  'fonts/besley-700.woff2', 'fonts/libre-franklin-400.woff2', 'fonts/libre-franklin-600.woff2'];

self.addEventListener('install', e => e.waitUntil(caches.open(CACHE).then(c => c.addAll(FILES)).then(() => self.skipWaiting())));
self.addEventListener('activate', e => e.waitUntil(caches.keys()
  .then(names => Promise.all(names.filter(n => n.startsWith('staff-and-ear-') && n !== CACHE).map(n => caches.delete(n))))
  .then(() => self.clients.claim())));
self.addEventListener('fetch', e => {
  if (e.request.method !== 'GET' || !e.request.url.startsWith(self.registration.scope)) return;
  e.respondWith(fetch(e.request).then(res => {
    if (res.ok) { const copy = res.clone(); e.waitUntil(caches.open(CACHE).then(c => c.put(e.request, copy))); }
    return res;
  }).catch(() => caches.open(CACHE).then(c => c.match(e.request, { ignoreSearch: true })).then(hit => hit || Response.error())));
});
