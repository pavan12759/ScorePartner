import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/constants/app_constants.dart';
import 'package:scorepatner/core/utils/deep_link_parser.dart';

void main() {
  test('parses match deep links for both path and hash URLs', () {
    final pathTarget = parseDeepLinkUri(
      Uri.parse('https://scorepartner.in/match/intu2z2EDXjLnRzBRgqq'),
    );
    expect(pathTarget?.type, DeepLinkType.match);
    expect(pathTarget?.id, 'intu2z2EDXjLnRzBRgqq');

    final hashTarget = parseDeepLinkUri(
      Uri.parse('https://score-partner.vercel.app/#/match/intu2z2EDXjLnRzBRgqq'),
    );
    expect(hashTarget?.type, DeepLinkType.match);
    expect(hashTarget?.id, 'intu2z2EDXjLnRzBRgqq');
  });

  test('parses tournament and invite deep links', () {
    final tourTarget = parseDeepLinkUri(Uri.parse('/tournament/t123'));
    expect(tourTarget?.type, DeepLinkType.tournament);
    expect(tourTarget?.id, 't123');

    final teamInvite = parseDeepLinkUri(
      Uri.parse('/join/team/team1?invite=tok99'),
    );
    expect(teamInvite?.type, DeepLinkType.teamInvite);
    expect(teamInvite?.id, 'team1');
    expect(teamInvite?.inviteToken, 'tok99');

    final missingToken = parseDeepLinkUri(Uri.parse('/join/team/team1'));
    expect(missingToken, isNull);
  });

  test('builds consistent share URLs from AppConstants.webBaseUrl', () {
    expect(
      AppConstants.matchUrl('intu2z2EDXjLnRzBRgqq'),
      '${AppConstants.webBaseUrl}/match/intu2z2EDXjLnRzBRgqq',
    );
  });
}
