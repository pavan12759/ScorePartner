import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/data/services/auth_service.dart';
import 'package:scorepatner/presentation/providers/auth_provider.dart';
import 'package:scorepatner/presentation/screens/auth/email_auth_screen.dart';
import 'package:scorepatner/presentation/widgets/auth/otp_cricket_icons.dart';

UserModel _makeEmailUser({
  bool isVerified = true,
  bool isProfileComplete = true,
}) {
  return UserModel(
    uid: 'email-uid-1',
    spPId: 'SPP87654321',
    email: 'player@scorepartner.in',
    phoneNumber: '',
    name: isProfileComplete ? 'Virat Player' : '',
    role: 'batsman',
    battingStyle: 'right-hand',
    bowlingStyle: 'medium',
    age: 24,
    location: 'Mumbai',
    profileImageUrl: '',
    instagramUrl: '',
    isVerified: isVerified,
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

class _FakeEmailAuthProvider extends AuthProvider {
  _FakeEmailAuthProvider() : super.forTesting();

  UserModel? fakeUser;
  bool fakeLoading = false;
  String? fakeError;

  int signUpCalls = 0;
  int signInCalls = 0;
  String? lastEmail;
  String? lastPassword;

  @override
  UserModel? get user => fakeUser;

  @override
  bool get isAuthenticated => fakeUser != null;

  @override
  bool get isLoading => fakeLoading;

  @override
  String? get errorMessage => fakeError;

  @override
  bool get isFirstTimeUser => fakeUser != null && !fakeUser!.isProfileComplete;

  @override
  void clearError() {
    fakeError = null;
    notifyListeners();
  }

  @override
  Future<void> signInWithEmailPassword(
    String email,
    String password, {
    bool isSignUp = false,
  }) async {
    lastEmail = email;
    lastPassword = password;
    if (isSignUp) {
      signUpCalls++;
      fakeError = null;
      fakeUser = _makeEmailUser(isVerified: false, isProfileComplete: false);
    } else {
      signInCalls++;
      fakeError = null;
      fakeUser = _makeEmailUser(isVerified: false, isProfileComplete: true);
    }
    notifyListeners();
  }
}

void main() {
  group('Email Signup Validation & Format Rules', () {
    test('rejects empty and malformed emails while accepting valid emails', () {
      for (final invalid in [
        '',
        '   ',
        'notanemail',
        'missing@',
        '@nodomain.com',
        'bad@domain',
        'bad@.com',
        'two..dots@gmail.com',
        '.leadingdot@gmail.com',
        'trailingdot.@gmail.com',
        'space inside@gmail.com',
      ]) {
        expect(
          AuthService.isValidEmail(invalid),
          isFalse,
          reason: 'Expected "$invalid" to be rejected',
        );
      }

      for (final valid in [
        'player@scorepartner.in',
        'first.last+tag@sub.domain.co',
        'user_123@example.org',
      ]) {
        expect(
          AuthService.isValidEmail(valid),
          isTrue,
          reason: 'Expected "$valid" to be accepted',
        );
      }
    });

    test('enforces 8-character password and confirm match on signup only', () {
      // Signup < 8 characters rejected
      expect(
        AuthService.validateEmailAuthInputs(
          email: 'user@example.com',
          password: '1234567',
          confirmPassword: '1234567',
          isSignUp: true,
        ),
        'Password must be at least 8 characters',
      );

      // Empty confirm password rejected
      expect(
        AuthService.validateEmailAuthInputs(
          email: 'user@example.com',
          password: 'password1',
          confirmPassword: '',
          isSignUp: true,
        ),
        'Please confirm your password',
      );

      // Mismatched confirm password rejected
      expect(
        AuthService.validateEmailAuthInputs(
          email: 'user@example.com',
          password: 'password1',
          confirmPassword: 'password2',
          isSignUp: true,
        ),
        'Passwords do not match',
      );

      // Signup >= 8 characters + matching confirm accepted
      expect(
        AuthService.validateEmailAuthInputs(
          email: 'user@example.com',
          password: 'password1',
          confirmPassword: 'password1',
          isSignUp: true,
        ),
        isNull,
      );

      // Existing legacy login account (< 8 chars) still allowed on login
      expect(
        AuthService.validateEmailAuthInputs(
          email: 'legacy@example.com',
          password: '123456',
          isSignUp: false,
        ),
        isNull,
      );
    });
  });

  group('Direct Email Signup, Login & Error Mapping', () {
    test('new email signup creates account and loads profile directly without verification blocking', () async {
      var createCalls = 0;
      var signInCalls = 0;
      var loadCalls = 0;

      final signedUpUser = await AuthService.executeEmailPasswordFlow(
        email: '  newuser@example.com ',
        password: 'strongPass8',
        isSignUp: true,
        createAccount: (email, password) async {
          createCalls++;
          expect(email, 'newuser@example.com');
          expect(password, 'strongPass8');
          return 'u1';
        },
        signInAccount: (_, _) async {
          signInCalls++;
          return 'u1';
        },
        loadProfile: (uid) async {
          loadCalls++;
          expect(uid, 'u1');
          return _makeEmailUser(isVerified: false, isProfileComplete: false);
        },
      );

      expect(createCalls, 1);
      expect(signInCalls, 0);
      expect(loadCalls, 1);
      expect(signedUpUser.email, 'player@scorepartner.in');
    });

    test('login signs in and loads profile directly even if emailVerified is false', () async {
      var createCalls = 0;
      var signInCalls = 0;
      var loadCalls = 0;

      final signedInUser = await AuthService.executeEmailPasswordFlow(
        email: 'user@example.com',
        password: 'strongPass8',
        isSignUp: false,
        createAccount: (_, _) async {
          createCalls++;
          return 'u1';
        },
        signInAccount: (email, password) async {
          signInCalls++;
          expect(email, 'user@example.com');
          expect(password, 'strongPass8');
          return 'u1';
        },
        loadProfile: (uid) async {
          loadCalls++;
          return _makeEmailUser(isVerified: false, isProfileComplete: true);
        },
      );

      expect(createCalls, 0);
      expect(signInCalls, 1);
      expect(loadCalls, 1);
      expect(signedInUser.isProfileComplete, isTrue);
    });

    test('maps FirebaseAuth duplicate email and weak-password errors accurately', () {
      expect(
        AuthService.mapEmailAuthError(
          FirebaseAuthException(code: 'email-already-in-use'),
        ),
        'An account already exists with this email. Please sign in.',
      );
      expect(
        AuthService.mapEmailAuthError(
          FirebaseAuthException(code: 'weak-password'),
        ),
        'Password is too weak. Use at least 8 characters.',
      );
      expect(
        AuthService.mapEmailAuthError(
          FirebaseAuthException(code: 'too-many-requests'),
        ),
        contains('Too many attempts'),
      );
    });
  });

  group('EmailAuthScreen UI Preservation & Signup Flows', () {
    Future<void> pumpEmailAuth(
      WidgetTester tester,
      _FakeEmailAuthProvider provider, {
      Size size = const Size(412, 915),
      double textScale = 0.85,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: provider,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktopWide = constraints.maxWidth > 600;
              final designSize = isDesktopWide
                  ? Size(constraints.maxWidth, constraints.maxHeight)
                  : const Size(390, 844);
              return ScreenUtilInit(
                designSize: designSize,
                minTextAdapt: true,
                splitScreenMode: true,
                builder: (_, _) => MaterialApp(
                  theme: AppTheme.lightTheme,
                  builder: (ctx, child) => MediaQuery(
                    data: MediaQuery.of(ctx).copyWith(
                      textScaler: TextScaler.linear(textScale),
                    ),
                    child: child ?? const SizedBox.shrink(),
                  ),
                  home: const EmailAuthScreen(),
                ),
              );
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1700));
    }

    testWidgets('renders existing EmailAuthScreen layout cleanly on Web desktop size',
        (tester) async {
      final fakeProvider = _FakeEmailAuthProvider();
      await pumpEmailAuth(
        tester,
        fakeProvider,
        size: const Size(1280, 800),
        textScale: 1.0,
      );
      expect(find.text('Welcome Back!'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Sign In'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('validates empty/invalid email, <8 password, empty/mismatched confirm, toggles visibility, and signs up directly without email verification',
        (tester) async {
      final fakeProvider = _FakeEmailAuthProvider();
      await pumpEmailAuth(tester, fakeProvider);

      // Switch to Sign Up via existing toggle button
      final toggleFinder = find.textContaining(
        "Don't have an account?",
        findRichText: true,
      );
      await tester.ensureVisible(toggleFinder);
      await tester.tap(toggleFinder);
      await tester.pump(const Duration(milliseconds: 450));

      expect(find.text('Create Account'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Sign Up'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);

      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(3));

      // 0) Empty email rejected
      await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Sign Up'));
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign Up'));
      await tester.pump();
      expect(fakeProvider.signUpCalls, 0);
      expect(find.byType(AuthErrorBanner), findsOneWidget);
      expect(find.text('Please enter your email address'), findsOneWidget);

      // 1) Invalid email rejected locally without calling AuthProvider
      await tester.enterText(fields.at(0), 'invalid-email');
      await tester.enterText(fields.at(1), 'secret123');
      await tester.enterText(fields.at(2), 'secret123');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign Up'));
      await tester.pump();

      expect(fakeProvider.signUpCalls, 0);
      expect(find.text('Please enter a valid email address'), findsOneWidget);

      // 2) Short (< 8 chars) password rejected
      await tester.enterText(fields.at(0), 'valid@example.com');
      await tester.enterText(fields.at(1), '1234567');
      await tester.enterText(fields.at(2), '1234567');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign Up'));
      await tester.pump();

      expect(fakeProvider.signUpCalls, 0);
      expect(find.text('Password must be at least 8 characters'), findsOneWidget);

      // 3) Password visibility toggle still works
      expect(tester.widget<TextField>(fields.at(1)).obscureText, isTrue);
      await tester.tap(find.byIcon(Icons.visibility_off_rounded).first);
      await tester.pump();
      expect(tester.widget<TextField>(fields.at(1)).obscureText, isFalse);

      // 4) Empty confirm password rejected
      await tester.enterText(fields.at(1), 'password123');
      await tester.enterText(fields.at(2), '');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign Up'));
      await tester.pump();

      expect(fakeProvider.signUpCalls, 0);
      expect(find.text('Please confirm your password'), findsOneWidget);

      // 5) Password mismatch rejected
      await tester.enterText(fields.at(2), 'different123');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign Up'));
      await tester.pump();

      expect(fakeProvider.signUpCalls, 0);
      expect(find.text('Passwords do not match'), findsOneWidget);

      // 6) Valid signup signs in directly without sending verification email
      await tester.enterText(fields.at(2), 'password123');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign Up'));
      await tester.pump(const Duration(milliseconds: 50));

      expect(fakeProvider.signUpCalls, 1);
      expect(fakeProvider.lastEmail, 'valid@example.com');
      expect(fakeProvider.isAuthenticated, isTrue);
      expect(find.byType(AuthErrorBanner), findsNothing);
      expect(find.text('Resend'), findsNothing);

      // Advance into the morph badge window (900ms morph, 1150ms navigation delay)
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('SIGNED UP ✓'), findsOneWidget);

      // Finish delay and page transition directly into profile setup
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Complete Your Profile'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    });
  });
}
