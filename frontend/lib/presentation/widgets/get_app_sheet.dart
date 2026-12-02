import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';

/// Compact "Get App" CTA button shown in the web Home AppBar in place of chat.
class GetAppButton extends StatelessWidget {
  final VoidCallback? onTap;

  const GetAppButton({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(right: 10.w, left: 2.w),
      child: Center(
        child: Tooltip(
          message: 'Download ScorePartner App',
          child: Material(
            color: AppTheme.primaryOrange,
            borderRadius: BorderRadius.circular(20.r),
            child: InkWell(
              onTap: onTap ?? () => showGetAppSheet(context),
              borderRadius: BorderRadius.circular(20.r),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 112, maxHeight: 36),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.download_rounded,
                          color: Colors.white,
                          size: 16.sp,
                        ),
                        SizedBox(width: 4.w),
                        Text(
                          'Get App',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens the Get App download sheet with Android and iOS options.
Future<void> showGetAppSheet(
  BuildContext context, {
  Future<void> Function(String url)? onLaunchUrl,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 480),
    builder: (_) => GetAppSheet(onLaunchUrl: onLaunchUrl),
  );
}

/// Modal sheet offering Android (Play Store / APK) and iOS (App Store) download links.
class GetAppSheet extends StatelessWidget {
  final Future<void> Function(String url)? onLaunchUrl;

  const GetAppSheet({super.key, this.onLaunchUrl});

  Future<void> _handleDownloadTap(
    BuildContext context, {
    required String label,
    required String url,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(content: Text('$label link coming soon')),
      );
      return;
    }

    if (onLaunchUrl != null) {
      Navigator.of(context).pop();
      await onLaunchUrl!(trimmed);
      return;
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null) {
      messenger.showSnackBar(
        SnackBar(content: Text('Invalid $label link')),
      );
      return;
    }

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        messenger.showSnackBar(
          SnackBar(content: Text('Could not open $label link')),
        );
        return;
      }
      if (context.mounted) Navigator.of(context).pop();
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not open $label link')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);

    return Container(
      decoration: BoxDecoration(
        color: th.sheetBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
      ),
      padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40.w,
                  height: 4.h,
                  decoration: BoxDecoration(
                    color: th.borderColor,
                    borderRadius: BorderRadius.circular(2.r),
                  ),
                ),
              ),
              SizedBox(height: 16.h),
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(10.w),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryOrange.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    child: Icon(
                      Icons.sports_cricket,
                      color: AppTheme.primaryOrange,
                      size: 24.sp,
                    ),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Get ${AppConstants.appName} App',
                          style: TextStyle(
                            fontSize: 18.sp,
                            fontWeight: FontWeight.bold,
                            color: th.textPrimary,
                          ),
                        ),
                        SizedBox(height: 2.h),
                        Text(
                          'Score matches, chat with players & get live updates on mobile',
                          style: TextStyle(
                            fontSize: 12.sp,
                            color: th.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close, color: th.iconColor),
                  ),
                ],
              ),
              SizedBox(height: 20.h),
              _DownloadOptionTile(
                icon: Icons.android_rounded,
                iconColor: Colors.green,
                title: 'Google Play',
                subtitle: 'Android app on Google Play Store',
                onTap: () => _handleDownloadTap(
                  context,
                  label: 'Google Play',
                  url: AppConstants.androidPlayStoreUrl,
                ),
              ),
              SizedBox(height: 10.h),
              _DownloadOptionTile(
                icon: Icons.file_download_outlined,
                iconColor: AppTheme.primaryOrange,
                title: 'Download APK',
                subtitle: 'Direct Android installer',
                onTap: () => _handleDownloadTap(
                  context,
                  label: 'APK download',
                  url: AppConstants.androidApkUrl,
                ),
              ),
              SizedBox(height: 10.h),
              _DownloadOptionTile(
                icon: Icons.apple,
                iconColor: th.textPrimary,
                title: 'App Store',
                subtitle: 'iOS app for iPhone & iPad',
                onTap: () => _handleDownloadTap(
                  context,
                  label: 'App Store',
                  url: AppConstants.iosAppStoreUrl,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DownloadOptionTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _DownloadOptionTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);

    return Material(
      color: th.containerColor,
      borderRadius: BorderRadius.circular(14.r),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14.r),
            border: Border.all(color: th.borderColor),
          ),
          child: Row(
            children: [
              Container(
                padding: EdgeInsets.all(10.w),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Icon(icon, color: iconColor, size: 22.sp),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15.sp,
                        fontWeight: FontWeight.w600,
                        color: th.textPrimary,
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12.sp,
                        color: th.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.open_in_new_rounded, size: 18.sp, color: th.iconColor),
            ],
          ),
        ),
      ),
    );
  }
}
