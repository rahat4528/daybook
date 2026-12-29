import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

import {
  MemoryKeyVault,
  base64ToBytes,
  bytesToBase64,
  createEphemeralPairingKeyPair,
  decryptEnvelope,
  deriveKeyFromPassphrase,
  derivePairingSessionKey,
  encryptEnvelope,
  randomBytes,
} from '../src/lib/crypto.ts';
import {
  escapeHtml,
  isSafeHttpUrl,
  searchDecryptedRecords,
  validatePairingPayload,
} from '../src/lib/sanitize.ts';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');

test('PBKDF2 + AES-256-GCM round-trip and wrong-key/MAC tamper rejection', async () => {
  const salt = randomBytes(16);
  const key = await deriveKeyFromPassphrase('strong-daybook-pass', salt, 10000);
  const wrongKey = await deriveKeyFromPassphrase('wrong-passphrase-123', salt, 10000);

  const sample = {
    id: 'entry_1',
    entityType: 'entry',
    dayKey: '2026-12-30',
    title: 'আজকের দিনলিপি',
    body: 'Encrypted strictly inside browser WebCrypto.',
    ts: '2026-12-30T02:00:00.000Z',
  };

  const blob = await encryptEnvelope(key, sample, { deviceId: 'web_test' });
  // Ciphertext & MAC MUST NOT expose plaintext
  const rawBlob = JSON.stringify(blob);
  assert.equal(rawBlob.includes('Encrypted strictly'), false);
  assert.equal(rawBlob.includes('আজকের দিনলিপি'), false);

  const decrypted = await decryptEnvelope(key, blob);
  assert.deepEqual(decrypted, sample);

  await assert.rejects(() => decryptEnvelope(wrongKey, blob));

  // Flip a byte in the GCM authentication tag -> MUST fail closed
  const tagBytes = base64ToBytes(blob.macTagBase64);
  tagBytes[0] ^= 0xff;
  await assert.rejects(() =>
    decryptEnvelope(key, { ...blob, macTagBase64: bytesToBase64(tagBytes) })
  );
});

test('Ephemeral ECDH P-256 QR pairing derives identical session key on Phone and Browser', async () => {
  const salt = randomBytes(16);
  const phone = await createEphemeralPairingKeyPair();
  const browser = await createEphemeralPairingKeyPair();

  const qrJson = JSON.stringify({
    version: 1,
    pairingId: 'pair_123',
    serverUrl: 'https://sync.example.com',
    userId: 'user_1',
    saltBase64: bytesToBase64(salt),
    phonePublicJwk: phone.publicJwk,
    expiresAt: new Date(Date.now() + 120_000).toISOString(),
  });

  const validated = validatePairingPayload(qrJson);
  const browserKey = await derivePairingSessionKey(
    browser.keyPair.privateKey,
    validated.phonePublicJwk,
    base64ToBytes(validated.saltBase64)
  );
  const phoneKey = await derivePairingSessionKey(
    phone.keyPair.privateKey,
    browser.publicJwk,
    salt
  );

  const captured = {
    id: 'inbox_qr_1',
    entityType: 'inbox_item',
    dayKey: '2026-12-30',
    title: 'Buy coffee beans on way home',
    body: '',
    ts: '2026-12-30T02:15:00.000Z',
  };
  const envelope = await encryptEnvelope(browserKey, captured, { deviceId: 'web_qr' });
  const phonePlain = await decryptEnvelope(phoneKey, envelope);
  assert.deepEqual(phonePlain, captured);

  // Expired QR rejected
  assert.throws(() =>
    validatePairingPayload(
      JSON.stringify({ ...JSON.parse(qrJson), expiresAt: '2020-01-01T00:00:00.000Z' })
    )
  );
});

test('MemoryKeyVault enforces idle timeout and instant lock wipe', async () => {
  const key = await deriveKeyFromPassphrase('memory-only-secret', randomBytes(16), 10000);
  const vault = new MemoryKeyVault(60_000);
  const t0 = 1_000_000;
  vault.unlock(key, t0);
  assert.equal(vault.isUnlocked(t0 + 30_000), true);
  assert.equal(vault.remainingSeconds(t0 + 30_000), 30);
  assert.equal(vault.isUnlocked(t0 + 61_000), false);
  assert.equal(vault.getKey(t0 + 61_000), null);

  vault.unlock(key, t0);
  vault.lock();
  assert.equal(vault.isUnlocked(t0), false);
});

test('XSS sanitization, safe URLs, and static security posture audit across src/', () => {
  const xss = '<img src=x onerror="alert(1)"><script>steal()</script>\'svg/onload=';
  const escaped = escapeHtml(xss);
  assert.equal(escaped.includes('<script>'), false);
  assert.equal(escaped.includes('<img'), false);
  assert.equal(escaped.includes('&lt;script&gt;'), true);
  assert.equal(escaped.includes('&quot;'), true);
  assert.equal(escaped.includes('&#39;'), true);

  assert.equal(isSafeHttpUrl('https://sync.daybook.app'), true);
  assert.equal(isSafeHttpUrl('javascript:alert(1)'), false);
  assert.equal(isSafeHttpUrl('data:text/html,<script>alert(1)</script>'), false);

  const hits = searchDecryptedRecords(
    [
      { id: '1', entityType: 'entry', dayKey: '2026-12-30', title: 'Alpha', body: 'Bangla note', ts: '' },
      { id: '2', entityType: 'task', dayKey: '2026-12-30', title: 'Beta', body: 'Milk', ts: '' },
    ],
    'bangla'
  );
  assert.equal(hits.length, 1);
  assert.equal(hits[0].id, '1');

  // Verify zero localStorage/sessionStorage/IndexedDB/dangerouslySetInnerHTML/3P scripts in src/
  const srcFiles = [
    path.join(rootDir, 'src/lib/crypto.ts'),
    path.join(rootDir, 'src/lib/sanitize.ts'),
    path.join(rootDir, 'src/lib/syncClient.ts'),
    path.join(rootDir, 'src/app/layout.tsx'),
    path.join(rootDir, 'src/app/page.tsx'),
  ];
  for (const file of srcFiles) {
    const raw = fs.readFileSync(file, 'utf8');
    // Strip JS/TS comments so security notes documenting prohibitions aren't flagged.
    const code = raw.replace(/\/\*[\s\S]*?\*\/|\/\/.*$/gm, '');
    assert.equal(code.includes('dangerouslySetInnerHTML'), false, `Found dangerouslySetInnerHTML in ${file}`);
    assert.equal(/\blocalStorage\s*(\.\s*(getItem|setItem|removeItem|clear|key|length)|\[)|\bwindow\.localStorage\b/.test(code), false, `Found localStorage API call in ${file}`);
    assert.equal(/\bsessionStorage\s*(\.\s*(getItem|setItem|removeItem|clear|key|length)|\[)|\bwindow\.sessionStorage\b/.test(code), false, `Found sessionStorage API call in ${file}`);
    assert.equal(/\bindexedDB\s*\.\s*(open|deleteDatabase)\b/i.test(code), false, `Found indexedDB API call in ${file}`);
    assert.equal(/fonts\.googleapis\.com|cdn\.jsdelivr\.net|unpkg\.com/.test(code), false, `Found 3P CDN in ${file}`);
  }
});

test('Full web-to-phone round-trip via real DayBook SyncService stores ZERO plaintext', async () => {
  const { SyncService } = require('../../backend/dist/modules/sync/sync.service.js');
  const syncService = new SyncService();

  const salt = randomBytes(16);
  const sharedKey = await deriveKeyFromPassphrase('shared-e2ee-roundtrip', salt, 10000);
  const secretText = 'SUPER_PRIVATE_INBOX_CAPTURE_98765';
  const webItem = {
    id: 'inbox_web_roundtrip_1',
    entityType: 'inbox_item',
    dayKey: '2026-12-30',
    title: secretText,
    body: 'Captured from browser PWA',
    ts: '2026-12-30T02:20:00.000Z',
  };

  // Web encrypts & pushes blind ciphertext envelope
  const envelope = await encryptEnvelope(sharedKey, webItem, { deviceId: 'web_pwa_1' });
  const pushRes = syncService.pushBlobs('user_rt', 'web_pwa_1', [envelope]);
  assert.deepEqual(pushRes.acknowledgedIds, ['inbox_web_roundtrip_1']);

  // Inspect server storage directly — ZERO plaintext allowed!
  const pullRes = syncService.pullBlobs('user_rt', 'android_phone_1', 0, 50);
  assert.equal(pullRes.blobs.length, 1);
  const serverJson = JSON.stringify(pullRes);
  assert.equal(serverJson.includes(secretText), false);
  assert.equal(serverJson.includes('Captured from browser'), false);

  // Phone pulls & decrypts identically
  const decryptedOnPhone = await decryptEnvelope(sharedKey, pullRes.blobs[0]);
  assert.deepEqual(decryptedOnPhone, webItem);
});
