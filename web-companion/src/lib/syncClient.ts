import type { SyncBlobDto } from './crypto.ts';
import { isSafeHttpUrl } from './sanitize.ts';

export interface SyncPushResponse {
  acknowledgedIds: string[];
  conflictIds: string[];
  serverTimestamp: number;
}

export interface SyncPullResponse {
  blobs: SyncBlobDto[];
  serverCursor: number;
  hasMore: boolean;
}

/** Ciphertext-only sync client targeting DayBook NestJS `/sync/push` & `/sync/pull`. */
export class ZeroKnowledgeSyncClient {
  private readonly serverUrl: string;
  private readonly userId: string;
  private readonly deviceId: string;

  constructor(serverUrl: string, userId: string, deviceId: string) {
    if (!isSafeHttpUrl(serverUrl)) {
      throw new Error('Invalid sync server URL.');
    }
    this.serverUrl = serverUrl.replace(/\/+$/, '');
    this.userId = userId;
    this.deviceId = deviceId;
  }

  public async pushCiphertext(blobs: SyncBlobDto[]): Promise<SyncPushResponse> {
    const res = await fetch(`${this.serverUrl}/sync/push`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        userId: this.userId,
        deviceId: this.deviceId,
        blobs,
      }),
    });
    if (!res.ok) {
      throw new Error(`Sync push failed with HTTP ${res.status}`);
    }
    return (await res.json()) as SyncPushResponse;
  }

  public async pullCiphertext(since: number = 0, limit: number = 100): Promise<SyncPullResponse> {
    const url = new URL(`${this.serverUrl}/sync/pull`);
    url.searchParams.set('userId', this.userId);
    url.searchParams.set('deviceId', this.deviceId);
    url.searchParams.set('since', String(since));
    url.searchParams.set('limit', String(limit));

    const res = await fetch(url.toString(), { method: 'GET' });
    if (!res.ok) {
      throw new Error(`Sync pull failed with HTTP ${res.status}`);
    }
    return (await res.json()) as SyncPullResponse;
  }
}
