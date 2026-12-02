////
// [feature_screen.dart] simple placeholder/feature wrapper screen
//
import 'package:flutter/material.dart';
import '../widgets/app_ui.dart';

// upcoming module er common placeholder screen
class FeatureScreen extends StatelessWidget {
  final String title;
  final IconData icon;
  final String emptyMessage;

  const FeatureScreen({
    super.key,
    required this.title,
    required this.icon,
    required this.emptyMessage,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: EmptyStateBox(icon: icon, title: title, subtitle: emptyMessage),
    );
  }
}
