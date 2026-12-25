import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'links.dart';
import 'theme.dart';
import 'widgets.dart';

typedef Place = ({double lat, double lng});

/// A map with a pin in the middle. Moving the map moves the place under the pin.
class PlacePicker extends StatefulWidget {
  const PlacePicker({super.key, required this.place, required this.onChanged, required this.button});
  final Place? place;
  final ValueChanged<Place> onChanged;
  final String button;

  @override
  State<PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<PlacePicker> {
  final map = MapController();
  late bool open = widget.place != null;

  @override
  void dispose() {
    map.dispose();
    super.dispose();
  }

  Future<void> locate() async {
    final at = await whereAmI();
    if (!mounted) return;
    if (at == null) {
      say(context, 'Location is not allowed. Find your place on the map.');
      return setState(() => open = true);
    }
    widget.onChanged(at);
    if (open) {
      map.move(LatLng(at.lat, at.lng), 17);
    } else {
      setState(() => open = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.place;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
      ActionButton(widget.button, locate, look: Look.soft, icon: Icons.my_location),
      if (!open)
        TextButton(onPressed: () => setState(() => open = true), child: Text('Choose on the map', style: body(16, weight: FontWeight.w600, color: blue)))
      else ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 260,
            child: Stack(children: [
              FlutterMap(
                mapController: map,
                options: MapOptions(
                  initialCenter: p == null ? const LatLng(22.6, 79) : LatLng(p.lat, p.lng), initialZoom: p == null ? 4 : 17, maxZoom: 19, minZoom: 4, backgroundColor: tint,
                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                  // Only a move by hand counts, and only once a real place is visible.
                  onPositionChanged: (at, byHand) {
                    if (byHand && at.zoom >= 14) widget.onChanged((lat: at.center.latitude, lng: at.center.longitude));
                  },
                ),
                children: [TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.ecobridgers.droply')],
              ),
              // The tip of the pin points at the middle of the map.
              const IgnorePointer(child: Center(child: Padding(padding: EdgeInsets.only(bottom: 44), child: Icon(Icons.location_on, size: 48, color: blue)))),
              Positioned(
                right: 8, top: 8,
                child: Column(spacing: 6, children: [
                  for (final (icon, tip, by) in const [(Icons.add, 'Zoom in', 2.0), (Icons.remove, 'Zoom out', -2.0)])
                    IconButton.filled(
                      tooltip: tip, icon: Icon(icon), style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: blue),
                      onPressed: () => map.move(map.camera.center, (map.camera.zoom + by).clamp(4, 19)),
                    ),
                ]),
              ),
              Positioned(
                right: 0, bottom: 0,
                child: GestureDetector(
                  onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
                  child: Container(color: Colors.white70, padding: const EdgeInsets.symmetric(horizontal: 6), child: Text('© OpenStreetMap contributors', style: body(12))),
                ),
              ),
            ]),
          ),
        ),
        Text(p == null ? 'Zoom in and move the map until the pin is on the right place.' : 'Move the map until the pin is on the right place.', style: body(15, color: muted)),
      ],
    ]);
  }
}
