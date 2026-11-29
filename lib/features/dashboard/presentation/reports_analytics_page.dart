import 'dart:convert';
import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/config/app_config.dart';
import '../../../core/localization/app_language.dart';
import '../../../core/localization/sinhala_name_transliterator.dart';
import '../../../shared/widgets/carevora_avatar.dart';
import '../../auth/application/auth_controller.dart';
import '../../metabolic/application/metabolic_risk_service.dart';

/// Unified Tri-Domain Analytics Snapshot for a single resident.
class _ResidentAnalyticsRow {
  final int id;
  final String name;
  final int? age;
  final String roomNumber;
  final String elderHomeName;
  final int elderHomeId;
  final String? avatarUrl;
  final double? cognitiveScore; // 0..100
  final double? emotionalScore; // 0..100
  final String? backendRiskLevel; // HIGH / MODERATE / LOW
  final String? lastAssessmentDate;
  final MetabolicAssessmentRecord? latestMetabolic;
  final int metabolicScreeningCount;

  const _ResidentAnalyticsRow({
    required this.id,
    required this.name,
    this.age,
    required this.roomNumber,
    required this.elderHomeName,
    required this.elderHomeId,
    this.avatarUrl,
    this.cognitiveScore,
    this.emotionalScore,
    this.backendRiskLevel,
    this.lastAssessmentDate,
    this.latestMetabolic,
    this.metabolicScreeningCount = 0,
  });

  MetabolicOutcomeResult? outcomeFor(String key) {
    final rec = latestMetabolic;
    if (rec == null) return null;
    for (final o in rec.outcomes) {
      if (o.key == key && o.isOk) return o;
    }
    return null;
  }

  /// Metabolic health index (0..100, higher = healthier) derived from real risk probabilities.
  double? get metabolicHealthScore {
    final rec = latestMetabolic;
    if (rec == null) return null;
    final probs = rec.outcomes
        .where((o) => o.isOk && o.probability != null)
        .map((o) => o.probability!.clamp(0.0, 1.0))
        .toList();
    if (probs.isEmpty) return null;
    final avgRisk = probs.reduce((a, b) => a + b) / probs.length;
    return ((1.0 - avgRisk) * 100.0).clamp(0.0, 100.0);
  }

  /// Worst metabolic risk tier across Diabetes, CVD, and Fatty Liver ('high' | 'watch' | 'low' | null).
  String? get metabolicWorstTier {
    final rec = latestMetabolic;
    if (rec == null) return null;
    final tiers = rec.outcomes
        .where((o) => o.isOk && o.riskTier != null)
        .map((o) => o.riskTier!.toLowerCase())
        .toList();
    if (tiers.isEmpty) return null;
    if (tiers.any((t) => t == 'high')) return 'high';
    if (tiers.any((t) => t == 'watch' || t == 'moderate')) return 'watch';
    return 'low';
  }

  String get cognitiveTier {
    final s = cognitiveScore;
    if (s == null) return 'UNSCREENED';
    if (s < 50.0) return 'HIGH';
    if (s < 70.0) return 'MODERATE';
    return 'LOW';
  }

  String get emotionalTier {
    final s = emotionalScore;
    if (s == null) return 'UNSCREENED';
    if (s < 50.0) return 'HIGH';
    if (s < 70.0) return 'MODERATE';
    return 'LOW';
  }

  /// Composite clinical priority across Cognitive, Emotional, and Metabolic domains.
  String get compositePriority {
    final br = (backendRiskLevel ?? '').toUpperCase();
    if (br.contains('HIGH') ||
        cognitiveTier == 'HIGH' ||
        emotionalTier == 'HIGH' ||
        metabolicWorstTier == 'high') {
      return 'HIGH';
    }
    if (br.contains('MOD') ||
        cognitiveTier == 'MODERATE' ||
        emotionalTier == 'MODERATE' ||
        metabolicWorstTier == 'watch') {
      return 'MODERATE';
    }
    if (cognitiveScore == null && emotionalScore == null && metabolicWorstTier == null) {
      return 'UNSCREENED';
    }
    return 'LOW';
  }

  double? get compositeHealthScore {
    final vals = <double>[
      ?cognitiveScore,
      ?emotionalScore,
      ?metabolicHealthScore,
    ];
    if (vals.isEmpty) return null;
    return vals.reduce((a, b) => a + b) / vals.length;
  }

  String displayName(bool isSi) {
    final clean = name.trim();
    if (clean.isEmpty || clean == '-') {
      return isSi ? 'නේවාසිකයා #$id' : 'Resident #$id';
    }
    return isSi ? SinhalaNameTransliterator.toSinhala(clean) : clean;
  }

  String shortFirstName(bool isSi) {
    final full = displayName(isSi);
    final parts = full.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '#$id';
    final first = parts.first;
    return first.length > 9 ? '${first.substring(0, 8)}…' : first;
  }
}

enum _AnalyticsLens { all, cognitive, emotional, metabolic }

class ReportsAnalyticsPage extends ConsumerStatefulWidget {
  const ReportsAnalyticsPage({super.key});

  @override
  ConsumerState<ReportsAnalyticsPage> createState() => _ReportsAnalyticsPageState();
}

class _ReportsAnalyticsPageState extends ConsumerState<ReportsAnalyticsPage> {
  bool _isLoading = true;
  bool _isLoadingMetabolic = false;
  String? _errorMessage;
  List<_ResidentAnalyticsRow> _residents = [];
  _AnalyticsLens _lens = _AnalyticsLens.all;
  String _matrixFilter = 'ALL'; // ALL | HIGH | MODERATE | LOW | NEEDS_META
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  DateTime? _lastUpdatedAt;

  // Domain palette
  static const Color _cogColor = Color(0xFF6366F1); // Indigo
  static const Color _emoColor = Color(0xFFEC4899); // Rose-Magenta
  static const Color _metaColor = Color(0xFF0D9488); // Clinical Teal
  static const Color _highColor = Color(0xFFEF4444);
  static const Color _modColor = Color(0xFFF59E0B);
  static const Color _lowColor = Color(0xFF10B981);

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      if (mounted) {
        setState(() => _searchQuery = _searchController.text.trim().toLowerCase());
      }
    });
    _fetchAllAnalytics();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  double? _normalizePct(dynamic raw) {
    if (raw == null) return null;
    final val = (raw as num?)?.toDouble();
    if (val == null) return null;
    if (val > 0.0 && val <= 1.0) return (val * 100.0).clamp(0.0, 100.0);
    return val.clamp(0.0, 100.0);
  }

  Future<void> _fetchAllAnalytics() async {
    final auth = ref.read(authProvider).state;
    final token = auth.token;

    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    if (token == null || token.isEmpty) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Please sign in to load live facility analytics.';
        });
      }
      return;
    }

    try {
      final res = await http
          .get(
            Uri.parse('${AppConfig.backendBaseUrl}/api/residents'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 20));

      if (res.statusCode != 200) {
        throw Exception('HTTP ${res.statusCode}');
      }

      final decoded = jsonDecode(res.body);
      final rawList = (decoded['data'] as List?) ?? const [];

      final baseRows = rawList.map<_ResidentAnalyticsRow>((item) {
        final map = (item as Map).cast<String, dynamic>();
        final rawRoom = (map['roomNumber'] ?? map['roomNo'] ?? '101').toString();
        final cleanRoom = rawRoom.replaceFirst(RegExp(r'^Room\s*', caseSensitive: false), '').trim();
        return _ResidentAnalyticsRow(
          id: (map['id'] as num).toInt(),
          name: (map['name']?.toString() ?? 'Resident').trim(),
          age: (map['age'] as num?)?.toInt(),
          roomNumber: cleanRoom.isEmpty ? '101' : cleanRoom,
          elderHomeName: (map['elderHomeName']?.toString() ?? auth.elderHomeName ?? 'Care Facility').trim(),
          elderHomeId: (map['elderHomeId'] as num?)?.toInt() ?? (auth.elderHomeId ?? 1),
          avatarUrl: map['avatarUrl']?.toString(),
          cognitiveScore: _normalizePct(map['cognitiveScore']),
          emotionalScore: _normalizePct(map['emotionalScore']),
          backendRiskLevel: map['riskLevel']?.toString(),
          lastAssessmentDate: map['lastAssessmentDate']?.toString(),
        );
      }).toList();

      if (!mounted) return;
      setState(() {
        _residents = baseRows;
        _isLoading = false;
        _isLoadingMetabolic = baseRows.isNotEmpty;
        _lastUpdatedAt = DateTime.now();
      });

      // Hydrate real Metabolic screening records in parallel for every resident
      if (baseRows.isNotEmpty) {
        final enriched = await Future.wait(
          baseRows.map((row) async {
            try {
              final hist = await MetabolicRiskService.fetchHistoryPage(
                residentId: row.id,
                page: 0,
                size: 1,
                token: token,
              );
              return _ResidentAnalyticsRow(
                id: row.id,
                name: row.name,
                age: row.age,
                roomNumber: row.roomNumber,
                elderHomeName: row.elderHomeName,
                elderHomeId: row.elderHomeId,
                avatarUrl: row.avatarUrl,
                cognitiveScore: row.cognitiveScore,
                emotionalScore: row.emotionalScore,
                backendRiskLevel: row.backendRiskLevel,
                lastAssessmentDate: row.lastAssessmentDate,
                latestMetabolic: hist.items.isNotEmpty ? hist.items.first : null,
                metabolicScreeningCount: hist.totalItems,
              );
            } catch (_) {
              return row;
            }
          }),
        );

        if (mounted) {
          setState(() {
            _residents = enriched;
            _isLoadingMetabolic = false;
            _lastUpdatedAt = DateTime.now();
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isLoadingMetabolic = false;
          _errorMessage = 'Could not load live analytics data. Please try refreshing.';
        });
      }
    }
  }

  // ---------- Computed Aggregates ----------
  double? get _avgCognitive {
    final vals = _residents.where((r) => r.cognitiveScore != null).map((r) => r.cognitiveScore!).toList();
    if (vals.isEmpty) return null;
    return vals.reduce((a, b) => a + b) / vals.length;
  }

  double? get _avgEmotional {
    final vals = _residents.where((r) => r.emotionalScore != null).map((r) => r.emotionalScore!).toList();
    if (vals.isEmpty) return null;
    return vals.reduce((a, b) => a + b) / vals.length;
  }

  double? get _avgMetabolicHealth {
    final vals = _residents.where((r) => r.metabolicHealthScore != null).map((r) => r.metabolicHealthScore!).toList();
    if (vals.isEmpty) return null;
    return vals.reduce((a, b) => a + b) / vals.length;
  }

  double? get _compositeFacilityIndex {
    final parts = <double>[
      ?_avgCognitive,
      ?_avgEmotional,
      ?_avgMetabolicHealth,
    ];
    if (parts.isEmpty) return null;
    return parts.reduce((a, b) => a + b) / parts.length;
  }

  int get _metabolicScreenedCount => _residents.where((r) => r.latestMetabolic != null).length;
  int get _totalMetabolicScreenings =>
      _residents.fold<int>(0, (sum, r) => sum + r.metabolicScreeningCount);

  ({int high, int mod, int low, int unscreened}) _riskBreakdownForLens(_AnalyticsLens lens) {
    int high = 0, mod = 0, low = 0, unscreened = 0;
    for (final r in _residents) {
      String tier;
      switch (lens) {
        case _AnalyticsLens.all:
          tier = r.compositePriority;
          break;
        case _AnalyticsLens.cognitive:
          tier = r.cognitiveTier;
          break;
        case _AnalyticsLens.emotional:
          tier = r.emotionalTier;
          break;
        case _AnalyticsLens.metabolic:
          final mt = r.metabolicWorstTier;
          tier = mt == null
              ? 'UNSCREENED'
              : (mt == 'high' ? 'HIGH' : (mt == 'watch' ? 'MODERATE' : 'LOW'));
          break;
      }
      if (tier == 'HIGH') {
        high++;
      } else if (tier == 'MODERATE') {
        mod++;
      } else if (tier == 'LOW') {
        low++;
      } else {
        unscreened++;
      }
    }
    return (high: high, mod: mod, low: low, unscreened: unscreened);
  }

  ({int screened, int high, int watch, int low, double? avgProb}) _metabolicOutcomeStats(String key) {
    int screened = 0, high = 0, watch = 0, low = 0;
    final probs = <double>[];
    for (final r in _residents) {
      final o = r.outcomeFor(key);
      if (o == null) continue;
      screened++;
      if (o.probability != null) probs.add(o.probability!.clamp(0.0, 1.0));
      final t = (o.riskTier ?? '').toLowerCase();
      if (t == 'high') {
        high++;
      } else if (t == 'watch' || t == 'moderate') {
        watch++;
      } else {
        low++;
      }
    }
    final avgProb = probs.isEmpty ? null : (probs.reduce((a, b) => a + b) / probs.length);
    return (screened: screened, high: high, watch: watch, low: low, avgProb: avgProb);
  }

  List<_ResidentAnalyticsRow> get _filteredMatrixResidents {
    return _residents.where((r) {
      if (_matrixFilter == 'HIGH' && r.compositePriority != 'HIGH') return false;
      if (_matrixFilter == 'MODERATE' && r.compositePriority != 'MODERATE') return false;
      if (_matrixFilter == 'LOW' && r.compositePriority != 'LOW') return false;
      if (_matrixFilter == 'NEEDS_META' && r.latestMetabolic != null) return false;
      if (_searchQuery.isNotEmpty) {
        final hay = '${r.name} ${r.roomNumber} #${r.id} ${r.elderHomeName}'.toLowerCase();
        if (!hay.contains(_searchQuery)) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) {
        int rank(String p) => p == 'HIGH' ? 0 : (p == 'MODERATE' ? 1 : (p == 'UNSCREENED' ? 2 : 3));
        final cmp = rank(a.compositePriority).compareTo(rank(b.compositePriority));
        if (cmp != 0) return cmp;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
  }

  // ---------- Executive Report Text Builder ----------
  String _buildExecutiveSummaryText(bool isSi, String facilityName) {
    final allStats = _riskBreakdownForLens(_AnalyticsLens.all);
    final cogAvg = _avgCognitive != null ? '${_avgCognitive!.toStringAsFixed(1)}%' : '--';
    final emoAvg = _avgEmotional != null ? '${_avgEmotional!.toStringAsFixed(1)}%' : '--';
    final metaAvg = _avgMetabolicHealth != null ? '${_avgMetabolicHealth!.toStringAsFixed(1)}%' : '--';
    final compAvg = _compositeFacilityIndex != null ? '${_compositeFacilityIndex!.toStringAsFixed(1)}%' : '--';
    final dm = _metabolicOutcomeStats('diabetes');
    final cvd = _metabolicOutcomeStats('cvd');
    final fl = _metabolicOutcomeStats('fatty_liver');

    final buf = StringBuffer();
    if (isSi) {
      buf.writeln('CAREVORA — සෞඛ්‍ය වාර්තා සාරාංශය');
      buf.writeln('මධ්‍යස්ථානය: $facilityName');
      buf.writeln('මුළු නේවාසිකයින්: ${_residents.length} | සමස්ත සෞඛ්‍ය ලකුණු: $compAvg');
      buf.writeln('--------------------------------------------------');
      buf.writeln('1. මතක සෞඛ්‍යය (Cognitive) සාමාන්‍යය: $cogAvg');
      buf.writeln('2. මානසික සුවය (Emotional) සාමාන්‍යය: $emoAvg');
      buf.writeln('3. ශරීර සෞඛ්‍යය (Metabolic) ලකුණු: $metaAvg (පරීක්ෂා කළ: $_metabolicScreenedCount/${_residents.length})');
      buf.writeln('   • දියවැඩියාව: ඉහළ ${dm.high} | අවධානය ${dm.watch} | අඩු ${dm.low}');
      buf.writeln('   • හෘද සෞඛ්‍යය: ඉහළ ${cvd.high} | අවධානය ${cvd.watch} | අඩු ${cvd.low}');
      buf.writeln('   • අක්මාවේ මේදය: ඉහළ ${fl.high} | අවධානය ${fl.watch} | අඩු ${fl.low}');
      buf.writeln('--------------------------------------------------');
      buf.writeln('අවදානම් සාරාංශය: ඉහළ අවදානම් ${allStats.high} | අවධානයට ${allStats.mod} | හොඳ තත්ත්වයේ ${allStats.low}');
    } else {
      buf.writeln('CAREVORA — FACILITY HEALTH SUMMARY REPORT');
      buf.writeln('Care Home: $facilityName');
      buf.writeln('Total Residents: ${_residents.length} | Overall Health Score: $compAvg');
      buf.writeln('--------------------------------------------------');
      buf.writeln('1. Cognitive Health Avg: $cogAvg');
      buf.writeln('2. Emotional Health Avg: $emoAvg');
      buf.writeln('3. Metabolic Health Score: $metaAvg (Checked: $_metabolicScreenedCount/${_residents.length})');
      buf.writeln('   • Diabetes Risk: High ${dm.high} | Watch ${dm.watch} | Low ${dm.low}');
      buf.writeln('   • Heart Health Risk: High ${cvd.high} | Watch ${cvd.watch} | Low ${cvd.low}');
      buf.writeln('   • Fatty Liver Risk: High ${fl.high} | Watch ${fl.watch} | Low ${fl.low}');
      buf.writeln('--------------------------------------------------');
      buf.writeln('Risk Summary: High Risk ${allStats.high} | Needs Watch ${allStats.mod} | Doing Well ${allStats.low}');
    }
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider).state;
    final isSi = ref.watch(languageProvider).isSinhala;
    final facilityName = _residents.isNotEmpty
        ? _residents.first.elderHomeName
        : (auth.elderHomeName?.trim().isNotEmpty == true
            ? auth.elderHomeName!.trim()
            : 'Serenity Elder Home');

    return Stack(
      children: [
        // Unique animated analytics constellation & pulse backdrop (strictly behind content)
        const Positioned.fill(
          child: IgnorePointer(
            child: _ReportsAnalyticsBackdrop(),
          ),
        ),
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 36),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1280),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildExecutiveHeader(facilityName, isSi),
                  const SizedBox(height: 18),
                  _buildDomainLensSwitcher(isSi),
                  const SizedBox(height: 18),
                  if (_isLoading)
                    _buildLoadingState(isSi)
                  else if (_errorMessage != null)
                    _buildErrorCard(isSi)
                  else ...[
                    _buildKpiBentoRow(isSi),
                    const SizedBox(height: 20),
                    _buildChartsRow(isSi),
                    if (_lens == _AnalyticsLens.all || _lens == _AnalyticsLens.metabolic) ...[
                      const SizedBox(height: 20),
                      _buildMetabolicDeepDiveSection(isSi),
                    ],
                    const SizedBox(height: 22),
                    _buildResidentClinicalMatrix(isSi),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================================
  // 1. EXECUTIVE COMMAND HEADER (Distinct Deep Slate-Ocean-Teal Aesthetic)
  // ============================================================================
  Widget _buildExecutiveHeader(String facilityName, bool isSi) {
    final timeStr = _lastUpdatedAt != null
        ? '${_lastUpdatedAt!.hour.toString().padLeft(2, '0')}:${_lastUpdatedAt!.minute.toString().padLeft(2, '0')}'
        : '--:--';

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF312E81),
            Color(0xFF6D28D9),
            Color(0xFF0D9488),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.22),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 18,
        runSpacing: 16,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2DD4BF).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(0xFF2DD4BF).withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.sparkles, size: 13, color: Color(0xFF5EEAD4)),
                          const SizedBox(width: 6),
                          Text(
                            isSi
                                ? 'සෞඛ්‍ය වාර්තා • $facilityName'
                                : 'HEALTH REPORTS • $facilityName',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFCCFBF1),
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: Color(0xFF34D399),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isSi ? 'යාවත්කාලීන $timeStr' : 'Updated $timeStr',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF6366F1), Color(0xFF14B8A6)],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(LucideIcons.barChart3, color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isSi ? 'වාර්තා සහ ප්‍රගතිය' : 'Reports & Analytics',
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isSi
                                ? 'සියලුම නේවාසිකයින්ගේ මතකය, මානසික සුවය සහ ශරීර සෞඛ්‍යය (දියවැඩියාව, හෘද රෝග, අක්මාව) එකම තැනකින් සරලව බලන්න.'
                                : 'Easy overview of Cognitive, Emotional, and Metabolic (Diabetes, Heart & Liver) health for all residents.',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.white.withValues(alpha: 0.82),
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                onPressed: _residents.isEmpty
                    ? null
                    : () => _openFacilityReportDialog(facilityName, isSi),
                icon: const Icon(LucideIcons.fileText, size: 16),
                label: Text(isSi ? 'සමස්ත වාර්තාව' : 'Summary Report'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF4F46E5),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _isLoading ? null : _fetchAllAnalytics,
                icon: _isLoadingMetabolic
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(LucideIcons.refreshCw, size: 15),
                label: Text(isSi ? 'නැවුම් කරන්න' : 'Refresh'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================================
  // 2. INTERACTIVE 4-LENS SWITCHER RIBBON
  // ============================================================================
  Widget _buildDomainLensSwitcher(bool isSi) {
    final tabs = [
      (
        lens: _AnalyticsLens.all,
        label: isSi ? 'සියල්ල (3ම)' : 'All Areas',
        icon: LucideIcons.layers,
        color: const Color(0xFF4F46E5),
      ),
      (
        lens: _AnalyticsLens.cognitive,
        label: isSi ? 'මතකය' : 'Cognitive',
        icon: LucideIcons.brain,
        color: _cogColor,
      ),
      (
        lens: _AnalyticsLens.emotional,
        label: isSi ? 'මානසික සුවය' : 'Emotional',
        icon: LucideIcons.heartPulse,
        color: _emoColor,
      ),
      (
        lens: _AnalyticsLens.metabolic,
        label: isSi ? 'ශරීර සෞඛ්‍යය' : 'Metabolic',
        icon: LucideIcons.activity,
        color: _metaColor,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 640;
          final items = tabs.map((t) {
            final selected = _lens == t.lens;
            final pill = InkWell(
              onTap: () => setState(() => _lens = t.lens),
              borderRadius: BorderRadius.circular(13),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: selected ? t.color : Colors.transparent,
                  borderRadius: BorderRadius.circular(13),
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: t.color.withValues(alpha: 0.28),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: isCompact ? MainAxisSize.min : MainAxisSize.max,
                  children: [
                    Icon(
                      t.icon,
                      size: 16,
                      color: selected ? Colors.white : t.color,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        t.label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: selected ? Colors.white : const Color(0xFF334155),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
            return isCompact ? pill : Expanded(child: pill);
          }).toList();

          if (isCompact) {
            return Wrap(spacing: 6, runSpacing: 6, children: items);
          }
          return Row(children: items);
        },
      ),
    );
  }

  // ============================================================================
  // 3. 4-CARD BENTO KPI ROW (Radial Gauge + 3 Domain Pulses)
  // ============================================================================
  Widget _buildKpiBentoRow(bool isSi) {
    final comp = _compositeFacilityIndex;
    final cogAvg = _avgCognitive;
    final emoAvg = _avgEmotional;
    final metaAvg = _avgMetabolicHealth;
    final cogStats = _riskBreakdownForLens(_AnalyticsLens.cognitive);
    final emoStats = _riskBreakdownForLens(_AnalyticsLens.emotional);
    final metaStats = _riskBreakdownForLens(_AnalyticsLens.metabolic);

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 1060
            ? 4
            : (constraints.maxWidth >= 640 ? 2 : 1);
        final cardWidth = (constraints.maxWidth - (cols - 1) * 14) / cols;

        return Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            // Card 1: Composite Wellness Index Gauge
            SizedBox(
              width: cardWidth,
              child: _buildCompositeGaugeCard(comp, isSi),
            ),
            // Card 2: Cognitive Domain Pulse
            SizedBox(
              width: cardWidth,
              child: _buildDomainPulseCard(
                title: isSi ? 'මතක සෞඛ්‍යය' : 'Cognitive Health',
                subtitle: isSi
                    ? 'පරීක්ෂා කළ: ${_residents.length - cogStats.unscreened} / ${_residents.length}'
                    : 'Checked: ${_residents.length - cogStats.unscreened} of ${_residents.length}',
                metricValue: cogAvg != null ? '${cogAvg.toStringAsFixed(1)}%' : '--',
                metricCaption: isSi ? 'සාමාන්‍ය ලකුණු' : 'Avg Score',
                icon: LucideIcons.brain,
                accent: _cogColor,
                high: cogStats.high,
                mod: cogStats.mod,
                low: cogStats.low,
                isActive: _lens == _AnalyticsLens.cognitive,
                onTap: () => setState(() => _lens = _AnalyticsLens.cognitive),
                isSi: isSi,
              ),
            ),
            // Card 3: Emotional Domain Pulse
            SizedBox(
              width: cardWidth,
              child: _buildDomainPulseCard(
                title: isSi ? 'මානසික සුවය' : 'Emotional Health',
                subtitle: isSi
                    ? 'පරීක්ෂා කළ: ${_residents.length - emoStats.unscreened} / ${_residents.length}'
                    : 'Checked: ${_residents.length - emoStats.unscreened} of ${_residents.length}',
                metricValue: emoAvg != null ? '${emoAvg.toStringAsFixed(1)}%' : '--',
                metricCaption: isSi ? 'සාමාන්‍ය ලකුණු' : 'Avg Score',
                icon: LucideIcons.heartPulse,
                accent: _emoColor,
                high: emoStats.high,
                mod: emoStats.mod,
                low: emoStats.low,
                isActive: _lens == _AnalyticsLens.emotional,
                onTap: () => setState(() => _lens = _AnalyticsLens.emotional),
                isSi: isSi,
              ),
            ),
            // Card 4: Metabolic Domain Pulse
            SizedBox(
              width: cardWidth,
              child: _buildDomainPulseCard(
                title: isSi ? 'ශරීර සෞඛ්‍යය' : 'Metabolic Health',
                subtitle: _isLoadingMetabolic
                    ? (isSi ? 'වාර්තා ලබාගනිමින්...' : 'Loading checkups...')
                    : (isSi
                        ? 'පරීක්ෂා කළ: $_metabolicScreenedCount / ${_residents.length}'
                        : 'Checked: $_metabolicScreenedCount of ${_residents.length} ($_totalMetabolicScreenings checks)'),
                metricValue: metaAvg != null ? '${metaAvg.toStringAsFixed(0)}%' : '--',
                metricCaption: isSi ? 'සෞඛ්‍ය ලකුණු' : 'Health Score',
                icon: LucideIcons.activity,
                accent: _metaColor,
                high: metaStats.high,
                mod: metaStats.mod,
                low: metaStats.low,
                isActive: _lens == _AnalyticsLens.metabolic,
                onTap: () => setState(() => _lens = _AnalyticsLens.metabolic),
                isSi: isSi,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCompositeGaugeCard(double? score, bool isSi) {
    final pct = (score ?? 0.0).clamp(0.0, 100.0);
    final Color ringColor = score == null
        ? const Color(0xFF94A3B8)
        : (pct >= 75 ? _lowColor : (pct >= 55 ? _modColor : _highColor));
    final String statusText = score == null
        ? (isSi ? 'දත්ත නැත' : 'No Data')
        : (pct >= 75
            ? (isSi ? 'හොඳ තත්ත්වයේ' : 'Doing Well')
            : (pct >= 55
                ? (isSi ? 'අවධානයට' : 'Needs Watch')
                : (isSi ? 'ඉක්මන් අවධානය' : 'Needs Care')));

    return InkWell(
      onTap: () => setState(() => _lens = _AnalyticsLens.all),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFF5F3FF), Color(0xFFEEF2FF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _lens == _AnalyticsLens.all
                ? const Color(0xFF4F46E5)
                : const Color(0xFFDDD6FE),
            width: _lens == _AnalyticsLens.all ? 1.8 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF4F46E5).withValues(alpha: 0.10),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            SizedBox(
              width: 72,
              height: 72,
              child: CustomPaint(
                painter: _RadialGaugePainter(
                  fraction: score == null ? 0.0 : pct / 100.0,
                  color: ringColor,
                  trackColor: const Color(0xFFCBD5E1).withValues(alpha: 0.55),
                ),
                child: Center(
                  child: Text(
                    score != null ? '${pct.toStringAsFixed(0)}%' : '--',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isSi ? 'සමස්ත සෞඛ්‍ය ලකුණු' : 'Overall Health Score',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: ringColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: ringColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    isSi
                        ? 'නේවාසිකයින් ${_residents.length} • අංශ 3ම'
                        : '${_residents.length} residents • All 3 areas',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF475569),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDomainPulseCard({
    required String title,
    required String subtitle,
    required String metricValue,
    required String metricCaption,
    required IconData icon,
    required Color accent,
    required int high,
    required int mod,
    required int low,
    required bool isActive,
    required VoidCallback onTap,
    required bool isSi,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isActive ? accent : const Color(0xFFE2E8F0),
              width: isActive ? 1.8 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: isActive ? 0.14 : 0.05),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(height: 4, color: accent),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(icon, size: 18, color: accent),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              Text(
                                subtitle,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              metricValue,
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w900,
                                color: accent,
                              ),
                            ),
                            Text(
                              metricCaption,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Stacked proportional risk bar
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: SizedBox(
                        height: 7,
                        child: Row(
                          children: [
                            if (low > 0)
                              Expanded(
                                flex: low,
                                child: Container(color: _lowColor),
                              ),
                            if (mod > 0)
                              Expanded(
                                flex: mod,
                                child: Container(color: _modColor),
                              ),
                            if (high > 0)
                              Expanded(
                                flex: high,
                                child: Container(color: _highColor),
                              ),
                            if (low + mod + high == 0)
                              Expanded(
                                child: Container(color: const Color(0xFFE2E8F0)),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildMicroCount(isSi ? 'හොඳයි' : 'Good', low, _lowColor),
                        _buildMicroCount(isSi ? 'මධ්‍යම' : 'Watch', mod, _modColor),
                        _buildMicroCount(isSi ? 'ඉහළ' : 'High', high, _highColor),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMicroCount(String label, int count, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          '$label: $count',
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF475569),
          ),
        ),
      ],
    );
  }

  // ============================================================================
  // 4. INTERACTIVE CHARTS ROW (Grouped Bar Chart + Risk Distribution Donut)
  // ============================================================================
  Widget _buildChartsRow(bool isSi) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 6, child: _buildResidentComparisonBarCard(isSi)),
              const SizedBox(width: 16),
              Expanded(flex: 4, child: _buildRiskDonutCard(isSi)),
            ],
          );
        }
        return Column(
          children: [
            _buildResidentComparisonBarCard(isSi),
            const SizedBox(height: 16),
            _buildRiskDonutCard(isSi),
          ],
        );
      },
    );
  }

  Widget _buildResidentComparisonBarCard(bool isSi) {
    // Take up to 8 residents with data for crisp readable bars
    final chartRows = _residents.take(8).toList();

    final String chartTitle = switch (_lens) {
      _AnalyticsLens.all => isSi
          ? 'නේවාසිකයින්ගේ සෞඛ්‍ය ලකුණු'
          : 'Resident Health Scores',
      _AnalyticsLens.cognitive => isSi
          ? 'නේවාසිකයින්ගේ මතක ලකුණු (%)'
          : 'Cognitive Scores by Resident (%)',
      _AnalyticsLens.emotional => isSi
          ? 'නේවාසිකයින්ගේ මානසික සුව ලකුණු (%)'
          : 'Emotional Scores by Resident (%)',
      _AnalyticsLens.metabolic => isSi
          ? 'නේවාසිකයින්ගේ ශරීර සෞඛ්‍ය ලකුණු (%)'
          : 'Metabolic Health Scores by Resident (%)',
    };

    final String chartSub = switch (_lens) {
      _AnalyticsLens.all => isSi
          ? 'මතකය, මානසික සුවය සහ ශරීර සෞඛ්‍ය ලකුණු සංසන්දනය (වැඩි ලකුණු වඩා හොඳයි)'
          : 'Compare Cognitive, Emotional & Metabolic scores side by side (higher is better)',
      _AnalyticsLens.cognitive => isSi
          ? 'මෑත මතක පරීක්ෂණ ලකුණු'
          : 'Latest memory & thinking checkup scores',
      _AnalyticsLens.emotional => isSi
          ? 'මෑත මානසික සුවතා ලකුණු'
          : 'Latest mood & social wellness scores',
      _AnalyticsLens.metabolic => isSi
          ? 'දියවැඩියාව, හෘද රෝග සහ අක්මාවේ සාමාන්‍ය සෞඛ්‍ය ලකුණු'
          : 'Based on Diabetes, Heart & Fatty Liver checkups (higher is healthier)',
    };

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    chartTitle,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    chartSub,
                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  if (_lens == _AnalyticsLens.all || _lens == _AnalyticsLens.cognitive)
                    _buildLegendDot(isSi ? 'මතකය' : 'Cognitive', _cogColor),
                  if (_lens == _AnalyticsLens.all || _lens == _AnalyticsLens.emotional)
                    _buildLegendDot(isSi ? 'මානසික' : 'Emotional', _emoColor),
                  if (_lens == _AnalyticsLens.all || _lens == _AnalyticsLens.metabolic)
                    _buildLegendDot(isSi ? 'ශරීර සෞඛ්‍යය' : 'Metabolic', _metaColor),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 250,
            child: chartRows.isEmpty
                ? Center(
                    child: Text(
                      isSi ? 'පෙන්වීමට දත්ත නොමැත' : 'No resident data available yet',
                      style: const TextStyle(color: Color(0xFF64748B)),
                    ),
                  )
                : BarChart(
                    BarChartData(
                      maxY: 100,
                      minY: 0,
                      alignment: BarChartAlignment.spaceAround,
                      groupsSpace: 14,
                      barTouchData: BarTouchData(
                        enabled: true,
                        touchTooltipData: BarTouchTooltipData(
                          getTooltipColor: (_) => const Color(0xFF0F172A),
                          tooltipBorderRadius: BorderRadius.circular(10),
                          getTooltipItem: (group, groupIndex, rod, rodIndex) {
                            final r = chartRows[group.x.toInt()];
                            final label = _lens == _AnalyticsLens.all
                                ? (rodIndex == 0
                                    ? (isSi ? 'මතකය' : 'Cognitive')
                                    : (rodIndex == 1
                                        ? (isSi ? 'මානසික' : 'Emotional')
                                        : (isSi ? 'ශරීර සෞඛ්‍යය' : 'Metabolic')))
                                : (_lens == _AnalyticsLens.cognitive
                                    ? (isSi ? 'මතකය' : 'Cognitive')
                                    : (_lens == _AnalyticsLens.emotional
                                        ? (isSi ? 'මානසික' : 'Emotional')
                                        : (isSi ? 'ශරීර සෞඛ්‍යය' : 'Metabolic')));
                            return BarTooltipItem(
                              '${r.displayName(isSi)}\n$label: ${rod.toY > 0 ? '${rod.toY.toStringAsFixed(0)}%' : '--'}',
                              const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            );
                          },
                        ),
                      ),
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: 25,
                        getDrawingHorizontalLine: (v) => FlLine(
                          color: const Color(0xFFE2E8F0),
                          strokeWidth: 1,
                          dashArray: [4, 4],
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 38,
                            interval: 25,
                            getTitlesWidget: (val, meta) => Text(
                              '${val.toInt()}%',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 32,
                            getTitlesWidget: (val, meta) {
                              final idx = val.toInt();
                              if (idx < 0 || idx >= chartRows.length) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  chartRows[idx].shortFirstName(isSi),
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: List.generate(chartRows.length, (i) {
                        final r = chartRows[i];
                        if (_lens == _AnalyticsLens.all) {
                          return BarChartGroupData(
                            x: i,
                            barsSpace: 3,
                            barRods: [
                              BarChartRodData(
                                toY: r.cognitiveScore ?? 0,
                                color: _cogColor,
                                width: 9,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                                backDrawRodData: BackgroundBarChartRodData(
                                  show: true,
                                  toY: 100,
                                  color: _cogColor.withValues(alpha: 0.07),
                                ),
                              ),
                              BarChartRodData(
                                toY: r.emotionalScore ?? 0,
                                color: _emoColor,
                                width: 9,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                                backDrawRodData: BackgroundBarChartRodData(
                                  show: true,
                                  toY: 100,
                                  color: _emoColor.withValues(alpha: 0.07),
                                ),
                              ),
                              BarChartRodData(
                                toY: r.metabolicHealthScore ?? 0,
                                color: _metaColor,
                                width: 9,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                                backDrawRodData: BackgroundBarChartRodData(
                                  show: true,
                                  toY: 100,
                                  color: _metaColor.withValues(alpha: 0.07),
                                ),
                              ),
                            ],
                          );
                        }

                        final double? singleVal = switch (_lens) {
                          _AnalyticsLens.cognitive => r.cognitiveScore,
                          _AnalyticsLens.emotional => r.emotionalScore,
                          _AnalyticsLens.metabolic => r.metabolicHealthScore,
                          _AnalyticsLens.all => r.compositeHealthScore,
                        };
                        final Color baseAccent = switch (_lens) {
                          _AnalyticsLens.cognitive => _cogColor,
                          _AnalyticsLens.emotional => _emoColor,
                          _AnalyticsLens.metabolic => _metaColor,
                          _AnalyticsLens.all => _cogColor,
                        };
                        final Color rodColor = singleVal == null
                            ? const Color(0xFFCBD5E1)
                            : (singleVal >= 70
                                ? baseAccent
                                : (singleVal >= 50 ? _modColor : _highColor));
                        return BarChartGroupData(
                          x: i,
                          barRods: [
                            BarChartRodData(
                              toY: singleVal ?? 0,
                              color: rodColor,
                              width: 22,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(7)),
                              backDrawRodData: BackgroundBarChartRodData(
                                show: true,
                                toY: 100,
                                color: baseAccent.withValues(alpha: 0.08),
                              ),
                            ),
                          ],
                        );
                      }),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRiskDonutCard(bool isSi) {
    final stats = _riskBreakdownForLens(_lens);
    final total = _residents.length;

    final sections = <PieChartSectionData>[
      if (stats.low > 0)
        PieChartSectionData(
          value: stats.low.toDouble(),
          color: _lowColor,
          radius: 34,
          title: '${stats.low}',
          titleStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white),
        ),
      if (stats.mod > 0)
        PieChartSectionData(
          value: stats.mod.toDouble(),
          color: _modColor,
          radius: 34,
          title: '${stats.mod}',
          titleStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white),
        ),
      if (stats.high > 0)
        PieChartSectionData(
          value: stats.high.toDouble(),
          color: _highColor,
          radius: 34,
          title: '${stats.high}',
          titleStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white),
        ),
      if (stats.unscreened > 0)
        PieChartSectionData(
          value: stats.unscreened.toDouble(),
          color: const Color(0xFFCBD5E1),
          radius: 30,
          title: '${stats.unscreened}',
          titleStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF334155)),
        ),
    ];

    final String lensLabel = switch (_lens) {
      _AnalyticsLens.all => isSi ? 'අවදානම් සාරාංශය' : 'Risk Summary',
      _AnalyticsLens.cognitive => isSi ? 'මතක අවදානම් සාරාංශය' : 'Cognitive Risk Summary',
      _AnalyticsLens.emotional => isSi ? 'මානසික අවදානම් සාරාංශය' : 'Emotional Risk Summary',
      _AnalyticsLens.metabolic => isSi ? 'ශරීර සෞඛ්‍ය සාරාංශය' : 'Metabolic Risk Summary',
    };

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            lensLabel,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            isSi
                ? 'හොඳ තත්ත්වයේ සහ අවධානය අවශ්‍ය නේවාසිකයින් ගණන'
                : 'How many residents are doing well or need extra care',
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 175,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(
                  PieChartData(
                    sectionsSpace: 3,
                    centerSpaceRadius: 46,
                    sections: sections.isEmpty
                        ? [
                            PieChartSectionData(
                              value: 1,
                              color: const Color(0xFFE2E8F0),
                              radius: 28,
                              title: '',
                            ),
                          ]
                        : sections,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$total',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      isSi ? 'නේවාසිකයින්' : 'Residents',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildDonutStatChip(isSi ? 'හොඳ තත්ත්වයේ' : 'Doing Well', stats.low, _lowColor),
              _buildDonutStatChip(isSi ? 'අවධානයට' : 'Needs Watch', stats.mod, _modColor),
              _buildDonutStatChip(isSi ? 'ඉහළ අවදානම්' : 'High Risk', stats.high, _highColor),
              if (stats.unscreened > 0)
                _buildDonutStatChip(
                  isSi ? 'පරීක්ෂා නැත' : 'Not Checked',
                  stats.unscreened,
                  const Color(0xFF64748B),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDonutStatChip(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            '$label: $count',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendDot(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF475569),
          ),
        ),
      ],
    );
  }

  // ============================================================================
  // 5. METABOLIC 3-CONDITION DEEP-DIVE STRIP (Diabetes, CVD, Fatty Liver)
  // ============================================================================
  Widget _buildMetabolicDeepDiveSection(bool isSi) {
    final dm = _metabolicOutcomeStats('diabetes');
    final cvd = _metabolicOutcomeStats('cvd');
    final fl = _metabolicOutcomeStats('fatty_liver');
    final unscreened = _residents.length - _metabolicScreenedCount;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF0FDFA), Color(0xFFFFFFFF), Color(0xFFF8FAFC)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFF99F6E4)),
        boxShadow: [
          BoxShadow(
            color: _metaColor.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: _metaColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(LucideIcons.activity, size: 20, color: _metaColor),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSi
                            ? 'ශරීර සෞඛ්‍ය පරීක්ෂණ (Metabolic)'
                            : 'Metabolic Health Checks',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        isSi
                            ? 'දියවැඩියාව, හෘද සෞඛ්‍යය සහ අක්මාවේ මේදය පිළිබඳ මෑත වාර්තා'
                            : 'Latest checkup results for Diabetes, Heart Health & Fatty Liver',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                      ),
                    ],
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (unscreened > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFCD34D)),
                      ),
                      child: Text(
                        isSi
                            ? 'තවම පරීක්ෂා නොකළ: $unscreened'
                            : '$unscreened not checked yet',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFB45309),
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () => context.go('/dashboard/metabolic'),
                    icon: const Icon(LucideIcons.plus, size: 15),
                    label: Text(isSi ? 'නව පරීක්ෂණයක්' : 'New Checkup'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _metaColor,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 780 ? 3 : 1;
              final w = (constraints.maxWidth - (cols - 1) * 14) / cols;
              return Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  SizedBox(
                    width: w,
                    child: _buildConditionTelemetryCard(
                      title: isSi ? 'දියවැඩියා අවදානම' : 'Diabetes Risk',
                      icon: LucideIcons.droplets,
                      accent: const Color(0xFF0284C7),
                      stats: dm,
                      isSi: isSi,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: _buildConditionTelemetryCard(
                      title: isSi ? 'හෘද රෝග අවදානම' : 'Heart Health Risk',
                      icon: LucideIcons.heart,
                      accent: const Color(0xFFE11D48),
                      stats: cvd,
                      isSi: isSi,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: _buildConditionTelemetryCard(
                      title: isSi ? 'අක්මාවේ මේද අවදානම' : 'Fatty Liver Risk',
                      icon: LucideIcons.shieldAlert,
                      accent: const Color(0xFFD97706),
                      stats: fl,
                      isSi: isSi,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildConditionTelemetryCard({
    required String title,
    required IconData icon,
    required Color accent,
    required ({int screened, int high, int watch, int low, double? avgProb}) stats,
    required bool isSi,
  }) {
    final avgPct = stats.avgProb != null ? '${(stats.avgProb! * 100).toStringAsFixed(0)}%' : '--';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 17, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      isSi
                          ? 'පරීක්ෂා කළ: ${stats.screened}'
                          : 'Checked: ${stats.screened}',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    avgPct,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: stats.avgProb != null ? accent : const Color(0xFF94A3B8),
                    ),
                  ),
                  Text(
                    isSi ? 'සාමාන්‍ය අවදානම' : 'Avg Risk',
                    style: const TextStyle(fontSize: 9.5, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildTierPill(isSi ? 'අඩු' : 'Low', stats.low, _lowColor),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _buildTierPill(isSi ? 'අවධානය' : 'Watch', stats.watch, _modColor),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _buildTierPill(isSi ? 'ඉහළ' : 'High', stats.high, _highColor),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTierPill(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Column(
        children: [
          Text(
            '$count',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: color),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF475569),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================================
  // 6. TRI-DOMAIN RESIDENT CLINICAL MATRIX
  // ============================================================================
  Widget _buildResidentClinicalMatrix(bool isSi) {
    final rows = _filteredMatrixResidents;
    final highCount = _residents.where((r) => r.compositePriority == 'HIGH').length;
    final modCount = _residents.where((r) => r.compositePriority == 'MODERATE').length;
    final lowCount = _residents.where((r) => r.compositePriority == 'LOW').length;
    final needsMeta = _residents.where((r) => r.latestMetabolic == null).length;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 14,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isSi
                        ? 'සියලුම නේවාසිකයින්ගේ සෞඛ්‍ය සාරාංශය'
                        : 'All Residents Health Summary',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  Text(
                    isSi
                        ? 'එක් එක් නේවාසිකයාගේ අංශ 3ම ලකුණු බලන්න හෝ සම්පූර්ණ වාර්තාව විවෘත කරන්න'
                        : 'See each resident\'s scores across all 3 areas or open their full report',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              SizedBox(
                width: 280,
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: isSi ? 'නම හෝ කාමර අංකය සොයන්න...' : 'Search resident or room...',
                    hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                    prefixIcon: const Icon(LucideIcons.search, size: 16, color: Color(0xFF64748B)),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: () => _searchController.clear(),
                          )
                        : null,
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildFilterChip('ALL', isSi ? 'සියල්ල' : 'All Residents', _residents.length, const Color(0xFF4F46E5)),
              _buildFilterChip('HIGH', isSi ? 'ඉහළ අවදානම්' : 'High Risk', highCount, _highColor),
              _buildFilterChip('MODERATE', isSi ? 'අවධානයට' : 'Needs Watch', modCount, _modColor),
              _buildFilterChip('LOW', isSi ? 'හොඳ තත්ත්වයේ' : 'Doing Well', lowCount, _lowColor),
              _buildFilterChip('NEEDS_META', isSi ? 'ශරීර පරීක්ෂාව අවශ්‍ය' : 'Needs Metabolic Check', needsMeta, _metaColor),
            ],
          ),
          const SizedBox(height: 16),
          if (rows.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 32),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  const Icon(LucideIcons.searchX, size: 30, color: Color(0xFF94A3B8)),
                  const SizedBox(height: 8),
                  Text(
                    isSi ? 'ගැලපෙන නේවාසිකයින් හමු නොවීය' : 'No matching residents found',
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                  ),
                ],
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: rows.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) => _buildMatrixRowCard(rows[index], isSi),
            ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String key, String label, int count, Color color) {
    final active = _matrixFilter == key;
    return InkWell(
      onTap: () => setState(() => _matrixFilter = key),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? color : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? color : const Color(0xFFE2E8F0)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : const Color(0xFF334155),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: active ? Colors.white.withValues(alpha: 0.22) : color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: active ? Colors.white : color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMatrixRowCard(_ResidentAnalyticsRow r, bool isSi) {
    final prioColor = r.compositePriority == 'HIGH'
        ? _highColor
        : (r.compositePriority == 'MODERATE'
            ? _modColor
            : (r.compositePriority == 'LOW' ? _lowColor : const Color(0xFF64748B)));
    final prioLabel = switch (r.compositePriority) {
      'HIGH' => isSi ? 'ඉහළ අවදානම්' : 'High Risk',
      'MODERATE' => isSi ? 'අවධානයට' : 'Needs Watch',
      'LOW' => isSi ? 'හොඳ තත්ත්වයේ' : 'Doing Well',
      _ => isSi ? 'පරීක්ෂා නැත' : 'Not Checked',
    };

    final displayName = r.displayName(isSi);
    final initials = displayName
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0])
        .join()
        .toUpperCase();

    final metaTier = r.metabolicWorstTier;
    final metaLabel = metaTier == null
        ? (isSi ? 'පරීක්ෂා නැත' : 'Not Checked')
        : (metaTier == 'high'
            ? (isSi ? 'ඉහළ' : 'High Risk')
            : (metaTier == 'watch'
                ? (isSi ? 'අවධානය' : 'Watch')
                : (isSi ? 'හොඳයි' : 'Good')));
    final metaBadgeColor = metaTier == null
        ? const Color(0xFF64748B)
        : (metaTier == 'high' ? _highColor : (metaTier == 'watch' ? _modColor : _lowColor));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: r.compositePriority == 'HIGH'
              ? _highColor.withValues(alpha: 0.35)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 14,
        runSpacing: 12,
        children: [
          // Identity
          SizedBox(
            width: 230,
            child: Row(
              children: [
                CarevoraAvatar(
                  avatarUrl: r.avatarUrl,
                  radius: 22,
                  initials: initials.isEmpty ? 'R' : initials,
                  backgroundColor: prioColor.withValues(alpha: 0.14),
                  foregroundColor: prioColor,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isSi
                            ? 'කාමරය ${r.roomNumber} • #${r.id}'
                            : 'Room ${r.roomNumber} • #${r.id}',
                        style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 3 Domain Score Pills
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildDomainValueChip(
                icon: LucideIcons.brain,
                label: isSi ? 'මතකය' : 'Cognitive',
                value: r.cognitiveScore != null ? '${r.cognitiveScore!.toStringAsFixed(0)}%' : '--',
                color: _cogColor,
              ),
              _buildDomainValueChip(
                icon: LucideIcons.heartPulse,
                label: isSi ? 'මානසික' : 'Emotional',
                value: r.emotionalScore != null ? '${r.emotionalScore!.toStringAsFixed(0)}%' : '--',
                color: _emoColor,
              ),
              _buildDomainValueChip(
                icon: LucideIcons.activity,
                label: isSi ? 'ශරීර' : 'Metabolic',
                value: metaLabel,
                color: metaBadgeColor,
              ),
            ],
          ),

          // Priority Badge + Actions
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: prioColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: prioColor.withValues(alpha: 0.3)),
                ),
                child: Text(
                  prioLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: prioColor,
                  ),
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => _openResidentReportDialog(r, isSi),
                icon: const Icon(LucideIcons.fileBarChart2, size: 14),
                label: Text(isSi ? 'වාර්තාව' : 'Report'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4F46E5),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
              OutlinedButton(
                onPressed: () => context.go('/dashboard/care-plans?residentId=${r.id}'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _cogColor,
                  side: BorderSide(color: _cogColor.withValues(alpha: 0.4)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
                child: Text(isSi ? 'සැලැස්ම' : 'Care Plan'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDomainValueChip({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            '$label: ',
            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
          ),
          Text(
            value,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: color),
          ),
        ],
      ),
    );
  }

  // ============================================================================
  // 7. MODALS: RESIDENT 3-DOMAIN REPORT & FACILITY EXECUTIVE REPORT
  // ============================================================================
  void _openResidentReportDialog(_ResidentAnalyticsRow r, bool isSi) {
    final dm = r.outcomeFor('diabetes');
    final cvd = r.outcomeFor('cvd');
    final fl = r.outcomeFor('fatty_liver');
    final name = r.displayName(isSi);

    final reportText = StringBuffer()
      ..writeln(isSi ? 'CAREVORA — නේවාසික ත්‍රි-අංශ වාර්තාව' : 'CAREVORA — RESIDENT 3-DOMAIN REPORT')
      ..writeln('${isSi ? 'නම' : 'Resident'}: $name (#${r.id}, ${isSi ? 'කාමරය' : 'Room'} ${r.roomNumber})')
      ..writeln('${isSi ? 'මධ්‍යස්ථානය' : 'Facility'}: ${r.elderHomeName}')
      ..writeln('----------------------------------------')
      ..writeln('${isSi ? '1. මතක පරීක්ෂාව (Cognitive)' : '1. Cognitive Accuracy'}: ${r.cognitiveScore != null ? '${r.cognitiveScore!.toStringAsFixed(1)}%' : '--'}')
      ..writeln('${isSi ? '2. මානසික සුවතාවය (Emotional)' : '2. Emotional Wellness'}: ${r.emotionalScore != null ? '${r.emotionalScore!.toStringAsFixed(1)}%' : '--'}')
      ..writeln('${isSi ? '3. ශරීර සෞඛ්‍යය (Metabolic)' : '3. Metabolic Screening'}: ${r.latestMetabolic != null ? '${r.metabolicHealthScore?.toStringAsFixed(0) ?? '--'}% index' : (isSi ? 'පරීක්ෂා කර නැත' : 'Not Screened')}')
      ..writeln('   • Diabetes: ${dm?.riskTier?.toUpperCase() ?? '--'} (${dm?.probability != null ? '${(dm!.probability! * 100).toStringAsFixed(0)}%' : '--'})')
      ..writeln('   • CVD: ${cvd?.riskTier?.toUpperCase() ?? '--'} (${cvd?.probability != null ? '${(cvd!.probability! * 100).toStringAsFixed(0)}%' : '--'})')
      ..writeln('   • Fatty Liver: ${fl?.riskTier?.toUpperCase() ?? '--'} (${fl?.probability != null ? '${(fl!.probability! * 100).toStringAsFixed(0)}%' : '--'})');

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [_cogColor, _metaColor]),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(LucideIcons.fileBarChart2, color: Colors.white, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            Text(
                              isSi
                                  ? 'කාමරය ${r.roomNumber} • ${r.elderHomeName}'
                                  : 'Room ${r.roomNumber} • ${r.elderHomeName}',
                              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 16),

                  // 3 Domain Tiles
                  _buildModalDomainTile(
                    icon: LucideIcons.brain,
                    color: _cogColor,
                    title: isSi ? 'මතක සෞඛ්‍යය (Cognitive)' : 'Cognitive Health',
                    value: r.cognitiveScore != null ? '${r.cognitiveScore!.toStringAsFixed(1)}%' : '--',
                    subtitle: r.cognitiveScore != null
                        ? (isSi ? 'මෑත මතක පරීක්ෂණ ලකුණු' : 'Latest memory & thinking checkup score')
                        : (isSi ? 'තවම පරීක්ෂා කර නැත' : 'Not checked yet'),
                  ),
                  const SizedBox(height: 10),
                  _buildModalDomainTile(
                    icon: LucideIcons.heartPulse,
                    color: _emoColor,
                    title: isSi ? 'මානසික සුවය (Emotional)' : 'Emotional Health',
                    value: r.emotionalScore != null ? '${r.emotionalScore!.toStringAsFixed(1)}%' : '--',
                    subtitle: r.emotionalScore != null
                        ? (isSi ? 'මානසික සුවතාවය සහ සමාජ සබඳතා ලකුණු' : 'Latest mood & social wellness score')
                        : (isSi ? 'තවම පරීක්ෂා කර නැත' : 'Not checked yet'),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDFA),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF99F6E4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(LucideIcons.activity, size: 17, color: _metaColor),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isSi ? 'ශරීර සෞඛ්‍යය (Metabolic)' : 'Metabolic Health Check',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                            ),
                            Text(
                              r.metabolicHealthScore != null
                                  ? '${r.metabolicHealthScore!.toStringAsFixed(0)}%'
                                  : (isSi ? 'පරීක්ෂා නැත' : 'Not Checked'),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                color: _metaColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (r.latestMetabolic == null)
                          Text(
                            isSi
                                ? 'මෙම නේවාසිකයා සඳහා තවම ශරීර සෞඛ්‍ය පරීක්ෂාවක් කර නොමැත.'
                                : 'No metabolic checkup recorded yet for this resident.',
                            style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                          )
                        else
                          Row(
                            children: [
                              Expanded(child: _buildMiniOutcomeBadge(isSi ? 'දියවැඩියාව' : 'Diabetes', dm, isSi)),
                              const SizedBox(width: 8),
                              Expanded(child: _buildMiniOutcomeBadge(isSi ? 'හෘද රෝග' : 'Heart', cvd, isSi)),
                              const SizedBox(width: 8),
                              Expanded(child: _buildMiniOutcomeBadge(isSi ? 'අක්මාව' : 'Fatty Liver', fl, isSi)),
                            ],
                          ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.end,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: reportText.toString()));
                          if (ctx.mounted) {
                            Navigator.of(ctx).pop();
                          }
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  isSi ? 'වාර්තාව පිටපත් කරන ලදී!' : 'Clinical report copied to clipboard!',
                                ),
                                backgroundColor: _metaColor,
                              ),
                            );
                          }
                        },
                        icon: const Icon(LucideIcons.copy, size: 15),
                        label: Text(isSi ? 'වාර්තාව පිටපත් කරන්න' : 'Copy Report'),
                      ),
                      ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          context.go('/dashboard/metabolic?residentId=${r.id}');
                        },
                        icon: const Icon(LucideIcons.activity, size: 15),
                        label: Text(isSi ? 'ශරීර පරීක්ෂාව' : 'Metabolic'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _metaColor,
                          foregroundColor: Colors.white,
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          context.go('/dashboard/care-plans?residentId=${r.id}');
                        },
                        icon: const Icon(LucideIcons.clipboardList, size: 15),
                        label: Text(isSi ? 'සත්කාර සැලැස්ම' : 'Care Plan'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _cogColor,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModalDomainTile({
    required IconData icon,
    required Color color,
    required String title,
    required String value,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                ),
                Text(subtitle, style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
              ],
            ),
          ),
          Text(
            value,
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniOutcomeBadge(String title, MetabolicOutcomeResult? outcome, bool isSi) {
    final t = (outcome?.riskTier ?? '').toLowerCase();
    final c = t == 'high'
        ? _highColor
        : (t == 'watch' || t == 'moderate' ? _modColor : (t == 'low' ? _lowColor : const Color(0xFF64748B)));
    final tierLabel = outcome == null
        ? '--'
        : (t == 'high'
            ? (isSi ? 'ඉහළ' : 'High')
            : (t == 'watch' ? (isSi ? 'අවධානය' : 'Watch') : (isSi ? 'අඩු' : 'Low')));
    final probStr = outcome?.probability != null ? '${(outcome!.probability! * 100).toStringAsFixed(0)}%' : '';

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Text(title, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF475569))),
          const SizedBox(height: 3),
          Text(tierLabel, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: c)),
          if (probStr.isNotEmpty)
            Text(probStr, style: const TextStyle(fontSize: 10, color: Color(0xFF64748B))),
        ],
      ),
    );
  }

  void _openFacilityReportDialog(String facilityName, bool isSi) {
    final text = _buildExecutiveSummaryText(isSi, facilityName);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(LucideIcons.fileText, color: _metaColor, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                isSi ? 'මධ්‍යස්ථාන සාරාංශ වාර්තාව' : 'Facility Executive Summary',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: SelectableText(
              text,
              style: const TextStyle(fontSize: 12.5, height: 1.5, color: Color(0xFF1E293B)),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(isSi ? 'වසන්න' : 'Close'),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (ctx.mounted) {
                Navigator.of(ctx).pop();
              }
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      isSi ? 'සමස්ත වාර්තාව පිටපත් කරන ලදී!' : 'Facility report copied to clipboard!',
                    ),
                    backgroundColor: _metaColor,
                  ),
                );
              }
            },
            icon: const Icon(LucideIcons.copy, size: 15),
            label: Text(isSi ? 'පිටපත් කරන්න' : 'Copy Summary'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4F46E5),
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState(bool isSi) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 64),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          const CircularProgressIndicator(color: _metaColor),
          const SizedBox(height: 16),
          Text(
            isSi
                ? 'මතක, මානසික සහ ශරීර සෞඛ්‍ය දත්ත සජීවීව විශ්ලේෂණය කරමින්...'
                : 'Aggregating live Cognitive, Emotional & Metabolic analytics...',
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard(bool isSi) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.alertTriangle, color: _highColor, size: 24),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              _errorMessage ?? (isSi ? 'දත්ත ලබා ගැනීමට නොහැකි විය.' : 'Failed to load analytics.'),
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFF991B1B)),
            ),
          ),
          ElevatedButton(
            onPressed: _fetchAllAnalytics,
            style: ElevatedButton.styleFrom(backgroundColor: _highColor, foregroundColor: Colors.white),
            child: Text(isSi ? 'නැවත උත්සාහ කරන්න' : 'Retry'),
          ),
        ],
      ),
    );
  }
}

/// Custom circular progress gauge for the Composite Facility Wellness Index.
class _RadialGaugePainter extends CustomPainter {
  final double fraction;
  final Color color;
  final Color trackColor;

  const _RadialGaugePainter({
    required this.fraction,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 6;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7.5
      ..strokeCap = StrokeCap.round;

    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7.5
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);
    final sweep = 2 * math.pi * fraction.clamp(0.0, 1.0);
    if (sweep > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        sweep,
        false,
        arcPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RadialGaugePainter oldDelegate) =>
      oldDelegate.fraction != fraction || oldDelegate.color != color;
}

/// Bespoke animated analytics backdrop for Reports & Analytics:
/// Subtle clinical telemetry spline waves, constellation data nodes,
/// and soft rising mini bar-graph silhouettes in the outer gutters.
class _ReportsAnalyticsBackdrop extends StatefulWidget {
  const _ReportsAnalyticsBackdrop();

  @override
  State<_ReportsAnalyticsBackdrop> createState() => _ReportsAnalyticsBackdropState();
}

class _ReportsAnalyticsBackdropState extends State<_ReportsAnalyticsBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 24),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) => CustomPaint(
          painter: _ReportsAnalyticsBackdropPainter(t: _ctrl.value),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _ReportsAnalyticsBackdropPainter extends CustomPainter {
  final double t;

  const _ReportsAnalyticsBackdropPainter({required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final angle = t * 2 * math.pi;

    // 1. Soft executive corner aura washes (ocean-indigo, teal, coral)
    _drawGlow(
      canvas,
      Offset(size.width * 0.06 + math.sin(angle) * 20, size.height * 0.14),
      210,
      const Color(0xFF6366F1).withValues(alpha: 0.09),
    );
    _drawGlow(
      canvas,
      Offset(size.width * 0.94 + math.cos(angle) * 20, size.height * 0.24),
      220,
      const Color(0xFF0D9488).withValues(alpha: 0.09),
    );
    _drawGlow(
      canvas,
      Offset(size.width * 0.92, size.height * 0.85 + math.sin(angle * 0.8) * 18),
      220,
      const Color(0xFFEC4899).withValues(alpha: 0.075),
    );

    // 2. Flowing telemetry spline ribbons across top and bottom edges
    _drawTelemetryWave(
      canvas,
      size,
      baseY: size.height * 0.22,
      amplitude: 16,
      phase: angle,
      color: const Color(0xFF6366F1).withValues(alpha: 0.10),
    );
    _drawTelemetryWave(
      canvas,
      size,
      baseY: size.height * 0.78,
      amplitude: 18,
      phase: -angle * 0.85 + 1.2,
      color: const Color(0xFF0D9488).withValues(alpha: 0.10),
    );

    // 3. Constellation data nodes in left & right side margins
    final leftNodes = [
      Offset(18 + math.sin(angle) * 5, size.height * 0.34),
      Offset(42 + math.cos(angle * 1.1) * 6, size.height * 0.44),
      Offset(22 + math.sin(angle * 0.9) * 5, size.height * 0.56),
    ];
    final rightNodes = [
      Offset(size.width - 20 + math.cos(angle) * 5, size.height * 0.38),
      Offset(size.width - 44 + math.sin(angle * 1.1) * 6, size.height * 0.50),
      Offset(size.width - 24 + math.cos(angle * 0.8) * 5, size.height * 0.62),
    ];
    _drawConstellation(canvas, leftNodes, const Color(0xFF6366F1));
    _drawConstellation(canvas, rightNodes, const Color(0xFF0D9488));

    // 4. Subtle animated mini bar-chart equalizer clusters on far bottom corners
    _drawMiniBars(
      canvas,
      Offset(14, size.height * 0.88),
      angle,
      const Color(0xFF0D9488).withValues(alpha: 0.16),
    );
    _drawMiniBars(
      canvas,
      Offset(size.width - 52, size.height * 0.14),
      angle + 1.8,
      const Color(0xFFEC4899).withValues(alpha: 0.15),
    );
  }

  void _drawGlow(Canvas canvas, Offset c, double r, Color color) {
    final p = Paint()
      ..shader = RadialGradient(
        colors: [color, color.withValues(alpha: 0.0)],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, p);
  }

  void _drawTelemetryWave(
    Canvas canvas,
    Size size, {
    required double baseY,
    required double amplitude,
    required double phase,
    required Color color,
  }) {
    final path = Path();
    const steps = 48;
    for (int i = 0; i <= steps; i++) {
      final x = size.width * (i / steps);
      final y = baseY +
          math.sin((i / steps) * 4 * math.pi + phase) * amplitude +
          math.cos((i / steps) * 2 * math.pi - phase * 0.6) * (amplitude * 0.45);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  void _drawConstellation(Canvas canvas, List<Offset> pts, Color color) {
    final linePaint = Paint()
      ..color = color.withValues(alpha: 0.14)
      ..strokeWidth = 1.1;
    for (int i = 0; i < pts.length - 1; i++) {
      canvas.drawLine(pts[i], pts[i + 1], linePaint);
    }
    for (final pt in pts) {
      canvas.drawCircle(pt, 5.5, Paint()..color = color.withValues(alpha: 0.10));
      canvas.drawCircle(pt, 2.5, Paint()..color = color.withValues(alpha: 0.34));
    }
  }

  void _drawMiniBars(Canvas canvas, Offset origin, double phase, Color color) {
    final p = Paint()..color = color;
    for (int i = 0; i < 4; i++) {
      final h = 10.0 + 16.0 * (0.5 + 0.5 * math.sin(phase * 2.0 + i * 0.9));
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(origin.dx + i * 9.0, origin.dy - h, 5.5, h),
        const Radius.circular(3),
      );
      canvas.drawRRect(rect, p);
    }
  }

  @override
  bool shouldRepaint(covariant _ReportsAnalyticsBackdropPainter oldDelegate) =>
      oldDelegate.t != t;
}
