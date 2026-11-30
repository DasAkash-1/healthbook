import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

// max 220KB hole base64 data URI baniye Firestore free plan ei save kora jabe
const int _kMaxInlineBytes = 220 * 1024;

// phone gallery theke profile picture pick kore path ba data URI return kore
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

    // choto chobi hole base64 data URI korbo jate Firebase Storage charai Firestore e thake
    if (bytes != null && bytes.isNotEmpty && bytes.length <= _kMaxInlineBytes) {
      final mime = ext == 'png' ? 'image/png' : 'image/jpeg';
      return 'data:$mime;base64,${base64Encode(bytes)}';
    }

    // boro chobi hole local path return korbo (demo mode ar device e kaj korbe)
    if (file.path != null && file.path!.isNotEmpty) {
      return file.path!;
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not pick image. Try another photo.')),
      );
    }
  }
  return null;
}
