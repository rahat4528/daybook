// Zero-knowledge WebCrypto engine for DayBook Web Companion.
// - All key derivation, ECDH ephemeral QR pairing, encryption, and decryption run
//   strictly inside the browser using standard `crypto.subtle`.
// - Keys are created with `extractable: false` and live in JS memory ONLY.
// - Zero `localStorage`, `sessionStorage`, `IndexedDB`, or cookies are ever touched.

export interface SyncBlobDto {
  id: string;
  entityType: 'entry' | 'task' | 'inbox_item';
  epoch: number;
  clientTimestamp: number;
  ivBase64: string;
  ciphertextBase64: string;
  macTagBase64: string;
  isTombstone: boolean;
  deviceId: string;
}

export interface DayBookPlainRecord {
  id: string;
  entityType: 'entry' | 'task' | 'inbox_item';
  dayKey: string;
  title: string;
  body: string;
  completed?: boolean;
  ts: string;
}

export interface QrPairingPayload {
  version: 1;
  pairingId: string;
  serverUrl: string;
  userId: string;
  saltBase64: string;
  phonePublicJwk: JsonWebKey;
  expiresAt: string;
}

const AES_GCM_TAG_BYTES = 16;
const PBKDF2_DEFAULT_ITERATIONS = 210_000;

export function bytesToBase64(bytes: Uint8Array): string {
  let binary = '';
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary);
}

export function base64ToBytes(b64: string): Uint8Array {
  const binary = atob(b64);
  const out = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    out[i] = binary.charCodeAt(i);
  }
  return out;
}

export function randomBytes(length: number): Uint8Array {
  const buf = new Uint8Array(length);
  globalThis.crypto.getRandomValues(buf);
  return buf;
}

function toArrayBuffer(bytes: Uint8Array): ArrayBuffer {
  return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
}

/** Derives a non-extractable AES-256-GCM key from a passphrase (never sent to server). */
export async function deriveKeyFromPassphrase(
  passphrase: string,
  salt: Uint8Array,
  iterations: number = PBKDF2_DEFAULT_ITERATIONS
): Promise<CryptoKey> {
  if (passphrase.trim().length < 6) {
    throw new Error('Passphrase must be at least 6 characters.');
  }
  const baseKey = await globalThis.crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(passphrase),
    'PBKDF2',
    false,
    ['deriveKey']
  );
  return globalThis.crypto.subtle.deriveKey(
    {
      name: 'PBKDF2',
      hash: 'SHA-256',
      salt: toArrayBuffer(salt),
      iterations,
    },
    baseKey,
    { name: 'AES-GCM', length: 256 },
    false,
    ['encrypt', 'decrypt']
  );
}

/** Creates an ephemeral ECDH P-256 key pair for QR-code browser pairing. */
export async function createEphemeralPairingKeyPair(): Promise<{
  keyPair: CryptoKeyPair;
  publicJwk: JsonWebKey;
}> {
  const keyPair = await globalThis.crypto.subtle.generateKey(
    { name: 'ECDH', namedCurve: 'P-256' },
    false,
    ['deriveBits']
  );
  const publicJwk = await globalThis.crypto.subtle.exportKey('jwk', keyPair.publicKey);
  return { keyPair, publicJwk };
}

/** Completes ECDH P-256 + HKDF-SHA256 key agreement into a non-extractable AES-256-GCM key. */
export async function derivePairingSessionKey(
  localPrivateKey: CryptoKey,
  peerPublicJwk: JsonWebKey,
  salt: Uint8Array
): Promise<CryptoKey> {
  const peerKey = await globalThis.crypto.subtle.importKey(
    'jwk',
    peerPublicJwk,
    { name: 'ECDH', namedCurve: 'P-256' },
    false,
    []
  );
  const sharedBits = await globalThis.crypto.subtle.deriveBits(
    { name: 'ECDH', public: peerKey },
    localPrivateKey,
    256
  );
  const hkdfBase = await globalThis.crypto.subtle.importKey(
    'raw',
    sharedBits,
    'HKDF',
    false,
    ['deriveKey']
  );
  return globalThis.crypto.subtle.deriveKey(
    {
      name: 'HKDF',
      hash: 'SHA-256',
      salt: toArrayBuffer(salt),
      info: new TextEncoder().encode('daybook-web-companion-v1'),
    },
    hkdfBase,
    { name: 'AES-GCM', length: 256 },
    false,
    ['encrypt', 'decrypt']
  );
}

/** Encrypts a plaintext DayBook record into a blind server-ready `SyncBlobDto`. */
export async function encryptEnvelope(
  key: CryptoKey,
  record: DayBookPlainRecord,
  options: { deviceId: string; epoch?: number; clientTimestamp?: number; isTombstone?: boolean }
): Promise<SyncBlobDto> {
  const iv = randomBytes(12);
  const plaintext = new TextEncoder().encode(JSON.stringify(record));
  const combined = new Uint8Array(
    await globalThis.crypto.subtle.encrypt(
      { name: 'AES-GCM', iv: toArrayBuffer(iv), tagLength: AES_GCM_TAG_BYTES * 8 },
      key,
      plaintext
    )
  );
  const ctEnd = combined.length - AES_GCM_TAG_BYTES;
  const ciphertext = combined.slice(0, ctEnd);
  const macTag = combined.slice(ctEnd);

  return {
    id: record.id,
    entityType: record.entityType,
    epoch: options.epoch ?? 1,
    clientTimestamp: options.clientTimestamp ?? Date.now(),
    ivBase64: bytesToBase64(iv),
    ciphertextBase64: bytesToBase64(ciphertext),
    macTagBase64: bytesToBase64(macTag),
    isTombstone: options.isTombstone ?? false,
    deviceId: options.deviceId,
  };
}

/** Decrypts and authenticates a blind `SyncBlobDto` strictly in browser memory. */
export async function decryptEnvelope(
  key: CryptoKey,
  blob: SyncBlobDto
): Promise<DayBookPlainRecord> {
  const iv = base64ToBytes(blob.ivBase64);
  const ciphertext = base64ToBytes(blob.ciphertextBase64);
  const macTag = base64ToBytes(blob.macTagBase64);
  const combined = new Uint8Array(ciphertext.length + macTag.length);
  combined.set(ciphertext, 0);
  combined.set(macTag, ciphertext.length);

  const plaintextBytes = await globalThis.crypto.subtle.decrypt(
    { name: 'AES-GCM', iv: toArrayBuffer(iv), tagLength: AES_GCM_TAG_BYTES * 8 },
    key,
    toArrayBuffer(combined)
  );
  const decoded = JSON.parse(new TextDecoder().decode(plaintextBytes)) as DayBookPlainRecord;
  return decoded;
}

/**
 * Memory-only session key holder with strict idle timeout & instant lock wipe.
 * Never persists keys to browser storage.
 */
export class MemoryKeyVault {
  private key: CryptoKey | null = null;
  private lastActivityMs = 0;
  private readonly timeoutMs: number;

  constructor(timeoutMs: number = 15 * 60 * 1000) {
    this.timeoutMs = timeoutMs;
  }

  public unlock(key: CryptoKey, nowMs: number = Date.now()): void {
    this.key = key;
    this.lastActivityMs = nowMs;
  }

  public lock(): void {
    this.key = null;
    this.lastActivityMs = 0;
  }

  public isUnlocked(nowMs: number = Date.now()): boolean {
    if (!this.key) return false;
    if (nowMs - this.lastActivityMs >= this.timeoutMs) {
      this.lock();
      return false;
    }
    return true;
  }

  public getKey(nowMs: number = Date.now()): CryptoKey | null {
    if (!this.isUnlocked(nowMs)) return null;
    this.lastActivityMs = nowMs;
    return this.key;
  }

  public remainingSeconds(nowMs: number = Date.now()): number {
    if (!this.isUnlocked(nowMs)) return 0;
    return Math.max(0, Math.ceil((this.timeoutMs - (nowMs - this.lastActivityMs)) / 1000));
  }
}
