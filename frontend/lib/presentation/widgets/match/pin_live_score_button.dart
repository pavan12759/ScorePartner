import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/presentation/providers/floating_bubble_provider.dart';
import 'package:scorepatner/data/services/floating_bubble_channel.dart';

/// A reusable button/icon for pinning a live match to the floating bubble.
///
/// Usage: Place in app bar actions or match card context menu.
/// Only visible on Android for live matches.
class PinLiveScoreButton extends StatelessWidget {
  final String matchId;
  final String team1Name;
  final String team2Name;
  final bool isLive;

  /// If true, renders as an IconButton (for app bar).
  /// If false, renders as a full text button.
  final bool iconOnly;

  const PinLiveScoreButton({
    super.key,
    required this.matchId,
    required this.team1Name,
    required this.team2Name,
    this.isLive = true,
    this.iconOnly = true,
  });

  @override
  Widget build(BuildContext context) {
    // Only show on Android, for live matches
    if (kIsWeb || !Platform.isAndroid || !isLive) {
      return const SizedBox.shrink();
    }

    return Consumer<FloatingBubbleProvider>(
      builder: (context, provider, _) {
        final isPinned = provider.isMatchPinned(matchId);
        final isOtherPinned =
            provider.isActive && !isPinned && provider.pinnedMatchId != null;

        if (iconOnly) {
          return IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            iconSize: 20.sp,
            visualDensity: VisualDensity.compact,
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
              child: provider.isLoading
                  ? SizedBox(
                      key: const ValueKey('loading'),
                      width: 20.w,
                      height: 20.h,
                      child: const CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                      key: ValueKey(isPinned),
                      color: isPinned ? AppTheme.primaryOrange : ThemeHelper.of(context).textPrimary,
                    ),
            ),
            tooltip: isPinned ? 'Unpin Live Score' : 'Pin Live Score',
            onPressed: provider.isLoading
                ? null
                : () => _handleTap(context, provider, isPinned, isOtherPinned),
          );
        }

        // Full button variant
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: provider.isLoading
                ? null
                : () => _handleTap(context, provider, isPinned, isOtherPinned),
            borderRadius: BorderRadius.circular(12.r),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
              decoration: BoxDecoration(
                color: isPinned
                    ? AppTheme.primaryOrange.withValues(alpha: 0.1)
                    : ThemeHelper.of(context).containerColor,
                borderRadius: BorderRadius.circular(12.r),
                border: Border.all(
                  color: isPinned
                      ? AppTheme.primaryOrange.withValues(alpha: 0.3)
                      : ThemeHelper.of(context).borderColor,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: provider.isLoading
                        ? SizedBox(
                            key: const ValueKey('loading'),
                            width: 16.w,
                            height: 16.h,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppTheme.primaryOrange,
                            ),
                          )
                        : Icon(
                            isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                            key: ValueKey(isPinned),
                            size: 16.sp,
                            color: isPinned
                                ? AppTheme.primaryOrange
                                : ThemeHelper.of(context).textSecondary,
                          ),
                  ),
                  SizedBox(width: 8.w),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: Text(
                      isPinned ? 'Pinned ✓' : '📌 Pin Live Score',
                      key: ValueKey(isPinned),
                      style: TextStyle(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w600,
                        color: isPinned
                            ? AppTheme.primaryOrange
                            : ThemeHelper.of(context).textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleTap(
    BuildContext context,
    FloatingBubbleProvider provider,
    bool isPinned,
    bool isOtherPinned,
  ) async {
    if (isPinned) {
      // Unpin
      await provider.unpinMatch();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('📌 Live score unpinned'),
            duration: Duration(seconds: 2),
            backgroundColor: Colors.grey,
          ),
        );
      }
      return;
    }

    // If another match is pinned, ask for confirmation
    if (isOtherPinned) {
      final confirmed = await _showReplaceDialog(context);
      if (!confirmed || !context.mounted) return;
    }

    // Pin the match
    final success = await provider.pinMatch(matchId);
    if (!context.mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('📌 $team1Name vs $team2Name pinned!'),
          duration: const Duration(seconds: 2),
          backgroundColor: AppTheme.primaryOrange,
        ),
      );
    } else {
      // It failed, could be permission or foreground service error.
      // If permission is clearly denied, show explanation.
      final hasPerm = await FloatingBubbleChannel.instance.checkOverlayPermission();
      if (!hasPerm && context.mounted) {
        _showPermissionExplanation(context);
      } else if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to pin match. Check permissions or restart app.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<bool> _showReplaceDialog(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16.r),
            ),
            title: Row(
              children: [
                Icon(Icons.swap_horiz, color: AppTheme.primaryOrange),
                SizedBox(width: 8.w),
                const Expanded(child: Text('Replace Pinned Match?')),
              ],
            ),
            content: Text(
              'Another match is currently pinned. Replacing it will show $team1Name vs $team2Name instead.',
              style: TextStyle(fontSize: 14.sp, color: ThemeHelper.of(ctx).textSecondary),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(
                  'Cancel',
                  style: TextStyle(color: ThemeHelper.of(ctx).textSecondary),
                ),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryOrange,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                ),
                child: const Text('Replace'),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _showPermissionExplanation(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16.r),
        ),
        title: Row(
          children: [
            Icon(Icons.info_outline, color: AppTheme.primaryOrange),
            SizedBox(width: 8.w),
            const Expanded(child: Text('Permission Required')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ScorePartner needs the "Display over other apps" permission to show live scores while you use other apps.',
              style: TextStyle(fontSize: 14.sp, color: ThemeHelper.of(ctx).textSecondary),
            ),
            SizedBox(height: 12.h),
            Text(
              'Please go to Settings → Apps → ScorePartner → Display over other apps and enable it.',
              style: TextStyle(
                fontSize: 13.sp,
                color: ThemeHelper.of(ctx).textSecondary,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Got it',
              style: TextStyle(color: AppTheme.primaryOrange),
            ),
          ),
        ],
      ),
    );
  }
}
