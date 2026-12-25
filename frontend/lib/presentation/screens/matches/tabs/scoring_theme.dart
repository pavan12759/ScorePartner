import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Visual theme preset for the live score-entering screen ([LiveScoringScreen]
/// and [MatchScoringTab]).
class ScoringTheme {
  final String id;
  final String name;
  final String subtitle;
  final IconData icon;
  final bool isDark;
  final bool useStadiumBackdrop;

  // Screen & header surfaces
  final List<Color> backgroundGradient;
  final Color backdropOverlayColor;
  final Color appBarTitleColor;
  final Color appBarIconColor;
  final Color headerTextPrimary;
  final Color headerTextSecondary;

  // Score & players cards
  final Color cardBg;
  final Color cardBorder;
  final Color cardTextPrimary;
  final Color cardTextSecondary;
  final Color cardDivider;
  final Color scoreRunsColor;
  final Color sectionAccent;
  final Color bowlerFigureColor;

  // Badges & strips
  final Color inningsBadgeBg;
  final Color inningsBadgeText;
  final Color chasePillBg;
  final Color chasePillText;
  final Color powerplayBg;
  final Color powerplayBorder;
  final Color powerplayText;
  final Color testStripBg;
  final Color testStripBorder;
  final Color testPillBg;
  final Color testPillText;

  // Keypad & action buttons
  final Color keypadBg;
  final Color keypadBorder;
  final Color runBtnBg;
  final Color runBtnText;
  final Color runBtnBorder;
  final Color fourBtnBg;
  final Color fourBtnText;
  final Color sixBtnBg;
  final Color sixBtnText;
  final Color extraBtnBg;
  final Color extraBtnText;
  final Color extraBtnBorder;
  final Color wicketBtnBg;
  final Color wicketBtnText;
  final Color undoBtnBg;
  final Color undoBtnText;
  final Color undoBtnBorder;
  final Color miniDotBg;
  final Color miniDotText;

  // Status / completion panels
  final Color panelBg;
  final Color panelAccent;

  const ScoringTheme({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.icon,
    required this.isDark,
    this.useStadiumBackdrop = false,
    required this.backgroundGradient,
    required this.backdropOverlayColor,
    required this.appBarTitleColor,
    required this.appBarIconColor,
    required this.headerTextPrimary,
    required this.headerTextSecondary,
    required this.cardBg,
    required this.cardBorder,
    required this.cardTextPrimary,
    required this.cardTextSecondary,
    required this.cardDivider,
    required this.scoreRunsColor,
    required this.sectionAccent,
    required this.bowlerFigureColor,
    required this.inningsBadgeBg,
    required this.inningsBadgeText,
    required this.chasePillBg,
    required this.chasePillText,
    required this.powerplayBg,
    required this.powerplayBorder,
    required this.powerplayText,
    required this.testStripBg,
    required this.testStripBorder,
    required this.testPillBg,
    required this.testPillText,
    required this.keypadBg,
    required this.keypadBorder,
    required this.runBtnBg,
    required this.runBtnText,
    required this.runBtnBorder,
    required this.fourBtnBg,
    required this.fourBtnText,
    required this.sixBtnBg,
    required this.sixBtnText,
    required this.extraBtnBg,
    required this.extraBtnText,
    required this.extraBtnBorder,
    required this.wicketBtnBg,
    required this.wicketBtnText,
    required this.undoBtnBg,
    required this.undoBtnText,
    required this.undoBtnBorder,
    required this.miniDotBg,
    required this.miniDotText,
    required this.panelBg,
    required this.panelAccent,
  });

  List<Color> get previewSwatches => [
        backgroundGradient.first,
        panelAccent,
        cardBg,
        sixBtnBg,
      ];
}

/// Curated scoring themes tailored for night floodlights, bright daylight,
/// OLED dark mode, and classic pavilion scoring.
class ScoringThemes {
  ScoringThemes._();

  static const stadiumTurf = ScoringTheme(
    id: 'stadium_turf',
    name: 'Stadium Turf',
    subtitle: 'Classic emerald turf & crisp white cards',
    icon: Icons.stadium_rounded,
    isDark: false,
    useStadiumBackdrop: true,
    backgroundGradient: [Color(0xFF061E1A), Color(0xFF0B2F28)],
    backdropOverlayColor: Color(0xD9061E1A),
    appBarTitleColor: Color(0xFFFF6B00),
    appBarIconColor: Colors.white,
    headerTextPrimary: Colors.white,
    headerTextSecondary: Color(0xFFE2E8F0),
    cardBg: Colors.white,
    cardBorder: Color(0xFFE2E8F0),
    cardTextPrimary: Color(0xFF111827),
    cardTextSecondary: Color(0xFF64748B),
    cardDivider: Color(0xFFE2E8F0),
    scoreRunsColor: Color(0xFF16A34A),
    sectionAccent: Color(0xFF064132),
    bowlerFigureColor: Color(0xFF16A34A),
    inningsBadgeBg: Color(0xFF064132),
    inningsBadgeText: Colors.white,
    chasePillBg: Color(0xF2FFFFFF),
    chasePillText: Color(0xFF064132),
    powerplayBg: Color(0x99063A2D),
    powerplayBorder: Color(0x6622C55E),
    powerplayText: Colors.white,
    testStripBg: Color(0xFF1C1C22),
    testStripBorder: Color(0x3DFFFFFF),
    testPillBg: Color(0xFF23322E),
    testPillText: Colors.white,
    keypadBg: Colors.white,
    keypadBorder: Color(0xFFE2E8F0),
    runBtnBg: Colors.white,
    runBtnText: Color(0xFF111827),
    runBtnBorder: Color(0xFFE2E8F0),
    fourBtnBg: Color(0xFF2563EB),
    fourBtnText: Colors.white,
    sixBtnBg: Color(0xFF16A34A),
    sixBtnText: Colors.white,
    extraBtnBg: Color(0xFFFFF7ED),
    extraBtnText: Color(0xFFC2410C),
    extraBtnBorder: Color(0xFFFED7AA),
    wicketBtnBg: Color(0xFFDC2626),
    wicketBtnText: Colors.white,
    undoBtnBg: Colors.white,
    undoBtnText: Color(0xFF111827),
    undoBtnBorder: Color(0xFFE2E8F0),
    miniDotBg: Color(0xFFE2E8F0),
    miniDotText: Color(0xFF111827),
    panelBg: Color(0xFF1C1C22),
    panelAccent: Color(0xFFFF6B00),
  );

  static const daylightSun = ScoringTheme(
    id: 'daylight_sun',
    name: 'Daylight Sun',
    subtitle: 'High-contrast light mode for outdoor grounds',
    icon: Icons.wb_sunny_rounded,
    isDark: false,
    backgroundGradient: [Color(0xFFF3F6FA), Color(0xFFE6ECF4)],
    backdropOverlayColor: Color(0xFFF3F6FA),
    appBarTitleColor: Color(0xFFE65100),
    appBarIconColor: Color(0xFF0F172A),
    headerTextPrimary: Color(0xFF0F172A),
    headerTextSecondary: Color(0xFF475569),
    cardBg: Colors.white,
    cardBorder: Color(0xFFCBD5E1),
    cardTextPrimary: Color(0xFF0F172A),
    cardTextSecondary: Color(0xFF475569),
    cardDivider: Color(0xFFE2E8F0),
    scoreRunsColor: Color(0xFFE65100),
    sectionAccent: Color(0xFFE65100),
    bowlerFigureColor: Color(0xFF0F766E),
    inningsBadgeBg: Color(0xFF0F172A),
    inningsBadgeText: Colors.white,
    chasePillBg: Color(0xFFFFF3E0),
    chasePillText: Color(0xFF9A3412),
    powerplayBg: Color(0xFFDCFCE7),
    powerplayBorder: Color(0xFF86EFAC),
    powerplayText: Color(0xFF166534),
    testStripBg: Color(0xFF1E293B),
    testStripBorder: Color(0xFF334155),
    testPillBg: Color(0xFF334155),
    testPillText: Colors.white,
    keypadBg: Colors.white,
    keypadBorder: Color(0xFFCBD5E1),
    runBtnBg: Color(0xFFF8FAFC),
    runBtnText: Color(0xFF0F172A),
    runBtnBorder: Color(0xFFCBD5E1),
    fourBtnBg: Color(0xFF1D4ED8),
    fourBtnText: Colors.white,
    sixBtnBg: Color(0xFF15803D),
    sixBtnText: Colors.white,
    extraBtnBg: Color(0xFFFFEDD5),
    extraBtnText: Color(0xFF9A3412),
    extraBtnBorder: Color(0xFFFDBA74),
    wicketBtnBg: Color(0xFFB91C1C),
    wicketBtnText: Colors.white,
    undoBtnBg: Color(0xFFF1F5F9),
    undoBtnText: Color(0xFF0F172A),
    undoBtnBorder: Color(0xFFCBD5E1),
    miniDotBg: Color(0xFFE2E8F0),
    miniDotText: Color(0xFF0F172A),
    panelBg: Color(0xFF1E293B),
    panelAccent: Color(0xFFFF6B00),
  );

  static const broadcastDark = ScoringTheme(
    id: 'broadcast_dark',
    name: 'Broadcast Dark',
    subtitle: 'Sleek OLED night studio for floodlight games',
    icon: Icons.nightlight_round,
    isDark: true,
    backgroundGradient: [Color(0xFF090D16), Color(0xFF111827)],
    backdropOverlayColor: Color(0xFF090D16),
    appBarTitleColor: Color(0xFFFF8D48),
    appBarIconColor: Color(0xFFF8FAFC),
    headerTextPrimary: Color(0xFFF8FAFC),
    headerTextSecondary: Color(0xFF94A3B8),
    cardBg: Color(0xFF161F30),
    cardBorder: Color(0xFF26334D),
    cardTextPrimary: Color(0xFFF8FAFC),
    cardTextSecondary: Color(0xFF94A3B8),
    cardDivider: Color(0xFF26334D),
    scoreRunsColor: Color(0xFF34D399),
    sectionAccent: Color(0xFF34D399),
    bowlerFigureColor: Color(0xFF34D399),
    inningsBadgeBg: Color(0xFFFF8D48),
    inningsBadgeText: Color(0xFF090D16),
    chasePillBg: Color(0xFF1E293B),
    chasePillText: Color(0xFFFDE68A),
    powerplayBg: Color(0xFF064E3B),
    powerplayBorder: Color(0xFF10B981),
    powerplayText: Color(0xFFECFDF5),
    testStripBg: Color(0xFF161F30),
    testStripBorder: Color(0xFF26334D),
    testPillBg: Color(0xFF24324B),
    testPillText: Colors.white,
    keypadBg: Color(0xFF121927),
    keypadBorder: Color(0xFF26334D),
    runBtnBg: Color(0xFF1E293B),
    runBtnText: Color(0xFFF8FAFC),
    runBtnBorder: Color(0xFF334155),
    fourBtnBg: Color(0xFF2563EB),
    fourBtnText: Colors.white,
    sixBtnBg: Color(0xFF059669),
    sixBtnText: Colors.white,
    extraBtnBg: Color(0xFF2D1B10),
    extraBtnText: Color(0xFFFDBA74),
    extraBtnBorder: Color(0xFF7C2D12),
    wicketBtnBg: Color(0xFFDC2626),
    wicketBtnText: Colors.white,
    undoBtnBg: Color(0xFF1E293B),
    undoBtnText: Color(0xFFE2E8F0),
    undoBtnBorder: Color(0xFF334155),
    miniDotBg: Color(0xFF27354F),
    miniDotText: Color(0xFFF8FAFC),
    panelBg: Color(0xFF121927),
    panelAccent: Color(0xFFFF8D48),
  );

  static const midnightNeon = ScoringTheme(
    id: 'midnight_neon',
    name: 'Midnight Neon',
    subtitle: 'Electric cyan & mint highlights on true black',
    icon: Icons.bolt_rounded,
    isDark: true,
    backgroundGradient: [Color(0xFF05070B), Color(0xFF0B111E)],
    backdropOverlayColor: Color(0xFF05070B),
    appBarTitleColor: Color(0xFF00E5A3),
    appBarIconColor: Color(0xFFF8FAFC),
    headerTextPrimary: Color(0xFFF8FAFC),
    headerTextSecondary: Color(0xFF94A3B8),
    cardBg: Color(0xFF0F1624),
    cardBorder: Color(0xFF1E3A5F),
    cardTextPrimary: Color(0xFFF8FAFC),
    cardTextSecondary: Color(0xFF94A3B8),
    cardDivider: Color(0xFF1E293B),
    scoreRunsColor: Color(0xFF00E5A3),
    sectionAccent: Color(0xFF38BDF8),
    bowlerFigureColor: Color(0xFF00E5A3),
    inningsBadgeBg: Color(0xFF00E5A3),
    inningsBadgeText: Color(0xFF05070B),
    chasePillBg: Color(0xFF0F2942),
    chasePillText: Color(0xFF7DD3FC),
    powerplayBg: Color(0xFF062C2B),
    powerplayBorder: Color(0xFF00E5A3),
    powerplayText: Color(0xFFA7F3D0),
    testStripBg: Color(0xFF0F1624),
    testStripBorder: Color(0xFF1E3A5F),
    testPillBg: Color(0xFF162742),
    testPillText: Colors.white,
    keypadBg: Color(0xFF0B101B),
    keypadBorder: Color(0xFF1E3A5F),
    runBtnBg: Color(0xFF131C2E),
    runBtnText: Color(0xFFF8FAFC),
    runBtnBorder: Color(0xFF223554),
    fourBtnBg: Color(0xFF0284C7),
    fourBtnText: Colors.white,
    sixBtnBg: Color(0xFF00A878),
    sixBtnText: Colors.white,
    extraBtnBg: Color(0xFF1B1936),
    extraBtnText: Color(0xFFC4B5FD),
    extraBtnBorder: Color(0xFF4C1D95),
    wicketBtnBg: Color(0xFFE11D48),
    wicketBtnText: Colors.white,
    undoBtnBg: Color(0xFF131C2E),
    undoBtnText: Color(0xFFCBD5E1),
    undoBtnBorder: Color(0xFF223554),
    miniDotBg: Color(0xFF1E293B),
    miniDotText: Color(0xFFF8FAFC),
    panelBg: Color(0xFF0B101B),
    panelAccent: Color(0xFF00E5A3),
  );

  static const royalPavilion = ScoringTheme(
    id: 'royal_pavilion',
    name: 'Royal Pavilion',
    subtitle: 'Championship navy & gold Test match feel',
    icon: Icons.workspace_premium_rounded,
    isDark: false,
    backgroundGradient: [Color(0xFF0E1D42), Color(0xFF1B3168)],
    backdropOverlayColor: Color(0xFF0E1D42),
    appBarTitleColor: Color(0xFFFBBF24),
    appBarIconColor: Colors.white,
    headerTextPrimary: Colors.white,
    headerTextSecondary: Color(0xFFCBD5E1),
    cardBg: Color(0xFFFFFCF5),
    cardBorder: Color(0xFFFDE68A),
    cardTextPrimary: Color(0xFF0F172A),
    cardTextSecondary: Color(0xFF475569),
    cardDivider: Color(0xFFE5E7EB),
    scoreRunsColor: Color(0xFFB45309),
    sectionAccent: Color(0xFF1E3A8A),
    bowlerFigureColor: Color(0xFF0F766E),
    inningsBadgeBg: Color(0xFFD97706),
    inningsBadgeText: Colors.white,
    chasePillBg: Color(0xFFFEF3C7),
    chasePillText: Color(0xFF78350F),
    powerplayBg: Color(0xFF172554),
    powerplayBorder: Color(0xFFFBBF24),
    powerplayText: Color(0xFFFEF3C7),
    testStripBg: Color(0xFF111C3D),
    testStripBorder: Color(0x66FBBF24),
    testPillBg: Color(0xFF1E2F5E),
    testPillText: Colors.white,
    keypadBg: Color(0xFFFFFCF5),
    keypadBorder: Color(0xFFE2E8F0),
    runBtnBg: Colors.white,
    runBtnText: Color(0xFF0F172A),
    runBtnBorder: Color(0xFFCBD5E1),
    fourBtnBg: Color(0xFF1E40AF),
    fourBtnText: Colors.white,
    sixBtnBg: Color(0xFF15803D),
    sixBtnText: Colors.white,
    extraBtnBg: Color(0xFFFEF3C7),
    extraBtnText: Color(0xFF92400E),
    extraBtnBorder: Color(0xFFFCD34D),
    wicketBtnBg: Color(0xFF991B1B),
    wicketBtnText: Colors.white,
    undoBtnBg: Colors.white,
    undoBtnText: Color(0xFF0F172A),
    undoBtnBorder: Color(0xFFCBD5E1),
    miniDotBg: Color(0xFFE2E8F0),
    miniDotText: Color(0xFF0F172A),
    panelBg: Color(0xFF111C3D),
    panelAccent: Color(0xFFFBBF24),
  );

  static const sunsetTurf = ScoringTheme(
    id: 'sunset_turf',
    name: 'Sunset Dusk',
    subtitle: 'ScorePartner signature orange dusk palette',
    icon: Icons.wb_twilight_rounded,
    isDark: true,
    backgroundGradient: [Color(0xFF1E100A), Color(0xFF361A0E)],
    backdropOverlayColor: Color(0xFF1E100A),
    appBarTitleColor: Color(0xFFFF8D48),
    appBarIconColor: Colors.white,
    headerTextPrimary: Colors.white,
    headerTextSecondary: Color(0xFFFED7AA),
    cardBg: Color(0xFF28160F),
    cardBorder: Color(0xFF542C1B),
    cardTextPrimary: Color(0xFFFFF7ED),
    cardTextSecondary: Color(0xFFFDBA74),
    cardDivider: Color(0xFF432316),
    scoreRunsColor: Color(0xFFFF8D48),
    sectionAccent: Color(0xFFFF8D48),
    bowlerFigureColor: Color(0xFF4ADE80),
    inningsBadgeBg: Color(0xFFFF6B00),
    inningsBadgeText: Colors.white,
    chasePillBg: Color(0xFF3E2014),
    chasePillText: Color(0xFFFFEDD5),
    powerplayBg: Color(0xFF431407),
    powerplayBorder: Color(0xFFFB923C),
    powerplayText: Color(0xFFFFEDD5),
    testStripBg: Color(0xFF23130D),
    testStripBorder: Color(0xFF542C1B),
    testPillBg: Color(0xFF3A1E13),
    testPillText: Colors.white,
    keypadBg: Color(0xFF22120C),
    keypadBorder: Color(0xFF542C1B),
    runBtnBg: Color(0xFF331B12),
    runBtnText: Color(0xFFFFF7ED),
    runBtnBorder: Color(0xFF5C3120),
    fourBtnBg: Color(0xFF2563EB),
    fourBtnText: Colors.white,
    sixBtnBg: Color(0xFF16A34A),
    sixBtnText: Colors.white,
    extraBtnBg: Color(0xFF431E10),
    extraBtnText: Color(0xFFFDBA74),
    extraBtnBorder: Color(0xFF9A3412),
    wicketBtnBg: Color(0xFFDC2626),
    wicketBtnText: Colors.white,
    undoBtnBg: Color(0xFF331B12),
    undoBtnText: Color(0xFFFFEDD5),
    undoBtnBorder: Color(0xFF5C3120),
    miniDotBg: Color(0xFF432316),
    miniDotText: Color(0xFFFFF7ED),
    panelBg: Color(0xFF22120C),
    panelAccent: Color(0xFFFF8D48),
  );

  static const List<ScoringTheme> all = [
    stadiumTurf,
    daylightSun,
    broadcastDark,
    midnightNeon,
    royalPavilion,
    sunsetTurf,
  ];

  static ScoringTheme byId(String? id) {
    if (id == null || id.isEmpty) return stadiumTurf;
    for (final theme in all) {
      if (theme.id == id) return theme;
    }
    return stadiumTurf;
  }
}

/// Persists and broadcasts the user's selected score-entering theme.
class ScoringThemeController extends ChangeNotifier {
  static const String prefsKey = 'scoring_theme_id';

  static ScoringThemeController? _instance;
  static ScoringThemeController get instance =>
      _instance ??= ScoringThemeController._();

  ScoringThemeController._() {
    _loadSavedTheme();
  }

  ScoringTheme _current = ScoringThemes.stadiumTurf;
  ScoringTheme get current => _current;

  Future<void> _loadSavedTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedId = prefs.getString(prefsKey);
      final resolved = ScoringThemes.byId(savedId);
      if (resolved.id != _current.id) {
        _current = resolved;
        notifyListeners();
      }
    } catch (_) {
      // Keep default Stadium Turf if storage is unavailable (e.g. unit tests).
    }
  }

  Future<void> setTheme(ScoringTheme theme) async {
    if (_current.id == theme.id) return;
    _current = theme;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, theme.id);
    } catch (_) {}
  }

  @visibleForTesting
  void resetForTest([ScoringTheme theme = ScoringThemes.stadiumTurf]) {
    _current = theme;
    notifyListeners();
  }
}

/// Opens a bottom sheet letting the scorer switch between [ScoringThemes.all].
Future<void> showScoringThemePickerSheet(BuildContext context) {
  final controller = ScoringThemeController.instance;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => ListenableBuilder(
      listenable: controller,
      builder: (ctx, _) {
        final active = controller.current;
        final isDarkSheet = Theme.of(ctx).brightness == Brightness.dark;
        final sheetBg = isDarkSheet ? const Color(0xFF161B26) : Colors.white;
        final textPrimary =
            isDarkSheet ? Colors.white : const Color(0xFF0F172A);
        final textSecondary =
            isDarkSheet ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
        final borderCol =
            isDarkSheet ? const Color(0xFF283247) : const Color(0xFFE2E8F0);

        return Container(
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: borderCol,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Icon(
                        Icons.palette_rounded,
                        color: active.panelAccent,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Scoring Section Theme',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Pick a theme tuned for sunlight, stadium floodlights, or night scoring.',
                    style: TextStyle(fontSize: 12.5, color: textSecondary),
                  ),
                  const SizedBox(height: 16),
                  ...ScoringThemes.all.map((theme) {
                    final isSelected = theme.id == active.id;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        onTap: () async {
                          await controller.setTheme(theme);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? theme.panelAccent.withValues(alpha: 0.1)
                                : (isDarkSheet
                                    ? const Color(0xFF1F2737)
                                    : const Color(0xFFF8FAFC)),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected ? theme.panelAccent : borderCol,
                              width: isSelected ? 1.8 : 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              // Mini 4-swatch theme badge
                              Container(
                                width: 44,
                                height: 44,
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: theme.backgroundGradient,
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.25),
                                  ),
                                ),
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        _swatchDot(theme.panelAccent),
                                        _swatchDot(theme.sixBtnBg),
                                      ],
                                    ),
                                    Container(
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: theme.cardBg,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            theme.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14.5,
                                              color: textPrimary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Icon(
                                          theme.icon,
                                          size: 15,
                                          color: textSecondary,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      theme.subtitle,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                isSelected
                                    ? Icons.check_circle_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                color: isSelected
                                    ? theme.panelAccent
                                    : textSecondary.withValues(alpha: 0.5),
                                size: 22,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

Widget _swatchDot(Color color) {
  return Container(
    width: 12,
    height: 12,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
    ),
  );
}
