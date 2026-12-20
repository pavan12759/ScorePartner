import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import '../../../../data/models/notification_model.dart';
import '../../../../data/services/firebase_data_service.dart';
import '../../../../data/services/notification_service.dart';
import '../../widgets/profile/follow_status_button.dart';
import 'package:timeago/timeago.dart' as timeago;

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Scaffold(
        backgroundColor: th.scaffoldBg,
        appBar: AppBar(title: const Text('Notifications')),
        body: Center(
          child: Text(
            'Please log in to view notifications',
            style: TextStyle(color: th.textPrimary),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: th.scaffoldBg,
      appBar: AppBar(
        title: const Text('Notifications', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        elevation: 0,
        backgroundColor: th.appBarBg,
        foregroundColor: th.appBarTitle,
      ),
      body: StreamBuilder<List<NotificationModel>>(
        stream: FirebaseDataService.instance.getNotifications(user.uid),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppTheme.primaryOrange));
          }

          if (snapshot.hasError) {
            return Center(child: Text('Error loading notifications: ${snapshot.error}'));
          }

          final notifications = snapshot.data ?? [];

          if (notifications.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.notifications_none, size: 80.sp, color: th.textSecondary.withValues(alpha: 0.5)),
                  SizedBox(height: 16.h),
                  Text(
                    'No notifications yet',
                    style: TextStyle(fontSize: 18.sp, color: th.textPrimary, fontWeight: FontWeight.w500),
                  ),
                  SizedBox(height: 8.h),
                  Text(
                    'When you get updates, they\'ll appear here.',
                    style: TextStyle(color: th.textSecondary),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            itemCount: notifications.length,
            separatorBuilder: (context, index) => Divider(height: 1.h, color: th.dividerColor),
            itemBuilder: (context, index) {
              final notification = notifications[index];
              return _NotificationTile(
                notification: notification,
                userId: user.uid,
              );
            },
          );
        },
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final NotificationModel notification;
  final String userId;

  const _NotificationTile({required this.notification, required this.userId});

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    IconData iconData;
    Color iconColor;
    Color bgColor;

    switch (notification.type) {
      case NotificationType.follow:
        iconData = Icons.person_add;
        iconColor = Colors.blue;
        bgColor = Colors.blue.withOpacity(0.1);
        break;
      case NotificationType.matchStart:
        iconData = Icons.sports_cricket;
        iconColor = AppTheme.primaryOrange;
        bgColor = AppTheme.primaryOrange.withOpacity(0.1);
        break;
      case NotificationType.achievement:
        iconData = Icons.emoji_events;
        iconColor = Colors.amber;
        bgColor = Colors.amber.withOpacity(0.1);
        break;
      case NotificationType.teamJoinRequest:
        iconData = Icons.group_add;
        iconColor = AppTheme.primaryOrange;
        bgColor = AppTheme.primaryOrange.withOpacity(0.1);
        break;
      case NotificationType.teamJoinAccepted:
        iconData = Icons.check_circle;
        iconColor = Colors.green;
        bgColor = Colors.green.withOpacity(0.1);
        break;
      case NotificationType.teamJoinRejected:
        iconData = Icons.cancel;
        iconColor = Colors.red;
        bgColor = Colors.red.withOpacity(0.1);
        break;
      default:
        iconData = Icons.notifications;
        iconColor = Colors.grey;
        bgColor = Colors.grey.withOpacity(0.1);
    }

    return InkWell(
      onTap: () async {
        // Mark as read
        if (!notification.isRead) {
          FirebaseDataService.instance.markNotificationRead(userId, notification.id);
        }

        await NotificationService().handleNotificationData(
          context,
          notification.type.name,
          notification.data,
        );
      },
      child: Container(
        color: notification.isRead ? Colors.transparent : AppTheme.primaryOrange.withOpacity(0.05),
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Icon
            Container(
              padding: EdgeInsets.all(10.w),
              decoration: BoxDecoration(shape: BoxShape.circle, color: bgColor),
              child: Icon(iconData, color: iconColor, size: 24.sp),
            ),
            SizedBox(width: 16.w),
            
            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          notification.title,
                          style: TextStyle(
                            fontWeight: notification.isRead ? FontWeight.w600 : FontWeight.bold,
                            fontSize: 15.sp,
                            color: th.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        timeago.format(notification.createdAt),
                        style: TextStyle(
                          color: notification.isRead ? th.textSecondary : AppTheme.primaryOrange,
                          fontSize: 12.sp,
                          fontWeight: notification.isRead ? FontWeight.normal : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 4.h),
                  Text(
                    notification.body,
                    style: TextStyle(
                      color: notification.isRead ? th.textSecondary : th.textPrimary,
                      fontSize: 14.sp,
                      height: 1.3,
                    ),
                  ),
                  if (notification.type == NotificationType.follow &&
                      (notification.data['followerId']?.toString().isNotEmpty ??
                          false) &&
                      notification.data['followerId'].toString() != userId) ...[
                    SizedBox(height: 8.h),
                    _NotificationFollowBackButton(
                      currentUserId: userId,
                      followerId: notification.data['followerId'].toString(),
                    ),
                  ],
                ],
              ),
            ),
            
            // Unread Indicator
            if (!notification.isRead)
              Container(
                margin: EdgeInsets.only(left: 8.w, top: 4.h),
                width: 8.w,
                height: 8.h,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.primaryOrange,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NotificationFollowBackButton extends StatefulWidget {
  final String currentUserId;
  final String followerId;

  const _NotificationFollowBackButton({
    required this.currentUserId,
    required this.followerId,
  });

  @override
  State<_NotificationFollowBackButton> createState() =>
      _NotificationFollowBackButtonState();
}

class _NotificationFollowBackButtonState
    extends State<_NotificationFollowBackButton> {
  bool _isFollowing = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _checkFollowing();
  }

  Future<void> _checkFollowing() async {
    final following = await FirebaseDataService.instance.isFollowing(
      widget.currentUserId,
      widget.followerId,
    );
    if (mounted) {
      setState(() {
        _isFollowing = following;
        _isLoading = false;
      });
    }
  }

  Future<void> _toggle() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    try {
      if (_isFollowing) {
        final ok = await FirebaseDataService.instance.unfollowUser(
          widget.currentUserId,
          widget.followerId,
        );
        if (ok && mounted) _isFollowing = false;
      } else {
        final ok = await FirebaseDataService.instance.followUser(
          widget.currentUserId,
          widget.followerId,
        );
        if (ok && mounted) _isFollowing = true;
      }
    } catch (e) {
      debugPrint('Error toggling follow back from notification: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = FollowStatusHelper.resolveState(
      isFollowing: _isFollowing,
      followsYou: true,
    );
    return CompactFollowButton(
      state: state,
      isLoading: _isLoading,
      onTap: _toggle,
    );
  }
}
