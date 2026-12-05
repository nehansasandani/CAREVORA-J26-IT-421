import 'tts_service.dart';

/// Time-of-day aware bilingual (English + Sinhala) welcome voice helper
/// triggered when a Caregiver signs in and lands on the Analytics Dashboard.
class CaregiverGreetingVoice {
  CaregiverGreetingVoice._();

  /// Short label for UI pills (e.g. "Good Morning" / "සුබ උදෑසනක්").
  static String shortGreetingLabel({
    required bool isSinhala,
    DateTime? now,
  }) {
    final hour = (now ?? DateTime.now()).hour;
    if (hour < 12) {
      return isSinhala ? 'සුබ උදෑසනක්' : 'Good Morning';
    } else if (hour < 17) {
      return isSinhala ? 'සුබ දහවලක්' : 'Good Afternoon';
    } else if (hour < 21) {
      return isSinhala ? 'සුබ සන්ධ්‍යාවක්' : 'Good Evening';
    } else {
      return isSinhala ? 'සුබ රාත්‍රියක්' : 'Good Evening';
    }
  }

  /// Builds the full spoken welcome message in English or Sinhala
  /// (without speaking the caregiver's name).
  static String buildGreetingText({
    String? userName,
    required bool isSinhala,
    DateTime? now,
  }) {
    final hour = (now ?? DateTime.now()).hour;

    if (isSinhala) {
      if (hour < 12) {
        return 'සුබ උදෑසනක්! කෙයාවෝරා ප්‍රගති පුවරුව වෙත සාදරයෙන් පිළිගනිමු. ඔබගේ නේවාසිකයින්ගේ සත්කාර කටයුතු සාර්ථකව සිදු කිරීමට සුබ පතමු.';
      } else if (hour < 17) {
        return 'සුබ දහවලක්! කෙයාවෝරා ප්‍රගති පුවරුව වෙත සාදරයෙන් පිළිගනිමු. ඔබගේ නේවාසිකයින්ගේ සුවතා තොරතුරු මෙහිදී බලාගන්න.';
      } else if (hour < 21) {
        return 'සුබ සන්ධ්‍යාවක්! කෙයාවෝරා ප්‍රගති පුවරුව වෙත සාදරයෙන් පිළිගනිමු. ඔබගේ නේවාසිකයින්ගේ සුවතා තොරතුරු මෙහිදී බලාගන්න.';
      } else {
        return 'සුබ රාත්‍රියක්! කෙයාවෝරා ප්‍රගති පුවරුව වෙත සාදරයෙන් පිළිගනිමු. සන්සුන් හා සාර්ථක රාත්‍රී සේවා මුරයකට සුබ පතමු.';
      }
    }

    if (hour < 12) {
      return 'Good morning! Welcome to Carevora Analytics Dashboard. Wishing you a wonderful day caring for your residents.';
    } else if (hour < 17) {
      return 'Good afternoon! Welcome to Carevora Analytics Dashboard. Here is the latest wellness overview of your residents.';
    } else if (hour < 21) {
      return 'Good evening! Welcome to Carevora Analytics Dashboard. Here is the latest wellness overview of your residents.';
    } else {
      return 'Good evening! Welcome to Carevora Analytics Dashboard. Wishing you a calm and smooth night shift.';
    }
  }

  /// Speaks the bilingual welcome greeting using Carevora's shared TtsService.
  static Future<void> speakWelcome({
    String? userName,
    required bool isSinhala,
    DateTime? now,
  }) async {
    try {
      final text = buildGreetingText(
        userName: userName,
        isSinhala: isSinhala,
        now: now,
      );
      await TtsService.instance.speak(text, isSinhala: isSinhala);
    } catch (_) {}
  }
}
