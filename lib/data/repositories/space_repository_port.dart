import '../../domain/models/space_models.dart';

/// Storage-agnostic port for Part 22 Shared Spaces & Social Quests.
abstract class SpaceRepositoryPort {
  bool get sharedSpacesEnabled; // Experimental flag: strictly defaults OFF.
  set sharedSpacesEnabled(bool value);

  List<SharedSpace> getSpaces();
  void saveSpace(SharedSpace space);
  void deleteSpace(String spaceId);
  void replaceAllSpaces(List<SharedSpace> spaces);

  List<SpaceMember> getMembers({String? spaceId});
  void saveMember(SpaceMember member);
  void removeMember(String spaceId, String userId);
  void replaceAllMembers(List<SpaceMember> members);

  List<SpaceItemEnvelope> getItems({String? spaceId});
  void saveItem(SpaceItemEnvelope item);
  void replaceAllItems(List<SpaceItemEnvelope> items);

  List<SocialQuest> getQuests({String? spaceId});
  void saveQuest(SocialQuest quest);
  void replaceAllQuests(List<SocialQuest> quests);

  List<QuestMemberStatus> getQuestMembers({String? questId});
  void saveQuestMember(QuestMemberStatus status);
  void replaceAllQuestMembers(List<QuestMemberStatus> members);
}

class InMemorySpaceRepository implements SpaceRepositoryPort {
  bool _enabled = false;
  final Map<String, SharedSpace> _spaces = {};
  final Map<String, SpaceMember> _members = {};
  final Map<String, SpaceItemEnvelope> _items = {};
  final Map<String, SocialQuest> _quests = {};
  final Map<String, QuestMemberStatus> _questMembers = {};

  @override
  bool get sharedSpacesEnabled => _enabled;

  @override
  set sharedSpacesEnabled(bool value) {
    _enabled = value;
  }

  @override
  List<SharedSpace> getSpaces() => _spaces.values.toList();

  @override
  void saveSpace(SharedSpace space) => _spaces[space.id] = space;

  @override
  void deleteSpace(String spaceId) {
    _spaces.remove(spaceId);
    _members.removeWhere((_, m) => m.spaceId == spaceId);
    _items.removeWhere((_, i) => i.spaceId == spaceId);
    final removedQuests =
        _quests.values.where((q) => q.spaceId == spaceId).map((q) => q.id).toSet();
    _quests.removeWhere((_, q) => q.spaceId == spaceId);
    _questMembers.removeWhere((_, qm) => removedQuests.contains(qm.questId));
  }

  @override
  void replaceAllSpaces(List<SharedSpace> spaces) => _spaces
    ..clear()
    ..addEntries(spaces.map((s) => MapEntry(s.id, s)));

  @override
  List<SpaceMember> getMembers({String? spaceId}) => spaceId == null
      ? _members.values.toList()
      : _members.values.where((m) => m.spaceId == spaceId).toList();

  @override
  void saveMember(SpaceMember member) => _members[member.id] = member;

  @override
  void removeMember(String spaceId, String userId) =>
      _members.removeWhere((_, m) => m.spaceId == spaceId && m.userId == userId);

  @override
  void replaceAllMembers(List<SpaceMember> members) => _members
    ..clear()
    ..addEntries(members.map((m) => MapEntry(m.id, m)));

  @override
  List<SpaceItemEnvelope> getItems({String? spaceId}) => spaceId == null
      ? _items.values.toList()
      : _items.values.where((i) => i.spaceId == spaceId).toList();

  @override
  void saveItem(SpaceItemEnvelope item) => _items[item.id] = item;

  @override
  void replaceAllItems(List<SpaceItemEnvelope> items) => _items
    ..clear()
    ..addEntries(items.map((i) => MapEntry(i.id, i)));

  @override
  List<SocialQuest> getQuests({String? spaceId}) => spaceId == null
      ? _quests.values.toList()
      : _quests.values.where((q) => q.spaceId == spaceId).toList();

  @override
  void saveQuest(SocialQuest quest) => _quests[quest.id] = quest;

  @override
  void replaceAllQuests(List<SocialQuest> quests) => _quests
    ..clear()
    ..addEntries(quests.map((q) => MapEntry(q.id, q)));

  @override
  List<QuestMemberStatus> getQuestMembers({String? questId}) => questId == null
      ? _questMembers.values.toList()
      : _questMembers.values.where((q) => q.questId == questId).toList();

  @override
  void saveQuestMember(QuestMemberStatus status) => _questMembers[status.id] = status;

  @override
  void replaceAllQuestMembers(List<QuestMemberStatus> members) => _questMembers
    ..clear()
    ..addEntries(members.map((m) => MapEntry(m.id, m)));
}
