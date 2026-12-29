import 'package:flutter/material.dart';

import '../../core/design/app_tokens.dart';
import '../../core/design/app_typography.dart';
import '../../domain/models/life_area.dart';
import '../../domain/services/area_service.dart';

/// One-time review sheet for assigning areas to untagged existing items.
/// Supports bulk apply, per-item editing, and undo (never silently mutates data).
class AreaBackfillSheet extends StatefulWidget {
  final AreaService areaService;
  final bool isBangla;
  final ValueChanged<AreaBackfillUndoToken> onApplied;

  const AreaBackfillSheet({
    super.key,
    required this.areaService,
    required this.onApplied,
    this.isBangla = false,
  });

  static Future<void> show(
    BuildContext context, {
    required AreaService areaService,
    required ValueChanged<AreaBackfillUndoToken> onApplied,
    bool isBangla = false,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface1,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
        side: BorderSide(color: AppColors.border),
      ),
      builder: (_) => AreaBackfillSheet(
        areaService: areaService,
        isBangla: isBangla,
        onApplied: onApplied,
      ),
    );
  }

  @override
  State<AreaBackfillSheet> createState() => _AreaBackfillSheetState();
}

class _AreaBackfillSheetState extends State<AreaBackfillSheet> {
  late List<AreaBackfillSuggestion> _items;
  late List<LifeArea> _areas;

  @override
  void initState() {
    super.initState();
    _areas = widget.areaService.areas;
    _items = widget.areaService.buildBackfillSuggestions();
  }

  @override
  Widget build(BuildContext context) {
    final isBn = widget.isBangla;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.92,
      minChildSize: 0.4,
      builder: (ctx, scrollController) {
        return Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
              Text(
                isBn
                    ? '${_items.length}টি অনির্ধারিত আইটেমের জন্য ক্ষেত্র প্রস্তাব করুন'
                    : 'Suggest areas for ${_items.length} untagged items',
                style: AppTypography.sectionHeader,
              ),
              const SizedBox(height: 4),
              Text(
                isBn
                    ? 'আপনার অনুমোদন ছাড়া কোনো আইটেম পরিবর্তন হবে না। প্রয়োগের পর আনডু করতে পারবেন।'
                    : 'Nothing changes silently. Edit per item, apply in bulk, or undo anytime.',
                style: AppTypography.bodySecondary,
              ),
              const SizedBox(height: 14),
              Expanded(
                child: _items.isEmpty
                    ? Center(
                        child: Text(
                          isBn
                              ? 'সব আইটেম ইতোমধ্যে ট্যাগ করা আছে।'
                              : 'All items already have an area.',
                          style: AppTypography.bodySecondary,
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        itemCount: _items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (ctx, idx) {
                          final item = _items[idx];
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.surface2,
                              borderRadius: BorderRadius.circular(AppRadius.card),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.title,
                                        style: const TextStyle(
                                          color: AppColors.textPrimary,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13.5,
                                          height: 1.4,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        '${item.entityType.toUpperCase()} • ${item.category}',
                                        style: AppTypography.caption,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                DropdownButton<String?>(
                                  value: item.selectedAreaId,
                                  dropdownColor: AppColors.surface2,
                                  underline: const SizedBox.shrink(),
                                  hint: Text(
                                    isBn ? 'এড়িয়ে যান' : 'Skip',
                                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                                  ),
                                  items: [
                                    DropdownMenuItem<String?>(
                                      value: null,
                                      child: Text(
                                        isBn ? 'এড়িয়ে যান' : 'Skip',
                                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                                      ),
                                    ),
                                    ..._areas.map(
                                      (a) => DropdownMenuItem<String?>(
                                        value: a.id,
                                        child: Text(
                                          a.label(isBangla: isBn),
                                          style: const TextStyle(color: AppColors.textPrimary, fontSize: 12),
                                        ),
                                      ),
                                    ),
                                  ],
                                  onChanged: (val) {
                                    setState(() {
                                      _items[idx] = item.copyWith(selectedAreaId: val);
                                    });
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.border),
                        foregroundColor: AppColors.textSecondary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.button),
                        ),
                      ),
                      onPressed: () {
                        widget.areaService.markBackfillReviewed();
                        Navigator.pop(context);
                      },
                      child: Text(isBn ? 'এখন নয়' : 'Skip for now'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accentLime,
                        foregroundColor: AppColors.textOnLime,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.button),
                        ),
                      ),
                      onPressed: () {
                        final token = widget.areaService.applyBackfillSuggestions(_items);
                        Navigator.pop(context);
                        widget.onApplied(token);
                      },
                      child: Text(
                        isBn
                            ? 'সব প্রয়োগ করুন (${_items.where((i) => i.selectedAreaId != null).length})'
                            : 'Apply All (${_items.where((i) => i.selectedAreaId != null).length})',
                        style: AppTypography.buttonText,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
