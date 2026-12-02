import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/constants/app_constants.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/presentation/screens/home/home_screen.dart';
import 'package:scorepatner/presentation/widgets/get_app_sheet.dart';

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

void main() {
  testWidgets(
      'HomeScreen trailing action shows GetAppButton on web and chat on mobile',
      (tester) async {
    await tester.pumpWidget(
      _wrapWithApp(
        child: Scaffold(
          appBar: AppBar(
            actions: [
              Builder(
                builder: (context) =>
                    HomeScreen.buildTrailingAction(context, isWeb: true),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(GetAppButton), findsOneWidget);
    expect(find.text('Get App'), findsOneWidget);
    expect(find.byIcon(Icons.chat_bubble_outline_rounded), findsNothing);

    await tester.pumpWidget(
      _wrapWithApp(
        child: Scaffold(
          appBar: AppBar(
            actions: [
              Builder(
                builder: (context) =>
                    HomeScreen.buildTrailingAction(context, isWeb: false),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(GetAppButton), findsNothing);
    expect(find.byIcon(Icons.chat_bubble_outline_rounded), findsOneWidget);
  });

  testWidgets(
      'GetAppButton opens sheet and handles configured and placeholder download links',
      (tester) async {
    String? launchedUrl;

    await tester.pumpWidget(
      _wrapWithApp(
        child: Scaffold(
          appBar: AppBar(
            actions: [
              Builder(
                builder: (context) => GetAppButton(
                  onTap: () => showGetAppSheet(
                    context,
                    onLaunchUrl: (url) async {
                      launchedUrl = url;
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Get App'));
    await tester.pumpAndSettle();

    expect(find.text('Get ${AppConstants.appName} App'), findsOneWidget);
    expect(find.text('Google Play'), findsOneWidget);
    expect(find.text('Download APK'), findsOneWidget);
    expect(find.text('App Store'), findsOneWidget);

    await tester.ensureVisible(find.text('Google Play'));
    await tester.tap(find.text('Google Play'));
    await tester.pumpAndSettle();
    expect(launchedUrl, AppConstants.androidPlayStoreUrl);

    // Re-open and test unconfigured APK link fallback
    await tester.tap(find.text('Get App'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Download APK'));
    await tester.tap(find.text('Download APK'));
    await tester.pumpAndSettle();
    expect(find.text('APK download link coming soon'), findsOneWidget);
  });

  testWidgets(
      'GetAppButton and GetAppSheet do not overflow on narrow viewport with 2.0x text scale',
      (tester) async {
    final errors = <FlutterErrorDetails>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = previousOnError);

    const viewport = Size(320, 568);
    await tester.binding.setSurfaceSize(viewport);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrapWithApp(
        textScale: 2.0,
        child: Scaffold(
          appBar: AppBar(
            leading: const Icon(Icons.menu),
            title: const Text('ScorePartner'),
            centerTitle: true,
            actions: const [
              Icon(Icons.notifications_outlined),
              GetAppButton(),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(GetAppButton));
    await tester.pumpAndSettle();

    expect(errors, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
