package com.carevora.config;

import com.carevora.entity.LonelinessActivityCatalogItem;
import com.carevora.repository.LonelinessActivityCatalogRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.boot.CommandLineRunner;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

import java.util.List;

/**
 * Idempotently seeds the bilingual CAREVORA Loneliness Intervention Activity
 * Catalogue across Social Interaction, Family & Relationships, and Personal Engagement.
 *
 * Uses existing registered local Flutter assets and leaves DataInitializer untouched.
 */
@Component
@RequiredArgsConstructor
@ConditionalOnProperty(
        name = "carevora.loneliness.interventions.enabled",
        havingValue = "true",
        matchIfMissing = true
)
public class LonelinessActivityCatalogInitializer implements CommandLineRunner {

    private final LonelinessActivityCatalogRepository catalogRepository;

    @Override
    public void run(String... args) {
        List<LonelinessActivityCatalogItem> defaults = defaultItems();
        for (LonelinessActivityCatalogItem item : defaults) {
            if (catalogRepository.findByCode(item.getCode()).isEmpty()) {
                catalogRepository.save(item);
            }
        }
    }

    public static List<LonelinessActivityCatalogItem> defaultItems() {
        return List.of(
                // 1. SOCIAL INTERACTION
                LonelinessActivityCatalogItem.builder()
                        .code("SOCIAL_BOARD_GAME")
                        .domain("SOCIAL_INTERACTION")
                        .titleEn("Play a Friendly Board or Memory Game Together")
                        .titleSi("මිතුරෙකු සමඟ සතුටින් ක්‍රීඩාවක නිරත වන්න")
                        .elderDescriptionEn("Enjoy a relaxed board game or memory match with another resident at a comfortable pace.")
                        .elderDescriptionSi("තවත් නේවාසික මිතුරෙකු සමඟ සැහැල්ලුවෙන් කැරම්, දාම් හෝ මතක ක්‍රීඩාවක නිරත වන්න.")
                        .caregiverGuidanceEn("Pair with a compatible peer in a quiet seating area; keep competition light and enjoyable.")
                        .caregiverGuidanceSi("ගැළපෙන මිතුරෙකු සමඟ සන්සුන් ස්ථානයක සුහද ක්‍රීඩාවක් සඳහා පහසුකම් සලසන්න.")
                        .defaultDurationMinutes(25)
                        .suitableRiskTiers("LOW,MODERATE")
                        .requiresCompanionOrStaff(true)
                        .iconKey("games")
                        .imageAssetPath("assets/images/loneliness/social_connection.jpg")
                        .inAppRoute("/dashboard/memory-games")
                        .active(true)
                        .build(),
                LonelinessActivityCatalogItem.builder()
                        .code("SOCIAL_GROUP_TEA")
                        .domain("SOCIAL_INTERACTION")
                        .titleEn("Join Small Group Tea & Circle Activity")
                        .titleSi("සුහද තේ හමුවට හෝ කණ්ඩායම් ක්‍රියාකාරකමට එක්වන්න")
                        .elderDescriptionEn("Share a warm cup of tea and light conversation in the common lounge.")
                        .elderDescriptionSi("පොදු විවේකාගාරයේ තේ පානය කරමින් සුහද කණ්ඩායම් කතාබහකට එක්වන්න.")
                        .caregiverGuidanceEn("Introduce the resident warmly into a small 3-4 person table rather than a noisy crowd.")
                        .caregiverGuidanceSi("වැඩි කලබලයක් නැති 3-4 දෙනෙකුගේ කුඩා මේසයකට සුහදව සම්බන්ධ කරන්න.")
                        .defaultDurationMinutes(30)
                        .suitableRiskTiers("LOW,MODERATE")
                        .requiresCompanionOrStaff(true)
                        .iconKey("group")
                        .imageAssetPath("assets/images/loneliness/care_home_common_area.jpg")
                        .active(true)
                        .build(),
                LonelinessActivityCatalogItem.builder()
                        .code("SOCIAL_PEER_CHAT")
                        .domain("SOCIAL_INTERACTION")
                        .titleEn("Warm Conversation with Another Resident")
                        .titleSi("තවත් නේවාසික මිතුරෙකු සමඟ සුහද කතාබහක්")
                        .elderDescriptionEn("Spend a pleasant moment chatting with a neighbour on the veranda or garden bench.")
                        .elderDescriptionSi("වැරැන්ඩාවේ හෝ උද්‍යානයේ හිඳගෙන මිතුරෙකු සමඟ සුහදව කතාබහ කරන්න.")
                        .caregiverGuidanceEn("Seat near a familiar peer who shares common background or interests.")
                        .caregiverGuidanceSi("සමාන රුචිකත්වයන් ඇති හුරුපුරුදු නේවාසිකයෙකු සමඟ කතාබහකට අවස්ථාව සලසන්න.")
                        .defaultDurationMinutes(20)
                        .suitableRiskTiers("LOW,MODERATE,HIGH")
                        .requiresCompanionOrStaff(true)
                        .iconKey("companion")
                        .imageAssetPath("assets/images/recommendations/companion.jpg")
                        .active(true)
                        .build(),
                LonelinessActivityCatalogItem.builder()
                        .code("SOCIAL_CAREGIVER_COMPANIONSHIP")
                        .domain("SOCIAL_INTERACTION")
                        .titleEn("Spend Quality 1-on-1 Time with Your Caregiver")
                        .titleSi("ඔබගේ භාරකරු සමඟ නිදහසේ සුහද කතාබහක්")
                        .elderDescriptionEn("Enjoy unhurried, caring conversation and companionship with your caregiver.")
                        .elderDescriptionSi("ඔබගේ භාරකරු සමඟ සන්සුන්ව, හිතවත්ව කතාබහ කරමින් කාලය ගත කරන්න.")
                        .caregiverGuidanceEn("Priority 1-on-1 supportive presence: sit at eye level, listen empathetically without rushing, and follow care-home support procedures.")
                        .caregiverGuidanceSi("ප්‍රමුඛ 1-on-1 සත්කාර අවධානය: කලබලයකින් තොරව සාවධානව ඇහුම්කන් දී වැඩිහිටි නිවාසයේ සහාය පිළිවෙත් අනුගමනය කරන්න.")
                        .defaultDurationMinutes(20)
                        .suitableRiskTiers("MODERATE,HIGH")
                        .requiresCompanionOrStaff(true)
                        .iconKey("caregiver")
                        .imageAssetPath("assets/images/loneliness/caregiver_welcome_hero.jpg")
                        .active(true)
                        .build(),

                // 2. FAMILY AND RELATIONSHIPS
                LonelinessActivityCatalogItem.builder()
                        .code("FAMILY_PHONE_CALL")
                        .domain("FAMILY_RELATIONSHIPS")
                        .titleEn("Make a Phone Call to a Family Member")
                        .titleSi("පවුලේ ආදරණීයයෙකුට දුරකථන ඇමතුමක් ගන්න")
                        .elderDescriptionEn("Call a loved one in your family to hear a familiar voice and share how your day is going.")
                        .elderDescriptionSi("පවුලේ ආදරණීයයෙකුට කතා කර ඔවුන්ගේ කටහඬ අසමින් සතුට බෙදාගන්න.")
                        .caregiverGuidanceEn("Check guardian/family availability window and assist with dialling or audio volume if needed.")
                        .caregiverGuidanceSi("පවුලේ සාමාජිකයා සම්බන්ධ කරගත හැකි වේලාව බලා ඇමතුම ලබා ගැනීමට සහාය වන්න.")
                        .defaultDurationMinutes(15)
                        .suitableRiskTiers("LOW,MODERATE,HIGH")
                        .requiresCompanionOrStaff(false)
                        .iconKey("phone")
                        .imageAssetPath("assets/images/recommendations/family_call.jpg")
                        .inAppRoute("/dashboard/station-help")
                        .active(true)
                        .build(),
                LonelinessActivityCatalogItem.builder()
                        .code("FAMILY_VIDEO_CALL")
                        .domain("FAMILY_RELATIONSHIPS")
                        .titleEn("Have a Warm Video Call with Loved Ones")
                        .titleSi("පවුලේ අය සමඟ වීඩියෝ ඇමතුමකින් සම්බන්ධ වන්න")
                        .elderDescriptionEn("See smiling faces from home during a comfortable video call.")
                        .elderDescriptionSi("වීඩියෝ ඇමතුමක් හරහා පවුලේ ආදරණීයයන් දැක බලා සතුටින් කතාබහ කරන්න.")
                        .caregiverGuidanceEn("Set up tablet stand in a quiet, well-lit corner and verify speaker clarity before connecting.")
                        .caregiverGuidanceSi("නිස්කලංක, හොඳ ආලෝකයක් ඇති තැනක වීඩියෝ ඇමතුම සකසා දී හඬ පැහැදිලි බව තහවුරු කරන්න.")
                        .defaultDurationMinutes(20)
                        .suitableRiskTiers("MODERATE,HIGH")
                        .requiresCompanionOrStaff(true)
                        .iconKey("video")
                        .imageAssetPath("assets/images/recommendations/family_call.jpg")
                        .inAppRoute("/dashboard/station-help")
                        .active(true)
                        .build(),
                LonelinessActivityCatalogItem.builder()
                        .code("FAMILY_FRIEND_CALL")
                        .domain("FAMILY_RELATIONSHIPS")
                        .titleEn("Talk with a Dear Friend")
                        .titleSi("හිතවත් මිතුරෙකු සමඟ කතාබහ කරන්න")
                        .elderDescriptionEn("Reconnect with an old friend or close acquaintance for a cheerful chat.")
                        .elderDescriptionSi("දිගුකාලීන මිතුරෙකු හෝ හිතවතෙකු සමඟ සුහදව කතාබහ කරන්න.")
                        .caregiverGuidanceEn("Assist with contact book lookup if requested while respecting privacy during the conversation.")
                        .caregiverGuidanceSi("අවශ්‍ය නම් දුරකථන අංකය සොයා දී පෞද්ගලිකත්වය සුරැකෙන ලෙස කතා කිරීමට ඉඩ සලසන්න.")
                        .defaultDurationMinutes(15)
                        .suitableRiskTiers("LOW,MODERATE")
                        .requiresCompanionOrStaff(false)
                        .iconKey("friend")
                        .imageAssetPath("assets/images/recommendations/companion.jpg")
                        .active(true)
                        .build(),
                LonelinessActivityCatalogItem.builder()
                        .code("FAMILY_SHARE_MEMORIES")
                        .domain("FAMILY_RELATIONSHIPS")
                        .titleEn("Share Favourite Memories & Life Stories")
                        .titleSi("සුන්දර අතීත මතකයන් සහ ජීවන අත්දැකීම් බෙදාගන්න")
                        .elderDescriptionEn("Look through cherished photos or share favourite stories from happy moments.")
                        .elderDescriptionSi("පැරණි ඡායාරූප බලමින් හෝ ඔබ කැමති සුන්දර අතීත මතකයන් කෙනෙකු සමඟ බෙදාගන්න.")
                        .caregiverGuidanceEn("Use open, appreciative prompts (hometown traditions, favourite celebrations, past craft/work) to affirm identity and belonging.")
                        .caregiverGuidanceSi("ගමේ සිරිත් විරිත්, ප්‍රියතම උත්සව හෝ වෘත්තීය අත්දැකීම් ගැන සුහදව විමසමින් වටිනාකම තහවුරු කරන්න.")
                        .defaultDurationMinutes(25)
                        .suitableRiskTiers("MODERATE,HIGH")
                        .requiresCompanionOrStaff(true)
                        .iconKey("memories")
                        .imageAssetPath("assets/images/recommendations/hearing.jpg")
                        .active(true)
                        .build(),

                // 3. PERSONAL ENGAGEMENT
                LonelinessActivityCatalogItem.builder()
                        .code("PERSONAL_GARDENING")
                        .domain("PERSONAL_ENGAGEMENT")
                        .titleEn("Gentle Gardening & Caring for Plants")
                        .titleSi("මල් සහ ගස්වැල් රැකබලා ගැනීමේ උද්‍යාන කටයුතු")
                        .elderDescriptionEn("Water plants, touch fresh leaves, and enjoy peaceful outdoor sunshine in the garden.")
                        .elderDescriptionSi("උද්‍යානයේ මල් පැළවලට වතුර දමමින් උදෑසන හෝ සවස සන්සුන් පරිසරය විඳින්න.")
                        .caregiverGuidanceEn("Ensure safe footing, shade/hat if sunny, and raised planters for comfortable reach.")
                        .caregiverGuidanceSi("ආරක්ෂිත පාවහන් සහ සෙවණ සහිත පහසු උසකින් ඇති මල් පෝච්චි අසල කටයුතු කිරීමට සලසන්න.")
                        .defaultDurationMinutes(25)
                        .suitableRiskTiers("LOW,MODERATE")
                        .requiresCompanionOrStaff(false)
                        .iconKey("garden")
                        .imageAssetPath("assets/images/recommendations/garden.jpg")
                        .active(true)
                        .build(),
                LonelinessActivityCatalogItem.builder()
                        .code("PERSONAL_FAVOURITE_MUSIC")
                        .domain("PERSONAL_ENGAGEMENT")
                        .titleEn("Listen to Favourite Songs & Calming Melodies")
                        .titleSi("ඔබ කැමතිම ගීත සහ සන්සුන් සංගීතයට සවන් දෙන්න")
                        .elderDescriptionEn("Relax with classic songs, nature sounds, or soothing melodies in the Music Lounge.")
                        .elderDescriptionSi("සංගීත කාමරයේ ඔබ ප්‍රිය කරන පැරණි ගීත හෝ සන්සුන් නාද රටාවලට සවන් දෙන්න.")
                        .caregiverGuidanceEn("Offer comfortable seating and gentle volume; can also be enjoyed alongside a peer.")
                        .caregiverGuidanceSi("සුවපහසු අසුනක් සහ සුදුසු හඬ මට්ටමක් සකසා දෙන්න.")
                        .defaultDurationMinutes(20)
                        .suitableRiskTiers("LOW,MODERATE,HIGH")
                        .requiresCompanionOrStaff(false)
                        .iconKey("music")
                        .imageAssetPath("assets/images/recommendations/music.jpg")
                        .inAppRoute("/dashboard/elder-music")
                        .active(true)
                        .build(),
                LonelinessActivityCatalogItem.builder()
                        .code("PERSONAL_DRAWING_PAINTING")
                        .domain("PERSONAL_ENGAGEMENT")
                        .titleEn("Drawing, Painting & Creative Expression")
                        .titleSi("චිත්‍ර ඇඳීම, වර්ණ ගැන්වීම සහ නිර්මාණශීලී කටයුතු")
                        .elderDescriptionEn("Create colourful drawings, mandalas, or gentle art pieces in the Creative Studio.")
                        .elderDescriptionSi("නිර්මාණ කාමරයේ නිදහසේ චිත්‍ර ඇඳීමෙන් හෝ වර්ණ ගැන්වීමෙන් සතුටක් ලබන්න.")
                        .caregiverGuidanceEn("Provide easy-grip brushes/pencils or launch the digital Creative Studio canvas.")
                        .caregiverGuidanceSi("පහසුවෙන් අල්ලාගත හැකි පැන්සල්/බුරුසු හෝ Creative Studio පිටුව ලබා දෙන්න.")
                        .defaultDurationMinutes(25)
                        .suitableRiskTiers("LOW,MODERATE")
                        .requiresCompanionOrStaff(false)
                        .iconKey("creative")
                        .imageAssetPath("assets/images/recommendations/calm.jpg")
                        .inAppRoute("/dashboard/elder-creative")
                        .active(true)
                        .build(),
                LonelinessActivityCatalogItem.builder()
                        .code("PERSONAL_READING_JOY_GAMES")
                        .domain("PERSONAL_ENGAGEMENT")
                        .titleEn("Peaceful Reading or Uplifting Joy Games")
                        .titleSi("පොතපත කියවීම හෝ සතුට ගෙනෙන සැහැල්ලු ක්‍රීඩා")
                        .elderDescriptionEn("Read a comforting story or play a gentle wellness game at your own pace.")
                        .elderDescriptionSi("කියවීම් කාමරයේ කතාවක් කියවන්න හෝ සිතට සතුට ගෙනෙන සැහැල්ලු ක්‍රීඩාවක නිරත වන්න.")
                        .caregiverGuidanceEn("Suitable for calm self-directed engagement when resident prefers quiet personal time.")
                        .caregiverGuidanceSi("වැඩිහිටියා නිස්කලංක පෞද්ගලික විවේකයක් ප්‍රිය කරන අවස්ථාවලට වඩාත් සුදුසුය.")
                        .defaultDurationMinutes(20)
                        .suitableRiskTiers("LOW,MODERATE")
                        .requiresCompanionOrStaff(false)
                        .iconKey("reading")
                        .imageAssetPath("assets/images/recommendations/peace.jpg")
                        .inAppRoute("/dashboard/elder-reading")
                        .active(true)
                        .build()
        );
    }
}
