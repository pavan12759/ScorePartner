import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scorepatner/core/constants/app_constants.dart';
import 'package:scorepatner/data/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ApiService.resetWorkingBaseUrl();
    await ApiService.instance.setAuthToken('test-token');
  });

  test('discovers reachable LAN URL when localhost fails and caches it', () async {
    final requestedUrls = <String>[];
    final client = MockClient((request) async {
      requestedUrls.add(request.url.toString());
      if (request.url.host == 'localhost' || request.url.host == '10.0.2.2') {
        throw const SocketException('Connection refused');
      }
      if (request.url.path.endsWith('/health')) {
        return http.Response(jsonEncode({'status': 'ok'}), 200);
      }
      if (request.url.path.endsWith('/auth/otp/send')) {
        return http.Response(
          jsonEncode({'success': true, 'message': 'OTP sent successfully'}),
          200,
        );
      }
      return http.Response(jsonEncode({'error': 'Not found'}), 404);
    });

    await http.runWithClient(() async {
      final first = await ApiService.instance.post('/auth/otp/send', {
        'phoneNumber': '+919876543210',
      });
      expect(first['success'], isTrue);

      final second = await ApiService.instance.post('/auth/otp/send', {
        'phoneNumber': '+919876543210',
      });
      expect(second['success'], isTrue);
    }, () => client);

    expect(
      requestedUrls.where((u) => u == 'http://192.168.1.19:5000/api/auth/otp/send').length,
      2,
    );
    expect(
      requestedUrls.where((u) => u.endsWith('/health')).length,
      3,
    );
  });

  test('rethrows ApiException without retrying fallback URLs', () async {
    var postAttempts = 0;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/health')) {
        if (request.url.host == '192.168.1.19') {
          return http.Response(jsonEncode({'status': 'ok'}), 200);
        }
        throw const SocketException('Connection refused');
      }
      postAttempts++;
      return http.Response(jsonEncode({'error': 'Invalid mobile number'}), 400);
    });

    await http.runWithClient(() async {
      await expectLater(
        ApiService.instance.post('/auth/otp/send', {'phoneNumber': '123'}),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 400)
              .having((e) => e.message, 'message', 'Invalid mobile number'),
        ),
      );
    }, () => client);

    expect(postAttempts, 1);
  });

  test('recovers when cached base URL fails due to network change', () async {
    var failLan = false;
    final client = MockClient((request) async {
      if (request.url.host == '192.168.1.19') {
        if (failLan) throw const SocketException('Network unreachable');
        if (request.url.path.endsWith('/health')) {
          return http.Response(jsonEncode({'status': 'ok'}), 200);
        }
        return http.Response(jsonEncode({'ok': true, 'via': 'lan'}), 200);
      }
      if (request.url.host == '10.0.2.2' && failLan) {
        if (request.url.path.endsWith('/health')) {
          return http.Response(jsonEncode({'status': 'ok'}), 200);
        }
        return http.Response(jsonEncode({'ok': true, 'via': 'emulator'}), 200);
      }
      throw const SocketException('Connection refused');
    });

    await http.runWithClient(() async {
      final first = await ApiService.instance.get('/auth/profile');
      expect(first['via'], 'lan');

      failLan = true;
      final recovered = await ApiService.instance.get('/auth/profile');
      expect(recovered['via'], 'emulator');
    }, () => client);
  });

  test('falls back to production URL when local candidates fail', () async {
    final prodHost = Uri.parse(AppConstants.prodApiBaseUrl).host;
    final requestedUrls = <String>[];
    final client = MockClient((request) async {
      requestedUrls.add(request.url.toString());
      if (request.url.host == prodHost &&
          request.url.path.endsWith('/auth/otp/send')) {
        return http.Response(
          jsonEncode({'success': true, 'message': 'OTP sent successfully'}),
          200,
        );
      }
      throw const SocketException('Connection refused');
    });

    await http.runWithClient(() async {
      final result = await ApiService.instance.post('/auth/otp/send', {
        'phoneNumber': '+919876543210',
      });
      expect(result['success'], isTrue);
    }, () => client);

    expect(
      requestedUrls,
      contains('${AppConstants.prodApiBaseUrl}/auth/otp/send'),
    );
    expect(ApiService.instance.isUsingProdBackend, isTrue);
  });

  test('throws ApiException with null statusCode when server is unreachable', () async {
    final client = MockClient((request) async {
      throw const SocketException('Network unreachable');
    });

    await http.runWithClient(() async {
      await expectLater(
        ApiService.instance.post('/auth/otp/send', {'phoneNumber': '+919876543210'}),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', isNull),
        ),
      );
    }, () => client);
  });
}
