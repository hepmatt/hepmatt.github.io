// Network first, saved copy when offline.
const N="know-matt-1";
self.addEventListener("install",e=>{self.skipWaiting();e.waitUntil(caches.open(N).then(c=>c.addAll(["./","manifest.webmanifest","icon-192.png"])))});
self.addEventListener("activate",e=>e.waitUntil(self.clients.claim()));
self.addEventListener("fetch",e=>{if(e.request.method!=="GET")return;
e.respondWith(fetch(e.request).then(r=>{const k=r.clone();caches.open(N).then(c=>c.put(e.request,k));return r}).catch(()=>caches.match(e.request)))});
