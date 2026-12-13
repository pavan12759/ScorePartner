import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/utils/instagram_utils.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  test('resolveInstagramUris normalizes handles and Instagram URLs', () {
    final fromAt = resolveInstagramUris('  @virat.kohli  ', isWeb: false);
    expect(fromAt?.appUri.toString(), 'instagram://user?username=virat.kohli');
    expect(fromAt?.webUri.toString(), 'https://www.instagram.com/virat.kohli/');

    final fromUrl = resolveInstagramUris(
      'https://www.instagram.com/rohitsharma45/?igsh=abc123',
      isWeb: false,
    );
    expect(fromUrl?.appUri.toString(), 'instagram://user?username=rohitsharma45');
    expect(fromUrl?.webUri.toString(), 'https://www.instagram.com/rohitsharma45/');

    final fromDomainNoScheme = resolveInstagramUris(
      'instagram.com/bumrah',
      isWeb: true,
    );
    expect(fromDomainNoScheme?.appUri, isNull);
    expect(
      fromDomainNoScheme?.webUri.toString(),
      'https://www.instagram.com/bumrah/',
    );

    expect(resolveInstagramUris('   '), isNull);
    expect(resolveInstagramUris('https://notinstagram.com/foo'), isNull);
  });

  testWidgets('openInstagramProfile tries native app then falls back to web', (tester) async {
    final launchedUris = <Uri>[];
    late BuildContext capturedContext;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              capturedContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    final ok = await openInstagramProfile(
      capturedContext,
      '@virat.kohli',
      isWeb: false,
      launcher: (uri, mode) async {
        launchedUris.add(uri);
        expect(mode, LaunchMode.externalApplication);
        return uri.scheme == 'https';
      },
    );

    expect(ok, isTrue);
    expect(launchedUris.map((u) => u.toString()).toList(), [
      'instagram://user?username=virat.kohli',
      'https://www.instagram.com/virat.kohli/',
    ]);
  });

  testWidgets('openInstagramProfile shows message when Instagram ID is empty', (tester) async {
    late BuildContext capturedContext;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              capturedContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    final ok = await openInstagramProfile(
      capturedContext,
      '',
      launcher: (_, _) async => throw StateError('Should not launch'),
    );

    await tester.pump();
    expect(ok, isFalse);
    expect(find.text('Instagram ID not set'), findsOneWidget);
  });
}
