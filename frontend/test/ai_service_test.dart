import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scorepatner/core/constants/app_constants.dart';
import 'package:scorepatner/data/services/ai_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    ScorePartnerAIService.resetWorkingBaseUrl();
  });

  test('falls back to production API when local AI hosts are unreachable', () async {
    final requestedChatOrNewsHosts = <String>[];
    final client = MockClient((request) async {
      if (!request.url.path.endsWith('/health')) {
        requestedChatOrNewsHosts.add(request.url.host);
      }
      if (request.url.host == 'localhost' || request.url.host == '10.0.2.2') {
        throw const SocketException('Connection refused');
      }
      if (request.url.toString().startsWith('${AppConstants.prodApiBaseUrl}/ai/news')) {
        return http.Response(
          jsonEncode({
            'articles': [
              {
                'id': '1',
                'title': 'India wins series',
                'summary': 'Match report',
                'source': 'ESPN',
                'publishedAt': '2026-12-12T00:00:00Z',
              }
            ],
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'error': 'Unexpected request'}), 404);
    });

    await http.runWithClient(() async {
      final articles = await ScorePartnerAIService.instance.getCricketNews(limit: 1);
      expect(articles.length, 1);
      expect(articles.first.title, 'India wins series');
    }, () => client);

    expect(
      requestedChatOrNewsHosts,
      [Uri.parse(AppConstants.prodApiBaseUrl).host],
    );
  });

  test('rediscovers production API when cached localhost subsequently fails', () async {
    var failLocalhost = false;
    final client = MockClient((request) async {
      if (request.url.host == 'localhost') {
        if (failLocalhost) throw const SocketException('Connection refused');
        if (request.url.path.endsWith('/health')) {
          return http.Response(jsonEncode({'status': 'ok'}), 200);
        }
        return http.Response(
          jsonEncode({
            'articles': [
              {
                'id': 'local-1',
                'title': 'Local headline',
                'summary': 'Local summary',
                'source': 'Local',
                'publishedAt': '2026-12-12T00:00:00Z',
              }
            ],
          }),
          200,
        );
      }
      if (request.url.host == '10.0.2.2') {
        throw const SocketException('Connection refused');
      }
      if (request.url.toString().startsWith('${AppConstants.prodApiBaseUrl}/ai/news')) {
        return http.Response(
          jsonEncode({
            'articles': [
              {
                'id': 'prod-1',
                'title': 'Prod headline',
                'summary': 'Prod summary',
                'source': 'Prod',
                'publishedAt': '2026-12-12T00:00:00Z',
              }
            ],
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'error': 'Unexpected'}), 404);
    });

    await http.runWithClient(() async {
      final first = await ScorePartnerAIService.instance.getCricketNews(limit: 1);
      expect(first.first.title, 'Local headline');

      failLocalhost = true;
      final recovered = await ScorePartnerAIService.instance.getCricketNews(limit: 1);
      expect(recovered.first.title, 'Prod headline');
    }, () => client);
  });

  test('getCricketNews parses full fields and rejects unavailable placeholder when throwOnError is true', () async {
    final client = MockClient((request) async {
      if (request.url.host == 'localhost' && request.url.path.endsWith('/health')) {
        return http.Response(jsonEncode({'status': 'ok'}), 200);
      }
      if (request.url.toString().contains('/ai/news') &&
          request.url.queryParameters['q'] == 'unavailable') {
        return http.Response(
          jsonEncode({
            'articles': [
              {
                'title': 'Cricket News Unavailable',
                'summary': 'News API is not configured.',
                'source': 'ScorePartner',
                'url': '',
                'publishedAt': '2026-12-12T00:00:00Z',
                'imageUrl': null,
              }
            ],
          }),
          200,
        );
      }
      if (request.url.toString().contains('/ai/news')) {
        return http.Response(
          jsonEncode({
            'articles': [
              {
                'title': 'World Test Championship Final Preview',
                'summary': 'Top two sides prepare at Lords.',
                'content': 'Extended preview details here.',
                'author': 'Cricket Correspondent',
                'source': 'ESPNcricinfo',
                'url': 'https://example.com/wtc-final',
                'publishedAt': '2026-12-12T04:00:00Z',
                'imageUrl': 'https://example.com/wtc.jpg',
              }
            ],
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'error': 'Unexpected'}), 404);
    });

    await http.runWithClient(() async {
      final articles = await ScorePartnerAIService.instance.getCricketNews(
        query: 'cricket',
        limit: 1,
        throwOnError: true,
      );
      expect(articles.length, 1);
      expect(articles.first.url, 'https://example.com/wtc-final');
      expect(articles.first.content, 'Extended preview details here.');
      expect(articles.first.author, 'Cricket Correspondent');
      expect(articles.first.imageUrl, 'https://example.com/wtc.jpg');

      await expectLater(
        () => ScorePartnerAIService.instance.getCricketNews(
          query: 'unavailable',
          limit: 1,
          throwOnError: true,
        ),
        throwsA(isA<AIServiceException>()),
      );
    }, () => client);
  });
}
