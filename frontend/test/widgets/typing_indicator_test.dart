import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/presentation/widgets/typing_indicator.dart';

Widget _wrapWithScreenUtil({
  required Widget child,
  required Size viewport,
  double textScale = 1.0,
}) {
  return MediaQuery(
    data: MediaQueryData(
      size: viewport,
      textScaler: TextScaler.linear(textScale),
    ),
    child: ScreenUtilInit(
      designSize: viewport.width > 600 ? viewport : const Size(390, 844),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (_, _) => MaterialApp(
        home: Scaffold(
          body: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [child],
          ),
        ),
      ),
    ),
  );
}

void main() {
  test('computeCricketTypingFrame moves ball toward bat, strikes, and launches away', () {
    final start = computeCricketTypingFrame(0.05);
    final midApproach = computeCricketTypingFrame(0.32);
    final impact = computeCricketTypingFrame(0.50);
    final followThrough = computeCricketTypingFrame(0.65);

    // Ball approaches bat from right to sweet-spot contact
    expect(start.ballPos.dx, greaterThan(midApproach.ballPos.dx));
    expect(midApproach.ballPos.dx, greaterThanOrEqualTo(impact.ballPos.dx));
    expect(start.impactProgress, 0.0);

    // Bat swings down to strike and triggers impact + outgoing travel
    expect(impact.batAngleRad, greaterThan(midApproach.batAngleRad));
    expect(followThrough.ballPos.dx, greaterThan(impact.ballPos.dx));
    expect(followThrough.impactProgress, greaterThan(0.0));
    expect(followThrough.trailProgress, greaterThan(0.0));
    expect(followThrough.ballOpacity, greaterThan(0.0));
  });

  testWidgets('TypingIndicatorBubble animates while typing and hides when stopped', (tester) async {
    await tester.pumpWidget(
      _wrapWithScreenUtil(
        viewport: const Size(390, 844),
        child: const TypingIndicatorBubble(isTyping: true),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byType(TypingIndicator), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);

    // Advance animation through impact and confirm continuous loop runs cleanly
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);

    // User stops typing or sends message -> bubble and controller unmount cleanly
    await tester.pumpWidget(
      _wrapWithScreenUtil(
        viewport: const Size(390, 844),
        child: const TypingIndicatorBubble(isTyping: false),
      ),
    );
    await tester.pump();
    expect(find.byType(TypingIndicator), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TypingIndicatorBubble renders without overflow on narrow Android and wide Web', (tester) async {
    for (final entry in <(Size, double)>[
      (const Size(320, 568), 2.0), // Narrow Android + large text scale
      (const Size(1440, 900), 1.0), // Wide Flutter Web
    ]) {
      tester.view.physicalSize = entry.$1;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _wrapWithScreenUtil(
          viewport: entry.$1,
          textScale: entry.$2,
          child: const TypingIndicatorBubble(isTyping: true),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(TypingIndicator), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
