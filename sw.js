const CACHE_PREFIX = 'arabicbek:' + self.registration.scope + ':';
const CACHE_NAME = CACHE_PREFIX + 'v11';
const STATIC_ASSETS = ['./', './index.html', './manifest.webmanifest', './icon-192.png', './icon-512.png', './icon.svg', './audio/index.js', './audio/bayna-index.js', './bayna-data.js', './arena.js', './arena.css'];
const ASSET_URLS = new Set(STATIC_ASSETS.map(p => new URL(p, self.registration.scope).href));

self.addEventListener('install', event => {
  event.waitUntil(caches.open(CACHE_NAME).then(cache => cache.addAll(STATIC_ASSETS)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', event => {
  event.waitUntil(caches.keys().then(keys => Promise.all(
    keys.filter(k => (k.startsWith(CACHE_PREFIX) && k !== CACHE_NAME) || k === 'arabicbek-v1')
      .map(k => caches.delete(k))
  )).then(() => self.clients.claim()));
});

self.addEventListener('fetch', event => {
  const req = event.request;
  const url = new URL(req.url);
  if (req.method !== 'GET' || url.origin !== self.location.origin || !url.href.startsWith(self.registration.scope)) return;
  if (url.searchParams.has('release-check')) return; // release checks must always use network
  const isHtml = req.mode === 'navigate' && (url.pathname === new URL('./', self.registration.scope).pathname || url.pathname === new URL('./index.html', self.registration.scope).pathname);
  if (isHtml) {
    event.respondWith((async () => {
      const cache = await caches.open(CACHE_NAME);
      try {
        const res = await fetch(req);
        if (res.ok) await cache.put('./index.html', res.clone());
        return res;
      } catch (_) {
        return (await cache.match('./index.html')) || new Response('Hozir internet mavjud emas.', {status: 503, headers: {'Content-Type': 'text/plain; charset=utf-8'}});
      }
    })());
    return;
  }
  const audioPath = new URL('./audio/', self.registration.scope).pathname;
  if (url.pathname.startsWith(audioPath) && /\.mp3$/.test(url.pathname)) {
    event.respondWith((async () => {
      const cache = await caches.open(CACHE_NAME);
      const full = new Request(url.href);
      let res = await cache.match(full);
      if (!res) {
        try {
          res = await fetch(full);
          if (res.ok && res.status === 200) await cache.put(full, res.clone());
        } catch (_) { return new Response('', {status:503}); }
      }
      if (!req.headers.has('range') || res.status !== 200) return res;
      const bytes = await res.arrayBuffer();
      const match = /^bytes=(\d*)-(\d*)$/.exec(req.headers.get('range'));
      if (!match) return new Response(null,{status:416});
      const start = match[1] ? Number(match[1]) : Math.max(0,bytes.byteLength-Number(match[2]));
      const end = match[1] && match[2] ? Math.min(Number(match[2]),bytes.byteLength-1) : bytes.byteLength-1;
      if(start>end || start>=bytes.byteLength)return new Response(null,{status:416,headers:{'Content-Range':'bytes */'+bytes.byteLength}});
      return new Response(bytes.slice(start,end+1),{status:206,headers:{'Content-Type':'audio/mpeg','Accept-Ranges':'bytes','Content-Range':'bytes '+start+'-'+end+'/'+bytes.byteLength}});
    })());
    return;
  }
  if (url.pathname === audioPath+'index.js' || url.pathname === audioPath+'bayna-index.js') {
    event.respondWith(caches.open(CACHE_NAME).then(async cache => {
      try {const res=await fetch(req);if(res.ok)await cache.put(req,res.clone());return res;}
      catch (_) {return (await cache.match(req)) || new Response(url.pathname.endsWith('/bayna-index.js')?'window.BAYNA_AUDIO={};':'window.ARABICBEK_AUDIO={};',{headers:{'Content-Type':'application/javascript'}});}
    }));
    return;
  }
  if (!ASSET_URLS.has(url.href)) return;
  event.respondWith(caches.open(CACHE_NAME).then(async cache => (await cache.match(req)) || fetch(req)));
});
