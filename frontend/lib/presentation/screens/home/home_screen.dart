import 'dart:async' show unawaited;
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/services/api_service.dart';
import 'package:scorepatner/data/services/firebase_data_service.dart';
import 'package:scorepatner/data/services/stats_service.dart';
import 'package:scorepatner/presentation/screens/matches/match_detail_screen.dart';
import 'package:scorepatner/presentation/widgets/match/match_card.dart';
import 'package:geolocator/geolocator.dart';
import '../../../core/utils/location_utils.dart';
import '../../providers/auth_provider.dart';
import '../../providers/theme_provider.dart';
import '../chat/chat_list_screen.dart';
import '../main/leaderboard_screen.dart';
import '../notifications/notifications_screen.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../widgets/get_app_sheet.dart';
import '../../widgets/state/scorepartner_skeleton.dart';
import '../../widgets/state/scorepartner_empty_state.dart';
import '../../widgets/state/scorepartner_error_state.dart';
import '../ai/ai_chat_screen.dart';
import '../../widgets/ai/scorepartner_ai_logo.dart';
import 'news_detail_screen.dart';
import '../../../core/utils/app_responsive.dart';
import '../../../data/models/ai_models.dart';
import '../../../data/services/ai_service.dart';

class HomeScreen extends StatefulWidget {
  final Future<List<NewsArticle>> Function({String? query, int limit})?
      newsFetcher;

  const HomeScreen({super.key, this.newsFetcher});

  @override
  State<HomeScreen> createState() => _HomeScreenState();

  @visibleForTesting
  static Widget buildTrailingAction(
    BuildContext context, {
    bool isWeb = kIsWeb,
  }) {
    if (isWeb) {
      return const GetAppButton();
    }

    // Custom Unique "Cricket Chat" Icon
    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ChatListScreen()),
        );
      },
      borderRadius: BorderRadius.circular(50.r),
      child: Container(
        margin: EdgeInsets.symmetric(horizontal: 8.w),
        padding: EdgeInsets.all(8.w),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Icon(Icons.chat_bubble_outline_rounded, color: AppTheme.primaryOrange, size: 25.sp),
            Positioned(
              top: -5,
              right: -5,
              child: Container(
                padding: EdgeInsets.all(2.w),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.w),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 2,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                child: Transform.rotate(
                  angle: -0.2,
                  child: Icon(Icons.sports_cricket, color: AppTheme.primaryOrange, size: 14.sp),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeScreenState extends State<HomeScreen> {
  final FirebaseDataService _dataService = FirebaseDataService.instance;
  final GlobalKey<_MatchesNearYouSectionState> _nearYouKey = GlobalKey();
  final GlobalKey<_ScorePartnerNewsSectionState> _newsKey = GlobalKey();
  late Stream<List<MatchModel>> _liveMatchesStream;
  late Stream<List<MatchModel>> _pastMatchesStream;
  String? _unreadUid;
  Stream<int>? _unreadCountStream;

  @override
  void initState() {
    super.initState();
    _liveMatchesStream = _dataService.streamLiveMatches();
    _pastMatchesStream = _dataService.streamPastMatches();
    unawaited(StatsService.syncPendingCompletions());
  }

  Future<void> _handleRefresh() async {
    if (mounted) {
      setState(() {
        _liveMatchesStream = _dataService.streamLiveMatches();
        _pastMatchesStream = _dataService.streamPastMatches();
      });
    }

    await Future.wait([
      _dataService.getLiveMatches().catchError((_) => <MatchModel>[]),
      _dataService.getPastMatches().catchError((_) => <MatchModel>[]),
      _nearYouKey.currentState?.refresh() ?? Future<void>.value(),
      _newsKey.currentState?.refresh() ?? Future<void>.value(),
      StatsService.syncPendingCompletions(),
      ApiService.instance.warmUp(),
    ]);
  }

  Stream<int> _getUnreadCountStream(String uid) {
    if (_unreadUid != uid || _unreadCountStream == null) {
      _unreadUid = uid;
      _unreadCountStream = _dataService.getUnreadNotificationCount(uid);
    }
    return _unreadCountStream!;
  }

  @override
  Widget build(BuildContext context) {
    final responsive = AppResponsive.of(context);

    final th = ThemeHelper.of(context);
    final isDark = th.isDark;

    return Scaffold(
      backgroundColor: th.scaffoldBg,
      appBar: AppBar(
        backgroundColor: th.appBarBg,
        elevation: 0,
        leading: Builder(
          builder: (context) => IconButton(
            icon: Icon(Icons.menu, color: AppTheme.primaryOrange),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: EdgeInsets.all(8.w),
                decoration: BoxDecoration(
                  color: AppTheme.primaryOrange.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Icon(Icons.sports_cricket, color: AppTheme.primaryOrange, size: 22.sp),
              ),
              SizedBox(width: 10.w),
              Text(
                'ScorePartner',
                style: GoogleFonts.fredoka(
                  fontWeight: FontWeight.w600,
                  color: th.textPrimary,
                  fontSize: 20.sp,
                ),
              ),
            ],
          ),
        ),
        centerTitle: true,
        actions: [
          // Notifications Bell Icon
          Consumer<AuthProvider>(
            builder: (context, auth, _) {
              if (!auth.isAuthenticated || auth.user == null) {
                return IconButton(
                   icon: Icon(Icons.notifications_outlined, color: AppTheme.primaryOrange),
                   onPressed: () {
                     Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
                   },
                );
              }
              
              return StreamBuilder<int>(
                stream: _getUnreadCountStream(auth.user!.uid),
                builder: (context, snapshot) {
                  final unreadCount = snapshot.data ?? 0;
                  
                  return IconButton(
                    icon: Stack(
                      children: [
                        Icon(Icons.notifications_outlined, color: AppTheme.primaryOrange),
                        if (unreadCount > 0)
                          Positioned(
                            right: 0.w,
                            top: 0.h,
                            child: Container(
                              padding: EdgeInsets.all(2.w),
                              decoration: BoxDecoration(
                                color: Colors.red,
                                borderRadius: BorderRadius.circular(10.r),
                              ),
                              constraints: BoxConstraints(
                                minWidth: 14,
                                minHeight: 14,
                              ),
                              child: Text(
                                unreadCount > 9 ? '9+' : unreadCount.toString(),
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 8.sp,
                                  fontWeight: FontWeight.bold,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                      ],
                    ),
                    onPressed: () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
                    },
                  );
                },
              );
            },
          ),
          
          HomeScreen.buildTrailingAction(context),
        ],

      ),
      drawer: _buildDrawer(context),
      body: RefreshIndicator(
        color: AppTheme.primaryOrange,
        onRefresh: _handleRefresh,
        child: SingleChildScrollView(
          padding: EdgeInsets.only(bottom: responsive.navBarHeight + 40),
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Greeting Section
              Padding(
                padding: EdgeInsets.fromLTRB(20, 24, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _getGreeting(),
                      style: TextStyle(
                        fontSize: 26.sp,
                        fontWeight: FontWeight.w500,
                        color: th.textPrimary,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    SizedBox(height: 6.h),
                    Text(
                      'Stay updated with live matches & ScorePartner news',
                      style: TextStyle(
                        fontSize: 13.sp,
                        color: Colors.grey[500],
                      ),
                    ),
                  ],
                ),
              ),
              
              // ScorePartner AI Entry Card
              _buildAIEntryCard(context),

              // Matches Near You Section
              _MatchesNearYouSection(key: _nearYouKey, dataService: _dataService),

            // Live Matches Section
            _buildSectionHeader(context, 'Live Matches', showViewAll: false),
              SizedBox(
                height: responsive.matchListHeight,
                child: StreamBuilder<List<MatchModel>>(
                  stream: _liveMatchesStream,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                      return _buildLoadingList(context);
                    }
                    if (snapshot.hasError) {
                      return Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16.w),
                        child: ScorePartnerErrorState(
                          message: snapshot.error.toString(),
                        ),
                      );
                    }
                    if (!snapshot.hasData || snapshot.data!.isEmpty) {
                      return _buildEmptyMatchState('NO LIVE MATCHES RIGHT NOW');
                    }
                    return ListView.builder(
                      padding: EdgeInsets.symmetric(horizontal: 16.w),
                      scrollDirection: Axis.horizontal,
                      itemCount: snapshot.data!.length,
                      itemBuilder: (context, index) {
                        final match = snapshot.data![index];
                        return MatchCard(
                          match: match,
                          onTap: () => _navigateToMatch(context, match),
                        );
                      },
                    );
                  },
                ),
              ),

              // Past Matches Section  
              _buildSectionHeader(context, 'Past Matches', showViewAll: false),
              SizedBox(
                height: responsive.matchListHeight,
                child: StreamBuilder<List<MatchModel>>(
                  stream: _pastMatchesStream,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                      return _buildLoadingList(context);
                    }
                    if (snapshot.hasError) {
                      return Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16.w),
                        child: ScorePartnerErrorState(
                          message: snapshot.error.toString(),
                        ),
                      );
                    }
                    if (!snapshot.hasData || snapshot.data!.isEmpty) {
                      return _buildEmptyMatchState('NO PAST MATCHES');
                    }
                    return ListView.builder(
                      padding: EdgeInsets.symmetric(horizontal: 16.w),
                      scrollDirection: Axis.horizontal,
                      itemCount: snapshot.data!.length,
                      itemBuilder: (context, index) {
                        final match = snapshot.data![index];
                        return MatchCard(
                          match: match,
                          onTap: () => _navigateToMatch(context, match),
                        );
                      },
                    );
                  },
                ),
              ),
  
              // ScorePartner News Section
              ScorePartnerNewsSection(key: _newsKey, newsFetcher: widget.newsFetcher),
            ],
          ),
        ),
      ),
    );
  }

  /// Build the navigation drawer with menu options
  Widget _buildDrawer(BuildContext context) {
    final th = ThemeHelper.of(context);
    return Drawer(
      backgroundColor: th.scaffoldBg,
      child: Column(
        children: [
          // Drawer Header
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(20, 60, 20, 30),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [AppTheme.primaryOrange, AppTheme.primaryOrange.withOpacity(0.8)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: EdgeInsets.all(12.w),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Icon(
                    Icons.sports_cricket,
                    color: Colors.white,
                    size: 32.sp,
                  ),
                ),
                SizedBox(height: 16.h),
                Text(
                  'ScorePartner',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22.sp,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
                Text(
                  'YOUR CRICKET COMPANION',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11.sp,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),

          // Menu Items
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                SizedBox(height: 8.h),

                _buildDrawerItem(
                  context,
                  icon: Icons.leaderboard_rounded,
                  title: 'Leaderboard',
                  subtitle: 'Top runs, wickets & rankings',
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const LeaderboardScreen(),
                      ),
                    );
                  },
                ),

                Divider(height: 32.h),

                // Settings Section
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 8.h),
                  child: Text(
                    'SETTINGS',
                    style: TextStyle(
                      fontSize: 11.sp,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryOrange.withOpacity(0.7),
                      letterSpacing: 1.2,
                    ),
                  ),
                ),

                // Theme
                Consumer<ThemeProvider>(
                  builder: (context, themeProvider, _) {
                    final themeLabel = switch (themeProvider.themeMode) {
                      ThemeMode.dark => 'Dark mode',
                      ThemeMode.system => 'System default',
                      ThemeMode.light => 'Light mode',
                    };
                    return _buildDrawerItem(
                      context,
                      icon: Icons.palette_outlined,
                      title: 'Theme',
                      subtitle: themeLabel,
                      onTap: () {
                        Navigator.pop(context);
                        _showThemeSheet(context);
                      },
                    );
                  },
                ),

                Divider(height: 32.h),

                // About & Help
                _buildDrawerItem(
                  context,
                  icon: Icons.help_outline,
                  title: 'Help & Support',
                  onTap: () {
                    Navigator.pop(context);
                    _showHelpSheet(context);
                  },
                ),

                _buildDrawerItem(
                  context,
                  icon: Icons.info_outline,
                  title: 'About',
                  subtitle: 'Version 1.0.0',
                  onTap: () {
                    Navigator.pop(context);
                    _showAboutSheet(context);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDrawerItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Container(
        padding: EdgeInsets.all(8.w),
        decoration: BoxDecoration(
          color: AppTheme.primaryOrange.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8.r),
        ),
        child: Icon(icon, color: AppTheme.primaryOrange, size: 22.sp),
      ),
      title: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontWeight: FontWeight.bold, 
          fontSize: 13.sp, 
          color: Theme.of(context).colorScheme.onSurface, 
          letterSpacing: 0.5
        ),
      ),
      subtitle: subtitle != null
          ? Text(subtitle.toUpperCase(), style: TextStyle(color: Colors.grey[500], fontSize: 9.sp, fontWeight: FontWeight.bold))
          : null,
      onTap: onTap,
    );
  }

  void _showThemeSheet(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Material(
        color: Theme.of(context).cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: EdgeInsets.all(24.w),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Choose Theme',
                    style: TextStyle(fontSize: 20.sp, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 20.h),
                  _buildThemeOption(context, 'Light', Icons.light_mode, themeProvider.themeMode == ThemeMode.light, ThemeMode.light),
                  _buildThemeOption(context, 'Dark', Icons.dark_mode, themeProvider.themeMode == ThemeMode.dark, ThemeMode.dark),
                  _buildThemeOption(context, 'System', Icons.settings_suggest, themeProvider.themeMode == ThemeMode.system, ThemeMode.system),
                  SizedBox(height: 16.h),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildThemeOption(BuildContext context, String title, IconData icon, bool isSelected, ThemeMode mode) {
    return ListTile(
      leading: Icon(icon, color: isSelected ? AppTheme.primaryOrange : Colors.grey),
      title: Text(title),
      trailing: isSelected
          ? Icon(Icons.check_circle, color: AppTheme.primaryOrange)
          : null,
      onTap: () {
        Provider.of<ThemeProvider>(context, listen: false).setThemeMode(mode);
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$title theme selected'),
            duration: const Duration(seconds: 1),
          ),
        );
      },
    );
  }

  void _showHelpSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Material(
        color: Theme.of(context).bottomSheetTheme.backgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: EdgeInsets.all(24.w),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Help & Support',
                    style: TextStyle(fontSize: 20.sp, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 20.h),
                  _buildHelpItem(
                    Icons.question_answer_outlined,
                    'FAQs',
                    'Frequently asked questions',
                    onTap: () {
                      Navigator.pop(context);
                      _showFaqDialog(this.context);
                    },
                  ),
                  _buildHelpItem(
                    Icons.email_outlined,
                    'Contact Us',
                    'scorepartner.official@gmail.com',
                    onTap: () {
                      Navigator.pop(context);
                      _openSupportEmail(this.context);
                    },
                  ),
                  _buildHelpItem(
                    Icons.description_outlined,
                    'Terms of Service',
                    'Read our legal terms',
                    onTap: () {
                      Navigator.pop(context);
                      _showTermsDialog(this.context);
                    },
                  ),
                  SizedBox(height: 16.h),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHelpItem(
    IconData icon,
    String title,
    String subtitle, {
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: AppTheme.primaryOrange),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Icon(Icons.chevron_right, size: 18.sp, color: Colors.grey),
      onTap: onTap,
    );
  }

  Future<void> _openSupportEmail(BuildContext context) async {
    const email = 'scorepartner.official@gmail.com';
    final uri = Uri(
      scheme: 'mailto',
      path: email,
      queryParameters: const {'subject': 'ScorePartner Support'},
    );
    var launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }
    if (!launched) {
      await Clipboard.setData(const ClipboardData(text: email));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Support email copied: $email')),
      );
    }
  }

  void _showFaqDialog(BuildContext context) {
    const faqs = [
      (
        'How do I score a live match?',
        'Open My Cricket -> Start Match or tap Score on a scheduled match to score runs, extras, and wickets ball by ball.'
      ),
      (
        'How do players join a team?',
        'Share your Team QR or SPT ID from Team Details, or send an invite link so players can join directly.'
      ),
      (
        'How do tournament standings & flowcharts work?',
        'Group matches update Points Table, NRR, and Knockout Flowcharts automatically after each completed match.'
      ),
      (
        'Need help or account deletion?',
        'Go to Profile -> Settings -> Delete Account, or contact scorepartner.official@gmail.com.'
      ),
    ];
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Frequently Asked Questions'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: faqs
                .map(
                  (item) => Padding(
                    padding: EdgeInsets.only(bottom: 12.h),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
                        SizedBox(height: 4.h),
                        Text(item.$2, style: TextStyle(fontSize: 13.sp, height: 1.35)),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showTermsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Terms of Service'),
        content: SingleChildScrollView(
          child: Text(
            'By using ScorePartner, you agree to record accurate match information, respect other players and organizers, and refrain from abusive notifications or automated scraping.\n\n'
            'You retain ownership of your profile content and may delete your account anytime from Profile -> Settings -> Delete Account.\n\n'
            'Support: scorepartner.official@gmail.com',
            style: TextStyle(fontSize: 13.sp, height: 1.45),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              final uri = Uri.parse('https://scorepartner.in/privacy-policy');
              try {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              } catch (_) {}
            },
            child: const Text('Privacy Policy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showAboutSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        padding: EdgeInsets.all(24.w),
        decoration: BoxDecoration(
          color: Theme.of(context).bottomSheetTheme.backgroundColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: EdgeInsets.all(16.w),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryOrange.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.sports_cricket, color: AppTheme.primaryOrange, size: 48.sp),
                ),
                SizedBox(height: 16.h),
                Text(
                  'ScorePartner',
                  style: TextStyle(fontSize: 24.sp, fontWeight: FontWeight.bold),
                ),
                Text(
                  'Version 1.0.0',
                  style: TextStyle(color: Colors.grey, fontSize: 14.sp),
                ),
                SizedBox(height: 24.h),
                Text(
                  'ScorePartner is your ultimate cricket companion, designed to bring a premium, saga-like experience to every match you play and follow.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14.sp, height: 1.5),
                ),
                SizedBox(height: 32.h),
                Text(
                  '© 2026 ScorePartner. All rights reserved.',
                  style: TextStyle(color: Colors.grey, fontSize: 11.sp),
                ),
                SizedBox(height: 16.h),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showCreateTournamentSheet(BuildContext context) {
    String selectedBallType = 'tennis';
    String selectedFormat = 'league';
    bool enableVoiceAnnouncements = true;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Container(
          height: MediaQuery.of(context).size.height * 0.9,
          decoration: BoxDecoration(
            color: Theme.of(context).bottomSheetTheme.backgroundColor,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Container(
                margin: EdgeInsets.only(top: 12.h),
                width: 40.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2.r),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(20.w),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Create Tournament',
                        style: TextStyle(fontSize: 20.sp, fontWeight: FontWeight.bold),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(width: 8.w),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: 20.w),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTextField('Tournament Name', 'Enter tournament name', Icons.emoji_events_outlined),
                      SizedBox(height: 16.h),
                      
                      // Ball Type Selection
                      Text('Ball Type', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.sp)),
                      SizedBox(height: 12.h),
                      Row(
                        children: [
                          Expanded(
                            child: _buildBallTypeOption(
                              'Tennis Ball', Icons.sports_tennis, Colors.green,
                              selectedBallType == 'tennis',
                              () => setSheetState(() => selectedBallType = 'tennis'),
                            ),
                          ),
                          SizedBox(width: 12.w),
                          Expanded(
                            child: _buildBallTypeOption(
                              'Leather Ball', Icons.sports_cricket, Colors.brown,
                              selectedBallType == 'leather',
                              () => setSheetState(() => selectedBallType = 'leather'),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 16.h),

                      _buildTextField('Location', 'Enter location', Icons.location_on_outlined),
                      SizedBox(height: 16.h),
                      Row(
                        children: [
                          Expanded(child: _buildTextField('Start Date', 'Select date', Icons.calendar_today_outlined)),
                          SizedBox(width: 16.w),
                          Expanded(child: _buildTextField('Teams', 'No. of teams', Icons.groups_outlined)),
                        ],
                      ),
                      SizedBox(height: 16.h),
                      _buildTextField('Prize Pool', 'Enter prize amount', Icons.monetization_on_outlined),
                      SizedBox(height: 24.h),

                      // Format Selection
                      Text('Format', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16.sp)),
                      SizedBox(height: 12.h),
                      Wrap(
                        spacing: 12,
                        children: [
                          _buildFormatChip('League', selectedFormat == 'league', () {
                            setSheetState(() => selectedFormat = 'league');
                          }),
                          _buildFormatChip('Knockout', selectedFormat == 'knockout', () {
                            setSheetState(() => selectedFormat = 'knockout');
                          }),
                          _buildFormatChip('Group Stage', selectedFormat == 'group', () {
                            setSheetState(() => selectedFormat = 'group');
                          }),
                        ],
                      ),
                      SizedBox(height: 24.h),

                      // AI Voice Toggle
                      Container(
                        padding: EdgeInsets.all(16.w),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryOrange.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(12.r),
                            border: Border.all(color: AppTheme.primaryOrange.withOpacity(0.2)),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.record_voice_over, color: AppTheme.primaryOrange),
                            SizedBox(width: 12.w),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('AI Voice Announcements', style: TextStyle(fontWeight: FontWeight.w600)),
                                  Text('4s, 6s, wickets, 50s, 100s', style: TextStyle(color: Colors.grey[600], fontSize: 12.sp)),
                                ],
                              ),
                            ),
                            Switch(
                              value: enableVoiceAnnouncements,
                              onChanged: (val) => setSheetState(() => enableVoiceAnnouncements = val),
                              activeColor: AppTheme.primaryOrange,
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 32.h),

                      SizedBox(
                        width: double.infinity,
                        height: 56.h,
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Tournament created! Ball: ${selectedBallType == 'tennis' ? 'Tennis' : 'Leather'}'),
                                backgroundColor: AppTheme.primaryOrange,
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryOrange,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
                          ),
                          child: Text('Create Tournament', style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w600, color: Colors.white)),
                        ),
                      ),
                      SizedBox(height: 32.h),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  _buildBallTypeOption(String label, IconData icon, Color color, bool isSelected, VoidCallback onTap) {
    return Builder(builder: (context) => GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(16.w),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.1) : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(color: isSelected ? color : Theme.of(context).colorScheme.outline, width: isSelected ? 2 : 1),
        ),
        child: Column(
          children: [
            Icon(icon, color: isSelected ? color : Colors.grey[600], size: 32.sp),
            SizedBox(height: 8.h),
            Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: isSelected ? color : Colors.grey[600])),
          ],
        ),
      ),
    ));
  }

  Widget _buildFormatChip(String label, bool isSelected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Builder(
        builder: (context) => Container(
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primaryOrange : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(20.r),
        ),
        child: Text(label, style: TextStyle(color: isSelected ? Colors.white : Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.w500)),
      ),
      ),
    );
  }

  Widget _buildTextField(String label, String hint, IconData icon) {
    return Builder(builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.sp)),
        SizedBox(height: 8.h),
        Container(
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12.r)),
          child: TextField(
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: Colors.grey[500]),
              prefixIcon: Icon(icon, color: Colors.grey[600], size: 20.sp),
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
            ),
          ),
        ),
      ],
    ));
  }

  Widget _buildSectionHeader(BuildContext context, String title, {bool showViewAll = false}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 24, 20, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold, letterSpacing: 1),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (showViewAll) ...[
            SizedBox(width: 10.w),
            TextButton(
              onPressed: () {},
              child: Text('VIEW ALL', style: TextStyle(color: AppTheme.primaryOrange, fontWeight: FontWeight.bold, fontSize: 11.sp, letterSpacing: 0.5)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyMatchState(String message) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16.w),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 300),
          child: ScorePartnerEmptyState(
            title: message,
            description: 'Start a new match or join an ongoing one.',
            icon: Icons.sports_cricket,
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingList(BuildContext context) {
    final responsive = AppResponsive.of(context);
    return ListView.builder(
      padding: EdgeInsets.zero,
      scrollDirection: Axis.horizontal,
      itemCount: 3,
      itemBuilder: (_, __) => Padding(
        padding: EdgeInsets.symmetric(horizontal: 16.w),
        child: ScorePartnerSkeleton(
          width: responsive.matchCardWidth,
          height: responsive.matchListHeight - 30,
          borderRadius: 16.r,
        ),
      ),
    );
  }


  Widget _buildAIEntryCard(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 20.w, vertical: 10.h),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF1E1E2C), const Color(0xFF2D2036)]
              : [const Color(0xFF1F2430), const Color(0xFF2C3246)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20.r),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryOrange.withOpacity(0.25),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
        border: Border.all(
          color: AppTheme.primaryOrange.withOpacity(0.35),
          width: 1.2,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AIChatScreen()),
            );
          },
          borderRadius: BorderRadius.circular(20.r),
          child: Padding(
            padding: EdgeInsets.all(18.w),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ScorePartnerAiLogo(
                      size: 40.w,
                      circular: true,
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  'ScorePartner AI',
                                  style: GoogleFonts.outfit(
                                    fontSize: 17.sp,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    letterSpacing: 0.3,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              SizedBox(width: 8.w),
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 7.w,
                                  vertical: 2.h,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryOrange.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(10.r),
                                  border: Border.all(
                                    color: AppTheme.primaryOrange.withOpacity(0.6),
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  'BETA',
                                  style: TextStyle(
                                    fontSize: 9.sp,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.primaryOrange,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 3.h),
                          Text(
                            'Your intelligent cricket assistant',
                            style: TextStyle(
                              fontSize: 12.sp,
                              color: Colors.white.withOpacity(0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.all(8.w),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.08),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.arrow_forward,
                        color: AppTheme.primaryOrange,
                        size: 18.sp,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 14.h),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.07),
                    borderRadius: BorderRadius.circular(12.r),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.08),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 14.sp,
                        color: AppTheme.primaryOrange,
                      ),
                      SizedBox(width: 8.w),
                      Expanded(
                        child: Text(
                          'Ask: "Who won today?", "Find Rahul", "DLS rules"...',
                          style: TextStyle(
                            fontSize: 11.5.sp,
                            color: Colors.white.withOpacity(0.85),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning!';
    if (hour < 17) return 'Good Afternoon!';
    return 'Good Evening!';
  }

  /// Get tournament matches for the current player
  Future<List<MatchModel>> _getPlayerTournamentMatches(String userId, String spPId) async {
    final dataService = FirebaseDataService.instance;
    
    // Get user's teams (owned and as player)
    final userTeams = await dataService.getUserTeams(userId);
    final playerTeams = await dataService.getTeamsWhereUserIsPlayer(userId, spPId);
    
    // Combine team IDs
    final allTeamIds = <String>{
      ...userTeams.map((t) => t.id),
      ...playerTeams.map((t) => t.id),
    }.toList();
    
    // Get tournament matches
    return dataService.getPlayerTournamentMatches(userId, allTeamIds);
  }

  /// Navigate to match detail screen
  void _navigateToMatch(BuildContext context, MatchModel match) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MatchDetailScreen(matchId: match.id),
      ),
    );
  }



  /// Show Create Match sheet with Cricbuzz-like features
  void _showCreateMatchSheet(BuildContext context) {
    String selectedBallType = 'tennis';
    String selectedOvers = '20';
    String tossWinner = '';
    String tossDecision = 'bat';
    bool enablePowerplay = true;
    bool enableDRS = false;
    bool enableVoice = true;
    bool wideReball = true;
    bool noBallReball = true;

    final oversOptions = ['5', '10', '15', '20', '50', 'Test'];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Container(
          height: MediaQuery.of(context).size.height * 0.92,
          decoration: BoxDecoration(
            color: Theme.of(context).bottomSheetTheme.backgroundColor,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Handle
              Container(
                margin: EdgeInsets.only(top: 12.h),
                width: 40.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2.r),
                ),
              ),
              
              // Header
              Padding(
                padding: EdgeInsets.all(20.w),
                child: Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(10.w),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryOrange.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12.r),
                      ),
                      child: Icon(Icons.sports_cricket, color: AppTheme.primaryOrange),
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Create Match', style: TextStyle(fontSize: 20.sp, fontWeight: FontWeight.bold)),
                          Text('Start scoring live', style: TextStyle(color: Colors.grey, fontSize: 13.sp)),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(Icons.close),
                    ),
                  ],
                ),
              ),

              // Content
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: 20.w),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Teams Section with SPT ID Lookup
                      Container(
                        padding: EdgeInsets.all(20.w),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(16.r),
                          border: Border.all(color: Theme.of(context).colorScheme.outline),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Team A with SPT ID
                            Text('Team A', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.sp)),
                            SizedBox(height: 8.h),
                            Row(
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).colorScheme.surface,
                                      borderRadius: BorderRadius.circular(12.r),
                                      border: Border.all(color: Theme.of(context).colorScheme.outline),
                                    ),
                                    child: TextField(
                                      decoration: InputDecoration(
                                        hintText: 'Enter SPT ID (e.g., SPT12345678)',
                                        hintStyle: TextStyle(color: Colors.grey[400], fontSize: 13.sp),
                                        prefixIcon: Container(
                                          margin: EdgeInsets.all(8.w),
                                          padding: EdgeInsets.all(8.w),
                                          decoration: BoxDecoration(
                                            color: Colors.blue.withOpacity(0.1),
                                            borderRadius: BorderRadius.circular(8.r),
                                          ),
                                          child: Icon(Icons.shield_outlined, color: Colors.blue, size: 18.sp),
                                        ),
                                        border: InputBorder.none,
                                        contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 14.h),
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(width: 8.w),
                                Container(
                                  decoration: BoxDecoration(
                                    color: AppTheme.primaryOrange,
                                    borderRadius: BorderRadius.circular(12.r),
                                  ),
                                  child: IconButton(
                                    onPressed: () {
                                      // TODO: Lookup team by SPT ID
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Looking up team...')),
                                      );
                                    },
                                    icon: Icon(Icons.search, color: Colors.white),
                                    tooltip: 'Lookup Team',
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 8.h),
                            Text('Or enter team name manually:', style: TextStyle(color: Colors.grey[600], fontSize: 12.sp)),
                            SizedBox(height: 8.h),
                            _buildMatchTeamInput('Team A Name', Icons.groups, Colors.blue),
                            
                            SizedBox(height: 20.h),
                            
                            // VS Badge
                            Center(
                              child: Container(
                                padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryOrange,
                                  borderRadius: BorderRadius.circular(20.r),
                                ),
                                child: const Text('VS', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                              ),
                            ),
                            
                            SizedBox(height: 20.h),
                            
                            // Team B with SPT ID
                            Text('Team B', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.sp)),
                            SizedBox(height: 8.h),
                            Row(
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).colorScheme.surface,
                                      borderRadius: BorderRadius.circular(12.r),
                                      border: Border.all(color: Theme.of(context).colorScheme.outline),
                                    ),
                                    child: TextField(
                                      decoration: InputDecoration(
                                        hintText: 'Enter SPT ID (e.g., SPT12345678)',
                                        hintStyle: TextStyle(color: Colors.grey[400], fontSize: 13.sp),
                                        prefixIcon: Container(
                                          margin: EdgeInsets.all(8.w),
                                          padding: EdgeInsets.all(8.w),
                                          decoration: BoxDecoration(
                                            color: Colors.red.withOpacity(0.1),
                                            borderRadius: BorderRadius.circular(8.r),
                                          ),
                                          child: Icon(Icons.shield_outlined, color: Colors.red, size: 18.sp),
                                        ),
                                        border: InputBorder.none,
                                        contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 14.h),
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(width: 8.w),
                                Container(
                                  decoration: BoxDecoration(
                                    color: AppTheme.primaryOrange,
                                    borderRadius: BorderRadius.circular(12.r),
                                  ),
                                  child: IconButton(
                                    onPressed: () {
                                      // TODO: Lookup team by SPT ID
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Looking up team...')),
                                      );
                                    },
                                    icon: Icon(Icons.search, color: Colors.white),
                                    tooltip: 'Lookup Team',
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 8.h),
                            Text('Or enter team name manually:', style: TextStyle(color: Colors.grey[600], fontSize: 12.sp)),
                            SizedBox(height: 8.h),
                            _buildMatchTeamInput('Team B Name', Icons.groups, Colors.red),
                          ],
                        ),
                      ),
                      SizedBox(height: 20.h),

                      // Ball Type
                      Text('Ball Type', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16.sp)),
                      SizedBox(height: 12.h),
                      Row(
                        children: [
                          Expanded(
                            child: _buildBallTypeOption(
                              'Tennis Ball', Icons.sports_tennis, Colors.green,
                              selectedBallType == 'tennis',
                              () => setSheetState(() => selectedBallType = 'tennis'),
                            ),
                          ),
                          SizedBox(width: 12.w),
                          Expanded(
                            child: _buildBallTypeOption(
                              'Leather Ball', Icons.sports_cricket, Colors.brown,
                              selectedBallType == 'leather',
                              () => setSheetState(() => selectedBallType = 'leather'),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 20.h),

                      // Overs Selection
                      Text('Overs', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16.sp)),
                      SizedBox(height: 12.h),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: oversOptions.map((overs) {
                          bool isSelected = selectedOvers == overs;
                          return GestureDetector(
                            onTap: () => setSheetState(() => selectedOvers = overs),
                            child: Container(
                              padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
                              decoration: BoxDecoration(
                                color: isSelected ? AppTheme.primaryOrange : Theme.of(context).colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(12.r),
                                border: Border.all(
                                  color: isSelected ? AppTheme.primaryOrange : Theme.of(context).colorScheme.outline,
                                ),
                              ),
                              child: Text(
                                overs == 'Test' ? 'Test' : '$overs Overs',
                                style: TextStyle(
                                  color: isSelected ? Colors.white : Theme.of(context).colorScheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      SizedBox(height: 20.h),

                      // Ground & Location
                      _buildTextField('Ground / Venue', 'Enter ground name', Icons.stadium_outlined),
                      SizedBox(height: 16.h),
                      _buildTextField('City / Location', 'Enter city', Icons.location_on_outlined),
                      SizedBox(height: 20.h),

                      // Toss Section
                      Text('Toss Details', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16.sp)),
                      SizedBox(height: 12.h),
                      Container(
                        padding: EdgeInsets.all(16.w),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: _buildTossOption('Team A', tossWinner == 'Team A', () {
                                    setSheetState(() => tossWinner = 'Team A');
                                  }),
                                ),
                                SizedBox(width: 12.w),
                                Expanded(
                                  child: _buildTossOption('Team B', tossWinner == 'Team B', () {
                                    setSheetState(() => tossWinner = 'Team B');
                                  }),
                                ),
                              ],
                            ),
                            if (tossWinner.isNotEmpty) ...[
                              SizedBox(height: 12.h),
                              Row(
                                children: [
                                  Expanded(
                                    child: _buildTossDecision('Bat First', Icons.sports_cricket, tossDecision == 'bat', () {
                                      setSheetState(() => tossDecision = 'bat');
                                    }),
                                  ),
                                  SizedBox(width: 12.w),
                                  Expanded(
                                    child: _buildTossDecision('Bowl First', Icons.sports_baseball, tossDecision == 'bowl', () {
                                      setSheetState(() => tossDecision = 'bowl');
                                    }),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      SizedBox(height: 20.h),

                      // Match Features
                      Text('Match Features', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16.sp)),
                      SizedBox(height: 12.h),
                      _buildMatchFeatureToggle('Powerplay Overs', 'First 6 overs restriction', Icons.flash_on, enablePowerplay, (val) {
                        setSheetState(() => enablePowerplay = val);
                      }),
                      _buildMatchFeatureToggle('DRS (Review)', 'Decision Review System', Icons.slow_motion_video, enableDRS, (val) {
                        setSheetState(() => enableDRS = val);
                      }),
                      _buildMatchFeatureToggle('Wide = Re-ball', 'Wide counted as extra + re-ball', Icons.compare_arrows, wideReball, (val) {
                        setSheetState(() => wideReball = val);
                      }),
                      _buildMatchFeatureToggle('No Ball = Re-ball', 'No ball gives free hit', Icons.sports_handball, noBallReball, (val) {
                        setSheetState(() => noBallReball = val);
                      }),
                      _buildMatchFeatureToggle('AI Voice Commentary', 'Announcements for 4s, 6s, wickets', Icons.record_voice_over, enableVoice, (val) {
                        setSheetState(() => enableVoice = val);
                      }),
                      SizedBox(height: 24.h),

                      // Start Match Button
                      SizedBox(
                        width: double.infinity,
                        height: 56.h,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Match created! ${selectedOvers == 'Test' ? 'Test Match' : '$selectedOvers Overs'} - ${selectedBallType == 'tennis' ? 'Tennis Ball' : 'Leather Ball'}'),
                                backgroundColor: AppTheme.primaryOrange,
                              ),
                            );
                          },
                          icon: Icon(Icons.play_arrow, color: Colors.white),
                          label: Text('Start Match', style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w600, color: Colors.white)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryOrange,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
                          ),
                        ),
                      ),
                      SizedBox(height: 32.h),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMatchTeamInput(String label, IconData icon, Color color) {
    return Builder(
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(color: Theme.of(context).colorScheme.outline),
        ),
        child: TextField(
          decoration: InputDecoration(
            hintText: label,
            hintStyle: TextStyle(color: Colors.grey[500]),
            prefixIcon: Container(
              margin: EdgeInsets.all(8.w),
              padding: EdgeInsets.all(8.w),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8.r),
              ),
              child: Icon(icon, color: color, size: 20.sp),
            ),
            border: InputBorder.none,
            contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
          ),
        ),
      ),
    );
  }

  Widget _buildTossOption(String team, bool isSelected, VoidCallback onTap) {
    return Builder(
      builder: (context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(vertical: 12.h),
          decoration: BoxDecoration(
            color: isSelected ? AppTheme.primaryOrange : Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(10.r),
            border: Border.all(color: isSelected ? AppTheme.primaryOrange : Theme.of(context).colorScheme.outline),
          ),
          child: Center(
            child: Text(
              team,
              style: TextStyle(
                color: isSelected ? Colors.white : Theme.of(context).colorScheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTossDecision(String label, IconData icon, bool isSelected, VoidCallback onTap) {
    return Builder(
      builder: (context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(vertical: 10.h),
          decoration: BoxDecoration(
            color: isSelected ? AppTheme.primaryOrange.withOpacity(0.1) : Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(10.r),
            border: Border.all(color: isSelected ? AppTheme.primaryOrange : Theme.of(context).colorScheme.outline),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18.sp, color: isSelected ? AppTheme.primaryOrange : Colors.grey[600]),
              SizedBox(width: 6.w),
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? AppTheme.primaryOrange : Theme.of(context).colorScheme.onSurface.withOpacity(0.7),
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                  fontSize: 13.sp,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMatchFeatureToggle(String title, String subtitle, IconData icon, bool value, ValueChanged<bool> onChanged) {
    return Builder(
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Container(
          margin: EdgeInsets.only(bottom: 8.h),
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
          decoration: BoxDecoration(
            color: value ? AppTheme.primaryOrange.withOpacity(0.05) : Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12.r),
            border: value ? Border.all(color: AppTheme.primaryOrange.withOpacity(0.2)) : null,
          ),
          child: Row(
            children: [
              Container(
                padding: EdgeInsets.all(8.w),
                decoration: BoxDecoration(
                  color: value ? AppTheme.primaryOrange.withOpacity(0.1) : (isDark ? AppTheme.darkContainer : Colors.grey[200]),
                  borderRadius: BorderRadius.circular(8.r),
                ),
                child: Icon(icon, size: 18.sp, color: value ? AppTheme.primaryOrange : (isDark ? AppTheme.darkSubtitle : Colors.grey[600])),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.sp, color: value ? Theme.of(context).colorScheme.onSurface : Theme.of(context).colorScheme.onSurface.withOpacity(0.7))),
                    Text(subtitle, style: TextStyle(fontSize: 11.sp, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5))),
                  ],
                ),
              ),
              Switch(
                value: value,
                onChanged: onChanged,
                activeColor: AppTheme.primaryOrange,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MatchesNearYouSection extends StatefulWidget {
  final FirebaseDataService dataService;

  const _MatchesNearYouSection({super.key, required this.dataService});

  @override
  State<_MatchesNearYouSection> createState() => _MatchesNearYouSectionState();
}

class _MatchesNearYouSectionState extends State<_MatchesNearYouSection> {
  late Future<Position?> _locationFuture;
  Future<List<MatchModel>>? _nearMatchesFuture;
  double? _cachedLat;
  double? _cachedLng;

  @override
  void initState() {
    super.initState();
    _locationFuture = LocationUtils.getCurrentLocation();
  }

  Future<void> refresh() async {
    final locFuture = LocationUtils.getCurrentLocation();
    if (mounted) {
      setState(() {
        _locationFuture = locFuture;
        _nearMatchesFuture = null;
        _cachedLat = null;
        _cachedLng = null;
      });
    }
    try {
      final pos = await locFuture;
      if (pos != null && mounted) {
        final nearFuture = _getNearMatchesFuture(pos.latitude, pos.longitude);
        setState(() {});
        await nearFuture;
      }
    } catch (_) {}
  }

  Future<List<MatchModel>> _getNearMatchesFuture(double lat, double lng) {
    if (_nearMatchesFuture == null || _cachedLat != lat || _cachedLng != lng) {
      _cachedLat = lat;
      _cachedLng = lng;
      _nearMatchesFuture = widget.dataService.getMatchesNearMe(lat, lng);
    }
    return _nearMatchesFuture!;
  }

  @override
  Widget build(BuildContext context) {
    final responsive = AppResponsive.of(context);

    return FutureBuilder<Position?>(
      future: _locationFuture,
      builder: (context, locationSnapshot) {
        if (locationSnapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox.shrink(); // Hide while loading location initially
        }
        
        final position = locationSnapshot.data;
        if (position == null) {
          return const SizedBox.shrink(); // Hide if location is not available
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Matches Near You',
                    style: TextStyle(
                      fontSize: 18.sp,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: responsive.matchListHeight,
              child: FutureBuilder<List<MatchModel>>(
                future: _getNearMatchesFuture(position.latitude, position.longitude),
                builder: (context, matchSnapshot) {
                  if (matchSnapshot.connectionState == ConnectionState.waiting) {
                    return ListView.builder(
                      padding: EdgeInsets.zero,
                      scrollDirection: Axis.horizontal,
                      itemCount: 3,
                      itemBuilder: (_, __) => Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16.w),
                        child: ScorePartnerSkeleton(
                          width: responsive.matchCardWidth,
                          height: responsive.matchListHeight - 30,
                          borderRadius: 16.r,
                        ),
                      ),
                    );
                  }
                  if (matchSnapshot.hasError) {
                    return Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16.w),
                      child: ScorePartnerErrorState(
                        message: matchSnapshot.error.toString(),
                        onRetry: () {}, // Handled by standard pull-to-refresh ideally
                      ),
                    );
                  }
                  if (!matchSnapshot.hasData || matchSnapshot.data!.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16.w),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: 300),
                          child: ScorePartnerEmptyState(
                            title: 'NO MATCHES NEAR YOU',
                            description: 'Be the first to start a match in your area!',
                            icon: Icons.location_off,
                          ),
                        ),
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: EdgeInsets.symmetric(horizontal: 16.w),
                    scrollDirection: Axis.horizontal,
                    itemCount: matchSnapshot.data!.length,
                    itemBuilder: (context, index) {
                      final match = matchSnapshot.data![index];
                      return MatchCard(
                        match: match,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MatchDetailScreen(matchId: match.id),
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class ScorePartnerNewsSection extends StatefulWidget {
  final Future<List<NewsArticle>> Function({String? query, int limit})?
      newsFetcher;

  const ScorePartnerNewsSection({super.key, this.newsFetcher});

  @override
  State<ScorePartnerNewsSection> createState() =>
      _ScorePartnerNewsSectionState();
}

class _ScorePartnerNewsSectionState extends State<ScorePartnerNewsSection> {
  static const List<({String label, String query})> _topics = [
    (label: 'All World', query: 'cricket'),
    (label: 'ICC & Tours', query: 'ICC cricket'),
    (label: 'IPL & T20', query: 'IPL T20 cricket'),
    (label: 'Test & ODI', query: 'Test ODI cricket'),
    (label: "Women's", query: 'women cricket'),
  ];

  int _selectedTopicIndex = 0;
  int _requestSeq = 0;
  bool _isLoading = true;
  String? _error;
  List<NewsArticle> _articles = const [];

  @override
  void initState() {
    super.initState();
    _loadNews();
  }

  Future<List<NewsArticle>> _defaultFetcher({String? query, int limit = 8}) {
    return ScorePartnerAIService.instance.getCricketNews(
      query: query,
      limit: limit,
      throwOnError: true,
    );
  }

  Future<void> refresh() => _loadNews();

  Future<void> _loadNews() async {
    final seq = ++_requestSeq;
    final topic = _topics[_selectedTopicIndex];
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final fetcher = widget.newsFetcher ?? _defaultFetcher;
      final results = await fetcher(query: topic.query, limit: 8);
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _articles = results;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  void _openArticle(NewsArticle article) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NewsDetailScreen(
          article: article,
          relatedArticles: _articles,
          categoryLabel: _topics[_selectedTopicIndex].label,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(20.w, 24.h, 12.w, 8.h),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8.w,
                      runSpacing: 4.h,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'ScorePartner News',
                          style: TextStyle(
                            fontSize: 16.sp,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                            color: th.textPrimary,
                          ),
                        ),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 7.w,
                            vertical: 2.h,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryOrange.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10.r),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.public_rounded,
                                size: 11.sp,
                                color: AppTheme.primaryOrange,
                              ),
                              SizedBox(width: 3.w),
                              Text(
                                'WORLD',
                                style: TextStyle(
                                  fontSize: 9.sp,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.primaryOrange,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      'Latest cricket headlines from around the world',
                      style: TextStyle(
                        fontSize: 12.sp,
                        color: th.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Refresh cricket news',
                onPressed: _isLoading ? null : _loadNews,
                icon: _isLoading
                    ? SizedBox(
                        width: 18.w,
                        height: 18.w,
                        child: const CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.primaryOrange,
                        ),
                      )
                    : const Icon(
                        Icons.refresh_rounded,
                        color: AppTheme.primaryOrange,
                      ),
              ),
            ],
          ),
        ),

        // World Cricket Filter Chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: 20.w),
          child: Row(
            children: List.generate(_topics.length, (index) {
              final selected = index == _selectedTopicIndex;
              return Padding(
                padding: EdgeInsets.only(
                  right: index == _topics.length - 1 ? 0 : 8.w,
                ),
                child: ChoiceChip(
                  label: Text(
                    _topics[index].label,
                    style: TextStyle(
                      fontSize: 12.sp,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? Colors.white : th.textPrimary,
                    ),
                  ),
                  selected: selected,
                  showCheckmark: false,
                  selectedColor: AppTheme.primaryOrange,
                  backgroundColor: th.containerColor,
                  side: BorderSide(
                    color: selected ? AppTheme.primaryOrange : th.borderColor,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20.r),
                  ),
                  onSelected: (_) {
                    if (_selectedTopicIndex == index) return;
                    setState(() => _selectedTopicIndex = index);
                    _loadNews();
                  },
                ),
              );
            }),
          ),
        ),
        SizedBox(height: 12.h),

        if (_isLoading && _articles.isEmpty)
          _buildNewsSkeleton(context)
        else if (_error != null && _articles.isEmpty)
          _buildNewsStatusCard(
            context,
            icon: Icons.cloud_off_rounded,
            title: 'Could not load world cricket news',
            message: ScorePartnerErrorState.sanitizeMessage(_error!),
            actionLabel: 'Retry',
          )
        else if (_articles.isEmpty)
          _buildNewsStatusCard(
            context,
            icon: Icons.newspaper_rounded,
            title: 'No cricket news available',
            message: 'Pull or tap refresh to check for the latest updates.',
            actionLabel: 'Refresh',
          )
        else ...[
          _buildFeaturedNewsCard(context, _articles.first),
          ..._articles
              .skip(1)
              .map((article) => _buildCompactNewsCard(context, article)),
        ],
      ],
    );
  }

  Widget _buildNewsSkeleton(BuildContext context) {
    final th = ThemeHelper.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 20.w),
      child: Column(
        children: [
          Container(
            padding: EdgeInsets.all(14.w),
            decoration: BoxDecoration(
              color: th.cardBg,
              borderRadius: BorderRadius.circular(18.r),
              border: Border.all(color: th.borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ScorePartnerSkeleton(
                  width: double.infinity,
                  height: 150.h,
                  borderRadius: 12.r,
                ),
                SizedBox(height: 12.h),
                ScorePartnerSkeleton(
                  width: 120.w,
                  height: 12.h,
                  borderRadius: 4.r,
                ),
                SizedBox(height: 8.h),
                ScorePartnerSkeleton(
                  width: double.infinity,
                  height: 16.h,
                  borderRadius: 4.r,
                ),
              ],
            ),
          ),
          SizedBox(height: 10.h),
          ScorePartnerSkeleton.listItem(),
        ],
      ),
    );
  }

  Widget _buildNewsStatusCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String message,
    required String actionLabel,
  }) {
    final th = ThemeHelper.of(context);
    return Container(
      width: double.infinity,
      margin: EdgeInsets.symmetric(horizontal: 20.w, vertical: 4.h),
      padding: EdgeInsets.all(20.w),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: th.borderColor),
      ),
      child: Column(
        children: [
          Icon(icon, color: AppTheme.primaryOrange, size: 36.sp),
          SizedBox(height: 10.h),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15.sp,
              fontWeight: FontWeight.bold,
              color: th.textPrimary,
            ),
          ),
          SizedBox(height: 6.h),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5.sp,
              color: th.textSecondary,
              height: 1.4,
            ),
          ),
          SizedBox(height: 14.h),
          ElevatedButton.icon(
            onPressed: _loadNews,
            icon: const Icon(Icons.refresh_rounded, size: 18, color: Colors.white),
            label: Text(actionLabel, style: const TextStyle(color: Colors.white)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryOrange,
              padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 10.h),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12.r),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeaturedNewsCard(BuildContext context, NewsArticle article) {
    final th = ThemeHelper.of(context);
    final timeAgo = formatNewsRelativeTime(article.publishedAt);

    return Container(
      margin: EdgeInsets.fromLTRB(20.w, 0, 20.w, 12.h),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: th.borderColor),
        boxShadow: [
          BoxShadow(
            color: th.shadowColor,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _openArticle(article),
          borderRadius: BorderRadius.circular(18.r),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  NewsArticleImage(
                    imageUrl: article.imageUrl,
                    width: double.infinity,
                    height: 176.h,
                    borderRadius: 17.r,
                    iconSize: 42.sp,
                    badgeLabel: article.source,
                  ),
                  Positioned(
                    left: 12.w,
                    top: 12.h,
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10.w,
                        vertical: 4.h,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.68),
                        borderRadius: BorderRadius.circular(12.r),
                      ),
                      child: Text(
                        article.source,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.sp,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: EdgeInsets.all(14.w),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      article.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.bold,
                        color: th.textPrimary,
                        height: 1.3,
                      ),
                    ),
                    if (article.summary.trim().isNotEmpty) ...[
                      SizedBox(height: 6.h),
                      Text(
                        article.summary.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.sp,
                          color: th.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    ],
                    SizedBox(height: 10.h),
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        spacing: 8.w,
                        runSpacing: 6.h,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.access_time_rounded,
                                size: 14.sp,
                                color: AppTheme.primaryOrange,
                              ),
                              SizedBox(width: 4.w),
                              Flexible(
                                child: Text(
                                  timeAgo,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5.sp,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.primaryOrange,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Read story',
                                style: TextStyle(
                                  fontSize: 12.sp,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.primaryOrange,
                                ),
                              ),
                              SizedBox(width: 2.w),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 15.sp,
                                color: AppTheme.primaryOrange,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompactNewsCard(BuildContext context, NewsArticle article) {
    final th = ThemeHelper.of(context);
    final timeAgo = formatNewsRelativeTime(article.publishedAt);

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 20.w, vertical: 6.h),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: th.borderColor),
        boxShadow: [
          BoxShadow(
            color: th.shadowColor,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _openArticle(article),
          borderRadius: BorderRadius.circular(16.r),
          child: Padding(
            padding: EdgeInsets.all(12.w),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NewsArticleImage(
                  imageUrl: article.imageUrl,
                  width: 84.w,
                  height: 84.w,
                  borderRadius: 12.r,
                  iconSize: 28.sp,
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6.w,
                        runSpacing: 4.h,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 7.w,
                              vertical: 2.h,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryOrange
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6.r),
                            ),
                            child: Text(
                              article.source,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.sp,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primaryOrange,
                              ),
                            ),
                          ),
                          Text(
                            timeAgo,
                            style: TextStyle(
                              fontSize: 10.5.sp,
                              color: th.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 6.h),
                      Text(
                        article.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.sp,
                          fontWeight: FontWeight.bold,
                          color: th.textPrimary,
                          height: 1.25,
                        ),
                      ),
                      if (article.summary.trim().isNotEmpty) ...[
                        SizedBox(height: 4.h),
                        Text(
                          article.summary.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.sp,
                            color: th.textSecondary,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                SizedBox(width: 4.w),
                Padding(
                  padding: EdgeInsets.only(top: 28.h),
                  child: Icon(
                    Icons.chevron_right_rounded,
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
