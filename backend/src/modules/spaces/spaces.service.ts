import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';

export type SpaceRole = 'owner' | 'editor' | 'viewer';
export type SpaceItemKind = 'list_item' | 'reminder' | 'countdown';
export type QuestKind = 'wake_7d' | 'no_spend_week' | 'focus_room';

export interface SealedSpaceKeyEnvelope {
  recipientUserId: string;
  keyEpoch: number;
  ephemeralPublicKeyBase64: string;
  ivBase64: string;
  ciphertextBase64: string;
  macTagBase64: string;
}

export interface SpaceMemberMeta {
  userId: string;
  role: SpaceRole;
  publicKeyBase64: string;
  safetyNumber: string;
  joinedAt: number;
}

export interface SpaceCiphertextItem {
  id: string;
  spaceId: string;
  kind: SpaceItemKind;
  keyEpoch: number;
  clientTimestamp: number;
  ivBase64: string;
  ciphertextBase64: string;
  macTagBase64: string;
  isTombstone: boolean;
  updatedBy: string;
}

export interface SpaceRecord {
  id: string;
  maxMembers: number; // Strictly 2..8
  keyEpoch: number;
  inviteCode?: string;
  inviteExpiresAt?: number;
  members: Map<string, SpaceMemberMeta>;
  sealedKeys: SealedSpaceKeyEnvelope[];
  items: Map<string, SpaceCiphertextItem>;
  createdAt: number;
}

export interface QuestMemberProgress {
  userId: string;
  streakCount: number;
  completedToday: boolean;
  updatedAt: number;
}

export interface QuestRecord {
  id: string;
  spaceId: string;
  kind: QuestKind;
  timerEndsAt?: number; // For shared focus_room timer only
  members: Map<string, QuestMemberProgress>;
  createdAt: number;
}

/**
 * Ciphertext-only Shared Spaces & privacy-minimized Social Quests store.
 *
 * Security invariants:
 * - Server NEVER sees plaintext items, space names, or journal entries.
 * - Enforces 2..8 member limit, RBAC (`owner`/`editor`/`viewer`), key epoch rotation
 *   on member removal, and per-item LWW conflict resolution with tombstones.
 * - Social quests store ONLY streakCount, completedToday, and shared timerEndsAt.
 */
@Injectable()
export class SpacesService {
  private readonly spaces = new Map<string, SpaceRecord>();
  private readonly quests = new Map<string, QuestRecord>();
  private seq = 0;

  public createSpace(params: {
    spaceId: string;
    ownerUserId: string;
    ownerPublicKeyBase64: string;
    safetyNumber: string;
    initialSealedKey: SealedSpaceKeyEnvelope;
    maxMembers?: number;
    inviteCode?: string;
    inviteExpiresAt?: number;
  }): { id: string; keyEpoch: number; inviteCode: string } {
    const maxMembers = params.maxMembers ?? 8;
    if (maxMembers < 2 || maxMembers > 8) {
      throw new BadRequestException('Spaces must allow between 2 and 8 members.');
    }
    if (this.spaces.has(params.spaceId)) {
      throw new BadRequestException('Space already exists.');
    }
    const now = Date.now();
    const inviteCode = params.inviteCode ?? `DB-${String(++this.seq).padStart(4, '0')}`;
    const members = new Map<string, SpaceMemberMeta>();
    members.set(params.ownerUserId, {
      userId: params.ownerUserId,
      role: 'owner',
      publicKeyBase64: params.ownerPublicKeyBase64,
      safetyNumber: params.safetyNumber,
      joinedAt: now,
    });
    this.spaces.set(params.spaceId, {
      id: params.spaceId,
      maxMembers,
      keyEpoch: 1,
      inviteCode,
      inviteExpiresAt: params.inviteExpiresAt ?? now + 10 * 60 * 1000,
      members,
      sealedKeys: [params.initialSealedKey],
      items: new Map(),
      createdAt: now,
    });
    return { id: params.spaceId, keyEpoch: 1, inviteCode };
  }

  public addMember(params: {
    spaceId: string;
    actorUserId: string;
    inviteCode: string;
    newUserId: string;
    role: SpaceRole;
    publicKeyBase64: string;
    safetyNumber: string;
    sealedKey: SealedSpaceKeyEnvelope;
  }): { memberCount: number; keyEpoch: number } {
    const space = this.requireSpace(params.spaceId);
    this.requireRole(space, params.actorUserId, ['owner']);
    if (!space.inviteCode || space.inviteCode !== params.inviteCode) {
      throw new ForbiddenException('Invalid invite code.');
    }
    if (space.inviteExpiresAt && Date.now() > space.inviteExpiresAt) {
      throw new ForbiddenException('Invite code expired.');
    }
    if (!space.members.has(params.newUserId) && space.members.size >= space.maxMembers) {
      throw new BadRequestException(`Space reached maximum capacity (${space.maxMembers}).`);
    }
    space.members.set(params.newUserId, {
      userId: params.newUserId,
      role: params.role === 'owner' ? 'editor' : params.role,
      publicKeyBase64: params.publicKeyBase64,
      safetyNumber: params.safetyNumber,
      joinedAt: Date.now(),
    });
    space.sealedKeys = space.sealedKeys.filter(
      (k) => !(k.recipientUserId === params.newUserId && k.keyEpoch === params.sealedKey.keyEpoch)
    );
    space.sealedKeys.push(params.sealedKey);
    return { memberCount: space.members.size, keyEpoch: space.keyEpoch };
  }

  public pushItem(params: {
    spaceId: string;
    actorUserId: string;
    item: SpaceCiphertextItem;
  }): { accepted: boolean; reason?: string } {
    const space = this.requireSpace(params.spaceId);
    this.requireRole(space, params.actorUserId, ['owner', 'editor']);

    const { item } = params;
    if (!item.id || !item.ivBase64 || !item.ciphertextBase64 || !item.macTagBase64) {
      throw new BadRequestException('Ciphertext envelope fields are required.');
    }
    if (item.keyEpoch < space.keyEpoch) {
      return { accepted: false, reason: 'stale_key_epoch' };
    }
    const existing = space.items.get(item.id);
    if (existing) {
      const incomingWins =
        item.keyEpoch > existing.keyEpoch ||
        (item.keyEpoch === existing.keyEpoch && item.clientTimestamp > existing.clientTimestamp) ||
        (item.keyEpoch === existing.keyEpoch &&
          item.clientTimestamp === existing.clientTimestamp &&
          item.isTombstone &&
          !existing.isTombstone);
      if (!incomingWins) {
        return { accepted: false, reason: 'lww_older' };
      }
    }
    space.items.set(item.id, { ...item, spaceId: space.id, updatedBy: params.actorUserId });
    return { accepted: true };
  }

  public pullSpace(spaceId: string, actorUserId: string): {
    keyEpoch: number;
    members: SpaceMemberMeta[];
    sealedKeyForActor: SealedSpaceKeyEnvelope | null;
    items: SpaceCiphertextItem[];
  } {
    const space = this.requireSpace(spaceId);
    this.requireRole(space, actorUserId, ['owner', 'editor', 'viewer']);
    const actorKeys = space.sealedKeys
      .filter((k) => k.recipientUserId === actorUserId)
      .sort((a, b) => b.keyEpoch - a.keyEpoch);
    return {
      keyEpoch: space.keyEpoch,
      members: Array.from(space.members.values()),
      sealedKeyForActor: actorKeys[0] ?? null,
      items: Array.from(space.items.values()),
    };
  }

  /** Removes a member (or self-leave) and applies rotated epoch keys for remaining members only. */
  public removeMemberAndRotateKey(params: {
    spaceId: string;
    actorUserId: string;
    targetUserId: string;
    newKeyEpoch: number;
    rotatedSealedKeys: SealedSpaceKeyEnvelope[];
    reencryptedItems: SpaceCiphertextItem[];
  }): { keyEpoch: number; remainingMembers: number } {
    const space = this.requireSpace(params.spaceId);
    const isSelfLeave = params.actorUserId === params.targetUserId;
    if (!isSelfLeave) {
      this.requireRole(space, params.actorUserId, ['owner']);
    }
    if (!space.members.has(params.targetUserId)) {
      throw new NotFoundException('Member not found.');
    }
    if (params.newKeyEpoch !== space.keyEpoch + 1) {
      throw new BadRequestException('newKeyEpoch must increment current keyEpoch by exactly 1.');
    }
    space.members.delete(params.targetUserId);
    space.keyEpoch = params.newKeyEpoch;
    // Purge ALL sealed keys belonging to removed member and append rotated keys ONLY for active members.
    space.sealedKeys = [
      ...space.sealedKeys.filter((k) => k.recipientUserId !== params.targetUserId),
      ...params.rotatedSealedKeys.filter((k) => space.members.has(k.recipientUserId)),
    ];
    for (const item of params.reencryptedItems) {
      if (item.keyEpoch === space.keyEpoch) {
        space.items.set(item.id, { ...item, spaceId: space.id });
      }
    }
    return { keyEpoch: space.keyEpoch, remainingMembers: space.members.size };
  }

  public deleteSpace(spaceId: string, actorUserId: string): { deleted: boolean } {
    const space = this.requireSpace(spaceId);
    this.requireRole(space, actorUserId, ['owner']);
    for (const [qId, q] of this.quests.entries()) {
      if (q.spaceId === spaceId) this.quests.delete(qId);
    }
    this.spaces.delete(spaceId);
    return { deleted: true };
  }

  // --- Social Quests (streak / completion status ONLY — never entries) ---

  public upsertQuestStatus(params: {
    questId: string;
    spaceId: string;
    kind: QuestKind;
    actorUserId: string;
    streakCount: number;
    completedToday: boolean;
    timerEndsAt?: number;
  }): QuestMemberProgress {
    const space = this.requireSpace(params.spaceId);
    this.requireRole(space, params.actorUserId, ['owner', 'editor', 'viewer']);
    let quest = this.quests.get(params.questId);
    if (!quest) {
      quest = {
        id: params.questId,
        spaceId: params.spaceId,
        kind: params.kind,
        timerEndsAt: params.timerEndsAt,
        members: new Map(),
        createdAt: Date.now(),
      };
      this.quests.set(params.questId, quest);
    } else if (params.timerEndsAt !== undefined) {
      quest.timerEndsAt = params.timerEndsAt;
    }
    const progress: QuestMemberProgress = {
      userId: params.actorUserId,
      streakCount: Math.max(0, Math.floor(params.streakCount)),
      completedToday: Boolean(params.completedToday),
      updatedAt: Date.now(),
    };
    quest.members.set(params.actorUserId, progress);
    return progress;
  }

  public getQuestSummary(questId: string, actorUserId: string): {
    id: string;
    kind: QuestKind;
    timerEndsAt?: number;
    members: QuestMemberProgress[];
  } {
    const quest = this.quests.get(questId);
    if (!quest) throw new NotFoundException('Quest not found.');
    const space = this.requireSpace(quest.spaceId);
    this.requireRole(space, actorUserId, ['owner', 'editor', 'viewer']);
    return {
      id: quest.id,
      kind: quest.kind,
      timerEndsAt: quest.timerEndsAt,
      members: Array.from(quest.members.values()),
    };
  }

  private requireSpace(spaceId: string): SpaceRecord {
    const s = this.spaces.get(spaceId);
    if (!s) throw new NotFoundException('Space not found.');
    return s;
  }

  private requireRole(space: SpaceRecord, userId: string, allowed: SpaceRole[]): SpaceMemberMeta {
    const member = space.members.get(userId);
    if (!member) throw new ForbiddenException('Not a member of this space.');
    if (!allowed.includes(member.role)) {
      throw new ForbiddenException(`Role "${member.role}" is not permitted for this action.`);
    }
    return member;
  }
}
