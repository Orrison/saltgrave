// Saltgrave's service worker: it keeps a copy of the game so it opens with no connection.
// Every request goes to the network first and the copy is refreshed from the answer, so a
// player who is online always gets the newest files; the copy is used only when that fails.
//
// CI stamps VERSION with the commit it builds, so each published build changes this file and
// browsers install its worker. The new worker waits until the menu's Reload button asks it to
// take over, so a dive in progress is never swapped out from under the player.
const VERSION = 'dev'
const CACHE = 'saltgrave'
const SOUNDS = ['fire', 'dry', 'impact', 'mob-hit', 'mob-down', 'hurt', 'pickup', 'core', 'door', 'wake', 'bolt', 'win', 'death', 'music']
const SHELL = [
  './',
  'index.html',
  'game.js',
  'saltgrave.wasm',
  'manifest.webmanifest',
  'icons/icon-192.png',
  'icons/icon-512.png',
  'icons/apple-touch-icon.png',
  ...SOUNDS.map((name) => `sound/${name}.mp3`),
]

self.addEventListener('install', (event) => {
  event.waitUntil(caches.open(CACHE).then((cache) => cache.addAll(SHELL)))
})

self.addEventListener('activate', (event) => {
  event.waitUntil(self.clients.claim())
})

self.addEventListener('message', (event) => {
  if (event.data === 'activate') self.skipWaiting()
})

self.addEventListener('fetch', (event) => {
  const { request } = event
  if (request.method !== 'GET' || new URL(request.url).origin !== self.location.origin) return
  event.respondWith(
    fetch(request)
      .then((response) => {
        if (response.ok) {
          const copy = response.clone()
          event.waitUntil(caches.open(CACHE).then((cache) => cache.put(request, copy)))
        }
        return response
      })
      .catch(async () => {
        const saved = await caches.match(request, { ignoreSearch: true })
        if (saved) return saved
        if (request.mode === 'navigate') return caches.match('./')
        return Response.error()
      }),
  )
})
