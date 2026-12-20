import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../core/theme/app_theme.dart';

enum FollowRelationState { follow, followBack, following }

/// Shared helpers for resolving Follow / Follow Back / Following labels and icons.
class FollowStatusHelper {
  FollowStatusHelper._();

  static FollowRelationState resolveState({
    required bool isFollowing,
    required bool followsYou,
  }) {
    if (isFollowing) return FollowRelationState.following;
    if (followsYou) return FollowRelationState.followBack;
    return FollowRelationState.follow;
  }

  static String primaryLabel(FollowRelationState state) {
    switch (state) {
      case FollowRelationState.following:
        return 'FOLLOWING';
      case FollowRelationState.followBack:
        return 'FOLLOW BACK';
      case FollowRelationState.follow:
        return 'FOLLOW';
    }
  }

  static String compactLabel(FollowRelationState state) {
    switch (state) {
      case FollowRelationState.following:
        return 'Following';
      case FollowRelationState.followBack:
        return 'Follow Back';
      case FollowRelationState.follow:
        return 'Follow';
    }
  }

  static IconData iconFor(FollowRelationState state) {
    switch (state) {
      case FollowRelationState.following:
        return Icons.check_rounded;
      case FollowRelationState.followBack:
        return Icons.person_add_alt_1_rounded;
      case FollowRelationState.follow:
        return Icons.person_add_alt_1_rounded;
    }
  }
}

/// Compact Gen-Z pill button used in Followers lists and Follow notifications.
class CompactFollowButton extends StatelessWidget {
  final FollowRelationState state;
  final bool isLoading;
  final VoidCallback? onTap;

  const CompactFollowButton({
    super.key,
    required this.state,
    this.isLoading = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final muted = state == FollowRelationState.following;
    final label = FollowStatusHelper.compactLabel(state);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isLoading ? null : onTap,
        borderRadius: BorderRadius.circular(100.r),
        child: Ink(
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
          decoration: BoxDecoration(
            gradient: muted
                ? null
                : const LinearGradient(
                    colors: [Color(0xFFFF7A1A), Color(0xFFFF4D00)],
                  ),
            color: muted ? th.containerColor : null,
            borderRadius: BorderRadius.circular(100.r),
            border: muted ? Border.all(color: th.borderColor) : null,
            boxShadow: muted
                ? null
                : [
                    BoxShadow(
                      color: AppTheme.primaryOrange.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: isLoading
              ? SizedBox(
                  width: 14.w,
                  height: 14.w,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: muted ? th.textPrimary : Colors.white,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      FollowStatusHelper.iconFor(state),
                      size: 13.sp,
                      color: muted ? th.textPrimary : Colors.white,
                    ),
                    SizedBox(width: 4.w),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w800,
                        color: muted ? th.textPrimary : Colors.white,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
