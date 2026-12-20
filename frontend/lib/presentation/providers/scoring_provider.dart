import 'dart:async' show unawaited;
import 'package:flutter/foundation.dart';
import '../../data/models/match_model.dart';
import '../../data/models/team_model.dart';
import '../../data/services/api_service.dart';
import '../../data/services/firebase_data_service.dart';
import '../../data/services/commentary_service.dart';
import '../../data/services/dls_calculator.dart';
import '../../data/services/socket_service.dart';
import '../../data/services/stats_service.dart';
import '../../data/services/test_match_engine.dart';
import '../../data/services/tournament_fixture_engine.dart';

class ScoringProvider extends ChangeNotifier {
  late final FirebaseDataService _dataService = FirebaseDataService.instance;
  final CommentaryService _commentaryService = CommentaryService();
  final SocketService _socketService = SocketService();
  late final StatsService _statsService = StatsService();
  
  bool _isLoading = false;
  String? _errorMessage;
  
  // Current player tracking
  String? _currentStrikerId;
  String? _currentNonStrikerId;
  String? _currentBowlerId;
  String? _lastOverBowlerId; // Track who bowled last over
  
  // Undo stack
  final List<BallEvent> _undoStack = [];
  final List<Map<String, dynamic>> _undoStateStack = [];
  static const int _maxUndoItems = 10;
  
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get currentStrikerId => _currentStrikerId;
  String? get currentNonStrikerId => _currentNonStrikerId;
  String? get currentBowlerId => _currentBowlerId;
  String? get lastOverBowlerId => _lastOverBowlerId;
  bool get canUndo => _undoStack.isNotEmpty;
  int get undoStackSize => _undoStack.length;

  /// Initialize socket connection
  void initializeSocket({String? serverUrl}) {
    _socketService.connect(serverUrl: serverUrl);
  }

  /// Join a match for real-time updates
  void joinMatch(String matchId) {
    _socketService.joinMatch(matchId);
    unawaited(ApiService.instance.warmUp());
  }

  /// Leave a match
  void leaveMatch(String matchId) {
    _socketService.leaveMatch(matchId);
  }

  int _runsChargedToBowler(int runs, String? extraType, int extraRuns) {
    if (extraType == 'bye' || extraType == 'leg-bye') return 0;
    return runs + extraRuns;
  }

  bool _isBowlerCreditedWicket(String? wicketType) {
    final type = normalizeWicketType(wicketType);
    if (type.contains('run out') || type.contains('retired') || type.contains('obstruct')) {
      return false;
    }
    return true;
  }

  int _strikeChangeRuns(int runs, String? extraType, int extraRuns) {
    if (extraType == 'wide') return extraRuns > 0 ? extraRuns - 1 : 0;
    if (extraType == 'bye' || extraType == 'leg-bye') return extraRuns;
    return runs;
  }

  /// Score a ball with full extras support
  Future<void> scoreBall(MatchModel match, {
    required int runs,
    String? extraType,
    int extraRuns = 0,
    bool isWicket = false,
    String? wicketType,
    String? playerOutId,
    String? fielderId,
    String? fielderName,
    String? strikerId,
    String? nonStrikerId,
    String? bowlerId,
    bool crossed = false,
  }) async {
    if (_isLoading) return;
    // Validation: Check if match is already finished, paused, or innings complete
    final isTeam1BattingDirect = match.currentBattingTeam == 'team1';
    final currentScoreActive = isTeam1BattingDirect ? match.team1Score : match.team2Score;
    final isTestMatchActive = match.matchFormat == 'Test';

    if (isTestMatchActive && match.isPlaySuspended) {
      _errorMessage =
          'Scoring is paused (${TestMatchEngine.daySessionLabel(match)}). Resume play before scoring.';
      notifyListeners();
      return;
    }

    final maxWicketsActive = !isTestMatchActive && match.isSuperOver ? 2 : 10;
    bool isAllOutActive = currentScoreActive.wickets >= maxWicketsActive ||
        (isTestMatchActive && currentScoreActive.isDeclared);
    bool areOversCompleteActive = !match.isUnlimitedOvers && match.oversPerSide > 0 && currentScoreActive.overs >= match.oversPerSide;
    bool targetReachedActive = (isTestMatchActive ? match.currentInnings == 4 : match.currentInnings == 2) &&
        match.target != null &&
        currentScoreActive.runs >= match.target!;

    if (match.status == 'completed' || isAllOutActive || areOversCompleteActive || targetReachedActive) {
      _errorMessage = "Innings/Match already completed. Cannot score more balls.";
      notifyListeners();
      return;
    }

    _isLoading = true;
    notifyListeners();

    try {
      // Use provided IDs or fallback to tracked IDs
      final actualStrikerId = strikerId ?? _currentStrikerId ?? match.currentStrikerId ?? 'striker_placeholder';
      final actualNonStrikerId = nonStrikerId ?? _currentNonStrikerId ?? match.currentNonStrikerId ?? 'non_striker_placeholder';
      final actualBowlerId = bowlerId ?? _currentBowlerId ?? match.currentBowlerId ?? 'bowler_placeholder';

      if (_currentStrikerId == null && actualStrikerId != 'striker_placeholder') {
        _currentStrikerId = actualStrikerId;
      }
      if (_currentNonStrikerId == null && actualNonStrikerId != 'non_striker_placeholder') {
        _currentNonStrikerId = actualNonStrikerId;
      }
      if (_currentBowlerId == null && actualBowlerId != 'bowler_placeholder') {
        _currentBowlerId = actualBowlerId;
      }
      
      // Calculate total runs for this ball
      int totalRuns = runs + extraRuns;
      int bowlerRuns = _runsChargedToBowler(runs, extraType, extraRuns);
      bool bowlerGetsWicket = isWicket && _isBowlerCreditedWicket(wicketType);
      int completedRunsForStrike = _strikeChangeRuns(runs, extraType, extraRuns);
      
      // Determine if ball is legal
      bool isLegalBall = extraType != 'wide' && extraType != 'no-ball';
      
      bool isTeam1Batting = match.currentBattingTeam == 'team1';
      TeamScore currentScore = isTeam1Batting ? match.team1Score : match.team2Score;
      TeamScore bowlingScore = isTeam1Batting ? match.team2Score : match.team1Score;

      // Save state for undo
      _saveStateForUndo(match, currentScore, bowlingScore);

      // Update runs and wickets
      int newRuns = currentScore.runs + totalRuns;
      int newWickets = currentScore.wickets + (isWicket ? 1 : 0);
      
      // Update extras breakdown
      Extras newExtras = currentScore.extras.copyWith(
        wides: currentScore.extras.wides + (extraType == 'wide' ? extraRuns : 0),
        noBalls: currentScore.extras.noBalls + (extraType == 'no-ball' ? extraRuns : 0),
        byes: currentScore.extras.byes + (extraType == 'bye' ? extraRuns : 0),
        legByes: currentScore.extras.legByes + (extraType == 'leg-bye' ? extraRuns : 0),
      );
      
      // Update overs
      double newOvers = currentScore.overs;
      int currentOver = match.currentOver;
      int currentBall = match.currentBall;

      if (isLegalBall) {
        currentBall++;
        if (currentBall >= 6) {
          currentOver++;
          currentBall = 0;
          newOvers = currentOver.toDouble();
        } else {
          newOvers = currentOver + (currentBall / 10.0);
        }
      }

      // ============ HANDLE STRIKE ROTATION (BEFORE SAVING) ============
      
      // 1. Swap for odd completed runs
      if (completedRunsForStrike.isOdd) {
        _swapStrike();
      }
      
      // 2. Swap for wicket crossing (Except for Caught out under new ICC rules)
      if (isWicket && crossed && wicketType != 'caught') {
        _swapStrike();
      }
      
      // 3. Swap at end of over
      if (isLegalBall && currentBall == 0) {
        _swapStrike();
      }

      // ============ UPDATE INDIVIDUAL BATTER STATS ============
      String batterName = '';
      String bowlerName = '';
      
      List<BatterStats> updatedBatters = currentScore.batters.map((batter) {
        if (batter.playerId == actualStrikerId) {
          batterName = batter.playerName;
          // Update striker's stats
          bool ballFaced = extraType != 'wide' && extraType != 'no-ball';
          bool isOut = isWicket && (playerOutId == actualStrikerId || playerOutId == null);
          
          return batter.copyWith(
            runs: batter.runs + runs, // Add runs scored by bat (not extras)
            balls: ballFaced ? batter.balls + 1 : batter.balls,
            fours: runs == 4 ? batter.fours + 1 : batter.fours,
            sixes: runs == 6 ? batter.sixes + 1 : batter.sixes,
            isOut: isOut,
            dismissalType: isOut ? wicketType : batter.dismissalType,
            isPlaying: !isOut,
            isOnStrike: !isOut && batter.playerId == _currentStrikerId,
          );
          
          // Check for milestones (logic omitted for brevity in map, handled elsewhere if needed or just side-effect?)
          // actually the milestones check was just a side comment in previous code, no logic. 
        } else if (batter.playerId == actualNonStrikerId) {
          // Check if non-striker is out (e.g. run out)
          bool isOut = isWicket && playerOutId == actualNonStrikerId;
          return batter.copyWith(
            isOut: isOut,
            dismissalType: isOut ? wicketType : batter.dismissalType,
            isPlaying: !isOut,
            isOnStrike: !isOut && batter.playerId == _currentStrikerId,
          );
        }
        return batter.copyWith(isOnStrike: batter.playerId == _currentStrikerId);
      }).toList();
      
      // If no batter found with that ID, set default name
      if (batterName.isEmpty) {
        batterName = 'Batsman';
      }
      
      // Determine ball/over coordinates for this delivery
      final int eventOverNumber = (isLegalBall && currentBall == 0) ? currentOver - 1 : currentOver;
      final int eventBallNumber = (isLegalBall && currentBall == 0) ? 6 : (currentBall == 0 ? 1 : currentBall);
      final int? activeTeamInningsNumber = isTeam1BattingDirect
          ? (match.testInnings.where((i) => i.inningsNumber == match.currentInnings).isNotEmpty
              ? match.testInnings.firstWhere((i) => i.inningsNumber == match.currentInnings).teamInningsNumber
              : (match.currentInnings >= 3 ? 2 : 1))
          : (match.testInnings.where((i) => i.inningsNumber == match.currentInnings).isNotEmpty
              ? match.testInnings.firstWhere((i) => i.inningsNumber == match.currentInnings).teamInningsNumber
              : (match.currentInnings >= 3 ? 2 : 1));

      // Check maiden over if this ball completed an over
      bool completedMaidenOver = false;
      if (isLegalBall && currentBall == 0) {
        final provisionalBall = BallEvent(
          ballNumber: eventBallNumber,
          overNumber: eventOverNumber,
          battingTeam: isTeam1Batting ? match.team1Id : match.team2Id,
          bowlerId: actualBowlerId,
          bowlerName: bowlerName,
          batsmanId: actualStrikerId,
          batsmanName: batterName,
          runs: runs,
          extraRuns: extraRuns,
          extraType: extraType,
          wicket: isWicket
              ? Wicket(
                  type: wicketType ?? 'bowled',
                  playerId: playerOutId ?? actualStrikerId,
                  fielderId: fielderId,
                )
              : null,
          commentary: '',
          timestamp: DateTime.now(),
          isLegalBall: isLegalBall,
          inningsNumber: match.currentInnings,
        );
        completedMaidenOver = TestMatchEngine.isOverMaidenForBowler(
          match,
          inningsNumber: match.currentInnings,
          overNumber: eventOverNumber,
          bowlerId: actualBowlerId,
          pendingLastBall: provisionalBall,
        );
      }

      // ============ UPDATE INDIVIDUAL BOWLER STATS ============
      List<BowlerStats> updatedBowlers = bowlingScore.bowlers.map((bowler) {
        if (bowler.playerId == actualBowlerId) {
          bowlerName = bowler.playerName;
          // Update bowler's stats
          int newBowlerBalls = bowler.balls;
          int newBowlerOvers = bowler.overs;

          if (isLegalBall) {
            newBowlerBalls++;
            if (newBowlerBalls >= 6) {
              newBowlerOvers++;
              newBowlerBalls = 0;
            }
          }

          return bowler.copyWith(
            overs: newBowlerOvers,
            balls: newBowlerBalls,
            maidens: completedMaidenOver ? bowler.maidens + 1 : bowler.maidens,
            runs: bowler.runs + bowlerRuns,
            wickets: bowlerGetsWicket ? bowler.wickets + 1 : bowler.wickets,
            wides: extraType == 'wide' ? bowler.wides + 1 : bowler.wides,
            noBalls: extraType == 'no-ball' ? bowler.noBalls + 1 : bowler.noBalls,
            isBowling: true,
          );
        }
        return bowler;
      }).toList();
      
      if (bowlerName.isEmpty) {
        bowlerName = 'Bowler';
      }
      
      // Create updated bowling score with bowler stats
      final newBowlingTeamScore = bowlingScore.copyWith(
        bowlers: updatedBowlers,
      );

      final newBattingTeamScore = currentScore.copyWith(
        runs: newRuns,
        wickets: newWickets,
        overs: newOvers,
        extras: newExtras,
        batters: updatedBatters,
      );

      // Build provisional match state for Test situation commentary & transitions
      final provisionalMatch = match.copyWith(
        team1Score: isTeam1Batting ? newBattingTeamScore : newBowlingTeamScore,
        team2Score: isTeam1Batting ? newBowlingTeamScore : newBattingTeamScore,
        currentOver: currentOver,
        currentBall: currentBall,
        currentStrikerId: _currentStrikerId,
        currentNonStrikerId: _currentNonStrikerId,
        currentBowlerId: actualBowlerId,
        firstPlayDay: match.firstPlayDay ?? (isTestMatchActive ? match.currentDay : null),
      );

      String? situationText;
      TestTransitionResult? testTransition;
      if (isTestMatchActive) {
        final provisionalSynced = TestMatchEngine.syncActiveInningsSnapshot(provisionalMatch);
        final sit = TestMatchEngine.computeSituation(provisionalSynced);
        if (sit.leadTrailText.isNotEmpty && match.currentInnings > 1) {
          situationText = sit.chaseText != null && match.currentInnings == 4
              ? '${sit.chaseText} (${sit.leadTrailText})'
              : sit.leadTrailText;
        } else if (sit.headline.isNotEmpty) {
          situationText = sit.headline;
        }
      }

      final String? displayFielderName =
          (fielderName != null && fielderName.trim().isNotEmpty)
              ? fielderName.trim()
              : fielderId;
      String commentaryText = _generateCommentary(
            overNumber: eventOverNumber,
            ballNumber: eventBallNumber,
            bowlerName: bowlerName,
            batsmanName: batterName,
            runs: runs,
            extraType: extraType,
            extraRuns: extraRuns,
            isWicket: isWicket,
            wicketType: wicketType,
            fielderName: displayFielderName,
          ) +
          _checkMilestones(updatedBatters, actualStrikerId, runs);

      if (isTestMatchActive && situationText != null && match.currentInnings > 1) {
        commentaryText = '$commentaryText ($situationText)';
      }

      // Create Ball Event
      final ballEvent = BallEvent(
        ballNumber: eventBallNumber,
        overNumber: eventOverNumber,
        battingTeam: isTeam1Batting ? match.team1Id : match.team2Id,
        bowlerId: actualBowlerId,
        bowlerName: bowlerName,
        batsmanId: actualStrikerId,
        batsmanName: batterName,
        runs: runs,
        extraRuns: extraRuns,
        extraType: extraType,
        wicket: isWicket ? Wicket(
          type: wicketType ?? 'bowled',
          playerId: playerOutId ?? actualStrikerId,
          fielderId: fielderId,
          fielderName: (fielderName != null && fielderName.trim().isNotEmpty)
              ? fielderName.trim()
              : null,
        ) : null,
        commentary: commentaryText,
        timestamp: DateTime.now(),
        isLegalBall: isLegalBall,
        inningsNumber: match.currentInnings,
        teamInningsNumber: isTestMatchActive ? activeTeamInningsNumber : 1,
        dayNumber: isTestMatchActive ? match.currentDay : null,
        sessionNumber: isTestMatchActive ? match.currentSession : null,
        eventType: 'ball',
        scoreSnapshot: '$newRuns/$newWickets',
        situationSnapshot: situationText,
      );

      // Add to undo stack
      _undoStack.add(ballEvent);
      if (_undoStack.length > _maxUndoItems) {
        _undoStack.removeAt(0);
        _undoStateStack.removeAt(0);
      }

      // Update ball-by-ball
      final updatedBallByBall = [...match.ballByBall, ballEvent];
      
      // Update player participation
      List<String> currentPlayerIds = List.from(match.playerIds);
      bool playersUpdated = false;
      
      if (!currentPlayerIds.contains(actualStrikerId) && actualStrikerId != 'striker_placeholder') {
        currentPlayerIds.add(actualStrikerId);
        playersUpdated = true;
      }
      if (!currentPlayerIds.contains(actualNonStrikerId) && actualNonStrikerId != 'non_striker_placeholder') {
        currentPlayerIds.add(actualNonStrikerId);
        playersUpdated = true;
      }
      if (!currentPlayerIds.contains(actualBowlerId) && actualBowlerId != 'bowler_placeholder') {
        currentPlayerIds.add(actualBowlerId);
        playersUpdated = true;
      }

      Map<String, dynamic> updateData = {
        'currentOver': currentOver,
        'currentBall': currentBall,
        'currentStrikerId': _currentStrikerId,
        'currentNonStrikerId': _currentNonStrikerId,
        'currentBowlerId': actualBowlerId,
        isTeam1Batting ? 'team1Score' : 'team2Score': newBattingTeamScore.toMap(),
        isTeam1Batting ? 'team2Score' : 'team1Score': newBowlingTeamScore.toMap(),
        'ballByBall': updatedBallByBall.map((e) => e.toMap()).toList(),
      };

      if (isTestMatchActive) {
        testTransition = TestMatchEngine.evaluateAfterBall(
          provisionalMatch.copyWith(ballByBall: updatedBallByBall),
          timestamp: DateTime.now(),
        );
        final tm = testTransition.match;
        updateData.addAll({
          'firstPlayDay': tm.firstPlayDay,
          'testInnings': tm.testInnings.map((e) => e.toMap()).toList(),
          'team1FirstInningsScore': tm.team1FirstInningsScore?.toMap(),
          'team2FirstInningsScore': tm.team2FirstInningsScore?.toMap(),
          'playState': tm.playState,
          'followOnDecisionPending': tm.followOnDecisionPending,
          'followOnDecided': tm.followOnDecided,
          'followOnEnforced': tm.followOnEnforced,
          'target': tm.target,
          'timelineEvents': tm.timelineEvents.map((e) => e.toMap()).toList(),
        });
      }
      
      if (playersUpdated) {
        updateData['playerIds'] = currentPlayerIds;
      }
      
      // Update Firebase with both batting and bowling team scores
      await _dataService.updateMatch(match.id, updateData);
      
      // Emit to socket for real-time sync
      _socketService.emitBallEvent(match.id, ballEvent);
      
      // Logic moved up
      if (isLegalBall && currentBall == 0) {
         _lastOverBowlerId = actualBowlerId;
      }
      
      // Voice Commentary
      _playCommentary(
        runs, 
        extraType, 
        extraRuns, 
        isWicket,
        wicketType: wicketType,
        fielderName: displayFielderName,
      );

      // ============ CHECK FOR END OF INNINGS ============
      if (isTestMatchActive && testTransition != null) {
        final tm = testTransition.match;
        if (testTransition.matchCompleted && tm.result != null) {
          await _completeMatch(
            tm,
            tm.result!.winner,
            tm.result!.margin,
            tm.winnerTeamId,
            isTeam1Batting,
            isTeam1Batting ? tm.team1Score : tm.team2Score,
            isTeam1Batting ? tm.team2Score : tm.team1Score,
            updatedBallByBall,
          );
        } else if (testTransition.inningsEnded) {
          _commentaryService.speakEvent(
              testTransition.announcement ?? 'Innings complete.', 0);
          await _addSystemEvent(
            tm,
            testTransition.announcement ??
                '${TestMatchEngine.currentInningsLabel(match)} ended on $newRuns/$newWickets',
            tm.team1Score,
            tm.team2Score,
            existingBallByBall: updatedBallByBall,
          );
        }
        return;
      }
      
      // Determine if team is all out
      final isTestMatch = match.matchFormat == 'Test';
      final maxWickets = !isTestMatch && match.isSuperOver
          ? 2
          : 10; // Default to 10 wickets for a standard match
      bool isAllOut = newWickets >= maxWickets;
      
      // Determine if overs are complete
      bool areOversComplete = !match.isUnlimitedOvers && isLegalBall && currentBall == 0 && match.oversPerSide > 0 && currentOver >= match.oversPerSide;
      
      if (match.currentInnings == 1) {
        if (isAllOut || areOversComplete) {
          _commentaryService.speakEvent('Innings over. ${isAllOut ? "All out." : "Overs complete."}', 0);
          final breakMessage = isTestMatch
              ? "INNINGS BREAK - End of 1st Innings. Total: $newRuns/$newWickets"
              : "INNINGS BREAK - End of Innings 1. Target: ${newRuns + 1}";
          // Insert Innings Break Event
          await _addSystemEvent(
            match,
            breakMessage,
            newBattingTeamScore,
            newBowlingTeamScore,
            existingBallByBall: updatedBallByBall,
          );
        }
      } else if (match.currentInnings == 2) {
        if (isTestMatch) {
           if (isAllOut) {
             _commentaryService.speakEvent('Innings over. All out.', 0);
             final inn1Runs = (isTeam1Batting ? match.team2FirstInningsScore?.runs : match.team1FirstInningsScore?.runs) ?? 0;
             final diff = newRuns - inn1Runs;
             final trailLeadText = diff >= 0 ? "leads by $diff runs" : "trails by ${-diff} runs";
             await _addSystemEvent(
               match,
               "INNINGS BREAK - End of 2nd Innings. ${isTeam1Batting ? match.team1Name : match.team2Name} $trailLeadText",
               newBattingTeamScore,
               newBowlingTeamScore,
               existingBallByBall: updatedBallByBall,
             );
           }
           return; 
        }
        
        final opponentScore = isTeam1Batting ? match.team2Score : match.team1Score;
        // Use match.target if set, otherwise fallback to opponent score + 1
        final dynamicTarget = match.target ?? (opponentScore.runs + 1);
        
        bool targetReached = newRuns >= dynamicTarget;
        
        if (targetReached || isAllOut || areOversComplete) {
          // Calculate result details
          String winnerTeamName = '';
          String margin = '';
          String? winnerTeamId;
          
          if (targetReached) {
            winnerTeamName = isTeam1Batting ? match.team1Name : match.team2Name;
            winnerTeamId = isTeam1Batting ? match.team1Id : match.team2Id;
            int wicketsLeft = maxWickets - newWickets;
            margin = '$wicketsLeft wickets';
            
            await _completeMatch(match, winnerTeamName, margin, winnerTeamId, isTeam1Batting, newBattingTeamScore, newBowlingTeamScore, updatedBallByBall);
          } else if (isAllOut || areOversComplete) {
            // Check if scores are tied (runs == target - 1)
            // Or if batting team lost (runs < target - 1)
            if (newRuns < dynamicTarget - 1) {
              winnerTeamName = isTeam1Batting ? match.team2Name : match.team1Name;
              winnerTeamId = isTeam1Batting ? match.team2Id : match.team1Id;
              int runDiff = (dynamicTarget - 1) - newRuns;
              margin = '$runDiff runs';
              
              await _completeMatch(match, winnerTeamName, margin, winnerTeamId, isTeam1Batting, newBattingTeamScore, newBowlingTeamScore, updatedBallByBall);
            } else {
              // MATCH TIED - Ask for Super Over
              if (onMatchTie != null) {
                final updatedMatch = match.copyWith(
                  team1Score: isTeam1Batting ? newBattingTeamScore : newBowlingTeamScore,
                  team2Score: isTeam1Batting ? newBowlingTeamScore : newBattingTeamScore,
                );
                onMatchTie!(updatedMatch);
                return; // Let UI handle decision
              }
              
              // Fallback: End as tie
              winnerTeamName = 'Match Tied';
              margin = '0 runs';
              await _completeMatch(match, winnerTeamName, margin, winnerTeamId, isTeam1Batting, newBattingTeamScore, newBowlingTeamScore, updatedBallByBall);
            }
          }
        }
      } else if (match.currentInnings == 3) {
        if (isTestMatch) {
           if (isAllOut) {
             _commentaryService.speakEvent('Innings over. All out.', 0);
             final batting1stInn = (isTeam1Batting ? match.team1FirstInningsScore?.runs : match.team2FirstInningsScore?.runs) ?? 0;
             final bowling1stInn = (isTeam1Batting ? match.team2FirstInningsScore?.runs : match.team1FirstInningsScore?.runs) ?? 0;
             final combinedBatting = batting1stInn + newRuns;
             
             if (combinedBatting <= bowling1stInn) {
               final winnerName = isTeam1Batting ? match.team2Name : match.team1Name;
               final winnerId = isTeam1Batting ? match.team2Id : match.team1Id;
               final margin = 'an innings and ${bowling1stInn - combinedBatting} runs';
               await _completeMatch(match, winnerName, margin, winnerId, isTeam1Batting, newBattingTeamScore, newBowlingTeamScore, updatedBallByBall);
             } else {
               final target = (combinedBatting - bowling1stInn) + 1;
               await _addSystemEvent(
                 match,
                 "INNINGS BREAK - End of 3rd Innings. Target for ${isTeam1Batting ? match.team2Name : match.team1Name}: $target runs",
                 newBattingTeamScore,
                 newBowlingTeamScore,
                 existingBallByBall: updatedBallByBall,
               );
             }
           }
           return;
        }

        // SUPER OVER - First batting team
        if (isAllOut || areOversComplete) {
          _commentaryService.speakEvent('Super Over innings complete.', 0);
          // UI will handle transition to second team batting
        }
      } else if (match.currentInnings == 4) {
        if (isTestMatch) {
           // Test Match Chase Logic
           final dynamicTarget = match.target ?? 0;
           bool targetReached = dynamicTarget > 0 && newRuns >= dynamicTarget;
           
           if (targetReached || isAllOut) {
              String winnerTeamName = '';
              String margin = '';
              String? winnerTeamId;
              
              if (targetReached) {
                 winnerTeamName = isTeam1Batting ? match.team1Name : match.team2Name;
                 winnerTeamId = isTeam1Batting ? match.team1Id : match.team2Id;
                 int wicketsLeft = maxWickets - newWickets;
                 margin = '$wicketsLeft wickets';
                 await _completeMatch(match, winnerTeamName, margin, winnerTeamId, isTeam1Batting, newBattingTeamScore, newBowlingTeamScore, updatedBallByBall);
              } else if (isAllOut) {
                 if (dynamicTarget > 0 && newRuns == dynamicTarget - 1) {
                   winnerTeamName = 'Match Tied';
                   winnerTeamId = 'tied';
                   margin = '0 runs';
                 } else {
                   winnerTeamName = isTeam1Batting ? match.team2Name : match.team1Name;
                   winnerTeamId = isTeam1Batting ? match.team2Id : match.team1Id;
                   int runDiff = (dynamicTarget - 1) - newRuns;
                   margin = '$runDiff runs';
                 }
                 await _completeMatch(match, winnerTeamName, margin, winnerTeamId, isTeam1Batting, newBattingTeamScore, newBowlingTeamScore, updatedBallByBall);
              }
           }
           return;
        }

        // SUPER OVER - Chasing team
        final opponentScore = isTeam1Batting ? match.team2Score : match.team1Score;
        final dynamicTarget = opponentScore.runs + 1;
        
        bool targetReached = newRuns >= dynamicTarget;
        
        if (targetReached || isAllOut || areOversComplete) {
          String winnerTeamName = '';
          String margin = '';
          String? winnerTeamId;
          
          if (targetReached) {
            winnerTeamName = isTeam1Batting ? match.team1Name : match.team2Name;
            winnerTeamId = isTeam1Batting ? match.team1Id : match.team2Id;
            int wicketsLeft = 2 - newWickets; // Super Over has only 2 wickets
            margin = 'Super Over ($wicketsLeft wickets)';
            
            await _completeMatch(match, winnerTeamName, margin, winnerTeamId, isTeam1Batting, newBattingTeamScore, newBowlingTeamScore, updatedBallByBall);
          } else if (isAllOut || areOversComplete) {
            if (newRuns < dynamicTarget - 1) {
              winnerTeamName = isTeam1Batting ? match.team2Name : match.team1Name;
              winnerTeamId = isTeam1Batting ? match.team2Id : match.team1Id;
              int runDiff = (dynamicTarget - 1) - newRuns;
              margin = 'Super Over ($runDiff runs)';
              
              await _completeMatch(match, winnerTeamName, margin, winnerTeamId, isTeam1Batting, newBattingTeamScore, newBowlingTeamScore, updatedBallByBall);
            } else {
              // Super Over also tied! Ask admin what to do
              if (onSuperOverTie != null) {
                final updatedMatch = match.copyWith(
                  team1Score: isTeam1Batting ? newBattingTeamScore : newBowlingTeamScore,
                  team2Score: isTeam1Batting ? newBowlingTeamScore : newBattingTeamScore,
                  ballByBall: updatedBallByBall,
                );
                onSuperOverTie!(updatedMatch);
                return; // Let UI handle decision
              }
              // Fallback: End as tie
              winnerTeamName = 'Match Tied';
              margin = 'Super Over Tied';
              await _completeMatch(match, winnerTeamName, margin, winnerTeamId, isTeam1Batting, newBattingTeamScore, newBowlingTeamScore, updatedBallByBall);
            }
          }
        }
      }
      
    } catch (e) {
      _errorMessage = e.toString();
      // Re-align stacks if scoring failed before the ball event was pushed.
      while (_undoStateStack.length > _undoStack.length) {
        _undoStateStack.removeLast();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Super Over callbacks
  Function(MatchModel)? onMatchTie;
  Function(MatchModel)? onSuperOverTie;

  /// Resolve tie - either start Super Over or end as tie
  Future<void> resolveTie(MatchModel match, bool playSuperOver) async {
    if (_isLoading) return;
    _isLoading = true;
    notifyListeners();
    
    try {
      if (!playSuperOver) {
        // End as Tie through unified completion flow so player & team stats update
        final isTeam1Batting = match.currentBattingTeam == 'team1';
        await _completeMatch(
          match,
          'Match Tied',
          '0 runs',
          'tied',
          isTeam1Batting,
          isTeam1Batting ? match.team1Score : match.team2Score,
          isTeam1Batting ? match.team2Score : match.team1Score,
          match.ballByBall,
        );
      } else {
        // START SUPER OVER
        // Save main match scores
        final mainScores = {
          'team1': match.team1Score.toMap(),
          'team2': match.team2Score.toMap(),
        };

        // Reset scores but keep team players for Super Over
        final team1SOScore = TeamScore(
          runs: 0, 
          wickets: 0, 
          overs: 0,
          batters: match.team1Score.batters.map((b) => BatterStats(playerId: b.playerId, playerName: b.playerName)).toList(),
          bowlers: match.team1Score.bowlers.map((b) => BowlerStats(playerId: b.playerId, playerName: b.playerName)).toList(),
        );
        
        final team2SOScore = TeamScore(
          runs: 0, 
          wickets: 0, 
          overs: 0,
          batters: match.team2Score.batters.map((b) => BatterStats(playerId: b.playerId, playerName: b.playerName)).toList(),
          bowlers: match.team2Score.bowlers.map((b) => BowlerStats(playerId: b.playerId, playerName: b.playerName)).toList(),
        );

        // Clear current player selections
        _currentStrikerId = null;
        _currentNonStrikerId = null;
        _currentBowlerId = null;
        _lastOverBowlerId = null;
        _undoStack.clear();
        _undoStateStack.clear();
        
        await _dataService.updateMatch(match.id, {
          'currentInnings': 3,
          'oversPerSide': 1, // Super Over is 1 over
          'currentOver': 0,
          'currentBall': 0,
          'target': null,
          'team1Score': team1SOScore.toMap(),
          'team2Score': team2SOScore.toMap(),
          'currentBattingTeam': 'team1',
          'bowlingTeam': 'team2',
          'currentStrikerId': null,
          'currentNonStrikerId': null,
          'currentBowlerId': null,
          'mainMatchScores': mainScores,
          'isSuperOver': true,
        });

        _commentaryService.speakEvent('Super Over starting! Team 1 bats first.', 0);
      }
    } catch (e) {
      _errorMessage = e.toString();
      debugPrint('Error in resolveTie: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Resolve Super Over tie - either play another Super Over or end as tie
  Future<void> resolveSuperOverTie(MatchModel match, {required bool playAnother}) async {
    if (_isLoading) return;
    _isLoading = true;
    notifyListeners();
    
    try {
      if (!playAnother) {
        // Declare Match as Tie
        final isTeam1Batting = match.currentBattingTeam == 'team1';
        await _completeMatch(
          match,
          'Match Tied',
          'Super Over Tied',
          null, // No winner
          isTeam1Batting,
          isTeam1Batting ? match.team1Score : match.team2Score,
          isTeam1Batting ? match.team2Score : match.team1Score,
          match.ballByBall,
        );
        _commentaryService.speakEvent('Match over. It is a tie after Super Over!', 0);
      } else {
        // Play Another Super Over
        final nextSONumber = (match.superOverNumber) + 1;
        
        // Reset scores for new Super Over but keep team players
        final team1SOScore = TeamScore(
          runs: 0, 
          wickets: 0, 
          overs: 0,
          batters: match.team1Score.batters.map((b) => BatterStats(playerId: b.playerId, playerName: b.playerName)).toList(),
          bowlers: match.team1Score.bowlers.map((b) => BowlerStats(playerId: b.playerId, playerName: b.playerName)).toList(),
        );
        
        final team2SOScore = TeamScore(
          runs: 0, 
          wickets: 0, 
          overs: 0,
          batters: match.team2Score.batters.map((b) => BatterStats(playerId: b.playerId, playerName: b.playerName)).toList(),
          bowlers: match.team2Score.bowlers.map((b) => BowlerStats(playerId: b.playerId, playerName: b.playerName)).toList(),
        );

        // Clear current player selections
        _currentStrikerId = null;
        _currentNonStrikerId = null;
        _currentBowlerId = null;
        _lastOverBowlerId = null;
        _undoStack.clear();
        _undoStateStack.clear();
        
        await _dataService.updateMatch(match.id, {
          'currentInnings': 3, // Reset to Super Over innings 1 (batting first)
          'oversPerSide': 1, // Super Over is 1 over
          'currentOver': 0,
          'currentBall': 0,
          'target': null,
          'team1Score': team1SOScore.toMap(),
          'team2Score': team2SOScore.toMap(),
          'currentBattingTeam': 'team1',
          'bowlingTeam': 'team2',
          'currentStrikerId': null,
          'currentNonStrikerId': null,
          'currentBowlerId': null,
          'superOverNumber': nextSONumber,
        });

        _commentaryService.speakEvent('Super Over number $nextSONumber starting! Team 1 bats first.', 0);
      }
    } catch (e) {
      _errorMessage = e.toString();
      debugPrint('Error in resolveSuperOverTie: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }


  Future<void> _completeMatch(
    MatchModel match, 
    String winnerTeamName, 
    String margin, 
    String? winnerTeamId,
    bool isTeam1Batting,
    TeamScore newBattingTeamScore,
    TeamScore newBowlingTeamScore,
    List<BallEvent> currentBallByBall,
  ) async {
    _isLoading = true;
    notifyListeners();
    
    try {
      final finalMessage = winnerTeamName == 'Match Tied'
          ? 'Match over. It is a tie!'
          : (winnerTeamName == 'Match Drawn' || winnerTeamName == 'No Result')
              ? 'Match concluded: $winnerTeamName.'
              : 'Match over. $winnerTeamName won by $margin!';

      _commentaryService.speakEvent(finalMessage, 0);
      
      final isTest = match.matchFormat == 'Test';
      final syncedMatch = isTest
          ? TestMatchEngine.syncActiveInningsSnapshot(match.copyWith(
              team1Score: isTeam1Batting ? newBattingTeamScore : newBowlingTeamScore,
              team2Score: isTeam1Batting ? newBowlingTeamScore : newBattingTeamScore,
              ballByBall: currentBallByBall,
              status: 'completed',
              playState: 'completed',
            ))
          : match;

      final mom = _calculateManOfMatch(syncedMatch, winnerTeamId);
      final matchResult = MatchResult(
        winner: winnerTeamName,
        margin: margin,
        manOfMatch: mom,
      );
      final systemEvent = BallEvent(
        ballNumber: 0,
        overNumber: syncedMatch.currentOver,
        battingTeam: 'SYSTEM',
        bowlerId: '',
        bowlerName: '',
        batsmanId: '',
        batsmanName: '',
        runs: 0,
        extraRuns: 0,
        extraType: null,
        wicket: null,
        commentary: finalMessage,
        timestamp: DateTime.now(),
        isLegalBall: false,
        inningsNumber: syncedMatch.currentInnings,
        dayNumber: isTest ? syncedMatch.currentDay : null,
        sessionNumber: isTest ? syncedMatch.currentSession : null,
        eventType: 'system',
      );
      final finalBallByBall = [...currentBallByBall, systemEvent];

      final Map<String, dynamic> updateData = {
        'status': 'completed',
        'playState': 'completed',
        'result': {
          'winner': winnerTeamName,
          'margin': margin,
          'manOfMatch': mom,
        },
        'winnerTeam': winnerTeamName,
        'winnerTeamId': winnerTeamId,
        'winningMargin': margin,
        'winningMarginField': margin,
        isTeam1Batting ? 'team1Score' : 'team2Score': newBattingTeamScore.toMap(),
        isTeam1Batting ? 'team2Score' : 'team1Score': newBowlingTeamScore.toMap(),
        'ballByBall': finalBallByBall.map((e) => e.toMap()).toList(),
        if (isTest) ...{
          'testInnings': syncedMatch.testInnings.map((e) => e.toMap()).toList(),
          'team1FirstInningsScore': syncedMatch.team1FirstInningsScore?.toMap(),
          'team2FirstInningsScore': syncedMatch.team2FirstInningsScore?.toMap(),
          'timelineEvents': syncedMatch.timelineEvents.map((e) => e.toMap()).toList(),
        },
      };

      await _dataService.updateMatch(match.id, updateData);

      // Process stats
      final finalMatch = syncedMatch.copyWith(
        team1Score: isTeam1Batting ? newBattingTeamScore : newBowlingTeamScore,
        team2Score: isTeam1Batting ? newBowlingTeamScore : newBattingTeamScore,
        ballByBall: finalBallByBall,
        status: 'completed',
        playState: 'completed',
        result: matchResult,
        winnerTeamId: winnerTeamId,
        winningMarginField: margin,
      );
      
      await _statsService.processMatchCompletion(finalMatch);
      
      // Notify followers of Man of the Match achievement
      if (matchResult.manOfMatch != null && matchResult.manOfMatch!.isNotEmpty) {
        String? momPlayerId;
        if (isTest) {
          momPlayerId = TestMatchEngine.findPlayerAggregate(
            finalMatch,
            matchResult.manOfMatch!,
          )?.playerId;
        }
        // Search in team1 / team2 fallback
        if (momPlayerId == null || momPlayerId.isEmpty) {
          for (var batter in finalMatch.team1Score.batters) {
            if (batter.playerName == matchResult.manOfMatch) {
              momPlayerId = batter.playerId;
              break;
            }
          }
        }
        if (momPlayerId == null) {
          for (var bowler in finalMatch.team1Score.bowlers) {
            if (bowler.playerName == matchResult.manOfMatch) {
              momPlayerId = bowler.playerId;
              break;
            }
          }
        }
        if (momPlayerId == null) {
          for (var batter in finalMatch.team2Score.batters) {
            if (batter.playerName == matchResult.manOfMatch) {
              momPlayerId = batter.playerId;
              break;
            }
          }
        }
        if (momPlayerId == null) {
          for (var bowler in finalMatch.team2Score.bowlers) {
            if (bowler.playerName == matchResult.manOfMatch) {
              momPlayerId = bowler.playerId;
              break;
            }
          }
        }
        
        if (momPlayerId != null && momPlayerId.isNotEmpty && !momPlayerId.startsWith('p_')) {
          await _dataService.notifyFollowersOfAchievement(
            playerId: momPlayerId,
            playerName: matchResult.manOfMatch!,
            achievementTitle: 'Man of the Match',
            matchId: match.id,
          );
        }
      }
      
      if (match.tournamentId != null && match.tournamentId!.isNotEmpty) {
        await _updateTournamentOnMatchComplete(
          finalMatch,
          winnerTeamId,
          finalMatch.team1Score,
          finalMatch.team2Score,
        );
      }

      // Update team match stats (matchesPlayed, matchesWon, matchesLost)
      final isTie = winnerTeamName == 'Match Tied';
      final isDrawOrNoResult = winnerTeamName == 'Match Drawn' ||
          winnerTeamName == 'No Result' ||
          winnerTeamName == 'Match Abandoned';
      if (match.team1Id.isNotEmpty) {
        await _dataService.updateTeamMatchStats(
          teamId: match.team1Id,
          isWinner: !isDrawOrNoResult && winnerTeamId == match.team1Id,
          isTie: isTie || isDrawOrNoResult,
        );
      }
      if (match.team2Id.isNotEmpty) {
        await _dataService.updateTeamMatchStats(
          teamId: match.team2Id,
          isWinner: !isDrawOrNoResult && winnerTeamId == match.team2Id,
          isTie: isTie || isDrawOrNoResult,
        );
      }
      
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
  
  /// Undo the last ball
  Future<bool> undoLastBall(MatchModel match) async {
    if (_isLoading) return false;
    if (_undoStack.isEmpty || _undoStateStack.isEmpty) {
      return false;
    }
    
    _isLoading = true;
    notifyListeners();
    
    try {
      // Peek the stacks; pop them only after the update succeeds.
      final lastState = _undoStateStack.last;
      
      // Restore previous state
      final previousScore = TeamScore.fromMap(lastState['teamScore']);
      final previousBowlingScore = TeamScore.fromMap(lastState['bowlingScore']);
      final previousOver = lastState['currentOver'] as int;
      final previousBall = lastState['currentBall'] as int;
      _currentStrikerId = lastState['currentStrikerId'] as String?;
      _currentNonStrikerId = lastState['currentNonStrikerId'] as String?;
      _currentBowlerId = lastState['currentBowlerId'] as String?;
      _lastOverBowlerId = lastState['lastOverBowlerId'] as String?;
      
      bool isTeam1Batting = match.currentBattingTeam == 'team1';
      
      // Prepare ball-by-ball update: drop any trailing system events created by
      // the last ball (innings break/result), then drop the ball itself.
      final updatedBallByBall = List<BallEvent>.from(match.ballByBall);
      while (updatedBallByBall.isNotEmpty && updatedBallByBall.last.isSystemEvent) {
        updatedBallByBall.removeLast();
      }
      if (updatedBallByBall.isNotEmpty) {
        updatedBallByBall.removeLast();
      }

      Map<String, dynamic> updateData = {
        'currentOver': previousOver,
        'currentBall': previousBall,
        'currentStrikerId': _currentStrikerId,
        'currentNonStrikerId': _currentNonStrikerId,
        'currentBowlerId': _currentBowlerId,
        isTeam1Batting ? 'team1Score' : 'team2Score': previousScore.toMap(),
        isTeam1Batting ? 'team2Score' : 'team1Score': previousBowlingScore.toMap(),
        'ballByBall': updatedBallByBall.map((e) => e.toMap()).toList(),
        if (lastState['currentInnings'] != null)
          'currentInnings': lastState['currentInnings'],
        if (lastState['currentBattingTeam'] != null)
          'currentBattingTeam': lastState['currentBattingTeam'],
        if (lastState['bowlingTeam'] != null)
          'bowlingTeam': lastState['bowlingTeam'],
      };

      if (match.matchFormat == 'Test') {
        updateData['testInnings'] = lastState['testInnings'] ?? [];
        updateData['timelineEvents'] = lastState['timelineEvents'] ?? [];
        updateData['playState'] = lastState['playState'] ?? 'in_play';
        updateData['followOnDecisionPending'] =
            lastState['followOnDecisionPending'] ?? false;
        updateData['followOnDecided'] = lastState['followOnDecided'] ?? false;
        updateData['followOnEnforced'] = lastState['followOnEnforced'] ?? false;
        updateData['firstPlayDay'] = lastState['firstPlayDay'];
        updateData['team1FirstInningsScore'] =
            lastState['team1FirstInningsScore'];
        updateData['team2FirstInningsScore'] =
            lastState['team2FirstInningsScore'];
        updateData['target'] = lastState['target'];
      }

      // If match was completed, revert status to live and clear winner
      if (match.status == 'completed') {
        updateData['status'] = 'live';
        updateData['playState'] = lastState['playState'] ?? 'in_play';
        updateData['result'] = null; // Clear result map
        updateData['winnerTeam'] = null;
        updateData['winnerTeamId'] = null;
        updateData['winningMargin'] = '';
        updateData['winningMarginField'] = '';
      }

      // Update Firebase with previous state. Do not pop stacks on failure.
      final updated = await _dataService.updateMatch(match.id, updateData);
      if (!updated) {
        throw Exception('Failed to undo last ball');
      }

      _undoStack.removeLast();
      _undoStateStack.removeLast();

      if (match.status == 'completed') {
        await _statsService.rollbackMatchStats(match.id);
      }
      
      _commentaryService.speakEvent('Ball undone', 0);
      
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      debugPrint('Undo error: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Update a specific ball event and recalculate match state
  Future<void> updateBallEvent(MatchModel match, int ballIndex, BallEvent updatedBall) async {
    if (_isLoading) return;
    _isLoading = true;
    notifyListeners();

    try {
      final updatedBallByBall = List<BallEvent>.from(match.ballByBall);
      if (ballIndex >= 0 && ballIndex < updatedBallByBall.length) {
        updatedBallByBall[ballIndex] = updatedBall;
      }

      // Recalculate match model from updated history
      final recalculatedMatch = match.copyWith(ballByBall: updatedBallByBall).recalculateFromBallByBall();

      // Prepare update payload
      final updateData = <String, dynamic>{
        'ballByBall': recalculatedMatch.ballByBall.map((e) => e.toMap()).toList(),
        'team1Score': recalculatedMatch.team1Score.toMap(),
        'team2Score': recalculatedMatch.team2Score.toMap(),
        'currentOver': recalculatedMatch.currentOver,
        'currentBall': recalculatedMatch.currentBall,
        'currentStrikerId': recalculatedMatch.currentStrikerId,
        'currentNonStrikerId': recalculatedMatch.currentNonStrikerId,
        if (recalculatedMatch.matchFormat == 'Test') ...{
          'testInnings':
              recalculatedMatch.testInnings.map((e) => e.toMap()).toList(),
          'team1FirstInningsScore':
              recalculatedMatch.team1FirstInningsScore?.toMap(),
          'team2FirstInningsScore':
              recalculatedMatch.team2FirstInningsScore?.toMap(),
          'target': recalculatedMatch.target,
          'partnerships':
              recalculatedMatch.partnerships.map((e) => e.toMap()).toList(),
        },
      };

      // Push to Firebase
      await _dataService.updateMatch(match.id, updateData);
      
      // Re-process stats on backend if match is already completed
      if (recalculatedMatch.status == 'completed') {
        await _statsService.processMatchCompletion(recalculatedMatch, recalculate: true);
      }

      _commentaryService.speakEvent('Ball history updated', 0);
    } catch (e) {
      _errorMessage = e.toString();
      debugPrint('Edit ball error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Sync ball history manually (recalculates everything)
  Future<void> syncBallHistory(MatchModel match) async {
    if (_isLoading) return;
    _isLoading = true;
    notifyListeners();

    try {
      final recalculatedMatch = match.recalculateFromBallByBall();
      
      final updateData = <String, dynamic>{
        'team1Score': recalculatedMatch.team1Score.toMap(),
        'team2Score': recalculatedMatch.team2Score.toMap(),
        'currentOver': recalculatedMatch.currentOver,
        'currentBall': recalculatedMatch.currentBall,
        'currentStrikerId': recalculatedMatch.currentStrikerId,
        'currentNonStrikerId': recalculatedMatch.currentNonStrikerId,
        if (recalculatedMatch.matchFormat == 'Test') ...{
          'testInnings':
              recalculatedMatch.testInnings.map((e) => e.toMap()).toList(),
          'team1FirstInningsScore':
              recalculatedMatch.team1FirstInningsScore?.toMap(),
          'team2FirstInningsScore':
              recalculatedMatch.team2FirstInningsScore?.toMap(),
          'target': recalculatedMatch.target,
          'partnerships':
              recalculatedMatch.partnerships.map((e) => e.toMap()).toList(),
        },
      };

      await _dataService.updateMatch(match.id, updateData);
      if (recalculatedMatch.status == 'completed') {
        await _statsService.processMatchCompletion(recalculatedMatch, recalculate: true);
      }
      _commentaryService.speakEvent('Scores synced with history', 0);
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
  
  void _saveStateForUndo(MatchModel match, TeamScore currentScore, TeamScore bowlingScore) {
    _undoStateStack.add({
      'teamScore': currentScore.toMap(),
      'bowlingScore': bowlingScore.toMap(),
      'currentOver': match.currentOver,
      'currentBall': match.currentBall,
      'currentStrikerId': _currentStrikerId ?? match.currentStrikerId,
      'currentNonStrikerId': _currentNonStrikerId ?? match.currentNonStrikerId,
      'currentBowlerId': _currentBowlerId ?? match.currentBowlerId,
      'lastOverBowlerId': _lastOverBowlerId,
      'currentInnings': match.currentInnings,
      'currentBattingTeam': match.currentBattingTeam,
      'bowlingTeam': match.bowlingTeam,
      if (match.matchFormat == 'Test') ...{
        'testInnings': match.testInnings.map((e) => e.toMap()).toList(),
        'timelineEvents': match.timelineEvents.map((e) => e.toMap()).toList(),
        'playState': match.playState,
        'followOnDecisionPending': match.followOnDecisionPending,
        'followOnDecided': match.followOnDecided,
        'followOnEnforced': match.followOnEnforced,
        'firstPlayDay': match.firstPlayDay,
        'team1FirstInningsScore': match.team1FirstInningsScore?.toMap(),
        'team2FirstInningsScore': match.team2FirstInningsScore?.toMap(),
        'target': match.target,
      },
    });
  }

  Future<void> scoreWide(MatchModel match, {int additionalRuns = 0}) async {
    await scoreBall(match, runs: 0, extraType: 'wide', extraRuns: 1 + additionalRuns);
  }

  Future<void> scoreNoBall(MatchModel match, {int batsmanRuns = 0}) async {
    await scoreBall(match, runs: batsmanRuns, extraType: 'no-ball', extraRuns: 1);
  }

  Future<void> scoreLegBye(MatchModel match, {required int runs}) async {
    await scoreBall(match, runs: 0, extraType: 'leg-bye', extraRuns: runs);
  }

  Future<void> scoreBye(MatchModel match, {required int runs}) async {
    await scoreBall(match, runs: 0, extraType: 'bye', extraRuns: runs);
  }

  Future<void> endOver(MatchModel match, String nextBowlerId) async {
    changeBowler(nextBowlerId);
  }

  Future<void> changeInnings(
    MatchModel match, {
    bool enforceFollowOn = false,
    bool isDeclaration = false,
  }) async {
    if (_isLoading) return;
    _isLoading = true;
    notifyListeners();
    try {
      final isTeam1Batting = match.currentBattingTeam == 'team1';
      final isTest = match.matchFormat == 'Test';
      
      _currentStrikerId = null;
      _currentNonStrikerId = null;
      _currentBowlerId = null;
      _lastOverBowlerId = null;
      _undoStack.clear();
      _undoStateStack.clear();

      final currentBattingScore = isTeam1Batting ? match.team1Score : match.team2Score;
      final currentBowlingScore = isTeam1Batting ? match.team2Score : match.team1Score;

      // Base map to hold update payload
      final Map<String, dynamic> updateData = {
        'currentInnings': match.currentInnings + 1,
        'currentOver': 0,
        'currentBall': 0,
        'currentStrikerId': null,
        'currentNonStrikerId': null,
        'currentBowlerId': null,
      };

      if (!isTest) {
        // LIMITED OVERS / SUPER OVER LOGIC
        final newBattingTeam = isTeam1Batting ? 'team2' : 'team1';
        final newBowlingTeam = isTeam1Batting ? 'team1' : 'team2';
        updateData['currentBattingTeam'] = newBattingTeam;
        updateData['bowlingTeam'] = newBowlingTeam;

        if (match.currentInnings == 1 || match.currentInnings == 3) {
          final targetRuns = currentBattingScore.runs + 1;
          updateData['target'] = targetRuns;
        }

        await _dataService.updateMatch(match.id, updateData);
        final teamName = newBattingTeam == 'team1' ? match.team1Name : match.team2Name;
        _commentaryService.speakEvent('Innings change. $teamName to bat.', 0);
      } else {
        // TEST MATCH LOGIC (4 INNINGS) via TestMatchEngine
        TestTransitionResult res;
        if (isDeclaration) {
          res = TestMatchEngine.declareCurrentInnings(match);
          if (!res.matchCompleted && !res.followOnPromptRequired) {
            res = TestMatchEngine.advanceToNextInnings(res.match);
          }
        } else if (match.currentInnings == 2 &&
            !match.followOnDecided &&
            TestMatchEngine.canOfferFollowOnDecision(match)) {
          res = TestMatchEngine.applyFollowOnDecision(
            match,
            enforce: enforceFollowOn,
          );
        } else {
          res = TestMatchEngine.advanceToNextInnings(
            match,
            enforceFollowOnIfEligible: enforceFollowOn,
          );
        }
        await _persistTestTransition(match, res);
      }
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Helper to persist a TestMatchEngine transition cleanly, appending a
  /// system commentary event and finalizing stats if match completed.
  Future<MatchModel> _persistTestTransition(
    MatchModel previousMatch,
    TestTransitionResult res, {
    String? customCommentaryMessage,
  }) async {
    final tm = res.match;
    final msg = customCommentaryMessage ?? res.announcement;
    final updatedBalls = List<BallEvent>.from(tm.ballByBall);
    if (msg != null && msg.isNotEmpty) {
      updatedBalls.add(BallEvent(
        ballNumber: 0,
        overNumber: tm.currentOver,
        battingTeam: 'SYSTEM',
        bowlerId: '',
        bowlerName: '',
        batsmanId: '',
        batsmanName: '',
        runs: 0,
        extraRuns: 0,
        extraType: null,
        wicket: null,
        commentary: msg,
        timestamp: DateTime.now(),
        isLegalBall: false,
        inningsNumber: previousMatch.currentInnings,
        dayNumber: tm.currentDay,
        sessionNumber: tm.currentSession,
        eventType: 'system',
      ));
    }

    if (res.matchCompleted && tm.result != null) {
      final isTeam1 = tm.currentBattingTeam == 'team1';
      await _completeMatch(
        tm.copyWith(ballByBall: updatedBalls),
        tm.result!.winner,
        tm.result!.margin,
        tm.winnerTeamId,
        isTeam1,
        isTeam1 ? tm.team1Score : tm.team2Score,
        isTeam1 ? tm.team2Score : tm.team1Score,
        updatedBalls,
      );
      return tm.copyWith(ballByBall: updatedBalls);
    }

    await _dataService.updateMatch(tm.id, {
      'status': tm.status,
      'currentInnings': tm.currentInnings,
      'currentBattingTeam': tm.currentBattingTeam,
      'bowlingTeam': tm.bowlingTeam,
      'currentOver': tm.currentOver,
      'currentBall': tm.currentBall,
      'currentStrikerId': tm.currentStrikerId,
      'currentNonStrikerId': tm.currentNonStrikerId,
      'currentBowlerId': tm.currentBowlerId,
      'partnerships': tm.partnerships.map((e) => e.toMap()).toList(),
      'target': tm.target,
      'team1Score': tm.team1Score.toMap(),
      'team2Score': tm.team2Score.toMap(),
      'team1FirstInningsScore': tm.team1FirstInningsScore?.toMap(),
      'team2FirstInningsScore': tm.team2FirstInningsScore?.toMap(),
      'currentDay': tm.currentDay,
      'currentSession': tm.currentSession,
      'playState': tm.playState,
      'stumpsDay': tm.stumpsDay,
      'interruptionReason': tm.interruptionReason,
      'followOnEnforced': tm.followOnEnforced,
      'followOnDecided': tm.followOnDecided,
      'followOnDecisionPending': tm.followOnDecisionPending,
      'firstPlayDay': tm.firstPlayDay,
      'testInnings': tm.testInnings.map((e) => e.toMap()).toList(),
      'timelineEvents': tm.timelineEvents.map((e) => e.toMap()).toList(),
      'ballByBall': updatedBalls.map((e) => e.toMap()).toList(),
    });

    if (msg != null && msg.isNotEmpty) {
      _commentaryService.speakEvent(msg, 0);
    }
    return tm.copyWith(ballByBall: updatedBalls);
  }

  /// Declare the active Test innings closed (without fake outs), log declaration,
  /// and automatically advance to next innings or prompt follow-on decision.
  Future<TestTransitionResult?> declareInnings(MatchModel match) async {
    if (_isLoading) return null;
    _isLoading = true;
    notifyListeners();
    try {
      _currentStrikerId = null;
      _currentNonStrikerId = null;
      _currentBowlerId = null;
      _lastOverBowlerId = null;
      _undoStack.clear();
      _undoStateStack.clear();

      var res = TestMatchEngine.declareCurrentInnings(match);
      final declMsg = res.announcement;

      // Advance straight to next innings unless match finished OR follow-on prompt is required
      if (!res.matchCompleted && !res.followOnPromptRequired) {
        final nextRes = TestMatchEngine.advanceToNextInnings(res.match);
        res = TestTransitionResult(
          match: nextRes.match,
          matchCompleted: nextRes.matchCompleted,
          inningsEnded: true,
          followOnPromptRequired: false,
          announcement: declMsg != null && nextRes.announcement != null
              ? '$declMsg. ${nextRes.announcement}'
              : (declMsg ?? nextRes.announcement),
        );
      }

      await _persistTestTransition(match, res, customCommentaryMessage: res.announcement);
      return res;
    } catch (e) {
      _errorMessage = e.toString();
      return null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Confirm irreversible follow-on decision after Innings 2 in a Test match.
  Future<bool> decideFollowOn(MatchModel match, {required bool enforce}) async {
    if (_isLoading) return false;
    _isLoading = true;
    notifyListeners();
    try {
      _currentStrikerId = null;
      _currentNonStrikerId = null;
      _currentBowlerId = null;
      _lastOverBowlerId = null;
      _undoStack.clear();
      _undoStateStack.clear();

      final res = TestMatchEngine.applyFollowOnDecision(match, enforce: enforce);
      await _persistTestTransition(match, res);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Advance from Innings Break to the next Test innings.
  Future<TestTransitionResult?> startNextInnings(
    MatchModel match, {
    bool? enforceFollowOnIfEligible,
  }) async {
    if (_isLoading) return null;
    _isLoading = true;
    notifyListeners();
    try {
      _currentStrikerId = null;
      _currentNonStrikerId = null;
      _currentBowlerId = null;
      _lastOverBowlerId = null;
      _undoStack.clear();
      _undoStateStack.clear();

      final res = TestMatchEngine.advanceToNextInnings(
        match,
        enforceFollowOnIfEligible: enforceFollowOnIfEligible,
      );
      await _persistTestTransition(match, res);
      return res;
    } catch (e) {
      _errorMessage = e.toString();
      return null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Call End Day – Stumps for a Test match, suspending scoring until next day or reopen.
  Future<bool> endDayStumps(MatchModel match) async {
    if (_isLoading) return false;
    _isLoading = true;
    notifyListeners();
    try {
      final updated = TestMatchEngine.endDayStumps(match);
      final latestEvent = updated.timelineEvents.isNotEmpty
          ? updated.timelineEvents.last.description
          : 'Stumps – Day ${match.currentDay}';
      await _persistTestTransition(
        match,
        TestTransitionResult(match: updated, announcement: latestEvent),
      );
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Begin the next scheduled day of a Test match (resets session to Session 1 and resumes play).
  Future<bool> startNextDay(MatchModel match, {int? targetDay}) async {
    if (_isLoading) return false;
    _isLoading = true;
    notifyListeners();
    try {
      final updated = TestMatchEngine.startNextDay(match, targetDay: targetDay);
      final latestEvent = updated.timelineEvents.isNotEmpty
          ? updated.timelineEvents.last.description
          : 'Day ${updated.currentDay} begins';
      await _persistTestTransition(
        match,
        TestTransitionResult(match: updated, announcement: latestEvent),
      );
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Reopen the current day after accidental/early Stumps confirmation.
  Future<bool> reopenDay(MatchModel match, {int? session}) async {
    if (_isLoading) return false;
    _isLoading = true;
    notifyListeners();
    try {
      final updated = TestMatchEngine.reopenDay(match, session: session);
      final latestEvent = updated.timelineEvents.isNotEmpty
          ? updated.timelineEvents.last.description
          : 'Day ${updated.currentDay} reopened';
      await _persistTestTransition(
        match,
        TestTransitionResult(match: updated, announcement: latestEvent),
      );
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Update day/session number or record Lunch, Tea, Drinks, Rain Delay, Bad Light, or Resume Play.
  Future<bool> manageSession(
    MatchModel match, {
    int? dayNumber,
    int? sessionNumber,
    String? playState,
    String? reason,
  }) async {
    if (_isLoading) return false;
    _isLoading = true;
    notifyListeners();
    try {
      final updated = TestMatchEngine.updateSessionState(
        match,
        dayNumber: dayNumber,
        sessionNumber: sessionNumber,
        playState: playState,
        reason: reason,
      );
      final latestEvent = updated.timelineEvents.isNotEmpty
          ? updated.timelineEvents.last.description
          : TestMatchEngine.daySessionLabel(updated);
      await _persistTestTransition(
        match,
        TestTransitionResult(match: updated, announcement: latestEvent),
      );
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Persist player/score updates cleanly through ScoringProvider (never bypassing Test sync).
  Future<bool> persistPlayersAndScores(
    MatchModel match, {
    TeamScore? team1Score,
    TeamScore? team2Score,
    String? strikerId,
    String? nonStrikerId,
    String? bowlerId,
    String? status,
  }) async {
    if (_isLoading) return false;
    _isLoading = true;
    notifyListeners();
    try {
      if (strikerId != null) _currentStrikerId = strikerId;
      if (nonStrikerId != null) _currentNonStrikerId = nonStrikerId;
      if (bowlerId != null) _currentBowlerId = bowlerId;

      final t1 = team1Score ?? match.team1Score;
      final t2 = team2Score ?? match.team2Score;
      final nextMatch = match.copyWith(
        team1Score: t1,
        team2Score: t2,
        currentStrikerId: strikerId ?? _currentStrikerId ?? match.currentStrikerId,
        currentNonStrikerId: nonStrikerId ?? _currentNonStrikerId ?? match.currentNonStrikerId,
        currentBowlerId: bowlerId ?? _currentBowlerId ?? match.currentBowlerId,
        status: status ?? match.status,
      );

      final Map<String, dynamic> payload = {
        'team1Score': t1.toMap(),
        'team2Score': t2.toMap(),
        if (strikerId != null) 'currentStrikerId': strikerId,
        if (nonStrikerId != null) 'currentNonStrikerId': nonStrikerId,
        if (bowlerId != null) 'currentBowlerId': bowlerId,
        if (status != null) 'status': status,
      };

      if (match.matchFormat == 'Test') {
        final synced = TestMatchEngine.syncActiveInningsSnapshot(nextMatch);
        payload['testInnings'] = synced.testInnings.map((e) => e.toMap()).toList();
        payload['team1FirstInningsScore'] = synced.team1FirstInningsScore?.toMap();
        payload['team2FirstInningsScore'] = synced.team2FirstInningsScore?.toMap();
      }

      await _dataService.updateMatch(match.id, payload);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Manually end a match (e.g. Draw, Tie, Conceded, Forfeited, Abandoned, or Winner)
  Future<void> endMatchManually(
    MatchModel match, {
    required String resultType, // 'draw', 'tie', 'abandoned', 'conceded', 'forfeited', 'no_result', 'winner'
    String? winnerTeamId,
    String? customMargin,
  }) async {
    if (_isLoading) return;
    _isLoading = true;
    notifyListeners();

    try {
      if (match.matchFormat == 'Test') {
        final normalizedType = resultType == 'abandoned'
            ? 'no_result'
            : (resultType == 'winner' ? 'won' : resultType);
        final completed = TestMatchEngine.completeWithManualResult(
          match,
          resultType: normalizedType,
          winnerTeamId: winnerTeamId,
          customMargin: customMargin,
        );
        final isTeam1 = completed.currentBattingTeam == 'team1';
        await _completeMatch(
          completed,
          completed.result?.winner ?? 'Match Drawn',
          completed.result?.margin ?? 'Drawn',
          completed.winnerTeamId,
          isTeam1,
          isTeam1 ? completed.team1Score : completed.team2Score,
          isTeam1 ? completed.team2Score : completed.team1Score,
          completed.ballByBall,
        );
        return;
      }

      String winnerTeamName = '';
      String margin = customMargin ?? '';

      if (resultType == 'dls') {
        final matchOvers =
            match.oversPerSide > 0 ? match.oversPerSide.toDouble() : 50.0;
        final team1 = match.team1Score;
        final team2 = match.team2Score;
        final outcome = DlsCalculator.decideChase(
          team1Score: team1.runs,
          matchOvers: matchOvers,
          team1OversPlayed: DlsCalculator.ballsToOvers(team1.legalBalls),
          team1WicketsLost: team1.wickets,
          team2Score: team2.runs,
          team2OversUsed: DlsCalculator.ballsToOvers(team2.legalBalls),
          team2WicketsLost: team2.wickets,
        );
        if (outcome == null) {
          _errorMessage =
              'DLS result is not available yet. Team 2 must face enough overs.';
          return;
        }
        if (outcome.isTie) {
          winnerTeamName = 'Match Tied';
          winnerTeamId = 'tied';
          margin = 'DLS method';
        } else if (outcome.team2Won) {
          winnerTeamName = match.team2Name;
          winnerTeamId = match.team2Id;
          margin =
              '${outcome.wicketsMargin} wicket${outcome.wicketsMargin == 1 ? '' : 's'} (DLS)';
        } else {
          winnerTeamName = match.team1Name;
          winnerTeamId = match.team1Id;
          margin =
              '${outcome.runsMargin} run${outcome.runsMargin == 1 ? '' : 's'} (DLS)';
        }
      } else if (resultType == 'draw') {
        winnerTeamName = 'Match Drawn';
        winnerTeamId = 'drawn';
        margin = 'Draw';
      } else if (resultType == 'tie') {
        winnerTeamName = 'Match Tied';
        winnerTeamId = 'tied';
        margin = '0 runs';
      } else if (resultType == 'abandoned' || resultType == 'no_result') {
        winnerTeamName = 'Match Abandoned';
        winnerTeamId = null;
        margin = 'No Result';
      } else if (resultType == 'winner' ||
          resultType == 'conceded' ||
          resultType == 'forfeited') {
        if (winnerTeamId == match.team1Id) {
          winnerTeamName = match.team1Name;
        } else if (winnerTeamId == match.team2Id) {
          winnerTeamName = match.team2Name;
        }
        if (margin.isEmpty) {
          margin = resultType == 'conceded'
              ? 'Match Conceded'
              : (resultType == 'forfeited'
                  ? 'Match Forfeited'
                  : 'Result by decision');
        }
      }

      final isTeam1Batting = match.currentBattingTeam == 'team1';
      await _completeMatch(
        match,
        winnerTeamName,
        margin,
        winnerTeamId,
        isTeam1Batting,
        isTeam1Batting ? match.team1Score : match.team2Score,
        isTeam1Batting ? match.team2Score : match.team1Score,
        match.ballByBall,
      );
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Helper to check for milestones and return commentary string suffix
  String _checkMilestones(List<BatterStats> batters, String strikerId, int runsScored) {
    if (runsScored == 0) return "";
    
    final batter = batters.firstWhere((b) => b.playerId == strikerId, orElse: () => BatterStats(playerId: '', playerName: ''));
    if (batter.playerId.isEmpty) return "";
    
    // Check if milestone reached THIS ball
    // Previous runs = current - runsScored
    // Wait, batter.runs is already updated. 
    int prevRuns = batter.runs - runsScored;
    
    if (prevRuns < 50 && batter.runs >= 50 && batter.runs < 100) {
      return " \n\n🎉 MAGNIFICENT 50 for ${batter.playerName.toUpperCase()}!";
    } else if (prevRuns < 100 && batter.runs >= 100) {
      return " \n\n🙌 SENSATIONAL CENTURY! 100 up for ${batter.playerName.toUpperCase()}!";
    }
    return "";
  }
  
  // Helper to add system event (like innings break)
  Future<void> _addSystemEvent(
    MatchModel match,
    String message,
    TeamScore team1Score,
    TeamScore team2Score, {
    List<BallEvent>? existingBallByBall,
  }) async {
     
     // We create a "fake" ball event for the commentary feed
     final systemEvent = BallEvent(
        ballNumber: 0,
        overNumber: match.currentOver,
        battingTeam: 'SYSTEM',
        bowlerId: '',
        bowlerName: '',
        batsmanId: '',
        batsmanName: '',
        runs: 0,
        extraRuns: 0,
        extraType: null,
        wicket: null,
        commentary: message,
        timestamp: DateTime.now(),
        isLegalBall: false,
        inningsNumber: match.currentInnings,
        dayNumber: match.matchFormat == 'Test' ? match.currentDay : null,
        sessionNumber: match.matchFormat == 'Test' ? match.currentSession : null,
        eventType: 'system',
     );
     
     final sourceBallByBall = existingBallByBall ?? match.ballByBall;
     final updatedBallByBall = [...sourceBallByBall, systemEvent];
     
     // Update just the ballByBall list roughly
     await _dataService.updateMatch(match.id, {
        'ballByBall': updatedBallByBall.map((e) => e.toMap()).toList(),
     });
     
     // Also update local match model reference if needed, but provider consumers will fetch update
  }

  String _generateCommentary({
    required int overNumber,
    required int ballNumber,
    required String bowlerName,
    required String batsmanName,
    required int runs, 
    required String? extraType, 
    required int extraRuns, 
    required bool isWicket, 
    String? wicketType,
    String? fielderName,
  }) {
    // 1. Build Prefix: "6.5 Bowler to Batsman, "
    final prefix = "$overNumber.$ballNumber $bowlerName to $batsmanName, ";
    
    // 2. Determine Result string
    String result = "";
    
    if (isWicket) {
      String wType = (wicketType ?? 'out').toLowerCase();
      String details = "out";
      
      // Use realistic wicket commentary
      result = _getWicketCommentary(wType, fielderName, batsmanName);
    } else if (extraType != null) {
      if (extraType == 'wide') {
        result = "wide"; 
      } else if (extraType == 'no-ball') {
        result = "no ball";
      } else if (extraType == 'bye') {
         result = "$extraRuns bye${extraRuns > 1 ? 's' : ''}";
      } else if (extraType == 'leg-bye') {
         result = "$extraRuns leg bye${extraRuns > 1 ? 's' : ''}";
      }
    } else {
      // Runs
      if (runs == 0) {
        result = _getRandomCommentary(_dotBallPhrases);
      } else if (runs == 1) {
        result = _getRandomCommentary(_singlePhrases);
      } else if (runs == 2) {
        result = _getRandomCommentary(_twoRunPhrases);
      } else if (runs == 3) {
        result = _getRandomCommentary(_threeRunPhrases);
      } else if (runs == 4) {
        result = _getRandomCommentary(_fourPhrases);
      } else if (runs == 6) {
        result = _getRandomCommentary(_sixPhrases);
      } else {
        result = "$runs runs";
      }
    }

    return "$prefix$result";
  }

  /// Calculate Man of the Match from WINNING TEAM only (or all players on draw/tie)
  String _calculateManOfMatch(MatchModel match, String? winnerTeamId) {
    if (match.matchFormat == 'Test') {
      return TestMatchEngine.calculateManOfMatch(
            match,
            winnerTeamId: winnerTeamId,
          )?.playerName ??
          '';
    }

    if (winnerTeamId == null || winnerTeamId.isEmpty) return '';

    // Identify winning team score
    TeamScore winningTeamScore;
    if (match.team1Id == winnerTeamId) {
      winningTeamScore = match.isSuperOver && match.mainMatchScores != null
          ? match.mainMatchScores!['team1']!
          : match.team1Score;
    } else if (match.team2Id == winnerTeamId) {
      winningTeamScore = match.isSuperOver && match.mainMatchScores != null
          ? match.mainMatchScores!['team2']!
          : match.team2Score;
    } else {
      return ''; // Should not happen
    }

    String bestPlayerName = '';
    double maxPoints = -1;

    // Check Batters
    for (var b in winningTeamScore.batters) {
      double points = (b.runs * 1.0) + (b.fours * 1) + (b.sixes * 2);
      if (points > maxPoints) {
        maxPoints = points;
        bestPlayerName = b.playerName;
      }
    }

    // Check Bowlers (weighted more for impact)
    for (var b in winningTeamScore.bowlers) {
      double points = (b.wickets * 20.0) + (b.maidens * 10);
      if (points > maxPoints) {
        maxPoints = points;
        bestPlayerName = b.playerName;
      }
    }

    return bestPlayerName;
  }

  // --- Realistic Commentary Phrases ---

  String _getRandomCommentary(List<String> phrases) {
    return (List.of(phrases)..shuffle()).first;
  }

  // Dot Ball (0 runs)
  static const List<String> _dotBallPhrases = [
    "no run, solid defensive shot.",
    "no run, driven straight to the fielder.",
    "no run, beaten! That was a ripper.",
    "no run, left alone outside off.",
    "no run, straight to the man at point.",
    "no run, watchful start, respects the good length.",
    "no run, huge appeal for LBW but turned down.",
    "no run, finds the fielder at cover.",
    "no run, nicely bowled, swings away late.",
    "no run, blocked back to the bowler."
  ];

  // Single (1 run)
  static const List<String> _singlePhrases = [
    "1 run, pushed into the gap for a single.",
    "1 run, quick single taken, good running.",
    "1 run, worked away to deep square leg.",
    "1 run, tapped to cover, they scamper through.",
    "1 run, edged but safe, they get a single.",
    "1 run, gentle push to mid-on.",
    "1 run, driven down the ground for one.",
    "1 run, glided down to third man."
  ];

  // Two Runs
  static const List<String> _twoRunPhrases = [
    "2 runs, play it fine, excellent running between the wickets.",
    "2 runs, driven through the covers, they'll come back for two.",
    "2 runs, in the air but safe! Clears the infield.",
    "2 runs, worked into the leg side, easy couple.",
    "2 runs, misfield allows them to come back for the second."
  ];
  
  // Three Runs
  static const List<String> _threeRunPhrases = [
     "3 runs, great shot! The fielder chases it down just inside the rope.",
     "3 runs, superb timing, just stopped before the boundary.",
     "3 runs, long chase for the fielder, good commitment."
  ];

  // Four (4 runs)
  static const List<String> _fourPhrases = [
    "FOUR, glorious cover drive! Textbook stuff.",
    "FOUR, smashed past the bowler! No chance for mid-off.",
    "FOUR, edged but it runs away to the third man boundary!",
    "FOUR, pulled away disdainfully over mid-wicket.",
    "FOUR, elegant flick through square leg.",
    "FOUR, pure timing! Races across the turf.",
    "FOUR, cut away fiercely past point.",
    "FOUR, straight drive! That's as straight as an arrow.",
    "FOUR, finds the gap perfectly.",
    "FOUR, poor delivery, punished."
  ];

  // Six (6 runs)
  static const List<String> _sixPhrases = [
    "SIX, that's gone into orbit! Huge hit.",
    "SIX, massive strike over long-on!",
    "SIX, clean hit, sails comfortably over the ropes.",
    "SIX, pickup shot over square leg! What a beauty.",
    "SIX, out of the stadium! That is enormous.",
    "SIX, straight down the ground, into the sightscreen!",
    "SIX, maximum! He's picked the length early.",
    "SIX, muscle! Power-hitting at its best."
  ];
  
  // Wickets
  String _getWicketCommentary(String? type, String? fielder, String batter) {
     String wType = type == null ? 'out' : normalizeWicketType(type);
     
     if (wType == 'bowled') {
       return "OUT! Bowled him! Cleaned him up with a beauty.";
     } else if (wType.contains('caught')) {
       final pos = _getRandomShotDirection().replaceFirst('to ', 'at ').replaceFirst('through ', 'at ');
       return "OUT! Caught! Up in the air... and taken safely ${fielder != null ? 'by $fielder' : '$pos'}.";
     } else if (wType == 'lbw') {
        return "OUT! LBW! Plumb in front, the finger goes up.";
     } else if (wType.contains('run out')) {
        return "OUT! Run out! A mix-up in the middle.";
     } else if (wType == 'stumped') {
        return "OUT! Stumped! Beaten in flight and the keeper does the rest.";
     }
     return "OUT! $batter has to walk back.";
  }

  String _getRandomShotDirection() {
    const directions = [
      "through covers",
      "to deep mid wicket",
      "over long on",
      "past point",
      "down the ground",
      "through mid-wicket",
      "over square leg",
      "towards third man",
      "through extra cover",
      "over long off",
      "to deep extra cover",
      "past short fine leg"
    ];
    // Simple random pick
    return (List.of(directions)..shuffle()).first;
  }
  
  void _playCommentary(
    int runs, 
    String? extraType, 
    int extraRuns, 
    bool isWicket, {
    String? wicketType,
    String? fielderName,
  }) {
    if (isWicket) {
      final type = wicketType ?? 'wicket';
      _commentaryService.speakEvent(fielderName != null ? '$type by $fielderName' : type, 0);
    } else if (runs == 4 && extraType == null) {
      _commentaryService.speakEvent('four', 4);
    } else if (runs == 6 && extraType == null) {
      _commentaryService.speakEvent('six', 6);
    } else if (extraType == 'wide') {
      _commentaryService.speakEvent('wide', extraRuns);
    } else if (extraType == 'no-ball') {
      _commentaryService.speakEvent('No ball', extraRuns);
    }
  }
  
  /// Set current players on crease and bowling
  /// Optionally resolves and links temporary IDs to real users for live match visibility
  Future<void> setCurrentPlayers({
    String? strikerId,
    String? strikerName,
    String? nonStrikerId,
    String? nonStrikerName,
    String? bowlerId,
    String? bowlerName,
    String? matchId,
  }) async {
    if (strikerId != null) {
      _currentStrikerId = strikerId;
      if (matchId != null && strikerName != null) {
        _resolveAndLink(matchId, strikerId, strikerName);
      }
    }
    
    if (nonStrikerId != null) {
      _currentNonStrikerId = nonStrikerId;
      if (matchId != null && nonStrikerName != null) {
        _resolveAndLink(matchId, nonStrikerId, nonStrikerName);
      }
    }
    
    if (bowlerId != null) {
      _currentBowlerId = bowlerId;
      if (matchId != null && bowlerName != null) {
        _resolveAndLink(matchId, bowlerId, bowlerName);
      }
    }
    
    notifyListeners();
  }

  /// Internal helper to resolve and link a player without blocking the UI
  void _resolveAndLink(String matchId, String playerId, String playerName) {
    try {
      _dataService.resolveAndLinkPlayerToMatch(matchId, playerId, playerName).then((resolvedId) {
        if (resolvedId != null && resolvedId != playerId) {
          if (_currentStrikerId == playerId) _currentStrikerId = resolvedId;
          if (_currentNonStrikerId == playerId) _currentNonStrikerId = resolvedId;
          if (_currentBowlerId == playerId) _currentBowlerId = resolvedId;
          notifyListeners();
        }
      });
    } catch (_) {
      // Safe fallback when called in isolated widget tests without initialized Firebase
    }
  }
  
  /// Swap striker and non-striker
  void _swapStrike() {
    final temp = _currentStrikerId;
    _currentStrikerId = _currentNonStrikerId;
    _currentNonStrikerId = temp;
  }
  
  /// Manually swap strike
  void swapStrike() {
    _swapStrike();
    notifyListeners();
  }
  
  /// Change bowler
  /// Optionally resolves and links temporary IDs to real users
  void changeBowler(String newBowlerId, {String? bowlerName, String? matchId}) {
    _lastOverBowlerId = _currentBowlerId;
    _currentBowlerId = newBowlerId;
    
    if (matchId != null && bowlerName != null) {
      _resolveAndLink(matchId, newBowlerId, bowlerName);
    }
    
    notifyListeners();
  }

  void toggleCommentary(bool enable) {
    _commentaryService.toggle(enable);
    notifyListeners();
  }
  
  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }
  
  /// Update tournament data when a match completes
  /// - Updates fixture status to 'completed'
  /// - Updates points table with wins/losses/NRR
  Future<void> _updateTournamentOnMatchComplete(
    MatchModel match,
    String? winnerTeamId,
    TeamScore team1FinalScore,
    TeamScore team2FinalScore,
  ) async {
    try {
      debugPrint('📊 Updating tournament ${match.tournamentId} after match ${match.id} completed');
      
      // Fetch the tournament
      final tournament = await _dataService.getTournament(match.tournamentId!);
      if (tournament == null) {
        debugPrint('❌ Tournament not found: ${match.tournamentId}');
        return;
      }
      
      // 1. Update fixture status and scores, then advance knockout winners
      final isTestMatch = match.matchFormat == 'Test';
      final rawUpdatedFixtures = tournament.fixtures.map((fixture) {
        final directMatch = fixture.matchId == match.id;
        final unlinkedPairMatch =
            (fixture.matchId == null || fixture.matchId!.isEmpty) &&
                fixture.status.toLowerCase() != 'completed' &&
                ((fixture.team1Id == match.team1Id &&
                        fixture.team2Id == match.team2Id) ||
                    (fixture.team1Id == match.team2Id &&
                        fixture.team2Id == match.team1Id));
        if (directMatch || unlinkedPairMatch) {
          String formatScore(TeamScore score) {
            return '${score.runs}/${score.wickets} (${score.overs.toStringAsFixed(1)})';
          }

          return fixture.copyWith(
            matchId: match.id,
            status: 'completed',
            winnerId: winnerTeamId,
            team1Score: isTestMatch
                ? TestMatchEngine.groupedTeamScoreDisplay(match, 'team1')
                : formatScore(team1FinalScore),
            team2Score: isTestMatch
                ? TestMatchEngine.groupedTeamScoreDisplay(match, 'team2')
                : formatScore(team2FinalScore),
          );
        }
        return fixture;
      }).toList();
      final updatedFixtures =
          TournamentFixtureEngine.resolveKnockoutProgression(
        rawUpdatedFixtures,
        liveMatchesById: {match.id: match},
        pointsTable: tournament.pointsTable,
      );

      // Prepare flattened per-match player aggregates (handles multi-innings Test matches cleanly)
      final Map<String, ({BatterStats stats, String teamId, String teamName})> aggregatedBatters = {};
      final Map<String, ({BowlerStats stats, String teamId, String teamName})> aggregatedBowlers = {};
      final List<({BowlerStats stats, String teamId, String teamName})> bestSpellCandidates = [];

      void collectBatter(BatterStats b, String tId, String tName) {
        if (b.playerId.isEmpty || b.playerId.startsWith('p_')) return;
        final prev = aggregatedBatters[b.playerId];
        aggregatedBatters[b.playerId] = (
          teamId: tId,
          teamName: tName,
          stats: prev == null
              ? b
              : prev.stats.copyWith(
                  runs: prev.stats.runs + b.runs,
                  balls: prev.stats.balls + b.balls,
                  fours: prev.stats.fours + b.fours,
                  sixes: prev.stats.sixes + b.sixes,
                ),
        );
      }

      void collectBowler(BowlerStats bw, String tId, String tName) {
        if (bw.playerId.isEmpty || bw.playerId.startsWith('p_')) return;
        bestSpellCandidates.add((stats: bw, teamId: tId, teamName: tName));
        final prev = aggregatedBowlers[bw.playerId];
        if (prev == null) {
          aggregatedBowlers[bw.playerId] = (stats: bw, teamId: tId, teamName: tName);
        } else {
          final totalBalls = _oversToBalls(prev.stats.overs.toDouble()) +
              prev.stats.balls +
              _oversToBalls(bw.overs.toDouble()) +
              bw.balls;
          aggregatedBowlers[bw.playerId] = (
            teamId: tId,
            teamName: tName,
            stats: prev.stats.copyWith(
              overs: totalBalls ~/ 6,
              balls: totalBalls % 6,
              maidens: prev.stats.maidens + bw.maidens,
              runs: prev.stats.runs + bw.runs,
              wickets: prev.stats.wickets + bw.wickets,
              wides: prev.stats.wides + bw.wides,
              noBalls: prev.stats.noBalls + bw.noBalls,
            ),
          );
        }
      }

      if (isTestMatch) {
        for (final inn in TestMatchEngine.resolveInnings(match)) {
          for (final b in inn.score.batters) {
            collectBatter(b, inn.teamId, inn.teamName);
          }
          final bowlTeamId = inn.teamKey == 'team1' ? match.team2Id : match.team1Id;
          final bowlTeamName = inn.teamKey == 'team1' ? match.team2Name : match.team1Name;
          for (final bw in inn.bowlers) {
            collectBowler(bw, bowlTeamId, bowlTeamName);
          }
        }
      } else {
        for (final b in team1FinalScore.batters) {
          collectBatter(b, match.team1Id, match.team1Name);
        }
        for (final b in team2FinalScore.batters) {
          collectBatter(b, match.team2Id, match.team2Name);
        }
        for (final bw in team2FinalScore.bowlers) {
          collectBowler(bw, match.team2Id, match.team2Name);
        }
        for (final bw in team1FinalScore.bowlers) {
          collectBowler(bw, match.team1Id, match.team1Name);
        }
      }

      List<TournamentLeaderboardEntry> updateRunOrWicketLeaderboard(
        List<TournamentLeaderboardEntry> existing, {
        required bool isRuns,
      }) {
        final leaderboard = {for (final e in existing) e.playerId: e};
        if (isRuns) {
          for (final entry in aggregatedBatters.values) {
            final current = leaderboard[entry.stats.playerId];
            leaderboard[entry.stats.playerId] = TournamentLeaderboardEntry(
              playerId: entry.stats.playerId,
              playerName: entry.stats.playerName,
              teamId: entry.teamId,
              teamName: entry.teamName,
              value: (current?.value ?? 0) + entry.stats.runs,
              matches: (current?.matches ?? 0) + 1,
            );
          }
        } else {
          for (final entry in aggregatedBowlers.values) {
            final current = leaderboard[entry.stats.playerId];
            leaderboard[entry.stats.playerId] = TournamentLeaderboardEntry(
              playerId: entry.stats.playerId,
              playerName: entry.stats.playerName,
              teamId: entry.teamId,
              teamName: entry.teamName,
              value: (current?.value ?? 0) + entry.stats.wickets,
              matches: (current?.matches ?? 0) + 1,
            );
          }
        }
        final sorted = leaderboard.values.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        return sorted.take(10).toList();
      }

      List<TournamentLeaderboardEntry> updateBoundaryLeaderboard(
        List<TournamentLeaderboardEntry> existing,
        int Function(BatterStats) statExtractor,
      ) {
        final leaderboard = {for (final e in existing) e.playerId: e};
        for (final entry in aggregatedBatters.values) {
          final val = statExtractor(entry.stats);
          if (val == 0) continue;
          final current = leaderboard[entry.stats.playerId];
          leaderboard[entry.stats.playerId] = TournamentLeaderboardEntry(
            playerId: entry.stats.playerId,
            playerName: entry.stats.playerName,
            teamId: entry.teamId,
            teamName: entry.teamName,
            value: (current?.value ?? 0) + val,
            matches: (current?.matches ?? 0) + 1,
          );
        }
        final sorted = leaderboard.values.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        return sorted.take(10).toList();
      }

      List<TournamentLeaderboardEntry> updateEconomy(
        List<TournamentLeaderboardEntry> existing,
      ) {
        final leaderboard = {for (final e in existing) e.playerId: e};
        for (final entry in aggregatedBowlers.values) {
          final bw = entry.stats;
          final currentBalls = (bw.overs * 6) + bw.balls;
          if (currentBalls < 12) continue;
          final current = leaderboard[bw.playerId];
          final totalRuns = (current?.value ?? 0) + bw.runs;
          final totalBalls = (current?.matches ?? 0) + currentBalls;
          final economy = totalRuns / (totalBalls / 6.0);
          leaderboard[bw.playerId] = TournamentLeaderboardEntry(
            playerId: bw.playerId,
            playerName: bw.playerName,
            teamId: entry.teamId,
            teamName: entry.teamName,
            value: totalRuns,
            matches: totalBalls,
            average: economy,
          );
        }
        final sorted = leaderboard.values.toList()
          ..sort((a, b) => a.average.compareTo(b.average));
        return sorted.take(10).toList();
      }

      List<TournamentLeaderboardEntry> updateBestBowling(
        List<TournamentLeaderboardEntry> existing,
      ) {
        final bestSpells = {for (final e in existing) e.playerId: e};
        for (final entry in bestSpellCandidates) {
          final bw = entry.stats;
          if (bw.wickets == 0) continue;
          final currentBest = bestSpells[bw.playerId];
          final bool isBetter = currentBest == null ||
              bw.wickets > currentBest.value ||
              (bw.wickets == currentBest.value && bw.runs < currentBest.matches);
          if (isBetter) {
            bestSpells[bw.playerId] = TournamentLeaderboardEntry(
              playerId: bw.playerId,
              playerName: bw.playerName,
              teamId: entry.teamId,
              teamName: entry.teamName,
              value: bw.wickets,
              matches: bw.runs,
              description: '${bw.wickets}/${bw.runs} (${bw.oversDisplay})',
            );
          }
        }
        final sorted = bestSpells.values.toList()
          ..sort((a, b) {
            final wc = b.value.compareTo(a.value);
            return wc != 0 ? wc : a.matches.compareTo(b.matches);
          });
        return sorted.take(10).toList();
      }

      // 2. Update leaderboards
      final updatedRunScorers =
          updateRunOrWicketLeaderboard(tournament.topRunScorers, isRuns: true);
      final updatedWicketTakers =
          updateRunOrWicketLeaderboard(tournament.topWicketTakers, isRuns: false);
      final updatedSixHitters =
          updateBoundaryLeaderboard(tournament.topSixHitters, (b) => b.sixes);
      final updatedFourHitters =
          updateBoundaryLeaderboard(tournament.topFourHitters, (b) => b.fours);
      final updatedBestEconomy = updateEconomy(tournament.bestEconomy);
      final updatedBestBowlingFigures =
          updateBestBowling(tournament.bestBowlingFigures);
      
      // 3. Save to Firebase (Fixtures & Leaderboard)
      await _dataService.updateTournament(tournament.id, {
        'fixtures': updatedFixtures.map((f) => f.toMap()).toList(),
        'topRunScorers': updatedRunScorers.map((e) => e.toMap()).toList(),
        'topWicketTakers': updatedWicketTakers.map((e) => e.toMap()).toList(),
        'topSixHitters': updatedSixHitters.map((e) => e.toMap()).toList(),
        'topFourHitters': updatedFourHitters.map((e) => e.toMap()).toList(),
        'bestEconomy': updatedBestEconomy.map((e) => e.toMap()).toList(),
        'bestBowlingFigures': updatedBestBowlingFigures.map((e) => e.toMap()).toList(),
      });
      
      // 4. Update Points Table (Recalculate entirely for accuracy)
      await _dataService.updateTournamentStandings(tournament.id);
      
      debugPrint('✅ Tournament ${tournament.name} updated successfully');
    } catch (e) {
      debugPrint('❌ Error updating tournament: $e');
    }
  }
  
  /// Convert overs (e.g., 19.4) to total balls
  int _oversToBalls(double overs) {
    int completeOvers = overs.floor();
    int extraBalls = ((overs - completeOvers) * 10).round();
    return (completeOvers * 6) + extraBalls;
  }

  @override
  void dispose() {
    _socketService.dispose();
    super.dispose();
  }
}
