// Funcionamento offline da tela de abertura. O app e o firebase-config.js ficam em cache;
// os dados ficam no Firebase (com cache próprio). Só apaga caches do próprio GEPAD, para não mexer nos outros apps.
const CACHE = "gepad-v2b";
const SHELL = ["./", "index.html", "firebase-config.js", "manifest.webmanifest", "icons/icon-192.png", "icons/icon-512.png", "icons/apple-touch-icon.png", "icons/favicon.png"];
self.addEventListener("install", e => { e.waitUntil(caches.open(CACHE).then(c => c.addAll(SHELL.map(u => new Request(u, { cache: "reload" })))).then(() => self.skipWaiting())); });
self.addEventListener("activate", e => { e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k.startsWith("gepad-") && k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener("fetch", e => {
  const req = e.request, url = new URL(req.url);
  if (req.method !== "GET" || url.origin !== self.location.origin) return;
  if (req.mode === "navigate") {
    // a página vem da rede; sem internet ou lenta (>4 s), usa a cópia guardada
    e.respondWith(caches.open(CACHE).then(async c => {
      const net = fetch(req.url, { cache: "no-cache" }).then(r => { if (r.ok) c.put("index.html", r.clone()); return r; });
      const hit = await c.match("index.html");
      if (!hit) return net;
      return Promise.race([net, new Promise(ok => setTimeout(() => ok(hit), 4000))]).catch(() => hit);
    }));
    return;
  }
  e.respondWith(caches.open(CACHE).then(async c => {
    const hit = await c.match(req, { ignoreSearch: true });
    const net = fetch(req, { cache: "no-cache" }).then(r => { if (r.ok) c.put(req, r.clone()); return r; }).catch(() => hit);
    return hit || net;
  }));
});
