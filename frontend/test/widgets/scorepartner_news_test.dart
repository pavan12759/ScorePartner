import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/ai_models.dart';
import 'package:scorepatner/presentation/screens/home/home_screen.dart';
import 'package:scorepatner/presentation/screens/home/news_detail_screen.dart';

Widget _wrapWithApp({
  required Widget child,
  double textScale = 1.0,
}) {
  return LayoutBuilder(
    builder: (context, constraints) {
      final isDesktopWide = constraints.maxWidth > 600;
      final designSize = isDesktopWide
          ? Size(constraints.maxWidth, constraints.maxHeight)
          : const Size(390, 844);

      return ScreenUtilInit(
        designSize: designSize,
        minTextAdapt: true,
        splitScreenMode: true,
        rebuildFactor: RebuildFactors.always,
        builder: (context, _) {
          return MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, appChild) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
              ),
              child: appChild ?? const SizedBox.shrink(),
            ),
            home: child,
          );
        },
      );
    },
  );
}

List<NewsArticle> _sampleArticles() => [
      NewsArticle(
        id: 'https://example.com/1',
        title: 'Australia and India set for Boxing Day Test thriller in Melbourne',
        summary: 'Both sides name strong pace attacks ahead of the crucial fourth Test.',
        content: 'Full pitch report and squad updates from MCG ahead of day one.',
        author: 'World Cricket Desk',
        source: 'ESPNcricinfo',
        url: 'https://example.com/1',
        publishedAt: DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
        imageUrl: null,
      ),
      NewsArticle(
        id: 'https://example.com/2',
        title: 'England confirm white-ball squad for Champions Trophy warm-ups',
        summary: 'Key all-rounders return to full fitness ahead of the tournament.',
        source: 'BBC Sport',
        url: 'https://example.com/2',
        publishedAt: DateTime.now().subtract(const Duration(hours: 5)).toIso8601String(),
        imageUrl: null,
      ),
    ];

void main() {
  testWidgets(
      'ScorePartnerNewsSection loads world cricket news, filters by topic, and opens NewsDetailScreen with image and info',
      (tester) async {
    final queries = <String?>[];

    await tester.pumpWidget(
      _wrapWithApp(
        child: Scaffold(
          body: SingleChildScrollView(
            child: ScorePartnerNewsSection(
              newsFetcher: ({String? query, int limit = 8}) async {
                queries.add(query);
                return _sampleArticles();
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ScorePartner News'), findsOneWidget);
    expect(queries, ['cricket']);
    expect(
      find.text('Australia and India set for Boxing Day Test thriller in Melbourne'),
      findsOneWidget,
    );
    expect(find.byType(NewsArticleImage), findsNWidgets(2));

    // Switch world topic filter chip
    await tester.tap(find.text('IPL & T20'));
    await tester.pumpAndSettle();
    expect(queries.last, 'IPL T20 cricket');

    // Tap the featured news card to open NewsDetailScreen
    await tester.tap(
      find.text('Australia and India set for Boxing Day Test thriller in Melbourne'),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NewsDetailScreen), findsOneWidget);
    expect(find.text('Full pitch report and squad updates from MCG ahead of day one.'),
        findsOneWidget);
    expect(find.text('By World Cricket Desk'), findsOneWidget);
    expect(find.text('Read Full Article on ESPNcricinfo'), findsOneWidget);
    expect(find.text('Related Cricket News'), findsOneWidget);
    expect(
      find.text('England confirm white-ball squad for Champions Trophy warm-ups'),
      findsOneWidget,
    );
  });

  testWidgets('ScorePartnerNewsSection shows retry state on failure and recovers',
      (tester) async {
    var shouldFail = true;

    await tester.pumpWidget(
      _wrapWithApp(
        child: Scaffold(
          body: SingleChildScrollView(
            child: ScorePartnerNewsSection(
              newsFetcher: ({String? query, int limit = 8}) async {
                if (shouldFail) {
                  throw Exception('SocketException: Network unreachable');
                }
                return _sampleArticles();
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Could not load world cricket news'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    shouldFail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(
      find.text('Australia and India set for Boxing Day Test thriller in Melbourne'),
      findsOneWidget,
    );
  });

  testWidgets(
      'ScorePartnerNewsSection and NewsDetailScreen do not overflow on 320px viewport at 2.0x text scale',
      (tester) async {
    final errors = <FlutterErrorDetails>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = errors.add;

    try {
      const viewport = Size(320, 568);
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.binding.setSurfaceSize(viewport);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _wrapWithApp(
          textScale: 2.0,
          child: Scaffold(
            body: SingleChildScrollView(
              child: ScorePartnerNewsSection(
                newsFetcher: ({String? query, int limit = 8}) async =>
                    _sampleArticles(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final headlineFinder = find.text(
        'Australia and India set for Boxing Day Test thriller in Melbourne',
      );
      await tester.ensureVisible(headlineFinder);
      await tester.pumpAndSettle();
      await tester.tap(headlineFinder);
      await tester.pumpAndSettle();

      expect(find.byType(NewsDetailScreen), findsOneWidget);
      expect(errors, isEmpty);
      expect(tester.takeException(), isNull);
    } finally {
      FlutterError.onError = previousOnError;
    }
  });

  testWidgets(
      'NewsArticleImage uses WebHtmlElementStrategy.prefer to avoid web CORS XHR errors',
      (tester) async {
    await tester.pumpWidget(
      _wrapWithApp(
        child: const Scaffold(
          body: NewsArticleImage(
            imageUrl: 'https://i.dailymail.com/example.jpg',
            width: 120,
            height: 80,
          ),
        ),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as NetworkImage;
    expect(provider.webHtmlElementStrategy, WebHtmlElementStrategy.prefer);
    expect(provider.url, 'https://i.dailymail.com/example.jpg');
  });
}
