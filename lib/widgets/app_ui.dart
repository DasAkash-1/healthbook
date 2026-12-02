////
// [app_ui.dart] shared UI component library — GlassSurface, obsidian helpers, FloatingIosNavBar, SegmentedPillBar, DatePillStrip, TimeSlotSlider, ProfileAvatar, VerifiedProfilePill, TintedBentoCard
//
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';

// asset, base64 data URI, network URL ar local file path theke ImageProvider banay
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


////
// unified obsidian surface & button helpers (navbar glass er exact midnight-slate look)
//
BoxDecoration obsidianBoxDecoration({double radius = 24, bool elevated = false}) =>
    BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [kObsidianStart, kObsidianEnd],
      ),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: kObsidianRim, width: 1),
      boxShadow: [
        if (elevated)
          BoxShadow(
            color: kObsidianStart.withValues(alpha: 0.18),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
      ],
    );

ButtonStyle obsidianButtonStyle({double minHeight = 46, double radius = 26}) =>
    ElevatedButton.styleFrom(
      backgroundColor: kObsidianSurface,
      foregroundColor: Colors.white,
      minimumSize: Size(0, minHeight),
      side: const BorderSide(color: kObsidianRim, width: 0.9),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
    );
//

// Reusable iOS frosted-glass blur container (BackdropFilter + subtle sheen gradient + crisp rim)
class GlassSurface extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final double blur;
  final Color tint;
  final Gradient? gradient;
  final Color borderColor;
  final EdgeInsetsGeometry? padding;
  final bool elevated;

  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 22,
    this.blur = 14,
    this.tint = const Color(0x660D1117),
    this.gradient,
    this.borderColor = const Color(0x3DFFFFFF),
    this.padding,
    this.elevated = false,
  });

  ////
  //// dark blur er setting, colors: [change to see]
  // Rich, high-contrast iOS dark obsidian smoked-glass preset for blue & photo surfaces (flat, no outer shadow)
  //
  const GlassSurface.dark({
    super.key,
    required this.child,
    this.borderRadius = 20,
    this.blur = 12,
    this.tint = const Color(0x6609101F),
    this.gradient = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0x6109101F), Color(0x420D172B)],
    ),
    this.borderColor = const Color(0x4AFFFFFF),
    this.padding,
    this.elevated = false,
  });

  // Card er color er sathe match kora translucent frosted-glass preset (onDark: blue/black card, !onDark: pastel card)
  factory GlassSurface.tinted({
    Key? key,
    required Widget child,
    required Color tintColor,
    bool onDark = true,
    double borderRadius = 22,
    double blur = 14,
    EdgeInsetsGeometry? padding,
    bool elevated = false,
  }) =>
      GlassSurface(
        key: key,
        borderRadius: borderRadius,
        blur: blur,
        padding: padding,
        elevated: elevated,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: onDark
              ? [Colors.white.withValues(alpha: 0.25), tintColor.withValues(alpha: 0.16)]
              : [Colors.white.withValues(alpha: 0.50), tintColor.withValues(alpha: 0.22)],
        ),
        borderColor: onDark
            ? Colors.white.withValues(alpha: 0.42)
            : Colors.white.withValues(alpha: 0.78),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final glass = ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: gradient == null ? tint : null,
            gradient: gradient,
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: child,
        ),
      ),
    );

    if (!elevated) return glass;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26060D1C),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: glass,
    );
  }
}

// Data item for the reusable horizontal TimeSlotSlider

// Unified iOS 7-Day Date Pill Strip (solid Electric Blue capsule + white circle on active day)
// Used identically in both Patient booking & Doctor schedule screens
// 7-day horizontal date pill selector — Patient booking ar Doctor schedule duita tei shared
class DatePillStrip extends StatelessWidget {
  final List<DateTime> days;
  final DateTime selectedDay;
  final ValueChanged<DateTime> onSelected;
  final String? title;
  final String? subtitle;
  final bool Function(DateTime day)? hasDot;
  final Color accentColor;

  const DatePillStrip({
    super.key,
    required this.days,
    required this.selectedDay,
    required this.onSelected,
    this.title,
    this.subtitle,
    this.hasDot,
    this.accentColor = kPrimaryBlue,
  });

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final badgeText =
        '${_months[selectedDay.month - 1]} ${selectedDay.day.toString().padLeft(2, '0')}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title!, style: AppTheme.sectionTitle()),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: const TextStyle(fontSize: 12.5, color: kTextSub),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: kCard,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: kBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(CupertinoIcons.calendar, size: 14, color: accentColor),
                    const SizedBox(width: 6),
                    Text(
                      badgeText,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: kTextDark,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        ////
        // date pill horizontal scroll (clipped inside card boundary)
        //
        SizedBox(
          height: 86,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.hardEdge,
            itemCount: days.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final d = days[i];
              final sel = _sameDay(d, selectedDay);
              final showDot = hasDot?.call(d) ?? false;

              return GestureDetector(
                onTap: () => onSelected(d),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  width: 56,
                  padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
                  decoration: BoxDecoration(
                    color: sel ? accentColor : kCanvas,
                    gradient: sel && accentColor == kPrimaryBlue
                        ? AppTheme.electricBlueGradient
                        : null,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: sel ? Colors.transparent : kBorder.withValues(alpha: 0.85),
                      width: 1,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _weekdays[d.weekday - 1],
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                          color: sel ? Colors.white : kTextSub,
                        ),
                      ),
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: sel ? Colors.white : Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Text(
                              '${d.day}',
                              style: AppTheme.display(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: sel ? kInkBlack : kTextDark,
                                height: 1.0,
                              ),
                            ),
                            if (showDot)
                              Positioned(
                                bottom: 3,
                                child: Container(
                                  width: 4,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: sel
                                        ? accentColor
                                        : accentColor.withValues(alpha: 0.72),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class TimeSlotItem {
  final String label; // e.g. "09:00 AM"
  final String? sublabel; // e.g. "20 min • ৳800" or "Open"
  final Color? statusDotColor; // optional dot on pill (green/blue/orange/grey)
  final bool dimmed; // true for passed/closed slots

  const TimeSlotItem({
    required this.label,
    this.sublabel,
    this.statusDotColor,
    this.dimmed = false,
  });
}

// Interactive iOS Time Slot Slider:
// Stepped "<  09:00 AM  >" readout + smooth horizontal scrollable pill slider with tactile tick bar
// smooth horizontal 20-minute time slot slider — prev/next arrow ar active blue pill soho
class TimeSlotSlider extends StatefulWidget {
  final List<TimeSlotItem> items;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final Color accentColor;
  final String emptyMessage;

  const TimeSlotSlider({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onChanged,
    this.accentColor = kPrimaryBlue,
    this.emptyMessage = 'No open time slots on this date.',
  });

  @override
  State<TimeSlotSlider> createState() => _TimeSlotSliderState();
}

class _TimeSlotSliderState extends State<TimeSlotSlider> {
  final ScrollController _scrollCtrl = ScrollController();
  static const double _pillExtent = 104.0;

  @override
  void didUpdateWidget(covariant TimeSlotSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      _scrollToIndex(widget.selectedIndex);
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToIndex(int index) {
    if (!_scrollCtrl.hasClients || widget.items.isEmpty) return;
    final target = (index * _pillExtent - 96).clamp(
      0.0,
      _scrollCtrl.position.maxScrollExtent,
    );
    _scrollCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  void _step(int delta) {
    if (widget.items.isEmpty) return;
    final next = (widget.selectedIndex + delta).clamp(0, widget.items.length - 1);
    if (next != widget.selectedIndex) {
      widget.onChanged(next);
      _scrollToIndex(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        decoration: BoxDecoration(
          color: kCanvas,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: kBorder),
        ),
        child: Text(
          widget.emptyMessage,
          textAlign: TextAlign.center,
          style: const TextStyle(color: kTextSub, fontSize: 13.5, fontWeight: FontWeight.w500),
        ),
      );
    }

    final safeIdx = widget.selectedIndex.clamp(0, widget.items.length - 1);
    final current = widget.items[safeIdx];
    final canPrev = safeIdx > 0;
    final canNext = safeIdx < widget.items.length - 1;

    return Container(
      decoration: BoxDecoration(
        color: kCanvas,
        borderRadius: BorderRadius.circular(24),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kBorder.withValues(alpha: 0.9), width: 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(
            children: [
              // Top Stepped Readout: <   [ 09:00 AM ]   >
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    IosCircleButton(
                      icon: CupertinoIcons.chevron_left,
                      size: 36,
                      iconColor: canPrev ? kInkBlack : kTextMuted.withValues(alpha: 0.4),
                      onTap: canPrev ? () => _step(-1) : null,
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
                            decoration: BoxDecoration(
                              color: kCard,
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(color: kBorder),
                            ),
                            child: Text(
                              current.label,
                              style: AppTheme.display(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: kTextDark,
                                letterSpacing: -0.2,
                              ).copyWith(
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          if (current.sublabel != null && current.sublabel!.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Text(
                              current.sublabel!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: widget.accentColor,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IosCircleButton(
                      icon: CupertinoIcons.chevron_right,
                      size: 36,
                      iconColor: canNext ? kInkBlack : kTextMuted.withValues(alpha: 0.4),
                      onTap: canNext ? () => _step(1) : null,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Smooth Horizontal Pill Slider — strictly clipped inside the card's inner edge!
              SizedBox(
                height: 52,
                child: ListView.separated(
                  controller: _scrollCtrl,
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.hardEdge,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  itemCount: widget.items.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final item = widget.items[i];
                    final sel = i == safeIdx;
                    return GestureDetector(
                      onTap: () {
                        widget.onChanged(i);
                        _scrollToIndex(i);
                      },
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: sel ? 18 : 2,
                            height: sel ? 3 : 6,
                            decoration: BoxDecoration(
                              color: sel ? widget.accentColor : kBorder,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 170),
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: sel ? widget.accentColor : kCard,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: sel ? widget.accentColor : kBorder,
                                width: sel ? 1.4 : 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (item.statusDotColor != null) ...[
                                  Container(
                                    width: 6.5,
                                    height: 6.5,
                                    decoration: BoxDecoration(
                                      color: sel ? Colors.white : item.statusDotColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Text(
                                  item.label,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                                    color: sel
                                        ? Colors.white
                                        : (item.dimmed ? kTextMuted : kTextDark),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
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
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Color(0xFFEDF1F7),
      ),
      foregroundDecoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: kBorder, width: 1),
      ),
      child: ClipOval(
        child: img != null
            ? Image(
                image: img,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                width: radius * 2,
                height: radius * 2,
              )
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

// Rounded-square doctor portrait with mathematically concentric ClipRRect & crisp border (zero corner bleed!)
class DoctorPortrait extends StatelessWidget {
  final String name;
  final String? photoPath;
  final double width;
  final double height;
  final double radius;
  final Color borderColor;
  final double borderWidth;
  final Color frameColor;
  final double framePadding;

  const DoctorPortrait({
    super.key,
    required this.name,
    this.photoPath,
    this.width = 112,
    this.height = 124,
    this.radius = 20,
    this.borderColor = kBorder,
    this.borderWidth = 1.0,
    this.frameColor = const Color(0xFFEEF2F8),
    this.framePadding = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    final img = resolvePhotoProvider(photoPath);
    final innerRadius = (radius - framePadding - borderWidth).clamp(0.0, radius);

    final Widget media = img != null
        ? Image(
            image: img,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            width: double.infinity,
            height: double.infinity,
          )
        : Container(
            color: const Color(0xFFEEF3FF),
            alignment: Alignment.center,
            child: Text(
              _initialsOf(name),
              style: TextStyle(
                color: kPrimaryBlue,
                fontWeight: FontWeight.w800,
                fontSize: width * 0.28,
              ),
            ),
          );

    return Container(
      width: width,
      height: height,
      padding: framePadding > 0 ? EdgeInsets.all(framePadding) : null,
      decoration: BoxDecoration(
        color: frameColor,
        borderRadius: BorderRadius.circular(radius),
      ),
      foregroundDecoration: borderWidth > 0
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: borderColor, width: borderWidth),
            )
          : null,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(framePadding > 0 ? innerRadius : radius),
        child: media,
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

// Unified section title (Space Grotesk) + right action link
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
        Text(title, style: AppTheme.sectionTitle()),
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

// Expanding floating Liquid Glass capsule navbar (previous style, ektu boro & pronounced + smooth animation)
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
    final mq = MediaQuery.of(context);
    final screenW = mq.size.width;
    final compact = screenW < 360;
    final bottomInset = mq.viewPadding.bottom;
    // choto phone e side pad komay, gesture bar thakle extra gap dey na
    final sidePad = compact ? 12.0 : 18.0;
    final bottomPad = bottomInset > 0 ? bottomInset + 6.0 : 14.0;
    final clampedScale = mq.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.15);

    return Padding(
      padding: EdgeInsets.fromLTRB(sidePad, 4, sidePad, bottomPad),
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: MediaQuery(
            data: mq.copyWith(textScaler: clampedScale),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(36),
                boxShadow: [
                  BoxShadow(
                    color: kInkBlack.withValues(alpha: darkPill ? 0.24 : 0.10),
                    blurRadius: 28,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(36),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Container(
                    height: 70,
                    padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9),
                    ////
                    // nav bar outer frosted obsidian glass capsule
                    //
                    decoration: BoxDecoration(
                      gradient: darkPill
                          ? LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                kObsidianStart.withValues(alpha: 0.92),
                                kObsidianEnd.withValues(alpha: 0.88),
                              ],
                            )
                          : null,
                      color: darkPill ? null : kCard.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(36),
                      border: Border.all(
                        color: darkPill ? Colors.white.withValues(alpha: 0.16) : kBorder,
                        width: 1.1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: List.generate(items.length, (i) {
                        final sel = i == currentIndex;
                        final item = items[i];
                        final iconColor = sel
                            ? Colors.white
                            : (darkPill ? Colors.white.withValues(alpha: 0.72) : kTextSub);

                        return Semantics(
                          button: true,
                          selected: sel,
                          label: item.label,
                          child: Tooltip(
                            message: item.label,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                if (!sel) HapticFeedback.selectionClick();
                                onTap(i);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 260),
                                curve: Curves.easeOutCubic,
                                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                                padding: EdgeInsets.symmetric(
                                  horizontal: sel ? (compact ? 15 : 18) : (compact ? 11 : 14),
                                  vertical: 12,
                                ),
                                ////
                                // nav bar active tab pill
                                //
                                decoration: BoxDecoration(
                                  color: sel ? activeColor : Colors.transparent,
                                  borderRadius: BorderRadius.circular(30),
                                ),
                                //
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    // boro icon e subtle spring pop animation
                                    AnimatedScale(
                                      scale: sel ? 1.08 : 1.0,
                                      duration: const Duration(milliseconds: 240),
                                      curve: Curves.easeOutBack,
                                      child: Icon(
                                        sel ? item.activeIcon : item.icon,
                                        size: 23,
                                        color: iconColor,
                                      ),
                                    ),
                                    // label ta snap na kore smooth expand + fade hoye ashbe
                                    ClipRect(
                                      child: AnimatedSize(
                                        duration: const Duration(milliseconds: 260),
                                        curve: Curves.easeOutCubic,
                                        alignment: Alignment.centerLeft,
                                        child: sel
                                            ? Padding(
                                                padding: const EdgeInsets.only(left: 8),
                                                child: AnimatedOpacity(
                                                  opacity: sel ? 1.0 : 0.0,
                                                  duration: const Duration(milliseconds: 200),
                                                  child: Text(
                                                    item.label,
                                                    maxLines: 1,
                                                    softWrap: false,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 14,
                                                      fontWeight: FontWeight.w700,
                                                      letterSpacing: -0.1,
                                                    ),
                                                  ),
                                                ),
                                              )
                                            : const SizedBox.shrink(),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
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
                  style: AppTheme.display(fontSize: 17, fontWeight: FontWeight.w700),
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

// Patient ar Doctor profile er exact same verified badge (obsidian pill + mint seal)
class VerifiedProfilePill extends StatelessWidget {
  final String label;
  final bool verified;

  const VerifiedProfilePill({
    super.key,
    required this.label,
    this.verified = true,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        ////
        // verified profile pill (obsidian glass gradient)
        //
        decoration: verified
            ? obsidianBoxDecoration(radius: 20)
            : BoxDecoration(color: kPeachSoft, borderRadius: BorderRadius.circular(20)),
        //
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              verified ? CupertinoIcons.checkmark_seal_fill : CupertinoIcons.clock,
              size: 14,
              color: verified ? kMint : kPeachText,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: verified ? Colors.white : kPeachText,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
}


////
// reusable segmented pill switcher (doctor queue, patients & notifications e shared)
//
class SegmentedPillBar extends StatelessWidget {
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final Color trackColor;
  final bool bordered;

  const SegmentedPillBar({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.trackColor = kCanvas,
    this.bordered = false,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: trackColor,
          borderRadius: BorderRadius.circular(28),
          border: bordered ? Border.all(color: kBorder) : null,
        ),
        child: Row(
          children: List.generate(labels.length, (i) {
            final active = i == selectedIndex;
            return Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: active
                      ? obsidianBoxDecoration(radius: 24)
                      : BoxDecoration(borderRadius: BorderRadius.circular(24)),
                  child: Text(
                    labels[i],
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : kTextSub,
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      );
}
//

// Reference UI er moto pastel circle er moddhe crisp dark icon
class PastelIconCircle extends StatelessWidget {
  final IconData icon;
  final Color bg;
  final Color iconColor;
  final double size;
  final double iconSize;

  const PastelIconCircle({
    super.key,
    required this.icon,
    required this.bg,
    this.iconColor = kInkBlack,
    this.size = 38,
    this.iconSize = 18,
  });

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        child: Icon(icon, size: iconSize, color: iconColor),
      );
}

// Card er color match kora blurred transparent pill button (solid white button er poriborte)
class GlassPillButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Color tintColor;
  final bool primary;
  final IconData? icon;
  final double height;

  const GlassPillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.tintColor = kPrimaryBlue,
    this.primary = true,
    this.icon,
    this.height = 44,
  });

  @override
  Widget build(BuildContext context) {
    final content = Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, color: Colors.white, size: 15),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // primary = luminous card-matched glass, secondary = deeper smoked glass
    return primary
        ? GlassSurface.tinted(
            tintColor: tintColor,
            onDark: true,
            borderRadius: 24,
            blur: 16,
            child: content,
          )
        : GlassSurface.dark(
            borderRadius: 24,
            blur: 14,
            child: content,
          );
  }
}

// Card er color er sathe match kora blurred translucent arrow circle
class GlassArrowBadge extends StatelessWidget {
  final Color tintColor;
  final bool onDark;
  final double size;
  final double iconSize;
  final IconData icon;

  const GlassArrowBadge({
    super.key,
    required this.tintColor,
    this.onDark = true,
    this.size = 38,
    this.iconSize = 16,
    this.icon = CupertinoIcons.arrow_up_right,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: GlassSurface.tinted(
          tintColor: tintColor,
          onDark: onDark,
          borderRadius: size / 2,
          blur: 14,
          child: Center(
            child: Icon(
              icon,
              size: iconSize,
              color: onDark ? Colors.white : kInkBlack,
            ),
          ),
        ),
      );
}

// Patient Quick Access ar Doctor Practice Overview duitar jonno unified tinted glass bento card
enum BentoPalette { cobalt, lavender, sky, peach, mint }

// pastel gradient bento card — Home ar Health Records er quick-access box gular jonno
class TintedBentoCard extends StatelessWidget {
  final String value;
  final String unit;
  final String title;
  final String sub;
  final BentoPalette palette;
  final VoidCallback onTap;

  const TintedBentoCard({
    super.key,
    required this.value,
    required this.unit,
    required this.title,
    required this.sub,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = palette == BentoPalette.cobalt;
    final (grad, tint, subInk, borderCol) = switch (palette) {
      BentoPalette.cobalt => (AppTheme.electricBlueGradient, kPrimaryBlue, Colors.white.withValues(alpha: 0.84), Colors.transparent),
      BentoPalette.lavender => (AppTheme.lavenderCardGradient, kLavenderAccent, kLavenderInk, kLavender),
      BentoPalette.sky => (AppTheme.skyCardGradient, kSky, kSkyInk, kSky),
      BentoPalette.peach => (AppTheme.peachCardGradient, kPeach, kPeachInk, kPeach),
      BentoPalette.mint => (AppTheme.mintCardGradient, kMint, kMintInk, kMint),
    };

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: (isDark ? kPrimaryBlue : tint).withValues(alpha: isDark ? 0.20 : 0.22),
            blurRadius: isDark ? 16 : 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: onTap,
            child: Container(
              decoration: BoxDecoration(
                gradient: grad,
                borderRadius: BorderRadius.circular(24),
                border: isDark ? null : Border.all(color: borderCol.withValues(alpha: 0.55), width: 1),
              ),
              child: Stack(
                children: [
                  // top-right specular orb jate glass arrow er backdrop blur ta real light refract kore
                  Positioned(
                    right: -18,
                    top: -20,
                    child: Container(
                      width: 82,
                      height: 82,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: isDark ? 0.16 : 0.38),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    value,
                                    style: AppTheme.display(
                                      fontSize: 25,
                                      fontWeight: FontWeight.w700,
                                      color: isDark ? Colors.white : kTextDark,
                                    ),
                                  ),
                                  Text(
                                    unit,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: subInk,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            GlassArrowBadge(tintColor: tint, onDark: isDark, size: 38, iconSize: 16),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          title,
                          style: AppTheme.display(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : kTextDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: subInk),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
