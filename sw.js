/* Service worker do app de mídia. Objetivo: instalar na tela inicial e abrir rápido.
 * - HTML: sempre rede primeiro (o .htaccess já manda revalidar); se estiver offline, mostra a última versão guardada.
 * - Imagens locais (avatares, conquistas, ícones): cache primeiro (são pequenas e não mudam).
 * - Supabase/IA/WhatsApp: nunca passa por aqui (dados sempre ao vivo).
 * Suba o número da versão abaixo para limpar caches antigos.
 */
const VERSION = 'mm-v1';
const STATIC = ['/icons/'];

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => {
  e.waitUntil(caches.keys().then(keys => Promise.all(keys.filter(k => k !== VERSION).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});

self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;           // só arquivos do próprio site

  if (STATIC.some(p => url.pathname.startsWith(p))) {
    e.respondWith(caches.open(VERSION).then(async (c) => {
      const hit = await c.match(req);
      if (hit) return hit;
      const res = await fetch(req);
      if (res.ok) c.put(req, res.clone());
      return res;
    }));
    return;
  }
  if (req.mode === 'navigate') {
    e.respondWith(fetch(req).then(res => {
      if (res.ok) { const copy = res.clone(); caches.open(VERSION).then(c => c.put('/index.html', copy)); }
      return res;
    }).catch(async () => (await caches.match('/index.html')) || Response.error()));
  }
});
