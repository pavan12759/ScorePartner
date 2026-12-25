import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/constants/app_constants.dart';
import 'package:scorepatner/core/utils/deep_link_parser.dart';

void main() {
  test('parses match and team deep links for both path and hash URLs', () {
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

    final teamTarget = parseDeepLinkUri(
      Uri.parse('https://score-partner.vercel.app/team/SPT12345678'),
    );
    expect(teamTarget?.type, DeepLinkType.team);
    expect(teamTarget?.id, 'SPT12345678');
  });

  test('extracts SPT ID from both raw IDs and team QR URLs', () {
    expect(extractTeamSptId('spt12345678'), 'SPT12345678');
    expect(
      extractTeamSptId('https://scorepartner-frontend.vercel.app/team/SPT12345678'),
      'SPT12345678',
    );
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

  test('parses player deep links across path, hash, and custom scheme', () {
    final pathTarget = parseDeepLinkUri(
      Uri.parse('https://scorepartner.in/player/SPP12345678'),
    );
    expect(pathTarget?.type, DeepLinkType.player);
    expect(pathTarget?.id, 'SPP12345678');

    final hashTarget = parseDeepLinkUri(
      Uri.parse('https://score-partner.vercel.app/#/player/uid_abc_99'),
    );
    expect(hashTarget?.type, DeepLinkType.player);
    expect(hashTarget?.id, 'uid_abc_99');

    final schemeTarget = parseDeepLinkUri(
      Uri.parse('scorepartner://player/SPP99887766'),
    );
    expect(schemeTarget?.type, DeepLinkType.player);
    expect(schemeTarget?.id, 'SPP99887766');

    expect(extractPlayerSppId('SPP12345678'), 'SPP12345678');
    expect(
      extractPlayerSppId('https://scorepartner.in/player/SPP12345678'),
      'SPP12345678',
    );
  });

  test('builds consistent share URLs from AppConstants.webBaseUrl', () {
    expect(
      AppConstants.matchUrl('intu2z2EDXjLnRzBRgqq'),
      '${AppConstants.webBaseUrl}/match/intu2z2EDXjLnRzBRgqq',
    );
    expect(
      AppConstants.teamUrl('SPT12345678'),
      '${AppConstants.webBaseUrl}/team/SPT12345678',
    );
    expect(
      AppConstants.playerUrl('SPP12345678'),
      '${AppConstants.webBaseUrl}/player/SPP12345678',
    );
  });
}
