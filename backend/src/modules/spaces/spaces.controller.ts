import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Post,
  Query,
} from '@nestjs/common';
import {
  QuestKind,
  SealedSpaceKeyEnvelope,
  SpaceCiphertextItem,
  SpaceRole,
  SpacesService,
} from './spaces.service';

@Controller('spaces')
export class SpacesController {
  constructor(private readonly spacesService: SpacesService) {}

  @Post()
  @HttpCode(HttpStatus.CREATED)
  create(
    @Body()
    body: {
      spaceId: string;
      ownerUserId: string;
      ownerPublicKeyBase64: string;
      safetyNumber: string;
      initialSealedKey: SealedSpaceKeyEnvelope;
      maxMembers?: number;
    },
  ) {
    return this.spacesService.createSpace(body);
  }

  @Post(':spaceId/members')
  @HttpCode(HttpStatus.OK)
  addMember(
    @Param('spaceId') spaceId: string,
    @Body()
    body: {
      actorUserId: string;
      inviteCode: string;
      newUserId: string;
      role: SpaceRole;
      publicKeyBase64: string;
      safetyNumber: string;
      sealedKey: SealedSpaceKeyEnvelope;
    },
  ) {
    return this.spacesService.addMember({ spaceId, ...body });
  }

  @Post(':spaceId/items')
  @HttpCode(HttpStatus.OK)
  pushItem(
    @Param('spaceId') spaceId: string,
    @Body() body: { actorUserId: string; item: SpaceCiphertextItem },
  ) {
    return this.spacesService.pushItem({ spaceId, ...body });
  }

  @Get(':spaceId')
  pull(@Param('spaceId') spaceId: string, @Query('userId') userId: string) {
    return this.spacesService.pullSpace(spaceId, userId);
  }

  @Post(':spaceId/rotate-remove')
  @HttpCode(HttpStatus.OK)
  removeAndRotate(
    @Param('spaceId') spaceId: string,
    @Body()
    body: {
      actorUserId: string;
      targetUserId: string;
      newKeyEpoch: number;
      rotatedSealedKeys: SealedSpaceKeyEnvelope[];
      reencryptedItems: SpaceCiphertextItem[];
    },
  ) {
    return this.spacesService.removeMemberAndRotateKey({ spaceId, ...body });
  }

  @Delete(':spaceId')
  remove(@Param('spaceId') spaceId: string, @Query('actorUserId') actorUserId: string) {
    return this.spacesService.deleteSpace(spaceId, actorUserId);
  }

  @Post(':spaceId/quests/:questId/status')
  @HttpCode(HttpStatus.OK)
  updateQuest(
    @Param('spaceId') spaceId: string,
    @Param('questId') questId: string,
    @Body()
    body: {
      kind: QuestKind;
      actorUserId: string;
      streakCount: number;
      completedToday: boolean;
      timerEndsAt?: number;
    },
  ) {
    return this.spacesService.upsertQuestStatus({ spaceId, questId, ...body });
  }

  @Get(':spaceId/quests/:questId')
  getQuest(@Param('questId') questId: string, @Query('userId') userId: string) {
    return this.spacesService.getQuestSummary(questId, userId);
  }
}
