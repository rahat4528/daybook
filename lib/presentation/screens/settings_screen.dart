import 'package:flutter/material.dart';
import '../../core/design/app_tokens.dart';
import '../../data/app_repository.dart';
import '../../domain/services/week_calendar.dart';
import 'areas_screen.dart';
import 'modes_screen.dart';
import 'rules_screen.dart';
import 'money_screen.dart';
import 'people_screen.dart';
import 'student_screen.dart';
import 'insights_screen.dart';

class SettingsScreen extends StatelessWidget {
  final AppRepository repository;

  const SettingsScreen({super.key, required this.repository});

  void _showBatteryGuide(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.battery_alert, color: Color(0xFFEF4444)),
              SizedBox(width: 8),
              Text('Battery Saver Whitelist'),
            ],
          ),
          content: const SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'To ensure your Smart Alarms ring on time without being killed by Android manufacturer battery cleaners:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                SizedBox(height: 12),
                Text('• Xiaomi (MIUI / HyperOS): Enable "Autostart" in Security app and set Battery Saver to "No restrictions".'),
                SizedBox(height: 8),
                Text('• Samsung (One UI): Add Daybook to "Never Sleeping Apps" in Device Care > Battery.'),
                SizedBox(height: 8),
                Text('• Oppo / Realme (ColorOS): Allow background activity and turn off "Deep Optimisation".'),
                SizedBox(height: 8),
                Text('• Vivo (Funtouch OS): Enable "High background power consumption" in App Management.'),
                SizedBox(height: 12),
                Text(
                  'Daybook uses Android\'s setAlarmClock() API which is exempt from Doze, but OEM task killers must be configured.',
                  style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: Colors.grey),
                ),
              ],
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Understood'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings & Device Sync', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Language Card
          ListTile(
            tileColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.language, color: Color(0xFF6366F1)),
            title: const Text('App Language (ভাষা)'),
            subtitle: Text(repository.isBangla ? 'বাংলা (Bangla)' : 'English'),
            trailing: Switch(
              value: repository.isBangla,
              activeColor: const Color(0xFF6366F1),
              onChanged: (_) => repository.toggleLanguage(),
            ),
          ),
          const SizedBox(height: 12),
          // Theme Card
          ListTile(
            tileColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.palette_outlined, color: Color(0xFFF59E0B)),
            title: const Text('Display Appearance'),
            subtitle: Text(repository.themeMode.name.toUpperCase()),
            trailing: DropdownButton<ThemeMode>(
              value: repository.themeMode,
              underline: const SizedBox(),
              items: const [
                DropdownMenuItem(value: ThemeMode.system, child: Text('System')),
                DropdownMenuItem(value: ThemeMode.light, child: Text('Light')),
                DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
              ],
              onChanged: (val) {
                if (val != null) repository.setThemeMode(val);
              },
            ),
          ),
          const SizedBox(height: 12),
          // Life Areas & Balance Wheel (Part 15)
          ListTile(
            tileColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.radar_outlined, color: AppColors.accentLime),
            title: Text(repository.isBangla ? 'জীবনের ক্ষেত্র ও ব্যালেন্স চাকা' : 'Life Areas & Balance Wheel'),
            subtitle: Text(
              repository.isBangla
                  ? 'সাপ্তাহিক লক্ষ্য, ব্যালেন্স ইনডেক্স ও ত্রৈমাসিক স্ন্যাপশট'
                  : 'Weekly targets, balance index, and quarterly snapshots',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AreasScreen(
                    areaService: repository.areaService,
                    isBangla: repository.isBangla,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          // Modes (Part 16)
          ListTile(
            tileColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.tune, color: AppColors.accentLime),
            title: Text(repository.isBangla ? 'মোডসমূহ' : 'Modes & Presets'),
            subtitle: Text(
              repository.modeService.activeMode != null
                  ? '${repository.isBangla ? "সক্রিয়: " : "Active: "}${repository.modeService.activeMode!.label(isBangla: repository.isBangla)}'
                  : (repository.isBangla ? 'কাজ, পড়াশোনা, পরীক্ষা, বিশ্রাম' : 'Work, Study, Exam, Ramadan, Travel, Rest day, Weekend'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ModesScreen(
                    modeService: repository.modeService,
                    isBangla: repository.isBangla,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          // Automations & Rules (Part 16)
          ListTile(
            tileColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.bolt_outlined, color: AppColors.accentLime),
            title: Text(repository.isBangla ? 'নিয়ম ও অটোমেশন' : 'Automations & Rules'),
            subtitle: Text(
              repository.ruleInterpreter.automationsPaused
                  ? (repository.isBangla ? 'স্থগিত আছে' : 'Paused (kill-switch active)')
                  : '${repository.ruleRepository.getRules().length} ${repository.isBangla ? "নিয়ম" : "rules"} • ${repository.isBangla ? "স্যান্ডবক্সড" : "sandboxed"}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => RulesScreen(
                    interpreter: repository.ruleInterpreter,
                    isBangla: repository.isBangla,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          // Week Start Day (Part 15 — Locale-aware)
          ListTile(
            tileColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.date_range_outlined, color: AppColors.accentLime),
            title: Text(repository.isBangla ? 'সপ্তাহ শুরুর দিন' : 'Week Start Day'),
            subtitle: Text(
              WeekCalendar.weekdayLabel(
                repository.areaRepository.weekStartDay,
                isBangla: repository.isBangla,
              ),
            ),
            trailing: DropdownButton<int>(
              value: repository.areaRepository.weekStartDay,
              underline: const SizedBox(),
              items: List.generate(7, (i) {
                final wd = i + 1;
                return DropdownMenuItem(
                  value: wd,
                  child: Text(WeekCalendar.weekdayLabel(wd, isBangla: repository.isBangla)),
                );
              }),
              onChanged: (val) {
                if (val != null) repository.areaService.setWeekStartDay(val);
              },
            ),
          ),
          const SizedBox(height: 12),
          // Money & Dhar
          ListTile(
            tileColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.account_balance_wallet_outlined, color: Color(0xFF10B981)),
            title: const Text('Money & Dhar Ledger'),
            subtitle: const Text('Track BDT transactions, accounts, and loan balances'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => MoneyScreen(
                    isBangla: repository.isBangla,
                    moneyService: repository.moneyService,
                    dharService: repository.dharService,
                    entriesRepo: repository.entriesRepository,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          // People & Circles
          ListTile(
            tileColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.people_outline, color: Color(0xFF38BDF8)),
            title: const Text('People & Circles CRM'),
            subtitle: const Text('Keep-in-touch cadence and birthday reminders'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PeopleScreen(
                    isBangla: repository.isBangla,
                    peopleService: repository.peopleService,
                    dharService: repository.dharService,
                    entriesRepo: repository.entriesRepository,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          // Student Mode & Academics
          ListTile(
            tileColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.school_outlined, color: AppColors.accentLime),
            title: const Text('Student Mode & Academics'),
            subtitle: const Text('Courses, exams countdown, and SM-2 flashcard decks'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => StudentScreen(
                    isBangla: repository.isBangla,
                    studentService: repository.studentService,
                    entriesRepo: repository.entriesRepository,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          // Day Score & Insights
          ListTile(
            tileColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.analytics_outlined, color: AppColors.accentLime),
            title: const Text('Day Score & Weekly Insights'),
            subtitle: const Text('5-pillar score breakdown and 7-day trajectory chart'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => InsightsScreen(
                    isBangla: repository.isBangla,
                    insightsService: repository.insightsService,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          // App Lock & Biometrics (Part 12)
          ListTile(
            tileColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.fingerprint, color: AppColors.accentLime),
            title: const Text('App Lock & Biometrics'),
            subtitle: Text(
              repository.lockService.isBiometricEnabled
                  ? 'Active (${repository.lockService.lockTimeoutSeconds}s timeout)'
                  : 'Disabled • Tap to setup PIN or fingerprint',
            ),
            trailing: Switch(
              value: repository.lockService.isBiometricEnabled,
              activeColor: AppColors.accentLime,
              onChanged: (val) {
                if (val && !repository.lockService.hasPin) {
                  repository.lockService.setPin('1234');
                }
                repository.lockService.setBiometricEnabled(val);
              },
            ),
          ),
          const SizedBox(height: 12),
          // Battery Killers Onboarding Guide
          ListTile(
            tileColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.battery_charging_full, color: Color(0xFF10B981)),
            title: const Text('Alarm Reliability Guide'),
            subtitle: const Text('Configure OEM background battery permissions'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showBatteryGuide(context),
          ),
          const SizedBox(height: 12),
          // About Daybook
          ListTile(
            tileColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: const Icon(Icons.info_outline, color: Color(0xFF8B5CF6)),
            title: const Text('About Daybook'),
            subtitle: const Text('v1.0.0 • Offline-First Personal OS'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              showAboutDialog(
                context: context,
                applicationName: 'Daybook',
                applicationVersion: '1.0.0',
                applicationLegalese: '© 2026 Mahamudol Hasan Rahat. All rights reserved.',
                children: const [
                  SizedBox(height: 12),
                  Text('Daybook combines Eisenhower task prioritization, deterministic daily time-blocking, challenge-based smart alarms, and dynamic weather sky simulations into an offline-first companion.'),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

