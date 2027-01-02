import 'dart:async';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:firebase_auth/firebase_auth.dart';
import '../models/match_model.dart';
import '../../core/constants/app_constants.dart';
import 'api_service.dart';

/// Service for real-time match updates using Socket.io
class SocketService {
  static final SocketService _instance = SocketService._internal();
  
  factory SocketService() => _instance;
  
  SocketService._internal();
  
  IO.Socket? _socket;
  bool _isConnected = false;
  String? _currentMatchId;
  
  // Stream controllers for different events
  final _matchUpdateController = StreamController<MatchModel>.broadcast();
  final _ballEventController = StreamController<BallEvent>.broadcast();
  final _viewerCountController = StreamController<Map<String, dynamic>>.broadcast();
  final _connectionStatusController = StreamController<bool>.broadcast();
  
  // Getters for streams
  Stream<MatchModel> get matchUpdates => _matchUpdateController.stream;
  Stream<BallEvent> get ballEvents => _ballEventController.stream;
  Stream<Map<String, dynamic>> get viewerCountUpdates => _viewerCountController.stream;
  Stream<bool> get connectionStatus => _connectionStatusController.stream;
  bool get isConnected => _isConnected;
  
  /// Initialize socket connection to backend
  /// ✅ Security: Now sends auth token on connection (required by backend)
  void connect({String? serverUrl}) async {
    if (_socket != null && _isConnected) {
      return; // Already connected
    }
    
    final effectiveUrl = serverUrl ??
        (ApiService.instance.isUsingProdBackend
            ? AppConstants.prodSocketUrl
            : AppConstants.socketServerUrl);

    // Disconnect existing socket if any
    if (_socket != null) {
      _socket!.dispose();
      _socket = null;
    }
    
    // ✅ Get the current user's auth token for Socket.io authentication
    String? authToken;
    try {
      authToken = await FirebaseAuth.instance.currentUser?.getIdToken();
    } catch (e) {
      print('⚠️ Could not get auth token for socket: $e');
    }
    
    print('🔌 Attempting to connect to socket at: $effectiveUrl');
    
    _socket = IO.io(effectiveUrl, <String, dynamic>{
      'transports': ['websocket'],
      'autoConnect': true,
      if (authToken != null) 'auth': {'token': authToken},
      if (authToken != null) 'query': {'token': authToken},
    });

    _socket!.onConnect((_) {
      print('🔌 Socket connected successfully');
      _isConnected = true;
      _connectionStatusController.add(true);
      
      // Rejoin match room if was watching a match
      if (_currentMatchId != null) {
        joinMatch(_currentMatchId!);
      }
    });
    
    _socket!.onDisconnect((_) {
      print('🔌 Socket disconnected');
      _isConnected = false;
      _connectionStatusController.add(false);
    });
    
    _socket!.onConnectError((error) {
      print('❌ Socket connection error: $error');
      _isConnected = false;
      _connectionStatusController.add(false);
    });
    
    _socket!.onReconnect((_) {
      print('🔄 Socket reconnected');
      _isConnected = true;
      _connectionStatusController.add(true);
    });
    
    // Listen for match updates
    _socket!.on('match-update', (data) {
      print('📡 Match update received');
      try {
        final match = MatchModel.fromMap(data as Map<String, dynamic>);
        _matchUpdateController.add(match);
      } catch (e) {
        print('Error parsing match update: $e');
      }
    });
    
    // Listen for ball events
    _socket!.on('ball-event', (data) {
      print('🏏 Ball event received');
      try {
        final eventData = data as Map<String, dynamic>;
        if (eventData['ballEvent'] != null) {
          final ballEvent = BallEvent.fromMap(eventData['ballEvent']);
          _ballEventController.add(ballEvent);
        }
        if (eventData['match'] != null) {
          final match = MatchModel.fromMap(eventData['match']);
          _matchUpdateController.add(match);
        }
      } catch (e) {
        print('Error parsing ball event: $e');
      }
    });
    
    // Listen for match completion
    _socket!.on('match-completed', (data) {
      print('🏆 Match completed');
      try {
        final match = MatchModel.fromMap(data as Map<String, dynamic>);
        _matchUpdateController.add(match);
      } catch (e) {
        print('Error parsing match completed: $e');
      }
    });
    
    // Listen for innings change
    _socket!.on('innings-change', (data) {
      print('🔄 Innings changed');
      try {
        final match = MatchModel.fromMap(data as Map<String, dynamic>);
        _matchUpdateController.add(match);
      } catch (e) {
        print('Error parsing innings change: $e');
      }
    });

    // Listen for real-time viewer count updates
    _socket!.on('viewer-count', (data) {
      try {
        if (data is Map) {
          _viewerCountController.add(Map<String, dynamic>.from(data));
        }
      } catch (e) {
        print('Error parsing viewer count: $e');
      }
    });
  }
  
  /// Join a match room to receive live updates
  void joinMatch(String matchId) {
    if (_socket == null) {
      _currentMatchId = matchId;
      connect();
      return;
    }
    if (!_isConnected) {
      print('⚠️ Socket not connected yet, queueing room join for $matchId');
      _currentMatchId = matchId;
      return;
    }
    if (_currentMatchId == matchId) {
      return;
    }
    if (_currentMatchId != null && _currentMatchId != matchId) {
      leaveMatch(_currentMatchId!);
    }
    
    _currentMatchId = matchId;
    _socket!.emit('join-match', matchId);
    print('📺 Joined match room: $matchId');
  }
  
  /// Leave a match room
  void leaveMatch(String matchId) {
    if (_socket == null) return;
    
    _socket!.emit('leave-match', matchId);
    print('👋 Left match room: $matchId');
    
    if (_currentMatchId == matchId) {
      _currentMatchId = null;
    }
  }
  
  /// Emit a ball event to server
  void emitBallEvent(String matchId, BallEvent ballEvent) {
    if (_socket == null || !_isConnected) {
      print('⚠️ Socket not connected, cannot emit ball event');
      return;
    }
    
    _socket!.emit('score-ball', {
      'matchId': matchId,
      'ballEvent': ballEvent.toMap(),
    });
  }
  
  /// Emit match sync request so server refreshes cache & notifies watchers
  void emitMatchSync(String matchId) {
    if (_socket == null || !_isConnected || matchId.isEmpty) return;
    _socket!.emit('sync-match', {'matchId': matchId});
  }

  /// Emit innings change
  void emitInningsChange(String matchId, int newInnings, int target) {
    if (_socket == null || !_isConnected) return;
    
    _socket!.emit('change-innings', {
      'matchId': matchId,
      'newInnings': newInnings,
      'target': target,
    });
  }
  
  /// Emit match complete
  void emitMatchComplete(String matchId, MatchResult result) {
    if (_socket == null || !_isConnected) return;
    
    _socket!.emit('complete-match', {
      'matchId': matchId,
      'result': result.toMap(),
    });
  }
  
  /// Disconnect socket
  void disconnect() {
    if (_currentMatchId != null) {
      leaveMatch(_currentMatchId!);
    }
    _socket?.disconnect();
    _socket = null;
    _isConnected = false;
    _currentMatchId = null;
  }
  
  /// Dispose socket connection (streams remain open since it's a singleton)
  void dispose() {
    disconnect();
  }
}
