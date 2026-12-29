import 'package:flutter/material.dart';

import '../../core/design/app_tokens.dart';
import '../../data/repositories/space_repository_port.dart';

/// Part 22 Shared Spaces & Social Quests screen.
/// Flagged **EXPERIMENTAL** until native libsodium binding & independent crypto audit complete.
class SharedSpacesScreen extends StatefulWidget {
  final SpaceRepositoryPort repository;
  final VoidCallback onChanged;
  final bool isBangla;

  const SharedSpacesScreen({
    super.key,
    required this.repository,
    required this.onChanged,
    this.isBangla = false,
  });

  @override
  State<SharedSpacesScreen> createState() => _SharedSpacesScreenState();
}

class _SharedSpacesScreenState extends State<SharedSpacesScreen> {
  @override
  Widget build(BuildContext context) {
    final bn = widget.isBangla;
    final repo = widget.repository;
    final spaces = repo.getSpaces();
    final quests = repo.getQuests();

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.textPrimary,
        title: Row(
          children: [
            Flexible(
              child: Text(
                bn ? 'শেয়ার্ড স্পেস ও কোয়েস্ট' : 'Shared Spaces & Quests',
                style: const TextStyle(color: AppColors.accentLime, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.surface2,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.accentLime),
              ),
              child: const Text(
                'EXPERIMENTAL',
                style: TextStyle(color: AppColors.accentLime, fontSize: 9, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface1,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: AppColors.accentLime),
            ),
            child: Text(
              bn
                  ? 'পরীক্ষামূলক (E2EE): ২–৮ সদস্যের জন্য। সার্ভার শুধু এনক্রিপ্টেড সাইফারটেক্সট রাখে। কাউকে বাদ দিলে কী (key) পরিবর্তন হয়, তবে বাদ পড়া সদস্যের কাছে আগের ডিক্রিপ্ট করা কপি থেকে যায়। স্বাধীন নিরাপত্তা রিভিউ শেষ না হওয়া পর্যন্ত এটি বন্ধ রাখুন।'
                  : 'EXPERIMENTAL E2EE (2–8 members): Server stores ciphertext & membership metadata only. Removing a member rotates the 256-bit key epoch (future secrecy); removed members retain data they already decrypted. Native libsodium Flutter FFI & external crypto audit remain pending (ADR-0028).',
              style: const TextStyle(color: AppColors.textPrimary, fontSize: 12, height: 1.45),
            ),
          ),
          const SizedBox(height: 12),
          Material(
            color: AppColors.surface1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.card),
              side: const BorderSide(color: AppColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: SwitchListTile(
              key: const ValueKey('spaces_experimental_toggle'),
              activeThumbColor: AppColors.accentLime,
              title: Text(bn ? 'শেয়ার্ড স্পেস চালু করুন (পরীক্ষামূলক)' : 'Enable Shared Spaces (Experimental)'),
              subtitle: Text(
                bn ? 'ডিফল্টভাবে বন্ধ থাকে' : 'Defaults OFF until external security review',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
              ),
              value: repo.sharedSpacesEnabled,
              onChanged: (v) {
                setState(() => repo.sharedSpacesEnabled = v);
                widget.onChanged();
              },
            ),
          ),
          if (repo.sharedSpacesEnabled) ...[
            const SizedBox(height: 18),
            Text(
              bn ? 'স্পেসসমূহ (${spaces.length})' : 'Spaces (${spaces.length})',
              style: const TextStyle(color: AppColors.accentLime, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (spaces.isEmpty)
              Text(
                bn ? 'কোনো শেয়ার্ড স্পেস নেই।' : 'No shared spaces linked yet.',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
            for (final s in spaces)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surface1,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${s.label} • Epoch ${s.keyEpoch}',
                      style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'Invite: ${s.inviteCode} • Max ${s.maxMembers} members',
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 18),
            Text(
              bn ? 'সোশ্যাল কোয়েস্ট (শুধু স্ট্রিক শেয়ার হয়)' : 'Social Quests (streak/completion only — never entries)',
              style: const TextStyle(color: AppColors.accentLime, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (quests.isEmpty)
              Text(
                bn ? '৭ দিনের ঘুম ভাঙা, খরচবিহীন সপ্তাহ, ফোকাস রুম।' : '7-day wake-up, no-spend week, and shared focus room.',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
            for (final q in quests)
              ListTile(
                dense: true,
                title: Text(q.kind.label(isBangla: bn), style: const TextStyle(color: AppColors.textPrimary)),
                subtitle: Text(
                  '${repo.getQuestMembers(questId: q.id).length} member(s)',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
