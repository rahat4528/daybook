import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/design/app_tokens.dart';
import '../../domain/models/place_models.dart';
import '../../domain/services/place_service.dart';

/// Part 20 UI: Saved Places (max 100 geofences prioritized by usage),
/// Commute Learning & "Leave now" calculator (with rain adjustment),
/// Optional on-device Day Map (deletable per day), and Prominent Disclosure flow.
class PlacesScreen extends StatefulWidget {
  final PlaceService service;
  final bool isBangla;
  final bool isRainingDefault;

  const PlacesScreen({
    super.key,
    required this.service,
    this.isBangla = false,
    this.isRainingDefault = false,
  });

  @override
  State<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends State<PlacesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late bool _isRaining;
  int _deadlineMinutesFromNow = 60;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _isRaining = widget.isRainingDefault;
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  IconData _iconFor(PlaceIconKey key) {
    switch (key) {
      case PlaceIconKey.home:
        return Icons.home_outlined;
      case PlaceIconKey.campus:
        return Icons.school_outlined;
      case PlaceIconKey.work:
        return Icons.work_outline;
      case PlaceIconKey.mosque:
        return Icons.mosque_outlined;
      case PlaceIconKey.market:
        return Icons.shopping_basket_outlined;
      case PlaceIconKey.other:
        return Icons.place_outlined;
    }
  }

  void _showAddPlaceDialog() {
    final nameCtrl = TextEditingController();
    final radiusCtrl = TextEditingController(text: '150');
    PlaceIconKey selectedIcon = PlaceIconKey.home;
    bool geofenceEnabled = true;
    final bn = widget.isBangla;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDState) => AlertDialog(
          backgroundColor: AppTokens.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusCard),
            side: const BorderSide(color: AppTokens.border),
          ),
          title: Text(
            bn ? 'নতুন স্থান যোগ করুন' : 'Add Saved Place',
            style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold, fontSize: 16),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  style: const TextStyle(color: AppTokens.textPrimary),
                  decoration: InputDecoration(
                    labelText: bn ? 'স্থানের নাম' : 'Place name',
                    labelStyle: const TextStyle(color: AppTokens.textSecondary),
                    filled: true,
                    fillColor: AppTokens.surface2,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<PlaceIconKey>(
                  initialValue: selectedIcon,
                  dropdownColor: AppTokens.surface2,
                  style: const TextStyle(color: AppTokens.textPrimary),
                  decoration: InputDecoration(
                    labelText: bn ? 'ধরন / আইকন' : 'Type / Icon',
                    labelStyle: const TextStyle(color: AppTokens.textSecondary),
                    filled: true,
                    fillColor: AppTokens.surface2,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  items: PlaceIconKey.values
                      .map((k) => DropdownMenuItem(
                            value: k,
                            child: Text(k.label(isBangla: bn)),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDState(() => selectedIcon = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: radiusCtrl,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: AppTokens.textPrimary),
                  decoration: InputDecoration(
                    labelText: bn ? 'ব্যাসার্ধ (মিটার: ৫০–২০০০)' : 'Radius (meters: 50–2000)',
                    labelStyle: const TextStyle(color: AppTokens.textSecondary),
                    filled: true,
                    fillColor: AppTokens.surface2,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    bn ? 'জিওফেন্স সক্রিয়' : 'Enable geofence',
                    style: const TextStyle(color: AppTokens.textPrimary, fontSize: 13),
                  ),
                  activeThumbColor: AppTokens.accentLime,
                  value: geofenceEnabled,
                  onChanged: (v) => setDState(() => geofenceEnabled = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(bn ? 'বাতিল' : 'Cancel', style: const TextStyle(color: AppTokens.textSecondary)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTokens.accentLime,
                foregroundColor: AppTokens.textOnLime,
              ),
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                widget.service.addPlace(
                  name: nameCtrl.text,
                  iconKey: selectedIcon,
                  radiusMeters: int.tryParse(radiusCtrl.text.trim()) ?? 150,
                  geofenceEnabled: geofenceEnabled,
                );
                Navigator.of(ctx).pop();
                setState(() {});
              },
              child: Text(bn ? 'সংরক্ষণ' : 'Save', style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bn = widget.isBangla;
    return Scaffold(
      backgroundColor: AppTokens.bg,
      appBar: AppBar(
        backgroundColor: AppTokens.bg,
        title: Text(
          bn ? 'স্থান ও স্মার্ট কনটেক্সট' : 'PLACES & CONTEXT',
          style: const TextStyle(
            color: AppTokens.accentLime,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        actions: [
          IconButton(
            tooltip: bn ? 'স্থান যোগ করুন' : 'Add place',
            icon: const Icon(Icons.add_location_alt_outlined, color: AppTokens.accentLime),
            onPressed: _showAddPlaceDialog,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: AppTokens.accentLime,
          labelColor: AppTokens.accentLime,
          unselectedLabelColor: AppTokens.textSecondary,
          tabs: [
            Tab(text: bn ? 'স্থান' : 'Places'),
            Tab(text: bn ? 'যাতায়াত' : 'Commute'),
            Tab(text: bn ? 'ডে ম্যাপ' : 'Day Map'),
            Tab(text: bn ? 'অনুমতি' : 'Permissions'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildPlacesTab(),
          _buildCommuteTab(),
          _buildDayMapTab(),
          _buildPermissionsTab(),
        ],
      ),
    );
  }

  Widget _buildPlacesTab() {
    final bn = widget.isBangla;
    final places = widget.service.places;
    final activeGeofences = widget.service.selectActiveGeofences();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTokens.surface1,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTokens.border),
          ),
          child: Text(
            bn
                ? 'সক্রিয় জিওফেন্স: ${activeGeofences.length} / ${PlaceService.maxPlatformGeofences} • কোনো সার্বক্ষণিক লোকেশন ট্র্যাকিং নেই।'
                : 'Active geofences: ${activeGeofences.length} / ${PlaceService.maxPlatformGeofences} (Android limit) • No continuous location tracking.',
            style: const TextStyle(color: AppTokens.textSecondary, fontSize: 12),
          ),
        ),
        const SizedBox(height: 12),
        if (places.isEmpty)
          Text(
            bn
                ? 'কোনো সংরক্ষিত স্থান নেই। বাসা, ক্যাম্পাস, কর্মস্থল, মসজিদ বা বাজার যোগ করুন।'
                : 'No saved places yet. Add Home, Campus, Work, Mosque, or Market using +.',
            style: const TextStyle(color: AppTokens.textSecondary),
          )
        else
          ...places.map(
            (p) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTokens.surface1,
                borderRadius: BorderRadius.circular(AppTokens.radiusCard),
                border: Border.all(color: AppTokens.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(_iconFor(p.iconKey), color: AppTokens.accentLime, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          p.label(isBangla: bn),
                          style: const TextStyle(
                            color: AppTokens.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      Text(
                        '${p.radiusMeters}m • ${p.visitCount}x',
                        style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTokens.accentLime,
                          side: const BorderSide(color: AppTokens.accentLime),
                        ),
                        onPressed: () async {
                          await widget.service.recordPlaceEvent(
                            placeId: p.id,
                            eventType: PlaceEventType.arrive,
                            source: 'manual',
                          );
                          if (mounted) setState(() {});
                        },
                        child: Text(bn ? 'আগমন লগ' : 'Log Arrive'),
                      ),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTokens.textPrimary,
                          side: const BorderSide(color: AppTokens.border),
                        ),
                        onPressed: () async {
                          await widget.service.recordPlaceEvent(
                            placeId: p.id,
                            eventType: PlaceEventType.leave,
                            source: 'manual',
                          );
                          if (mounted) setState(() {});
                        },
                        child: Text(bn ? 'প্রস্থান লগ' : 'Log Leave'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCommuteTab() {
    final bn = widget.isBangla;
    final stats = widget.service.commuteStats;
    final placeById = {for (final p in widget.service.places) p.id: p};
    final tf = DateFormat('HH:mm');

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          decoration: BoxDecoration(
            color: AppTokens.surface1,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTokens.border),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              title: Text(
                bn ? 'বৃষ্টির সময় অতিরিক্ত সময় যোগ করুন' : 'Rain weather adjustment',
                style: const TextStyle(color: AppTokens.textPrimary, fontSize: 13.5),
              ),
              subtitle: Text(
                bn
                    ? '+${widget.service.rainAdjustmentMinutes} মিনিট • বাফার: ${widget.service.userCommuteBufferMinutes} মিনিট'
                    : '+${widget.service.rainAdjustmentMinutes}m rain • ${widget.service.userCommuteBufferMinutes}m user buffer',
                style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11.5),
              ),
              activeThumbColor: AppTokens.accentLime,
              value: _isRaining,
              onChanged: (v) => setState(() => _isRaining = v),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (stats.isEmpty)
          Text(
            bn
                ? 'এখনো কোনো যাতায়াতের রুট শেখা হয়নি। প্রস্থান ও আগমন লগ করলে ভ্রমণের সময় নির্ণীত হবে।'
                : 'No commute routes learned yet. Log Leave (A) followed by Arrive (B) within 4 hours.',
            style: const TextStyle(color: AppTokens.textSecondary),
          )
        else
          ...stats.map((st) {
            final fromName = placeById[st.fromPlaceId]?.label(isBangla: bn) ?? st.fromPlaceId;
            final toName = placeById[st.toPlaceId]?.label(isBangla: bn) ?? st.toPlaceId;
            final reminder = widget.service.computeLeaveNow(
              stat: st,
              arrivalDeadline: DateTime.now().add(Duration(minutes: _deadlineMinutesFromNow)),
              isRaining: _isRaining,
            );
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTokens.surface1,
                borderRadius: BorderRadius.circular(AppTokens.radiusCard),
                border: Border.all(color: AppTokens.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$fromName → $toName (${st.timeBucket.label(isBangla: bn)})',
                    style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    bn
                        ? 'সাধারণ সময়: ${st.typicalMinutes} মিনিট (${st.minMinutes}–${st.maxMinutes}মি, n=${st.sampleCount})'
                        : 'Typical: ${st.typicalMinutes} min (range ${st.minMinutes}–${st.maxMinutes}m, n=${st.sampleCount})',
                    style: const TextStyle(color: AppTokens.textPrimary, fontSize: 12.5),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    bn
                        ? '"এখন বের হন" রিমাইন্ডার: ${tf.format(reminder.leaveAt)} (${reminder.learnedDurationMinutes} + ${reminder.userBufferMinutes} + ${reminder.rainAdjustmentMinutes}মি)'
                        : 'Leave-by: ${tf.format(reminder.leaveAt)} (${reminder.learnedDurationMinutes} + ${reminder.userBufferMinutes} + ${reminder.rainAdjustmentMinutes}m rain)',
                    style: const TextStyle(color: AppTokens.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            );
          }),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              bn ? 'পৌঁছানোর লক্ষ্য: ' : 'Arrive in: ',
              style: const TextStyle(color: AppTokens.textSecondary, fontSize: 12),
            ),
            DropdownButton<int>(
              value: _deadlineMinutesFromNow,
              dropdownColor: AppTokens.surface2,
              underline: const SizedBox(),
              style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold),
              items: const [30, 45, 60, 90, 120]
                  .map((m) => DropdownMenuItem(value: m, child: Text('${m}m')))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _deadlineMinutesFromNow = v);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDayMapTab() {
    final bn = widget.isBangla;
    final byDay = widget.service.getDayMapByDay();
    final tf = DateFormat('HH:mm');

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          decoration: BoxDecoration(
            color: AppTokens.surface1,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTokens.border),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              title: Text(
                bn ? 'ডে ম্যাপ (ঐচ্ছিক, শুধু ডিভাইসে)' : 'Day Map (optional, on-device only)',
                style: const TextStyle(color: AppTokens.textPrimary, fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
              subtitle: Text(
                bn
                    ? 'শুধু সংরক্ষিত স্থানের ভিজিট দেখায়। কখনো আপলোড হয় না।'
                    : 'Shows only saved-place visits. Never uploaded; deletable per day.',
                style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11.5),
              ),
              activeThumbColor: AppTokens.accentLime,
              value: widget.service.dayMapEnabled,
              onChanged: (v) {
                widget.service.setDayMapEnabled(v);
                setState(() {});
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (!widget.service.dayMapEnabled)
          Text(
            bn ? 'ডে ম্যাপ বর্তমানে বন্ধ আছে।' : 'Day Map is currently off.',
            style: const TextStyle(color: AppTokens.textSecondary),
          )
        else if (byDay.isEmpty)
          Text(
            bn ? 'কোনো ভিজিট রেকর্ড নেই।' : 'No saved-place visits logged yet.',
            style: const TextStyle(color: AppTokens.textSecondary),
          )
        else
          ...byDay.entries.map(
            (entry) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTokens.surface1,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTokens.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        entry.key,
                        style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          widget.service.deleteDayMapForDay(entry.key);
                          setState(() {});
                        },
                        icon: const Icon(Icons.delete_outline, color: AppTokens.errorRed, size: 16),
                        label: Text(
                          bn ? 'দিন মুছুন' : 'Delete Day',
                          style: const TextStyle(color: AppTokens.errorRed, fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                  ...entry.value.map(
                    (e) => Text(
                      '${tf.format(e.ts)} • ${e.eventType.label(isBangla: bn)} — ${e.placeName}',
                      style: const TextStyle(color: AppTokens.textPrimary, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPermissionsTab() {
    final bn = widget.isBangla;
    final fgOk = widget.service.foregroundDisclosureAccepted;
    final bgOk = widget.service.backgroundDisclosureAccepted;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTokens.surface1,
            borderRadius: BorderRadius.circular(AppTokens.radiusCard),
            border: Border.all(color: AppTokens.accentLime),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                bn ? 'প্রকাশ্য লোকেশন ডিসক্লোজার (ধাপ ১ — ফোরগ্রাউন্ড)' : 'PROMINENT DISCLOSURE (STEP 1 — FOREGROUND)',
                style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Text(
                bn
                    ? 'DayBook শুধু আপনার সংরক্ষিত স্থানের (বাসা, ক্যাম্পাস, কর্মস্থল) আগমন/প্রস্থান শনাক্ত করতে অবস্থান ব্যবহার করে। এটি কখনো সার্বক্ষণিক ট্র্যাকিং করে না এবং কখনো সার্ভারে আপলোড করে না।'
                    : 'DayBook uses device location strictly for saved-place arrive/leave geofences that you create (Home, Campus, Work). It does NOT continuously track your route and NEVER uploads location history.',
                style: const TextStyle(color: AppTokens.textPrimary, fontSize: 12.5),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTokens.accentLime,
                      foregroundColor: AppTokens.textOnLime,
                    ),
                    onPressed: () {
                      widget.service.acceptForegroundDisclosure();
                      setState(() {});
                    },
                    child: Text(
                      fgOk ? (bn ? 'গৃহীত' : 'Accepted') : (bn ? 'সম্মত (ফোরগ্রাউন্ড)' : 'Agree (Foreground)'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTokens.textPrimary,
                      side: const BorderSide(color: AppTokens.border),
                    ),
                    onPressed: () {
                      widget.service.denyLocationPermission();
                      setState(() {});
                    },
                    child: Text(bn ? 'অস্বীকার' : 'Not now'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTokens.surface1,
            borderRadius: BorderRadius.circular(AppTokens.radiusCard),
            border: Border.all(color: AppTokens.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                bn ? 'ব্যাকগ্রাউন্ড জিওফেন্স ডিসক্লোজার (ধাপ ২)' : 'BACKGROUND GEOFENCE DISCLOSURE (STEP 2)',
                style: const TextStyle(color: AppTokens.textPrimary, fontWeight: FontWeight.bold, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Text(
                bn
                    ? 'অ্যাপ বন্ধ থাকা অবস্থায়ও সংরক্ষিত স্থানের আগমন/প্রস্থান ট্রিগার করতে ব্যাকগ্রাউন্ড জিওফেন্স অনুমতি প্রয়োজন। এটি প্রত্যাখ্যান করলেও ম্যানুয়াল চেক-ইন, যাতায়াত শিক্ষা ও ডে ম্যাপ স্বাধীনভাবে কাজ করবে।'
                    : 'Background location lets OS-managed geofences log arrive/leave events even when DayBook is closed. No foreground location service is used. Denying this leaves manual check-in, commute estimates, and Day Map working independently.',
                style: const TextStyle(color: AppTokens.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 10),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: fgOk ? AppTokens.accentLime : AppTokens.surface2,
                  foregroundColor: fgOk ? AppTokens.textOnLime : AppTokens.textSecondary,
                ),
                onPressed: fgOk
                    ? () {
                        widget.service.acceptBackgroundDisclosure();
                        setState(() {});
                      }
                    : null,
                child: Text(
                  bgOk
                      ? (bn ? 'ব্যাকগ্রাউন্ড সম্মতি গৃহীত' : 'Background Disclosure Accepted')
                      : (bn ? 'সম্মত (ব্যাকগ্রাউন্ড জিওফেন্স)' : 'Agree (Background Geofences)'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          bn
              ? 'দ্রষ্টব্য: Play Services GeofencingClient নেটিভ বাইন্ডিং ও রিয়েল-ডিভাইস পরীক্ষা এখনো বাকি আছে (docs/play-policy.md দেখুন)।'
              : 'Note: Native Android GeofencingClient binding and real-device indoor/transit/reboot testing remain pending (see docs/play-policy.md).',
          style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11),
        ),
      ],
    );
  }
}
