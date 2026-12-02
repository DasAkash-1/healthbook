////
// [chamber_picker_screen.dart] interactive Photon place search + tap-to-pin map screen (doctor chamber ar patient home/search location pick korar jonno)
//
import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../services/place_search_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../widgets/app_ui.dart';
import '../widgets/chamber_map.dart';

// Sylhet/Dhaka quick area jump buttons
const _kQuickAreas = [
  (label: 'Zindabazar', point: LatLng(24.8949, 91.8687)),
  (label: 'Kajolshah', point: LatLng(24.8989, 91.8558)),
  (label: 'Subhanighat', point: LatLng(24.8914, 91.8781)),
  (label: 'Ambarkhana', point: LatLng(24.9045, 91.8707)),
  (label: 'Chouhatta', point: LatLng(24.8975, 91.8701)),
  (label: 'Dhaka', point: LatLng(23.7509, 90.3935)),
];

// picker close korle pin coordinate + auto-filled address return kore
class ChamberPickResult {
  final LatLng point;
  final String? address;
  const ChamberPickResult({required this.point, this.address});
}

// Doctor chamber pin picker — real Photon place search + tap-to-pin + auto address fill
class ChamberLocationPickerScreen extends StatefulWidget {
  final LatLng initialPoint;
  final String? initialAddress;

  const ChamberLocationPickerScreen({super.key, required this.initialPoint, this.initialAddress});

  @override
  State<ChamberLocationPickerScreen> createState() => _ChamberLocationPickerScreenState();
}

class _ChamberLocationPickerScreenState extends State<ChamberLocationPickerScreen> {
  final _mapCtrl = MapController();
  final _searchCtrl = TextEditingController();
  late LatLng _picked = widget.initialPoint;
  late String? _address = widget.initialAddress?.trim().isNotEmpty == true ? widget.initialAddress!.trim() : null;

  Timer? _debounce;
  List<PlaceResult> _results = const [];
  bool _searching = false;
  bool _loadingAddr = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  // type korle 380ms pore Photon API te real hospital/clinic search kore
  // 400ms debounce diye Photon place search call kore jate protita keystroke e API spam na hoy
  void _onSearch(String text) {
    _debounce?.cancel();
    if (text.trim().length < 2) {
      setState(() { _results = const []; _searching = false; });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 380), () async {
      final list = await PlaceSearchService.search(text, bias: _picked);
      if (mounted) setState(() { _results = list; _searching = false; });
    });
  }

  // search list theke jayga select korle pin oi jaygay move kore
  void _pickPlace(PlaceResult p) {
    FocusScope.of(context).unfocus();
    setState(() {
      _picked = p.point;
      _address = p.fullAddress;
      _searchCtrl.text = p.title;
      _results = const [];
    });
    _mapCtrl.move(p.point, 16);
  }

  // map e tap korle pin boshay + reverse geocode kore address ber kore
  // map e tap korle pin move kore ar reverse geocoding diye address text auto-fill kore
  Future<void> _tapMap(LatLng pt) async {
    FocusScope.of(context).unfocus();
    setState(() { _picked = pt; _results = const []; _loadingAddr = true; });
    final addr = await PlaceSearchService.reverse(pt);
    if (mounted) {
      setState(() {
        if (addr != null) _address = addr;
        _loadingAddr = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: Stack(
          children: [
            FlutterMap(
              mapController: _mapCtrl,
              options: MapOptions(
                initialCenter: _picked,
                initialZoom: 15.4,
                minZoom: 5,
                maxZoom: 18,
                interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                onTap: (_, pt) => _tapMap(pt),
              ),
              children: [
                healthbookTileLayer(),
                MarkerLayer(markers: [
                  Marker(point: _picked, width: 56, height: 60, alignment: Alignment.topCenter, child: const DoctorMapPin(name: 'Chamber', selected: true, showAvatar: false)),
                ]),
              ],
            ),

            // top bar: back + live search bar + dropdown / quick area chips
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(children: [
                      IosCircleButton(icon: CupertinoIcons.chevron_back, onTap: () => Navigator.pop(context)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          decoration: mapFloatDecoration(radius: 26),
                          child: TextField(
                            controller: _searchCtrl,
                            onChanged: _onSearch,
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              hintText: 'Search hospital, clinic or area...',
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              prefixIcon: const Icon(CupertinoIcons.search, size: 18, color: kInkBlack),
                              suffixIcon: _searching
                                  ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
                                  : (_searchCtrl.text.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(CupertinoIcons.xmark_circle_fill, size: 17, color: kTextMuted),
                                          onPressed: () { _searchCtrl.clear(); setState(() => _results = const []); },
                                        )
                                      : null),
                            ),
                          ),
                        ),
                      ),
                    ]),

                    if (_results.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(top: 8),
                        constraints: const BoxConstraints(maxHeight: 230),
                        decoration: mapFloatDecoration(radius: 20),
                        child: ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          itemCount: _results.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final r = _results[i];
                            return ListTile(
                              dense: true,
                              leading: const Icon(CupertinoIcons.location_solid, size: 17, color: kPrimaryBlue),
                              title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                              subtitle: r.subtitle.isNotEmpty ? Text(r.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kTextMuted)) : null,
                              onTap: () => _pickPlace(r),
                            );
                          },
                        ),
                      )
                    else ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 34,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _kQuickAreas.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (_, i) {
                            final a = _kQuickAreas[i];
                            return GestureDetector(
                              onTap: () { _mapCtrl.move(a.point, 15.6); _tapMap(a.point); },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                alignment: Alignment.center,
                                decoration: mapFloatDecoration(radius: 18),
                                child: Text(a.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kTextDark)),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            Positioned(right: 16, bottom: 166, child: mapZoomControls(_mapCtrl)),
            const Positioned(left: 16, bottom: 164, child: MapAttributionBadge()),

            // bottom confirm sheet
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
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        const Icon(CupertinoIcons.map_pin_ellipse, size: 18, color: kPrimaryBlue),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(_loadingAddr ? 'Finding address...' : (_address ?? 'Tap map or search to set chamber'), maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTheme.display(fontSize: 13.5, fontWeight: FontWeight.w700)),
                            Text(formatCoordinates(_picked), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: kPrimaryBlue)),
                          ]),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: () => Navigator.pop(context, ChamberPickResult(point: _picked, address: _address)),
                        icon: const Icon(CupertinoIcons.checkmark_alt_circle_fill, size: 18),
                        label: const Text('Confirm Chamber Pin'),
                      ),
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
