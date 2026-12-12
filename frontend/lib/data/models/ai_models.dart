/// AI Models for ScorePartner AI Chat
library;

import 'package:uuid/uuid.dart';

// Placeholder tournament model - will be replaced when tournament_model.dart exists
class TournamentModel {
  final String id;
  final String name;
  final String status;
  final DateTime? startDate;
  final DateTime? endDate;

  TournamentModel({
    required this.id,
    required this.name,
    required this.status,
    this.startDate,
    this.endDate,
  });

  factory TournamentModel.fromJson(Map<String, dynamic> json) {
    return TournamentModel(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      status: json['status'] ?? '',
      startDate: json['startDate'] != null ? DateTime.parse(json['startDate']) : null,
      endDate: json['endDate'] != null ? DateTime.parse(json['endDate']) : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'status': status,
    'startDate': startDate?.toIso8601String(),
    'endDate': endDate?.toIso8601String(),
  };
}

/// AI Response from the AI service
class AIResponse {
  final String message;
  final List<AIEntity> entities;
  final List<AIAction> actions;
  final bool isLoading;
  final String? error;
  final String? loadingId;

  AIResponse({
    required this.message,
    required this.entities,
    required this.actions,
    this.isLoading = false,
    this.error,
    this.loadingId,
  });

  factory AIResponse.fromJson(Map<String, dynamic> json) {
    var entitiesList = (json['entities'] as List<dynamic>?)
        ?.map((e) => AIEntity.fromJson(e as Map<String, dynamic>))
        .toList() ??
        [];

    var actionsList = (json['actions'] as List<dynamic>?)
        ?.map((a) => AIAction.fromJson(a as Map<String, dynamic>))
        .toList() ??
        [];

    return AIResponse(
      message: json['message'] ?? '',
      entities: entitiesList,
      actions: actionsList,
      isLoading: json['isLoading'] as bool? ?? false,
      error: json['error'] as String?,
      loadingId: json['loadingId'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'message': message,
    'entities': entities.map((e) => e.toJson()).toList(),
    'actions': actions.map((a) => a.toJson()).toList(),
    'isLoading': isLoading,
    'error': error,
    'loadingId': loadingId,
  };
}

/// AI Message in the chat
class AIMessage {
  final String id;
  final String role; // 'user' or 'assistant'
  final String content;
  final DateTime timestamp;
  final bool isLoading;
  final String? error;
  final List<AIEntity>? entities;
  final List<AIAction>? actions;

  AIMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.timestamp,
    this.isLoading = false,
    this.error,
    this.entities,
    this.actions,
  });

  factory AIMessage.fromJson(Map<String, dynamic> json) {
    DateTime? timestamp;
    try {
      if (json['timestamp'] != null) {
        timestamp = DateTime.parse(json['timestamp']);
      } else {
        timestamp = DateTime.now();
      }
    } catch (_) {
      timestamp = DateTime.now();
    }

    return AIMessage(
      id: json['id'] ?? const Uuid().v4().toString(),
      role: json['role'] ?? 'user',
      content: json['content'] ?? '',
      timestamp: timestamp,
      isLoading: json['isLoading'] as bool? ?? false,
      error: json['error'] as String?,
      entities: (json['entities'] as List<dynamic>?)
          ?.map((e) => AIEntity.fromJson(e as Map<String, dynamic>))
          .toList(),
      actions: (json['actions'] as List<dynamic>?)
          ?.map((a) => AIAction.fromJson(a as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'role': role,
    'content': content,
    'timestamp': timestamp.toIso8601String(),
    'isLoading': isLoading,
    'error': error,
    'entities': entities?.map((e) => e.toJson()).toList(),
    'actions': actions?.map((a) => a.toJson()).toList(),
  };

  /// Whether this message is from the user
  bool get isUser => role == 'user';

  /// Whether this message is from the assistant
  bool get isAssistant => role == 'assistant';

  /// Whether this message has entities (matches, players, teams, etc.)
  bool get hasEntities => entities != null && entities!.isNotEmpty;
}

/// AI Entity mentioned in messages (match, player, team, tournament, news)
class AIEntity {
  final String id;
  final String type; // 'match', 'player', 'team', 'tournament', 'news'
  final String title;
  final Map<String, dynamic> data; // Additional data from the entity
  final String? subtitle;

  AIEntity({
    required this.id,
    required this.type,
    required this.title,
    required this.data,
    this.subtitle,
  });

  factory AIEntity.fromJson(Map<String, dynamic> json) {
    var dataMap = json['data'] as Map<String, dynamic>? ?? {};

    return AIEntity(
      id: json['id'] ?? '',
      type: json['type'] ?? 'match',
      title: json['title'] ?? '',
      data: dataMap,
      subtitle: json['subtitle'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'title': title,
    'data': data,
    'subtitle': subtitle,
  };
}

/// AI Action that can be taken on an entity
class AIAction {
  final String type; // 'open_match', 'open_player', 'open_team', 'open_tournament', 'open_news'
  final String entityId;
  final String label;

  AIAction({
    required this.type,
    required this.entityId,
    this.label = '',
  });

  factory AIAction.fromJson(Map<String, dynamic> json) {
    return AIAction(
      type: json['type'] ?? 'open_match',
      entityId: json['entityId'] ?? '',
      label: json['label'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'entityId': entityId,
    'label': label,
  };
}

/// Cricket news article
class NewsArticle {
  final String id;
  final String title;
  final String summary;
  final String source;
  final String url;
  final String publishedAt; // ISO 8601 date string
  final String? imageUrl;
  final String? content;
  final String? author;

  NewsArticle({
    required this.id,
    required this.title,
    required this.summary,
    required this.source,
    this.url = '',
    required this.publishedAt,
    this.imageUrl,
    this.content,
    this.author,
  });

  bool get isUnavailablePlaceholder =>
      url.isEmpty &&
      source == 'ScorePartner' &&
      (title == 'Cricket News Unavailable' ||
          title == 'Unable to fetch cricket news');

  factory NewsArticle.fromJson(Map<String, dynamic> json) {
    final url = (json['url'] as String? ?? '').trim();
    return NewsArticle(
      id: (json['id'] as String?)?.isNotEmpty == true
          ? json['id'] as String
          : (url.isNotEmpty ? url : const Uuid().v4().toString()),
      title: json['title'] ?? '',
      summary: json['summary'] ?? '',
      source: json['source'] ?? 'Unknown',
      url: url,
      publishedAt: json['publishedAt'] ?? '',
      imageUrl: json['imageUrl'] as String?,
      content: json['content'] as String?,
      author: json['author'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'summary': summary,
    'source': source,
    'url': url,
    'publishedAt': publishedAt,
    'imageUrl': imageUrl,
    'content': content,
    'author': author,
  };
}