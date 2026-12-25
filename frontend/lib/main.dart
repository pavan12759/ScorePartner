import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:app_links/app_links.dart';
import 'dart:async';
import 'firebase_options.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/deep_link_parser.dart';
import 'data/models/team_model.dart';
import 'data/models/user_model.dart';
import 'presentation/providers/auth_provider.dart';
import 'presentation/screens/main/main_navigation.dart';
import 'data/services/notification_service.dart';
import 'data/services/api_service.dart';
import 'data/services/firebase_data_service.dart';
import 'data/services/floating_bubble_channel.dart';
import 'presentation/screens/profile/player_profile_screen.dart';
import 'presentation/screens/tournament/tournament_details_screen.dart';
import 'presentation/screens/matches/match_detail_screen.dart';
import 'presentation/providers/theme_provider.dart';
import 'presentation/providers/floating_bubble_provider.dart';
import 'presentation/screens/splash/splash_screen.dart';
import 'presentation/screens/teams/team_details_screen.dart';
import 'presentation/screens/teams/team_invitation_screen.dart';
import 'presentation/screens/tournament/tournament_invitation_screen.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  debugPrint("Handling a background message: ${message.messageId}");
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Firebase with platform-specific options
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    debugPrint('✅ Firebase initialized successfully');
    
    // Set up background message handler
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  } catch (e) {
    debugPrint('❌ Firebase initialization failed: $e');
  }
  
  runApp(const ScorePartnerApp());
}

class ScorePartnerApp extends StatefulWidget {
  const ScorePartnerApp({super.key});

  @override
  State<ScorePartnerApp> createState() => _ScorePartnerAppState();
}

class _ScorePartnerAppState extends State<ScorePartnerApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();
  late AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;
  String? _lastHandledLink;

  @override
  void initState() {
    super.initState();
    ApiService.instance.initialize().then((_) {
      unawaited(ApiService.instance.warmUp());
    });
    _initNotifications();
    _initDeepLinks();
    _initBubbleNavigation();
  }

  void _initBubbleNavigation() {
    if (kIsWeb) return;
    FloatingBubbleChannel.instance.onOpenMatch = _openMatchFromBubble;
    unawaited(
      FloatingBubbleChannel.instance.consumePendingBubbleMatchId().then((id) {
        if (id != null && id.isNotEmpty) {
          _openMatchFromBubble(id);
        }
      }),
    );
  }

  void _pushScreen(Widget screen) {
    if (!mounted) return;
    final nav = _navigatorKey.currentState;
    if (nav != null) {
      nav.push(MaterialPageRoute(builder: (_) => screen));
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _navigatorKey.currentState?.push(
            MaterialPageRoute(builder: (_) => screen),
          );
        }
      });
    }
  }

  void _openMatchFromBubble(String matchId) {
    if (!mounted || matchId.isEmpty) return;
    _pushScreen(MatchDetailScreen(matchId: matchId));
  }

  @override
  void dispose() {
    _linkSubscription?.cancel();
    super.dispose();
  }

  Future<void> _initNotifications() async {
    await NotificationService().init(
      context,
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _scaffoldMessengerKey,
    );
  }

  Future<void> _initDeepLinks() async {
    // Web initial routes are handled directly by MaterialApp.onGenerateInitialRoutes;
    // skipping app_links on web avoids duplicate pushes from app_links_web.
    if (kIsWeb) return;

    _appLinks = AppLinks();

    // Check initial link if app was cold started from a link
    try {
      final initialUri = await _appLinks.getInitialLink();
      if (initialUri != null) {
        _handleDeepLink(initialUri);
      }
    } catch (e) {
      debugPrint('Failed to get initial deep link: $e');
    }

    // Attach a listener to listen for foreground links
    _linkSubscription = _appLinks.uriLinkStream.listen((uri) {
      _handleDeepLink(uri);
    }, onError: (err) {
      debugPrint('Deep link stream error: $err');
    });
  }

  Widget _buildDeepLinkScreen(DeepLinkTarget target) {
    switch (target.type) {
      case DeepLinkType.match:
        return MatchDetailScreen(matchId: target.id);
      case DeepLinkType.team:
        return _TeamDeepLinkLoader(teamKey: target.id);
      case DeepLinkType.tournament:
        return _TournamentDeepLinkLoader(tournamentId: target.id);
      case DeepLinkType.player:
        return _PlayerDeepLinkLoader(playerKey: target.id);
      case DeepLinkType.teamInvite:
        return TeamInvitationScreen(
          teamId: target.id,
          inviteToken: target.inviteToken,
        );
      case DeepLinkType.tournamentInvite:
        return TournamentInvitationScreen(
          tournamentId: target.id,
          inviteToken: target.inviteToken,
        );
    }
  }

  void _handleDeepLink(Uri uri) {
    debugPrint('Received deep link: $uri');
    final key = uri.toString();
    if (_lastHandledLink == key) return;
    _lastHandledLink = key;

    final target = parseDeepLinkUri(uri);
    if (target == null || !mounted) return;
    _pushScreen(_buildDeepLinkScreen(target));
  }

  Widget _buildRootHome() {
    return SplashScreen(
      child: Consumer<AuthProvider>(
        builder: (context, auth, _) {
          // Show loading while auth is initializing
          if (!auth.isAuthInitialized) {
            return const Scaffold(
              body: Center(
                child: CircularProgressIndicator(
                  color: Color(0xFFFF8D48),
                ),
              ),
            );
          }

          // Always show MainNavigation so Home, Search, and Matches
          // are accessible without login. Profile tab will show
          // LoginScreen for unauthenticated users.
          return const MainNavigation();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // If it's a wide screen (like desktop web), we set designSize to the actual 
        // window size so that 1.w == 1 pixel, preventing everything from becoming massive.
        final isDesktopWide = constraints.maxWidth > 600;
        final designSize = isDesktopWide 
            ? Size(constraints.maxWidth, constraints.maxHeight) 
            : const Size(390, 844);

        return ScreenUtilInit(
          designSize: designSize,
          minTextAdapt: true,
          splitScreenMode: true,
          builder: (context, child) {
        return MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AuthProvider()),
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ChangeNotifierProvider(create: (_) => FloatingBubbleProvider()),
          ],
          child: Consumer<ThemeProvider>(
            builder: (context, themeProvider, _) {
              return MaterialApp(
                navigatorKey: _navigatorKey,
                scaffoldMessengerKey: _scaffoldMessengerKey,
                title: 'ScorePartner',
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: themeProvider.themeMode,
                builder: (context, widget) {
                  ErrorWidget.builder = (FlutterErrorDetails details) {
                    // Log technical details for debugging
                    debugPrint('ErrorWidget: ${details.exception}');
                    debugPrint('Stack: ${details.stack}');

                    return Material(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      child: SafeArea(
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.error_outline_rounded,
                                  size: 64,
                                  color: const Color(0xFFFF8D48),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'Something went wrong',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context).colorScheme.onSurface,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Please restart the app. If the problem persists, contact support.',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  };

                  return MediaQuery.withClampedTextScaling(
                    minScaleFactor: 1.0,
                    maxScaleFactor: 2.0,
                    child: widget ?? const SizedBox.shrink(),
                  );
                },
                onGenerateInitialRoutes: (String initialRouteName) {
                  final routes = <Route<dynamic>>[
                    MaterialPageRoute(
                      settings: const RouteSettings(name: '/'),
                      builder: (_) => _buildRootHome(),
                    ),
                  ];
                  final Uri? initialUri = kIsWeb &&
                          (initialRouteName.isEmpty || initialRouteName == '/')
                      ? Uri.base
                      : Uri.tryParse(initialRouteName);
                  if (initialUri != null) {
                    final target = parseDeepLinkUri(initialUri);
                    if (target != null) {
                      routes.add(
                        MaterialPageRoute(
                          settings: RouteSettings(name: initialRouteName),
                          builder: (_) => _buildDeepLinkScreen(target),
                        ),
                      );
                    }
                  }
                  return routes;
                },
                onGenerateRoute: (RouteSettings settings) {
                  final uri = Uri.tryParse(settings.name ?? '/');
                  final target = uri != null ? parseDeepLinkUri(uri) : null;
                  return MaterialPageRoute(
                    settings: settings,
                    builder: (_) => target != null
                        ? _buildDeepLinkScreen(target)
                        : _buildRootHome(),
                  );
                },
                debugShowCheckedModeBanner: false,
              );
            },
          ),
        );
      },
    );
      },
    );
  }
}

class _TeamDeepLinkLoader extends StatelessWidget {
  final String teamKey;

  const _TeamDeepLinkLoader({required this.teamKey});

  Future<TeamModel?> _resolveTeam() async {
    final normalized = teamKey.trim();
    if (normalized.isEmpty) return null;
    if (normalized.toUpperCase().startsWith('SPT')) {
      final bySpt = await FirebaseDataService.instance.getTeamBySptId(normalized);
      if (bySpt != null) return bySpt;
    }
    return await FirebaseDataService.instance.getTeamById(normalized);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<TeamModel?>(
      future: _resolveTeam(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: Color(0xFFFF8D48)),
            ),
          );
        }
        final team = snapshot.data;
        if (team == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Team')),
            body: const Center(child: Text('Team not found')),
          );
        }
        return TeamDetailsScreen(team: team);
      },
    );
  }
}

class _TournamentDeepLinkLoader extends StatelessWidget {
  final String tournamentId;

  const _TournamentDeepLinkLoader({required this.tournamentId});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: FirebaseDataService.instance.getTournamentById(tournamentId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: Color(0xFFFF8D48)),
            ),
          );
        }
        final tournament = snapshot.data;
        if (tournament == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Tournament')),
            body: const Center(child: Text('Tournament not found')),
          );
        }
        return TournamentDetailsScreen(tournament: tournament);
      },
    );
  }
}

class _PlayerDeepLinkLoader extends StatelessWidget {
  final String playerKey;

  const _PlayerDeepLinkLoader({required this.playerKey});

  Future<UserModel?> _resolvePlayer() async {
    final normalized = playerKey.trim();
    if (normalized.isEmpty) return null;
    if (normalized.toUpperCase().startsWith('SPP')) {
      final bySpp = await FirebaseDataService.instance.getUserBySppId(normalized);
      if (bySpp != null) return bySpp;
    }
    return await FirebaseDataService.instance.findUserByAnyId(normalized);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<UserModel?>(
      future: _resolvePlayer(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: Color(0xFFFF8D48)),
            ),
          );
        }
        final player = snapshot.data;
        if (player == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Player Profile')),
            body: const Center(child: Text('Player not found')),
          );
        }
        return PlayerProfileScreen(player: player);
      },
    );
  }
}

