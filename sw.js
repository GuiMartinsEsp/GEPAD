// Funcionamento offline da tela de abertura. O app em si fica guardado no aparelho (IndexedDB),
// baixado do repositório privado. Só apaga caches do próprio GEPAD, para não mexer nos outros apps.
const CACHE = "gepad-v1d";
const SHELL = ["./", "index.html", "manifest.webmanifest", "icons/icon-192.png", "icons/icon-512.png", "icons/apple-touch-icon.png", "icons/favicon.png"];
self.addEventListener("install", e => { e.waitUntil(caches.open(CACHE).then(c => c.addAll(SHELL.map(u => new Request(u, { cache: "reload" })))).then(() => self.skipWaiting())); });
self.addEventListener("activate", e => { e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k.startsWith("gepad-") && k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener("fetch", e => {
  const req = e.request, url = new URL(req.url);
  if (req.method !== "GET" || url.origin !== self.location.origin) return;
  if (url.pathname.includes("/novo/")) return;   // versão de teste com login: fora do cache da tela de abertura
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
    // rede primeiro (ícones e arquivos sempre atualizados); sem internet, usa a cópia guardada
    const hit = await c.match(req, { ignoreSearch: true });
    return fetch(req, { cache: "no-cache" }).then(r => { if (r.ok) c.put(req, r.clone()); return r; }).catch(() => hit);
  }));
});
