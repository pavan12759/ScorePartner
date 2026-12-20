import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import '../../../data/models/user_model.dart';
import '../../../data/services/firebase_data_service.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/profile/follow_status_button.dart';
import 'player_profile_screen.dart';

class FollowersListScreen extends StatefulWidget {
  final String userId;
  final String userName;
  final bool isFollowing; // true for Following, false for Followers

  const FollowersListScreen({
    super.key,
    required this.userId,
    required this.userName,
    required this.isFollowing,
  });

  @override
  State<FollowersListScreen> createState() => _FollowersListScreenState();
}

class _FollowersListScreenState extends State<FollowersListScreen> {
  bool _isLoading = true;
  List<UserModel> _users = [];
  String? _viewerId;
  Set<String> _viewerFollowingIds = {};
  Set<String> _viewerFollowerIds = {};
  final Set<String> _togglingUserIds = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    try {
      setState(() {
        _isLoading = true;
        _error = null;
      });

      final dataService = FirebaseDataService.instance;
      final viewerId = FirebaseAuth.instance.currentUser?.uid ??
          context.read<AuthProvider>().user?.uid;

      final targetIdsFuture = widget.isFollowing
          ? dataService.getFollowingIds(widget.userId)
          : dataService.getFollowerIds(widget.userId);
      final viewerFollowingFuture = viewerId != null
          ? dataService.getFollowingIds(viewerId)
          : Future.value(<String>[]);
      final viewerFollowerFuture = viewerId != null
          ? dataService.getFollowerIds(viewerId)
          : Future.value(<String>[]);

      final results = await Future.wait([
        targetIdsFuture,
        viewerFollowingFuture,
        viewerFollowerFuture,
      ]);

      final userIds = results[0];
      final loadedUsers = <UserModel>[];
      for (final id in userIds) {
        final user = await dataService.getUserById(id);
        if (user != null) {
          loadedUsers.add(user);
        }
      }

      if (mounted) {
        setState(() {
          _viewerId = viewerId;
          _viewerFollowingIds = results[1].toSet();
          _viewerFollowerIds = results[2].toSet();
          _users = loadedUsers;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _toggleFollowForUser(String targetUid) async {
    final viewerId = _viewerId;
    if (viewerId == null ||
        targetUid == viewerId ||
        _togglingUserIds.contains(targetUid)) {
      return;
    }

    setState(() => _togglingUserIds.add(targetUid));
    try {
      final currentlyFollowing = _viewerFollowingIds.contains(targetUid);
      if (currentlyFollowing) {
        final ok =
            await FirebaseDataService.instance.unfollowUser(viewerId, targetUid);
        if (ok && mounted) {
          setState(() => _viewerFollowingIds.remove(targetUid));
        }
      } else {
        final ok =
            await FirebaseDataService.instance.followUser(viewerId, targetUid);
        if (ok && mounted) {
          setState(() => _viewerFollowingIds.add(targetUid));
        }
      }
    } catch (e) {
      debugPrint('Error toggling follow from list: $e');
    } finally {
      if (mounted) {
        setState(() => _togglingUserIds.remove(targetUid));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isFollowing ? 'Following' : 'Followers',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 48.sp, color: Colors.orange),
            SizedBox(height: 16.h),
            Text('Error loading users:\n$_error', textAlign: TextAlign.center),
            SizedBox(height: 16.h),
            ElevatedButton(
              onPressed: _loadUsers,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (_users.isEmpty) {
      return Center(
        child: Text(
          widget.isFollowing 
              ? '${widget.userName} is not following anyone yet.' 
              : '${widget.userName} has no followers yet.',
          style: TextStyle(fontSize: 16.sp, color: ThemeHelper.of(context).textSecondary),
        ),
      );
    }

    ImageProvider? getProfileImageProvider(String url) {
      if (url.isEmpty) return null;
      if (url.trim().startsWith('data:')) {
        try {
          final base64Str = url.split(',').last.trim();
          return MemoryImage(base64Decode(base64Str));
        } catch (_) {
          return null;
        }
      }
      return NetworkImage(url);
    }

    return ListView.builder(
      itemCount: _users.length,
      itemBuilder: (context, index) {
        final user = _users[index];
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: ThemeHelper.of(context).dividerColor!,
            backgroundImage: getProfileImageProvider(user.profileImageUrl),
            child: user.profileImageUrl.isEmpty
                ? Icon(Icons.person, color: ThemeHelper.of(context).textSecondary)
                : null,
          ),
          title: Text(
            user.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: ThemeHelper.of(context).textPrimary,
            ),
          ),
          subtitle: Text(
            user.role.isNotEmpty ? user.role : 'Player',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: ThemeHelper.of(context).textSecondary,
            ),
          ),
          trailing: (_viewerId != null && user.uid != _viewerId)
              ? CompactFollowButton(
                  state: FollowStatusHelper.resolveState(
                    isFollowing: _viewerFollowingIds.contains(user.uid),
                    followsYou: _viewerFollowerIds.contains(user.uid) ||
                        (widget.userId == _viewerId && !widget.isFollowing),
                  ),
                  isLoading: _togglingUserIds.contains(user.uid),
                  onTap: () => _toggleFollowForUser(user.uid),
                )
              : null,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => PlayerProfileScreen(player: user),
              ),
            );
          },
        );
      },
    );
  }
}
