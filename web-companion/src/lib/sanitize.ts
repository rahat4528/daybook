import type { DayBookPlainRecord, QrPairingPayload } from './crypto.ts';

/** Escapes arbitrary user content to neutralize HTML/attribute XSS contexts. */
export function escapeHtml(raw: string): string {
  return raw
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}

/** Rejects non-http(s) URLs such as `javascript:` or `data:`. */
export function isSafeHttpUrl(rawUrl: string): boolean {
  try {
    const parsed = new URL(rawUrl);
    return parsed.protocol === 'https:' || parsed.protocol === 'http:';
  } catch {
    return false;
  }
}

/** Strictly validates QR pairing JSON before initiating ECDH key agreement. */
export function validatePairingPayload(
  rawJson: string,
  nowMs: number = Date.now()
): QrPairingPayload {
  const parsed = JSON.parse(rawJson) as Partial<QrPairingPayload>;
  if (parsed.version !== 1) {
    throw new Error('Unsupported pairing payload version.');
  }
  if (!parsed.pairingId || !parsed.userId || !parsed.saltBase64 || !parsed.phonePublicJwk) {
    throw new Error('Incomplete QR pairing payload.');
  }
  if (!parsed.serverUrl || !isSafeHttpUrl(parsed.serverUrl)) {
    throw new Error('Unsafe pairing server URL.');
  }
  if (parsed.phonePublicJwk.kty !== 'EC' || parsed.phonePublicJwk.crv !== 'P-256') {
    throw new Error('Pairing key must use ECDH P-256.');
  }
  const expiresMs = Date.parse(parsed.expiresAt ?? '');
  if (Number.isNaN(expiresMs) || expiresMs <= nowMs) {
    throw new Error('QR pairing code has expired.');
  }
  return parsed as QrPairingPayload;
}

/** Filters decrypted entries strictly in browser memory. */
export function searchDecryptedRecords(
  records: DayBookPlainRecord[],
  query: string
): DayBookPlainRecord[] {
  const needle = query.trim().toLowerCase();
  if (!needle) return records;
  return records.filter(
    (r) =>
      r.title.toLowerCase().includes(needle) ||
      r.body.toLowerCase().includes(needle) ||
      r.dayKey.toLowerCase().includes(needle)
  );
}
