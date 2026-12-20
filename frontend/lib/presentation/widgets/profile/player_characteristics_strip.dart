import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/user_model.dart';
import 'gender_badge.dart';

/// Compact Gen-Z cricket vitals strip inside the profile header.
class PlayerCharacteristicsStrip extends StatelessWidget {
  final UserModel player;

  const PlayerCharacteristicsStrip({
    super.key,
    required this.player,
  });

  /// Matches a stored case-insensitive value against canonical dropdown options.
  static String matchOption(
    String raw,
    List<String> options, {
    String? fallback,
  }) {
    final trimmed = raw.trim().toLowerCase();
    for (final option in options) {
      if (option.toLowerCase() == trimmed) return option;
    }
    return fallback ?? options.first;
  }

  /// Formats stored values like `all-rounder` or `right-hand` nicely.
  static String formatLabel(String raw, {String fallback = 'Not set'}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return fallback;
    return trimmed
        .split(RegExp(r'\s+'))
        .map(
          (word) => word
              .split('-')
              .map(
                (part) => part.isEmpty
                    ? ''
                    : '${part[0].toUpperCase()}${part.substring(1).toLowerCase()}',
              )
              .join('-'),
        )
        .join(' ');
  }

  /// Returns age text (`20 yrs`) from `age` or a valid `dob` (never full DOB).
  static String formatAgeOnly(UserModel player, {DateTime? now}) {
    if (player.age > 0) return '${player.age} yrs';

    final referenceNow = now ?? DateTime.now();
    final dob = player.dob;
    final hasValidDob = dob != null &&
        dob.year >= 1940 &&
        dob.isBefore(referenceNow.subtract(const Duration(days: 365 * 4)));
    if (!hasValidDob) return '';

    var computed = referenceNow.year - dob.year;
    if (referenceNow.month < dob.month ||
        (referenceNow.month == dob.month && referenceNow.day < dob.day)) {
      computed--;
    }
    return computed > 0 ? '$computed yrs' : '';
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final roleText = player.role.trim().isNotEmpty
        ? player.role.trim().toUpperCase()
        : 'BATSMAN';
    final batText = player.battingStyle.trim().isNotEmpty
        ? formatLabel(player.battingStyle)
        : 'Right-Hand';
    final bowlText = formatLabel(player.bowlingStyle);
    final ageText = formatAgeOnly(player);

    final batColor = th.isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
    final bowlColor = th.isDark ? const Color(0xFF22D3EE) : const Color(0xFF0891B2);
    final ageColor = th.isDark ? const Color(0xFFA78BFA) : const Color(0xFF7C3AED);

    return Wrap(
      spacing: 6.w,
      runSpacing: 6.h,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // Playing Role Glow Pill
        Container(
          padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 3.5.h),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFFF7A1A), Color(0xFFFF4D00)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(100.r),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryOrange.withValues(alpha: 0.28),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.local_fire_department_rounded,
                size: 11.sp,
                color: Colors.white,
              ),
              SizedBox(width: 3.w),
              Flexible(
                child: Text(
                  roleText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 9.5.sp,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Batting Style Pill
        _buildTintedPill(
          accent: batColor,
          icon: Icons.sports_cricket_rounded,
          text: 'Bat · $batText',
        ),

        // Bowling Style Pill
        _buildTintedPill(
          accent: bowlColor,
          icon: Icons.speed_rounded,
          text: 'Bowl · $bowlText',
        ),

        // Gender Pill
        GenderBadge(gender: player.gender),

        // Age Only Pill
        if (ageText.isNotEmpty)
          _buildTintedPill(
            accent: ageColor,
            icon: Icons.bolt_rounded,
            text: ageText,
          ),
      ],
    );
  }

  Widget _buildTintedPill({
    required Color accent,
    required IconData icon,
    required String text,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(100.r),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11.sp, color: accent),
          SizedBox(width: 3.5.w),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5.sp,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
