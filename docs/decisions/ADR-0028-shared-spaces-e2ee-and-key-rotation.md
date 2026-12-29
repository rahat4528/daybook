# ADR-0028: Shared Spaces E2EE, Key Rotation, and Social Quests

- **Status**: Accepted (Part 22 — **Experimental**, flagged OFF by default until external audit)
- **Date**: 2026-12-30

## Context
Part 22 introduces **Shared Spaces** (shared lists, reminders, and countdowns for **2 to 8 members**) and **Social Quests** (7-day wake-up challenge, no-spend week, focus room shared timer). The server must see ciphertext and membership metadata only, enforce roles (`owner`, `editor`, `viewer`), resolve conflicts via per-item Last-Write-Wins (LWW) with tombstones, and use audited standard cryptographic primitives — never custom ciphers.

## Cryptographic Design

1. **Per-space random 256-bit key (`space_key_e`)**
   - Each space starts at `key_epoch = 1` with a fresh 256-bit CSPRNG key (`space_key_1`).
   - All space items (list entries, reminders, countdowns) are encrypted client-side with **AES-256-GCM** (random 96-bit IV + 128-bit authentication tag) with AAD binding `spaceId || itemId || key_epoch` so ciphertexts cannot be transplanted across spaces or epochs.

2. **Member key sealing (zero custom primitives)**
   - Every member device holds an **X25519** identity key pair (Node 24 audited OpenSSL `node:crypto` on the test/protocol reference; Dart adapter behind `SpaceCryptoPort` to bind `sodium_libs` / `cryptography` in native builds).
   - To invite or re-key a member, the `owner` generates an ephemeral X25519 key pair, runs **ECDH(owner_eph_priv, member_pub) → HKDF-SHA256 → AES-256-GCM** to seal `space_key_e` specifically to that member.
   - Invitations pair a **short human-readable join code** (6–8 chars, time-limited, single-use) with an out-of-band **60-digit safety number** (`SHA-256(sort(pubA, pubB))` formatted into 12×5 digits) to detect server MITM key substitution.

3. **Key rotation on member removal (Honest Forward-Access Limitation)**
   - Whenever an `owner` removes a member (or a member leaves), the `owner` generates a brand-new `space_key_{e+1}`, increments `key_epoch`, re-seals `space_key_{e+1}` to every remaining member's public key, and re-encrypts active items under `e+1`.
   - **Honest disclosure**: A removed member **retains any historical plaintext they already decrypted before removal** (cryptographically impossible to erase memory or screenshots from a former device). Rotation strictly guarantees **post-compromise / future secrecy**: removed members cannot decrypt any new or edited items created under `key_epoch >= e+1`.

4. **Roles & Conflict Resolution**
   - `owner`: invite/remove members, rotate keys, edit/delete items, delete space.
   - `editor`: create/edit/delete (tombstone) items; cannot invite/remove/delete space.
   - `viewer`: read-only access; server rejects item pushes from `viewer` with `403`.
   - Conflict resolution: per-item LWW comparing `(epoch, clientTimestamp, itemId)` with `isTombstone: true` for deletes so deleted items do not resurrect on stale peers.

5. **Social Quests privacy minimization**
   - Quests (`wake_7d`, `no_spend_week`, `focus_room`) store **ONLY** `memberId`, `streakCount`, `completedToday`, `timerEndsAt`, and `updatedAt`. **Journal entries, expenses, notes, and private routines are NEVER shared.**

6. **Experimental Gate**
   - Flagged `EXPERIMENTAL` in the UI and gated behind `sharedSpacesEnabled = false` until an independent third-party cryptographic review completes.
