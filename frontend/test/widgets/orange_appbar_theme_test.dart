import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/presentation/screens/main/leaderboard_screen.dart';
import 'package:scorepatner/presentation/screens/matches/player_selection_screen.dart';
import 'package:scorepatner/presentation/widgets/common/scorepartner_app_bar.dart';

Widget _wrapScreenUtil({
  required Widget child,
  ThemeMode themeMode = ThemeMode.light,
}) {
  return ScreenUtilInit(
    designSize: const Size(390, 844),
    minTextAdapt: true,
    splitScreenMode: true,
    builder: (context, _) {
      return MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeMode,
        home: child,
      );
    },
  );
}

class _PushHost extends StatelessWidget {
  final WidgetBuilder targetBuilder;

  const _PushHost({required this.targetBuilder});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: () {
            Navigator.of(context).push(MaterialPageRoute(builder: targetBuilder));
          },
          child: const Text('Open Screen'),
        ),
      ),
    );
  }
}

void main() {
  group('ScorePartnerAppBar & Orange Header Contrast', () {
    testWidgets(
      'renders crisp white back & action icons over orange stadium gradient and pops route',
      (tester) async {
        await tester.pumpWidget(
          _wrapScreenUtil(
            child: _PushHost(
              targetBuilder: (_) => Scaffold(
                appBar: ScorePartnerAppBar(
                  titleText: 'Matches',
                  subtitle: 'Live Fixtures & Results',
                  actions: [
                    IconButton(
                      icon: const Icon(Icons.share),
                      tooltip: 'Share',
                      onPressed: () {},
                    ),
                  ],
                ),
                body: const SizedBox.shrink(),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Screen'));
        await tester.pumpAndSettle();

        expect(find.byType(ScorePartnerHeaderBackdrop), findsOneWidget);
        expect(find.byType(ScorePartnerGlassIconButton), findsOneWidget);
        expect(find.text('Matches'), findsOneWidget);
        expect(find.text('Live Fixtures & Results'), findsOneWidget);

        final appBar = tester.widget<AppBar>(find.byType(AppBar));
        expect(appBar.foregroundColor, Colors.white);
        expect(appBar.iconTheme?.color, Colors.white);
        expect(appBar.actionsIconTheme?.color, Colors.white);

        final backIcon = tester.widget<Icon>(
          find.byIcon(Icons.arrow_back_ios_new_rounded),
        );
        expect(backIcon.color, Colors.white);

        final shareContext = tester.element(find.byIcon(Icons.share));
        expect(IconTheme.of(shareContext).color, Colors.white);

        // Verify back button pops back to host screen cleanly.
        await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Open Screen'), findsOneWidget);
      },
    );

    testWidgets(
      'supports TabBar bottom without overflow on narrow 320x568 viewport',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _wrapScreenUtil(
            child: _PushHost(
              targetBuilder: (_) => DefaultTabController(
                length: 3,
                child: Scaffold(
                  appBar: ScorePartnerAppBar(
                    titleText:
                        'Very Long Tournament Header Title That Truncates',
                    subtitle: 'Hyderabad Premier Cricket Association League',
                    actions: [
                      IconButton(
                        icon: const Icon(Icons.refresh),
                        onPressed: () {},
                      ),
                    ],
                    bottom: const TabBar(
                      tabs: [
                        Tab(text: 'LIVE'),
                        Tab(text: 'Upcoming'),
                        Tab(text: 'Completed'),
                      ],
                    ),
                  ),
                  body: const TabBarView(
                    children: [
                      Center(child: Text('Live Tab')),
                      Center(child: Text('Upcoming Tab')),
                      Center(child: Text('Completed Tab')),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Screen'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final appBarWidget = tester.widget<ScorePartnerAppBar>(
          find.byType(ScorePartnerAppBar),
        );
        expect(
          appBarWidget.preferredSize.height,
          closeTo(kToolbarHeight + kTextTabBarHeight, 1.0),
        );
      },
    );

    testWidgets(
      'respects dark theme modes with high-contrast white icons',
      (tester) async {
        await tester.pumpWidget(
          _wrapScreenUtil(
            themeMode: ThemeMode.dark,
            child: _PushHost(
              targetBuilder: (_) => const Scaffold(
                appBar: ScorePartnerAppBar(
                  titleText: 'Leaderboard',
                  useDarkModeBar: true,
                ),
                body: SizedBox.shrink(),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Screen'));
        await tester.pumpAndSettle();

        final darkSurfaceBar = tester.widget<AppBar>(find.byType(AppBar));
        expect(darkSurfaceBar.backgroundColor, AppTheme.darkAppBar);
        expect(darkSurfaceBar.iconTheme?.color, Colors.white);
        expect(find.byType(ScorePartnerHeaderBackdrop), findsNothing);
      },
    );

    testWidgets(
      'PlayerSelectionScreen and pushed LeaderboardScreen display visible white back buttons',
      (tester) async {
        await tester.pumpWidget(
          _wrapScreenUtil(
            child: _PushHost(
              targetBuilder: (_) => PlayerSelectionScreen(
                teamName: 'Royal Strikers XI',
                onPlayersSelected: (_) {},
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Screen'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(ScorePartnerAppBar), findsOneWidget);
        expect(
          tester.widget<Icon>(find.byIcon(Icons.arrow_back_ios_new_rounded)).color,
          Colors.white,
        );

        await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Open Screen'), findsOneWidget);

        // Now verify LeaderboardScreen in light mode renders orange stadium bar + white back/refresh icons.
        await tester.pumpWidget(
          _wrapScreenUtil(
            child: _PushHost(
              targetBuilder: (_) => const LeaderboardScreen(),
            ),
          ),
        );

        await tester.tap(find.text('Open Screen'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.byType(ScorePartnerHeaderBackdrop), findsOneWidget);
        expect(
          tester.widget<Icon>(find.byIcon(Icons.arrow_back_ios_new_rounded)).color,
          Colors.white,
        );
        expect(
          tester.widget<Icon>(find.byIcon(Icons.refresh_rounded)).color,
          Colors.white,
        );
      },
    );

    testWidgets(
      'collapsed SliverAppBar tournament header preserves visible glass controls and collapsed title',
      (tester) async {
        await tester.pumpWidget(
          _wrapScreenUtil(
            child: _PushHost(
              targetBuilder: (context) => Scaffold(
                body: NestedScrollView(
                  headerSliverBuilder: (context, innerBoxIsScrolled) => [
                    SliverAppBar(
                      expandedHeight: 304,
                      pinned: true,
                      backgroundColor: ScorePartnerHeaderPalette.solidFallback(),
                      foregroundColor: Colors.white,
                      iconTheme: ScorePartnerHeaderPalette.whiteIconTheme,
                      actionsIconTheme: ScorePartnerHeaderPalette.whiteIconTheme,
                      leading: Center(
                        child: ScorePartnerGlassIconButton.back(context),
                      ),
                      title: AnimatedOpacity(
                        duration: const Duration(milliseconds: 120),
                        opacity: innerBoxIsScrolled ? 1.0 : 0.0,
                        child: const Text(
                          'Summer Champions Cup',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      actions: [
                        Center(
                          child: ScorePartnerGlassIconButton(
                            icon: Icons.share_rounded,
                            tooltip: 'Share Tournament',
                            onPressed: () {},
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.only(right: 10, left: 4),
                          child: Center(
                            child: ScorePartnerGlassIconBox(
                              icon: Icons.more_vert_rounded,
                            ),
                          ),
                        ),
                      ],
                      flexibleSpace: Stack(
                        fit: StackFit.expand,
                        children: [
                          const FlexibleSpaceBar(
                            background: ScorePartnerHeaderBackdrop(),
                          ),
                        ],
                      ),
                    ),
                  ],
                  body: ListView.builder(
                    itemCount: 30,
                    itemBuilder: (_, i) => ListTile(title: Text('Fixture $i')),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Screen'));
        await tester.pumpAndSettle();

        // Scroll to collapse SliverAppBar.
        await tester.drag(find.byType(NestedScrollView), const Offset(0, -400));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Summer Champions Cup'), findsOneWidget);
        expect(
          tester.widget<Icon>(find.byIcon(Icons.arrow_back_ios_new_rounded)).color,
          Colors.white,
        );
        expect(
          tester.widget<Icon>(find.byIcon(Icons.share_rounded)).color,
          Colors.white,
        );
        expect(
          tester.widget<Icon>(find.byIcon(Icons.more_vert_rounded)).color,
          Colors.white,
        );

        await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Open Screen'), findsOneWidget);
      },
    );
  });
}
