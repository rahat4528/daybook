import 'package:flutter/material.dart';

import '../../core/design/accessible_theme.dart';
import '../../core/design/app_tokens.dart';
import '../../domain/models/accessibility_settings.dart';
import '../../domain/services/hands_free_voice_service.dart';
import '../widgets/visual_alarm_pulse.dart';

/// Part 25 Accessibility & Inclusion screen:
/// 1. Reading comfort (text scale, line height, letter spacing, high contrast,
///    reduced motion, large touch 60 dp, simplified mode, keyboard focus rings)
/// 2. Hands-Free Voice Mode (4 primary flows + typed fallback + spoken confirm)
/// 3. Deaf / hard-of-hearing alarms (strong vibration patterns, visual pulse,
///    flashlight blink toggle with honest plugin status)
class AccessibilityScreen extends StatefulWidget {
  final AccessibilitySettings initialSettings;
  final ValueChanged<AccessibilitySettings> onSettingsChanged;
  final HandsFreeVoiceService voiceService;
  final bool isBangla;

  const AccessibilityScreen({
    super.key,
    required this.initialSettings,
    required this.onSettingsChanged,
    required this.voiceService,
    this.isBangla = false,
  });

  @override
  State<AccessibilityScreen> createState() => _AccessibilityScreenState();
}

class _AccessibilityScreenState extends State<AccessibilityScreen> {
  late AccessibilitySettings _settings;
  final TextEditingController _commandController = TextEditingController();
  final TextEditingController _challengeAnswerController = TextEditingController();
  HandsFreeAlarmChallenge? _activeChallenge;
  String _lastTranscript = '';
  bool _lastSucceeded = true;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
  }

  @override
  void dispose() {
    _commandController.dispose();
    _challengeAnswerController.dispose();
    super.dispose();
  }

  void _update(AccessibilitySettings next) {
    setState(() => _settings = next);
    widget.onSettingsChanged(next);
  }

  Future<void> _runCommand(String text) async {
    final res = await widget.voiceService.executeCommand(
      text,
      isBangla: widget.isBangla,
    );
    if (!mounted) return;
    setState(() {
      _lastTranscript = res.spokenConfirmation;
      _lastSucceeded = res.succeeded;
    });
  }

  Future<void> _verifyChallenge() async {
    final challenge = _activeChallenge;
    if (challenge == null) return;
    final res = await widget.voiceService.verifyAlarmChallenge(
      challenge: challenge,
      spokenOrTypedAnswer: _challengeAnswerController.text,
      isBangla: widget.isBangla,
    );
    if (!mounted) return;
    setState(() {
      _lastTranscript = res.spokenConfirmation;
      _lastSucceeded = res.succeeded;
      if (res.succeeded) {
        _activeChallenge = null;
        _challengeAnswerController.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bn = widget.isBangla;
    final lime = AccessibleTheme.accentFor(_settings);
    final border = AccessibleTheme.borderFor(_settings);
    final borderWidth = AccessibleTheme.borderWidthFor(_settings);
    final secondary = AccessibleTheme.secondaryTextFor(_settings);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          backgroundColor: AppColors.bg,
          foregroundColor: AppColors.textPrimary,
          title: Text(
            bn ? 'অ্যাক্সেসিবিলিটি ও অন্তর্ভুক্তি' : 'Accessibility & Inclusion',
            style: TextStyle(color: lime, fontWeight: FontWeight.bold),
          ),
          bottom: TabBar(
            labelColor: lime,
            unselectedLabelColor: secondary,
            indicatorColor: lime,
            tabs: [
              Tab(text: bn ? 'পড়ার আরাম' : 'Comfort'),
              Tab(text: bn ? 'ভয়েস মোড' : 'Hands-Free'),
              Tab(text: bn ? 'ভিজ্যুয়াল অ্যালার্ম' : 'Deaf Alarms'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildComfortTab(bn, lime, border, borderWidth, secondary),
            _buildHandsFreeTab(bn, lime, border, borderWidth, secondary),
            _buildDeafAlarmsTab(bn, lime, border, borderWidth, secondary),
          ],
        ),
      ),
    );
  }

  Widget _buildComfortTab(
    bool bn,
    Color lime,
    Color border,
    double borderWidth,
    Color secondary,
  ) {
    final standardRatio =
        ContrastAuditHelper.contrastRatio(AppColors.accentLime, AppColors.bg);
    final highRatio =
        ContrastAuditHelper.contrastRatio(AccessibleTheme.highContrastLime, AppColors.bg);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Live preview card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface1,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: border, width: borderWidth),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                bn ? 'পড়ার নমুনা (লাইভ প্রিভিউ)' : 'Reading Comfort Preview',
                style: TextStyle(
                  color: lime,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  height: _settings.lineHeightMultiplier,
                  letterSpacing: _settings.letterSpacing,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                bn
                    ? 'প্রতিটি দিন একটি বইয়ের পাতা। বড় ফন্ট, খোলা লাইন উচ্চতা ও স্পষ্ট বর্ডার পড়াকে সহজ করে।'
                    : 'Every day is a page in a book. Adjustable spacing and high contrast keep reading effortless.',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  height: _settings.lineHeightMultiplier,
                  letterSpacing: _settings.letterSpacing,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Contrast vs #000000: standard ${standardRatio.toStringAsFixed(1)}:1 | high ${highRatio.toStringAsFixed(1)}:1 (WCAG AAA)',
                style: TextStyle(color: secondary, fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Text(
          bn
              ? 'লেখার আকার: ${_settings.textScaleFactor.toStringAsFixed(2)}x'
              : 'Text Size: ${_settings.textScaleFactor.toStringAsFixed(2)}x',
          style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
        ),
        Slider(
          value: _settings.textScaleFactor,
          min: 0.85,
          max: 2.0,
          divisions: 23,
          activeColor: lime,
          onChanged: (v) => _update(_settings.copyWith(textScaleFactor: v)),
        ),

        Text(
          bn
              ? 'লাইন উচ্চতা: ${_settings.lineHeightMultiplier.toStringAsFixed(2)}'
              : 'Line Height: ${_settings.lineHeightMultiplier.toStringAsFixed(2)}',
          style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
        ),
        Slider(
          value: _settings.lineHeightMultiplier,
          min: 1.2,
          max: 2.2,
          divisions: 20,
          activeColor: lime,
          onChanged: (v) => _update(_settings.copyWith(lineHeightMultiplier: v)),
        ),

        Text(
          bn
              ? 'অক্ষরের ফাঁক: ${_settings.letterSpacing.toStringAsFixed(1)} px'
              : 'Letter Spacing: ${_settings.letterSpacing.toStringAsFixed(1)} px',
          style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
        ),
        Slider(
          value: _settings.letterSpacing,
          min: 0.0,
          max: 2.0,
          divisions: 20,
          activeColor: lime,
          onChanged: (v) => _update(_settings.copyWith(letterSpacing: v)),
        ),

        const Divider(height: 24),

        SwitchListTile(
          key: const ValueKey('a11y_high_contrast_switch'),
          activeThumbColor: lime,
          title: Text(bn ? 'উচ্চ কনট্রাস্ট মোড' : 'High Contrast Variant'),
          subtitle: Text(
            bn
                ? 'মোটা বর্ডার (2px) ও উজ্জ্বল লাইম (#D4FF00)'
                : 'Thicker borders (2px) and brighter lime (#D4FF00)',
          ),
          value: _settings.highContrast,
          onChanged: (v) => _update(_settings.copyWith(highContrast: v)),
        ),
        SwitchListTile(
          key: const ValueKey('a11y_reduced_motion_switch'),
          activeThumbColor: lime,
          title: Text(bn ? 'কমানো অ্যানিমেশন' : 'Reduced Motion'),
          subtitle: Text(
            bn
                ? 'পালসিং ও ট্রানজিশন অ্যানিমেশন বন্ধ করে'
                : 'Disables pulsing and transition animations',
          ),
          value: _settings.reducedMotion,
          onChanged: (v) => _update(_settings.copyWith(reducedMotion: v)),
        ),
        SwitchListTile(
          key: const ValueKey('a11y_large_touch_switch'),
          activeThumbColor: lime,
          title: Text(bn ? 'বড় টাচ টার্গেট (60 dp)' : 'Large-Touch Mode (60 dp)'),
          subtitle: Text(
            bn
                ? 'সব বাটনের ন্যূনতম আকার 60 dp করে'
                : 'Sets minimum button height/width to 60 dp (56–64 dp range)',
          ),
          value: _settings.largeTouchMode,
          onChanged: (v) => _update(_settings.copyWith(largeTouchMode: v)),
        ),
        SwitchListTile(
          key: const ValueKey('a11y_simplified_switch'),
          activeThumbColor: lime,
          title: Text(bn ? 'সহজ মোড (Simplified Mode)' : 'Simplified Mode'),
          subtitle: Text(
            bn
                ? 'অগ্রসর মডিউলগুলো লুকিয়ে রাখে'
                : 'Hides advanced modules in Home & Settings',
          ),
          value: _settings.simplifiedMode,
          onChanged: (v) => _update(_settings.copyWith(simplifiedMode: v)),
        ),
        SwitchListTile(
          activeThumbColor: lime,
          title: Text(bn ? 'কীবোর্ড ফোকাস রিং' : 'External Keyboard Focus Rings'),
          subtitle: Text(
            bn
                ? 'Tab কীবোর্ড নেভিগেশনে স্পষ্ট ফোকাস বর্ডার দেখায়'
                : 'Draws visible lime/white rings during keyboard traversal',
          ),
          value: _settings.keyboardFocusRings,
          onChanged: (v) => _update(_settings.copyWith(keyboardFocusRings: v)),
        ),

        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surface2,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border, width: borderWidth),
          ),
          child: Text(
            bn
                ? 'বাংলা ডিসলেক্সিয়া ফন্ট নোট: OpenDyslexic ও Atkinson Hyperlegible ফন্টে বাংলা যুক্তাক্ষর নেই। তাই এখানে কোনো ভুয়া ডিসলেক্সিয়া ফন্ট টগল দেওয়া হয়নি; পরিবর্তে Noto Sans Bengali (SIL OFL) ও প্রশস্ত লাইন উচ্চতা (1.5+) সুপারিশ করা হয়েছে।'
                : 'Bangla dyslexia font note: OpenDyslexic and Atkinson Hyperlegible (SIL OFL) do not cover Bengali conjuncts/matras. DayBook does not ship a fake Bangla dyslexia font toggle; generous line height (1.5+), spacing, and Noto Sans Bengali (SIL OFL) are recommended instead.',
            style: TextStyle(color: secondary, fontSize: 12, height: 1.45),
          ),
        ),
      ],
    );
  }

  Widget _buildHandsFreeTab(
    bool bn,
    Color lime,
    Color border,
    double borderWidth,
    Color secondary,
  ) {
    final nativeReady = widget.voiceService.speechInput.isNativeAvailable &&
        widget.voiceService.speechOutput.isNativeAvailable;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SwitchListTile(
          activeThumbColor: lime,
          title: Text(bn ? 'হ্যান্ডস-ফ্রি ভয়েস মোড' : 'Hands-Free Voice Mode'),
          subtitle: Text(
            nativeReady
                ? (bn ? 'নেটিভ মাইক ও স্পিকার সক্রিয়' : 'Native STT/TTS active')
                : (bn
                    ? 'নেটিভ STT/TTS প্লাগইন এখনো যুক্ত হয়নি — টাইপড ফলব্যাক সক্রিয়'
                    : 'Native STT/TTS plugins not bundled yet — typed fallback active'),
          ),
          value: _settings.handsFreeVoiceEnabled,
          onChanged: (v) => _update(_settings.copyWith(handsFreeVoiceEnabled: v)),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ElevatedButton.icon(
              onPressed: () => _runCommand(bn ? 'আজকের পরিকল্পনা' : "today's plan"),
              icon: const Icon(Icons.volume_up_outlined, size: 18),
              label: Text(bn ? 'আজকের পরিকল্পনা শুনুন' : "Hear Today's Plan"),
            ),
            OutlinedButton(
              onPressed: () => _runCommand(bn ? 'কাজ যোগ করো বই পড়া' : 'add task Review notes'),
              child: Text(bn ? 'নমুনা কাজ যোগ' : 'Try: Add Task'),
            ),
            OutlinedButton(
              onPressed: () => _runCommand(bn ? 'মুড শান্ত' : 'log mood calm'),
              child: Text(bn ? 'নমুনা মুড লগ' : 'Try: Log Mood'),
            ),
            OutlinedButton(
              onPressed: () {
                setState(() {
                  _activeChallenge = widget.voiceService.createAlarmChallenge(
                    seed: DateTime.now().second,
                  );
                  _lastTranscript = bn
                      ? _activeChallenge!.promptBn
                      : _activeChallenge!.promptEn;
                  _lastSucceeded = true;
                });
              },
              child: Text(bn ? 'অ্যালার্ম চ্যালেঞ্জ' : 'Alarm Voice Challenge'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('a11y_voice_input'),
                controller: _commandController,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(
                  hintText: bn
                      ? 'কমান্ড লিখুন (যেমন: কাজ যোগ করো পানি পান)'
                      : 'Typed fallback (e.g. add task drink water)',
                ),
                onSubmitted: _runCommand,
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () => _runCommand(_commandController.text),
              child: Text(bn ? 'চালান' : 'Run'),
            ),
          ],
        ),
        if (_activeChallenge != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface1,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: lime, width: borderWidth),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bn ? _activeChallenge!.promptBn : _activeChallenge!.promptEn,
                  style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _challengeAnswerController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          hintText: bn ? 'উত্তর লিখুন বা বলুন' : 'Say or type answer',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _verifyChallenge,
                      child: Text(bn ? 'যাচাই' : 'Verify'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        if (_lastTranscript.isNotEmpty) ...[
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: Container(
              key: const ValueKey('a11y_spoken_confirmation'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface2,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _lastSucceeded ? lime : AppColors.errorRed,
                  width: borderWidth,
                ),
              ),
              child: Text(
                _lastTranscript,
                style: TextStyle(
                  color: _lastSucceeded ? AppColors.textPrimary : AppColors.errorRed,
                  fontSize: 13,
                  height: _settings.lineHeightMultiplier,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDeafAlarmsTab(
    bool bn,
    Color lime,
    Color border,
    double borderWidth,
    Color secondary,
  ) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SwitchListTile(
          key: const ValueKey('a11y_deaf_alarm_switch'),
          activeThumbColor: lime,
          title: Text(bn ? 'বধির / শ্রবণপ্রতিবন্ধী অ্যালার্ম মোড' : 'Deaf / Hard-of-Hearing Alarms'),
          subtitle: Text(
            bn
                ? 'শুধু শব্দের ওপর নির্ভর না করে কম্পন ও ভিজ্যুয়াল পালস ব্যবহার করে'
                : 'No information by sound alone: pairs vibration & visual pulse',
          ),
          value: _settings.deafFriendlyAlarms,
          onChanged: (v) => _update(_settings.copyWith(deafFriendlyAlarms: v)),
        ),
        SwitchListTile(
          activeThumbColor: lime,
          title: Text(bn ? 'বড় ভিজ্যুয়াল পালস' : 'Large Visual Pulse'),
          value: _settings.alarmVisualPulse,
          onChanged: (v) => _update(_settings.copyWith(alarmVisualPulse: v)),
        ),
        SwitchListTile(
          activeThumbColor: lime,
          title: Text(bn ? 'ফ্ল্যাশলাইট ব্লিঙ্ক' : 'Flashlight Blink'),
          subtitle: Text(
            bn
                ? 'নেটিভ ক্যামেরা টর্চ প্লাগইন এখনও যুক্ত হয়নি'
                : 'Native Android camera torch hook not wired yet',
          ),
          value: _settings.alarmFlashlightBlink,
          onChanged: (v) => _update(_settings.copyWith(alarmFlashlightBlink: v)),
        ),
        const SizedBox(height: 12),
        Text(
          bn ? 'কম্পন প্যাটার্ন' : 'Strong Vibration Pattern',
          style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final pattern in AlarmVibrationPattern.values)
              ChoiceChip(
                label: Text(pattern.label(isBangla: bn)),
                selected: _settings.alarmVibrationPattern == pattern,
                selectedColor: lime,
                backgroundColor: AppColors.surface2,
                labelStyle: TextStyle(
                  color: _settings.alarmVibrationPattern == pattern
                      ? AppColors.textOnLime
                      : AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
                onSelected: (_) =>
                    _update(_settings.copyWith(alarmVibrationPattern: pattern)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Pattern timings (ms): ${_settings.alarmVibrationPattern.patternMs.join(", ")}',
          style: TextStyle(color: secondary, fontSize: 11),
        ),
        const SizedBox(height: 16),
        if (_settings.alarmVisualPulse)
          VisualAlarmPulse(
            label: bn ? 'সকালের ওয়েক কোয়েস্ট (প্রিভিউ)' : 'Morning Wake Quest (Preview)',
            timeFormatted: '06:30 AM',
            vibrationPattern: _settings.alarmVibrationPattern,
            reducedMotion: _settings.reducedMotion,
            highContrast: _settings.highContrast,
            isBangla: bn,
          ),
      ],
    );
  }
}
