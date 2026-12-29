# ADR-0026: Web Companion PWA (WebCrypto Client-Side Decryption & Ephemeral QR Pairing)

- **Status**: Accepted (Part 23)
- **Date**: 2026-12-30

## Context
Part 23 requires a Next.js PWA companion with read-only Day Page & Book, task complete/uncomplete, quick capture into Inbox, in-browser search over decrypted data, ephemeral QR pairing, strict CSP, zero third-party scripts, CI dependency scanning, XSS tests, and offline ciphertext caching off by default.

## Decisions

1. **Standard WebCrypto (`crypto.subtle`) over extra WASM bundles**
   - Uses PBKDF2-HMAC-SHA256 (`210,000` iterations) + **AES-256-GCM** (split 16-byte tag matching `SyncBlobDto.macTagBase64`) and **ECDH P-256 + HKDF-SHA256** for ephemeral QR pairing.
   - Zero external cryptography dependencies; runs identically in modern browsers and Node 24 tests.

2. **In-memory only keys (`extractable: false`)**
   - `MemoryKeyVault` keeps the `CryptoKey` strictly inside JS closure memory with a 15-minute idle timeout and instant `lock()` wipe.
   - Zero `localStorage`, `sessionStorage`, `IndexedDB`, or cookies used.

3. **Separate `web-companion/` folder**
   - Preserves existing `web/` (Flutter Web), `website/` (marketing landing page), and `backend/` (NestJS ciphertext-only sync server).

4. **Strict CSP & Zero Third-Party Assets**
   - Headers in `next.config.mjs` set `script-src 'self'`, `font-src 'self'`, `object-src 'none'`, `frame-ancestors 'none'`, `Referrer-Policy: no-referrer`.
   - Font stack targets self-hosted Bangla fonts (`Noto Sans Bengali`, `Hind Siliguri`); dropping `.woff2` binaries into `web-companion/public/fonts/` enables offline bundled Bangla glyphs without Google Fonts CDN requests.
   - Note: SSR Next.js production deployments should add per-request CSP nonces via middleware for Next's inline hydration script rather than relaxing `script-src` to `'unsafe-inline'`.

5. **Offline ciphertext cache strictly OFF by default**
   - `public/sw.js` forwards `/sync/pull` directly to network unless the user explicitly enables the optional ciphertext cache toggle (and deletes the cache immediately when turned off).
