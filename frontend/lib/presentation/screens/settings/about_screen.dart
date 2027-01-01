import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:scorepatner/core/theme/app_theme.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);

    return Scaffold(
      backgroundColor: th.scaffoldBg,
      appBar: AppBar(
        title: const Text('About'),
        backgroundColor: th.appBarBg,
        elevation: 0,
        iconTheme: IconThemeData(color: th.textPrimary),
        titleTextStyle: TextStyle(
          color: th.appBarTitle,
          fontSize: 18.sp,
          fontWeight: FontWeight.bold,
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(vertical: 24.h),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: EdgeInsets.all(20.w),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryOrange.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.sports_cricket, size: 60.sp, color: AppTheme.primaryOrange),
                ),
                SizedBox(height: 24.h),
                Text(
                  'ScorePartner',
                  style: TextStyle(
                    fontSize: 24.sp,
                    fontWeight: FontWeight.bold,
                    color: th.textPrimary,
                  ),
                ),
                SizedBox(height: 8.h),
                Text(
                  'Version 1.0.0',
                  style: TextStyle(
                    fontSize: 14.sp,
                    color: th.textSecondary,
                  ),
                ),
                SizedBox(height: 32.h),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 40.w),
                  child: Text(
                    'ScorePartner is your ultimate companion for scoring cricket matches, managing teams, and tracking player careers seamlessly.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14.sp,
                      color: th.textPrimary.withValues(alpha: 0.85),
                      height: 1.5,
                    ),
                  ),
                ),
                SizedBox(height: 60.h),
                Text(
                  'Founded by Pasula Pavan',
                  style: TextStyle(
                    fontSize: 13.sp,
                    color: th.textSecondary,
                  ),
                ),
                SizedBox(height: 8.h),
                Text(
                  '© 2026 ScorePartner. All rights reserved.',
                  style: TextStyle(
                    fontSize: 12.sp,
                    color: th.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
