'use client';

import { useEffect, useMemo, useRef, useState } from 'react';
import {
  MemoryKeyVault,
  base64ToBytes,
  createEphemeralPairingKeyPair,
  deriveKeyFromPassphrase,
  derivePairingSessionKey,
  decryptEnvelope,
  encryptEnvelope,
  randomBytes,
  type DayBookPlainRecord,
  type SyncBlobDto,
} from '../lib/crypto';
import { searchDecryptedRecords, validatePairingPayload } from '../lib/sanitize';
import { ZeroKnowledgeSyncClient } from '../lib/syncClient';

type ActiveTab = 'day' | 'book' | 'tasks' | 'inbox';

export default function DayBookCompanionPage() {
  const vaultRef = useRef<MemoryKeyVault>(new MemoryKeyVault(15 * 60 * 1000));
  const [unlocked, setUnlocked] = useState(false);
  const [remainingSec, setRemainingSec] = useState(0);
  const [activeTab, setActiveTab] = useState<ActiveTab>('day');

  // Unlock / QR Pairing state (never persisted to localStorage!)
  const [serverUrl, setServerUrl] = useState('http://localhost:3000');
  const [userId, setUserId] = useState('local-user');
  const [passphrase, setPassphrase] = useState('');
  const [qrInput, setQrInput] = useState('');
  const [status, setStatus] = useState('');
  const [error, setError] = useState('');

  // In-memory decrypted records (wiped immediately on lock or timeout)
  const [records, setRecords] = useState<DayBookPlainRecord[]>([]);
  const [searchQuery, setSearchQuery] = useState('');
  const [captureText, setCaptureText] = useState('');
  const [offlineCiphertextCache, setOfflineCiphertextCache] = useState(false);
  const [deviceId] = useState(() => `web_${Math.random().toString(36).slice(2, 10)}`);

  const handleLock = () => {
    vaultRef.current.lock();
    setUnlocked(false);
    setRecords([]);
    setPassphrase('');
    setQrInput('');
    setCaptureText('');
    setSearchQuery('');
    setRemainingSec(0);
    setStatus('Locked. Session key wiped from memory.');
  };

  useEffect(() => {
    if (!unlocked) return;
    const timer = setInterval(() => {
      const left = vaultRef.current.remainingSeconds();
      setRemainingSec(left);
      if (left <= 0) {
        handleLock();
      }
    }, 1000);
    return () => clearInterval(timer);
  }, [unlocked]);

  useEffect(() => {
    if (typeof navigator !== 'undefined' && 'serviceWorker' in navigator) {
      navigator.serviceWorker.controller?.postMessage({
        type: 'SET_CIPHERTEXT_CACHE',
        enabled: offlineCiphertextCache,
      });
    }
  }, [offlineCiphertextCache]);

  const syncPullAndDecrypt = async () => {
    const key = vaultRef.current.getKey();
    if (!key) return;
    try {
      const client = new ZeroKnowledgeSyncClient(serverUrl, userId, deviceId);
      const pulled = await client.pullCiphertext(0, 100);
      const decrypted: DayBookPlainRecord[] = [];
      for (const blob of pulled.blobs) {
        if (blob.isTombstone) continue;
        try {
          decrypted.push(await decryptEnvelope(key, blob));
        } catch {
          // Skip envelopes not encrypted with active session key
        }
      }
      setRecords(decrypted);
      setStatus(`Synced ${decrypted.length} decrypted record(s) into memory.`);
    } catch (err) {
      setStatus(`Offline / sync unavailable (${err instanceof Error ? err.message : 'network error'}).`);
    }
  };

  const handleUnlockPassphrase = async () => {
    setError('');
    try {
      const salt = new TextEncoder().encode(`daybook:${userId}`);
      const key = await deriveKeyFromPassphrase(passphrase, salt);
      vaultRef.current.unlock(key);
      setPassphrase('');
      setUnlocked(true);
      setRemainingSec(vaultRef.current.remainingSeconds());
      await syncPullAndDecrypt();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to derive key.');
    }
  };

  const handleLinkByQr = async () => {
    setError('');
    try {
      const payload = validatePairingPayload(qrInput);
      const { keyPair } = await createEphemeralPairingKeyPair();
      const sessionKey = await derivePairingSessionKey(
        keyPair.privateKey,
        payload.phonePublicJwk,
        base64ToBytes(payload.saltBase64)
      );
      setServerUrl(payload.serverUrl);
      setUserId(payload.userId);
      vaultRef.current.unlock(sessionKey);
      setQrInput('');
      setUnlocked(true);
      setRemainingSec(vaultRef.current.remainingSeconds());
      setStatus('Linked via ephemeral ECDH P-256 key exchange.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Invalid QR pairing payload.');
    }
  };

  const pushRecord = async (record: DayBookPlainRecord) => {
    const key = vaultRef.current.getKey();
    if (!key) {
      handleLock();
      return;
    }
    const blob: SyncBlobDto = await encryptEnvelope(key, record, { deviceId });
    setRecords((prev) => {
      const rest = prev.filter((item) => item.id !== record.id);
      return [record, ...rest];
    });
    try {
      const client = new ZeroKnowledgeSyncClient(serverUrl, userId, deviceId);
      await client.pushCiphertext([blob]);
      setStatus(`Pushed blind ciphertext envelope (${record.id}).`);
    } catch {
      setStatus(`Saved encrypted envelope in session memory (sync server offline).`);
    }
  };

  const handleQuickCapture = async () => {
    const text = captureText.trim();
    if (!text) return;
    const now = new Date();
    const record: DayBookPlainRecord = {
      id: `inbox_web_${now.getTime()}_${randomBytes(3).join('')}`,
      entityType: 'inbox_item',
      dayKey: now.toISOString().slice(0, 10),
      title: text,
      body: '',
      ts: now.toISOString(),
    };
    setCaptureText('');
    await pushRecord(record);
    setActiveTab('inbox');
  };

  const handleToggleTask = async (task: DayBookPlainRecord) => {
    const updated: DayBookPlainRecord = {
      ...task,
      completed: !task.completed,
      ts: new Date().toISOString(),
    };
    await pushRecord(updated);
  };

  const filtered = useMemo(
    () => searchDecryptedRecords(records, searchQuery),
    [records, searchQuery]
  );
  const todayKey = new Date().toISOString().slice(0, 10);
  const dayEntries = filtered.filter((r) => r.entityType === 'entry' && r.dayKey === todayKey);
  const bookEntries = filtered.filter((r) => r.entityType === 'entry');
  const taskItems = filtered.filter((r) => r.entityType === 'task');
  const inboxItems = filtered.filter((r) => r.entityType === 'inbox_item');

  if (!unlocked) {
    return (
      <main className="shell">
        <header className="header">
          <h1 className="brand">DAYBOOK WEB</h1>
          <span className="muted">Zero-Knowledge PWA</span>
        </header>

        <section className="card">
          <h2 style={{ marginTop: 0, color: 'var(--accent-lime)' }}>Unlock in Browser Memory</h2>
          <p className="muted">
            Decryption runs strictly inside WebCrypto. Your passphrase and keys never reach the
            server and are never saved to localStorage.
          </p>
          <div style={{ display: 'grid', gap: 10 }}>
            <input
              className="input"
              aria-label="Sync server URL"
              value={serverUrl}
              onChange={(e) => setServerUrl(e.target.value)}
              placeholder="Sync Server URL (https://...)"
            />
            <input
              className="input"
              aria-label="User ID"
              value={userId}
              onChange={(e) => setUserId(e.target.value)}
              placeholder="Account / User ID"
            />
            <input
              className="input"
              type="password"
              aria-label="Passphrase"
              value={passphrase}
              onChange={(e) => setPassphrase(e.target.value)}
              placeholder="Enter passphrase (min 6 chars)"
            />
            <button className="btn-lime" onClick={handleUnlockPassphrase}>
              Unlock with Passphrase
            </button>
          </div>
        </section>

        <section className="card">
          <h2 style={{ marginTop: 0 }}>Link via Phone QR (Ephemeral ECDH P-256)</h2>
          <textarea
            className="input"
            rows={4}
            aria-label="Phone QR pairing JSON"
            value={qrInput}
            onChange={(e) => setQrInput(e.target.value)}
            placeholder='Paste JSON payload from phone QR code {"version":1,...}'
          />
          <div style={{ marginTop: 10 }}>
            <button className="btn-outline" onClick={handleLinkByQr}>
              Complete Ephemeral Pairing
            </button>
          </div>
          {error && <p className="error">{error}</p>}
          {status && <p className="muted">{status}</p>}
        </section>
      </main>
    );
  }

  return (
    <main className="shell">
      <header className="header">
        <div>
          <h1 className="brand">DAYBOOK WEB</h1>
          <span className="muted">
            Auto-lock in {Math.floor(remainingSec / 60)}:{String(remainingSec % 60).padStart(2, '0')}
          </span>
        </div>
        <div className="row">
          <button className="btn-outline" onClick={syncPullAndDecrypt}>
            Sync
          </button>
          <button className="btn-lime" onClick={handleLock}>
            Lock Now
          </button>
        </div>
      </header>

      <section className="card">
        <div className="row">
          <input
            className="input"
            style={{ flex: 1 }}
            aria-label="Search decrypted records"
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            placeholder="Search decrypted entries, tasks, inbox (in memory only)..."
          />
        </div>
        <div className="row" style={{ marginTop: 10 }}>
          <input
            className="input"
            style={{ flex: 1 }}
            aria-label="Quick capture to Inbox"
            value={captureText}
            onChange={(e) => setCaptureText(e.target.value)}
            placeholder="Quick capture to Inbox (encrypted before upload)..."
          />
          <button className="btn-lime" onClick={handleQuickCapture}>
            Capture
          </button>
        </div>
        <label className="muted row" style={{ marginTop: 10 }}>
          <input
            type="checkbox"
            checked={offlineCiphertextCache}
            onChange={(e) => setOfflineCiphertextCache(e.target.checked)}
          />
          Optional offline cache of ciphertext only (OFF by default)
        </label>
        {status && <p className="muted" style={{ marginBottom: 0 }}>{status}</p>}
      </section>

      <nav className="tabs" aria-label="Companion sections">
        {(['day', 'book', 'tasks', 'inbox'] as ActiveTab[]).map((tab) => (
          <button
            key={tab}
            className={`btn-outline ${activeTab === tab ? 'tab-active' : ''}`}
            onClick={() => setActiveTab(tab)}
          >
            {tab === 'day'
              ? `Day Page (${dayEntries.length})`
              : tab === 'book'
              ? `Book (${bookEntries.length})`
              : tab === 'tasks'
              ? `Tasks (${taskItems.length})`
              : `Inbox (${inboxItems.length})`}
          </button>
        ))}
      </nav>

      {activeTab === 'day' && (
        <section className="card">
          <h2 style={{ marginTop: 0, color: 'var(--accent-lime)' }}>Today ({todayKey}) — Read Only</h2>
          {dayEntries.length === 0 && <p className="muted">No decrypted entries for today yet.</p>}
          {dayEntries.map((item) => (
            <article key={item.id} className="card">
              <strong>{item.title}</strong>
              <p className="muted" style={{ marginBottom: 0 }}>{item.body}</p>
            </article>
          ))}
        </section>
      )}

      {activeTab === 'book' && (
        <section className="card">
          <h2 style={{ marginTop: 0, color: 'var(--accent-lime)' }}>Book — Read Only</h2>
          {bookEntries.length === 0 && <p className="muted">No Book entries decrypted.</p>}
          {bookEntries.map((item) => (
            <article key={item.id} className="card">
              <span className="muted">{item.dayKey}</span>
              <div><strong>{item.title}</strong></div>
              <p className="muted" style={{ marginBottom: 0 }}>{item.body}</p>
            </article>
          ))}
        </section>
      )}

      {activeTab === 'tasks' && (
        <section className="card">
          <h2 style={{ marginTop: 0, color: 'var(--accent-lime)' }}>Tasks</h2>
          {taskItems.length === 0 && <p className="muted">No tasks decrypted.</p>}
          {taskItems.map((task) => (
            <label key={task.id} className="card row" style={{ cursor: 'pointer' }}>
              <input
                type="checkbox"
                checked={task.completed === true}
                onChange={() => handleToggleTask(task)}
              />
              <span style={{ textDecoration: task.completed ? 'line-through' : 'none' }}>
                {task.title}
              </span>
            </label>
          ))}
        </section>
      )}

      {activeTab === 'inbox' && (
        <section className="card">
          <h2 style={{ marginTop: 0, color: 'var(--accent-lime)' }}>Inbox Captures</h2>
          {inboxItems.length === 0 && <p className="muted">No captures yet.</p>}
          {inboxItems.map((item) => (
            <article key={item.id} className="card">
              <strong>{item.title}</strong>
              <div className="muted">{item.dayKey}</div>
            </article>
          ))}
        </section>
      )}
    </main>
  );
}
