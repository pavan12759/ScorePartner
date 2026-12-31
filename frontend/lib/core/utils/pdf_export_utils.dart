import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

String _sanitizeFilePrefix(String raw, {String fallback = 'scorepartner'}) {
  final cleaned = raw
      .replaceAll(RegExp(r'[^\w\s-]'), '')
      .replaceAll(RegExp(r'\s+'), '_')
      .toLowerCase();
  return cleaned.isEmpty ? fallback : cleaned;
}

Future<ui.Image> _decodeImage(Uint8List bytes) {
  final completer = Completer<ui.Image>();
  ui.decodeImageFromList(bytes, completer.complete);
  return completer.future;
}

/// Wraps a high-DPI PNG image into a single-page PDF matching its exact aspect ratio.
/// Avoids font-loading failures offline while keeping output pixel-identical to the card.
Future<Uint8List> buildSinglePagePdfFromPng(Uint8List pngBytes) async {
  final decoded = await _decodeImage(pngBytes);
  final pageWidth = decoded.width.toDouble();
  final pageHeight = decoded.height.toDouble();
  decoded.dispose();

  // Scale down to standard A4-width points (595pt) while preserving aspect ratio.
  const double targetWidthPt = 595.0;
  final scale = pageWidth > 0 ? targetWidthPt / pageWidth : 1.0;
  final pdfFormat = PdfPageFormat(
    targetWidthPt,
    (pageHeight * scale).clamp(200.0, 2000.0),
    marginAll: 0,
  );

  final doc = pw.Document();
  final pdfImage = pw.MemoryImage(pngBytes);
  doc.addPage(
    pw.Page(
      pageFormat: pdfFormat,
      build: (_) => pw.Center(
        child: pw.Image(pdfImage, fit: pw.BoxFit.contain),
      ),
    ),
  );
  return doc.save();
}

/// Downloads a PDF on Web, or writes to a temp file and opens the OS save/share sheet on mobile.
Future<void> savePdfBytes(
  Uint8List pdfBytes, {
  required String fileNamePrefix,
  String? caption,
}) async {
  final fileName =
      '${_sanitizeFilePrefix(fileNamePrefix)}_${DateTime.now().millisecondsSinceEpoch}.pdf';

  if (kIsWeb) {
    final xFile = XFile.fromData(
      pdfBytes,
      name: fileName,
      mimeType: 'application/pdf',
    );
    await xFile.saveTo(fileName);
    return;
  }

  // On Android 10+ scoped storage, handing off a temp PDF via the OS sheet
  // avoids permission failures while letting the user save to Files/Drive or print.
  final dir = await getTemporaryDirectory();
  final filePath = '${dir.path}/$fileName';
  await File(filePath).writeAsBytes(pdfBytes);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(filePath, name: fileName, mimeType: 'application/pdf')],
      text: caption,
    ),
  );
}

/// Shares a PDF through the OS share sheet (Android & Web).
Future<void> sharePdfBytes(
  Uint8List pdfBytes, {
  required String fileNamePrefix,
  required String caption,
}) async {
  final fileName = '${_sanitizeFilePrefix(fileNamePrefix)}.pdf';

  if (kIsWeb) {
    final xFile = XFile.fromData(
      pdfBytes,
      name: fileName,
      mimeType: 'application/pdf',
    );
    await SharePlus.instance.share(ShareParams(files: [xFile], text: caption));
    return;
  }

  final dir = await getTemporaryDirectory();
  final filePath = '${dir.path}/$fileName';
  await File(filePath).writeAsBytes(pdfBytes);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(filePath, name: fileName, mimeType: 'application/pdf')],
      text: caption,
    ),
  );
}
