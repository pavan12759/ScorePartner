import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/presentation/widgets/auth/otp_cricket_icons.dart';
import 'package:scorepatner/presentation/widgets/auth/premium_otp_input.dart';

Widget _wrapOtpTest(Widget child) {
  return ScreenUtilInit(
    designSize: const Size(390, 844),
    minTextAdapt: true,
    builder: (context, _) {
      return MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(body: Center(child: child)),
      );
    },
  );
}

void main() {
  testWidgets('PremiumOtpInput displays distinct error and verified states', (tester) async {
    await tester.pumpWidget(
      _wrapOtpTest(
        PremiumOtpInput(
          onCompleted: (_) {},
          hasError: true,
          errorMessage: 'ApiException: Invalid OTP. (Dev mode: use 123456) (status: 400)',
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Invalid OTP'), findsOneWidget);
    expect(find.text('Clear'), findsOneWidget);
    expect(find.byType(CricketWicketsDownIcon), findsOneWidget);

    await tester.pumpWidget(
      _wrapOtpTest(
        PremiumOtpInput(
          onCompleted: (_) {},
          isSuccess: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 950));

    expect(find.text('OTP VERIFIED ✓'), findsOneWidget);
    expect(find.byType(CricketBatBallIcon), findsOneWidget);
  });
}
