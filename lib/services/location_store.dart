////
// [location_store.dart] user er home pin ar temporary search pin memory te dhore rakhe + Haversine formula diye nearest doctor distance ber kore
//
import 'package:latlong2/latlong.dart' hide Path;

import '../models/app_models.dart';

// default map center: Sylhet City
const LatLng kDefaultChamberCenter = LatLng(24.8949, 91.8687);

// address text theke Sylhet/BD area guess korar lookup table
const Map<String, LatLng> _kAreaLookup = {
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

const _dist = Distance();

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

// user ar doctor er chamber er distance km e ber kore (Haversine formula)
// latlong2 er Haversine formula diye user pin ar doctor chamber er exact distance (km) ber kore
double distanceKm(LatLng user, Doctor doc) =>
    _dist.as(LengthUnit.Meter, user, chamberLatLngFor(doc)) / 1000.0;

// distance sundor kore format kore (e.g. "650 m" ba "1.4 km")
String formatDistance(double km) =>
    km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';

// sob doctor k shortest distance onujayi sort kore dey
// sobar cheye kacher doctor k upore rekhe list sort kore
List<Doctor> sortByNearest(List<Doctor> docs, LatLng user) =>
    [...docs]..sort((a, b) => distanceKm(user, a).compareTo(distanceKm(user, b)));

// user er saved profile location + custom search location screen change holeo dhore rakhe
// app jure user er saved home pin ar temporary search pin persistent rakhe
class LocationStore {
  String? _userId;
  LatLng? _profilePoint;
  String _profileLabel = '';
  LatLng? _customPoint;
  String? _customLabel;

  // active location: custom search select kora thakle seta, naile profile location
  LatLng get activePoint => _customPoint ?? _profilePoint ?? kDefaultChamberCenter;
  String get activeLabel => _customLabel ?? (_profileLabel.isNotEmpty ? _profileLabel : 'Zindabazar, Sylhet');
  bool get isCustom => _customPoint != null;

  // login ba user change hole profile location load kore (same user hole custom search reset kore na)
  void syncFromUser(AppUser? user) {
    if (user == null) {
      reset();
      return;
    }
    if (_userId != user.id) {
      _userId = user.id;
      _customPoint = null;
      _customLabel = null;
    }
    _profileLabel = user.homeAddress?.trim() ?? '';
    _profilePoint = user.hasHomeCoordinates
        ? LatLng(user.homeLat!, user.homeLng!)
        : (_profileLabel.isNotEmpty ? latLngForAddress(_profileLabel) : null);
  }

  // Edit Profile e location save korle profile point update kore
  void setProfileLocation(LatLng point, String label) {
    _profilePoint = point;
    _profileLabel = label.trim();
    _customPoint = null;
    _customLabel = null;
  }

  // Search tab e custom location pick korle screen change holeo eta save thakbe
  void setSearchLocation(LatLng point, String label) {
    _customPoint = point;
    _customLabel = label.trim();
  }

  // custom search bad diye abar profile er saved location e fire jay
  void useProfileLocation() {
    _customPoint = null;
    _customLabel = null;
  }

  void reset() {
    _userId = null;
    _profilePoint = null;
    _profileLabel = '';
    _customPoint = null;
    _customLabel = null;
  }
}

final LocationStore locationStore = LocationStore();
