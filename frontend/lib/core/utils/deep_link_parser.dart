enum DeepLinkType { match, team, tournament, player, teamInvite, tournamentInvite }

class DeepLinkTarget {
  final DeepLinkType type;
  final String id;
  final String inviteToken;

  const DeepLinkTarget({
    required this.type,
    required this.id,
    this.inviteToken = '',
  });
}

/// Extracts a team SPT ID (or raw ID) from either a plain ID (`SPT12345678`)
/// or a team QR URL (`https://.../team/SPT12345678`).
String extractTeamSptId(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final uri = Uri.tryParse(trimmed);
  if (uri != null && (uri.hasScheme || trimmed.contains('/'))) {
    final target = parseDeepLinkUri(uri);
    if (target != null && target.type == DeepLinkType.team) {
      return target.id.toUpperCase();
    }
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.isNotEmpty) {
      return segments.last.toUpperCase();
    }
  }
  return trimmed.toUpperCase();
}

/// Extracts a player SPP ID (or raw ID) from either a plain ID (`SPP12345678`)
/// or a player profile URL (`https://.../player/SPP12345678`).
String extractPlayerSppId(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final uri = Uri.tryParse(trimmed);
  if (uri != null && (uri.hasScheme || trimmed.contains('/'))) {
    final target = parseDeepLinkUri(uri);
    if (target != null && target.type == DeepLinkType.player) {
      return target.id;
    }
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.isNotEmpty) {
      return segments.last;
    }
  }
  return trimmed;
}

/// Parses path-style (`/match/<id>`) or hash-style (`/#/match/<id>`) URLs.
DeepLinkTarget? parseDeepLinkUri(Uri uri) {
  var effectiveUri = uri;
  if (effectiveUri.pathSegments.isEmpty && effectiveUri.fragment.isNotEmpty) {
    final frag = effectiveUri.fragment.startsWith('/')
        ? effectiveUri.fragment
        : '/${effectiveUri.fragment}';
    final parsedFrag = Uri.tryParse(frag);
    if (parsedFrag == null) return null;
    effectiveUri = parsedFrag;
  }

  final rawSegments = effectiveUri.pathSegments.where((s) => s.isNotEmpty).toList();
  // Support custom scheme links like scorepartner://tournament/<id> where "tournament" is the host
  final segments = (effectiveUri.scheme == 'scorepartner' && effectiveUri.host.isNotEmpty)
      ? [effectiveUri.host, ...rawSegments]
      : rawSegments;
  if (segments.length >= 2 && segments[0] == 'match') {
    return DeepLinkTarget(type: DeepLinkType.match, id: segments[1]);
  }
  if (segments.length >= 2 && segments[0] == 'team') {
    return DeepLinkTarget(type: DeepLinkType.team, id: segments[1]);
  }
  if (segments.length >= 2 && segments[0] == 'tournament') {
    return DeepLinkTarget(type: DeepLinkType.tournament, id: segments[1]);
  }
  if (segments.length >= 2 && segments[0] == 'player') {
    return DeepLinkTarget(type: DeepLinkType.player, id: segments[1]);
  }
  if (segments.length >= 3 && segments[0] == 'join') {
    final token = effectiveUri.queryParameters['invite'] ?? '';
    if (token.isEmpty) return null;
    if (segments[1] == 'team') {
      return DeepLinkTarget(
        type: DeepLinkType.teamInvite,
        id: segments[2],
        inviteToken: token,
      );
    }
    if (segments[1] == 'tournament') {
      return DeepLinkTarget(
        type: DeepLinkType.tournamentInvite,
        id: segments[2],
        inviteToken: token,
      );
    }
  }
  return null;
}
