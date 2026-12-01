import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../services/clinic_store.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import 'doctor_detail_screen.dart';

// Unified Black - Electric Blue - White Specialist Directory
class DoctorDirectoryScreen extends StatefulWidget {
  final String? initialSpecialty;
  const DoctorDirectoryScreen({super.key, this.initialSpecialty});

  @override
  State<DoctorDirectoryScreen> createState() => _DoctorDirectoryScreenState();
}

class _DoctorDirectoryScreenState extends State<DoctorDirectoryScreen> {
  String _query = '';
  String? _specialty;
  bool _availableOnly = false;

  @override
  void initState() {
    super.initState();
    _specialty = widget.initialSpecialty;
  }

  List<DateTime> _nextSlotsFor(String docId) {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    for (var i = 0; i < kBookingWindowDays; i++) {
      final slots = clinicStore.availableSlotsOn(docId, start.add(Duration(days: i)));
      if (slots.isNotEmpty) return slots.take(3).toList();
    }
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    final found = clinicStore.searchDoctors(
      query: _query,
      specialty: _specialty,
      availableOnly: _availableOnly,
    );
    final doctors = [
      ...found.where((d) => clinicStore.isVerified(d.id)),
      ...found.where((d) => !clinicStore.isVerified(d.id)),
    ];
    final verifiedAll = clinicStore.doctors.where((d) => clinicStore.isVerified(d.id)).toList();

    return Scaffold(
      backgroundColor: kCard,
      body: Container(
        decoration: const BoxDecoration(gradient: AppTheme.softBlueBackdrop),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                child: Row(
                  children: [
                    IosCircleButton(
                      icon: CupertinoIcons.chevron_back,
                      onTap: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Text(
                        'Specialists',
                        textAlign: TextAlign.center,
                        style: AppTheme.display(fontSize: 20, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 42),
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: kCard,
                    hintText: 'Search doctor or specialty',
                    prefixIcon: const Icon(CupertinoIcons.search, color: kInkBlack, size: 19),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(CupertinoIcons.xmark_circle_fill, size: 18, color: kTextMuted),
                            onPressed: () => setState(() => _query = ''),
                          )
                        : null,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30),
                      borderSide: const BorderSide(color: kBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30),
                      borderSide: const BorderSide(color: kBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30),
                      borderSide: const BorderSide(color: kPrimaryBlue, width: 1.6),
                    ),
                  ),
                ),
              ),

              if (verifiedAll.isNotEmpty) ...[
                SizedBox(
                  height: 76,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: verifiedAll.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 14),
                    itemBuilder: (_, i) {
                      final d = verifiedAll[i];
                      final avail = clinicStore.hasAvailability(d.id);
                      return GestureDetector(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => DoctorDetailScreen(doctor: d)),
                        ).then((_) {
                          if (mounted) setState(() {});
                        }),
                        child: Column(
                          children: [
                            Stack(
                              children: [
                                ProfileAvatar(name: d.name, photoPath: d.profilePhotoPath, radius: 26),
                                if (avail)
                                  Positioned(
                                    right: 1,
                                    bottom: 1,
                                    child: Container(
                                      width: 12,
                                      height: 12,
                                      decoration: BoxDecoration(
                                        color: kPrimaryBlue,
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.white, width: 2),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            SizedBox(
                              width: 58,
                              child: Text(
                                d.name.replaceFirst('Dr. ', '').split(' ').first,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: kTextDark),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
              ],

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: kCanvas,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Row(
                    children: [
                      _seg('All Doctors', !_availableOnly, () => setState(() => _availableOnly = false)),
                      _seg('Available Now', _availableOnly, () => setState(() => _availableOnly = true)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: [
                    _specChip('All', _specialty == null, () => setState(() => _specialty = null)),
                    for (final s in clinicStore.specialties)
                      _specChip(s, _specialty == s, () => setState(() => _specialty = s)),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              Expanded(
                child: doctors.isEmpty
                    ? EmptyStateBox(
                        icon: CupertinoIcons.search,
                        title: 'No specialists found',
                        subtitle: 'Try another search keyword or clear filters.',
                        actionLabel: 'Reset',
                        onAction: () => setState(() {
                          _query = '';
                          _specialty = null;
                          _availableOnly = false;
                        }),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 2, 20, 24),
                        itemCount: doctors.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 14),
                        itemBuilder: (_, i) => _doctorCard(doctors[i]),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _seg(String text, bool active, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: active ? kInkBlack : Colors.transparent,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : kTextSub,
              ),
            ),
          ),
        ),
      );

  Widget _specChip(String label, bool sel, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: sel ? kPrimaryBlue : kCanvas,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: sel ? kPrimaryBlue : kBorder),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: sel ? Colors.white : kTextDark,
              ),
            ),
          ),
        ),
      );

  Widget _doctorCard(Doctor doc) {
    final verified = clinicStore.isVerified(doc.id);
    final slots = verified ? _nextSlotsFor(doc.id) : const <DateTime>[];
    final fee = slots.isNotEmpty ? clinicStore.feeForSlot(doc.id, slots.first) : null;

    return Container(
      decoration: BoxDecoration(
        color: kCanvas,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kBorder.withValues(alpha: 0.75)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: verified
            ? () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => DoctorDetailScreen(doctor: doc)),
                ).then((_) {
                  if (mounted) setState(() {});
                })
            : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DoctorPortrait(
                name: doc.name,
                photoPath: doc.profilePhotoPath,
                width: 82,
                height: 98,
                radius: 18,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            doc.name,
                            style: AppTheme.display(fontSize: 16.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (verified)
                          const Icon(CupertinoIcons.checkmark_seal_fill, size: 17, color: kPrimaryBlue),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${doc.specialty}${doc.yearsOfExperience > 0 ? ' • ${doc.yearsOfExperience}+ yrs' : ''}',
                      style: const TextStyle(fontSize: 13, color: kTextSub, fontWeight: FontWeight.w500),
                    ),
                    if (doc.chamberAddress.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          const Icon(CupertinoIcons.location_solid, size: 13, color: kTextMuted),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              doc.chamberAddress,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: kTextMuted),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    if (!verified)
                      const StatusPill(label: 'Verification Pending', bg: kBgWarning, fg: kTextWarning)
                    else
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              children: [
                                for (int i = 0; i < slots.length; i++)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: i == 0 ? kPrimaryBlue : kCard,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      '${two(slots[i].hour)}:${two(slots[i].minute)}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: i == 0 ? Colors.white : kTextDark,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (fee != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: kInkBlack,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                formatBdt(fee),
                                style: const TextStyle(
                                    color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
