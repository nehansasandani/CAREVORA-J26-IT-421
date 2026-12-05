import '../domain/behaviour_patterns_models.dart';

/// Curated, evidence-informed non-diagnostic guide library and training scenarios
/// covering Carevora's four senior behaviour observation domains.
class BehaviourPatternsCatalog {
  BehaviourPatternsCatalog._();

  static const List<String> contextualTagSuggestionsEn = [
    'After Meal / Hydration',
    'Poor Sleep / Fatigue',
    'Post-Medication Window',
    'Pain / Physical Discomfort',
    'Noisy / Crowded Room',
    'Hearing Aid / Glasses Missing',
    'Recent Family Visit / Grief',
  ];

  static const List<String> contextualTagSuggestionsSi = [
    'ආහාරයෙන් පසු',
    'නින්ද අඩු වීම / වෙහෙස',
    'ඖෂධ ගැනීමෙන් පසු',
    'වේදනාව / ශාරීරික අපහසුතාව',
    'ශබ්දය වැඩි පරිසරය',
    'කණ්ණාඩි / ශ්‍රවණ උපකරණ නොමැති වීම',
    'පවුලේ හමුවීම / මානසික ශෝකය',
  ];

  static const List<BehaviourCueGuide> cueGuides = [
    // =========================================================================
    // A. BODY POSTURE PATTERNS (5 behaviours)
    // =========================================================================
    BehaviourCueGuide(
      id: 'posture_normally_sitting',
      category: BehaviourCategory.bodyPosture,
      titleEn: 'Normally sitting',
      titleSi: 'සාමාන්‍යයෙන් වාඩි වී සිටීම (Normally sitting)',
      whatToObserveEn:
          'Observe balanced trunk alignment, relaxed shoulders, feet supported on the floor, and ability to reposition comfortably every 20–40 minutes.',
      whatToObserveSi:
          'කෙළින් හා සමබරව වාඩි වී සිටින ආකාරය, උරහිස් සැහැල්ලු බව සහ මිනිත්තු 20–40කට වරක් ඉරියව්ව සුවසේ මාරු කරන ආකාරය නිරීක්ෂණය කරන්න.',
      normalPatternEn:
          'Resident sits upright with relaxed support, shifts weight naturally when reaching for tea/water, and looks comfortably engaged with surroundings.',
      normalPatternSi:
          'නේවාසිකයා පහසුවෙන් හා සමබරව වාඩි වී, ජලය/තේ ගැනීමට හෝ කතා කිරීමට ස්වභාවිකව සිරුර හරවයි.',
      unusualPatternEn:
          'Frequent leaning heavily to one side, rigid bracing on armrests, or slipping downward in the chair compared to usual baseline.',
      unusualPatternSi:
          'පුරුදු ඉරියව්වට වඩා එක් පැත්තකට ඇලවී සිටීම, අත්වැල තදින් අල්ලාගෙන සිටීම හෝ පුටුවෙන් පහළට ලිස්සා යාම.',
      whenToRecordEn:
          'Record baseline once per week or whenever seated alignment differs noticeably from the resident’s usual comfort.',
      whenToRecordSi:
          'සාමාන්‍ය මූලික ඉරියව්ව සතියකට වරක් හෝ සාමාන්‍ය සුවපහසුවට වඩා පැහැදිලි වෙනසක් දුටු විගස සටහන් කරන්න.',
      contextualFactorsEn:
          'Chair cushion height, back pain, recent fatigue after walks, arthritis stiffness, or loose slippers.',
      contextualFactorsSi:
          'පුටුවේ උස සහ කුෂන්, කොන්දේ වේදනාව, ඇවිදීමෙන් පසු වෙහෙස හෝ සන්ධි තද ගතිය.',
    ),
    BehaviourCueGuide(
      id: 'posture_prolonged_sitting',
      category: BehaviourCategory.bodyPosture,
      titleEn: 'Unusual prolonged sitting',
      titleSi: 'අසාමාන්‍ය ලෙස දිගු වේලාවක් එකම තැන වාඩි වී සිටීම',
      whatToObserveEn:
          'Note continuous seated duration (>2 hours without standing, stretching, or walking for water/bathroom breaks compared to their typical routine).',
      whatToObserveSi:
          'සාමාන්‍ය දිනචරියාවට වඩා පැය 2කට වැඩි කාලයක් නැගිටීම, ඇවිදීම හෝ ජලය/වැසිකිළියට යාමෙන් තොරව එක දිගට වාඩි වී සිටීම නිරීක්ෂණය කරන්න.',
      normalPatternEn:
          'Alternates seated rest with brief stands, corridor strolls, meal-table movement, or garden breaks across morning and afternoon.',
      normalPatternSi:
          'විවේකීව වාඩි වී සිටීම අතරතුර කෙටි ඇවිදීම්, කෑම මේසයට යාම හෝ උද්‍යාන විවේක ලබා ගැනීම.',
      unusualPatternEn:
          'Remaining fixed in a single lounge or bedroom chair across multiple shifts with minimal spontaneous standing or pacing.',
      unusualPatternSi:
          'උදේ සිට සවස දක්වා එකම පුටුවක නිසොල්මනේ රැඳී සිටීම සහ නැගිටීමට උනන්දුවක් නොදැක්වීම.',
      whenToRecordEn:
          'Record whenever prolonged sitting lasts noticeably longer than baseline for two or more consecutive periods.',
      whenToRecordSi:
          'පිටපිට කාල පරිච්ඡේද 2ක් හෝ ඊට වැඩි කාලයක් සාමාන්‍යයට වඩා දිගු වේලාවක් එකම තැන වාඩි වී සිටි විට සටහන් කරන්න.',
      contextualFactorsEn:
          'Sedating medication effects, knee/hip soreness, fear of falling on wet floors, poor sleep, or low mood.',
      contextualFactorsSi:
          'නිදිමත ගෙන දෙන ඖෂධ, දණහිස් වේදනාව, වැටීමට ඇති බිය, නින්ද අඩු වීම හෝ මනෝභාවය පහත වැටීම.',
    ),
    BehaviourCueGuide(
      id: 'posture_head_down',
      category: BehaviourCategory.bodyPosture,
      titleEn: 'Head-down posture',
      titleSi: 'හිස පහත් කරගෙන සිටින ඉරියව්ව (Head-down posture)',
      whatToObserveEn:
          'Check chin-to-chest angle, gaze fixed toward floor/lap, and whether the elder lifts their head during greetings or meals.',
      whatToObserveSi:
          'නිකට පපුව දෙසට පහත් වී ඇති ආකාරය, බැල්ම බිමට යොමු වී තිබේද යන්න සහ කතා කළ විට හිස ඔසවනවාද යන්න බලන්න.',
      normalPatternEn:
          'Briefly looks down while reading, eating, or knitting, then lifts head naturally to engage when spoken to.',
      normalPatternSi:
          'පොතක් කියවන විට හෝ ආහාර ගන්නා විට පහළ බැලුවත්, කතා කළ විට ස්වභාවිකව හිස ඔසවා ප්‍රතිචාර දක්වයි.',
      unusualPatternEn:
          'Persistent drooping head posture even during social greetings, television/music time, or quiet sitting.',
      unusualPatternSi:
          'අන් අය සුබ පතන විට හෝ සාමාන්‍ය විවේකයේදී පවා දිගින් දිගටම හිස පහතට නමාගෙන සිටීම.',
      whenToRecordEn:
          'Record when head-down posture persists outside reading/craft tasks or appears newly alongside quiet withdrawal.',
      whenToRecordSi:
          'කියවීම් වැනි කාර්යයකින් තොරව දිගින් දිගටම හිස පහත් කර සිටින විට සහ නිහඬ බව සමඟ පෙනේ නම් සටහන් කරන්න.',
      contextualFactorsEn:
          'Drowsiness, bright overhead glare discomfort, neck muscle strain, glasses slipping down, or emotional sadness.',
      contextualFactorsSi:
          'නිදිමත ගතිය, තද ආලෝකය අපහසු වීම, බෙල්ලේ වේදනාව, කණ්ණාඩි ලිස්සා යාම හෝ දුක.',
    ),
    BehaviourCueGuide(
      id: 'posture_reduced_body_movement',
      category: BehaviourCategory.bodyPosture,
      titleEn: 'Reduced body movement',
      titleSi: 'ශරීර චලනයන් අඩු වීම (Reduced body movement)',
      whatToObserveEn:
          'Notice overall upper-body stillness, slow turns toward voices, reduced shoulder/arm adjustments, and slower standing transitions.',
      whatToObserveSi:
          'ශරීරයේ සමස්ත චලනයන් අඩු වීම, කතා කරන දෙසට හැරීමේ වේගය අඩු වීම සහ නැගිටීමේදී මන්දගාමී බව නිරීක්ෂණය කරන්න.',
      normalPatternEn:
          'Fluid weight shifts, turning comfortably toward approaching staff, and natural posture changes across activities.',
      normalPatternSi:
          'සත්කාරකයෙකු පැමිණි විට පහසුවෙන් හැරී බැලීම සහ ස්වභාවිකව ශරීරය චලනය කිරීම.',
      unusualPatternEn:
          'Markedly still trunk and limbs for long intervals, needing extra time or prompting to turn or stand.',
      unusualPatternSi:
          'දිගු වේලාවක් දෑත් සහ සිරුර ඉතා නිසොල්මන්ව තබා ගැනීම සහ හැරීමට අමතර කාලයක් ගැනීම.',
      whenToRecordEn:
          'Record whenever spontaneous torso or limb movement drops clearly compared with the resident’s prior week.',
      whenToRecordSi:
          'පෙර සතියට සාපේක්ෂව ස්වභාවික ශරීර චලනයන් පැහැදිලිව අඩු වී ඇති බව දැනෙන විට සටහන් කරන්න.',
      contextualFactorsEn:
          'Cold room temperature, joint pain, morning stiffness, post-illness weakness, or new medication timing.',
      contextualFactorsSi:
          'කාමරයේ සීතල, සන්ධි වේදනාව, උදෑසන තද ගතිය හෝ නව ඖෂධ.',
    ),
    BehaviourCueGuide(
      id: 'posture_changes_usual',
      category: BehaviourCategory.bodyPosture,
      titleEn: 'Changes in usual posture',
      titleSi: 'පුරුදු ඉරියව්වේ වෙනස්වීම් (Changes in usual posture)',
      whatToObserveEn:
          'Compare today’s seated/standing posture against the resident’s personal baseline (hunched, guarded, tense, or unusually slumped).',
      whatToObserveSi:
          'අද දවසේ ඉරියව්ව නේවාසිකයාගේ සාමාන්‍ය පුරුදු ඉරියව්ව සමඟ සසඳා වෙනස්කම් (කුදු වීම, තද වීම, ඇලවීම) බලන්න.',
      normalPatternEn:
          'Maintains consistent posture profile matching their familiar comfort across morning and evening routines.',
      normalPatternSi:
          'උදෑසන සහ සවස දිනචරියාවන් තුළ තම සුපුරුදු සුවපහසු ඉරියව් රටාව පවත්වා ගැනීම.',
      unusualPatternEn:
          'Sudden protective guarding of stomach/back, noticeably stooped stance, or resting head on hands repeatedly.',
      unusualPatternSi:
          'හදිසියේ කොන්ද/බඩ ආරක්ෂා කරගන්නා ආකාරයෙන් නැමී සිටීම හෝ නිතර අත් මත හිස තබා ගැනීම.',
      whenToRecordEn:
          'Record promptly when a clear shift persists across at least two observations or accompanies discomfort.',
      whenToRecordSi:
          'අවස්ථා දෙකකදී හෝ ඊට වැඩි වාර ගණනකදී පැහැදිලි ඉරියව් වෙනසක් දුටුවහොත් වහාම සටහන් කරන්න.',
      contextualFactorsEn:
          'New chair/mattress, digestive discomfort, recent minor bump, muscle cramp, or emotional tension.',
      contextualFactorsSi:
          'නව පුටුව/මෙට්ටය, ආහාර ජීර්ණ අපහසුතා, මාංශ පේශි කැක්කුම් හෝ මානසික පීඩනය.',
    ),

    // =========================================================================
    // B. GESTURE & MOVEMENT PATTERNS (4 behaviours)
    // =========================================================================
    BehaviourCueGuide(
      id: 'gesture_hand_gestures',
      category: BehaviourCategory.gestureMovement,
      titleEn: 'Hand gestures',
      titleSi: 'අත් චලන (Hand gestures)',
      whatToObserveEn:
          'Observe spontaneous hand waves, pointing, everyday expressive motions, and ease of reaching for tea cups or personal items.',
      whatToObserveSi:
          'අත් වැනීම, පෙන්වීම, කතාබහේදී අත් භාවිතය සහ කෝප්ප/භාණ්ඩ අතට ගැනීමේ ස්වභාවික බව නිරීක්ෂණය කරන්න.',
      normalPatternEn:
          'Natural, coordinated hand gestures matching speech rhythm and smooth reaching without hesitation.',
      normalPatternSi:
          'කතා රටාවට අනුකූලව ස්වභාවිකව අත් සෙලවීම සහ පැකිලීමකින් තොරව දේවල් අල්ලා ගැනීම.',
      unusualPatternEn:
          'Sudden stiff hands resting tightly in lap, asymmetric arm stillness (one side noticeably less active), or hesitation.',
      unusualPatternSi:
          'එක් අතක් පමණක් අඩුවෙන් භාවිතා කිරීම හෝ අත් දෙක තදින් ඔඩොක්කුවේ තබාගෙන සිටීම.',
      whenToRecordEn:
          'Record normal baseline periodically and log immediately if asymmetry, stiffness, or noticeable drop appears.',
      whenToRecordSi:
          'වරින් වර මූලික තත්ත්වයත්, අත් චලනයේ අසමානතාවක් හෝ තද ගතියක් දුටු විගසත් සටහන් කරන්න.',
      contextualFactorsEn:
          'Cold hands, arthritis flare-up, IV/bandage placement, holding a walking aid, or shyness with unfamiliar visitors.',
      contextualFactorsSi:
          'අත් සීතල වීම, සන්ධි වේදනාව, වෙළුම්පටි දමා තිබීම හෝ නුහුරු අමුත්තන් ඉදිරියේ ලැජ්ජාව.',
    ),
    BehaviourCueGuide(
      id: 'gesture_reduced_conversation',
      category: BehaviourCategory.gestureMovement,
      titleEn: 'Reduced gestures during conversations',
      titleSi: 'කතාබහේදී අත් චලන අඩු වීම (Reduced gestures during conversations)',
      whatToObserveEn:
          'Note whether an ordinarily expressive speaker stops gesturing while talking with caregivers, peers, or family.',
      whatToObserveSi:
          'සාමාන්‍යයෙන් අත් සලමින් උද්යෝගයෙන් කතා කරන නේවාසිකයා දැන් අත් චලන නොමැතිව කතා කරන්නේදැයි බලන්න.',
      normalPatternEn:
          'Hands rise naturally during stories, greetings, and preferences (“no thank you”, pointing to garden flowers).',
      normalPatternSi:
          'කතා කියන විට හෝ කැමැත්ත/අකමැත්ත පෙන්වන විට අත් ස්වභාවිකව සෙලවීම.',
      unusualPatternEn:
          'Flat, minimal hand animation even during favourite topics (family memories, music, festivals) compared to their usual style.',
      unusualPatternSi:
          'පවුලේ මතකයන් හෝ කැමති මාතෘකා ගැන කතා කරන විට පවා අත් චලන අවම වීම හෝ නොමැති වීම.',
      whenToRecordEn:
          'Record when reduced expressiveness is observed across two or more conversations in different settings.',
      whenToRecordSi:
          'විවිධ අවස්ථා දෙකකදී හෝ ඊට වැඩි කතාබහකදී අත් චලන අඩු බව පෙනුණහොත් සටහන් කරන්න.',
      contextualFactorsEn:
          'Fatigue, mild breathlessness, emotional sadness, sore wrists/shoulders, or holding blankets tightly for warmth.',
      contextualFactorsSi:
          'වෙහෙස, හුස්ම ගැනීමේ අපහසුව, මානසික දුක, මැණික් කටු/උරහිස් වේදනාව හෝ සීතල නිසා පොරෝනය තදින් අල්ලා සිටීම.',
    ),
    BehaviourCueGuide(
      id: 'gesture_repeated_movements',
      category: BehaviourCategory.gestureMovement,
      titleEn: 'Repeated movements',
      titleSi: 'නැවත නැවත සිදුවන චලන (Repeated movements)',
      whatToObserveEn:
          'Watch calmly for repetitive pacing, hand wringing, finger tapping, clothing picking, or rocking back and forth.',
      whatToObserveSi:
          'අත් ඇඹරීම, ඇඟිලි ගැසීම, ඇඳුම් ඇදීම, එකම තැන පැද්දීම හෝ නිතර එහා මෙහා ඇවිදීම වැනි පුනරාවර්තන චලන නිරීක්ෂණය කරන්න.',
      normalPatternEn:
          'Occasional self-soothing movements during waiting or deep focus that settle once engaged or reassured.',
      normalPatternSi:
          'බලා සිටින විට ඉඳහිට සිදුවන කෙටි චලන කතාබහෙන් හෝ සැනසීමෙන් පසු සන්සුන් වේ.',
      unusualPatternEn:
          'Continuous, urgent, or rhythmic repetitive motions persisting despite gentle comfort, distraction, or seating changes.',
      unusualPatternSi:
          'මෘදු සැනසීමකින් පසුවත් නොනැවතී දිගටම සිදුවන නොසන්සුන් පුනරාවර්තන චලන.',
      whenToRecordEn:
          'Record duration, body part involved, and what helped settle the behaviour (music, tea, caregiver presence).',
      whenToRecordSi:
          'කාලසීමාව, චලනය වූ ශරීර කොටස සහ එය සන්සුන් කිරීමට උදව් වූ දේ (සංගීතය, තේ, සත්කාරක හමුව) සමඟ සටහන් කරන්න.',
      contextualFactorsEn:
          'Hunger/thirst, full bladder, noisy environment, afternoon restlessness, itching, or medication side-effect.',
      contextualFactorsSi:
          'කුසගින්න/පිපාසය, වැසිකිළි අවශ්‍යතාව, අධික ශබ්දය, සවස් කාලයේ නොසන්සුන් බව හෝ ඖෂධ බලපෑම්.',
    ),
    BehaviourCueGuide(
      id: 'gesture_changes_usual',
      category: BehaviourCategory.gestureMovement,
      titleEn: 'Changes in usual movement patterns',
      titleSi: 'පුරුදු චලන රටාවල වෙනස්වීම් (Changes in usual movement patterns)',
      whatToObserveEn:
          'Observe changes in walking rhythm, arm swing, reaching smoothness, hesitations in doorways, or sudden slowness.',
      whatToObserveSi:
          'ඇවිදීමේ රිද්මය, අත් පැද්දීම, දොරටු අසල පැකිලීම හෝ සමස්ත චලන වේගයේ හදිසි වෙනස්කම් බලන්න.',
      normalPatternEn:
          'Steady, familiar pace and predictable movement transitions suited to the resident’s mobility level.',
      normalPatternSi:
          'නේවාසිකයාගේ සුපුරුදු ශාරීරික හැකියාවට අනුකූල ස්ථාවර සහ පහසු චලන රටාව.',
      unusualPatternEn:
          'Newly slowed steps, reduced arm swing, mild tremor at rest, or hesitancy initiating everyday hand movements.',
      unusualPatternSi:
          'අලුතින් ඇති වූ මන්දගාමී පියවර, අත් පැද්දීම අඩු වීම, කෙටි වෙව්ලීමක් හෝ චලනය ආරම්භ කිරීමට අපහසු වීම.',
      whenToRecordEn:
          'Record clearly without diagnosing—focus strictly on what movement looked different and share in Doctor summary.',
      whenToRecordSi:
          'වෛද්‍ය නිගමනවලින් තොරව, වෙනස් වූ චලනය පැහැදිලිව විස්තර කර Doctor summary සඳහා සටහන් කරන්න.',
      contextualFactorsEn:
          'Slippery/uneven flooring, ill-fitting footwear, low blood sugar before meals, or fatigue.',
      contextualFactorsSi:
          'ලිස්සන සුළු බිම, පාවහන් නොගැලපීම, ආහාරයට පෙර ශක්තිය අඩු වීම හෝ වෙහෙස.',
    ),

    // =========================================================================
    // C. SOCIAL INTERACTION PATTERNS (4 behaviours)
    // =========================================================================
    BehaviourCueGuide(
      id: 'social_conversation_freq',
      category: BehaviourCategory.socialInteraction,
      titleEn: 'Frequency of conversations',
      titleSi: 'කතාබහේ වාර ගණන (Frequency of conversations)',
      whatToObserveEn:
          'Track how often the resident initiates or responds in spontaneous chats with staff, roommates, and visitors.',
      whatToObserveSi:
          'කාර්ය මණ්ඩලය, නේවාසික මිතුරන් සහ අමුත්තන් සමඟ නේවාසිකයා ස්වේච්ඡාවෙන් කතාබහ කරන වාර ගණන බලන්න.',
      normalPatternEn:
          'Exchanges warm greetings, comments on meals/weather, and participates comfortably in short daily chats.',
      normalPatternSi:
          'සුහදව සුබ පතයි, ආහාර හෝ දිනපතා දේවල් ගැන කෙටි කතාබහක නිරත වේ.',
      unusualPatternEn:
          'Giving only one-word replies, avoiding morning greetings, or remaining silent all shift when normally talkative.',
      unusualPatternSi:
          'සාමාන්‍යයෙන් කතාබහ කරන අයෙකු වුවත් වචන එකකින් පමණක් පිළිතුරු දීම හෝ සම්පූර්ණ වාරයක් නිහඬව සිටීම.',
      whenToRecordEn:
          'Record a shift summary whenever conversation frequency falls or spikes significantly for 2+ days.',
      whenToRecordSi:
          'දින 2ක් හෝ ඊට වැඩි කාලයක් කතාබහේ වාර ගණන පැහැදිලිව අඩු හෝ වැඩි වූ විට සටහන් කරන්න.',
      contextualFactorsEn:
          'Sore throat/dental pain, misplaced hearing aid, language barrier with new staff, or feeling tired.',
      contextualFactorsSi:
          'උගුර/දත් කැක්කුම, ශ්‍රවණ උපකරණය නොමැති වීම, භාෂා අපහසුතා හෝ වෙහෙස.',
    ),
    BehaviourCueGuide(
      id: 'social_group_activities',
      category: BehaviourCategory.socialInteraction,
      titleEn: 'Participation in group activities',
      titleSi: 'කණ්ඩායම් ක්‍රියාකාරකම්වලට සහභාගී වීම',
      whatToObserveEn:
          'Observe attendance and engagement in pirith/singing, gentle stretching, crafts, tea social hours, or games.',
      whatToObserveSi:
          'පිරිත්, සංගීතය, සැහැල්ලු ව්‍යායාම, තේ පැන් සාද හෝ ක්‍රීඩා වැනි කණ්ඩායම් ක්‍රියාකාරකම්වලට සහභාගී වන ආකාරය බලන්න.',
      normalPatternEn:
          'Joins familiar group sessions regularly—either actively participating or smiling and clapping softly nearby.',
      normalPatternSi:
          'සුපුරුදු කණ්ඩායම් වැඩසටහන්වලට නිතිපතා එක් වී සක්‍රීයව හෝ සතුටින් අසා සිටී.',
      unusualPatternEn:
          'Repeatedly declining previously enjoyed group sessions, leaving early within minutes, or sitting far back turned away.',
      unusualPatternSi:
          'කලින් කැමැත්තෙන් ගිය වැඩසටහන් ප්‍රතික්ෂේප කිරීම, මිනිත්තු කිහිපයකින් ඉවත් වීම හෝ මුල්ලකට වී සිටීම.',
      whenToRecordEn:
          'Record each declined invitation or abrupt drop in group engagement along with gentle reason asked.',
      whenToRecordSi:
          'ආරාධනා ප්‍රතික්ෂේප කරන අවස්ථා සහ එයට හේතු වූ පරිසර/ශාරීරික සාධක සමඟ සටහන් කරන්න.',
      contextualFactorsEn:
          'Bathroom urgency fears, noisy acoustics hurting ears, mobility help needed to reach lounge, or personal preference.',
      contextualFactorsSi:
          'වැසිකිළි යාමේ අපහසුතා බිය, ශාලාවේ අධික ශබ්දය, ගමන් කිරීමට සහය අවශ්‍ය වීම හෝ පෞද්ගලික රුචිකත්වය.',
    ),
    BehaviourCueGuide(
      id: 'social_peer_interaction',
      category: BehaviourCategory.socialInteraction,
      titleEn: 'Interaction with other residents',
      titleSi: 'අනෙකුත් නේවාසිකයින් සමඟ අන්තර්ක්‍රියා',
      whatToObserveEn:
          'Note seating choices at dining tables, friendly eye contact/smiles with tablemates, and reciprocity in social spaces.',
      whatToObserveSi:
          'කෑම මේසයේ වාඩි වන ස්ථානය, අනෙක් නේවාසිකයින් සමඟ සිනහ වීම සහ සුහද ගනුදෙනු නිරීක්ෂණය කරන්න.',
      normalPatternEn:
          'Shares friendly banter with preferred companions, offers polite nods, and feels comfortable in shared dining lounges.',
      normalPatternSi:
          'හිතවත් නේවාසිකයින් සමඟ සුහදව කතාබහ කරමින් පොදු ස්ථානවල පහසුවෙන් සිටී.',
      unusualPatternEn:
          'Suddenly asking to eat alone in room, irritable reactions toward tablemates, or ignoring close long-time friends.',
      unusualPatternSi:
          'හදිසියේ කාමරය තුළ තනිව ආහාර ගැනීමට ඉල්ලීම, මිතුරන් නොසලකා හැරීම හෝ නුරුස්නා බවක් පෙන්වීම.',
      whenToRecordEn:
          'Record notable friction or sudden distancing from usual dining/room companions.',
      whenToRecordSi:
          'සුපුරුදු මිතුරන්ගෙන් හදිසි දුරස්වීමක් හෝ ගැටුම්කාරී බවක් පෙනුණු විට සටහන් කරන්න.',
      contextualFactorsEn:
          'Recent room transfer, friend’s illness/absence, seating mix-ups, or unaddressed hearing difficulty.',
      contextualFactorsSi:
          'කාමර මාරුවීම්, හිතවත් මිතුරෙකු අසනීප වීම/නොමැති වීම හෝ ඇසීමේ අපහසුතා.',
    ),
    BehaviourCueGuide(
      id: 'social_withdrawal',
      category: BehaviourCategory.socialInteraction,
      titleEn: 'Social withdrawal',
      titleSi: 'සමාජයෙන් ඈත් වීම / හුදකලා වීම (Social withdrawal)',
      whatToObserveEn:
          'Monitor time spent isolated inside the bedroom with curtains drawn, turning away from visitors, and skipping communal routines.',
      whatToObserveSi:
          'කාමරය තුළ තනිව රැඳී සිටින කාලය, තිර රෙදි වසා සිටීම, අමුත්තන් මඟ හැරීම සහ පොදු කටයුතුවලින් ඉවත් වීම බලන්න.',
      normalPatternEn:
          'Enjoys peaceful private rest intervals (afternoon nap/prayer) while still rejoining daily meals and social touchpoints.',
      normalPatternSi:
          'දහවල් විවේකය හෝ ආගමික කටයුතු සඳහා නිහඬව සිටියත් කෑම වේල් සහ හමුවීම් සඳහා නැවත එක්වේ.',
      unusualPatternEn:
          'Sustained multi-day retreat into solitude, refusing phone/family visits, or quiet tearfulness when gently approached.',
      unusualPatternSi:
          'දින ගණනාවක් පුරා හුදකලා වීම, පවුලේ ඇමතුම්/හමුවීම් ප්‍රතික්ෂේප කිරීම හෝ ළං වූ විට නිහඬ දුකක් පෙන්වීම.',
      whenToRecordEn:
          'Record promptly when withdrawal persists beyond 24–48 hours and gently involve doctor/care team for holistic review.',
      whenToRecordSi:
          'පැය 24–48කට වඩා පවතින හුදකලා බවක් දුටු විට වහාම සටහන් කර Doctor/Care team සමඟ සාකච්ඡා කරන්න.',
      contextualFactorsEn:
          'Bereavement anniversary, missed family call, new pain, infection recovery fatigue, or sensory overwhelm.',
      contextualFactorsSi:
          'දුක්බර සිහිවටන දිනයක්, පවුලේ ඇමතුම් ප්‍රමාද වීම, වේදනාව හෝ අසනීපයකින් පසු වෙහෙස.',
    ),

    // =========================================================================
    // D. NON-VERBAL EMOTIONAL PATTERNS (4 behaviours)
    // =========================================================================
    BehaviourCueGuide(
      id: 'nonverbal_facial_changes',
      category: BehaviourCategory.nonVerbalEmotional,
      titleEn: 'Facial expression changes',
      titleSi: 'මුහුණේ ඉරියව් වෙනස්වීම් (Facial expression changes)',
      whatToObserveEn:
          'Notice overall facial warmth, smile responsiveness, brow tension/furrowing, lip pressing, or unexpectedly flat expression.',
      whatToObserveSi:
          'මුහුණේ සිනහව, ඇහිබැම රැළි ගැන්වීම, තොල් තද කරගැනීම හෝ හදිසියේ හැඟීම් නොපෙන්වන මුහුණක් තිබේදැයි බලන්න.',
      normalPatternEn:
          'Natural facial animation—gentle smile during warm greetings, focused brows while reading, relaxed calm during rest.',
      normalPatternSi:
          'සුහදව සිනහ වීම සහ සාමාන්‍ය විවේකයේදී සැහැල්ලු සන්සුන් මුහුණක් පවත්වා ගැනීම.',
      unusualPatternEn:
          'Persistent tense grimace, sudden startled/anxious look, prolonged tearful expression, or newly masked/unresponsive face.',
      unusualPatternSi:
          'දිගටම පවතින වේදනාබර හෝ බියපත් මුහුණක්, හෝ කිසිදු හැඟීමක් නොපෙන්වන තද මුහුණු ස්වභාවයක්.',
      whenToRecordEn:
          'Record context alongside what the facial cue appeared with (you may reference Facial AI separately as a helpful cue, not diagnosis).',
      whenToRecordSi:
          'මුහුණේ ඉරියව් වෙනස් වූ අවස්ථාව සහ පසුබිම් හේතු සටහන් කරන්න (Facial AI තොරතුරු සහායක ඉඟියක් ලෙස පමණක් සලකන්න).',
      contextualFactorsEn:
          'Sun glare in eyes, ill-fitting dentures, physical ache, startling loud noises, or pleasant music playing.',
      contextualFactorsSi:
          'හිරු එළිය ඇස්වලට වැටීම, දත් කුට්ටමේ අපහසුව, ශාරීරික වේදනාව හෝ හදිසි ශබ්ද.',
    ),
    BehaviourCueGuide(
      id: 'nonverbal_eye_gaze',
      category: BehaviourCategory.nonVerbalEmotional,
      titleEn: 'Eye gaze changes',
      titleSi: 'ඇස් බැල්මේ වෙනස්වීම් (Eye gaze changes)',
      whatToObserveEn:
          'Observe comfortable eye contact during conversation, looking away downward repeatedly, staring blankly, or darting worried glances.',
      whatToObserveSi:
          'කතාබහේදී ඇස් දෙස බැලීම, නිතර බිම බැලීම, හිස් බැල්මක් හෝ බියෙන් වටපිට බැලීම නිරීක්ෂණය කරන්න.',
      normalPatternEn:
          'Warm, culturally respectful eye contact with natural breaks while listening or thinking.',
      normalPatternSi:
          'සංස්කෘතිකව සුහද, ස්වභාවික ඇස් බැල්මක් පවත්වා ගැනීම.',
      unusualPatternEn:
          'Consistent avoidance of eye contact compared to baseline, distant unfocused staring during chats, or tense scanning.',
      unusualPatternSi:
          'සුපුරුදු ලෙස ඇස් දෙස නොබලා මඟ හැරීම, අරමුණක් නැතිව ඈත බලා සිටීම හෝ නොසන්සුන් බැල්ම.',
      whenToRecordEn:
          'Record if gaze avoidance or prolonged blank staring appears across repeated interactions.',
      whenToRecordSi:
          'නැවත නැවතත් ඇස් බැල්ම මඟ හැරීම හෝ හිස් බැල්මක් පවතින බව දුටුවහොත් සටහන් කරන්න.',
      contextualFactorsEn:
          'Vision changes/cataracts, blurred glasses, glare from window behind speaker, fatigue, or shyness.',
      contextualFactorsSi:
          'ඇස් පෙනීමේ අපහසුතා, කණ්ණාඩි අපිරිසිදු වීම, කවුළු ආලෝකය හෝ වෙහෙස.',
    ),
    BehaviourCueGuide(
      id: 'nonverbal_head_movement',
      category: BehaviourCategory.nonVerbalEmotional,
      titleEn: 'Head movement',
      titleSi: 'හිස චලන (Head movement)',
      whatToObserveEn:
          'Notice natural nodding/shaking responses when listening, orientation toward speakers, and any new stiffness or hesitation turning head.',
      whatToObserveSi:
          'සවන් දෙන විට හිස සැලීමෙන් ප්‍රතිචාර දැක්වීම, කතා කරන්නා දෙසට හැරීම සහ බෙල්ලේ තද ගතිය නිරීක්ෂණය කරන්න.',
      normalPatternEn:
          'Responsive nodding (“හොඳයි” / “ඔව්”), smooth gentle turns toward approaching caregivers or hallway sounds.',
      normalPatternSi:
          'අනුමත කරන හිස සැලීම් සහ සත්කාරකයින් පැමිණි විට පහසුවෙන් හිස හැරවීම.',
      unusualPatternEn:
          'Minimal nodding acknowledgment when spoken to, turning entire torso instead of neck, or repetitive side-to-side restlessness.',
      unusualPatternSi:
          'කතා කළ විට හිස සැලීමෙන් ප්‍රතිචාර අඩු වීම හෝ බෙල්ල වෙනුවට මුළු සිරුරම හැරවීම.',
      whenToRecordEn:
          'Record whenever communicative head nodding drops noticeably or appears restricted/uncomfortable.',
      whenToRecordSi:
          'ප්‍රතිචාරාත්මක හිස සැලීම් අඩු වූ විට හෝ හිස හැරවීමේ අපහසුවක් දුටු විට සටහන් කරන්න.',
      contextualFactorsEn:
          'Neck pillow stiffness after sleeping, ear pain, dizziness when turning quickly, or partial hearing loss on one ear.',
      contextualFactorsSi:
          'නින්දෙන් පසු බෙල්ලේ තද ගතිය, කන් කැක්කුම, ඉක්මනින් හැරෙන විට කැරකිල්ල හෝ එක් කනක ඇසීම අඩු වීම.',
    ),
    BehaviourCueGuide(
      id: 'nonverbal_conversation_cues',
      category: BehaviourCategory.nonVerbalEmotional,
      titleEn: 'Facial and body-language changes during conversations',
      titleSi: 'කතාබහේදී මුහුණේ සහ ශරීර භාෂාවේ වෙනස්වීම්',
      whatToObserveEn:
          'Look at congruence between spoken words and body cues (saying “I’m fine” while sighing, crossing arms, pulling back, or avoiding gaze).',
      whatToObserveSi:
          '“මම හොඳින්” කියා පවසන අතරතුර සුසුම් හෙලීම, අත් බැඳගැනීම, පසුබැසීම හෝ මුහුණ වෙනස් වීම වැනි පරස්පරතා බලන්න.',
      normalPatternEn:
          'Spoken words align comfortably with warm posture, relaxed shoulders, open hands, and steady conversational pacing.',
      normalPatternSi:
          'පවසන වචන සමඟ සැහැල්ලු උරහිස්, විවෘත ඉරියව් සහ සුහද මුහුණ ගැලපීම.',
      unusualPatternEn:
          'Verbal reassurance (“everything is okay”) paired with tense shoulders, bowed head, fidgeting hands, or soft sighs.',
      unusualPatternSi:
          '“කමක් නැහැ හොඳයි” කියා පැවසුවත් උරහිස් තද වීම, හිස නැමීම, අත් පැටලීම හෝ සුසුම් හෙලීම.',
      whenToRecordEn:
          'Record politely without confronting; note the exact mismatch so gentle one-on-one empathy check-in can follow.',
      whenToRecordSi:
          'පීඩනයකින් තොරව පරස්පර ලක්ෂණ කාරුණිකව සටහන් කර, පසුව සුහද පෞද්ගලික කතාබහක් සඳහා යොමු කරන්න.',
      contextualFactorsEn:
          'Wishing not to burden family/staff, rushing before visitors leave, privacy concerns around roommates, or fatigue.',
      contextualFactorsSi:
          'අන් අයට කරදරයක් වේ යැයි සිතීම, පෞද්ගලිකත්වය පිළිබඳ ගැටලු හෝ අමුත්තන් ඉදිරියේ සඟවා ගැනීම.',
    ),
  ];

  static const List<BehaviourQuizScenario> quizScenarios = [
    BehaviourQuizScenario(
      id: 'q_social_1',
      category: BehaviourCategory.socialInteraction,
      scenarioEn:
          'A normally active resident has recently started spending most of the day sitting alone in their room and participating less in group activities.',
      scenarioSi:
          'සාමාන්‍යයෙන් ක්‍රියාශීලීව සිටි නේවාසිකයෙකු මෑතක සිට දවසේ වැඩි කාලයක් තනිව වාඩි වී සිටින අතර කණ්ඩායම් ක්‍රියාකාරකම්වලට සහභාගී වීම අඩු කර ඇත.',
      questionEn:
          'What should the caregiver observe and what is the most appropriate next step?',
      questionSi:
          'සත්කාරකයා නිරීක්ෂණය කළ යුතු දේ සහ ඊළඟට ගත යුතු වඩාත් සුදුසු පියවර කුමක්ද?',
      optionsEn: [
        'Immediately diagnose depression and stop inviting them to group activities.',
        'Observe conversation frequency, posture/fatigue cues, ask gently about pain, sleep or hearing, log a "Changed / Reduced" observation with context, and share with the care/doctor team.',
        'Force them to attend noisy group games right away without asking why.',
        'Wait two weeks without recording anything to see if it resolves on its own.',
      ],
      optionsSi: [
        'වහාම මානසික අවපීඩනය (Depression) ඇති බව නිගමනය කර ක්‍රියාකාරකම් නතර කිරීම.',
        'කතාබහ, වෙහෙස/වේදනාව හෝ ඇසීමේ අපහසුතා ගැන කාරුණිකව විමසා, පසුබිම් තොරතුරු සමඟ "Changed / Reduced" සටහනක් තබා වෛද්‍ය/සත්කාර කණ්ඩායම දැනුවත් කිරීම.',
        'හේතුව නොවිමසා බලහත්කාරයෙන් ශබ්ද අධික කණ්ඩායම් ක්‍රීඩාවලට රැගෙන යාම.',
        'සති දෙකක් යනතුරු කිසිවක් සටහන් නොකර බලා සිටීම.',
      ],
      correctIndex: 1,
      explanationEn:
          'A sudden shift from active participation to prolonged solo sitting warrants structured observation (social withdrawal + prolonged sitting) and gentle inquiry for reversible causes like pain, poor sleep, or hearing aid issues—never an instant medical label.',
      explanationSi:
          'ක්‍රියාශීලී අයෙකු හදිසියේ හුදකලා වීමේදී වෛද්‍ය නිගමනයකට නොයා වේදනාව, නින්ද, ඇසීමේ අපහසුව වැනි හේතු විමසා පසුබිම් සටහනක් සමඟ වාර්තා කිරීම වඩාත් නිවැරදිය.',
    ),
    BehaviourQuizScenario(
      id: 'q_social_2',
      category: BehaviourCategory.socialInteraction,
      scenarioEn:
          'During dining hours, Mrs. Perera sits at the far corner and answers fellow residents in single words, though last week she enjoyed chatting warmly over lunch.',
      scenarioSi:
          'දිවා ආහාර වේලාවේදී පෙරේරා මහත්මිය මුල්ලකට වී වචන එකකින් පමණක් පිළිතුරු දෙයි; නමුත් පසුගිය සතියේ ඇය මිතුරන් සමඟ සතුටින් කතාබහ කළාය.',
      questionEn:
          'Which contextual check helps avoid misinterpreting this reduced conversation pattern?',
      questionSi:
          'මෙම කතාබහ අඩු වීම වැරදි ලෙස අර්ථකථනය නොවීමට පරීක්ෂා කළ යුතු පසුබිම් කරුණ කුමක්ද?',
      optionsEn: [
        'Check if her hearing aid battery, dentures, or sore throat/tooth discomfort makes talking or hearing tablemates hard.',
        'Assume she dislikes all residents and permanently assign her to solitary room dining.',
        'Ignore the change because older adults naturally stop talking.',
        'Mark Facial AI emotion automatically as Angry.',
      ],
      optionsSi: [
        'ඇගේ ශ්‍රවණ උපකරණයේ බැටරිය, දත් කුට්ටම හෝ උගුරේ/දත් වේදනාව නිසා කතා කිරීමට හෝ ඇසීමට අපහසුදැයි පරීක්ෂා කිරීම.',
        'ඇය සැමට අකමැති බව සිතා කාමරය තුළම තනිව ආහාර දීම.',
        'වැඩිහිටියන් සාමාන්‍යයෙන් කතා නොකරන බව සිතා නොසලකා හැරීම.',
        'Facial AI අගය ස්වයංක්‍රීයව Angry ලෙස වෙනස් කිරීම.',
      ],
      correctIndex: 0,
      explanationEn:
          'Practical sensory or physical barriers (missing hearing aid, dental soreness, acoustic noise) frequently mimic social withdrawal. Recording both the conversation drop and sensory context gives doctors accurate insight.',
      explanationSi:
          'ශ්‍රවණ උපකරණ හෝ දත්/මුඛ අපහසුතා බොහෝ විට සමාජ හුදකලා වීමක් ලෙස වැරදියට පෙනිය හැක. පසුබිම් හේතු පරීක්ෂා කර සටහන් කිරීම වැදගත් වේ.',
    ),
    BehaviourQuizScenario(
      id: 'q_posture_1',
      category: BehaviourCategory.bodyPosture,
      scenarioEn:
          'Mr. Silva has remained in the same lounge armchair with a noticeable head-down posture for over 3 hours today, skipping his usual afternoon tea walk.',
      scenarioSi:
          'සිල්වා මහතා අද පැය 3කට වැඩි කාලයක් සුපුරුදු සවස තේ ඇවිදීමද මඟහැර හිස පහත් කරගෙන එකම පුටුවේ වාඩි වී සිටී.',
      questionEn:
          'How should this be recorded in the Behaviour Patterns Observation Checklist?',
      questionSi:
          'මෙය Behaviour Patterns Checklist එකේ සටහන් කළ යුත්තේ කෙසේද?',
      optionsEn: [
        'Log Body Posture Patterns ("Unusual prolonged sitting" & "Head-down posture") as Changed/Increased with time and check for drowsiness, pain, or medication timing.',
        'Record it as Normal since sitting quietly is safe.',
        'Enter a diagnosis of Parkinson’s postural instability in notes.',
        'Skip logging until tomorrow morning.',
      ],
      optionsSi: [
        'Body Posture Patterns යටතේ ("Unusual prolonged sitting" සහ "Head-down posture") වේලාව සහ ඖෂධ/වේදනා/නිදිමත පසුබිම් තොරතුරු සමඟ Changed ලෙස සටහන් කිරීම.',
        'නිහඬව වාඩි වී සිටීම ආරක්ෂිත නිසා Normal ලෙස සටහන් කිරීම.',
        'Parkinson’s රෝගය ඇති බවට සටහනේ නිගමනය කිරීම.',
        'හෙට උදෑසන වනතුරු සටහන් නොකර සිටීම.',
      ],
      correctIndex: 0,
      explanationEn:
          'Skipping a regular mobility routine combined with 3+ hours of static head-down sitting should be logged objectively as a deviation from baseline alongside contextual factors like medication timing or fatigue.',
      explanationSi:
          'සුපුරුදු ඇවිදීම මඟහැර පැය 3ක් හිස පහත් කර සිටීම මූලික රටාවෙන් වෙනස් වීමක් ලෙස පසුබිම් සාධක සමඟ වෛෂයිකව සටහන් කළ යුතුය.',
    ),
    BehaviourQuizScenario(
      id: 'q_posture_2',
      category: BehaviourCategory.bodyPosture,
      scenarioEn:
          'After a cold morning shower, a resident sits slightly hunched holding a blanket tightly around their shoulders for 20 minutes before warming up.',
      scenarioSi:
          'සීතල උදෑසන ස්නානයකින් පසු නේවාසිකයෙකු මිනිත්තු 20ක් උණුසුම් වනතුරු පොරෝනයක් තදින් අල්ලාගෙන මඳක් නැමී වාඩි වී සිටී.',
      questionEn:
          'Why is recording contextual information essential here?',
      questionSi:
          'මෙහිදී පසුබිම් තොරතුරු (contextual information) සටහන් කිරීම වැදගත් වන්නේ ඇයි?',
      optionsEn: [
        'Temporary shivering or guarding due to a chilly room resolves with warmth and should not be mistaken for a chronic postural decline.',
        'Context is only needed when medication is changed.',
        'Because hunched sitting after a bath always indicates infection.',
        'So the caregiver can delete earlier observations.',
      ],
      optionsSi: [
        'සීතල පරිසරය නිසා ඇතිවන තාවකාලික ඉරියව් වෙනස උණුසුම් වූ පසු පහව යන බැවින් එය දිගුකාලීන ඉරියව් පිරිහීමක් ලෙස වරදවා නොගැනීමට.',
        'පසුබිම් තොරතුරු අවශ්‍ය වන්නේ ඖෂධ වෙනස් කළ විට පමණක් නිසා.',
        'ස්නානයෙන් පසු නැමී සිටීම සැමවිටම ආසාදනයක් පෙන්වන නිසා.',
        'පැරණි සටහන් මකා දැමීම සඳහා.',
      ],
      correctIndex: 0,
      explanationEn:
          'Environmental context (room temperature, post-bath chill, new seating) protects clinical reviewers from misreading brief situational discomfort as persistent physical decline.',
      explanationSi:
          'කාමරයේ සීතල වැනි පාරිසරික සාධක සටහන් කිරීමෙන් තාවකාලික අපහසුතාවක් දිගුකාලීන ගැටලුවක් ලෙස වරදවා වටහා ගැනීම වැළැක්වේ.',
    ),
    BehaviourQuizScenario(
      id: 'q_gesture_1',
      category: BehaviourCategory.gestureMovement,
      scenarioEn:
          'Usually animated with both hands while recounting stories, Mr. Jayawardena keeps his right hand still in his lap throughout two conversations today.',
      scenarioSi:
          'සාමාන්‍යයෙන් කතා කියන විට අත් දෙකම සලමින් උද්යෝගයෙන් කතා කරන ජයවර්ධන මහතා අද කතාබහ දෙකකදීම දකුණු අත නිසොල්මනේ ඔඩොක්කුවේ තබාගෙන සිටියේය.',
      questionEn:
          'What is the best caregiver response?',
      questionSi:
          'මෙහිදී සත්කාරකයාගේ වඩාත් නිවැරදි ප්‍රතිචාරය කුමක්ද?',
      optionsEn: [
        'Gently check for wrist/shoulder soreness or swelling, record "Reduced" under Gesture & Movement Patterns with left/right notes, and escalate to the duty nurse/doctor.',
        'Tell him he looks lazy during conversations.',
        'Only watch his left hand since he is still gesturing with it.',
        'Wait for a computer webcam to automatically detect his wrist angle.',
      ],
      optionsSi: [
        'දකුණු අතේ/උරහිසේ වේදනාවක් හෝ ඉදිමුමක් ඇත්දැයි මෘදු ලෙස විමසා, Gesture & Movement Patterns යටතේ "Reduced" ලෙස සටහන් කර හෙද/වෛද්‍ය කණ්ඩායමට දැනුම් දීම.',
        'කතාබහේදී කම්මැලි බව පැවසීම.',
        'වම් අත සෙලවෙන නිසා එය ගණන් නොගැනීම.',
        'කැමරාව මගින් ස්වයංක්‍රීයව අත් චලන හඳුනාගන්නා තුරු බලා සිටීම.',
      ],
      correctIndex: 0,
      explanationEn:
          'Asymmetric or newly reduced hand gestures can reflect local joint discomfort, minor strain, or neurological changes—prompt gentle checking and structured caregiver-to-doctor escalation are essential.',
      explanationSi:
          'එක් අතක චලන අඩු වීම සන්ධි වේදනාවක් හෝ චලන වෙනසක් නිසා විය හැකි බැවින් මෘදු ලෙස පරීක්ෂා කර වෛද්‍ය කණ්ඩායමට වාර්තා කිරීම ඉතා වැදගත් වේ.',
    ),
    BehaviourQuizScenario(
      id: 'q_gesture_2',
      category: BehaviourCategory.gestureMovement,
      scenarioEn:
          'Around 4:30 PM daily, a resident repeatedly taps their knees and adjusts their shawl continuously while watching the main corridor.',
      scenarioSi:
          'සෑම දිනකම සවස 4:30ට පමණ නේවාසිකයෙකු ප්‍රධාන කොරිඩෝව දෙස බලමින් නිතර දණහිස් මත තට්ටු කරමින් සහ සාළුව සකසමින් සිටී.',
      questionEn:
          'Which action aligns best with structured care cues for "Repeated movements"?',
      questionSi:
          '"Repeated movements" සඳහා සුදුසුම සත්කාරක පියවර කුමක්ද?',
      optionsEn: [
        'Log the time pattern, check physical comfort (thirst/bathroom/noise), and offer calming company, warm tea, or gentle music.',
        'Scold them gently to keep their hands still.',
        'Assume repeating hand motions mean nothing about comfort.',
        'Lock the corridor doors so they cannot see outside.',
      ],
      optionsSi: [
        'සවස් කාල රටාව සටහන් කර, පිපාසය/වැසිකිළි අවශ්‍යතාව/ශබ්දය පරීක්ෂා කර සන්සුන් සංගීතය හෝ උණුසුම් තේ සමඟ සුහදව සමීප වීම.',
        'අත් නිසොල්මන්ව තබාගන්නා ලෙස තරවටු කිරීම.',
        'නැවත නැවත සිදුවන චලන සුවපහසුව හා සම්බන්ධ නොවන බව සිතීම.',
        'පිටත නොපෙනෙන ලෙස දොරවල් වසා දැමීම.',
      ],
      correctIndex: 0,
      explanationEn:
          'Time-linked repetitive movements (e.g., late afternoon restlessness) often respond well to soothing reassurance, checking basic physical needs, and recording the exact timing pattern.',
      explanationSi:
          'නිශ්චිත වේලාවකදී නැවත නැවත සිදුවන චලන බොහෝ විට සවස් කාලයේ නොසන්සුන්තාව හෝ මූලික අවශ්‍යතා පෙන්වන බැවින් කාරුණික සැනසීම හා වේලාව සටහන් කිරීම උපකාරී වේ.',
    ),
    BehaviourQuizScenario(
      id: 'q_nonverbal_1',
      category: BehaviourCategory.nonVerbalEmotional,
      scenarioEn:
          'When asked how they feel, a resident says “I’m completely fine, don’t worry,” yet avoids eye contact, sighs softly, and keeps shoulders tense.',
      scenarioSi:
          'සැප දුක් ඇසූ විට “මම හොඳින්, කරදර වෙන්න එපා” කියා පැවසුවත් නේවාසිකයා ඇස් බැල්ම මඟහරිමින් සුසුම් හෙලා උරහිස් තද කරගෙන සිටී.',
      questionEn:
          'How should a caregiver interpret this mismatch between words and non-verbal emotional cues?',
      questionSi:
          'වචන සහ ශරීර භාෂාව අතර ඇති මෙම පරස්පරතාව සත්කාරකයා තේරුම් ගත යුත්තේ කෙසේද?',
      optionsEn: [
        'Record "Changed" under Facial & body-language changes during conversations, offer a quiet private moment to talk warmly, and avoid pressing aggressively in public.',
        'Take “I’m fine” literally and mark Emotional state as 100% happy.',
        'Confront them in front of other residents for not telling the truth.',
        'Replace their words with an automated AI prediction.',
      ],
      optionsSi: [
        '"Facial and body-language changes during conversations" යටතේ Changed ලෙස සටහන් කර, පොදු තැනක පීඩනයක් නොදී පසුව නිදහස් සන්සුන් කතාබහකට අවස්ථාව සලසා දීම.',
        '“මම හොඳින්” යන වචනය පමණක් ගෙන සම්පූර්ණයෙන් සතුටින් සිටින බව සටහන් කිරීම.',
        'අනෙක් අය ඉදිරියේ ඇත්ත නොකියන බවට චෝදනා කිරීම.',
        'වචන වෙනුවට ස්වයංක්‍රීය AI අනුමානයක් ඇතුළත් කිරීම.',
      ],
      correctIndex: 0,
      explanationEn:
          'Older adults often minimize distress to avoid burdening staff or family. Observing non-verbal incongruence (eye gaze avoidance + tense posture + sigh) opens the door to gentle, private compassionate support.',
      explanationSi:
          'වැඩිහිටියන් අන් අයට බරක් නොවීමට තම අපහසුතාව සඟවා ගැනීමට පුරුදු වී සිටිය හැක. ශරීර භාෂාවේ පරස්පරතා සටහන් කර පෞද්ගලිකව කාරුණිකව ළං වීම වඩාත් සුදුසුය.',
    ),
    BehaviourQuizScenario(
      id: 'q_nonverbal_2',
      category: BehaviourCategory.nonVerbalEmotional,
      scenarioEn:
          'During morning orientation chats, Mr. Fernando barely nods when spoken to from his left side and turns his whole upper body slowly rather than turning his neck.',
      scenarioSi:
          'උදෑසන කතාබහේදී ෆර්නෑන්ඩෝ මහතාට වම් පැත්තෙන් කතා කළ විට හිස සැලීම අවම වන අතර බෙල්ල හැරවීම වෙනුවට මුළු උඩුකයම සෙමින් හරවයි.',
      questionEn:
          'What practical checks & documentation belong in Carevora for this observation?',
      questionSi:
          'මෙම නිරීක්ෂණය සඳහා Carevora හි කළ යුතු පරීක්ෂාව සහ සටහන් කිරීම කුමක්ද?',
      optionsEn: [
        'Check comfortably for neck stiffness/pain or left-side hearing asymmetry, log Head movement as Changed/Reduced with context, and flag in caregiver notes for doctor review.',
        'Label it automatically as facial emotion Fear.',
        'Stop speaking from his left side permanently without noting it.',
        'Assume he is ignoring staff intentionally.',
      ],
      optionsSi: [
        'බෙල්ලේ වේදනාව/තද ගතිය හෝ වම් කනේ ඇසීමේ අපහසුවක් ඇත්දැයි පරීක්ෂා කර, Head movement "Changed / Reduced" ලෙස සටහන් කර Doctor review සඳහා යොමු කිරීම.',
        'එය ස්වයංක්‍රීයව Fear ලෙස සටහන් කිරීම.',
        'සටහනක් නොතබා වම් පැත්තෙන් කතා කිරීම නතර කිරීම.',
        'හිතාමතාම නොසලකා හරින බව සිතීම.',
      ],
      correctIndex: 0,
      explanationEn:
          'Distinguishing physical neck stiffness or unilateral hearing loss from emotional unresponsiveness prevents mislabeling and helps doctors check treatable causes promptly.',
      explanationSi:
          'බෙල්ලේ තද ගතිය හෝ කනක ඇසීම අඩු වීම හැඟීම් ප්‍රතිචාර අඩුවීමක් ලෙස වරදවා නොගෙන සටහන් කිරීමෙන් වෛද්‍යවරුන්ට නිවැරදි හේතුව සොයාගැනීමට පහසු වේ.',
    ),
  ];

  static List<BehaviourCueGuide> guidesFor(BehaviourCategory category) =>
      cueGuides.where((g) => g.category == category).toList();

  static List<BehaviourQuizScenario> quizzesFor(BehaviourCategory? category) =>
      category == null
          ? quizScenarios
          : quizScenarios.where((q) => q.category == category).toList();
}
