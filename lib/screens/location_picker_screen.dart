import 'package:flutter/material.dart';
import 'package:maplibre/maplibre.dart';
import '../services/geo_service.dart';

class LocationPickerScreen extends StatefulWidget {
  const LocationPickerScreen({super.key, this.initial});
  final Geographic? initial;

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  Geographic? _selected;
  MapController? _map;
  final _query = TextEditingController();
  bool _busy = false;
  List<Map<String, dynamic>> _results = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _selected = widget.initial;
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _select(Geographic point, {bool move = false}) {
    setState(() {
      _selected = point;
      _results = [];
      _error = null;
    });
    if (move) _map?.moveCamera(CameraUpdate.position(center: point, zoom: 17));
  }

  Future<void> _gps() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final point = await GeoService.currentPosition();
      if (mounted) _select(point, move: true);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'GPS no disponible. Selecciona el punto manualmente.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _search() async {
    final q = _query.text.trim();
    if (q.length < 3) return;
    setState(() {
      _busy = true;
      _error = null;
      _results = [];
    });
    try {
      final results = await GeoService.search(q);
      if (mounted) {
        setState(() {
          _results = results;
          if (results.isEmpty) {
            _error = 'Sin resultados. Selecciona en el mapa.';
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Buscador no disponible. Usa el mapa o GPS.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return Scaffold(
      appBar: AppBar(title: const Text('Ubicación de entrega')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _query,
                      decoration: const InputDecoration(
                        hintText: 'Buscar calle o lugar',
                      ),
                      onSubmitted: (_) {
                        if (!_busy) _search();
                      },
                    ),
                  ),
                  IconButton(
                    onPressed: _busy ? null : _search,
                    icon: const Icon(Icons.search),
                  ),
                  IconButton(
                    onPressed: _busy ? null : _gps,
                    tooltip: 'Usar mi GPS',
                    icon: const Icon(Icons.my_location),
                  ),
                ],
              ),
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Padding(padding: const EdgeInsets.all(8), child: Text(_error!)),
            if (_results.isNotEmpty)
              SizedBox(
                height: 140,
                child: ListView(
                  children: [
                    for (final result in _results)
                      ListTile(
                        title: Text('${result['label']}'),
                        onTap: () {
                          final p = GeoService.point(result);
                          if (p != null) _select(p, move: true);
                        },
                      ),
                  ],
                ),
              ),
            Expanded(
              child: MapLibreMap(
                options: MapOptions(
                  style: MapStyle.url(GeoService.style),
                  initCamera: CameraUpdate.position(
                    center:
                        selected ?? const Geographic(lon: -75.998, lat: -9.295),
                    zoom: 15,
                  ),
                ),
                onMapCreated: (controller) => _map = controller,
                onClick: (event) => _select(
                  Geographic(lon: event.point.lon, lat: event.point.lat),
                ),
                layers: [
                  if (selected != null)
                    MarkerLayer(
                      points: [Feature(geometry: Point(selected))],
                      icon: const .iconData(
                        Icons.location_on,
                        color: Colors.red,
                      ),
                      iconAnchor: const .literal(IconAnchor.bottom),
                    ),
                ],
                children: const [SourceAttribution()],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Text(
                    selected == null
                        ? 'Toca el mapa para elegir el punto exacto.'
                        : '${selected.lat.toStringAsFixed(6)}, ${selected.lon.toStringAsFixed(6)}',
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: selected == null || _busy
                        ? null
                        : () => Navigator.pop(context, selected),
                    child: const Text('Confirmar ubicación'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
