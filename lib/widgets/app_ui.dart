import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../utils/app_colors.dart';

ImageProvider? resolvePhotoProvider(String? photoPath) {
  final path = photoPath?.trim() ?? '';
  if (path.isEmpty) return null;
  if (path.startsWith('assets/')) return AssetImage(path);
  if (path.startsWith('data:image')) {
    final comma = path.indexOf(',');
    if (comma != -1) {
      try {
        return MemoryImage(base64Decode(path.substring(comma + 1)));
      } catch (_) {
        return null;
      }
    }
  }
  if (path.startsWith('http://') || path.startsWith('https://')) {
    return NetworkImage(path);
  }
  final file = File(path);
  if (file.existsSync()) return FileImage(file);
  return null;
}

String _initialsOf(String name) {
  final cleaned =
      name.replaceFirst(RegExp(r'^Dr\.?\s*', caseSensitive: false), '').trim();
  final parts = cleaned.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return 'U';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
}

// Reusable iOS frosted-glass blur container (BackdropFilter + crisp hairline rim)
class GlassSurface extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final double blur;
  final Color tint;
  final Color borderColor;
  final EdgeInsetsGeometry? padding;

  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 22,
    this.blur = 14,
    this.tint = const Color(0x660D1117),
    this.borderColor = const Color(0x3DFFFFFF),
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: tint,
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: child,
        ),
      ),
    );
  }
}

class ProfileAvatar extends StatelessWidget {
  final String name;
  final String? photoPath;
  final double radius;
  final VoidCallback? onEditTap;

  const ProfileAvatar({
    super.key,
    required this.name,
    this.photoPath,
    this.radius = 24,
    this.onEditTap,
  });

  @override
  Widget build(BuildContext context) {
    final img = resolvePhotoProvider(photoPath);
    final circle = Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFFEDF1F7),
        border: Border.all(color: kBorder, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: img != null
          ? Image(image: img, fit: BoxFit.cover, alignment: Alignment.topCenter)
          : Center(
              child: Text(
                _initialsOf(name),
                style: TextStyle(
                  color: kInkBlack,
                  fontWeight: FontWeight.w800,
                  fontSize: radius * 0.68,
                ),
              ),
            ),
    );

    if (onEditTap == null) return circle;

    return GestureDetector(
      onTap: onEditTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          circle,
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: kInkBlack,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Icon(CupertinoIcons.camera_fill, size: 13, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

class DoctorPortrait extends StatelessWidget {
  final String name;
  final String? photoPath;
  final double width;
  final double height;
  final double radius;

  const DoctorPortrait({
    super.key,
    required this.name,
    this.photoPath,
    this.width = 112,
    this.height = 124,
    this.radius = 20,
  });

  @override
  Widget build(BuildContext context) {
    final img = resolvePhotoProvider(photoPath);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFEEF2F8),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: kBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: img != null
          ? Image(image: img, fit: BoxFit.cover, alignment: Alignment.topCenter)
          : Center(
              child: Text(
                _initialsOf(name),
                style: TextStyle(
                  color: kInkBlack,
                  fontWeight: FontWeight.w900,
                  fontSize: width * 0.3,
                ),
              ),
            ),
    );
  }
}

class IosCircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final Color iconColor;
  final Color bgColor;
  final Color borderColor;
  final double size;

  const IosCircleButton({
    super.key,
    required this.icon,
    this.onTap,
    this.iconColor = kInkBlack,
    this.bgColor = kCard,
    this.borderColor = kBorder,
    this.size = 42,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bgColor,
      shape: CircleBorder(side: BorderSide(color: borderColor, width: 1)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, size: 19, color: iconColor),
        ),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  final Color? borderColor;

  const StatusPill({
    super.key,
    required this.label,
    required this.bg,
    required this.fg,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color actionColor;

  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.actionColor = kPrimaryBlue,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: kTextDark,
            letterSpacing: -0.3,
          ),
        ),
        const Spacer(),
        if (actionLabel != null && onAction != null)
          GestureDetector(
            onTap: onAction,
            child: Text(
              actionLabel!,
              style: TextStyle(
                color: actionColor,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}

// Apple iOS frosted-glass floating capsule bottom navigation bar
class FloatingIosNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<({IconData icon, IconData activeIcon, String label})> items;
  final Color activeColor;
  final bool darkPill;

  const FloatingIosNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
    this.activeColor = kPrimaryBlue,
    this.darkPill = true,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(36),
            boxShadow: [
              BoxShadow(
                color: kInkBlack.withValues(alpha: darkPill ? 0.18 : 0.08),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(36),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                height: 64,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: darkPill
                      ? kInkBlack.withValues(alpha: 0.88)
                      : kCard.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(36),
                  border: Border.all(
                    color: darkPill ? Colors.white.withValues(alpha: 0.12) : kBorder,
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: List.generate(items.length, (i) {
                    final sel = i == currentIndex;
                    final item = items[i];
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onTap(i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: EdgeInsets.symmetric(
                          horizontal: sel ? 16 : 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: sel ? activeColor : Colors.transparent,
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              sel ? item.activeIcon : item.icon,
                              size: 21,
                              color: sel
                                  ? Colors.white
                                  : (darkPill
                                      ? Colors.white.withValues(alpha: 0.68)
                                      : kTextSub),
                            ),
                            if (sel) ...[
                              const SizedBox(width: 7),
                              Text(
                                item.label,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EmptyStateBox extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color accentColor;

  const EmptyStateBox({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.accentColor = kPrimaryBlue,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 38, color: accentColor),
                const SizedBox(height: 14),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: kTextDark,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13.5, color: kTextSub, height: 1.4),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: onAction,
                    style: ElevatedButton.styleFrom(backgroundColor: accentColor),
                    child: Text(actionLabel!),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
