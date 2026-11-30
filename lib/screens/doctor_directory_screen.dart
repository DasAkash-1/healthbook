import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../services/clinic_store.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import 'doctor_detail_screen.dart';

// searchable specialist directory (Black-Blue-White theme + doctor portraits)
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
      body: Container(
        decoration: const BoxDecoration(gradient: AppTheme.softBlueBackdrop),
        child: SafeArea(
          child: Column(
            children: [
              // top iOS header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                child: Row(
                  children: [
                    IosCircleButton(
                      icon: CupertinoIcons.chevron_back,
                      onTap: () => Navigator.pop(context),
                    ),
                    const Expanded(
                      child: Text(
                        'Specialists',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kTextDark),
                      ),
                    ),
                    const SizedBox(width: 42),
                  ],
                ),
              ),

              // pill search bar with iOS search icon
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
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

              // quick doctor avatar strip (reference right-screen style)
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
                const SizedBox(height: 10),
              ],

              // All / Available segmented pill (Black active / White inactive)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: kCard,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: kBorder),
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

              // specialty pills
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
              const SizedBox(height: 12),

              // doctor cards with portraits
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
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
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
              color: sel ? kPrimaryBlue : kCard,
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

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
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
              // same photo shown on card AND large on DoctorDetailScreen
              DoctorPortrait(
                name: doc.name,
                photoPath: doc.profilePhotoPath,
                width: 78,
                height: 92,
                radius: 16,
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
                            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: kTextDark),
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
                                      color: i == 0 ? kPrimaryBlue : kCanvas,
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
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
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
