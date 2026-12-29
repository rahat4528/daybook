import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/design/app_tokens.dart';
import '../../domain/models/life_admin_models.dart';
import '../../domain/services/life_admin_service.dart';
import '../../domain/services/vault_service.dart';

/// Part 21 UI:
/// - Vault (separate encrypted DB, PIN lock, FLAG_SECURE, excluded from search/AI)
/// - Bills & Packs (monthly paisa total + unified calendar)
/// - Medicine Reminders (reminder-only + prominent disclaimer + alarm engine)
/// - Warranties & Receipts (photo refs + manual entry default per ADR-0022)
/// - Offline Trips (itinerary, packing templates, budget, Vault document refs)
class LifeAdminScreen extends StatefulWidget {
  final LifeAdminService service;
  final VaultService vaultService;
  final bool isBangla;

  const LifeAdminScreen({
    super.key,
    required this.service,
    required this.vaultService,
    this.isBangla = false,
  });

  @override
  State<LifeAdminScreen> createState() => _LifeAdminScreenState();
}

class _LifeAdminScreenState extends State<LifeAdminScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _pinCtrl = TextEditingController();
  bool _hasPin = false;
  String? _vaultError;
  List<VaultItem> _vaultItems = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _refreshVaultState();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _pinCtrl.dispose();
    widget.vaultService.lock();
    super.dispose();
  }

  Future<void> _refreshVaultState() async {
    final hasPin = await widget.vaultService.hasPinConfigured();
    List<VaultItem> items = const [];
    if (widget.vaultService.isUnlocked) {
      items = await widget.vaultService.listItems();
    }
    if (mounted) {
      setState(() {
        _hasPin = hasPin;
        _vaultItems = items;
      });
    }
  }

  String _fmtBdt(int paisa) => '৳${(paisa / 100.0).toStringAsFixed(2)}';

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppTokens.textSecondary, fontSize: 12),
        filled: true,
        fillColor: AppTokens.surface2,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      );

  @override
  Widget build(BuildContext context) {
    final bn = widget.isBangla;
    return Scaffold(
      backgroundColor: AppTokens.bg,
      appBar: AppBar(
        backgroundColor: AppTokens.bg,
        title: Text(
          bn ? 'লাইফ অ্যাডমিন ও ভল্ট' : 'LIFE ADMIN',
          style: const TextStyle(
            color: AppTokens.accentLime,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: AppTokens.accentLime,
          labelColor: AppTokens.accentLime,
          unselectedLabelColor: AppTokens.textSecondary,
          tabs: [
            Tab(text: bn ? 'ভল্ট' : 'Vault'),
            Tab(text: bn ? 'বিল ও প্যাক' : 'Bills'),
            Tab(text: bn ? 'ওষুধ' : 'Medicine'),
            Tab(text: bn ? 'ওয়ারেন্টি' : 'Warranties'),
            Tab(text: bn ? 'ট্রিপ' : 'Trips'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildVaultTab(),
          _buildBillsTab(),
          _buildMedicineTab(),
          _buildWarrantiesTab(),
          _buildTripsTab(),
        ],
      ),
    );
  }

  // --- TAB 1: ENCRYPTED VAULT ---

  void _showAddVaultItemDialog() {
    final titleCtrl = TextEditingController();
    final secretCtrl = TextEditingController();
    VaultItemType type = VaultItemType.idDocument;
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
            bn ? 'নতুন ডকুমেন্ট যোগ করুন' : 'Add Vault Document',
            style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold, fontSize: 15),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  style: const TextStyle(color: AppTokens.textPrimary),
                  decoration: _dec(bn ? 'শিরোনাম' : 'Document title'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<VaultItemType>(
                  initialValue: type,
                  dropdownColor: AppTokens.surface2,
                  style: const TextStyle(color: AppTokens.textPrimary),
                  decoration: _dec(bn ? 'ধরন' : 'Type'),
                  items: VaultItemType.values
                      .map((t) => DropdownMenuItem(value: t, child: Text(t.label(isBangla: bn))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDState(() => type = v);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: secretCtrl,
                  obscureText: true,
                  style: const TextStyle(color: AppTokens.textPrimary),
                  decoration: _dec(bn ? 'নম্বর / গোপন তথ্য' : 'Number / secret value'),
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
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                await widget.vaultService.addItem(
                  title: titleCtrl.text,
                  type: type,
                  secretValue: secretCtrl.text,
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
                await _refreshVaultState();
              },
              child: Text(bn ? 'সংরক্ষণ' : 'Save', style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVaultTab() {
    final bn = widget.isBangla;
    if (!widget.vaultService.isUnlocked) {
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
            child: Text(
              bn
                  ? 'আলাদা এনক্রিপ্টেড ভল্ট (daybook_vault.sqlite) • সার্চ ও AI থেকে বাদ • ডিফল্ট কোনো ক্লাউড সিঙ্ক নেই • আনলক থাকলে FLAG_SECURE সক্রিয়।'
                  : 'Separate encrypted Vault DB (daybook_vault.sqlite) • Excluded from search & AI • No cloud sync by default • FLAG_SECURE active when unlocked.',
              style: const TextStyle(color: AppTokens.textSecondary, fontSize: 12),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _pinCtrl,
            obscureText: true,
            keyboardType: TextInputType.number,
            style: const TextStyle(color: AppTokens.textPrimary),
            decoration: _dec(_hasPin
                ? (bn ? 'ভল্ট পিন লিখুন' : 'Enter Vault PIN')
                : (bn ? 'নতুন ভল্ট পিন তৈরি করুন (কমপক্ষে ৪ ডিজিট)' : 'Create Vault PIN (min 4 chars)')),
          ),
          if (_vaultError != null) ...[
            const SizedBox(height: 8),
            Text(_vaultError!, style: const TextStyle(color: AppTokens.errorRed, fontSize: 12)),
          ],
          const SizedBox(height: 12),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTokens.accentLime,
              foregroundColor: AppTokens.textOnLime,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: () async {
              final pin = _pinCtrl.text.trim();
              if (pin.length < 4) {
                setState(() => _vaultError = bn ? 'কমপক্ষে ৪ অক্ষর দিন।' : 'Enter at least 4 characters.');
                return;
              }
              if (!_hasPin) {
                await widget.vaultService.configurePin(pin);
              }
              final ok = await widget.vaultService.unlockWithPin(pin);
              _pinCtrl.clear();
              if (!ok) {
                setState(() => _vaultError = bn ? 'ভুল পিন।' : 'Incorrect Vault PIN.');
                return;
              }
              setState(() => _vaultError = null);
              await _refreshVaultState();
            },
            child: Text(
              _hasPin ? (bn ? 'ভল্ট আনলক করুন' : 'UNLOCK VAULT') : (bn ? 'পিন সেট ও আনলক' : 'SET PIN & UNLOCK'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTokens.accentLime,
                  foregroundColor: AppTokens.textOnLime,
                ),
                onPressed: _showAddVaultItemDialog,
                icon: const Icon(Icons.add),
                label: Text(bn ? 'যোগ করুন' : 'ADD ITEM', style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTokens.errorRed,
                side: const BorderSide(color: AppTokens.errorRed),
              ),
              onPressed: () async {
                await widget.vaultService.lock();
                await _refreshVaultState();
              },
              icon: const Icon(Icons.lock_outline, size: 16),
              label: Text(bn ? 'লক' : 'LOCK'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_vaultItems.isEmpty)
          Text(bn ? 'ভল্ট খালি।' : 'Vault is empty.', style: const TextStyle(color: AppTokens.textSecondary))
        else
          ..._vaultItems.map(
            (i) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTokens.surface1,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTokens.border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.verified_user_outlined, color: AppTokens.accentLime, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(i.title, style: const TextStyle(color: AppTokens.textPrimary, fontWeight: FontWeight.bold)),
                        Text(
                          '${i.type.label(isBangla: bn)} • ••••••',
                          style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: AppTokens.errorRed, size: 18),
                    onPressed: () async {
                      await widget.vaultService.deleteItem(i.id);
                      await _refreshVaultState();
                    },
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // --- TAB 2: BILLS, SUBSCRIPTIONS & PACKS ---

  Widget _buildBillsTab() {
    final bn = widget.isBangla;
    final df = DateFormat('yyyy-MM-dd');
    final calendar = widget.service.buildBillsCalendar();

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
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                bn ? 'মাসিক সাবস্ক্রিপশন খরচ' : 'MONTHLY SUBSCRIPTIONS TOTAL',
                style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11.5, fontWeight: FontWeight.bold),
              ),
              Text(
                _fmtBdt(widget.service.monthlySubscriptionsTotalPaisa),
                style: const TextStyle(color: AppTokens.accentLime, fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          bn ? 'বিল ক্যালেন্ডার (৬০ দিন)' : 'BILLS CALENDAR (NEXT 60 DAYS)',
          style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (calendar.isEmpty)
          Text(bn ? 'আসন্ন কোনো বিল বা প্যাক নেই।' : 'No upcoming renewals, packs, or warranties.', style: const TextStyle(color: AppTokens.textSecondary))
        else
          ...calendar.map(
            (ev) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTokens.surface1,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTokens.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '${df.format(ev.date)} • ${ev.title}',
                      style: const TextStyle(color: AppTokens.textPrimary, fontSize: 13),
                    ),
                  ),
                  if (ev.amountPaisa != null)
                    Text(
                      _fmtBdt(ev.amountPaisa!),
                      style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // --- TAB 3: MEDICINE REMINDERS (REMINDER ONLY) ---

  Widget _buildMedicineTab() {
    final bn = widget.isBangla;
    final meds = widget.service.medicineSchedules;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTokens.surface1,
            borderRadius: BorderRadius.circular(AppTokens.radiusCard),
            border: Border.all(color: AppTokens.errorRed),
          ),
          child: Text(
            bn ? LifeAdminService.medicineDisclaimerBn : LifeAdminService.medicineDisclaimerEn,
            style: const TextStyle(color: AppTokens.textPrimary, fontSize: 12),
          ),
        ),
        const SizedBox(height: 12),
        if (meds.isEmpty)
          Text(bn ? 'কোনো ওষুধের রিমাইন্ডার নেই।' : 'No medicine reminders added yet.', style: const TextStyle(color: AppTokens.textSecondary))
        else
          ...meds.map(
            (m) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTokens.surface1,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTokens.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.name, style: const TextStyle(color: AppTokens.textPrimary, fontWeight: FontWeight.bold)),
                        Text(
                          m.timesHhmm.join(', '),
                          style: const TextStyle(color: AppTokens.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      widget.service.confirmDose(
                        scheduleId: m.id,
                        scheduledTimeHhmm: m.timesHhmm.isNotEmpty ? m.timesHhmm.first : '08:00',
                        taken: true,
                      );
                      setState(() {});
                    },
                    child: Text(bn ? 'নিয়েছি' : 'TAKEN', style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // --- TAB 4: RECEIPTS & WARRANTIES ---

  Widget _buildWarrantiesTab() {
    final bn = widget.isBangla;
    final df = DateFormat('yyyy-MM-dd');
    final warranties = widget.service.warranties;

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
                ? 'রসিদ এন্ট্রি ডিফল্ট ম্যানুয়াল (ML Kit বাংলা OCR সমর্থন করে না — ADR-0022 দেখুন)।'
                : 'Receipt entry defaults to manual (Google ML Kit Text Recognition v2 does not cover Bengali script — see ADR-0022).',
            style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11.5),
          ),
        ),
        const SizedBox(height: 12),
        if (warranties.isEmpty)
          Text(bn ? 'কোনো ওয়ারেন্টি রেকর্ড নেই।' : 'No warranties logged yet.', style: const TextStyle(color: AppTokens.textSecondary))
        else
          ...warranties.map(
            (w) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTokens.surface1,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTokens.border),
              ),
              child: Text(
                '${w.itemName} • ${bn ? "শেষ: " : "Ends: "}${df.format(w.warrantyEndDate)}',
                style: const TextStyle(color: AppTokens.textPrimary, fontSize: 13),
              ),
            ),
          ),
      ],
    );
  }

  // --- TAB 5: OFFLINE TRIPS ---

  Widget _buildTripsTab() {
    final bn = widget.isBangla;
    final trips = widget.service.trips;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (trips.isEmpty)
          Text(bn ? 'কোনো অফলাইন ট্রিপ পরিকল্পনা নেই।' : 'No offline trip plans yet.', style: const TextStyle(color: AppTokens.textSecondary))
        else
          ...trips.map(
            (t) => Container(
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
                  Text('${t.title} — ${t.destination}', style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(
                    '${bn ? "বাজেট: " : "Budget: "}${_fmtBdt(t.spentPaisa)} / ${_fmtBdt(t.budgetPaisa)} • Vault docs: ${t.linkedVaultItemIds.length}',
                    style: const TextStyle(color: AppTokens.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
