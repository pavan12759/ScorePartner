enum DeepLinkType { match, tournament, teamInvite, tournamentInvite }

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

/// Parses path-style (`/match/<id>`) or hash-style (`/#/match/<id>`) URLs.
DeepLinkTarget? parseDeepLinkUri(Uri uri) {
  var effectiveUri = uri;
  if (effectiveUri.pathSegments.isEmpty && effectiveUri.fragment.isNotEmpty) {
    final frag = effectiveUri.fragment.startsWith('/')
        ? effectiveUri.fragment
        : '/${effectiveUri.fragment}';
    effectiveUri = Uri.parse(frag);
  }

  final segments = effectiveUri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.length >= 2 && segments[0] == 'match') {
    return DeepLinkTarget(type: DeepLinkType.match, id: segments[1]);
  }
  if (segments.length >= 2 && segments[0] == 'tournament') {
    return DeepLinkTarget(type: DeepLinkType.tournament, id: segments[1]);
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
