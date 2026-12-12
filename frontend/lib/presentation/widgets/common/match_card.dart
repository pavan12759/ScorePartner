import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/services/test_match_engine.dart';
import 'package:scorepatner/core/theme/app_theme.dart';

class MatchCard extends StatelessWidget {
  final MatchModel? match;
  final VoidCallback onTap;

  const MatchCard({super.key, required this.match, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    if (match == null) {
      return _buildLoadingCard(context);
    }

    return Container(
      width: 280.w,
      margin: EdgeInsets.only(right: 12.w),
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
        color: th.cardBg,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16.r),
          child: Padding(
            padding: EdgeInsets.all(16.w),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Match Status Badge
                _buildStatusBadge(),
                SizedBox(height: 12.h),

                // Match Name
                Text(
                  match!.matchName.toUpperCase(),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14.sp,
                    color: th.textPrimary,
                    letterSpacing: 0.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: 12.h),

                // Teams
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            match!.team1Name,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.sp,
                              color: th.textSecondary,
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (match!.status == 'live' || match!.status == 'completed') ...[
                            SizedBox(height: 6.h),
                            Text(
                              match!.matchFormat == 'Test'
                                  ? TestMatchEngine.groupedTeamScoreDisplay(match!, 'team1')
                                  : match!.team1Score.scoreDisplay,
                              style: TextStyle(
                                fontSize: match!.matchFormat == 'Test' ? 16.sp : 20.sp,
                                fontWeight: FontWeight.bold,
                                color: th.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (match!.matchFormat != 'Test' || match!.currentBattingTeam == 'team1')
                              Text(
                                '(${match!.team1Score.oversDisplay} ov)',
                                style: TextStyle(
                                  fontSize: 11.sp,
                                  color: AppTheme.primaryOrange,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryOrange.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8.r),
                        border: Border.all(color: AppTheme.primaryOrange.withValues(alpha: 0.3)),
                      ),
                      child: Text(
                        'VS',
                        style: TextStyle(
                          fontSize: 10.sp,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryOrange,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            match!.team2Name,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.sp,
                              color: th.textSecondary,
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (match!.status == 'live' || match!.status == 'completed') ...[
                            SizedBox(height: 6.h),
                            Text(
                              match!.matchFormat == 'Test'
                                  ? TestMatchEngine.groupedTeamScoreDisplay(match!, 'team2')
                                  : match!.team2Score.scoreDisplay,
                              style: TextStyle(
                                fontSize: match!.matchFormat == 'Test' ? 16.sp : 20.sp,
                                fontWeight: FontWeight.bold,
                                color: th.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (match!.matchFormat != 'Test' || match!.currentBattingTeam == 'team2')
                              Text(
                                '(${match!.team2Score.oversDisplay} ov)',
                                style: TextStyle(
                                  fontSize: 11.sp,
                                  color: AppTheme.primaryOrange,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),

                SizedBox(height: 16.h),
                Divider(color: th.dividerColor, height: 1.h),
                SizedBox(height: 12.h),

                // Match Info
                Row(
                  children: [
                    Icon(
                      Icons.location_on,
                      size: 14.sp,
                      color: th.textSecondary,
                    ),
                    SizedBox(width: 4.w),
                    Expanded(
                      child: Text(
                        match!.ground,
                        style: TextStyle(fontSize: 11.sp, color: th.textSecondary, fontWeight: FontWeight.w500),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 6.h),
                Row(
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      size: 14.sp,
                      color: th.textSecondary,
                    ),
                    SizedBox(width: 4.w),
                    Text(
                      _formatDate(match!.scheduledDate),
                      style: TextStyle(fontSize: 11.sp, color: th.textSecondary, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge() {
    Color color;
    String text;

    switch (match!.status) {
      case 'live':
        color = Colors.redAccent;
        text = 'LIVE';
        break;
      case 'completed':
        color = Colors.blueAccent;
        text = 'COMPLETED';
        break;
      case 'scheduled':
        color = AppTheme.primaryOrange;
        text = 'UPCOMING';
        break;
      default:
        color = Colors.grey;
        text = match!.status.toUpperCase();
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: color.withOpacity(0.5), width: 1.5.w),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (match!.status == 'live')
            Container(
              margin: EdgeInsets.only(right: 6.w),
              width: 6.w,
              height: 6.h,
              decoration: BoxDecoration(
                color: Colors.redAccent,
                shape: BoxShape.circle,
              ),
            ),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 10.sp,
              fontWeight: FontWeight.w900,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingCard(BuildContext context) {
    final th = ThemeHelper.of(context);
    return Container(
      width: 280.w,
      margin: EdgeInsets.only(right: 12.w),
      child: Card(
        color: th.cardBg,
        elevation: 2,
        child: Padding(
          padding: EdgeInsets.all(16.w),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 60.w, height: 20.h,
                decoration: BoxDecoration(color: th.shimmerBase, borderRadius: BorderRadius.circular(8.r)),
              ),
              SizedBox(height: 12.h),
              Container(
                width: double.infinity, height: 16.h,
                decoration: BoxDecoration(color: th.shimmerBase, borderRadius: BorderRadius.circular(4.r)),
              ),
              SizedBox(height: 16.h),
              Row(
                children: [
                  Expanded(child: Container(height: 40.h, decoration: BoxDecoration(color: th.shimmerBase, borderRadius: BorderRadius.circular(8.r)))),
                  SizedBox(width: 8.w),
                  Container(width: 30.w, height: 20.h, decoration: BoxDecoration(color: th.shimmerBase, borderRadius: BorderRadius.circular(4.r))),
                  SizedBox(width: 8.w),
                  Expanded(child: Container(height: 40.h, decoration: BoxDecoration(color: th.shimmerBase, borderRadius: BorderRadius.circular(8.r)))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime dateTime) {
    final now = DateTime.now();
    final difference = dateTime.difference(now);

    if (difference.inDays == 0) {
      return 'Today ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
    } else if (difference.inDays == 1) {
      return 'Tomorrow ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
    } else if (difference.inDays == -1) {
      return 'Yesterday';
    } else {
      return '${dateTime.day}/${dateTime.month}/${dateTime.year}';
    }
  }
}
