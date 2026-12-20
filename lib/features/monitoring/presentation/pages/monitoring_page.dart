import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../../../components/controller_picker_pill.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../controllers/presentation/providers/controllers_provider.dart';
import '../../../devices/data/models/device_model.dart';
import '../../../devices/presentation/providers/devices_provider.dart';
import '../../../soil_health/data/soil_health_model.dart';
import '../../../soil_health/presentation/soil_health_provider.dart';
import '../../../soil_health/presentation/soil_health_ui.dart';

const _osmTiles = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const _satelliteTiles =
    'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';
const _userAgentPackage = 'com.groundguard.app';
const _brazilCenter = LatLng(-14.235, -51.925);

/// Real sensor positions, set by the user (tap on the map or "use my
/// location" while standing next to the sensor) and stored in the API.
class MonitoringPage extends ConsumerStatefulWidget {
  const MonitoringPage({super.key});

  @override
  ConsumerState<MonitoringPage> createState() => _MonitoringPageState();
}

class _MonitoringPageState extends ConsumerState<MonitoringPage> {
  final _mapController = MapController();
  bool _satellite = true;
  bool _userMovedMap = false;
  bool _locating = false;
  bool _saving = false;
  DeviceModel? _placing;
  LatLng? _myLocation;

  @override
  void initState() {
    super.initState();
    _centerOnApproximateLocation();
  }

  // No permission needed: IP-based city-level position, only used when no
  // sensor has been placed yet so the map doesn't open on the whole country.
  Future<void> _centerOnApproximateLocation() async {
    try {
      final response = await Dio().get(
        'https://ipwho.is/',
        options: Options(receiveTimeout: const Duration(seconds: 5)),
      );
      final data = Map<String, dynamic>.from(response.data);
      if (data['success'] != true) return;
      final lat = (data['latitude'] as num?)?.toDouble();
      final lng = (data['longitude'] as num?)?.toDouble();
      if (lat == null || lng == null || !mounted || _userMovedMap) return;
      if (_locatedDevices().isNotEmpty) return;
      _mapController.move(LatLng(lat, lng), 13);
    } catch (_) {
      // Stays on the default view.
    }
  }

  List<DeviceModel> _locatedDevices() =>
      (ref.read(devicesProvider).valueOrNull ?? const <DeviceModel>[])
          .where((d) => d.hasLocation)
          .toList();

  void _fitAll() {
    final points = [
      for (final d in _locatedDevices()) LatLng(d.latitude!, d.longitude!),
    ];
    if (points.isEmpty) return;
    if (points.length == 1) {
      _mapController.move(points.first, 18);
      return;
    }
    _mapController.fitCamera(
      CameraFit.coordinates(
        coordinates: points,
        padding: const EdgeInsets.fromLTRB(60, 140, 60, 260),
        maxZoom: 19,
      ),
    );
  }

  Future<LatLng?> _currentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      _snack('Ative a localização do celular para usar este recurso.');
      return null;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      _snack(
        'Permita o acesso à localização nos ajustes do celular para usar este recurso.',
      );
      return null;
    }

    if (mounted) setState(() => _locating = true);
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return LatLng(position.latitude, position.longitude);
    } catch (_) {
      _snack('Não foi possível obter sua localização. Tente de novo.');
      return null;
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _goToMyLocation() async {
    final position = await _currentPosition();
    if (position == null || !mounted) return;
    setState(() => _myLocation = position);
    _mapController.move(position, 18);
  }

  Future<void> _placeAt(LatLng point) async {
    final device = _placing;
    if (device == null || _saving) return;

    setState(() => _saving = true);
    try {
      await ref
          .read(devicesProvider.notifier)
          .setLocation(device.uuid, point.latitude, point.longitude);
      if (!mounted) return;
      setState(() => _placing = null);
      _snack('"${device.name}" posicionado no mapa.');
    } catch (e) {
      _snack('Não foi possível salvar a posição: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _placeAtMyLocation() async {
    final position = await _currentPosition();
    if (position == null) return;
    _mapController.move(position, 19);
    await _placeAt(position);
  }

  void _startPlacing(DeviceModel device) {
    setState(() => _placing = device);
    if (device.hasLocation) {
      _mapController.move(LatLng(device.latitude!, device.longitude!), 19);
    }
  }

  Future<void> _removeFromMap(DeviceModel device) async {
    try {
      await ref.read(devicesProvider.notifier).clearLocation(device.uuid);
      _snack('"${device.name}" removido do mapa.');
    } catch (e) {
      _snack('Não foi possível remover: $e');
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final selectedController = ref.watch(selectedControllerProvider);
    final devicesAsync = ref.watch(devicesProvider);
    final health = ref.watch(soilHealthProvider).valueOrNull;

    final Widget body;
    if (selectedController == null) {
      body = const _CenteredMessage(
        icon: Icons.developer_board_off_rounded,
        title: 'Nenhuma controladora',
        text: 'Cadastre uma controladora para ver seus sensores no mapa.',
      );
    } else {
      body = devicesAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
        error: (err, _) => _CenteredMessage(
          icon: Icons.cloud_off_rounded,
          title: 'Erro ao carregar sensores',
          text: '$err',
        ),
        data: (devices) => _buildMap(selectedController.uuid, devices, health),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFE8EAE3),
      body: Stack(
        children: [
          Positioned.fill(child: body),
          Positioned(
            top: MediaQuery.of(context).padding.top + 12,
            left: 16,
            right: 80,
            child: Align(
              alignment: Alignment.centerLeft,
              child: ControllerPickerPill(
                label: 'MAPA DA CONTROLADORA',
                onChanged: () => setState(() {
                  _placing = null;
                  _userMovedMap = false;
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMap(
    String controllerUuid,
    List<DeviceModel> devices,
    SoilHealthModel? health,
  ) {
    final located = devices.where((d) => d.hasLocation).toList();
    final points = [for (final d in located) LatLng(d.latitude!, d.longitude!)];

    return Stack(
      children: [
        FlutterMap(
          // A new controller gets a fresh initial camera on its own sensors.
          key: ValueKey(controllerUuid),
          mapController: _mapController,
          options: MapOptions(
            initialCenter: _brazilCenter,
            initialZoom: 4,
            initialCameraFit: points.isEmpty
                ? null
                : CameraFit.coordinates(
                    coordinates: points,
                    padding: const EdgeInsets.fromLTRB(70, 200, 70, 320),
                    maxZoom: 18,
                  ),
            maxZoom: 20,
            minZoom: 3,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onPositionChanged: (_, hasGesture) {
              if (hasGesture) _userMovedMap = true;
            },
            onTap: (_, point) {
              if (_placing != null) _placeAt(point);
            },
          ),
          children: [
            TileLayer(
              urlTemplate: _satellite ? _satelliteTiles : _osmTiles,
              maxNativeZoom: _satellite ? 18 : 19,
              userAgentPackageName: _userAgentPackage,
            ),
            MarkerLayer(
              markers: [
                if (_myLocation != null)
                  Marker(
                    point: _myLocation!,
                    width: 22,
                    height: 22,
                    child: const _MyLocationDot(),
                  ),
                for (final device in located)
                  Marker(
                    point: LatLng(device.latitude!, device.longitude!),
                    width: 170,
                    height: 66,
                    alignment: Alignment.topCenter,
                    child: _SensorPin(
                      device: device,
                      sensorHealth: health?.sensor(device.uuid),
                      highlighted: _placing?.uuid == device.uuid,
                      onTap: () => _showDeviceSheet(device, health),
                    ),
                  ),
              ],
            ),
          ],
        ),
        Positioned(
          top: MediaQuery.of(context).padding.top + 12,
          right: 16,
          child: _MapControls(
            children: [
              _MapControl(
                icon: _satellite
                    ? Icons.map_outlined
                    : Icons.satellite_alt_rounded,
                tooltip: _satellite ? 'Mapa' : 'Satélite',
                onTap: () => setState(() => _satellite = !_satellite),
              ),
              _MapControl(
                icon: Icons.near_me_rounded,
                tooltip: 'Minha localização',
                loading: _locating && _placing == null,
                onTap: _goToMyLocation,
              ),
              if (located.isNotEmpty)
                _MapControl(
                  icon: Icons.fit_screen_rounded,
                  tooltip: 'Ver todos os sensores',
                  onTap: _fitAll,
                ),
            ],
          ),
        ),
        if (located.isNotEmpty && _placing == null)
          Positioned(
            top: MediaQuery.of(context).padding.top + 78,
            left: 16,
            child: const _Legend(),
          ),
        Positioned(
          left: 16,
          right: 16,
          bottom: MediaQuery.of(context).padding.bottom + 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _Attribution(satellite: _satellite),
              const SizedBox(height: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: _placing != null
                    ? _PlacingPanel(
                        key: const ValueKey('placing'),
                        device: _placing!,
                        saving: _saving,
                        locating: _locating,
                        onUseMyLocation: _placeAtMyLocation,
                        onCancel: () => setState(() => _placing = null),
                      )
                    : _SummaryPanel(
                        key: const ValueKey('summary'),
                        devices: devices,
                        health: health,
                        onPlace: () => _showPlaceSheet(devices),
                        onAddSensor: () => Navigator.pushNamed(
                          context,
                          AppRoutes.addDeviceQrCode,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showPlaceSheet(List<DeviceModel> devices) {
    final sorted = [...devices]
      ..sort((a, b) {
        if (a.hasLocation != b.hasLocation) return a.hasLocation ? 1 : -1;
        return a.name.compareTo(b.name);
      });

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 24, 24, 4),
                child: Text(
                  'Qual sensor você quer posicionar?',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1D3520),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Text(
                  'Dica: vá até o sensor e use "Minha localização" para marcar o ponto exato.',
                  style: TextStyle(fontSize: 13, color: AppColors.outline),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final device in sorted)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 24,
                        ),
                        leading: Icon(
                          device.hasLocation
                              ? Icons.location_on_rounded
                              : Icons.add_location_alt_outlined,
                          color: device.hasLocation
                              ? AppColors.primary
                              : AppColors.outline,
                        ),
                        title: Text(device.name),
                        subtitle: Text(
                          device.hasLocation
                              ? 'Já está no mapa'
                              : 'Sem posição',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _startPlacing(device);
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  void _showDeviceSheet(DeviceModel device, SoilHealthModel? health) {
    final sensorHealth = health?.sensor(device.uuid);
    final state = sensorHealth?.state ?? _fallbackState(device);
    final color = sensorStateColor(state);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(sensorStateIcon(state), color: color),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          device.name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1D3520),
                          ),
                        ),
                        Text(
                          sensorStateLabel(state),
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (device.batteryLevel != null) ...[
                    BatteryBadge(level: device.batteryLevel!),
                    const SizedBox(width: 12),
                  ],
                  if (device.soilMoisture != null && device.sensorOk != false)
                    Text(
                      '${device.soilMoisture}%',
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1D3520),
                      ),
                    ),
                ],
              ),
              if (sensorHealth?.timeInRange24h != null) ...[
                const SizedBox(height: 12),
                Text(
                  '${sensorHealth!.timeInRange24h}% do tempo na faixa ideal '
                  '(${sensorHealth.idealMin}–${sensorHealth.idealMax}%) nas últimas 24h',
                  style: const TextStyle(
                    color: AppColors.outline,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _removeFromMap(device);
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: const BorderSide(color: AppColors.error),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.wrong_location_outlined),
                      label: const Text('Remover'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _startPlacing(device);
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.open_with_rounded),
                      label: const Text('Mover'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _fallbackState(DeviceModel device) {
  if (device.sensorOk == false) return 'FAULT';
  if (!device.isOnline) return 'OFFLINE';
  final m = device.soilMoisture;
  if (m == null) return 'NO_DATA';
  if (m < 35) return 'DRY';
  if (m > 80) return 'WET';
  return 'OK';
}

const _ink = Color(0xFF1D3520);

/// Callout pin: a capsule with the reading and the name, pointing at the
/// sensor's position (the tip sits on the coordinate).
class _SensorPin extends StatelessWidget {
  final DeviceModel device;
  final SensorHealthModel? sensorHealth;
  final bool highlighted;
  final VoidCallback onTap;

  const _SensorPin({
    required this.device,
    required this.sensorHealth,
    required this.highlighted,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final state = sensorHealth?.state ?? _fallbackState(device);
    final color = sensorStateColor(state);
    final showValue =
        device.soilMoisture != null &&
        (state == 'OK' || state == 'DRY' || state == 'WET');
    final bg = highlighted ? AppColors.primary : Colors.white;
    final fg = highlighted ? Colors.white : _ink;

    return GestureDetector(
      onTap: onTap,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(999),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.28),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 30,
                    constraints: const BoxConstraints(minWidth: 30),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    alignment: Alignment.center,
                    child: showValue
                        ? Text(
                            '${device.soilMoisture}%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          )
                        : Icon(
                            sensorStateIcon(state),
                            color: Colors.white,
                            size: 16,
                          ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      device.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            CustomPaint(size: const Size(14, 8), painter: _PointerPainter(bg)),
            const SizedBox(height: 2),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PointerPainter extends CustomPainter {
  final Color color;
  const _PointerPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      ui.Path()
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width / 2, size.height)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _PointerPainter old) => old.color != color;
}

class _MyLocationDot extends StatelessWidget {
  const _MyLocationDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E88E5),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E88E5).withValues(alpha: 0.4),
            blurRadius: 10,
            spreadRadius: 4,
          ),
        ],
      ),
    );
  }
}

/// Map controls grouped in one floating card, separated by hairlines.
class _MapControls extends StatelessWidget {
  final List<Widget> children;

  const _MapControls({required this.children});

  @override
  Widget build(BuildContext context) {
    return _Frosted(
      radius: 18,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Container(
                width: 28,
                height: 1,
                color: Colors.black.withValues(alpha: 0.08),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _MapControl extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool loading;

  const _MapControl({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: loading ? null : onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: loading
              ? const Padding(
                  padding: EdgeInsets.all(15),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primary,
                  ),
                )
              : Icon(icon, size: 22, color: AppColors.primary),
        ),
      ),
    );
  }
}

/// White frosted surface used by every floating element on the map.
class _Frosted extends StatelessWidget {
  final Widget child;
  final double radius;

  const _Frosted({required this.child, this.radius = 22});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Material(
            color: Colors.white.withValues(alpha: 0.9),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    return _Frosted(
      radius: 999,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in const ['OK', 'DRY', 'WET', 'OFFLINE']) ...[
              if (s != 'OK') const SizedBox(width: 10),
              _Dot(color: sensorStateColor(s)),
              const SizedBox(width: 5),
              Text(
                s == 'OK' ? 'Ideal' : sensorStateLabel(s),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final Color color;
  const _Dot({required this.color});

  @override
  Widget build(BuildContext context) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class _Attribution extends StatelessWidget {
  final bool satellite;

  const _Attribution({required this.satellite});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        satellite
            ? 'Imagens © Esri, Maxar, Earthstar Geographics'
            : '© OpenStreetMap',
        style: const TextStyle(fontSize: 9.5, color: Color(0xFF424840)),
      ),
    );
  }
}

class _PanelCard extends StatelessWidget {
  final Widget child;

  const _PanelCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: _Frosted(
        radius: 26,
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    );
  }
}

class _SummaryPanel extends StatelessWidget {
  final List<DeviceModel> devices;
  final SoilHealthModel? health;
  final VoidCallback onPlace;
  final VoidCallback onAddSensor;

  const _SummaryPanel({
    super.key,
    required this.devices,
    required this.health,
    required this.onPlace,
    required this.onAddSensor,
  });

  @override
  Widget build(BuildContext context) {
    if (devices.isEmpty) {
      return _PanelCard(
        child: Row(
          children: [
            const _PanelIcon(icon: Icons.sensors_rounded),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nenhum sensor ainda',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Adicione um sensor para vê-lo aqui.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.outline),
                  ),
                ],
              ),
            ),
            _PillButton(
              icon: Icons.add_rounded,
              label: 'Adicionar',
              onTap: onAddSensor,
            ),
          ],
        ),
      );
    }

    final placed = devices.where((d) => d.hasLocation).length;
    final missing = devices.length - placed;

    final counts = <String, int>{};
    for (final d in devices) {
      final state = health?.sensor(d.uuid)?.state ?? _fallbackState(d);
      final key = switch (state) {
        'OK' || 'DRY' || 'WET' => state,
        _ => 'OFFLINE',
      };
      counts[key] = (counts[key] ?? 0) + 1;
    }

    return _PanelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _PanelIcon(
                icon: missing == 0
                    ? Icons.where_to_vote_rounded
                    : Icons.add_location_alt_rounded,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$placed de ${devices.length} sensores no mapa',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      missing == 0
                          ? 'Toque em um sensor para ver detalhes.'
                          : missing == 1
                          ? '1 sensor ainda sem posição.'
                          : '$missing sensores ainda sem posição.',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.outline,
                      ),
                    ),
                  ],
                ),
              ),
              if (missing == 0)
                IconButton(
                  tooltip: 'Reposicionar',
                  onPressed: onPlace,
                  icon: const Icon(
                    Icons.edit_location_alt_rounded,
                    color: AppColors.primary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in const ['OK', 'DRY', 'WET', 'OFFLINE'])
                if ((counts[s] ?? 0) > 0)
                  _CountChip(state: s, count: counts[s]!),
            ],
          ),
          if (missing > 0) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: _PillButton(
                icon: Icons.push_pin_rounded,
                label: missing == 1
                    ? 'Posicionar sensor'
                    : 'Posicionar sensores',
                onTap: onPlace,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  final String state;
  final int count;

  const _CountChip({required this.state, required this.count});

  @override
  Widget build(BuildContext context) {
    final color = sensorStateColor(state);
    final label = state == 'OK'
        ? 'ideal'
        : sensorStateLabel(state).toLowerCase();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Dot(color: color),
          const SizedBox(width: 6),
          Text(
            '$count $label',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color.lerp(color, Colors.black, 0.25),
            ),
          ),
        ],
      ),
    );
  }
}

class _PanelIcon extends StatelessWidget {
  final IconData icon;
  const _PanelIcon({required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: AppColors.mintAccent.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(icon, color: AppColors.primary, size: 22),
    );
  }
}

class _PillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _PillButton({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}

class _PlacingPanel extends StatelessWidget {
  final DeviceModel device;
  final bool saving;
  final bool locating;
  final VoidCallback onUseMyLocation;
  final VoidCallback onCancel;

  const _PlacingPanel({
    super.key,
    required this.device,
    required this.saving,
    required this.locating,
    required this.onUseMyLocation,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final busy = saving || locating;

    return _PanelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.touch_app_rounded, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  saving
                      ? 'Salvando posição...'
                      : 'Toque no mapa onde fica "${device.name}"',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1D3520),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: busy ? null : onCancel,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.outline,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text('Cancelar'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: busy ? null : onUseMyLocation,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.my_location_rounded, size: 18),
                  label: const Text('Usar minha localização'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CenteredMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;

  const _CenteredMessage({
    required this.icon,
    required this.title,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: Colors.grey),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: Color(0xFF1D3520),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small battery indicator; red below 20%, like the server's alert.
class BatteryBadge extends StatelessWidget {
  final int level;

  const BatteryBadge({super.key, required this.level});

  @override
  Widget build(BuildContext context) {
    final low = level < 20;
    final icon = level >= 80
        ? Icons.battery_full
        : level >= 50
        ? Icons.battery_5_bar
        : level >= 20
        ? Icons.battery_3_bar
        : Icons.battery_alert;
    final color = low ? Colors.red : const Color(0xFF274029);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 2),
        Text(
          '$level%',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}
