import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/match_model.dart';
import 'live_commentary_engine.dart';

/// Preferred commentator voice gender for Indian English AI commentary.
enum CommentaryVoiceGender { male, female }

/// Text-to-Speech Service for Live AI Cricket Commentary.
/// Supports switching between natural Male & Female Indian English (`en-IN`)
/// voices, avoids Web/native stop-speak lag, and delegates commentary text to
/// [LiveCommentaryEngine].
class TtsCommentaryService {
  static const String _prefVoiceGenderKey = 'tts_voice_gender';

  static TtsCommentaryService? _instance;
  static TtsCommentaryService get instance =>
      _instance ??= TtsCommentaryService._();
  TtsCommentaryService._();

  final FlutterTts _tts = FlutterTts();
  bool _isInitialized = false;
  Future<void>? _initFuture;
  bool _isEnabled = false;
  bool _isSpeaking = false;
  bool _hasIndianVoice = false;
  int _voiceLookupAttempts = 0;
  int _speechGeneration = 0;
  String? _lastSpokenEventKey;
  CommentaryVoiceGender _voiceGender = CommentaryVoiceGender.male;

  bool get isEnabled => _isEnabled;
  CommentaryVoiceGender get voiceGender => _voiceGender;

  /// Pre-warm engine & voice selection so first playback has zero cold-start lag.
  Future<void> init() {
    if (_isInitialized) return Future.value();
    return _initFuture ??= _performInit();
  }

  Future<void> _performInit() async {
    try {
      await _loadVoiceGenderPref();

      _tts.setStartHandler(() => _isSpeaking = true);
      _tts.setCompletionHandler(() => _isSpeaking = false);
      _tts.setCancelHandler(() => _isSpeaking = false);
      _tts.setErrorHandler((_) => _isSpeaking = false);

      await _applyToneSettings();
      await _selectPreferredVoice();
      _isInitialized = true;
    } catch (e) {
      _initFuture = null;
      debugPrint('❌ TTS Init error: $e');
    }
  }

  Future<void> _loadVoiceGenderPref() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefVoiceGenderKey);
      if (saved == CommentaryVoiceGender.female.name) {
        _voiceGender = CommentaryVoiceGender.female;
      } else if (saved == CommentaryVoiceGender.male.name) {
        _voiceGender = CommentaryVoiceGender.male;
      }
    } catch (_) {
      // Optional persistence; ignore cleanly in isolated test environments.
    }
  }

  Future<void> _applyToneSettings() async {
    await _tts.setLanguage('en-IN');
    await _tts.setSpeechRate(kIsWeb ? 1.0 : 0.53);
    final pitch = _voiceGender == CommentaryVoiceGender.female
        ? (kIsWeb ? 1.06 : 1.04)
        : (kIsWeb ? 0.96 : 0.92);
    await _tts.setPitch(pitch);
    await _tts.setVolume(1.0);
  }

  /// Switch between Male and Female Indian English commentator voices.
  Future<void> setVoiceGender(CommentaryVoiceGender gender) async {
    _voiceGender = gender;
    _hasIndianVoice = false;
    _voiceLookupAttempts = 0;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefVoiceGenderKey, gender.name);
    } catch (_) {}

    if (!_isInitialized) {
      await init();
      return;
    }

    try {
      await _applyToneSettings();
      await _selectPreferredVoice();
    } catch (e) {
      debugPrint('❌ TTS gender update error: $e');
    }
  }

  Future<void> _selectPreferredVoice() async {
    try {
      final rawVoices = await _tts.getVoices;
      if (rawVoices is! List || rawVoices.isEmpty) {
        // Chrome Web often returns [] on cold start until user interaction; retry later.
        return;
      }
      _voiceLookupAttempts++;

      final best = pickBestVoice(rawVoices, gender: _voiceGender);
      if (best != null) {
        await _tts.setVoice(best);
        final loc = (best['locale'] ?? '').toLowerCase().replaceAll('_', '-');
        final name = (best['name'] ?? '').toLowerCase();
        if (loc.startsWith('en-in') || name.contains('india')) {
          _hasIndianVoice = true;
          await _tts.setLanguage(best['locale'] ?? 'en-IN');
        }
      }
    } catch (_) {
      // Platform default en-IN works cleanly if getVoices is unsupported.
    }
  }

  /// Scores available voices to pick natural Indian English Male or Female voices.
  @visibleForTesting
  static Map<String, String>? pickBestVoice(
    List<dynamic> rawVoices, {
    CommentaryVoiceGender gender = CommentaryVoiceGender.male,
  }) {
    Map<String, String>? bestVoice;
    int bestScore = 0;

    for (final v in rawVoices) {
      if (v is! Map) continue;
      final rawName = v['name']?.toString() ?? '';
      final rawLocale = v['locale']?.toString() ?? '';
      if (rawName.isEmpty || rawLocale.isEmpty) continue;

      final score = _scoreVoice(
        name: rawName,
        locale: rawLocale,
        gender: gender,
      );
      if (score > bestScore) {
        bestScore = score;
        bestVoice = {'name': rawName, 'locale': rawLocale};
      }
    }
    return bestVoice;
  }

  static int _scoreVoice({
    required String name,
    required String locale,
    required CommentaryVoiceGender gender,
  }) {
    final l = locale.toLowerCase().replaceAll('_', '-').trim();
    final n = name.toLowerCase();

    int score = 0;
    if (l == 'en-in' || l.startsWith('en-in-')) {
      score = 1000;
    } else if (l.startsWith('en') && (n.contains('india') || n.contains('indian'))) {
      score = 900;
    } else if (l.startsWith('en-gb')) {
      score = 300;
    } else if (l.startsWith('en-au')) {
      score = 220;
    } else if (l.startsWith('en')) {
      score = 100;
    } else {
      return -1;
    }

    // Prefer neural / online / network voices over local robotic voices.
    if (n.contains('natural') || n.contains('neural') || n.contains('online')) {
      score += 200;
    }
    if (n.contains('network')) score += 150;
    if (n.contains('enhanced') || n.contains('premium')) score += 120;
    if (n.contains('google')) score += 50;

    const maleTokens = [
      'prabhat', 'rishi', 'ravi', 'madhur', 'arjun', 'hemant', 'sagar',
      'kabir', 'ene', 'end', 'enf', 'male', 'man', 'guy', 'daniel', 'george',
    ];
    const primaryFemaleTokens = [
      'neerja', 'veena', 'kavya', 'ananya', 'swara', 'aditi', 'raveena',
      'priya', 'enc', 'female', 'woman', 'girl',
    ];
    const legacyFemaleTokens = ['heera', 'ena', 'enb', 'sangeeta', 'lekha'];

    final isMaleVoice = maleTokens.any(n.contains) && !n.contains('female');
    final isPrimaryFemale = primaryFemaleTokens.any(n.contains);
    final isLegacyFemale = legacyFemaleTokens.any(n.contains);

    if (gender == CommentaryVoiceGender.male) {
      if (isMaleVoice) {
        score += 140;
      } else if (isPrimaryFemale || isLegacyFemale) {
        score -= 40;
      }
    } else {
      if (isPrimaryFemale) {
        score += 140;
      } else if (isLegacyFemale) {
        score += 95;
      } else if (isMaleVoice) {
        score -= 40;
      }
    }

    if (n.contains('espeak') || n.contains('compact')) {
      score -= 100;
    }
    return score;
  }

  /// Toggle TTS commentary on/off
  Future<bool> toggle() async {
    if (!_isInitialized) await init();
    _isEnabled = !_isEnabled;
    if (!_isEnabled) {
      await stop();
      _lastSpokenEventKey = null;
    } else if (!_hasIndianVoice && _voiceLookupAttempts < 4) {
      await _selectPreferredVoice();
    }
    return _isEnabled;
  }

  /// Enable TTS commentary
  Future<void> enable() async {
    if (!_isInitialized) await init();
    _isEnabled = true;
    if (!_hasIndianVoice && _voiceLookupAttempts < 4) {
      await _selectPreferredVoice();
    }
  }

  /// Disable TTS commentary
  Future<void> disable() async {
    _isEnabled = false;
    _lastSpokenEventKey = null;
    await stop();
  }

  /// Stop current speech without clearing enabled state
  Future<void> stop() async {
    _speechGeneration++;
    final wasSpeaking = _isSpeaking;
    _isSpeaking = false;
    if (!wasSpeaking) return;
    try {
      await _tts.stop();
    } catch (e) {
      debugPrint('❌ TTS stop error: $e');
    }
  }

  /// Speak text immediately; interrupts prior utterance only when actually speaking
  /// and supersedes queued bursts so commentary stays locked to live action.
  Future<void> speak(String text) async {
    final cleanText = sanitizeForSpeech(text);
    if (!_isEnabled || cleanText.isEmpty) return;

    try {
      if (!_isInitialized) {
        await init();
      }
      if (!_hasIndianVoice && _voiceLookupAttempts < 4) {
        await _selectPreferredVoice();
      }
      if (!_isEnabled) return;

      final gen = ++_speechGeneration;
      if (_isSpeaking) {
        await _tts.stop();
        _isSpeaking = false;
        // Web SpeechSynthesis cancels async; short yield avoids dropped utterance.
        if (kIsWeb) {
          await Future<void>.delayed(const Duration(milliseconds: 40));
        }
      }
      if (!_isEnabled || gen != _speechGeneration) return;

      _isSpeaking = true;
      await _tts.speak(cleanText);
    } catch (e) {
      _isSpeaking = false;
      debugPrint('❌ TTS speak error: $e');
    }
  }

  /// Generate and speak commentary for a live ball event.
  Future<void> commentOnBall(
    BallEvent event, {
    String? batsmanName,
    String? bowlerName,
    MatchModel? match,
  }) async {
    if (!_isEnabled || event.isSystemEvent) return;

    final eventKey =
        '${event.inningsNumber ?? 0}|${event.overNumber}|${event.ballNumber}|'
        '${event.timestamp.millisecondsSinceEpoch}|${event.batsmanId}|${event.bowlerId}|'
        '${event.runs}|${event.extraType ?? ''}|${event.extraRuns}|${event.wicket?.type ?? ''}';
    if (_lastSpokenEventKey == eventKey) return;
    _lastSpokenEventKey = eventKey;

    final commentary = generateCommentary(
      event,
      batsmanName: batsmanName,
      bowlerName: bowlerName,
      match: match,
    );
    await speak(commentary);
  }

  /// Generate punchy broadcast commentary from a ball event + optional match context.
  String generateCommentary(
    BallEvent event, {
    String? batsmanName,
    String? bowlerName,
    MatchModel? match,
  }) {
    return LiveCommentaryEngine.buildSpokenCommentary(
      event,
      match: match,
      batsmanName: batsmanName,
      bowlerName: bowlerName,
    );
  }

  /// Announce match score update
  Future<void> announceScore({
    required String teamName,
    required int runs,
    required int wickets,
    required double overs,
    int? target,
  }) async {
    if (!_isEnabled) return;

    String announcement =
        '$teamName are $runs for $wickets after ${overs.toStringAsFixed(1)} overs.';
    if (target != null && target > runs) {
      final needed = target - runs;
      announcement += ' They need $needed more runs to win.';
    }
    await speak(announcement);
  }

  /// Announce innings break / end
  Future<void> announceInningsChange({
    required String completedTeam,
    required int score,
    required int wickets,
    required String chasingTeam,
    required int target,
  }) async {
    if (!_isEnabled) return;
    await speak(
      'End of the innings. $completedTeam finished on $score for $wickets. $chasingTeam need $target runs to win.',
    );
  }

  /// Normalizes punctuation pauses and strips emojis so TTS keeps natural breath rhythm.
  @visibleForTesting
  static String sanitizeForSpeech(String text) {
    return text
        .replaceAll(RegExp(r'\s*[—–]\s*'), ', ')
        .replaceAll(RegExp(r'[^\x20-\x7E\n]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  @visibleForTesting
  void resetForTest() {
    _isInitialized = false;
    _initFuture = null;
    _isEnabled = false;
    _isSpeaking = false;
    _hasIndianVoice = false;
    _voiceLookupAttempts = 0;
    _speechGeneration = 0;
    _lastSpokenEventKey = null;
    _voiceGender = CommentaryVoiceGender.male;
  }

  void dispose() {
    stop();
  }
}
