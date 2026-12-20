import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/presentation/providers/auth_provider.dart';
import 'package:scorepatner/presentation/screens/auth/user_onboarding_screen.dart';
import 'package:scorepatner/presentation/widgets/places_autocomplete_field.dart';

UserModel _makeOnboardingUser({
  String phoneNumber = '',
  String email = 'rookie@scorepartner.in',
  String name = '',
  bool isProfileComplete = false,
}) {
  return UserModel(
    uid: 'onboarding-uid-1',
    spPId: 'SPP10203040',
    email: email,
    phoneNumber: phoneNumber,
    name: name,
    role: 'batsman',
    gender: 'Male',
    battingStyle: 'right-hand',
    bowlingStyle: 'medium',
    age: 0,
    location: '',
    profileImageUrl: '',
    instagramUrl: '',
    bio: '',
    isVerified: true,
    isProfileComplete: isProfileComplete,
    createdAt: DateTime(2026, 1, 1),
    lastActiveAt: DateTime(2026, 1, 1),
    tennisBallStats: PlayerStats(
      matches: 0,
      runs: 0,
      wickets: 0,
      strikeRate: 0,
      economy: 0,
      bestScore: 0,
      bestBowling: '0/0',
      manOfMatches: 0,
      tournamentWins: 0,
    ),
    leatherBallStats: PlayerStats(
      matches: 0,
      runs: 0,
      wickets: 0,
      strikeRate: 0,
      economy: 0,
      bestScore: 0,
      bestBowling: '0/0',
      manOfMatches: 0,
      tournamentWins: 0,
    ),
  );
}

class _FakeOnboardingAuthProvider extends AuthProvider {
  _FakeOnboardingAuthProvider({super.initialUser}) : super.forTesting();

  UserModel? savedUser;
  int saveCalls = 0;

  @override
  UserModel? get user => savedUser ?? super.user;

  @override
  Future<void> updateUserProfile(UserModel user) async {
    saveCalls++;
    savedUser = user.copyWith(isProfileComplete: true);
    notifyListeners();
  }
}

Future<void> _pumpOnboarding(
  WidgetTester tester, {
  required _FakeOnboardingAuthProvider authProvider,
  Size viewport = const Size(412, 915),
  double devicePixelRatio = 1.0,
  ThemeMode themeMode = ThemeMode.light,
}) async {
  tester.view.physicalSize = Size(
    viewport.width * devicePixelRatio,
    viewport.height * devicePixelRatio,
  );
  tester.view.devicePixelRatio = devicePixelRatio;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ChangeNotifierProvider<AuthProvider>.value(
      value: authProvider,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxW = constraints.maxWidth > 0 ? constraints.maxWidth : viewport.width;
          final maxH = constraints.maxHeight > 0 ? constraints.maxHeight : viewport.height;
          final isDesktopWide = maxW > 600;
          final designSize = isDesktopWide ? Size(maxW, maxH) : const Size(390, 844);

          return ScreenUtilInit(
            designSize: designSize,
            minTextAdapt: true,
            splitScreenMode: true,
            builder: (_, child) => MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: themeMode,
              home: child,
            ),
            child: UserOnboardingScreen(
              onCompletedBuilder: (_) => const Scaffold(
                body: Center(child: Text('HOME_READY')),
              ),
            ),
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('UserOnboardingScreen static validators & age helper', () {
    test('validateFullName enforces non-empty and minimum 2 characters', () {
      expect(
        UserOnboardingScreen.validateFullName(null),
        'Please enter your full name',
      );
      expect(
        UserOnboardingScreen.validateFullName('   '),
        'Please enter your full name',
      );
      expect(
        UserOnboardingScreen.validateFullName('A'),
        'Name must be at least 2 characters',
      );
      expect(UserOnboardingScreen.validateFullName('Shubman Gill'), isNull);
    });

    test('validateLocation requires non-empty city or ground', () {
      expect(
        UserOnboardingScreen.validateLocation(null),
        'Please enter your city or ground',
      );
      expect(
        UserOnboardingScreen.validateLocation('  '),
        'Please enter your city or ground',
      );
      expect(UserOnboardingScreen.validateLocation('Hyderabad'), isNull);
    });

    test('validateOptionalPhone allows empty or valid 10-digit/E.164 phone', () {
      expect(UserOnboardingScreen.validateOptionalPhone(null), isNull);
      expect(UserOnboardingScreen.validateOptionalPhone('   '), isNull);
      expect(
        UserOnboardingScreen.validateOptionalPhone('12345'),
        'Enter a valid 10-digit mobile number',
      );
      expect(
        UserOnboardingScreen.validateOptionalPhone('9876543210'),
        isNull,
      );
      expect(
        UserOnboardingScreen.validateOptionalPhone('+91 98765 43210'),
        isNull,
      );
    });

    test('validateOptionalInstagram allows empty or handle without spaces', () {
      expect(UserOnboardingScreen.validateOptionalInstagram(null), isNull);
      expect(UserOnboardingScreen.validateOptionalInstagram('  '), isNull);
      expect(
        UserOnboardingScreen.validateOptionalInstagram('virat kohli'),
        'Instagram ID cannot contain spaces',
      );
      expect(
        UserOnboardingScreen.validateOptionalInstagram('@virat.kohli'),
        isNull,
      );
    });

    test('calculateAge handles birthday boundary accurately', () {
      final dob = DateTime(2000, 6, 15);
      expect(
        UserOnboardingScreen.calculateAge(dob, now: DateTime(2026, 6, 14)),
        25,
      );
      expect(
        UserOnboardingScreen.calculateAge(dob, now: DateTime(2026, 6, 15)),
        26,
      );
    });
  });

  group('UserOnboardingScreen UI & Validation Flows', () {
    testWidgets('shows required field errors and blocks saving when incomplete', (
      tester,
    ) async {
      final fakeAuth = _FakeOnboardingAuthProvider(
        initialUser: _makeOnboardingUser(
          phoneNumber: '',
          email: 'rookie@scorepartner.in',
        ),
      );

      await _pumpOnboarding(tester, authProvider: fakeAuth);

      expect(find.text('PLAYER CARD SETUP'), findsOneWidget);
      expect(find.text('Complete Your Profile'), findsOneWidget);
      expect(find.text('0/3 Required'), findsOneWidget);
      expect(find.text('rookie@scorepartner.in'), findsOneWidget);
      expect(find.text('Add Profile Photo'), findsOneWidget);
      expect(find.text('Upload Photo'), findsOneWidget);

      // Submit empty form
      final saveBtn = find.widgetWithText(ElevatedButton, 'Save Profile & Continue');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pump();

      expect(fakeAuth.saveCalls, 0);
      expect(find.text('Please enter your full name'), findsOneWidget);
      expect(find.text('Please select your date of birth'), findsOneWidget);
      expect(find.text('Please enter your city or ground'), findsOneWidget);
    });

    testWidgets('opens photo picker bottom sheet and allows selecting options', (
      tester,
    ) async {
      final fakeAuth = _FakeOnboardingAuthProvider(
        initialUser: _makeOnboardingUser(phoneNumber: '+919876543210'),
      );

      await _pumpOnboarding(
        tester,
        authProvider: fakeAuth,
        themeMode: ThemeMode.dark,
      );

      await tester.ensureVisible(find.text('Upload Photo'));
      await tester.tap(find.text('Upload Photo'));
      await tester.pumpAndSettle();

      expect(find.text('Profile Photo'), findsOneWidget);
      expect(find.text('Choose from Gallery'), findsOneWidget);

      // Close sheet cleanly
      Navigator.of(tester.element(find.text('Profile Photo'))).pop();
      await tester.pumpAndSettle();

      // Test role, gender, batting, bowling interactive selection
      await tester.ensureVisible(find.text('Other'));
      await tester.tap(find.text('Other'));
      await tester.pump();

      await tester.ensureVisible(find.text('All-rounder'));
      await tester.tap(find.text('All-rounder'));
      await tester.pump();

      await tester.ensureVisible(find.text('Left-hand'));
      await tester.tap(find.text('Left-hand'));
      await tester.pump();

      await tester.ensureVisible(find.text('Fast'));
      await tester.tap(find.text('Fast'));
      await tester.pump();

      expect(tester.takeException(), isNull);
    });

    testWidgets('updates progress counter, validates optional fields, and saves valid profile', (
      tester,
    ) async {
      final fakeAuth = _FakeOnboardingAuthProvider(
        initialUser: _makeOnboardingUser(
          phoneNumber: '',
          email: 'batter@scorepartner.in',
        ),
      );

      await _pumpOnboarding(tester, authProvider: fakeAuth);

      final textFields = find.byType(TextFormField);
      // Fill Full Name (first field)
      await tester.enterText(textFields.at(0), 'Shubman Gill');
      await tester.pump();
      expect(find.text('1/3 Required'), findsOneWidget);

      // Select Date of Birth via date picker
      final dobTrigger = find.text('Tap to pick date of birth');
      await tester.ensureVisible(dobTrigger);
      await tester.tap(dobTrigger);
      await tester.pumpAndSettle();

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('2/3 Required'), findsOneWidget);
      expect(find.textContaining('yrs'), findsOneWidget);

      // Enter Location in PlacesAutocompleteField
      final locationField = find.descendant(
        of: find.byType(PlacesAutocompleteField),
        matching: find.byType(TextFormField),
      );
      await tester.ensureVisible(locationField);
      await tester.enterText(locationField, 'Mohali');
      await tester.pump();
      expect(find.text('3/3 Required'), findsOneWidget);

      // Test invalid optional phone & Instagram before correcting
      await tester.ensureVisible(textFields.at(1));
      await tester.enterText(textFields.at(1), '123');
      await tester.ensureVisible(textFields.last);
      await tester.enterText(textFields.last, 'bad handle');
      await tester.pump();

      final saveBtn = find.widgetWithText(ElevatedButton, 'Save Profile & Continue');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(saveBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveBtn);
      await tester.pump();

      expect(fakeAuth.saveCalls, 0);
      expect(find.text('Enter a valid 10-digit mobile number'), findsOneWidget);
      expect(find.text('Instagram ID cannot contain spaces'), findsOneWidget);

      // Correct optional fields and choose Cricket Profile chips
      await tester.ensureVisible(textFields.at(1));
      await tester.enterText(textFields.at(1), '9876543210');
      await tester.ensureVisible(textFields.last);
      await tester.enterText(textFields.last, '@shubman_test');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Other'));
      await tester.tap(find.text('Other'));
      await tester.ensureVisible(find.text('All-rounder'));
      await tester.tap(find.text('All-rounder'));
      await tester.ensureVisible(find.text('Left-hand'));
      await tester.tap(find.text('Left-hand'));
      await tester.ensureVisible(find.text('Fast'));
      await tester.tap(find.text('Fast'));
      await tester.pump();

      // Save profile
      await tester.ensureVisible(saveBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(fakeAuth.saveCalls, 1);
      expect(fakeAuth.savedUser, isNotNull);
      expect(fakeAuth.savedUser!.name, 'Shubman Gill');
      expect(fakeAuth.savedUser!.phoneNumber, '9876543210');
      expect(fakeAuth.savedUser!.gender, 'Other');
      expect(fakeAuth.savedUser!.role, 'all-rounder');
      expect(fakeAuth.savedUser!.battingStyle, 'left-hand');
      expect(fakeAuth.savedUser!.bowlingStyle, 'fast');
      expect(fakeAuth.savedUser!.instagramUrl, '@shubman_test');
      expect(fakeAuth.savedUser!.location, 'Mohali');
      expect(fakeAuth.savedUser!.isProfileComplete, isTrue);
      expect(find.text('HOME_READY'), findsOneWidget);

      // Unmount widget cleanly so any places autocomplete debounce timer cancels
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('renders cleanly with zero overflow across Android narrow and Web desktop widths', (
      tester,
    ) async {
      final viewports = <({String label, Size size, double dpr, ThemeMode mode})>[
        (
          label: 'Android narrow 320x568 @2.0 Light',
          size: const Size(320, 568),
          dpr: 2.0,
          mode: ThemeMode.light,
        ),
        (
          label: 'Android standard 412x915 @1.0 Dark',
          size: const Size(412, 915),
          dpr: 1.0,
          mode: ThemeMode.dark,
        ),
        (
          label: 'Web desktop 1280x800 @1.0 Dark',
          size: const Size(1280, 800),
          dpr: 1.0,
          mode: ThemeMode.dark,
        ),
      ];

      for (final vp in viewports) {
        final fakeAuth = _FakeOnboardingAuthProvider(
          initialUser: _makeOnboardingUser(phoneNumber: ''),
        );
        await _pumpOnboarding(
          tester,
          authProvider: fakeAuth,
          viewport: vp.size,
          devicePixelRatio: vp.dpr,
          themeMode: vp.mode,
        );
        expect(tester.takeException(), isNull, reason: 'Failed on ${vp.label}');
        expect(
          find.text('Save Profile & Continue'),
          findsOneWidget,
          reason: 'Missing submit button on ${vp.label}',
        );
      }
    });
  });
}
