// DayBook Web Companion Service Worker
// Invariant: Offline ciphertext cache is STRICTLY OFF BY DEFAULT.
// Decryption keys, passphrases, and plaintext NEVER touch caches or storage.

const CIPHERTEXT_CACHE = 'daybook-ciphertext-v1';
let ciphertextCacheEnabled = false;

self.addEventListener('message', (event) => {
  if (event.data && event.data.type === 'SET_CIPHERTEXT_CACHE') {
    ciphertextCacheEnabled = event.data.enabled === true;
    if (!ciphertextCacheEnabled) {
      event.waitUntil(caches.delete(CIPHERTEXT_CACHE));
    }
  }
});

self.addEventListener('fetch', (event) => {
  const url = new URL(event.request.url);
  if (url.pathname.endsWith('/sync/pull') && event.request.method === 'GET') {
    if (!ciphertextCacheEnabled) {
      return; // Pass straight to network — no offline cache stored.
    }
    event.respondWith(
      fetch(event.request)
        .then((res) => {
          if (res.ok) {
            const copy = res.clone();
            caches.open(CIPHERTEXT_CACHE).then((c) => c.put(event.request, copy));
          }
          return res;
        })
        .catch(() => caches.match(event.request))
    );
  }
});
