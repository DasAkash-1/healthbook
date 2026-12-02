////
// [photo_picker_helper.dart] free Firebase Spark tier er jonno dart:ui diye image downscale (< 220 KB) kore Base64 data URI banay (no Firebase Storage needed)
//
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

// max 220KB hole base64 data URI baniye Firestore free plan ei save kora jabe
const int _kMaxInlineBytes = 220 * 1024;

// boro chobi hole dart:ui diye choto kore (220px -> 140px) Firestore-friendly PNG banay
Future<Uint8List?> _downscalePng(Uint8List raw, int targetWidth) async {
  try {
    final codec = await ui.instantiateImageCodec(raw, targetWidth: targetWidth);
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
    frame.image.dispose();
    codec.dispose();
    return data?.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}

// phone gallery theke profile picture pick kore Firestore-ready data URI return kore
////
// gallery theke photo pick kore dart:ui diye 220px->150px->110px resize kore <220KB base64 banay
//
Future<String?> pickProfilePhoto(BuildContext context) async {
  try {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;

    final file = result.files.single;
    final bytes = file.bytes;
    final ext = (file.extension ?? 'jpg').toLowerCase();

    if (bytes != null && bytes.isNotEmpty) {
      // choto chobi hole direct base64 data URI korbo
      if (bytes.length <= _kMaxInlineBytes) {
        final mime = ext == 'png' ? 'image/png' : 'image/jpeg';
        return 'data:$mime;base64,${base64Encode(bytes)}';
      }
      // boro phone photo hole auto resize kore inline korbo jate doctor/onno phone e o dekha jay
      for (final width in const [220, 150, 110]) {
        final small = await _downscalePng(bytes, width);
        if (small != null && small.length <= _kMaxInlineBytes) {
          return 'data:image/png;base64,${base64Encode(small)}';
        }
      }
    }

    // fallback: local path (demo mode ar same device e kaj korbe)
    if (file.path != null && file.path!.isNotEmpty) {
      return file.path!;
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not pick image. Try another photo.')),
      );
    }
  }
  return null;
}
