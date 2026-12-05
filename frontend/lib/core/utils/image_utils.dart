import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';

class ImageUtils {
  static final Map<String, Uint8List> _base64Cache = {};

  /// Decodes and caches bytes from a base64 `data:` URI; returns null on failure.
  static Uint8List? decodeBase64DataUrl(String dataUrl) {
    try {
      final base64Str = dataUrl.split(',').last.trim();
      return _base64Cache.putIfAbsent(base64Str, () => base64Decode(base64Str));
    } catch (_) {
      return null;
    }
  }

  /// Returns an ImageProvider that globally caches decoded base64 bytes
  static ImageProvider getProfileImageProvider(String url, {String fallbackAsset = 'assets/images/default_avatar.png'}) {
    if (url.isEmpty) {
      return AssetImage(fallbackAsset);
    }
    
    if (url.trim().startsWith('data:')) {
      final bytes = decodeBase64DataUrl(url);
      return bytes != null ? MemoryImage(bytes) : AssetImage(fallbackAsset);
    }
    return NetworkImage(url);
  }

  /// Builds an Image widget that globally caches decoded base64 bytes
  static Widget buildProfileImage(String url, double size, {IconData fallbackIcon = Icons.person, Color fallbackColor = Colors.grey}) {
    if (url.isEmpty) {
      return Icon(fallbackIcon, size: size * 0.5, color: fallbackColor);
    }
    
    if (url.trim().startsWith('data:')) {
      final bytes = decodeBase64DataUrl(url);
      if (bytes == null) {
        return Icon(fallbackIcon, size: size * 0.5, color: fallbackColor);
      }
      return Image.memory(
        bytes,
        width: size,
        height: size,
        fit: BoxFit.cover,
      );
    }
    
    return Image.network(
      url,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Icon(fallbackIcon, size: size * 0.5, color: fallbackColor),
    );
  }
}
