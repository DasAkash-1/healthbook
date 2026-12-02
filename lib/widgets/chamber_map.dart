import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:url_launcher/url_launcher.dart';

import '../models/app_models.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import 'app_ui.dart';

export '../screens/chamber_picker_screen.dart';

// default map center: Sylhet City
const LatLng kDefaultChamberCenter = LatLng(24.8949, 91.8687);

// Free OpenStreetMap tiles (kono API key lage na).
// CARTO free key thakle ei line change kore diyo:
// 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png?key=YOUR_KEY'
//
// 'https://tile.openstreetmap.org/){z}/{x}/{y}.png'- openstreetmap defaul;t er
const String kHealthbookTileUrl =
    'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png?key=cb1_5ji9_1_1c742a6bc17f8b05e8535901';
const String kHealthbookUserAgent = 'app.healthbook.sylhet';

// address theke Sylhet/BD area guess korar lookup table
const _kAreaLookup = {
  'kajolshah': LatLng(24.8989, 91.8558),
  'subhanighat': LatLng(24.8914, 91.8781),
  'ambarkhana': LatLng(24.9045, 91.8707),
  'amberkhana': LatLng(24.9045, 91.8707),
  'chouhatta': LatLng(24.8975, 91.8701),
  'rikabi': LatLng(24.8967, 91.8624),
  'mirabazar': LatLng(24.8962, 91.8805),
  'shibganj': LatLng(24.8966, 91.8891),
  'modina': LatLng(24.9108, 91.8484),
  'sunamganj': LatLng(25.0658, 91.3950),
  'dhanmondi': LatLng(23.7461, 90.3742),
  'gulshan': LatLng(23.7925, 90.4078),
  'uttara': LatLng(23.8759, 90.3795),
  'dhaka': LatLng(23.7509, 90.3935),
  'chattogram': LatLng(22.3569, 91.7832),
};

//
//
////
////
//// nearest dr search
const _dist = Distance();

// user ar doctor er chamber er distance km e ber kore (Haversine formula)
double distanceKm(LatLng user, Doctor doc) =>
    _dist.as(LengthUnit.Meter, user, chamberLatLngFor(doc)) / 1000.0;

// distance dekhanor jonno sundor text (e.g. "650 m" ba "1.4 km")
String formatDistance(double km) =>
    km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';

// sob doctor k shortest distance onujayi sort kore dey
List<Doctor> sortByNearest(List<Doctor> docs, LatLng user) =>
    [...docs]..sort((a, b) => distanceKm(user, a).compareTo(distanceKm(user, b)));


// address text theke Sylhet/BD area er coordinate ber kore
LatLng latLngForAddress(String? address) {
  final addr = (address ?? '').toLowerCase();
  for (final e in _kAreaLookup.entries) {
    if (addr.contains(e.key)) return e.value;
  }
  return kDefaultChamberCenter;
}

// doctor er exact lat/lng thakle seta dey, naile address dekhe area ber kore
LatLng chamberLatLngFor(Doctor doc) {
  if (doc.hasChamberCoordinates) return LatLng(doc.chamberLat!, doc.chamberLng!);
  final base = latLngForAddress('${doc.chamberAddress} ${doc.hospitalAffiliation}');
  // ek area te onek doctor thakle pin overlap na howar jonno choto offset
  final h = doc.id.hashCode;
  return LatLng(
    base.latitude + (((h & 0xFF) / 255.0) - 0.5) * 0.0026,
    base.longitude + ((((h >> 8) & 0xFF) / 255.0) - 0.5) * 0.0026,
  );
}



// map e user er current location dekhanor blue dot marker
class UserLocationDot extends StatelessWidget {
  const UserLocationDot({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 22,
    height: 22,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: kPrimaryBlue.withValues(alpha: 0.22), shape: BoxShape.circle),
    child: Container(
      decoration: BoxDecoration(
        color: kPrimaryBlue,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.2),
      ),
    ),
  );
}



////
////
//

String formatCoordinates(LatLng p) =>
    '${p.latitude.abs().toStringAsFixed(4)}° ${p.latitude >= 0 ? 'N' : 'S'}, '
        '${p.longitude.abs().toStringAsFixed(4)}° ${p.longitude >= 0 ? 'E' : 'W'}';

// sob map screen er common tile layer
TileLayer healthbookTileLayer() => TileLayer(
  urlTemplate: kHealthbookTileUrl,
  userAgentPackageName: kHealthbookUserAgent,
  maxNativeZoom: 19,
);

// map er upore floating white card style
BoxDecoration mapFloatDecoration({double radius = 24}) => BoxDecoration(
  color: kCard,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: kBorder),
  boxShadow: [BoxShadow(color: kInkBlack.withValues(alpha: 0.09), blurRadius: 16, offset: const Offset(0, 5))],
);

// map er +/- zoom buttons
Widget mapZoomControls(MapController ctrl) {
  void zoom(double d) {
    try { ctrl.move(ctrl.camera.center, (ctrl.camera.zoom + d).clamp(5.0, 18.0)); } catch (_) {}
  }
  return Column(children: [
    IosCircleButton(icon: CupertinoIcons.plus, size: 38, onTap: () => zoom(1.2)),
    const SizedBox(height: 8),
    IosCircleButton(icon: CupertinoIcons.minus, size: 38, onTap: () => zoom(-1.2)),
  ]);
}

// optional external Google Maps app e directions khule
// direct Google Maps app e turn-by-turn directions khule (kono API key lage na)
////
////
////
////
// exact red pin shoho Google Maps khule (off-road ba emulator e o error dey na)
Future<void> openChamberDirections(BuildContext ctx, {required LatLng point, String? label}) async {
  final lat = point.latitude.toStringAsFixed(6);
  final lng = point.longitude.toStringAsFixed(6);
  final clean = (label ?? 'Chamber').replaceAll(RegExp(r'[()]'), '').trim();
  final tag = Uri.encodeComponent(clean.isEmpty ? 'Chamber' : clean);

  // Android native geo intent -> exact pin + Google Maps er Directions button
  final geoUri = Uri.parse('geo:0,0?q=$lat,$lng($tag)');
  // iOS / browser fallback (comma automatically %2C encode hoy)
  final webUri = Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': '$lat,$lng'});

  var ok = false;
  try {
    ok = await launchUrl(geoUri, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok) ok = await launchUrl(webUri, mode: LaunchMode.externalApplication);

  if (!ok && ctx.mounted) {
    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('Location: ${formatCoordinates(point)}')));
  }
}



// doctor avatar ba location icon wala custom map pin
class DoctorMapPin extends StatelessWidget {
  final String name;
  final String? photoPath;
  final bool selected;
  final bool showAvatar;

  const DoctorMapPin({super.key, required this.name, this.photoPath, this.selected = false, this.showAvatar = true});

  @override
  Widget build(BuildContext context) {
    final ring = selected ? kPrimaryBlue : kOrange;
    final sz = selected ? 46.0 : 38.0;
    return AnimatedScale(
      scale: selected ? 1.08 : 1.0,
      duration: const Duration(milliseconds: 160),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: sz,
            height: sz,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: showAvatar ? Colors.white : ring,
              shape: BoxShape.circle,
              border: Border.all(
                color: showAvatar ? ring : Colors.white,
                width: showAvatar ? (selected ? 3 : 2.5) : 2,
              ),
              boxShadow: [BoxShadow(color: ring.withValues(alpha: 0.32), blurRadius: 10, offset: const Offset(0, 4))],
            ),
            child: showAvatar
                ? ProfileAvatar(name: name, photoPath: photoPath, radius: (sz - 10) / 2)
                : const Icon(CupertinoIcons.location_solid, size: 17, color: Colors.white),
          ),
          Transform.translate(
            offset: const Offset(0, -1),
            child: CustomPaint(size: const Size(12, 7), painter: _PinTail(ring)),
          ),
        ],
      ),
    );
  }
}

class _PinTail extends CustomPainter {
  final Color color;
  const _PinTail(this.color);

  @override
  void paint(Canvas canvas, Size s) {
    final p = Path()..moveTo(0, 0)..lineTo(s.width / 2, s.height)..lineTo(s.width, 0)..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PinTail old) => old.color != color;
}

// choto OSM credit badge
class MapAttributionBadge extends StatelessWidget {
  const MapAttributionBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.88), borderRadius: BorderRadius.circular(8), border: Border.all(color: kBorder)),
    child: const Text('© OpenStreetMap', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: kTextSub)),
  );
}

// Doctor Details ar Edit Profile er choto rounded map card
class ChamberMapPreview extends StatelessWidget {
  final LatLng point;
  final String title;
  final String? doctorPhotoPath;
  final double height;
  final bool interactive;
  final VoidCallback? onExpandTap;
  final String? actionLabel;

  const ChamberMapPreview({
    super.key,
    required this.point,
    required this.title,
    this.doctorPhotoPath,
    this.height = 184,
    this.interactive = true,
    this.onExpandTap,
    this.actionLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(color: kPrimaryBlueSoft, borderRadius: BorderRadius.circular(22)),
      foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: kBorder)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          children: [
            FlutterMap(
              key: ValueKey('m_${point.latitude.toStringAsFixed(5)}_${point.longitude.toStringAsFixed(5)}'),
              options: MapOptions(
                initialCenter: point,
                initialZoom: 15.2,
                minZoom: 5,
                maxZoom: 18,
                interactionOptions: InteractionOptions(
                  flags: interactive ? (InteractiveFlag.all & ~InteractiveFlag.rotate) : InteractiveFlag.none,
                ),
                onTap: !interactive && onExpandTap != null ? (_, _) => onExpandTap!() : null,
              ),
              children: [
                healthbookTileLayer(),
                MarkerLayer(markers: [
                  Marker(
                    point: point,
                    width: 56,
                    height: 60,
                    alignment: Alignment.topCenter,
                    child: DoctorMapPin(name: title, photoPath: doctorPhotoPath, selected: true, showAvatar: doctorPhotoPath?.isNotEmpty == true),
                  ),
                ]),
              ],
            ),
            if (onExpandTap != null)
              Positioned(
                top: 10,
                right: 10,
                child: GestureDetector(
                  onTap: onExpandTap,
                  child: Container(
                    padding: actionLabel != null ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8) : const EdgeInsets.all(9),
                    decoration: mapFloatDecoration(radius: 20),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(actionLabel != null ? CupertinoIcons.map_pin_ellipse : CupertinoIcons.arrow_up_left_arrow_down_right, size: 14, color: kPrimaryBlue),
                        if (actionLabel != null) ...[
                          const SizedBox(width: 6),
                          Text(actionLabel!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kTextDark)),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            const Positioned(left: 10, bottom: 10, child: MapAttributionBadge()),
          ],
        ),
      ),
    );
  }
}

// full-screen interactive Chamber Viewer (Doctor Details -> Full map)
class ChamberMapViewerScreen extends StatelessWidget {
  final Doctor doctor;
  final LatLng point;

  const ChamberMapViewerScreen({super.key, required this.doctor, required this.point});

  @override
  Widget build(BuildContext context) {
    final mapCtrl = MapController();
    final address = doctor.chamberAddress.trim().isNotEmpty
        ? doctor.chamberAddress.trim()
        : (doctor.hospitalAffiliation.trim().isNotEmpty ? doctor.hospitalAffiliation.trim() : formatCoordinates(point));

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: Stack(
          children: [
            FlutterMap(
              mapController: mapCtrl,
              options: MapOptions(
                initialCenter: point,
                initialZoom: 16,
                minZoom: 5,
                maxZoom: 18,
                interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
              ),
              children: [
                healthbookTileLayer(),
                MarkerLayer(markers: [
                  Marker(point: point, width: 60, height: 64, alignment: Alignment.topCenter, child: DoctorMapPin(name: doctor.name, photoPath: doctor.profilePhotoPath, selected: true)),
                ]),
              ],
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Row(
                  children: [
                    IosCircleButton(icon: CupertinoIcons.chevron_back, onTap: () => Navigator.pop(context)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: mapFloatDecoration(),
                        child: Text('${doctor.name} • Chamber', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: AppTheme.display(fontSize: 15, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    IosCircleButton(icon: CupertinoIcons.location_fill, iconColor: kPrimaryBlue, onTap: () => mapCtrl.move(point, 16)),
                  ],
                ),
              ),
            ),
            Positioned(right: 16, bottom: 186, child: mapZoomControls(mapCtrl)),
            const Positioned(left: 16, bottom: 184, child: MapAttributionBadge()),
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: mapFloatDecoration(),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        ProfileAvatar(name: doctor.name, photoPath: doctor.profilePhotoPath, radius: 21),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(doctor.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.display(fontSize: 16, fontWeight: FontWeight.w700)),
                            Text(doctor.specialty, style: const TextStyle(fontSize: 12.5, color: kTextSub)),
                          ]),
                        ),
                      ]),
                      const SizedBox(height: 9),
                      Row(children: [
                        const Icon(CupertinoIcons.location_solid, size: 14, color: kPrimaryBlue),
                        const SizedBox(width: 6),
                        Expanded(child: Text(address, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: kTextDark))),
                      ]),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(child: OutlinedButton(onPressed: () => mapCtrl.move(point, 16), child: const Text('Center Pin'))),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => openChamberDirections(context, point: point, label: address),
                            icon: const Icon(CupertinoIcons.arrow_turn_up_right, size: 15),
                            label: const Text('Directions'),
                          ),
                        ),
                      ]),
                    ],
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