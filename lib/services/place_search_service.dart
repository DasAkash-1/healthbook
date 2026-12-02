////
// [place_search_service.dart] free OpenStreetMap Photon API (photon.komoot.io) diye Sylhet-biased place search ar tap-to-address reverse geocoding kore
//
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart' hide Path;

// search result ba pin kora jaygar data model
class PlaceResult {
  final String title;
  final String subtitle;
  final LatLng point;

  const PlaceResult({required this.title, required this.subtitle, required this.point});

  // puro address string banay (chamber address e auto-fill korar jonno)
  String get fullAddress => subtitle.isEmpty ? title : '$title, $subtitle';
}

// Photon (OpenStreetMap) diye free place search ar reverse geocode — kono API key lage na
class PlaceSearchService {
  static const _host = 'photon.komoot.io';
  static const _headers = {'User-Agent': 'app.healthbook.sylhet'};

  // Sylhet bias diye real hospital, clinic ba area search kore
  // free Photon OpenStreetMap API diye Sylhet-biased location suggestion ane
  static Future<List<PlaceResult>> search(String query, {LatLng? bias}) async {
    final q = query.trim();
    if (q.length < 2) return const [];
    final uri = Uri.https(_host, '/api/', {
      'q': q,
      'limit': '6',
      'lat': '${bias?.latitude ?? 24.8949}',
      'lon': '${bias?.longitude ?? 91.8687}',
    });
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return const [];
      final features = (jsonDecode(res.body)['features'] as List<dynamic>? ?? const []);
      return features.whereType<Map<String, dynamic>>().map(_parse).whereType<PlaceResult>().toList();
    } catch (_) {
      return const [];
    }
  }

  // map e tap korle lat/lng theke sundor address ber kore ane
  static Future<String?> reverse(LatLng point) async {
    final uri = Uri.https(_host, '/reverse', {
      'lat': '${point.latitude}',
      'lon': '${point.longitude}',
      'limit': '1',
    });
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return null;
      final features = (jsonDecode(res.body)['features'] as List<dynamic>? ?? const []);
      if (features.isEmpty) return null;
      return _parse(features.first as Map<String, dynamic>)?.fullAddress;
    } catch (_) {
      return null;
    }
  }

  static PlaceResult? _parse(Map<String, dynamic> f) {
    final coords = (f['geometry']?['coordinates'] as List<dynamic>?);
    if (coords == null || coords.length < 2) return null;
    final p = (f['properties'] as Map<String, dynamic>? ?? const {});
    final parts = [
      p['street'], p['district'] ?? p['locality'], p['city'] ?? p['county'], p['country'],
    ].whereType<String>().map((s) => s.trim()).where((s) => s.isNotEmpty).toSet().toList();

    final title = (p['name'] as String?)?.trim().isNotEmpty == true
        ? (p['name'] as String).trim()
        : (parts.isNotEmpty ? parts.removeAt(0) : 'Selected Location');
    parts.remove(title);
    return PlaceResult(
      title: title,
      subtitle: parts.join(', '),
      point: LatLng((coords[1] as num).toDouble(), (coords[0] as num).toDouble()),
    );
  }
}
