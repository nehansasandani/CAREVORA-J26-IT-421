import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/app_config.dart';
import '../domain/loneliness_intervention_models.dart';
import 'loneliness_assessment_service.dart';

/// Dual-Role Personalized Loneliness Intervention & Activity Management Service.
///
/// Connects to `/api/loneliness-interventions/**` on the Spring Boot backend with
/// an offline-resilient `SharedPreferences` local fallback that evaluates the exact
/// same explainable, read-only rules without ever mutating loneliness assessment scores.
class LonelinessInterventionService {
  static String get baseUrl => AppConfig.backendBaseUrl;

  static const String _localScheduledPrefix =
      'carevora_loneliness_scheduled_v1_';
  static const String _localPrefsPrefix = 'carevora_loneliness_prefs_v1_';
  static const String _localSummaryPrefix =
      'carevora_loneliness_daily_summary_v1_';

  /// Built-in 12-item bilingual catalogue matching `LonelinessActivityCatalogInitializer.java` 1:1.
  static const List<CaregiverActivityCatalogItem> defaultCatalogue = [
    CaregiverActivityCatalogItem(
      id: 1,
      code: 'SOCIAL_BOARD_GAME',
      domain: LonelinessActivityDomain.socialInteraction,
      titleEn: 'Play a Friendly Board or Memory Game Together',
      titleSi: 'මිතුරෙකු සමඟ සතුටින් ක්‍රීඩාවක නිරත වන්න',
      elderDescriptionEn: 'Enjoy a relaxed board game or memory match with another resident at a comfortable pace.',
      elderDescriptionSi: 'තවත් නේවාසික මිතුරෙකු සමඟ සැහැල්ලුවෙන් කැරම්, දාම් හෝ මතක ක්‍රීඩාවක නිරත වන්න.',
      caregiverGuidanceEn: 'Pair with a compatible peer in a quiet seating area; keep competition light and enjoyable.',
      caregiverGuidanceSi: 'ගැළපෙන මිතුරෙකු සමඟ සන්සුන් ස්ථානයක සුහද ක්‍රීඩාවක් සඳහා පහසුකම් සලසන්න.',
      defaultDurationMinutes: 25,
      suitableRiskTiers: 'LOW,MODERATE',
      requiresCompanionOrStaff: true,
      iconKey: 'games',
      imageAssetPath: 'assets/images/loneliness/social_connection.jpg',
      inAppRoute: '/dashboard/memory-games',
    ),
    CaregiverActivityCatalogItem(
      id: 2,
      code: 'SOCIAL_GROUP_TEA',
      domain: LonelinessActivityDomain.socialInteraction,
      titleEn: 'Join Small Group Tea & Circle Activity',
      titleSi: 'සුහද තේ හමුවට හෝ කණ්ඩායම් ක්‍රියාකාරකමට එක්වන්න',
      elderDescriptionEn: 'Share a warm cup of tea and light conversation in the common lounge.',
      elderDescriptionSi:
          'පොදු විවේකාගාරයේ තේ පානය කරමින් සුහද කණ්ඩායම් කතාබහකට එක්වන්න.',
      caregiverGuidanceEn: 'Introduce the resident warmly into a small 3-4 person table rather than a noisy crowd.',
      caregiverGuidanceSi:
          'වැඩි කලබලයක් නැති 3-4 දෙනෙකුගේ කුඩා මේසයකට සුහදව සම්බන්ධ කරන්න.',
      defaultDurationMinutes: 30,
      suitableRiskTiers: 'LOW,MODERATE',
      requiresCompanionOrStaff: true,
      iconKey: 'group',
      imageAssetPath: 'assets/images/loneliness/care_home_common_area.jpg',
    ),
    CaregiverActivityCatalogItem(
      id: 3,
      code: 'SOCIAL_PEER_CHAT',
      domain: LonelinessActivityDomain.socialInteraction,
      titleEn: 'Warm Conversation with Another Resident',
      titleSi: 'තවත් නේවාසික මිතුරෙකු සමඟ සුහද කතාබහක්',
      elderDescriptionEn: 'Spend a pleasant moment chatting with a neighbour on the veranda or garden bench.',
      elderDescriptionSi:
          'වැරැන්ඩාවේ හෝ උද්‍යානයේ හිඳගෙන මිතුරෙකු සමඟ සුහදව කතාබහ කරන්න.',
      caregiverGuidanceEn: 'Seat near a familiar peer who shares common background or interests.',
      caregiverGuidanceSi: 'සමාන රුචිකත්වයන් ඇති හුරුපුරුදු නේවාසිකයෙකු සමඟ කතාබහකට අවස්ථාව සලසන්න.',
      defaultDurationMinutes: 20,
      suitableRiskTiers: 'LOW,MODERATE,HIGH',
      requiresCompanionOrStaff: true,
      iconKey: 'companion',
      imageAssetPath: 'assets/images/recommendations/companion.jpg',
    ),
    CaregiverActivityCatalogItem(
      id: 4,
      code: 'SOCIAL_CAREGIVER_COMPANIONSHIP',
      domain: LonelinessActivityDomain.socialInteraction,
      titleEn: 'Spend Quality 1-on-1 Time with Your Caregiver',
      titleSi: 'ඔබගේ භාරකරු සමඟ නිදහසේ සුහද කතාබහක්',
      elderDescriptionEn: 'Enjoy unhurried, caring conversation and companionship with your caregiver.',
      elderDescriptionSi:
          'ඔබගේ භාරකරු සමඟ සන්සුන්ව, හිතවත්ව කතාබහ කරමින් කාලය ගත කරන්න.',
      caregiverGuidanceEn: 'Priority 1-on-1 supportive presence: sit at eye level, listen empathetically without rushing, and follow care-home support procedures.',
      caregiverGuidanceSi: 'ප්‍රමුඛ 1-on-1 සත්කාර අවධානය: කලබලයකින් තොරව සාවධානව ඇහුම්කන් දී වැඩිහිටි නිවාසයේ සහාය පිළිවෙත් අනුගමනය කරන්න.',
      defaultDurationMinutes: 20,
      suitableRiskTiers: 'MODERATE,HIGH',
      requiresCompanionOrStaff: true,
      iconKey: 'caregiver',
      imageAssetPath: 'assets/images/loneliness/caregiver_welcome_hero.jpg',
    ),
    CaregiverActivityCatalogItem(
      id: 5,
      code: 'FAMILY_PHONE_CALL',
      domain: LonelinessActivityDomain.familyRelationships,
      titleEn: 'Make a Phone Call to a Family Member',
      titleSi: 'පවුලේ ආදරණීයයෙකුට දුරකථන ඇමතුමක් ගන්න',
      elderDescriptionEn: 'Call a loved one in your family to hear a familiar voice and share how your day is going.',
      elderDescriptionSi:
          'පවුලේ ආදරණීයයෙකුට කතා කර ඔවුන්ගේ කටහඬ අසමින් සතුට බෙදාගන්න.',
      caregiverGuidanceEn: 'Check guardian/family availability window and assist with dialling or audio volume if needed.',
      caregiverGuidanceSi: 'පවුලේ සාමාජිකයා සම්බන්ධ කරගත හැකි වේලාව බලා ඇමතුම ලබා ගැනීමට සහාය වන්න.',
      defaultDurationMinutes: 15,
      suitableRiskTiers: 'LOW,MODERATE,HIGH',
      requiresCompanionOrStaff: false,
      iconKey: 'phone',
      imageAssetPath: 'assets/images/recommendations/family_call.jpg',
      inAppRoute: '/dashboard/station-help',
    ),
    CaregiverActivityCatalogItem(
      id: 6,
      code: 'FAMILY_VIDEO_CALL',
      domain: LonelinessActivityDomain.familyRelationships,
      titleEn: 'Have a Warm Video Call with Loved Ones',
      titleSi: 'පවුලේ අය සමඟ වීඩියෝ ඇමතුමකින් සම්බන්ධ වන්න',
      elderDescriptionEn:
          'See smiling faces from home during a comfortable video call.',
      elderDescriptionSi:
          'වීඩියෝ ඇමතුමක් හරහා පවුලේ ආදරණීයයන් දැක බලා සතුටින් කතාබහ කරන්න.',
      caregiverGuidanceEn: 'Set up tablet stand in a quiet, well-lit corner and verify speaker clarity before connecting.',
      caregiverGuidanceSi: 'නිස්කලංක, හොඳ ආලෝකයක් ඇති තැනක වීඩියෝ ඇමතුම සකසා දී හඬ පැහැදිලි බව තහවුරු කරන්න.',
      defaultDurationMinutes: 20,
      suitableRiskTiers: 'MODERATE,HIGH',
      requiresCompanionOrStaff: true,
      iconKey: 'video',
      imageAssetPath: 'assets/images/recommendations/family_call.jpg',
      inAppRoute: '/dashboard/station-help',
    ),
    CaregiverActivityCatalogItem(
      id: 7,
      code: 'FAMILY_FRIEND_CALL',
      domain: LonelinessActivityDomain.familyRelationships,
      titleEn: 'Talk with a Dear Friend',
      titleSi: 'හිතවත් මිතුරෙකු සමඟ කතාබහ කරන්න',
      elderDescriptionEn: 'Reconnect with an old friend or close acquaintance for a cheerful chat.',
      elderDescriptionSi:
          'දිගුකාලීන මිතුරෙකු හෝ හිතවතෙකු සමඟ සුහදව කතාබහ කරන්න.',
      caregiverGuidanceEn: 'Assist with contact book lookup if requested while respecting privacy during the conversation.',
      caregiverGuidanceSi: 'අවශ්‍ය නම් දුරකථන අංකය සොයා දී පෞද්ගලිකත්වය සුරැකෙන ලෙස කතා කිරීමට ඉඩ සලසන්න.',
      defaultDurationMinutes: 15,
      suitableRiskTiers: 'LOW,MODERATE',
      requiresCompanionOrStaff: false,
      iconKey: 'friend',
      imageAssetPath: 'assets/images/recommendations/companion.jpg',
    ),
    CaregiverActivityCatalogItem(
      id: 8,
      code: 'FAMILY_SHARE_MEMORIES',
      domain: LonelinessActivityDomain.familyRelationships,
      titleEn: 'Share Favourite Memories & Life Stories',
      titleSi: 'සුන්දර අතීත මතකයන් සහ ජීවන අත්දැකීම් බෙදාගන්න',
      elderDescriptionEn: 'Look through cherished photos or share favourite stories from happy moments.',
      elderDescriptionSi: 'පැරණි ඡායාරූප බලමින් හෝ ඔබ කැමති සුන්දර අතීත මතකයන් කෙනෙකු සමඟ බෙදාගන්න.',
      caregiverGuidanceEn: 'Use open, appreciative prompts (hometown traditions, favourite celebrations, past craft/work) to affirm identity and belonging.',
      caregiverGuidanceSi: 'ගමේ සිරිත් විරිත්, ප්‍රියතම උත්සව හෝ වෘත්තීය අත්දැකීම් ගැන සුහදව විමසමින් වටිනාකම තහවුරු කරන්න.',
      defaultDurationMinutes: 25,
      suitableRiskTiers: 'MODERATE,HIGH',
      requiresCompanionOrStaff: true,
      iconKey: 'memories',
      imageAssetPath: 'assets/images/recommendations/hearing.jpg',
    ),
    CaregiverActivityCatalogItem(
      id: 9,
      code: 'PERSONAL_GARDENING',
      domain: LonelinessActivityDomain.personalEngagement,
      titleEn: 'Gentle Gardening & Caring for Plants',
      titleSi: 'මල් සහ ගස්වැල් රැකබලා ගැනීමේ උද්‍යාන කටයුතු',
      elderDescriptionEn: 'Water plants, touch fresh leaves, and enjoy peaceful outdoor sunshine in the garden.',
      elderDescriptionSi: 'උද්‍යානයේ මල් පැළවලට වතුර දමමින් උදෑසන හෝ සවස සන්සුන් පරිසරය විඳින්න.',
      caregiverGuidanceEn: 'Ensure safe footing, shade/hat if sunny, and raised planters for comfortable reach.',
      caregiverGuidanceSi: 'ආරක්ෂිත පාවහන් සහ සෙවණ සහිත පහසු උසකින් ඇති මල් පෝච්චි අසල කටයුතු කිරීමට සලසන්න.',
      defaultDurationMinutes: 25,
      suitableRiskTiers: 'LOW,MODERATE',
      requiresCompanionOrStaff: false,
      iconKey: 'garden',
      imageAssetPath: 'assets/images/recommendations/garden.jpg',
    ),
    CaregiverActivityCatalogItem(
      id: 10,
      code: 'PERSONAL_FAVOURITE_MUSIC',
      domain: LonelinessActivityDomain.personalEngagement,
      titleEn: 'Listen to Favourite Songs & Calming Melodies',
      titleSi: 'ඔබ කැමතිම ගීත සහ සන්සුන් සංගීතයට සවන් දෙන්න',
      elderDescriptionEn: 'Relax with classic songs, nature sounds, or soothing melodies in the Music Lounge.',
      elderDescriptionSi: 'සංගීත කාමරයේ ඔබ ප්‍රිය කරන පැරණි ගීත හෝ සන්සුන් නාද රටාවලට සවන් දෙන්න.',
      caregiverGuidanceEn: 'Offer comfortable seating and gentle volume; can also be enjoyed alongside a peer.',
      caregiverGuidanceSi: 'සුවපහසු අසුනක් සහ සුදුසු හඬ මට්ටමක් සකසා දෙන්න.',
      defaultDurationMinutes: 20,
      suitableRiskTiers: 'LOW,MODERATE,HIGH',
      requiresCompanionOrStaff: false,
      iconKey: 'music',
      imageAssetPath: 'assets/images/recommendations/music.jpg',
      inAppRoute: '/dashboard/elder-music',
    ),
    CaregiverActivityCatalogItem(
      id: 11,
      code: 'PERSONAL_DRAWING_PAINTING',
      domain: LonelinessActivityDomain.personalEngagement,
      titleEn: 'Drawing, Painting & Creative Expression',
      titleSi: 'චිත්‍ර ඇඳීම, වර්ණ ගැන්වීම සහ නිර්මාණශීලී කටයුතු',
      elderDescriptionEn: 'Create colourful drawings, mandalas, or gentle art pieces in the Creative Studio.',
      elderDescriptionSi: 'නිර්මාණ කාමරයේ නිදහසේ චිත්‍ර ඇඳීමෙන් හෝ වර්ණ ගැන්වීමෙන් සතුටක් ලබන්න.',
      caregiverGuidanceEn: 'Provide easy-grip brushes/pencils or launch the digital Creative Studio canvas.',
      caregiverGuidanceSi: 'පහසුවෙන් අල්ලාගත හැකි පැන්සල්/බුරුසු හෝ Creative Studio පිටුව ලබා දෙන්න.',
      defaultDurationMinutes: 25,
      suitableRiskTiers: 'LOW,MODERATE',
      requiresCompanionOrStaff: false,
      iconKey: 'creative',
      imageAssetPath: 'assets/images/recommendations/calm.jpg',
      inAppRoute: '/dashboard/elder-creative',
    ),
    CaregiverActivityCatalogItem(
      id: 12,
      code: 'PERSONAL_READING_JOY_GAMES',
      domain: LonelinessActivityDomain.personalEngagement,
      titleEn: 'Peaceful Reading or Uplifting Joy Games',
      titleSi: 'පොතපත කියවීම හෝ සිතට සතුට ගෙනෙන සැහැල්ලු ක්‍රීඩා',
      elderDescriptionEn: 'Read a comforting story or play a gentle wellness game at your own pace.',
      elderDescriptionSi: 'කියවීම් කාමරයේ කතාවක් කියවන්න හෝ සිතට සතුට ගෙනෙන සැහැල්ලු ක්‍රීඩාවක නිරත වන්න.',
      caregiverGuidanceEn: 'Suitable for calm self-directed engagement when resident prefers quiet personal time.',
      caregiverGuidanceSi: 'වැඩිහිටියා නිස්කලංක පෞද්ගලික විවේකයක් ප්‍රිය කරන අවස්ථාවලට වඩාත් සුදුසුය.',
      defaultDurationMinutes: 20,
      suitableRiskTiers: 'LOW,MODERATE',
      requiresCompanionOrStaff: false,
      iconKey: 'reading',
      imageAssetPath: 'assets/images/recommendations/peace.jpg',
      inAppRoute: '/dashboard/elder-reading',
    ),
  ];

  static Map<String, String> _headers(String? token) => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
  };

  static Map<String, dynamic>? _tryDecode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  // ===========================================================================
  // 1. ELDER-SCOPED METHODS (SANITIZED NON-CLINICAL DATA)
  // ===========================================================================

  static Future<ElderActivitiesFeed> fetchElderActivitiesFeed({
    required int residentId,
    String? dateKey,
    String? token,
    http.Client? client,
  }) async {
    final targetDate =
        dateKey ?? LonelinessAssessmentService.dateKeyFor(DateTime.now());

    if (token != null && token.isNotEmpty) {
      final httpClient = client ?? http.Client();
      try {
        final uri = Uri.parse(
          '$baseUrl/api/loneliness-interventions/elder/residents/$residentId/activities?date=$targetDate',
        );
        final res = await httpClient
            .get(uri, headers: _headers(token))
            .timeout(const Duration(seconds: 8));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final body = _tryDecode(res.body);
          if (body != null && body['data'] is Map) {
            return ElderActivitiesFeed.fromJson(
              Map<String, dynamic>.from(body['data'] as Map),
            );
          }
        }
      } catch (_) {
        // Offline / backend fallback
      } finally {
        if (client == null) httpClient.close();
      }
    }

    return _buildLocalElderFeed(residentId: residentId, dateKey: targetDate);
  }

  static Future<ElderScheduledActivityItem> elderChooseActivity({
    required int residentId,
    required int catalogActivityId,
    String? dateKey,
    LonelinessTimeSlot? slot,
    String? token,
    http.Client? client,
  }) async {
    final targetDate =
        dateKey ?? LonelinessAssessmentService.dateKeyFor(DateTime.now());
    final effectiveSlot =
        slot ?? LonelinessTimeSlotX.fromDateTime(DateTime.now());

    if (token != null && token.isNotEmpty) {
      final httpClient = client ?? http.Client();
      try {
        final uri = Uri.parse(
          '$baseUrl/api/loneliness-interventions/elder/residents/$residentId/activities/choose',
        );
        final res = await httpClient
            .post(
              uri,
              headers: _headers(token),
              body: jsonEncode({
                'catalogActivityId': catalogActivityId,
                'scheduledDate': targetDate,
                'timeSlot': effectiveSlot.apiValue,
              }),
            )
            .timeout(const Duration(seconds: 8));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final body = _tryDecode(res.body);
          if (body != null && body['data'] is Map) {
            return ElderScheduledActivityItem.fromJson(
              Map<String, dynamic>.from(body['data'] as Map),
            );
          }
        }
      } catch (_) {
      } finally {
        if (client == null) httpClient.close();
      }
    }

    final cat = defaultCatalogue.firstWhere(
      (c) => c.id == catalogActivityId,
      orElse: () => defaultCatalogue.first,
    );
    final all = List<CaregiverScheduledActivityItem>.from(
      await _loadLocalScheduled(residentId),
    );
    final newId = DateTime.now().millisecondsSinceEpoch % 100000000;
    final created = CaregiverScheduledActivityItem(
      id: newId,
      catalogActivityId: cat.id,
      activityCode: cat.code,
      domain: cat.domain,
      titleEn: cat.titleEn,
      titleSi: cat.titleSi,
      caregiverGuidanceEn: cat.caregiverGuidanceEn,
      caregiverGuidanceSi: cat.caregiverGuidanceSi,
      iconKey: cat.iconKey,
      imageAssetPath: cat.imageAssetPath,
      inAppRoute: cat.inAppRoute,
      scheduledDate: targetDate,
      timeSlot: effectiveSlot,
      plannedDurationMinutes: cat.defaultDurationMinutes,
      originType: 'ELDER_CHOSEN',
      elderFriendlyNote: 'Chosen by you for your day.',
      elderChoiceStatus: 'ACCEPTED',
      activityStatus: 'SCHEDULED',
    );
    all.add(created);
    await _saveLocalScheduled(residentId, all);
    return _toElderScheduledFromCaregiver(created, cat);
  }

  static Future<ElderScheduledActivityItem> elderRespondToActivity({
    required int residentId,
    required int scheduledId,
    required bool accept,
    String? optionalNote,
    String? token,
    http.Client? client,
  }) async {
    if (token != null && token.isNotEmpty) {
      final httpClient = client ?? http.Client();
      try {
        final uri = Uri.parse(
          '$baseUrl/api/loneliness-interventions/elder/residents/$residentId/activities/$scheduledId/respond',
        );
        final res = await httpClient
            .post(
              uri,
              headers: _headers(token),
              body: jsonEncode({
                'decision': accept ? 'ACCEPT' : 'DECLINE',
                if (optionalNote != null && optionalNote.trim().isNotEmpty)
                  'optionalNote': optionalNote.trim(),
              }),
            )
            .timeout(const Duration(seconds: 8));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final body = _tryDecode(res.body);
          if (body != null && body['data'] is Map) {
            return ElderScheduledActivityItem.fromJson(
              Map<String, dynamic>.from(body['data'] as Map),
            );
          }
        }
      } catch (_) {
      } finally {
        if (client == null) httpClient.close();
      }
    }

    final all = List<CaregiverScheduledActivityItem>.from(
      await _loadLocalScheduled(residentId),
    );
    final idx = all.indexWhere((s) => s.id == scheduledId);
    if (idx >= 0) {
      final old = all[idx];
      final updated = CaregiverScheduledActivityItem(
        id: old.id,
        recommendationId: old.recommendationId,
        catalogActivityId: old.catalogActivityId,
        activityCode: old.activityCode,
        domain: old.domain,
        titleEn: old.titleEn,
        titleSi: old.titleSi,
        caregiverGuidanceEn: old.caregiverGuidanceEn,
        caregiverGuidanceSi: old.caregiverGuidanceSi,
        iconKey: old.iconKey,
        imageAssetPath: old.imageAssetPath,
        inAppRoute: old.inAppRoute,
        scheduledDate: old.scheduledDate,
        timeSlot: old.timeSlot,
        plannedTimeLabel: old.plannedTimeLabel,
        plannedDurationMinutes: old.plannedDurationMinutes,
        originType: old.originType,
        caregiverInstructionNote: old.caregiverInstructionNote,
        elderFriendlyNote: old.elderFriendlyNote,
        elderChoiceStatus: accept ? 'ACCEPTED' : 'DECLINED',
        elderDeclinedNote: accept ? null : optionalNote?.trim(),
        activityStatus: accept
            ? (old.activityStatus == 'DECLINED'
                  ? 'SCHEDULED'
                  : old.activityStatus)
            : 'DECLINED',
        startedAt: old.startedAt,
        completedAt: old.completedAt,
        actualDurationMinutes: old.actualDurationMinutes,
        participationLevel: old.participationLevel,
        skippedReason: old.skippedReason,
        skippedReasonDetail: old.skippedReasonDetail,
        caregiverObservations: old.caregiverObservations,
        elderFeedbackOption: old.elderFeedbackOption,
        elderOptionalNote: old.elderOptionalNote,
        caregiverObservedResponse: old.caregiverObservedResponse,
      );
      all[idx] = updated;
      await _saveLocalScheduled(residentId, all);
      final cat = defaultCatalogue.firstWhere(
        (c) => c.id == updated.catalogActivityId,
        orElse: () => defaultCatalogue.first,
      );
      return _toElderScheduledFromCaregiver(updated, cat);
    }
    throw StateError('Scheduled activity not found.');
  }

  static Future<ElderScheduledActivityItem> elderUpdateActivityProgress({
    required int residentId,
    required int scheduledId,
    required bool complete,
    int? actualDurationMinutes,
    String? token,
    http.Client? client,
  }) async {
    if (token != null && token.isNotEmpty) {
      final httpClient = client ?? http.Client();
      try {
        final uri = Uri.parse(
          '$baseUrl/api/loneliness-interventions/elder/residents/$residentId/activities/$scheduledId/progress',
        );
        final res = await httpClient
            .post(
              uri,
              headers: _headers(token),
              body: jsonEncode({
                'action': complete ? 'COMPLETE' : 'START',
                'actualDurationMinutes': ?actualDurationMinutes,
              }),
            )
            .timeout(const Duration(seconds: 8));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final body = _tryDecode(res.body);
          if (body != null && body['data'] is Map) {
            return ElderScheduledActivityItem.fromJson(
              Map<String, dynamic>.from(body['data'] as Map),
            );
          }
        }
      } catch (_) {
      } finally {
        if (client == null) httpClient.close();
      }
    }

    final all = List<CaregiverScheduledActivityItem>.from(
      await _loadLocalScheduled(residentId),
    );
    final idx = all.indexWhere((s) => s.id == scheduledId);
    if (idx >= 0) {
      final old = all[idx];
      final nowIso = DateTime.now().toIso8601String();
      final updated = CaregiverScheduledActivityItem(
        id: old.id,
        recommendationId: old.recommendationId,
        catalogActivityId: old.catalogActivityId,
        activityCode: old.activityCode,
        domain: old.domain,
        titleEn: old.titleEn,
        titleSi: old.titleSi,
        caregiverGuidanceEn: old.caregiverGuidanceEn,
        caregiverGuidanceSi: old.caregiverGuidanceSi,
        iconKey: old.iconKey,
        imageAssetPath: old.imageAssetPath,
        inAppRoute: old.inAppRoute,
        scheduledDate: old.scheduledDate,
        timeSlot: old.timeSlot,
        plannedTimeLabel: old.plannedTimeLabel,
        plannedDurationMinutes: old.plannedDurationMinutes,
        originType: old.originType,
        caregiverInstructionNote: old.caregiverInstructionNote,
        elderFriendlyNote: old.elderFriendlyNote,
        elderChoiceStatus: 'ACCEPTED',
        elderDeclinedNote: old.elderDeclinedNote,
        activityStatus: complete ? 'COMPLETED' : 'IN_PROGRESS',
        startedAt: old.startedAt ?? nowIso,
        completedAt: complete ? nowIso : old.completedAt,
        actualDurationMinutes: complete
            ? (actualDurationMinutes ?? old.plannedDurationMinutes)
            : old.actualDurationMinutes,
        participationLevel: complete
            ? (old.participationLevel ?? 'FULL')
            : old.participationLevel,
        skippedReason: old.skippedReason,
        skippedReasonDetail: old.skippedReasonDetail,
        caregiverObservations: old.caregiverObservations,
        elderFeedbackOption: old.elderFeedbackOption,
        elderOptionalNote: old.elderOptionalNote,
        caregiverObservedResponse: old.caregiverObservedResponse,
      );
      all[idx] = updated;
      await _saveLocalScheduled(residentId, all);
      final cat = defaultCatalogue.firstWhere(
        (c) => c.id == updated.catalogActivityId,
        orElse: () => defaultCatalogue.first,
      );
      return _toElderScheduledFromCaregiver(updated, cat);
    }
    throw StateError('Scheduled activity not found.');
  }

  static Future<ElderScheduledActivityItem> elderSubmitFeedback({
    required int residentId,
    required int scheduledId,
    required ElderActivityFeedbackOption feedbackOption,
    String? optionalNote,
    String? token,
    http.Client? client,
  }) async {
    if (token != null && token.isNotEmpty) {
      final httpClient = client ?? http.Client();
      try {
        final uri = Uri.parse(
          '$baseUrl/api/loneliness-interventions/elder/residents/$residentId/activities/$scheduledId/feedback',
        );
        final res = await httpClient
            .post(
              uri,
              headers: _headers(token),
              body: jsonEncode({
                'feedbackOption': feedbackOption.apiValue,
                if (optionalNote != null && optionalNote.trim().isNotEmpty)
                  'optionalNote': optionalNote.trim(),
              }),
            )
            .timeout(const Duration(seconds: 8));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final body = _tryDecode(res.body);
          if (body != null && body['data'] is Map) {
            return ElderScheduledActivityItem.fromJson(
              Map<String, dynamic>.from(body['data'] as Map),
            );
          }
        }
      } catch (_) {
      } finally {
        if (client == null) httpClient.close();
      }
    }

    final all = List<CaregiverScheduledActivityItem>.from(
      await _loadLocalScheduled(residentId),
    );
    final idx = all.indexWhere((s) => s.id == scheduledId);
    if (idx >= 0) {
      final old = all[idx];
      final updated = CaregiverScheduledActivityItem(
        id: old.id,
        recommendationId: old.recommendationId,
        catalogActivityId: old.catalogActivityId,
        activityCode: old.activityCode,
        domain: old.domain,
        titleEn: old.titleEn,
        titleSi: old.titleSi,
        caregiverGuidanceEn: old.caregiverGuidanceEn,
        caregiverGuidanceSi: old.caregiverGuidanceSi,
        iconKey: old.iconKey,
        imageAssetPath: old.imageAssetPath,
        inAppRoute: old.inAppRoute,
        scheduledDate: old.scheduledDate,
        timeSlot: old.timeSlot,
        plannedTimeLabel: old.plannedTimeLabel,
        plannedDurationMinutes: old.plannedDurationMinutes,
        originType: old.originType,
        caregiverInstructionNote: old.caregiverInstructionNote,
        elderFriendlyNote: old.elderFriendlyNote,
        elderChoiceStatus: old.elderChoiceStatus,
        elderDeclinedNote: old.elderDeclinedNote,
        activityStatus: old.activityStatus,
        startedAt: old.startedAt,
        completedAt: old.completedAt,
        actualDurationMinutes: old.actualDurationMinutes,
        participationLevel: old.participationLevel,
        skippedReason: old.skippedReason,
        skippedReasonDetail: old.skippedReasonDetail,
        caregiverObservations: old.caregiverObservations,
        elderFeedbackOption: feedbackOption,
        elderOptionalNote: optionalNote?.trim(),
        caregiverObservedResponse: old.caregiverObservedResponse,
      );
      all[idx] = updated;
      await _saveLocalScheduled(residentId, all);
      final cat = defaultCatalogue.firstWhere(
        (c) => c.id == updated.catalogActivityId,
        orElse: () => defaultCatalogue.first,
      );
      return _toElderScheduledFromCaregiver(updated, cat);
    }
    throw StateError('Scheduled activity not found.');
  }

  static Future<void> elderSavePreference({
    required int residentId,
    required int catalogActivityId,
    required ActivityPreferenceLevel preferenceLevel,
    String preferredTimeSlot = 'ANY',
    String? token,
    http.Client? client,
  }) async {
    if (token != null && token.isNotEmpty) {
      final httpClient = client ?? http.Client();
      try {
        final uri = Uri.parse(
          '$baseUrl/api/loneliness-interventions/elder/residents/$residentId/preferences',
        );
        final res = await httpClient
            .put(
              uri,
              headers: _headers(token),
              body: jsonEncode({
                'catalogActivityId': catalogActivityId,
                'preferenceLevel': preferenceLevel.apiValue,
                'preferredTimeSlot': preferredTimeSlot,
              }),
            )
            .timeout(const Duration(seconds: 8));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          return;
        }
      } catch (_) {
      } finally {
        if (client == null) httpClient.close();
      }
    }

    await _upsertLocalPreference(
      residentId: residentId,
      catalogActivityId: catalogActivityId,
      preferenceLevel: preferenceLevel,
      preferredTimeSlot: preferredTimeSlot,
      source: 'ELDER_STATED',
    );
  }

  // ===========================================================================
  // 2. CAREGIVER / CLINICAL STAFF METHODS
  // ===========================================================================

  static Future<CaregiverInterventionHubData> fetchCaregiverHub({
    required int residentId,
    required String dateKey,
    ResidentLonelinessSummary? preloadedSummary,
    String? token,
    http.Client? client,
  }) async {
    if (token != null && token.isNotEmpty) {
      final httpClient = client ?? http.Client();
      try {
        final uri = Uri.parse(
          '$baseUrl/api/loneliness-interventions/caregiver/residents/$residentId/hub?date=$dateKey',
        );
        final res = await httpClient
            .get(uri, headers: _headers(token))
            .timeout(const Duration(seconds: 8));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final body = _tryDecode(res.body);
          if (body != null && body['data'] is Map) {
            return CaregiverInterventionHubData.fromJson(
              Map<String, dynamic>.from(body['data'] as Map),
            );
          }
        }
      } catch (_) {
      } finally {
        if (client == null) httpClient.close();
      }
    }

    final summary =
        preloadedSummary ??
        await LonelinessAssessmentService.fetchResidentSummary(
          residentId: residentId,
          token: token,
          referenceDate: DateTime.tryParse(dateKey),
        );
    return _buildLocalCaregiverHub(
      residentId: residentId,
      dateKey: dateKey,
      summary: summary,
    );
  }

  static Future<void> caregiverSavePreference({
    required int residentId,
    required int catalogActivityId,
    required ActivityPreferenceLevel preferenceLevel,
    String preferredTimeSlot = 'ANY',
    String? notes,
    String? token,
    http.Client? client,
  }) async {
    if (token != null && token.isNotEmpty) {
      final httpClient = client ?? http.Client();
      try {
        final uri = Uri.parse(
          '$baseUrl/api/loneliness-interventions/caregiver/residents/$residentId/preferences',
        );
        final res = await httpClient
            .put(
              uri,
              headers: _headers(token),
              body: jsonEncode({
                'catalogActivityId': catalogActivityId,
                'preferenceLevel': preferenceLevel.apiValue,
                'preferredTimeSlot': preferredTimeSlot,
                if (notes != null && notes.trim().isNotEmpty)
                  'notes': notes.trim(),
              }),
            )
            .timeout(const Duration(seconds: 8));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          return;
        }
      } catch (_) {
      } finally {
        if (client == null) httpClient.close();
      }
    }

    await _upsertLocalPreference(
      residentId: residentId,
      catalogActivityId: catalogActivityId,
      preferenceLevel: preferenceLevel,
      preferredTimeSlot: preferredTimeSlot,
      source: 'CAREGIVER_RECORDED',
      notes: notes,
    );
  }

  static Future<CaregiverScheduledActivityItem> caregiverScheduleActivity({
    required int residentId,
    int? recommendationId,
    required int catalogActivityId,
    required String scheduledDate,
    required LonelinessTimeSlot timeSlot,
    String? plannedTimeLabel,
    int? plannedDurationMinutes,
    String? caregiverInstructionNote,
    String? elderFriendlyNote,
    String? token,
    http.Client? client,
  }) async {
    if (token != null && token.isNotEmpty) {
      final httpClient = client ?? http.Client();
      try {
        final uri = Uri.parse(
          '$baseUrl/api/loneliness-interventions/caregiver/residents/$residentId/schedule',
        );
        final res = await httpClient
            .post(
              uri,
              headers: _headers(token),
              body: jsonEncode({
                if (recommendationId != null && recommendationId > 0)
                  'recommendationId': recommendationId,
                'catalogActivityId': catalogActivityId,
                'scheduledDate': scheduledDate,
                'timeSlot': timeSlot.apiValue,
                if (plannedTimeLabel != null &&
                    plannedTimeLabel.trim().isNotEmpty)
                  'plannedTimeLabel': plannedTimeLabel.trim(),
                'plannedDurationMinutes': ?plannedDurationMinutes,
                if (caregiverInstructionNote != null &&
                    caregiverInstructionNote.trim().isNotEmpty)
                  'caregiverInstructionNote': caregiverInstructionNote.trim(),
                if (elderFriendlyNote != null &&
                    elderFriendlyNote.trim().isNotEmpty)
                  'elderFriendlyNote': elderFriendlyNote.trim(),
              }),
            )
            .timeout(const Duration(seconds: 8));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final body = _tryDecode(res.body);
          if (body != null && body['data'] is Map) {
            return CaregiverScheduledActivityItem.fromJson(
              Map<String, dynamic>.from(body['data'] as Map),
            );
          }
        }
      } catch (_) {
      } finally {
        if (client == null) httpClient.close();
      }
    }

    final cat = defaultCatalogue.firstWhere(
      (c) => c.id == catalogActivityId,
      orElse: () => defaultCatalogue.first,
    );
    final all = List<CaregiverScheduledActivityItem>.from(
      await _loadLocalScheduled(residentId),
    );
    final todayKey = LonelinessAssessmentService.dateKeyFor(DateTime.now());
    final created = CaregiverScheduledActivityItem(
      id: DateTime.now().millisecondsSinceEpoch % 100000000,
      recommendationId: recommendationId,
      catalogActivityId: cat.id,
      activityCode: cat.code,
      domain: cat.domain,
      titleEn: cat.titleEn,
      titleSi: cat.titleSi,
      caregiverGuidanceEn: cat.caregiverGuidanceEn,
      caregiverGuidanceSi: cat.caregiverGuidanceSi,
      iconKey: cat.iconKey,
      imageAssetPath: cat.imageAssetPath,
      inAppRoute: cat.inAppRoute,
      scheduledDate: scheduledDate,
      timeSlot: timeSlot,
      plannedTimeLabel: plannedTimeLabel?.trim(),
      plannedDurationMinutes:
          plannedDurationMinutes ?? cat.defaultDurationMinutes,
      originType: scheduledDate.compareTo(todayKey) > 0
          ? 'NEXT_DAY_PLAN'
          : (recommendationId != null
                ? 'CAREGIVER_APPROVED'
                : 'CAREGIVER_ASSIGNED'),
      caregiverInstructionNote: caregiverInstructionNote?.trim(),
      elderFriendlyNote: elderFriendlyNote?.trim(),
      elderChoiceStatus: 'AWAITING_ELDER',
      activityStatus: 'SCHEDULED',
    );
    all.add(created);
    await _saveLocalScheduled(residentId, all);
    return created;
  }

  static Future<CaregiverScheduledActivityItem> caregiverRecordOutcome({
    required int residentId,
    required int scheduledId,
    required String activityStatus, // COMPLETED or SKIPPED
    int? actualDurationMinutes,
    String participationLevel = 'FULL',
    ActivitySkipReason? skippedReason,
    String? skippedReasonDetail,
    String? caregiverObservations,
    ElderActivityFeedbackOption? elderFeedbackOption,
    String? caregiverObservedResponse,
    String? token,
    http.Client? client,
  }) async {
    if (token != null && token.isNotEmpty) {
      final httpClient = client ?? http.Client();
      try {
        final uri = Uri.parse(
          '$baseUrl/api/loneliness-interventions/caregiver/residents/$residentId/activities/$scheduledId/outcome',
        );
        final res = await httpClient
            .post(
              uri,
              headers: _headers(token),
              body: jsonEncode({
                'activityStatus': activityStatus,
                'actualDurationMinutes': ?actualDurationMinutes,
                'participationLevel': participationLevel,
                if (skippedReason != null)
                  'skippedReasonCode': skippedReason.apiValue,
                if (skippedReasonDetail != null &&
                    skippedReasonDetail.trim().isNotEmpty)
                  'skippedReasonDetail': skippedReasonDetail.trim(),
                if (caregiverObservations != null &&
                    caregiverObservations.trim().isNotEmpty)
                  'caregiverObservations': caregiverObservations.trim(),
                if (elderFeedbackOption != null)
                  'elderFeedbackOption': elderFeedbackOption.apiValue,
                if (caregiverObservedResponse != null &&
                    caregiverObservedResponse.trim().isNotEmpty)
                  'caregiverObservedResponse': caregiverObservedResponse.trim(),
              }),
            )
            .timeout(const Duration(seconds: 8));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final body = _tryDecode(res.body);
          if (body != null && body['data'] is Map) {
            return CaregiverScheduledActivityItem.fromJson(
              Map<String, dynamic>.from(body['data'] as Map),
            );
          }
        }
      } catch (_) {
      } finally {
        if (client == null) httpClient.close();
      }
    }

    final all = List<CaregiverScheduledActivityItem>.from(
      await _loadLocalScheduled(residentId),
    );
    final idx = all.indexWhere((s) => s.id == scheduledId);
    if (idx >= 0) {
      final old = all[idx];
      final isComp = activityStatus == 'COMPLETED';
      final nowIso = DateTime.now().toIso8601String();
      final updated = CaregiverScheduledActivityItem(
        id: old.id,
        recommendationId: old.recommendationId,
        catalogActivityId: old.catalogActivityId,
        activityCode: old.activityCode,
        domain: old.domain,
        titleEn: old.titleEn,
        titleSi: old.titleSi,
        caregiverGuidanceEn: old.caregiverGuidanceEn,
        caregiverGuidanceSi: old.caregiverGuidanceSi,
        iconKey: old.iconKey,
        imageAssetPath: old.imageAssetPath,
        inAppRoute: old.inAppRoute,
        scheduledDate: old.scheduledDate,
        timeSlot: old.timeSlot,
        plannedTimeLabel: old.plannedTimeLabel,
        plannedDurationMinutes: old.plannedDurationMinutes,
        originType: old.originType,
        caregiverInstructionNote: old.caregiverInstructionNote,
        elderFriendlyNote: old.elderFriendlyNote,
        elderChoiceStatus: old.elderChoiceStatus,
        elderDeclinedNote: old.elderDeclinedNote,
        activityStatus: activityStatus,
        startedAt: old.startedAt ?? (isComp ? nowIso : null),
        completedAt: isComp ? nowIso : null,
        actualDurationMinutes: isComp
            ? (actualDurationMinutes ?? old.plannedDurationMinutes)
            : null,
        participationLevel: isComp ? participationLevel : 'NOT_PARTICIPATED',
        skippedReason: isComp ? null : skippedReason,
        skippedReasonDetail: isComp ? null : skippedReasonDetail?.trim(),
        caregiverObservations:
            caregiverObservations?.trim() ?? old.caregiverObservations,
        elderFeedbackOption: elderFeedbackOption ?? old.elderFeedbackOption,
        elderOptionalNote: old.elderOptionalNote,
        caregiverObservedResponse:
            caregiverObservedResponse?.trim() ?? old.caregiverObservedResponse,
      );
      all[idx] = updated;
      await _saveLocalScheduled(residentId, all);
      return updated;
    }
    throw StateError('Scheduled activity not found.');
  }

  static Future<void> caregiverSaveDailySummary({
    required int residentId,
    required String summaryDate,
    String? caregiverNotes,
    String? suggestedFollowUp,
    String? nextDayPlanNotes,
    List<int> nextDayCatalogActivityIds = const [],
    LonelinessTimeSlot nextDayDefaultSlot = LonelinessTimeSlot.morning,
    String? token,
    http.Client? client,
  }) async {
    if (token != null && token.isNotEmpty) {
      final httpClient = client ?? http.Client();
      try {
        final uri = Uri.parse(
          '$baseUrl/api/loneliness-interventions/caregiver/residents/$residentId/daily-summary',
        );
        final res = await httpClient
            .post(
              uri,
              headers: _headers(token),
              body: jsonEncode({
                'summaryDate': summaryDate,
                'caregiverNotes': caregiverNotes?.trim(),
                'suggestedFollowUp': suggestedFollowUp?.trim(),
                'nextDayPlanNotes': nextDayPlanNotes?.trim(),
                'nextDayCatalogActivityIds': nextDayCatalogActivityIds,
                'nextDayDefaultSlot': nextDayDefaultSlot.apiValue,
              }),
            )
            .timeout(const Duration(seconds: 8));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          return;
        }
      } catch (_) {
      } finally {
        if (client == null) httpClient.close();
      }
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_localSummaryPrefix${residentId}_$summaryDate',
      jsonEncode({
        'caregiverNotes': caregiverNotes?.trim(),
        'suggestedFollowUp': suggestedFollowUp?.trim(),
        'nextDayPlanNotes': nextDayPlanNotes?.trim(),
        'reviewedAt': DateTime.now().toIso8601String(),
      }),
    );

    if (nextDayCatalogActivityIds.isNotEmpty) {
      final parsed = DateTime.tryParse(summaryDate) ?? DateTime.now();
      final tomorrowKey = LonelinessAssessmentService.dateKeyFor(
        parsed.add(const Duration(days: 1)),
      );
      for (final catId in nextDayCatalogActivityIds) {
        await caregiverScheduleActivity(
          residentId: residentId,
          catalogActivityId: catId,
          scheduledDate: tomorrowKey,
          timeSlot: nextDayDefaultSlot,
          caregiverInstructionNote: nextDayPlanNotes,
        );
      }
    }
  }

  // ===========================================================================
  // 3. OFFLINE-RESILIENT EXPLAINABLE ENGINE (READ-ONLY ASSESSMENT INPUTS)
  // ===========================================================================

  static Future<ElderActivitiesFeed> _buildLocalElderFeed({
    required int residentId,
    required String dateKey,
  }) async {
    final scheduled = await _loadLocalScheduled(residentId);
    final prefs = await _loadLocalPreferences(residentId);
    final prefByCat = {
      for (final p in prefs) p.catalogActivityId: p.preferenceLevel,
    };

    final todayItems = scheduled
        .where(
          (s) =>
              s.scheduledDate == dateKey &&
              !s.isSkipped &&
              s.originType != 'ELDER_CHOSEN',
        )
        .map((s) {
          final cat = defaultCatalogue.firstWhere(
            (c) => c.id == s.catalogActivityId,
            orElse: () => defaultCatalogue.first,
          );
          return _toElderScheduledFromCaregiver(s, cat);
        })
        .toList();

    final completedHist = scheduled
        .where((s) => s.isCompleted && s.originType != 'ELDER_CHOSEN')
        .take(12)
        .map((s) {
          final cat = defaultCatalogue.firstWhere(
            (c) => c.id == s.catalogActivityId,
            orElse: () => defaultCatalogue.first,
          );
          return _toElderScheduledFromCaregiver(s, cat);
        })
        .toList();

    final elderCat = defaultCatalogue
        .map(
          (c) => ElderActivityCatalogItem(
            id: c.id,
            code: c.code,
            domain: c.domain,
            titleEn: c.titleEn,
            titleSi: c.titleSi,
            descriptionEn: c.elderDescriptionEn,
            descriptionSi: c.elderDescriptionSi,
            defaultDurationMinutes: c.defaultDurationMinutes,
            iconKey: c.iconKey,
            imageAssetPath: c.imageAssetPath,
            inAppRoute: c.inAppRoute,
            preferenceLevel: prefByCat[c.id],
          ),
        )
        .toList();

    return ElderActivitiesFeed(
      residentId: residentId,
      date: dateKey,
      encouragementEn: 'Choose any activity that feels comfortable and enjoyable for you today. Every choice is yours.',
      encouragementSi: 'අද ඔබට සතුටක් සහ පහසුවක් දැනෙන ඕනෑම ක්‍රියාකාරකමක් නිදහසේ තෝරාගන්න. තීරණය සම්පූර්ණයෙන්ම ඔබගේය.',
      todayActivities: todayItems,
      completedHistory: completedHist,
      catalogue: elderCat,
    );
  }

  static ElderScheduledActivityItem _toElderScheduledFromCaregiver(
    CaregiverScheduledActivityItem s,
    CaregiverActivityCatalogItem c,
  ) {
    return ElderScheduledActivityItem(
      id: s.id,
      catalogActivityId: c.id,
      activityCode: c.code,
      domain: c.domain,
      titleEn: c.titleEn,
      titleSi: c.titleSi,
      descriptionEn: c.elderDescriptionEn,
      descriptionSi: c.elderDescriptionSi,
      invitationEn: 'Enjoy this activity whenever you feel ready today.',
      invitationSi: 'අද ඔබට පහසු වේලාවක සතුටින් මෙම ක්‍රියාකාරකමට එක්වන්න.',
      friendlyNote: s.elderFriendlyNote,
      scheduledDate: s.scheduledDate,
      timeSlot: s.timeSlot,
      plannedTimeLabel: s.plannedTimeLabel,
      plannedDurationMinutes: s.plannedDurationMinutes,
      elderChoiceStatus: s.elderChoiceStatus,
      activityStatus: s.activityStatus,
      iconKey: c.iconKey,
      imageAssetPath: c.imageAssetPath,
      inAppRoute: c.inAppRoute,
      startedAt: s.startedAt,
      completedAt: s.completedAt,
      actualDurationMinutes: s.actualDurationMinutes,
      elderFeedbackOption: s.elderFeedbackOption,
      elderOptionalNote: s.elderOptionalNote,
    );
  }

  static String _classifySlot(int? score) {
    if (score == null) return 'PENDING';
    if (score >= 5) return 'HIGH';
    if (score >= 3) return 'MODERATE';
    return 'LOW';
  }

  static DailyLonelinessCheckInRecord? _findRecord(
    ResidentLonelinessSummary summary,
    String dateKey,
    LonelinessTimeSlot slot,
  ) {
    final todayRec = summary.todayCheckIns[slot];
    if (todayRec != null &&
        todayRec.checkInDate == dateKey &&
        todayRec.isCompleted) {
      return todayRec;
    }
    for (final r in summary.dailyCheckInHistory) {
      if (r.checkInDate == dateKey && r.timeSlot == slot && r.isCompleted) {
        return r;
      }
    }
    return null;
  }

  static Future<CaregiverInterventionHubData> _buildLocalCaregiverHub({
    required int residentId,
    required String dateKey,
    required ResidentLonelinessSummary summary,
  }) async {
    final morning = _findRecord(summary, dateKey, LonelinessTimeSlot.morning);
    final afternoon = _findRecord(
      summary,
      dateKey,
      LonelinessTimeSlot.afternoon,
    );
    final night = _findRecord(summary, dateKey, LonelinessTimeSlot.night);
    final ucla = summary.latestFormalUcla3;
    final hasUcla = ucla != null && ucla.isCompleted && ucla.rawScore != null;

    final completedSlots = [
      morning,
      afternoon,
      night,
    ].whereType<DailyLonelinessCheckInRecord>().toList();

    double? avgPct;
    String dailyTier = 'PENDING';
    if (completedSlots.isNotEmpty) {
      double sum = 0;
      for (final r in completedSlots) {
        sum += r.normalizedScore ?? (((r.totalScore ?? 0) / 6.0) * 100.0);
      }
      avgPct = double.parse((sum / completedSlots.length).toStringAsFixed(1));
      dailyTier = avgPct <= 35.0
          ? 'LOW'
          : (avgPct <= 65.0 ? 'MODERATE' : 'HIGH');
    }

    final uclaCat = hasUcla ? ucla.category : 'PENDING';
    final hasAnyValid = completedSlots.isNotEmpty || hasUcla;

    final allScheduled = await _loadLocalScheduled(residentId);
    final todayScheduled = allScheduled
        .where((s) => s.scheduledDate == dateKey)
        .toList();
    final parsedDate = DateTime.tryParse(dateKey) ?? DateTime.now();
    final tomorrowKey = LonelinessAssessmentService.dateKeyFor(
      parsedDate.add(const Duration(days: 1)),
    );
    final nextDayScheduled = allScheduled
        .where((s) => s.scheduledDate == tomorrowKey)
        .toList();
    final recentHist = allScheduled
        .where(
          (s) => s.scheduledDate != dateKey && s.scheduledDate != tomorrowKey,
        )
        .take(12)
        .toList();

    final prefs = await _loadLocalPreferences(residentId);
    final prefMap = {for (final p in prefs) p.catalogActivityId: p};
    final scheduledCatIdsToday = {
      for (final s in todayScheduled) s.catalogActivityId,
    };

    final recs = <CaregiverActivityRecommendationItem>[];
    if (hasAnyValid) {
      final activeRec = night ?? afternoon ?? morning;
      final activeSlot = activeRec?.timeSlot.apiValue ?? 'MORNING';
      final slotTier = activeRec != null
          ? _classifySlot(activeRec.totalScore)
          : (uclaCat == 'LONELY' ? 'MODERATE' : 'LOW');
      final elevatedUcla = uclaCat == 'LONELY';

      final candidates =
          <
            ({
              CaregiverActivityCatalogItem item,
              int pts,
              String prio,
              String ratEn,
              String ratSi,
            })
          >[];
      for (final item in defaultCatalogue) {
        final pref = prefMap[item.id];
        if (pref?.preferenceLevel == ActivityPreferenceLevel.prefersNot) {
          continue;
        }
        final declinedOrDislikedToday = todayScheduled.any(
          (s) =>
              s.catalogActivityId == item.id &&
              (s.isDeclinedByElder ||
                  s.elderFeedbackOption ==
                      ElderActivityFeedbackOption.didNotEnjoy),
        );
        if (declinedOrDislikedToday) continue;

        final tiers = item.suitableRiskTiers
            .split(',')
            .map((e) => e.trim())
            .toSet();
        final matches =
            tiers.contains(slotTier) ||
            (elevatedUcla && slotTier == 'LOW' && tiers.contains('MODERATE'));
        if (!matches) continue;

        int pts = 50;
        final reasonsEn = <String>[];
        final reasonsSi = <String>[];
        if (activeRec != null) {
          reasonsEn.add(
            '$activeSlot check-in recorded ${activeRec.totalScore}/6 ($slotTier risk)',
          );
          reasonsSi.add(
            '${activeRec.timeSlot.label(isSinhala: true)} පරීක්ෂාවේ ලකුණු ${activeRec.totalScore}/6',
          );
        }
        if (slotTier == 'HIGH' &&
            (item.code == 'SOCIAL_CAREGIVER_COMPANIONSHIP' ||
                item.code == 'FAMILY_VIDEO_CALL' ||
                item.code == 'FAMILY_PHONE_CALL')) {
          pts += 35;
          reasonsEn.add(
            'prioritizes immediate 1-on-1 companionship and supportive care',
          );
          reasonsSi.add('කඩිනම් 1-on-1 සුහද රැකවරණය සඳහා ප්‍රමුඛතාව දෙයි');
        } else if (slotTier == 'MODERATE' &&
            item.domain != LonelinessActivityDomain.personalEngagement) {
          pts += 20;
          reasonsEn.add('encourages gentle peer or family social connection');
          reasonsSi.add('සුහද සමාජ හෝ පවුලේ සබඳතා ගොඩනැගීමට උපකාරී වේ');
        } else if (slotTier == 'LOW' &&
            elevatedUcla &&
            item.domain != LonelinessActivityDomain.personalEngagement) {
          pts += 18;
          reasonsEn.add(
            'daily loneliness is low today, while recent Formal UCLA-3 (${ucla?.rawScore}/9) remains elevated — maintains supportive social touchpoint',
          );
          reasonsSi.add(
            'අද දෛනික තනිකම අවම වුවත් මෑත UCLA-3 අගය (${ucla?.rawScore}/9) ඉහළ මට්ටමක පවතින නිසා සුහද සමාජ සහාය පවත්වා ගනී',
          );
        } else {
          pts += 12;
          reasonsEn.add('supports enjoyable daily wellbeing routine');
          reasonsSi.add('සතුටුදායක දෛනික රටාව පවත්වා ගැනීමට උපකාරී වේ');
        }

        if (pref?.preferenceLevel == ActivityPreferenceLevel.enjoys) {
          pts += 30;
          reasonsEn.add("matches resident's recorded 'Enjoys' preference");
          reasonsSi.add("වැඩිහිටියා 'කැමතියි' ලෙස සටහන් කළ රුචිකත්වයට ගැළපේ");
        }

        final prio = slotTier == 'HIGH'
            ? 'PROMPT_ATTENTION'
            : (slotTier == 'MODERATE' || elevatedUcla
                  ? 'RECOMMENDED'
                  : 'ROUTINE');

        candidates.add((
          item: item,
          pts: pts,
          prio: prio,
          ratEn: 'Recommended because ${reasonsEn.join('; ')}.',
          ratSi: '${reasonsSi.join('; ')} නිසා නිර්දේශ කෙරේ.',
        ));
      }

      candidates.sort((a, b) => b.pts.compareTo(a.pts));
      for (final c in candidates.take(3)) {
        recs.add(
          CaregiverActivityRecommendationItem(
            id: c.item.id * 1000,
            catalogActivityId: c.item.id,
            activityCode: c.item.code,
            domain: c.item.domain,
            titleEn: c.item.titleEn,
            titleSi: c.item.titleSi,
            caregiverGuidanceEn: c.item.caregiverGuidanceEn,
            caregiverGuidanceSi: c.item.caregiverGuidanceSi,
            defaultDurationMinutes: c.item.defaultDurationMinutes,
            requiresCompanionOrStaff: c.item.requiresCompanionOrStaff,
            iconKey: c.item.iconKey,
            imageAssetPath: c.item.imageAssetPath,
            inAppRoute: c.item.inAppRoute,
            recommendationDate: dateKey,
            sourceTimeSlot: activeSlot,
            sourceDailyScore: activeRec?.totalScore,
            sourceDailyRiskTier: activeRec != null
                ? slotTier
                : 'CONTEXTUAL_UCLA3',
            contextualUcla3Category: uclaCat,
            priority: c.prio,
            caregiverRationaleEn: c.ratEn,
            caregiverRationaleSi: c.ratSi,
            elderInvitationEn:
                'Would you enjoy "${c.item.titleEn}" today? You are welcome to join at your own pace.',
            elderInvitationSi: 'අද "${c.item.titleSi}" සඳහා එක්වීමට ඔබ කැමතිද?',
            status: scheduledCatIdsToday.contains(c.item.id)
                ? 'APPROVED'
                : 'SUGGESTED',
            preferenceAlignment:
                prefMap[c.item.id]?.preferenceLevel.apiValue ?? 'UNRECORDED',
          ),
        );
      }
    }

    final savedSummaryMeta = await _loadLocalSummaryMeta(residentId, dateKey);
    final narrative = _buildLocalNonCausalNarrative(
      morning: morning,
      afternoon: afternoon,
      night: night,
      dailyTier: dailyTier,
      ucla: ucla,
      todayScheduled: todayScheduled,
    );

    final mTier = _classifySlot(morning?.totalScore);
    final aTier = _classifySlot(afternoon?.totalScore);
    final nTier = _classifySlot(night?.totalScore);

    final dailySummary = CaregiverDailyCareSummaryItem(
      residentId: residentId,
      summaryDate: dateKey,
      morningScore: morning?.totalScore,
      morningRiskTier: mTier,
      afternoonScore: afternoon?.totalScore,
      afternoonRiskTier: aTier,
      nightScore: night?.totalScore,
      nightRiskTier: nTier,
      dailyAvgPercent: avgPct,
      dailyRiskTier: dailyTier,
      dailyRiskPattern: 'Morning: $mTier -> Afternoon: $aTier -> Night: $nTier',
      ucla3RawScore: hasUcla ? ucla.rawScore : null,
      ucla3Category: uclaCat,
      activitiesRecommendedCount: recs.length,
      activitiesAcceptedCount: todayScheduled
          .where((s) => s.elderChoiceStatus == 'ACCEPTED')
          .length,
      activitiesDeclinedCount: todayScheduled
          .where((s) => s.isDeclinedByElder)
          .length,
      activitiesCompletedCount: todayScheduled
          .where((s) => s.isCompleted)
          .length,
      activitiesSkippedCount: todayScheduled.where((s) => s.isSkipped).length,
      observationalNarrativeEn: narrative.en,
      observationalNarrativeSi: narrative.si,
      caregiverNotes: savedSummaryMeta?['caregiverNotes']?.toString(),
      suggestedFollowUp: savedSummaryMeta?['suggestedFollowUp']?.toString(),
      nextDayPlanNotes: savedSummaryMeta?['nextDayPlanNotes']?.toString(),
      reviewedAt: savedSummaryMeta?['reviewedAt']?.toString(),
    );

    return CaregiverInterventionHubData(
      residentId: residentId,
      date: dateKey,
      recommendationReadiness: hasAnyValid
          ? 'READY'
          : 'INSUFFICIENT_ASSESSMENT_DATA',
      readinessMessageEn: hasAnyValid
          ? 'Recommendations generated read-only from recorded loneliness check-ins, contextual UCLA-3, and explicit resident preferences.'
          : 'Insufficient assessment data for automatic recommendations on this date. No check-in or Formal UCLA-3 is recorded yet — assign preferred activities manually or wait for check-in completion.',
      readinessMessageSi: hasAnyValid
          ? 'සටහන් වූ දෛනික තනිකම පරීක්ෂා, UCLA-3 සන්දර්භය සහ වැඩිහිටියාගේ කැමැත්ත මත පදනම්ව නිර්දේශ සකස් කර ඇත.'
          : 'ස්වයංක්‍රීය නිර්දේශ සඳහා ප්‍රමාණවත් ඇගයීම් දත්ත තවම නොමැත. පරීක්ෂාවක් සම්පූර්ණ වන තෙක් රැඳී සිටින්න හෝ වැඩිහිටියා කැමති ක්‍රියාකාරකමක් අතින් එක් කරන්න.',
      morningScore: morning?.totalScore,
      afternoonScore: afternoon?.totalScore,
      nightScore: night?.totalScore,
      dailyAvgPercent: avgPct,
      dailyRiskTier: dailyTier,
      latestUcla3RawScore: hasUcla ? ucla.rawScore : null,
      latestUcla3Category: uclaCat,
      recommendations: recs,
      scheduledActivities: todayScheduled,
      nextDayScheduledActivities: nextDayScheduled,
      recentHistory: recentHist,
      preferences: prefs,
      catalogue: defaultCatalogue,
      dailySummary: dailySummary,
    );
  }

  static ({String en, String si}) _buildLocalNonCausalNarrative({
    required DailyLonelinessCheckInRecord? morning,
    required DailyLonelinessCheckInRecord? afternoon,
    required DailyLonelinessCheckInRecord? night,
    required String dailyTier,
    required FormalUcla3Record? ucla,
    required List<CaregiverScheduledActivityItem> todayScheduled,
  }) {
    final completed = todayScheduled.where((s) => s.isCompleted).toList();
    String? phraseEn;
    String? phraseSi;
    for (final s in completed) {
      if (s.elderFeedbackOption ==
          ElderActivityFeedbackOption.feelMoreConnected) {
        phraseEn = 'feeling more connected';
        phraseSi = 'අන් අය සමඟ වැඩි සමීප බවක් දැනුණු බව';
        break;
      } else if (s.elderFeedbackOption ==
          ElderActivityFeedbackOption.enjoyedActivity) {
        phraseEn = 'enjoying the activity';
        phraseSi = 'ක්‍රියාකාරකමට කැමති වූ බව';
        break;
      } else if (s.elderFeedbackOption ==
          ElderActivityFeedbackOption.feelALittleBetter) {
        phraseEn = 'feeling a little better';
        phraseSi = 'සිතට පොඩි සහනයක් දැනුණු බව';
        break;
      }
    }

    final earlier = morning?.totalScore ?? afternoon?.totalScore;
    final later =
        night?.totalScore ?? (morning != null ? afternoon?.totalScore : null);

    if (phraseEn != null &&
        earlier != null &&
        later != null &&
        later < earlier) {
      return (
        en: 'The resident reported $phraseEn after the activity, and the subsequent assessment showed a lower loneliness score ($earlier/6 to $later/6). Note: Assessment scores and activity feedback are recorded as separate observational indicators without assuming direct causation.',
        si: 'ක්‍රියාකාරකමෙන් පසු වැඩිහිටියාට $phraseSi සඳහන් කළ අතර, ඊළඟ පරීක්ෂාවේදී අඩු තනිකම ලකුණක් ($earlier/6 සිට $later/6 දක්වා) වාර්තා විය. (සටහන: ඇගයීම් ලකුණු සහ ක්‍රියාකාරකම් ප්‍රතිචාර එකිනෙකින් ස්වාධීන නිරීක්ෂණ ලෙස සටහන් කෙරේ.)',
      );
    }

    if (ucla != null &&
        ucla.isCompleted &&
        ucla.category == 'LONELY' &&
        dailyTier == 'LOW') {
      return (
        en: 'Daily check-in loneliness is low today, while the latest Formal UCLA-3 indicator remains elevated (${ucla.rawScore}/9). Continue daily monitoring and gentle social support.',
        si: 'අද දෛනික තනිකම මට්ටම අවම වුවත්, නවතම විධිමත් UCLA-3 අගය (${ucla.rawScore}/9) ඉහළ මට්ටමක පවතී. දෛනික නිරීක්ෂණය සහ සුහද සමාජ සහාය දිගටම ලබා දෙන්න.',
      );
    }

    if (completed.isNotEmpty) {
      return (
        en: '${completed.length} scheduled activity session(s) completed on this date. Review resident feedback alongside Morning, Afternoon, and Night check-in scores separately when planning tomorrow\'s care.',
        si: 'මෙම දිනයේ සැලසුම් කළ ක්‍රියාකාරකම් ${completed.length}ක් සම්පූර්ණ කර ඇත. හෙට දවසේ සත්කාර සැලසුම් කිරීමේදී උදෑසන, දහවල්, රාත්‍රී ලකුණු සහ වැඩිහිටියාගේ ප්‍රතිචාර වෙන වෙනම සලකා බලන්න.',
      );
    }

    return (
      en: 'Assessment trajectory and activity participation outcomes are tracked separately to support compassionate daily care planning.',
      si: 'කරුණාබර දෛනික සත්කාර සැලසුම් කිරීම සඳහා තනිකම ඇගයීම් ප්‍රතිඵල සහ ක්‍රියාකාරකම් ප්‍රතිඵල වෙන වෙනම නිරීක්ෂණය කෙරේ.',
    );
  }

  static Future<List<CaregiverScheduledActivityItem>> _loadLocalScheduled(
    int residentId,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_localScheduledPrefix$residentId');
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map(
            (m) => CaregiverScheduledActivityItem.fromJson(
              Map<String, dynamic>.from(m),
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _saveLocalScheduled(
    int residentId,
    List<CaregiverScheduledActivityItem> list,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_localScheduledPrefix$residentId',
        jsonEncode(list.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  static Future<List<ResidentActivityPreferenceItem>> _loadLocalPreferences(
    int residentId,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_localPrefsPrefix$residentId');
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map(
            (m) => ResidentActivityPreferenceItem.fromJson(
              Map<String, dynamic>.from(m),
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _upsertLocalPreference({
    required int residentId,
    required int catalogActivityId,
    required ActivityPreferenceLevel preferenceLevel,
    required String preferredTimeSlot,
    required String source,
    String? notes,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = List<ResidentActivityPreferenceItem>.from(
        await _loadLocalPreferences(residentId),
      );
      existing.removeWhere((p) => p.catalogActivityId == catalogActivityId);
      final cat = defaultCatalogue.firstWhere(
        (c) => c.id == catalogActivityId,
        orElse: () => defaultCatalogue.first,
      );
      existing.insert(
        0,
        ResidentActivityPreferenceItem(
          id: catalogActivityId,
          catalogActivityId: catalogActivityId,
          activityCode: cat.code,
          domain: cat.domain,
          titleEn: cat.titleEn,
          titleSi: cat.titleSi,
          preferenceLevel: preferenceLevel,
          preferredTimeSlot: preferredTimeSlot,
          source: source,
          notes: notes?.trim(),
          updatedAt: DateTime.now().toIso8601String(),
        ),
      );
      await prefs.setString(
        '$_localPrefsPrefix$residentId',
        jsonEncode(existing.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> _loadLocalSummaryMeta(
    int residentId,
    String dateKey,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_localSummaryPrefix${residentId}_$dateKey');
      if (raw == null || raw.isEmpty) return null;
      return _tryDecode(raw);
    } catch (_) {
      return null;
    }
  }
}
