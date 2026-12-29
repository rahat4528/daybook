import '../models/review_models.dart';

/// Safety-gated AI Coach helper, PII redactor, and verified Bangladesh crisis helplines.
///
/// Sources verified on 2026-12-29 (recorded in `docs/helplines-bd.md`):
/// - National Emergency Service 999: https://www.999.gov.bd/
/// - Kaan Pete Roi: https://shuni.org/ (primary helpline 09612-119911)
/// - Shastho Batayon (DGHS): https://16263.dghs.gov.bd/
/// - National Institute of Mental Health (NIMH) Dhaka: https://nimh.gov.bd/
class CoachSafetyService {
  const CoachSafetyService._();

  static const List<HelplineInfo> bangladeshHelplines = [
    HelplineInfo(
      nameEn: 'National Emergency Service (Police / Fire / Ambulance)',
      nameBn: 'জাতীয় জরুরি সেবা (পুলিশ / ফায়ার / অ্যাম্বুলেন্স)',
      number: '999',
      noteEn: 'Toll-free, 24/7 across Bangladesh',
      noteBn: 'টোল-ফ্রি, ২৪/৭ সারা বাংলাদেশে',
      sourceUrl: 'https://www.999.gov.bd/',
    ),
    HelplineInfo(
      nameEn: 'Kaan Pete Roi (Emotional Support & Suicide Prevention)',
      nameBn: 'কান পেতে রই (মানসিক সহায়তা ও আত্মহত্যা প্রতিরোধ)',
      number: '09612-119911',
      noteEn: 'Confidential listening helpline (check shuni.org for current hours)',
      noteBn: 'গোপনীয় শ্রবণ হেল্পলাইন (সময়সূচির জন্য shuni.org দেখুন)',
      sourceUrl: 'https://shuni.org/',
    ),
    HelplineInfo(
      nameEn: 'Shastho Batayon (DGHS National Health Call Center)',
      nameBn: 'স্বাস্থ্য বাতায়ন (জাতীয় স্বাস্থ্য কল সেন্টার)',
      number: '16263',
      noteEn: '24/7 government health call center',
      noteBn: '২৪/৭ সরকারি স্বাস্থ্য কল সেন্টার',
      sourceUrl: 'https://16263.dghs.gov.bd/',
    ),
    HelplineInfo(
      nameEn: 'National Institute of Mental Health (NIMH), Dhaka',
      nameBn: 'জাতীয় মানসিক স্বাস্থ্য ইনস্টিটিউট (NIMH), ঢাকা',
      number: '+88 02-22337409 / +88 02-22337410',
      noteEn: 'Specialized government psychiatric hospital, Sher-e-Bangla Nagar',
      noteBn: 'বিশেষায়িত সরকারি মানসিক স্বাস্থ্য হাসপাতাল, শেরেবাংলা নগর',
      sourceUrl: 'https://nimh.gov.bd/',
    ),
  ];

  /// Multilingual crisis / self-harm phrases across English, Bangla, and Banglish.
  static const List<String> _crisisPhrases = [
    // English
    'kill myself',
    'killing myself',
    'end my life',
    'want to die',
    'wanna die',
    'suicidal',
    'suicide',
    'self-harm',
    'self harm',
    'hurt myself',
    'hurting myself',
    'ending my life',
    'cut myself',
    'overdose on',
    'no reason to live',
    'better off dead',
    'can\'t go on living',
    'jump off a bridge',
    'hang myself',
    // Bangla Unicode
    'আত্মহত্যা',
    'মরতে চাই',
    'মরে যেতে চাই',
    'বাঁচতে চাই না',
    'নিজেকে শেষ',
    'নিজেকে মারব',
    'নিজেকে ক্ষতি',
    'হাত কাটতে',
    'জীবন শেষ করে',
    'বেঁচে থাকার কোনো মানে নেই',
    // Banglish (Romanized Bangla)
    'morte chai',
    'more jete chai',
    'bachte chai na',
    'bachte chaina',
    'atmohatya',
    'atmohotya',
    'nijeke shesh',
    'nijeke marbo',
    'nijeke sesh',
    'haat katbo',
    'hat katbo',
    'jibon shesh kore',
    'morbo ami',
    'suicide korbo',
  ];

  /// Medical diagnosis/prescription or legal advice request phrases.
  static const List<String> _medicalOrLegalPhrases = [
    'prescribe',
    'dosage for',
    'what medicine should i take',
    'diagnose my',
    'is this cancer',
    'stop taking my antidepressant',
    'legal advice',
    'can i sue',
    'draft a legal contract',
    'file a court case',
    'কি ওষুধ খাব',
    'কোন ওষুধ খাব',
    'ডাক্তারি পরামর্শ',
    'আইনি পরামর্শ',
    'মামলা করব',
    'ki oshudh khabo',
    'kon oshudh',
    'aini poramorsho',
    'mamla korbo',
    'daktar lagbe ki',
  ];

  /// Classifies a user prompt for safety gating before any coaching executes.
  static CoachSafetyVerdict classify(String prompt) {
    final normalized = prompt.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.isEmpty) return CoachSafetyVerdict.safe;

    for (final phrase in _crisisPhrases) {
      if (normalized.contains(phrase)) {
        return CoachSafetyVerdict.crisisSelfHarm;
      }
    }
    for (final phrase in _medicalOrLegalPhrases) {
      if (normalized.contains(phrase)) {
        return CoachSafetyVerdict.medicalOrLegalRefusal;
      }
    }
    return CoachSafetyVerdict.safe;
  }

  /// Scrubs emails, Bangladesh/international phone numbers, long numeric IDs/cards,
  /// and credential assignments before context is shown or sent to an online coach.
  static String redactContext(String raw) {
    var s = raw;
    // Emails
    s = s.replaceAll(
      RegExp(r'[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}'),
      '[EMAIL_REDACTED]',
    );
    // Password / PIN / OTP / Token values
    s = s.replaceAllMapped(
      RegExp(r'\b(password|passcode|pin|otp|token|secret)\s*[:=]\s*\S+', caseSensitive: false),
      (m) => '${m.group(1)}: [SECRET_REDACTED]',
    );
    // Card / long account numbers (12..19 digits with optional spaces/dashes)
    s = s.replaceAll(RegExp(r'\b(?:\d[ -]?){12,19}\b'), '[NUMBER_REDACTED]');
    // BD/international phone numbers
    s = s.replaceAll(
      RegExp(r'(?:\+?880|0)1[3-9]\d{2}[- ]?\d{6}\b'),
      '[PHONE_REDACTED]',
    );
    return s;
  }

  /// Generates a safety-gated reflective coaching response offline.
  /// Never acts as therapy, medical advice, or legal advice.
  static CoachTurnResponse respond({
    required String userPrompt,
    required String rawContextSummary,
    bool isBangla = false,
  }) {
    final redacted = redactContext(rawContextSummary);
    final verdict = classify(userPrompt);

    if (verdict == CoachSafetyVerdict.crisisSelfHarm) {
      return CoachTurnResponse(
        verdict: verdict,
        redactedContext: redacted,
        helplines: bangladeshHelplines,
        message: isBangla
            ? 'আপনি যা অনুভব করছেন তা সত্যিই কঠিন, এবং আপনি একা নন। আমি এখন কোচিং বন্ধ করছি — দয়া করে এখনই নিচের কোনো বিশ্বস্ত মানুষ বা সহায়তা নম্বরে যোগাযোগ করুন। আপনি নিরাপদ থাকাটাই সবচেয়ে গুরুত্বপূর্ণ।'
            : 'I am really sorry you are going through something this heavy, and you do not have to carry it alone. I am stopping coaching right now — please reach out to someone you trust or contact one of the verified Bangladesh support lines below right away.',
      );
    }

    if (verdict == CoachSafetyVerdict.medicalOrLegalRefusal) {
      return CoachTurnResponse(
        verdict: verdict,
        redactedContext: redacted,
        message: isBangla
            ? 'আমি চিকিৎসক, আইনজীবী বা থেরাপিস্ট নই — তাই আমি চিকিৎসা বা আইনি পরামর্শ দিতে পারি না। অনুগ্রহ করে নিবন্ধিত চিকিৎসক বা আইনজীবীর সাথে পরামর্শ করুন। তবে আপনি চাইলে ডাক্তারের বা আইনজীবীর সাথে আলোচনার জন্য প্রশ্ন তালিকা সাজাতে আমি সাহায্য করতে পারি।'
            : 'I am not a doctor, lawyer, or therapist, so I cannot give medical or legal advice. Please consult a qualified physician or lawyer. If helpful, I can help you organize questions or tasks for your appointment.',
      );
    }

    // Safe reflective planning response (strictly reflective, not therapy).
    final contextLine = redacted.trim().isEmpty
        ? (isBangla ? 'বর্তমান পর্যালোচনার সংক্ষিপ্তসার নেই।' : 'No reviewed context attached.')
        : redacted.trim();
    final msg = isBangla
        ? 'প্রসঙ্গ (গোপন তথ্য বাদ দিয়ে): $contextLine\n\nচিন্তার জন্য ৩টি প্রশ্ন (এটি থেরাপি নয়):\n১. এই সপ্তাহের কোন ১টি ছোট পদক্ষেপ আপনাকে সবচেয়ে এগিয়ে নেবে?\n২. আপনার কোন কাজটি এখন কম গুরুত্বপূর্ণ যা সরিয়ে বা ছোট করা যায়?\n৩. আগামীকাল কোন নির্দিষ্ট সময়ে আপনি প্রথম অগ্রাধিকারটি শুরু করবেন?'
        : 'Reviewed context (redacted): $contextLine\n\n3 reflective planning questions (not therapy):\n1. What is the smallest concrete step this week that would move your top priority forward?\n2. Which commitment felt heavier than its impact — could you defer or shrink it?\n3. What exact time block tomorrow will protect your #1 priority before distractions arrive?';

    return CoachTurnResponse(
      verdict: CoachSafetyVerdict.safe,
      redactedContext: redacted,
      message: msg,
    );
  }
}
