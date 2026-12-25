import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/image_utils.dart';
import '../../../data/models/user_model.dart';
import '../rank_badge.dart';
import 'player_characteristics_strip.dart';

/// Modern Gen-Z cricket athlete header card, KPI strip, and social connect tiles.
class GenZProfileHero extends StatelessWidget {
  final UserModel player;
  final String followerCount;
  final String followingCount;
  final String thirdStatCount;
  final String thirdStatLabel;
  final String primaryActionLabel;
  final IconData primaryActionIcon;
  final bool isPrimaryLoading;
  final bool isPrimaryMuted;
  final IconData secondaryActionIcon;
  final VoidCallback? onAvatarTap;
  final VoidCallback? onPrimaryAction;
  final VoidCallback? onSecondaryAction;
  final VoidCallback? onFollowersTap;
  final VoidCallback? onFollowingTap;
  final VoidCallback? onThirdStatTap;
  final VoidCallback? onInstagramTap;
  final VoidCallback? onCopySpPId;
  final String displaySpPId;
  final String? profileUrl;
  final VoidCallback? onCopyProfileUrl;
  final VoidCallback? onShareProfileCard;
  final String? formLabel;
  final IconData? formIcon;
  final Color? formColor;
  final bool followsYou;

  const GenZProfileHero({
    super.key,
    required this.player,
    required this.followerCount,
    required this.followingCount,
    required this.thirdStatCount,
    required this.thirdStatLabel,
    required this.primaryActionLabel,
    required this.primaryActionIcon,
    required this.secondaryActionIcon,
    required this.displaySpPId,
    this.profileUrl,
    this.onCopyProfileUrl,
    this.onShareProfileCard,
    this.isPrimaryLoading = false,
    this.isPrimaryMuted = false,
    this.onAvatarTap,
    this.onPrimaryAction,
    this.onSecondaryAction,
    this.onFollowersTap,
    this.onFollowingTap,
    this.onThirdStatTap,
    this.onInstagramTap,
    this.onCopySpPId,
    this.formLabel,
    this.formIcon,
    this.formColor,
    this.followsYou = false,
  });

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final isDark = th.isDark;
    final roleTitle =
        player.role.trim().isNotEmpty ? player.role.trim().toUpperCase() : 'CRICKETER';
    final locationLabel =
        player.location.trim().isNotEmpty ? player.location.trim().toUpperCase() : 'INDIA';
    final fallbackHandle = player.name.trim().isNotEmpty
        ? '@${player.name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '_')}'
        : '@player';
    final instaDisplay =
        player.instagramUrl.trim().isNotEmpty ? player.instagramUrl.trim() : fallbackHandle;
    final canTapInsta = player.instagramUrl.trim().isNotEmpty || onInstagramTap != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 6.h, 16.w, 4.h),
      child: Column(
        children: [
          // ── 1. Athlete Trading Card ──
          Container(
            padding: EdgeInsets.all(16.w),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? const [Color(0xFF13192D), Color(0xFF1B2340)]
                    : const [Color(0xFFFFFFFF), Color(0xFFFFF5EC)],
              ),
              borderRadius: BorderRadius.circular(24.r),
              border: Border.all(
                color: isDark
                    ? AppTheme.primaryOrange.withValues(alpha: 0.28)
                    : AppTheme.primaryOrange.withValues(alpha: 0.20),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.30)
                      : AppTheme.primaryOrange.withValues(alpha: 0.08),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Player Card Strip
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    runSpacing: 4.h,
                    spacing: 6.w,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFF6B00), Color(0xFFEC4899)],
                          ),
                          borderRadius: BorderRadius.circular(100.r),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.bolt_rounded, size: 11.sp, color: Colors.white),
                            SizedBox(width: 2.w),
                            Text(
                              'PLAYER CARD',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 8.5.sp,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (followsYou) ...[
                            Container(
                              padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 2.5.h),
                              decoration: BoxDecoration(
                                color: const Color(0xFF7C3AED).withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(100.r),
                                border: Border.all(
                                  color: const Color(0xFF7C3AED).withValues(alpha: 0.30),
                                ),
                              ),
                              child: Text(
                                'FOLLOWS YOU',
                                style: TextStyle(
                                  color: isDark
                                      ? const Color(0xFFC4B5FD)
                                      : const Color(0xFF6D28D9),
                                  fontSize: 8.5.sp,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            if (player.isVerified) SizedBox(width: 6.w),
                          ],
                          if (player.isVerified)
                            Container(
                              padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 2.5.h),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(100.r),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.verified_rounded,
                                    size: 11.sp,
                                    color: const Color(0xFF10B981),
                                  ),
                                  SizedBox(width: 3.w),
                                  Text(
                                    'VERIFIED',
                                    style: TextStyle(
                                      color: const Color(0xFF10B981),
                                      fontSize: 8.5.sp,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.5,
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

                SizedBox(height: 14.h),

                // Avatar + Identity + Characteristics Strip
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onTap: onAvatarTap,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 88.w,
                            height: 88.w,
                            padding: EdgeInsets.all(3.w),
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [
                                  Color(0xFFFF6B00),
                                  Color(0xFFEC4899),
                                  Color(0xFF7C3AED),
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                            ),
                            child: ClipOval(
                              child: Container(
                                color: th.cardBg,
                                child: ImageUtils.buildProfileImage(
                                  player.profileImageUrl,
                                  82.w,
                                  fallbackIcon: Icons.person_rounded,
                                  fallbackColor: th.textSecondary,
                                ),
                              ),
                            ),
                          ),
                          if (onAvatarTap != null)
                            Positioned(
                              bottom: -2,
                              right: -2,
                              child: Container(
                                padding: EdgeInsets.all(5.w),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFFFF7A1A), Color(0xFFFF4D00)],
                                  ),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: th.cardBg,
                                    width: 2,
                                  ),
                                ),
                                child: Icon(
                                  Icons.camera_alt_rounded,
                                  size: 12.sp,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(width: 14.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            player.name.trim().isNotEmpty ? player.name.trim() : 'Player',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 19.sp,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.3,
                              color: th.textPrimary,
                            ),
                          ),
                          SizedBox(height: 6.h),
                          PlayerCharacteristicsStrip(player: player),
                        ],
                      ),
                    ),
                  ],
                ),

                SizedBox(height: 14.h),

                // Stars, Form & Warrior Rank Ribbon
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : const Color(0xFFFFEFE2).withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(14.r),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : AppTheme.primaryOrange.withValues(alpha: 0.14),
                    ),
                  ),
                  child: Wrap(
                    spacing: 8.w,
                    runSpacing: 6.h,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // Stars badge
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF1A1A2E), Color(0xFF16213E)],
                          ),
                          borderRadius: BorderRadius.circular(100.r),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.star_rounded, size: 14.sp, color: const Color(0xFFFFD700)),
                            SizedBox(width: 4.w),
                            Text(
                              '${player.stars} STARS',
                              style: TextStyle(
                                fontSize: 10.5.sp,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ),
                      ),

                      if (formLabel != null && formColor != null)
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 5.h),
                          decoration: BoxDecoration(
                            color: formColor!.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(100.r),
                            border: Border.all(color: formColor!.withValues(alpha: 0.35)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (formIcon != null) ...[
                                Icon(formIcon, size: 12.sp, color: formColor),
                                SizedBox(width: 4.w),
                              ],
                              Text(
                                formLabel!,
                                style: TextStyle(
                                  fontSize: 10.sp,
                                  fontWeight: FontWeight.w800,
                                  color: formColor,
                                ),
                              ),
                            ],
                          ),
                        ),

                      RankBadge(
                        stars: player.stars,
                        unlockedTitles: player.unlockedTitles,
                        compact: true,
                      ),
                    ],
                  ),
                ),

                SizedBox(height: 12.h),

                // Passion / Location & Bio Quote
                Wrap(
                  spacing: 8.w,
                  runSpacing: 6.h,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _buildMiniTag(
                      th,
                      icon: Icons.sports_cricket_rounded,
                      text: 'PASSIONATE $roleTitle',
                      accent: AppTheme.primaryOrange,
                    ),
                    _buildMiniTag(
                      th,
                      icon: Icons.location_on_rounded,
                      text: locationLabel,
                      accent: const Color(0xFF06B6D4),
                    ),
                  ],
                ),

                if (player.bio.trim().isNotEmpty) ...[
                  SizedBox(height: 8.h),
                  Text(
                    player.bio.trim(),
                    style: TextStyle(
                      color: th.textPrimary,
                      fontSize: 12.5.sp,
                      height: 1.4,
                    ),
                  ),
                ],

                SizedBox(height: 14.h),

                // Action Row: Primary Gradient CTA + Secondary Icon Tile
                Row(
                  children: [
                    Expanded(
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: isPrimaryLoading ? null : onPrimaryAction,
                          borderRadius: BorderRadius.circular(14.r),
                          child: Ink(
                            padding: EdgeInsets.symmetric(vertical: 11.h),
                            decoration: BoxDecoration(
                              gradient: isPrimaryMuted
                                  ? null
                                  : const LinearGradient(
                                      colors: [Color(0xFFFF7A1A), Color(0xFFFF4D00)],
                                    ),
                              color: isPrimaryMuted ? th.containerColor : null,
                              borderRadius: BorderRadius.circular(14.r),
                              border: isPrimaryMuted
                                  ? Border.all(color: th.borderColor)
                                  : null,
                              boxShadow: isPrimaryMuted
                                  ? null
                                  : [
                                      BoxShadow(
                                        color: AppTheme.primaryOrange.withValues(alpha: 0.30),
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                            ),
                            child: Center(
                              child: isPrimaryLoading
                                  ? SizedBox(
                                      width: 16.w,
                                      height: 16.w,
                                      child: const CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          primaryActionIcon,
                                          size: 15.sp,
                                          color: isPrimaryMuted ? th.textPrimary : Colors.white,
                                        ),
                                        SizedBox(width: 6.w),
                                        Flexible(
                                          child: Text(
                                            primaryActionLabel,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 11.5.sp,
                                              color: isPrimaryMuted ? th.textPrimary : Colors.white,
                                              letterSpacing: 0.8,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 10.w),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: onSecondaryAction,
                        borderRadius: BorderRadius.circular(14.r),
                        child: Container(
                          width: 44.w,
                          height: 41.h,
                          decoration: BoxDecoration(
                            color: th.containerColor,
                            borderRadius: BorderRadius.circular(14.r),
                            border: Border.all(color: th.borderColor),
                          ),
                          child: Icon(
                            secondaryActionIcon,
                            size: 18.sp,
                            color: th.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          SizedBox(height: 12.h),

          // ── 2. Followers / Following / Teams Strip ──
          Container(
            padding: EdgeInsets.symmetric(vertical: 12.h, horizontal: 8.w),
            decoration: BoxDecoration(
              color: th.cardBg,
              borderRadius: BorderRadius.circular(18.r),
              border: Border.all(color: th.borderColor),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.18)
                      : Colors.black.withValues(alpha: 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: _buildKpiTile(
                    th,
                    count: followerCount,
                    label: 'FOLLOWERS',
                    onTap: onFollowersTap,
                  ),
                ),
                Container(width: 1, height: 30.h, color: th.dividerColor),
                Expanded(
                  child: _buildKpiTile(
                    th,
                    count: followingCount,
                    label: 'FOLLOWING',
                    onTap: onFollowingTap,
                  ),
                ),
                Container(width: 1, height: 30.h, color: th.dividerColor),
                Expanded(
                  child: _buildKpiTile(
                    th,
                    count: thirdStatCount,
                    label: thirdStatLabel,
                    onTap: onThirdStatTap,
                  ),
                ),
              ],
            ),
          ),

          SizedBox(height: 10.h),

          // ── 3. Dual Connect Cards (Instagram & ScorePartner ID) ──
          Row(
            children: [
              Expanded(
                child: _buildConnectCard(
                  th,
                  icon: Icons.camera_alt_rounded,
                  accent: const Color(0xFFEC4899),
                  label: 'INSTAGRAM',
                  value: instaDisplay,
                  trailingIcon: Icons.north_east_rounded,
                  onTap: canTapInsta ? onInstagramTap : null,
                ),
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: _buildConnectCard(
                  th,
                  icon: Icons.sports_cricket_rounded,
                  accent: AppTheme.primaryOrange,
                  label: 'SCOREPARTNER ID',
                  value: displaySpPId.isNotEmpty ? displaySpPId : 'N/A',
                  trailingIcon: displaySpPId.isNotEmpty ? Icons.copy_rounded : null,
                  onTap: displaySpPId.isNotEmpty ? onCopySpPId : null,
                ),
              ),
            ],
          ),

          if (profileUrl != null && profileUrl!.trim().isNotEmpty) ...[
            SizedBox(height: 10.h),
            _buildProfileLinkBar(
              th,
              url: profileUrl!.trim(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProfileLinkBar(
    ThemeHelper th, {
    required String url,
  }) {
    const accent = Color(0xFF0EA5E9);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onCopyProfileUrl ?? onShareProfileCard,
        borderRadius: BorderRadius.circular(16.r),
        child: Ink(
          padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 9.h),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: th.isDark ? 0.12 : 0.06),
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(color: accent.withValues(alpha: 0.24)),
          ),
          child: Row(
            children: [
              Container(
                padding: EdgeInsets.all(6.w),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Icon(Icons.link_rounded, size: 15.sp, color: accent),
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PLAYER PROFILE LINK',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 8.5.sp,
                        fontWeight: FontWeight.w800,
                        color: th.textSecondary,
                        letterSpacing: 0.5,
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      url,
                      key: const ValueKey<String>('profile_hero_link_text'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ],
                ),
              ),
              if (onCopyProfileUrl != null)
                IconButton(
                  key: const ValueKey<String>('profile_hero_copy_link_btn'),
                  tooltip: 'Copy profile link',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: BoxConstraints(minWidth: 32.w, minHeight: 32.w),
                  icon: Icon(Icons.copy_rounded, size: 15.sp, color: accent),
                  onPressed: onCopyProfileUrl,
                ),
              if (onShareProfileCard != null)
                IconButton(
                  key: const ValueKey<String>('profile_hero_share_card_btn'),
                  tooltip: 'View & share player card',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: BoxConstraints(minWidth: 32.w, minHeight: 32.w),
                  icon: Icon(
                    Icons.qr_code_2_rounded,
                    size: 17.sp,
                    color: AppTheme.primaryOrange,
                  ),
                  onPressed: onShareProfileCard,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMiniTag(
    ThemeHelper th, {
    required IconData icon,
    required String text,
    required Color accent,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(100.r),
        border: Border.all(color: accent.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11.5.sp, color: accent),
          SizedBox(width: 4.w),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: th.textPrimary,
                fontSize: 9.5.sp,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiTile(
    ThemeHelper th, {
    required String count,
    required String label,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12.r),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 2.h, horizontal: 4.w),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              count,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18.sp,
                fontWeight: FontWeight.w900,
                color: th.textPrimary,
              ),
            ),
            SizedBox(height: 2.h),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5.sp,
                fontWeight: FontWeight.w700,
                color: th.textSecondary,
                letterSpacing: 0.7,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConnectCard(
    ThemeHelper th, {
    required IconData icon,
    required Color accent,
    required String label,
    required String value,
    IconData? trailingIcon,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16.r),
        child: Ink(
          padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 10.h),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: th.isDark ? 0.12 : 0.07),
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(color: accent.withValues(alpha: 0.24)),
          ),
          child: Row(
            children: [
              Container(
                padding: EdgeInsets.all(6.w),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Icon(icon, size: 15.sp, color: accent),
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 8.5.sp,
                        fontWeight: FontWeight.w800,
                        color: th.textSecondary,
                        letterSpacing: 0.5,
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w800,
                        color: onTap != null ? accent : th.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailingIcon != null) ...[
                SizedBox(width: 4.w),
                Icon(trailingIcon, size: 13.sp, color: accent),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
