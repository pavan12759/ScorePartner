import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MissingPluginException, PlatformException;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../models/user_model.dart';
import 'api_service.dart';

/// Firebase Authentication Service
/// Supports: Phone OTP, Email + Password, Google Sign-In
class AuthService {
  // Singleton
  static AuthService? _instance;
  static AuthService get instance => _instance ??= AuthService._();
  AuthService._();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    serverClientId: '685168729318-1alvpokvlbduor0s3q16btu6qnfc59fc.apps.googleusercontent.com',
  );
  final StreamController<UserModel?> _authStateController =
      StreamController<UserModel?>.broadcast();

  Stream<UserModel?> get authStateChanges => _authStateController.stream;

  UserModel? _currentUser;
  UserModel? get currentUser => _currentUser;
  int _authStateVersion = 0;
  bool _suppressAuthListener = false;
  final Map<String, Future<UserModel>> _inFlightProfileLoads = {};

  // Store verification ID for phone auth
  String? _verificationId;
  String? _firebaseVerificationId;
  int? _firebaseResendToken;
  bool _usedFirebaseFallback = false;

  void _emitCurrentUser(UserModel? user) {
    _authStateVersion++;
    _currentUser = user;
    _authStateController.add(user);
  }

  /// Initialize the service and listen to auth state changes
  void initialize() {
    debugPrint('🔐 Firebase Auth Service initialized');
    
    _auth.authStateChanges().listen((User? firebaseUser) async {
      if (_suppressAuthListener) return;
      final version = ++_authStateVersion;
      if (firebaseUser != null) {
        // Load user profile from Firestore
        final loaded = await _loadUserProfile(firebaseUser);
        if (version != _authStateVersion) return;
        _currentUser = loaded;
        _authStateController.add(loaded);
      } else {
        if (version != _authStateVersion) return;
        _currentUser = null;
        _authStateController.add(null);
      }
    });
  }

  /// Load user profile from Firestore, create if doesn't exist
  /// Falls back to [fallbackUser] or local profile if Firestore is unavailable
  Future<UserModel> _loadUserProfile(
    User firebaseUser, {
    UserModel? fallbackUser,
  }) async {
    if (fallbackUser == null) {
      final inFlight = _inFlightProfileLoads[firebaseUser.uid];
      if (inFlight != null) return inFlight;
    }

    final future = _loadUserProfileInternal(
      firebaseUser,
      fallbackUser: fallbackUser,
    );
    _inFlightProfileLoads[firebaseUser.uid] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightProfileLoads[firebaseUser.uid], future)) {
        _inFlightProfileLoads.remove(firebaseUser.uid);
      }
    }
  }

  Future<UserModel> _loadUserProfileInternal(
    User firebaseUser, {
    UserModel? fallbackUser,
  }) async {
    try {
      final docRef = _firestore.collection('users').doc(firebaseUser.uid);
      final doc = await docRef.get();
      
      if (doc.exists) {
        final loaded = UserModel.fromMap({...doc.data()!, 'uid': firebaseUser.uid});
        // Prefer fresh backend state if Firestore returned stale offline cache.
        if (fallbackUser != null &&
            fallbackUser.isProfileComplete &&
            !loaded.isProfileComplete) {
          return fallbackUser;
        }
        return loaded;
      } else {
        // Create new user profile
        final newUser = fallbackUser ?? _createLocalUserProfile(firebaseUser);
        
        try {
          await docRef.set(newUser.toMap());
          debugPrint('✅ User profile saved to Firestore');
        } catch (e) {
          debugPrint('⚠️ Could not save profile to Firestore (offline): $e');
          // Continue with local profile even if save fails
        }
        return newUser;
      }
    } catch (e) {
      debugPrint('⚠️ Firestore unavailable, using fallback profile: $e');
      // Fallback: Use backend user or create a local user profile from Firebase Auth data
      return fallbackUser ?? _createLocalUserProfile(firebaseUser);
    }
  }

  /// Create a local user profile from Firebase Auth user data
  UserModel _createLocalUserProfile(User firebaseUser) {
    // Generate SPP ID: SPP + 8 numeric digits derived from UID
    final numericUid =
        firebaseUser.uid.codeUnits.join('').padRight(8, '0').substring(0, 8);
    final sppId = 'SPP$numericUid';
    
    return UserModel(
      uid: firebaseUser.uid,
      spPId: sppId,
      email: firebaseUser.email ?? '',
      phoneNumber: firebaseUser.phoneNumber ?? '',
      name: firebaseUser.displayName ?? '',
      role: 'player',
      battingStyle: 'right-hand',
      bowlingStyle: 'medium',
      age: 0,
      location: '',
      profileImageUrl: firebaseUser.photoURL ?? '',
      instagramUrl: '',
      isVerified: firebaseUser.emailVerified,
      isProfileComplete: false,
      createdAt: DateTime.now(),
      lastActiveAt: DateTime.now(),
      tennisBallStats: PlayerStats(matches: 0, runs: 0, wickets: 0, strikeRate: 0, economy: 0, bestScore: 0, bestBowling: '0/0', manOfMatches: 0, tournamentWins: 0),
      leatherBallStats: PlayerStats(matches: 0, runs: 0, wickets: 0, strikeRate: 0, economy: 0, bestScore: 0, bestBowling: '0/0', manOfMatches: 0, tournamentWins: 0),
    );
  }

  // ==================== PHONE AUTHENTICATION (MSG91 + FIREBASE FALLBACK) ====================

  String _extractErrorMessage(Object error) {
    if (error is ApiException) {
      return error.message;
    }
    var message = error.toString().trim();
    while (message.startsWith('ApiException: ') ||
        message.startsWith('Exception: ')) {
      if (message.startsWith('ApiException: ')) {
        message = message.substring('ApiException: '.length).trim();
      } else {
        message = message.substring('Exception: '.length).trim();
      }
    }
    if (RegExp(r'^Api(?=[A-Z])').hasMatch(message)) {
      message = message.substring(3).trim();
    }
    return message.replaceFirst(RegExp(r'\s*\(status:\s*\d+\)$'), '').trim();
  }

  /// Start phone number verification via backend MSG91, falling back to Firebase
  /// Phone Auth on mobile when the backend server is not running or unreachable.
  Future<void> signInWithPhone(String phoneNumber) async {
    debugPrint('📱 Sending MSG91 OTP to $phoneNumber via backend');
    if (_verificationId != phoneNumber) {
      _firebaseResendToken = null;
    }
    _verificationId = phoneNumber;
    _usedFirebaseFallback = false;
    _firebaseVerificationId = null;

    try {
      final response = await ApiService.instance.post('/auth/otp/send', {
        'phoneNumber': phoneNumber,
      });

      debugPrint('📨 MSG91 OTP response: ${response['message']}');
    } on ApiException catch (e) {
      // Only fall back when the server is unreachable (statusCode == null), not on 4xx/5xx API errors.
      if (!kIsWeb && e.statusCode == null) {
        debugPrint('⚠️ Backend unreachable (${e.message}); falling back to Firebase Phone Auth');
        try {
          await _signInWithFirebasePhone(phoneNumber);
          return;
        } catch (fbErr) {
          throw Exception(
            'Server is not running/reachable, and Firebase OTP failed: ${_extractErrorMessage(fbErr)}',
          );
        }
      }
      debugPrint('❌ Phone OTP send failed: $e');
      throw Exception(e.message);
    } catch (e) {
      debugPrint('❌ Phone OTP send failed: $e');
      throw Exception(_extractErrorMessage(e));
    }
  }

  Future<void> _signInWithFirebasePhone(String phoneNumber) async {
    final completer = Completer<void>();

    await _auth.verifyPhoneNumber(
      phoneNumber: phoneNumber,
      timeout: const Duration(seconds: 60),
      forceResendingToken: _firebaseResendToken,
      verificationCompleted: (PhoneAuthCredential credential) async {
        try {
          final userCredential = await _auth.signInWithCredential(credential);
          if (userCredential.user != null) {
            final loaded = await _loadUserProfile(userCredential.user!);
            _emitCurrentUser(loaded);
          }
          _usedFirebaseFallback = false;
          _firebaseVerificationId = null;
          _verificationId = null;
          if (!completer.isCompleted) completer.complete();
        } catch (e) {
          if (!completer.isCompleted) completer.completeError(e);
        }
      },
      verificationFailed: (FirebaseAuthException e) {
        if (!completer.isCompleted) {
          completer.completeError(Exception(e.message ?? e.code));
        }
      },
      codeSent: (String verificationId, int? resendToken) {
        _firebaseVerificationId = verificationId;
        _firebaseResendToken = resendToken;
        _usedFirebaseFallback = true;
        _verificationId = phoneNumber;
        if (!completer.isCompleted) completer.complete();
      },
      codeAutoRetrievalTimeout: (String verificationId) {
        _firebaseVerificationId = verificationId;
      },
    );

    return completer.future.timeout(
      const Duration(seconds: 30),
      onTimeout: () => throw Exception('OTP request timed out. Please try again.'),
    );
  }

  /// Resend phone OTP via MSG91 (or Firebase fallback if active)
  Future<void> resendOtp(String phoneNumber, {String retryType = 'text'}) async {
    if (_usedFirebaseFallback && !kIsWeb) {
      await _signInWithFirebasePhone(phoneNumber);
      return;
    }

    debugPrint('🔄 Resending MSG91 OTP to $phoneNumber via backend');

    try {
      final response = await ApiService.instance.post('/auth/otp/resend', {
        'phoneNumber': phoneNumber,
        'retryType': retryType,
      });

      debugPrint('📨 MSG91 OTP resent successfully: ${response['message']}');
    } on ApiException catch (e) {
      debugPrint('❌ Phone OTP resend failed: $e');
      throw Exception(e.message);
    } catch (e) {
      debugPrint('❌ Phone OTP resend failed: $e');
      throw Exception(_extractErrorMessage(e));
    }
  }

  /// Verify phone OTP via MSG91 or Firebase Phone Auth fallback
  Future<UserModel> verifyOtp(String phoneNumber, String otp) async {
    if (_usedFirebaseFallback) {
      if (_firebaseVerificationId == null || _firebaseVerificationId!.isEmpty) {
        throw Exception('No verification in progress. Please request OTP first.');
      }
      try {
        final credential = PhoneAuthProvider.credential(
          verificationId: _firebaseVerificationId!,
          smsCode: otp.trim(),
        );
        final userCredential = await _auth.signInWithCredential(credential);
        if (userCredential.user == null) {
          throw Exception('Sign in failed');
        }
        final loaded = await _loadUserProfile(userCredential.user!);
        _emitCurrentUser(loaded);
        _usedFirebaseFallback = false;
        _firebaseVerificationId = null;
        _firebaseResendToken = null;
        _verificationId = null;
        debugPrint('✅ Phone OTP verified via Firebase fallback');
        return _currentUser!;
      } on FirebaseAuthException catch (e) {
        if (e.code == 'invalid-verification-code' || e.code == 'invalid-credential') {
          throw Exception('Invalid OTP');
        }
        if (e.code == 'session-expired') {
          throw Exception('OTP expired. Please request a new code.');
        }
        throw Exception(e.message ?? 'Failed to verify OTP');
      }
    }

    final targetPhone = (_verificationId != null && _verificationId!.isNotEmpty)
        ? _verificationId!
        : phoneNumber;
    if (targetPhone.isEmpty) {
      throw Exception('No verification in progress. Please request OTP first.');
    }
    
    debugPrint('🔐 Verifying MSG91 OTP with backend for $targetPhone...');

    try {
      final response = await ApiService.instance.post('/auth/otp/verify', {
        'phoneNumber': targetPhone,
        'otp': otp.trim(),
      });

      return await _handleAuthSuccess(response);
    } on ApiException catch (e) {
      debugPrint('❌ Failed to verify OTP: $e');
      throw Exception(e.message);
    } catch (e) {
      debugPrint('❌ Failed to verify OTP: $e');
      throw Exception(_extractErrorMessage(e));
    }
  }

  /// Helper to finalize authentication with tokens and user profile
  Future<UserModel> _handleAuthSuccess(Map<String, dynamic> response) async {
    // Save backend JWT token for API requests
    final token = response['token'] as String?;
    if (token != null) {
      await ApiService.instance.setAuthToken(token);
    }

    final backendUser = response['user'] is Map
        ? UserModel.fromMap(Map<String, dynamic>.from(response['user'] as Map))
        : null;

    // Sign in to Firebase Auth with custom token
    final customToken = response['customToken'] as String?;
    if (customToken != null) {
      try {
        debugPrint('🔑 Signing in with Firebase custom token...');
        final userCredential = await _auth.signInWithCustomToken(customToken);
        if (userCredential.user != null) {
          final loaded = await _loadUserProfile(
            userCredential.user!,
            fallbackUser: backendUser,
          );
          _emitCurrentUser(loaded);
          _verificationId = null;
          debugPrint('✅ Phone OTP verified and signed in to Firebase');
          return _currentUser!;
        }
      } catch (firebaseErr) {
        debugPrint('⚠️ Firebase custom token sign-in warning: $firebaseErr');
      }
    }

    // Fallback: Use profile data from backend response
    if (backendUser != null) {
      _emitCurrentUser(backendUser);
      _verificationId = null;
      debugPrint('✅ Phone OTP verified using backend user profile');
      return _currentUser!;
    }

    throw Exception('Verification succeeded but failed to load user profile');
  }

  // ==================== EMAIL AUTHENTICATION ====================

  /// Send email sign-in link (passwordless)
  Future<void> signInWithEmail(String email) async {
    debugPrint('📧 Sending sign-in link to $email');
    
    // For web, we'll use email/password with a generated OTP-style password
    // In production, use sendSignInLinkToEmail for true passwordless auth
    
    // Store email for verification step
    // Since email link requires deep linking setup, we'll use a simpler approach:
    // Create account with email and send password reset, or use email+OTP simulation
    
    try {
      // Note: fetchSignInMethodsForEmail is removed in newer Firebase Auth.
      // We proceed directly - the sign-in/sign-up step will handle new vs existing users.
      debugPrint('📧 Checking email: $email');
      
      // For now, we'll use a simple approach - email OTP will be verified in the next step
      debugPrint('📧 Email verification initiated for $email');
      
    } catch (e) {
      debugPrint('❌ Email auth error: $e');
      throw Exception('Failed to initiate email sign-in: $e');
    }
  }

  /// Verify email with OTP (simplified - creates/signs in user)
  Future<UserModel> verifyEmailOtp(String email, String otp) async {
    debugPrint('🔐 Verifying email OTP for $email');
    
    try {
      // Use OTP as password for simplified auth flow
      // In production, implement proper email link verification
      UserCredential userCredential;
      
      try {
        // Try to sign in existing user
        userCredential = await _auth.signInWithEmailAndPassword(
          email: email,
          password: otp,
        );
      } on FirebaseAuthException catch (e) {
        if (e.code == 'user-not-found' || e.code == 'wrong-password') {
          // Create new user
          userCredential = await _auth.createUserWithEmailAndPassword(
            email: email,
            password: otp,
          );
        } else {
          rethrow;
        }
      }
      
      if (userCredential.user == null) {
        throw Exception('Sign in failed');
      }
      
      final loaded = await _loadUserProfile(userCredential.user!);
      _emitCurrentUser(loaded);
      
      debugPrint('✅ Email verified successfully');
      return _currentUser!;
      
    } catch (e) {
      debugPrint('❌ Email verification error: $e');
      throw Exception('Email verification failed: $e');
    }
  }

  // ==================== EMAIL + PASSWORD ====================

  static final RegExp _emailFormatRegex = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$',
  );

  /// Strict email format check (rejects empty values, spaces, double dots, invalid domains).
  static bool isValidEmail(String email) {
    final trimmed = email.trim();
    if (trimmed.isEmpty || trimmed.contains('..')) return false;
    final atIndex = trimmed.indexOf('@');
    if (atIndex <= 0) return false;
    final local = trimmed.substring(0, atIndex);
    final domain = trimmed.substring(atIndex + 1);
    if (local.startsWith('.') ||
        local.endsWith('.') ||
        domain.startsWith('.') ||
        domain.endsWith('.') ||
        domain.startsWith('-') ||
        domain.endsWith('-')) {
      return false;
    }
    return _emailFormatRegex.hasMatch(trimmed);
  }

  /// Validates email input for sending a password reset link.
  static String? validatePasswordResetEmail(String email) {
    final trimmedEmail = email.trim();
    if (trimmedEmail.isEmpty) {
      return 'Please enter your email address';
    }
    if (!isValidEmail(trimmedEmail)) {
      return 'Please enter a valid email address';
    }
    return null;
  }

  /// Validates email, password, and confirm-password inputs for login and signup.
  static String? validateEmailAuthInputs({
    required String email,
    required String password,
    String? confirmPassword,
    required bool isSignUp,
  }) {
    final emailError = validatePasswordResetEmail(email);
    if (emailError != null) {
      return emailError;
    }

    final trimmedPassword = password.trim();
    if (trimmedPassword.isEmpty) {
      return 'Please enter your password';
    }
    if (isSignUp && trimmedPassword.length < 8) {
      return 'Password must be at least 8 characters';
    }

    if (isSignUp) {
      final trimmedConfirm = (confirmPassword ?? '').trim();
      if (trimmedConfirm.isEmpty) {
        return 'Please confirm your password';
      }
      if (trimmedPassword != trimmedConfirm) {
        return 'Passwords do not match';
      }
    }
    return null;
  }

  /// Maps FirebaseAuthException codes for email/password flows to clear messages.
  @visibleForTesting
  static String mapEmailAuthError(
    FirebaseAuthException e, {
    bool forPasswordReset = false,
  }) {
    switch (e.code) {
      case 'user-not-found':
        return forPasswordReset
            ? 'No account found with this email address.'
            : 'No account found with this email. Please sign up.';
      case 'wrong-password':
      case 'invalid-credential':
      case 'INVALID_LOGIN_CREDENTIALS':
      case 'invalid_login_credentials':
        return 'Invalid email or password. Please try again.';
      case 'email-already-in-use':
        return 'An account already exists with this email. Please sign in.';
      case 'weak-password':
        return 'Password is too weak. Use at least 8 characters.';
      case 'missing-email':
        return 'Please enter your email address';
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'Network error. Please check your internet connection and try again.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'operation-not-allowed':
        return forPasswordReset
            ? 'Password reset via email is not enabled in Firebase Authentication.'
            : 'Email sign-in is not enabled in Firebase Authentication.';
      default:
        if (e.message != null &&
            e.message!.toLowerCase().contains('supplied auth credentials')) {
          return 'Invalid email or password. Please try again.';
        }
        return e.message ??
            (forPasswordReset
                ? 'Could not send reset link. Please try again.'
                : 'Authentication failed');
    }
  }

  /// Core password-reset email workflow (injectable for tests).
  @visibleForTesting
  static Future<void> executePasswordResetFlow({
    required String email,
    required Future<void> Function(String email) sendResetEmail,
  }) async {
    final trimmedEmail = email.trim();
    final validationError = validatePasswordResetEmail(trimmedEmail);
    if (validationError != null) {
      throw Exception(validationError);
    }
    await sendResetEmail(trimmedEmail);
  }

  /// Core email/password signup & login workflow (injectable for tests).
  @visibleForTesting
  static Future<UserModel> executeEmailPasswordFlow({
    required String email,
    required String password,
    required bool isSignUp,
    required Future<String> Function(String email, String password)
        createAccount,
    required Future<String> Function(String email, String password)
        signInAccount,
    required Future<UserModel> Function(String uid) loadProfile,
  }) async {
    final trimmedEmail = email.trim();
    final trimmedPassword = password.trim();
    final validationError = validateEmailAuthInputs(
      email: trimmedEmail,
      password: trimmedPassword,
      confirmPassword: isSignUp ? trimmedPassword : null,
      isSignUp: isSignUp,
    );
    if (validationError != null) {
      throw Exception(validationError);
    }

    final uid = isSignUp
        ? await createAccount(trimmedEmail, trimmedPassword)
        : await signInAccount(trimmedEmail, trimmedPassword);
    return await loadProfile(uid);
  }

  /// Sign in or Sign up with Email and Password
  Future<UserModel> signInWithEmailPassword(String email, String password, {bool isSignUp = false}) async {
    debugPrint('📧 ${isSignUp ? "Signing up" : "Signing in"} with email: $email');
    _suppressAuthListener = true;
    try {
      final loaded = await executeEmailPasswordFlow(
        email: email,
        password: password,
        isSignUp: isSignUp,
        createAccount: (e, p) async {
          final cred = await _auth.createUserWithEmailAndPassword(
            email: e,
            password: p,
          );
          final u = cred.user;
          if (u == null) throw Exception('Authentication failed');
          debugPrint('✅ Email account created directly without verification email');
          return u.uid;
        },
        signInAccount: (e, p) async {
          final cred = await _auth.signInWithEmailAndPassword(
            email: e,
            password: p,
          );
          final u = cred.user;
          if (u == null) throw Exception('Authentication failed');
          return u.uid;
        },
        loadProfile: (_) async {
          final u = _auth.currentUser;
          if (u == null) throw Exception('Authentication failed');
          final profile = await _loadUserProfile(u);
          _emitCurrentUser(profile);
          return profile;
        },
      );
      debugPrint('✅ Email authentication complete');
      return loaded;
    } on FirebaseAuthException catch (e) {
      debugPrint('❌ Auth error: ${e.code} - ${e.message}');
      throw Exception(mapEmailAuthError(e));
    } catch (e) {
      debugPrint('❌ Unexpected error: $e');
      final msg = _extractErrorMessage(e);
      throw Exception(msg.isEmpty ? 'Authentication failed' : msg);
    } finally {
      _suppressAuthListener = false;
    }
  }

  /// Sends a password reset link to [email] via Firebase Authentication.
  Future<void> sendPasswordResetEmail(String email) async {
    debugPrint('📧 Sending password reset link to: ${email.trim()}');
    try {
      await executePasswordResetFlow(
        email: email,
        sendResetEmail: (trimmedEmail) =>
            _auth.sendPasswordResetEmail(email: trimmedEmail),
      );
      debugPrint('✅ Password reset link sent');
    } on FirebaseAuthException catch (e) {
      debugPrint('❌ Password reset error: ${e.code} - ${e.message}');
      throw Exception(mapEmailAuthError(e, forPasswordReset: true));
    } catch (e) {
      debugPrint('❌ Unexpected password reset error: $e');
      final msg = _extractErrorMessage(e);
      throw Exception(
        msg.isEmpty ? 'Could not send reset link. Please try again.' : msg,
      );
    }
  }

  // ==================== GOOGLE SIGN-IN ====================

  /// Map Google Sign-In and FirebaseAuth errors to clear user-facing messages.
  @visibleForTesting
  static String mapGoogleSignInError(Object error) {
    if (error is MissingPluginException) {
      return 'Google Sign-In is only supported on Android, iOS, and Web.';
    }

    if (error is PlatformException) {
      final code = error.code.toLowerCase();
      final msg = '${error.message ?? ''} ${error.details ?? ''}'.toLowerCase();

      if (code == 'sign_in_canceled' || msg.contains('12501')) {
        return 'Google Sign-In was cancelled.';
      }
      if (msg.contains('apiexception: 10') || code == 'developer_error') {
        return 'Google Sign-In configuration mismatch (SHA-1/OAuth error 10). Verify your app SHA-1 and Google provider in Firebase Console.';
      }
      if (msg.contains('12500')) {
        return 'Google Sign-In failed (error 12500). Set a support email in Firebase Console and update Google Play Services.';
      }
      if (code == 'network_error' || msg.contains('apiexception: 7')) {
        return 'Network error during Google Sign-In. Check your internet connection and try again.';
      }
      if (msg.contains('12502')) {
        return 'Google Sign-In is already in progress.';
      }
      if (error.message != null && error.message!.trim().isNotEmpty) {
        return error.message!.trim();
      }
    }

    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'account-exists-with-different-credential':
          return 'An account already exists with this email using a different sign-in method.';
        case 'operation-not-allowed':
          return 'Google Sign-In is not enabled in Firebase Authentication.';
        case 'popup-blocked':
          return 'Sign-in popup was blocked by your browser. Please allow popups and try again.';
        case 'popup-closed-by-user':
        case 'cancelled-popup-request':
          return 'Google Sign-In was cancelled.';
        case 'unauthorized-domain':
          return 'This domain is not authorized for Google Sign-In in Firebase Console.';
        case 'network-request-failed':
          return 'Network error. Please check your internet connection and try again.';
        case 'user-disabled':
          return 'This account has been disabled.';
        default:
          if (error.message != null && error.message!.trim().isNotEmpty) {
            return error.message!.trim();
          }
      }
    }

    final raw = error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '').trim();
    return raw.isEmpty ? 'Google Sign-In failed. Please try again.' : raw;
  }

  /// Sign in with Google
  Future<UserModel> signInWithGoogle() async {
    debugPrint('🔵 Starting Google Sign-In...');

    try {
      UserCredential userCredential;

      if (kIsWeb) {
        // On web, use Firebase Auth's signInWithPopup directly
        // (google_sign_in plugin's authenticate() is not supported on web)
        final googleProvider = GoogleAuthProvider();
        userCredential = await _auth.signInWithPopup(googleProvider);
      } else {
        // On mobile, use the google_sign_in plugin
        final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();

        if (googleUser == null) {
          throw Exception('Google Sign-In was cancelled.');
        }

        final GoogleSignInAuthentication googleAuth =
            await googleUser.authentication;

        if (googleAuth.idToken == null && googleAuth.accessToken == null) {
          await _googleSignIn.signOut();
          throw Exception(
            'Google Sign-In did not return an auth token. Verify SHA-1 & Google sign-in setup in Firebase Console.',
          );
        }

        final credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );

        userCredential = await _auth.signInWithCredential(credential);
      }

      if (userCredential.user == null) {
        throw Exception('Google Sign-In failed. Please try again.');
      }

      final loaded = await _loadUserProfile(userCredential.user!);
      _emitCurrentUser(loaded);

      debugPrint('✅ Google Sign-In successful');
      return loaded;
    } catch (e) {
      debugPrint('❌ Google Sign-In error: $e');
      throw Exception(mapGoogleSignInError(e));
    }
  }

  // ==================== USER PROFILE ====================

  /// Persist editable profile fields to Firestore (with create and API fallback)
  @visibleForTesting
  static Future<UserModel> persistProfileUpdate(
    UserModel user, {
    required bool hasMatchingFirebaseUser,
    required Future<void> Function(Map<String, dynamic> profileUpdates) updateFirestore,
    required Future<void> Function(Map<String, dynamic> fullUserMap) createFirestore,
    required Future<Map<String, dynamic>> Function(Map<String, dynamic> payload) updateViaApi,
  }) async {
    final updatedUser = user.copyWith(
      isProfileComplete: true,
      lastActiveAt: DateTime.now(),
    );

    final profileUpdates = updatedUser.toProfileUpdateMap();
    var saved = false;

    if (hasMatchingFirebaseUser) {
      try {
        await updateFirestore(profileUpdates);
        saved = true;
      } on FirebaseException catch (e) {
        if (e.code == 'not-found') {
          await createFirestore(updatedUser.toMap());
          saved = true;
        } else if (e.code != 'permission-denied') {
          rethrow;
        }
      }
    }

    if (!saved) {
      await updateViaApi(updatedUser.toProfileUpdateMap(jsonCompatible: true));
    }

    return updatedUser;
  }

  /// Update user profile in Firestore (falling back to backend API if needed)
  Future<void> updateUserProfile(UserModel user) async {
    debugPrint('💾 Updating profile for ${user.uid}');

    try {
      final docRef = _firestore.collection('users').doc(user.uid);
      final firebaseUser = _auth.currentUser;
      final updatedUser = await persistProfileUpdate(
        user,
        hasMatchingFirebaseUser:
            firebaseUser != null && firebaseUser.uid == user.uid,
        updateFirestore: (updates) => docRef.update(updates),
        createFirestore: (fullMap) => docRef.set(fullMap),
        updateViaApi: (payload) => ApiService.instance.put('/auth/profile', payload),
      );
      _emitCurrentUser(updatedUser);
      debugPrint('✅ Profile saved: isProfileComplete=true');
    } catch (e) {
      debugPrint('❌ Failed to save profile: $e');
      rethrow;
    }
  }

  /// Get user by ID from Firestore
  Future<UserModel?> getUserById(String userId) async {
    final doc = await _firestore.collection('users').doc(userId).get();
    if (doc.exists) {
      return UserModel.fromMap({...doc.data()!, 'uid': userId});
    }
    return null;
  }

  // ==================== SIGN OUT ====================

  /// Sign out from all providers
  Future<void> signOut() async {
    debugPrint('👋 Signing out...');
    
    try {
      await _googleSignIn.disconnect();
    } catch (e) {
      debugPrint('Google sign-out error: $e');
    }

    try {
      await ApiService.instance.setAuthToken(null);
    } catch (e) {
      debugPrint('API token clear error: $e');
    }
    
    await _auth.signOut();
    _verificationId = null;
    _firebaseVerificationId = null;
    _firebaseResendToken = null;
    _usedFirebaseFallback = false;
    _emitCurrentUser(null);
    
    debugPrint('✅ Signed out successfully');
  }

  void dispose() {
    _authStateController.close();
  }
}
