import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import test from 'node:test';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { SpacesService } = require('../dist/modules/spaces/spaces.service.js');

// Audited OpenSSL primitives via Node 24 `node:crypto`:
// X25519 key agreement + HKDF-SHA256 + AES-256-GCM (ZERO custom primitives).

function generateIdentity() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('x25519');
  const pubDer = publicKey.export({ type: 'spki', format: 'der' });
  return { publicKey, privateKey, publicKeyBase64: pubDer.toString('base64') };
}

function safetyNumber(pubA, pubB) {
  const sorted = [pubA, pubB].sort().join('|');
  const digest = crypto.createHash('sha256').update(sorted).digest();
  let digits = '';
  for (let i = 0; i < 30; i++) {
    digits += String(digest[i] % 100).padStart(2, '0');
  }
  return digits.match(/.{1,5}/g).join(' ');
}

function sealSpaceKey(spaceKey, recipientPubBase64, recipientUserId, keyEpoch) {
  const eph = crypto.generateKeyPairSync('x25519');
  const recipPub = crypto.createPublicKey({
    key: Buffer.from(recipientPubBase64, 'base64'),
    format: 'der',
    type: 'spki',
  });
  const shared = crypto.diffieHellman({ privateKey: eph.privateKey, publicKey: recipPub });
  const wrapKey = Buffer.from(
    crypto.hkdfSync('sha256', shared, Buffer.from(`epoch:${keyEpoch}`), Buffer.from('daybook-space-key'), 32)
  );
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', wrapKey, iv);
  const ct = Buffer.concat([cipher.update(spaceKey), cipher.final()]);
  const tag = cipher.getAuthTag();
  return {
    recipientUserId,
    keyEpoch,
    ephemeralPublicKeyBase64: eph.publicKey.export({ type: 'spki', format: 'der' }).toString('base64'),
    ivBase64: iv.toString('base64'),
    ciphertextBase64: ct.toString('base64'),
    macTagBase64: tag.toString('base64'),
  };
}

function unsealSpaceKey(envelope, myPrivateKey) {
  const ephPub = crypto.createPublicKey({
    key: Buffer.from(envelope.ephemeralPublicKeyBase64, 'base64'),
    format: 'der',
    type: 'spki',
  });
  const shared = crypto.diffieHellman({ privateKey: myPrivateKey, publicKey: ephPub });
  const wrapKey = Buffer.from(
    crypto.hkdfSync('sha256', shared, Buffer.from(`epoch:${envelope.keyEpoch}`), Buffer.from('daybook-space-key'), 32)
  );
  const decipher = crypto.createDecipheriv('aes-256-gcm', wrapKey, Buffer.from(envelope.ivBase64, 'base64'));
  decipher.setAuthTag(Buffer.from(envelope.macTagBase64, 'base64'));
  return Buffer.concat([
    decipher.update(Buffer.from(envelope.ciphertextBase64, 'base64')),
    decipher.final(),
  ]);
}

function encryptItem(spaceKey, spaceId, itemId, kind, keyEpoch, payloadObj, clientTimestamp, isTombstone = false) {
  const iv = crypto.randomBytes(12);
  const aad = Buffer.from(`${spaceId}|${itemId}|${keyEpoch}`);
  const cipher = crypto.createCipheriv('aes-256-gcm', spaceKey, iv);
  cipher.setAAD(aad);
  const ct = Buffer.concat([cipher.update(JSON.stringify(payloadObj), 'utf8'), cipher.final()]);
  return {
    id: itemId,
    spaceId,
    kind,
    keyEpoch,
    clientTimestamp,
    ivBase64: iv.toString('base64'),
    ciphertextBase64: ct.toString('base64'),
    macTagBase64: cipher.getAuthTag().toString('base64'),
    isTombstone,
    updatedBy: '',
  };
}

function decryptItem(spaceKey, item) {
  const aad = Buffer.from(`${item.spaceId}|${item.id}|${item.keyEpoch}`);
  const decipher = crypto.createDecipheriv('aes-256-gcm', spaceKey, Buffer.from(item.ivBase64, 'base64'));
  decipher.setAAD(aad);
  decipher.setAuthTag(Buffer.from(item.macTagBase64, 'base64'));
  const pt = Buffer.concat([
    decipher.update(Buffer.from(item.ciphertextBase64, 'base64')),
    decipher.final(),
  ]);
  return JSON.parse(pt.toString('utf8'));
}

test('Multi-user E2EE Shared Space: add, RBAC, LWW tombstone, remove & rotate key, quests privacy, delete', () => {
  const svc = new SpacesService();
  const alice = generateIdentity(); // owner
  const bob = generateIdentity();   // editor
  const carol = generateIdentity(); // viewer

  const keyEpoch1 = crypto.randomBytes(32);
  const created = svc.createSpace({
    spaceId: 'space_fam_1',
    ownerUserId: 'alice',
    ownerPublicKeyBase64: alice.publicKeyBase64,
    safetyNumber: safetyNumber(alice.publicKeyBase64, alice.publicKeyBase64),
    initialSealedKey: sealSpaceKey(keyEpoch1, alice.publicKeyBase64, 'alice', 1),
    maxMembers: 8,
  });
  assert.equal(created.keyEpoch, 1);

  // Add Bob (editor) and Carol (viewer) + verify deterministic safety number
  assert.equal(
    safetyNumber(alice.publicKeyBase64, bob.publicKeyBase64),
    safetyNumber(bob.publicKeyBase64, alice.publicKeyBase64)
  );
  svc.addMember({
    spaceId: 'space_fam_1',
    actorUserId: 'alice',
    inviteCode: created.inviteCode,
    newUserId: 'bob',
    role: 'editor',
    publicKeyBase64: bob.publicKeyBase64,
    safetyNumber: safetyNumber(alice.publicKeyBase64, bob.publicKeyBase64),
    sealedKey: sealSpaceKey(keyEpoch1, bob.publicKeyBase64, 'bob', 1),
  });
  svc.addMember({
    spaceId: 'space_fam_1',
    actorUserId: 'alice',
    inviteCode: created.inviteCode,
    newUserId: 'carol',
    role: 'viewer',
    publicKeyBase64: carol.publicKeyBase64,
    safetyNumber: safetyNumber(alice.publicKeyBase64, carol.publicKeyBase64),
    sealedKey: sealSpaceKey(keyEpoch1, carol.publicKeyBase64, 'carol', 1),
  });

  // Bob pushes an encrypted grocery item
  const bobKey1 = unsealSpaceKey(svc.pullSpace('space_fam_1', 'bob').sealedKeyForActor, bob.privateKey);
  const milkV1 = encryptItem(bobKey1, 'space_fam_1', 'item_milk', 'list_item', 1, { text: 'Buy 2L Fresh Milk' }, 100);
  assert.equal(svc.pushItem({ spaceId: 'space_fam_1', actorUserId: 'bob', item: milkV1 }).accepted, true);

  // Verify ZERO plaintext stored on server
  const serverSnapshot = JSON.stringify(svc.pullSpace('space_fam_1', 'alice'));
  assert.equal(serverSnapshot.includes('Fresh Milk'), false);

  // Carol (viewer) MUST be blocked from editing
  const carolAttempt = encryptItem(bobKey1, 'space_fam_1', 'item_milk', 'list_item', 1, { text: 'Hacked' }, 200);
  assert.throws(() => svc.pushItem({ spaceId: 'space_fam_1', actorUserId: 'carol', item: carolAttempt }));

  // Older LWW write rejected; newer tombstone accepted
  const stale = encryptItem(bobKey1, 'space_fam_1', 'item_milk', 'list_item', 1, { text: 'Stale' }, 50);
  assert.equal(svc.pushItem({ spaceId: 'space_fam_1', actorUserId: 'bob', item: stale }).accepted, false);
  const tomb = encryptItem(bobKey1, 'space_fam_1', 'item_milk', 'list_item', 1, { deleted: true }, 150, true);
  assert.equal(svc.pushItem({ spaceId: 'space_fam_1', actorUserId: 'bob', item: tomb }).accepted, true);

  // Remove Bob & rotate key epoch 1 -> 2
  const keyEpoch2 = crypto.randomBytes(32);
  const eggV2 = encryptItem(keyEpoch2, 'space_fam_1', 'item_eggs', 'list_item', 2, { text: 'Organic Eggs (post-rotation)' }, 300);
  const rotated = svc.removeMemberAndRotateKey({
    spaceId: 'space_fam_1',
    actorUserId: 'alice',
    targetUserId: 'bob',
    newKeyEpoch: 2,
    rotatedSealedKeys: [
      sealSpaceKey(keyEpoch2, alice.publicKeyBase64, 'alice', 2),
      sealSpaceKey(keyEpoch2, carol.publicKeyBase64, 'carol', 2),
    ],
    reencryptedItems: [eggV2],
  });
  assert.equal(rotated.keyEpoch, 2);
  assert.equal(rotated.remainingMembers, 2);

  // Removed Bob cannot pull space AND cannot decrypt epoch-2 ciphertext using epoch-1 key
  assert.throws(() => svc.pullSpace('space_fam_1', 'bob'));
  assert.throws(() => decryptItem(bobKey1, eggV2));

  // Remaining Carol decrypts epoch-2 item cleanly
  const carolPull = svc.pullSpace('space_fam_1', 'carol');
  const carolKey2 = unsealSpaceKey(carolPull.sealedKeyForActor, carol.privateKey);
  const eggStored = carolPull.items.find((i) => i.id === 'item_eggs');
  assert.deepEqual(decryptItem(carolKey2, eggStored), { text: 'Organic Eggs (post-rotation)' });

  // Social Quests share streak/completion only — zero entries
  svc.upsertQuestStatus({
    questId: 'q_wake_7',
    spaceId: 'space_fam_1',
    kind: 'wake_7d',
    actorUserId: 'alice',
    streakCount: 5,
    completedToday: true,
  });
  const q = svc.getQuestSummary('q_wake_7', 'carol');
  assert.equal(q.members[0].streakCount, 5);
  assert.equal(Object.keys(q.members[0]).includes('entries'), false);

  // Only owner can delete space
  assert.throws(() => svc.deleteSpace('space_fam_1', 'carol'));
  assert.equal(svc.deleteSpace('space_fam_1', 'alice').deleted, true);
  assert.throws(() => svc.pullSpace('space_fam_1', 'alice'));
});

test('Space enforces 8-member maximum cap', () => {
  const svc = new SpacesService();
  const owner = generateIdentity();
  const k = crypto.randomBytes(32);
  const { inviteCode } = svc.createSpace({
    spaceId: 'space_cap',
    ownerUserId: 'u0',
    ownerPublicKeyBase64: owner.publicKeyBase64,
    safetyNumber: '00000',
    initialSealedKey: sealSpaceKey(k, owner.publicKeyBase64, 'u0', 1),
    maxMembers: 8,
  });
  for (let i = 1; i <= 7; i++) {
    const u = generateIdentity();
    svc.addMember({
      spaceId: 'space_cap',
      actorUserId: 'u0',
      inviteCode,
      newUserId: `u${i}`,
      role: 'editor',
      publicKeyBase64: u.publicKeyBase64,
      safetyNumber: '11111',
      sealedKey: sealSpaceKey(k, u.publicKeyBase64, `u${i}`, 1),
    });
  }
  const ninth = generateIdentity();
  assert.throws(() =>
    svc.addMember({
      spaceId: 'space_cap',
      actorUserId: 'u0',
      inviteCode,
      newUserId: 'u8',
      role: 'viewer',
      publicKeyBase64: ninth.publicKeyBase64,
      safetyNumber: '22222',
      sealedKey: sealSpaceKey(k, ninth.publicKeyBase64, 'u8', 1),
    })
  );
});
