import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';

import '../models/app_models.dart';
import '../services/auth_service.dart';
import '../services/clinic_store.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import '../widgets/chamber_map.dart';
import 'doctor_detail_screen.dart';

// Specialist Directory — List, Map ar Nearest Doctor filter (locationStore e save thake)
class DoctorDirectoryScreen extends StatefulWidget {
  final String? initialSpecialty;
  const DoctorDirectoryScreen({super.key, this.initialSpecialty});

  @override
  State<DoctorDirectoryScreen> createState() => _DoctorDirectoryScreenState();
}

class _DoctorDirectoryScreenState extends State<DoctorDirectoryScreen> {
  final _mapCtrl = MapController();
  String _query = '';
  String? _specialty;
  int _tab = 0; // 0 = All, 1 = Available, 2 = Nearest
  bool _mapView = false;
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    _specialty = widget.initialSpecialty;
    // profile location load kore (same user hole custom search location reset kore na)
    locationStore.syncFromUser(authService.currentUser);
  }

  // Search tab theke custom location pick kore (screen change holeo locationStore e thake)
  Future<void> _pickMyLocation() async {
    final res = await Navigator.push<ChamberPickResult>(
      context,
      MaterialPageRoute(
        builder: (_) => ChamberLocationPickerScreen(
          initialPoint: locationStore.activePoint,
          initialAddress: locationStore.activeLabel,
        ),
      ),
    );
    if (res == null || !mounted) return;
    final label = (res.address?.trim().isNotEmpty == true)
        ? res.address!.trim()
        : formatCoordinates(res.point);
    setState(() {
      locationStore.setSearchLocation(res.point, label);
      _tab = 2; // location set korlei auto Nearest e sort hobe
    });
    if (_mapView) {
      try { _mapCtrl.move(locationStore.activePoint, 14.2); } catch (_) {}
    }
  }

  // doctor er upcoming prothom 3 ta khali slot ber kore
  List<DateTime> _nextSlots(String docId) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (var i = 0; i < kBookingWindowDays; i++) {
      final slots = clinicStore.availableSlotsOn(docId, today.add(Duration(days: i)));
      if (slots.isNotEmpty) return slots.take(3).toList();
    }
    return const [];
  }

  void _openDoctor(Doctor doc) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => DoctorDetailScreen(doctor: doc)))
        .then((_) { if (mounted) setState(() {}); });
  }

  void _focusPin(Doctor doc) {
    setState(() => _selectedId = doc.id);
    try { _mapCtrl.move(chamberLatLngFor(doc), 15.2); } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final userPoint = locationStore.activePoint;
    final found = clinicStore.searchDoctors(query: _query, specialty: _specialty, availableOnly: _tab == 1);
    // Nearest tab e thakle shortest distance onujayi sort, naile verified age
    final doctors = _tab == 2
        ? sortByNearest(found, userPoint)
        : [...found.where((d) => clinicStore.isVerified(d.id)), ...found.where((d) => !clinicStore.isVerified(d.id))];
    final verifiedAll = clinicStore.doctors.where((d) => clinicStore.isVerified(d.id)).toList();
    final selectedDoc = doctors.isEmpty ? null : doctors.firstWhere((d) => d.id == _selectedId, orElse: () => doctors.first);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: kCard,
        body: Container(
          decoration: const BoxDecoration(gradient: AppTheme.softBlueBackdrop),
          child: SafeArea(
            child: Column(
              children: [
                // top header + list/map toggle button
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                  child: Row(children: [
                    IosCircleButton(icon: CupertinoIcons.chevron_back, onTap: () => Navigator.pop(context)),
                    Expanded(
                      child: Text(
                        _mapView ? 'Nearby Chambers' : 'Specialists',
                        textAlign: TextAlign.center,
                        style: AppTheme.display(fontSize: 20, fontWeight: FontWeight.w700),
                      ),
                    ),
                    IosCircleButton(
                      icon: _mapView ? CupertinoIcons.list_bullet : CupertinoIcons.map,
                      bgColor: _mapView ? kPrimaryBlue : kCard,
                      borderColor: _mapView ? kPrimaryBlue : kBorder,
                      iconColor: _mapView ? Colors.white : kInkBlack,
                      onTap: () => setState(() {
                        _mapView = !_mapView;
                        if (_mapView && _selectedId == null && doctors.isNotEmpty) _selectedId = doctors.first.id;
                      }),
                    ),
                  ]),
                ),

                // search bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: kCard,
                      hintText: 'Search doctor, specialty or area',
                      prefixIcon: const Icon(CupertinoIcons.search, color: kInkBlack, size: 19),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(icon: const Icon(CupertinoIcons.xmark_circle_fill, size: 18, color: kTextMuted), onPressed: () => setState(() => _query = ''))
                          : null,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: const BorderSide(color: kBorder)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: const BorderSide(color: kBorder)),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: const BorderSide(color: kPrimaryBlue, width: 1.6)),
                    ),
                  ),
                ),

                // user er active location strip (custom pick korle screen change holeo thake)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: GestureDetector(
                    onTap: _pickMyLocation,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                      decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(20), border: Border.all(color: kBorder)),
                      child: Row(children: [
                        const Icon(CupertinoIcons.location_fill, size: 14, color: kPrimaryBlue),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text('Near ${locationStore.activeLabel}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: kTextDark)),
                        ),
                        if (locationStore.isCustom) ...[
                          GestureDetector(
                            onTap: () {
                              setState(() => locationStore.useProfileLocation());
                              if (_mapView) {
                                try { _mapCtrl.move(locationStore.activePoint, 14.2); } catch (_) {}
                              }
                            },
                            child: const Text('My Home', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kTextSub)),
                          ),
                          const SizedBox(width: 10),
                        ],
                        const Text('Change', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kPrimaryBlue)),
                      ]),
                    ),
                  ),
                ),

                // verified doctor avatar strip (list mode e dekhay)
                if (!_mapView && verifiedAll.isNotEmpty) ...[
                  SizedBox(
                    height: 76,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: verifiedAll.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 14),
                      itemBuilder: (_, i) {
                        final d = verifiedAll[i];
                        return GestureDetector(
                          onTap: () => _openDoctor(d),
                          child: Column(children: [
                            Stack(children: [
                              ProfileAvatar(name: d.name, photoPath: d.profilePhotoPath, radius: 26),
                              if (clinicStore.hasAvailability(d.id))
                                Positioned(
                                  right: 1,
                                  bottom: 1,
                                  child: Container(
                                    width: 12,
                                    height: 12,
                                    decoration: BoxDecoration(color: kPrimaryBlue, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                                  ),
                                ),
                            ]),
                            const SizedBox(height: 5),
                            SizedBox(
                              width: 58,
                              child: Text(d.name.replaceFirst('Dr. ', '').split(' ').first, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: kTextDark)),
                            ),
                          ]),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                ],

                // All / Available / Nearest segmented toggle
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(color: kCanvas, borderRadius: BorderRadius.circular(28)),
                    child: Row(children: [
                      _seg('All', _tab == 0, () => setState(() => _tab = 0)),
                      _seg('Available', _tab == 1, () => setState(() => _tab = 1)),
                      _seg('Nearest', _tab == 2, () => setState(() => _tab = 2)),
                    ]),
                  ),
                ),
                const SizedBox(height: 10),

                // specialty filter chips
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    children: [
                      _chip('All', _specialty == null, () => setState(() => _specialty = null)),
                      for (final s in clinicStore.specialties) _chip(s, _specialty == s, () => setState(() => _specialty = s)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // list view ba interactive map view
                Expanded(
                  child: doctors.isEmpty
                      ? EmptyStateBox(
                          icon: CupertinoIcons.search,
                          title: 'No specialists found',
                          subtitle: 'Try another search keyword or clear filters.',
                          actionLabel: 'Reset',
                          onAction: () => setState(() { _query = ''; _specialty = null; _tab = 0; }),
                        )
                      : (_mapView
                          ? _mapSection(doctors, selectedDoc)
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(20, 2, 20, 24),
                              itemCount: doctors.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 14),
                              itemBuilder: (_, i) => _doctorCard(doctors[i], isClosest: _tab == 2 && i == 0),
                            )),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // multi-pin interactive map view (user er iOS blue beacon + doctor pins)
  Widget _mapSection(List<Doctor> doctors, Doctor? selected) {
    final userPoint = locationStore.activePoint;
    final center = selected != null ? chamberLatLngFor(selected) : userPoint;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Container(
        decoration: BoxDecoration(color: kPrimaryBlueSoft, borderRadius: BorderRadius.circular(26)),
        foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(26), border: Border.all(color: kBorder)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: Stack(
            children: [
              FlutterMap(
                mapController: _mapCtrl,
                options: MapOptions(
                  initialCenter: center,
                  initialZoom: doctors.length == 1 ? 15.2 : 13.8,
                  minZoom: 5,
                  maxZoom: 18,
                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                ),
                children: [
                  healthbookTileLayer(),
                  MarkerLayer(markers: [
                    // user er standard iOS/Google blue beacon
                    Marker(point: userPoint, width: 40, height: 40, child: const UserLocationDot()),
                    // doctor chamber pins
                    for (final d in doctors)
                      Marker(
                        point: chamberLatLngFor(d),
                        width: selected?.id == d.id ? 60 : 50,
                        height: selected?.id == d.id ? 64 : 54,
                        alignment: Alignment.topCenter,
                        child: GestureDetector(
                          onTap: () => _focusPin(d),
                          child: DoctorMapPin(name: d.name, photoPath: d.profilePhotoPath, selected: selected?.id == d.id),
                        ),
                      ),
                  ]),
                ],
              ),
              Positioned(
                top: 12,
                left: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: mapFloatDecoration(radius: 20),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(CupertinoIcons.location_solid, size: 13, color: kPrimaryBlue),
                    const SizedBox(width: 6),
                    Text('${doctors.length} chamber${doctors.length == 1 ? '' : 's'}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kTextDark)),
                  ]),
                ),
              ),
              Positioned(top: 12, right: 12, child: mapZoomControls(_mapCtrl)),
              Positioned(left: 12, bottom: selected != null ? 138 : 12, child: const MapAttributionBadge()),
              if (selected != null) Positioned(left: 12, right: 12, bottom: 12, child: _mapPreviewCard(selected)),
            ],
          ),
        ),
      ),
    );
  }

  // map er niche selected doctor er floating preview card + distance badge
  Widget _mapPreviewCard(Doctor doc) {
    final verified = clinicStore.isVerified(doc.id);
    final slots = verified ? _nextSlots(doc.id) : const <DateTime>[];
    final fee = slots.isNotEmpty ? clinicStore.feeForSlot(doc.id, slots.first) : 800.0;
    final km = formatDistance(distanceKm(locationStore.activePoint, doc));

    return GestureDetector(
      onTap: verified ? () => _openDoctor(doc) : null,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: mapFloatDecoration(radius: 22),
        child: Row(children: [
          DoctorPortrait(name: doc.name, photoPath: doc.profilePhotoPath, width: 70, height: 84, radius: 16),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(child: Text(doc.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.display(fontSize: 15.5, fontWeight: FontWeight.w700))),
                if (verified) const Icon(CupertinoIcons.checkmark_seal_fill, size: 15, color: kPrimaryBlue),
              ]),
              Text('${doc.specialty}${doc.yearsOfExperience > 0 ? ' • ${doc.yearsOfExperience}+ yrs' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: kTextSub)),
              if (doc.chamberAddress.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(doc.chamberAddress, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kTextMuted)),
                ),
              const SizedBox(height: 8),
              Row(children: [
                if (fee != null) _pill(formatBdt(fee), kInkBlack, Colors.white),
                const SizedBox(width: 6),
                _pill(km, kBgSuccess, kTextSuccess),
                const Spacer(),
                const CircleAvatar(radius: 14, backgroundColor: kPrimaryBlue, child: Icon(CupertinoIcons.arrow_up_right, size: 14, color: Colors.white)),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _doctorCard(Doctor doc, {bool isClosest = false}) {
    final verified = clinicStore.isVerified(doc.id);
    final slots = verified ? _nextSlots(doc.id) : const <DateTime>[];
    final fee = slots.isNotEmpty ? clinicStore.feeForSlot(doc.id, slots.first) : null;
    final km = formatDistance(distanceKm(locationStore.activePoint, doc));

    return Container(
      decoration: BoxDecoration(color: kCanvas, borderRadius: BorderRadius.circular(24), border: Border.all(color: isClosest ? kPrimaryBlue : kBorder.withValues(alpha: 0.75))),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: verified ? () => _openDoctor(doc) : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            DoctorPortrait(name: doc.name, photoPath: doc.profilePhotoPath, width: 82, height: 98, radius: 18),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(doc.name, style: AppTheme.display(fontSize: 16.5, fontWeight: FontWeight.w700))),
                  if (verified) const Icon(CupertinoIcons.checkmark_seal_fill, size: 17, color: kPrimaryBlue),
                ]),
                Text('${doc.specialty}${doc.yearsOfExperience > 0 ? ' • ${doc.yearsOfExperience}+ yrs' : ''}', style: const TextStyle(fontSize: 13, color: kTextSub, fontWeight: FontWeight.w500)),
                const SizedBox(height: 5),
                Row(children: [
                  const Icon(CupertinoIcons.location_solid, size: 13, color: kPrimaryBlue),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      doc.chamberAddress.isNotEmpty ? doc.chamberAddress : 'Sylhet Chamber',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: kTextMuted),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _pill(isClosest ? 'Nearest • $km' : km, isClosest ? kBgSuccess : kPrimaryBlueSoft, isClosest ? kTextSuccess : kPrimaryBlue),
                ]),
                const SizedBox(height: 10),
                if (!verified)
                  const StatusPill(label: 'Verification Pending', bg: kBgWarning, fg: kTextWarning)
                else
                  Row(children: [
                    Expanded(
                      child: Wrap(spacing: 6, children: [
                        for (int i = 0; i < slots.length; i++)
                          _pill('${two(slots[i].hour)}:${two(slots[i].minute)}', i == 0 ? kPrimaryBlue : kCard, i == 0 ? Colors.white : kTextDark),
                      ]),
                    ),
                    if (fee != null) _pill(formatBdt(fee), kInkBlack, Colors.white),
                  ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _pill(String label, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(11)),
        child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: fg)),
      );

  Widget _seg(String text, bool active, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(color: active ? kInkBlack : Colors.transparent, borderRadius: BorderRadius.circular(24)),
            child: Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: active ? Colors.white : kTextSub)),
          ),
        ),
      );

  Widget _chip(String label, bool sel, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: sel ? kPrimaryBlue : kCanvas, borderRadius: BorderRadius.circular(20), border: Border.all(color: sel ? kPrimaryBlue : kBorder)),
            child: Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: sel ? Colors.white : kTextDark)),
          ),
        ),
      );
}
