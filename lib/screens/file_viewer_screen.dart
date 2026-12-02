////
// [file_viewer_screen.dart] uploaded image (prescription/lab report) zoom kore dekhar in-app InteractiveViewer screen
//
import 'dart:io';

import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../widgets/app_ui.dart';

// uploaded image report zoom kore dekhar viewer
class FileViewerScreen extends StatelessWidget {
  final String title;
  final String path;
  final String? subtitle;

  const FileViewerScreen({
    super.key,
    required this.title,
    required this.path,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title, overflow: TextOverflow.ellipsis)),
      body: SafeArea(
        child: Column(
          children: [
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(subtitle!, style: const TextStyle(fontSize: 13.5, color: kTextSub)),
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: InteractiveViewer(
                    minScale: 0.5,
                    maxScale: 5,
                    child: Center(
                      child: Image.file(
                        File(path),
                        errorBuilder: (_, _, _) => const EmptyStateBox(
                          icon: Icons.broken_image_outlined,
                          title: 'Image unavailable',
                          subtitle: 'This image could not be opened on this device.',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
