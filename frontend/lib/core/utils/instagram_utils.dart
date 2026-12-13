import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const _reservedPaths = {
  'p',
  'reel',
  'reels',
  'stories',
  'explore',
  'tv',
  'accounts',
};

/// Resolves an Instagram handle or URL into native app and web URIs.
/// Returns `null` when [raw] has no usable handle or Instagram URL.
({Uri? appUri, Uri webUri})? resolveInstagramUris(
  String raw, {
  bool isWeb = kIsWeb,
}) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  final lower = trimmed.toLowerCase();
  if (lower.startsWith('http://') ||
      lower.startsWith('https://') ||
      lower.contains('instagram.com/')) {
    final normalizedUrl =
        (lower.startsWith('http://') || lower.startsWith('https://'))
            ? trimmed
            : 'https://$trimmed';
    final parsed = Uri.tryParse(normalizedUrl);
    final host = parsed?.host.toLowerCase() ?? '';
    if (parsed == null || (host != 'instagram.com' && !host.endsWith('.instagram.com'))) {
      return null;
    }

    final segments =
        parsed.pathSegments.where((s) => s.trim().isNotEmpty).toList();
    if (segments.length == 1) {
      final handle = segments.first.replaceAll('@', '').trim();
      if (handle.isNotEmpty && !_reservedPaths.contains(handle.toLowerCase())) {
        final encoded = Uri.encodeComponent(handle);
        return (
          appUri: isWeb ? null : Uri.parse('instagram://user?username=$encoded'),
          webUri: Uri.parse('https://www.instagram.com/$encoded/'),
        );
      }
    }

    return (appUri: null, webUri: parsed);
  }

  final handle =
      trimmed.replaceAll('@', '').replaceAll(RegExp(r'^/+|/+$'), '').trim();
  if (handle.isEmpty) return null;

  final encoded = Uri.encodeComponent(handle);
  return (
    appUri: isWeb ? null : Uri.parse('instagram://user?username=$encoded'),
    webUri: Uri.parse('https://www.instagram.com/$encoded/'),
  );
}

/// Opens an Instagram profile in the native app when available, falling back to browser.
Future<bool> openInstagramProfile(
  BuildContext context,
  String raw, {
  bool isWeb = kIsWeb,
  Future<bool> Function(Uri uri, LaunchMode mode)? launcher,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final uris = resolveInstagramUris(raw, isWeb: isWeb);
  if (uris == null) {
    messenger?.showSnackBar(
      const SnackBar(content: Text('Instagram ID not set')),
    );
    return false;
  }

  final launch = launcher ?? ((uri, mode) => launchUrl(uri, mode: mode));

  if (uris.appUri != null) {
    try {
      if (await launch(uris.appUri!, LaunchMode.externalApplication)) {
        return true;
      }
    } catch (_) {
      // Fall back to web URL when native app scheme fails or is unavailable.
    }
  }

  try {
    final mode =
        isWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication;
    if (await launch(uris.webUri, mode)) {
      return true;
    }
  } catch (_) {}

  messenger?.showSnackBar(
    const SnackBar(content: Text('Could not open Instagram profile')),
  );
  return false;
}
