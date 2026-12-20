import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// Compact profile badge displaying player gender (`Male`, `Female`, or `Other`).
class GenderBadge extends StatelessWidget {
  final String gender;

  const GenderBadge({super.key, required this.gender});

  /// Canonical display label for stored gender values, or empty if unset.
  static String normalizeLabel(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'male':
      case 'm':
        return 'Male';
      case 'female':
      case 'f':
        return 'Female';
      case 'other':
        return 'Other';
      default:
        return '';
    }
  }

  static ({IconData icon, Color color}) styleFor(String normalized) {
    switch (normalized) {
      case 'Female':
        return (icon: Icons.female_rounded, color: const Color(0xFFEC4899));
      case 'Other':
        return (
          icon: Icons.transgender_rounded,
          color: const Color(0xFF8B5CF6),
        );
      default:
        return (icon: Icons.male_rounded, color: const Color(0xFF3B82F6));
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = normalizeLabel(gender);
    if (label.isEmpty) return const SizedBox.shrink();

    final style = styleFor(label);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
      decoration: BoxDecoration(
        color: style.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(100.r),
        border: Border.all(color: style.color.withValues(alpha: 0.32)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 11.sp, color: style.color),
          SizedBox(width: 3.w),
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5.sp,
              fontWeight: FontWeight.w800,
              color: style.color,
            ),
          ),
        ],
      ),
    );
  }
}
