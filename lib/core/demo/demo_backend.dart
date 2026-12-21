import 'dart:async';
import 'dart:math';

/// Demonstration mode: the whole app runs against this in-memory farm
/// instead of the API, so the product can be shown on a visit without any
/// hardware or account. Nothing here is sent anywhere.
///
/// It answers the same routes, with the same JSON shapes, as the API, and
/// it reacts: starting an irrigation turns the zone on (and pushes the live
/// update the WebSocket would), the soil gets wetter while it runs, and it
/// stops by itself after a short demo duration.
class DemoMode {
  DemoMode._();

  static DemoBackend? _backend;

  static bool get active => _backend != null;
  static DemoBackend? get backend => _backend;

  static DemoBackend start({Random? random}) {
    _backend?.dispose();
    _backend = DemoBackend(random: random);
    return _backend!;
  }

  static void stop() {
    _backend?.dispose();
    _backend = null;
  }
}

class DemoResponse {
  final int statusCode;
  final dynamic data;

  const DemoResponse(this.data, [this.statusCode = 200]);
}

const demoControllerUuid = '0d3c0000-0000-4000-8000-000000000001';
const demoGroupUuid = '0d3c0000-0000-4000-8000-0000000000a1';

const demoUser = {
  'uuid': '0d3c0000-0000-4000-8000-00000000f00d',
  'username': 'demonstracao',
  'full_name': 'Sítio Boa Vista (demonstração)',
  'email': 'demo@groundguard.app',
  'email_verified': true,
  'created_at': '2026-01-10T12:00:00Z',
};

class _Zone {
  final String uuid;
  final String uid;
  final String name;
  final double lat;
  final double lng;
  bool online;
  bool irrigating = false;
  double moisture;
  int battery;
  int rssi;
  Timer? stopTimer;

  _Zone({
    required this.uuid,
    required this.uid,
    required this.name,
    required this.lat,
    required this.lng,
    required this.moisture,
    required this.battery,
    required this.rssi,
    this.online = true,
  });

  Map<String, dynamic> toJson() => {
    'uuid': uuid,
    'device_uid': uid,
    'name': name,
    'firmware_version': '1.4.0',
    // Same values as the API (mqtt.DeviceStatusOnline/Offline).
    'status': online ? 'ATIVO' : 'INATIVO',
    'controller_uuid': demoControllerUuid,
    'is_online': online,
    'is_irrigating': irrigating,
    'soil_moisture': moisture.round(),
    'sensor_ok': true,
    'wifi_rssi': rssi,
    'battery_level': battery,
    'latitude': lat,
    'longitude': lng,
    'last_seen': DateTime.now()
        .subtract(Duration(minutes: online ? 1 : 95))
        .toUtc()
        .toIso8601String(),
  };
}

class DemoBackend {
  /// How long a demo irrigation runs: short, so the visit sees it end.
  static const irrigationDemoDuration = Duration(seconds: 45);

  final Random _random;
  final _events = StreamController<Map<String, dynamic>>.broadcast();
  Timer? _drift;
  int _seq = 0;

  late final List<_Zone> _zones = [
    _Zone(
      uuid: '0d3c0000-0000-4000-8000-000000000101',
      uid: 'DE00000000A1',
      name: 'Horta de alface',
      lat: -22.9035,
      lng: -47.0612,
      moisture: 58,
      battery: 86,
      rssi: -58,
    ),
    _Zone(
      uuid: '0d3c0000-0000-4000-8000-000000000102',
      uid: 'DE00000000A2',
      name: 'Tomates',
      lat: -22.9038,
      lng: -47.0607,
      moisture: 31,
      battery: 64,
      rssi: -66,
    ),
    _Zone(
      uuid: '0d3c0000-0000-4000-8000-000000000103',
      uid: 'DE00000000A3',
      name: 'Pomar',
      lat: -22.9042,
      lng: -47.0615,
      moisture: 47,
      battery: 17,
      rssi: -72,
    ),
    _Zone(
      uuid: '0d3c0000-0000-4000-8000-000000000104',
      uid: 'DE00000000A4',
      name: 'Gramado da sede',
      lat: -22.9031,
      lng: -47.0620,
      moisture: 39,
      battery: 92,
      rssi: -61,
      online: false,
    ),
  ];

  late final Map<String, Map<String, dynamic>> _preferences = {
    for (final z in _zones) z.uuid: _defaultPreference(z),
  };

  late final List<Map<String, dynamic>> _schedules = [
    _schedule('Rega da manhã', _zones[0].uuid, '06:30', 600, '1,2,3,4,5,6'),
    _schedule('Tomates fim de tarde', _zones[1].uuid, '17:45', 900, '1,3,5'),
    _schedule('Gramado', _zones[3].uuid, '05:00', 1200, '2,6'),
  ];

  late final List<Map<String, dynamic>> _notifications = [
    _notification(
      'IRRIGATION_FAILURE',
      'Irrigação agendada não aconteceu',
      'Gramado da sede não irrigou às 05:00. O sensor estava offline.',
      hoursAgo: 3,
    ),
    _notification(
      'BATTERY_LOW',
      'Bateria fraca',
      'A bateria de Pomar está em 17%. Troque ou recarregue em breve.',
      hoursAgo: 6,
    ),
    _notification(
      'AUTO_IRRIGATION_START',
      'Irrigação automática iniciada',
      'Horta de alface estava com 49% de umidade (meta: 55%). Irrigando por 8 min.',
      hoursAgo: 20,
      read: true,
    ),
  ];

  final Map<String, Map<String, dynamic>> _commands = {};

  // Sharing: one agronomist already follows the farm.
  final List<Map<String, dynamic>> _members = [
    {
      'user_uuid': '00000000-0000-4000-8000-00000000a901',
      'full_name': 'Marina Costa (agrônoma)',
      'email': 'marina@exemplo.com',
      'role': 'VIEWER',
      'created_at': '2026-11-02T10:00:00Z',
    },
  ];
  final List<Map<String, dynamic>> _invites = [];

  // WhatsApp alerts: available in the demo, any 6-digit code confirms.
  Map<String, dynamic> _whatsapp = {
    'available': true,
    'verified': false,
    'enabled': false,
    'code_pending': false,
  };

  DemoBackend({Random? random}) : _random = random ?? Random(7) {
    _drift = Timer.periodic(const Duration(seconds: 20), (_) => _tick());
  }

  /// Live updates in the WebSocket's format.
  Stream<Map<String, dynamic>> get events => _events.stream;

  void dispose() {
    _drift?.cancel();
    for (final z in _zones) {
      z.stopTimer?.cancel();
    }
    _events.close();
  }

  // ---------------------------------------------------------------- routes

  DemoResponse handle(
    String method,
    String path, {
    Map<String, dynamic> query = const {},
    dynamic body,
  }) {
    final p = path.replaceFirst(RegExp(r'^/api/v\d+'), '');
    final seg = p.split('/').where((s) => s.isNotEmpty).toList();
    final Map<String, dynamic> data = body is Map
        ? Map<String, dynamic>.from(body)
        : <String, dynamic>{};

    switch (method) {
      case 'GET':
        return _get(p, seg, query);
      case 'POST':
        return _post(p, seg, data);
      case 'PUT':
      case 'PATCH':
        return _put(p, seg, data);
      case 'DELETE':
        return _delete(p, seg);
    }
    return const DemoResponse({});
  }

  DemoResponse _get(String p, List<String> seg, Map<String, dynamic> query) {
    if (p == '/users/me') return const DemoResponse(demoUser);
    if (p == '/controller-devices') return DemoResponse([_controller()]);
    if (seg.length == 3 && seg[0] == 'controller-devices') {
      if (seg[2] == 'members') return DemoResponse(_members);
      if (seg[2] == 'invites') return DemoResponse(_invites);
    }
    if (p == '/notification-channels/whatsapp') return DemoResponse(_whatsapp);
    if (p == '/devices') {
      return DemoResponse(_zones.map((z) => z.toJson()).toList());
    }
    if (p == '/device-groups') return DemoResponse([_group()]);
    if (seg.length == 2 && seg[0] == 'device-groups') {
      return DemoResponse({
        ..._group(),
        'devices': _groupZones().map((z) => z.toJson()).toList(),
      });
    }
    if (seg.length == 3 &&
        seg[0] == 'device-groups' &&
        seg[2] == 'statistics') {
      return DemoResponse(_groupStatistics(query['period']?.toString()));
    }
    if (p == '/statistics') {
      return DemoResponse(
        _statistics(
          query['period']?.toString() ?? 'week',
          query['device_uuid']?.toString(),
        ),
      );
    }
    if (p == '/statistics/soil-health') return DemoResponse(_soilHealth());
    if (p == '/irrigation/history') {
      return DemoResponse(_history(query['device_uuid']?.toString(), 25));
    }
    if (p == '/irrigation/schedules') return DemoResponse(_schedules);
    if (seg.length == 3 && seg[0] == 'irrigation' && seg[1] == 'command') {
      final command = _commands[seg[2]];
      return command == null
          ? const DemoResponse({'error': 'not found'}, 404)
          : DemoResponse(command);
    }
    if (seg.length == 3 &&
        seg[0] == 'irrigation_preference' &&
        seg[1] == 'device') {
      final pref = _preferences[seg[2]];
      return pref == null
          ? const DemoResponse({'error': 'not found'}, 404)
          : DemoResponse(_withAutoState(seg[2], pref));
    }
    if (p == '/notifications') return DemoResponse(_notifications);
    if (p == '/notification-preferences') {
      return DemoResponse([
        for (final t in const [
          'AUTO_IRRIGATION_START',
          'IRRIGATION_FAILURE',
          'LOW_HUMIDITY',
          'BATTERY_LOW',
          'DEVICE_OFFLINE',
          'FIRMWARE_UPDATE',
          'SUPPORT_REPLY',
        ])
          {'type': t, 'enabled': true},
      ]);
    }
    if (p == '/crop_profiles') return DemoResponse(_cropCatalog);
    if (p == '/crop_profiles/suggestion') {
      return DemoResponse(
        _suggest(
          query['crop']?.toString(),
          query['phase']?.toString(),
          query['soil']?.toString(),
        ),
      );
    }
    if (p == '/weather/current') {
      return const DemoResponse({
        'name': 'Campinas',
        'main': {'temp': 27.4},
        'weather': [
          {
            'main': 'Clouds',
            'description': 'parcialmente nublado',
            'icon': '02d',
          },
        ],
      });
    }
    if (p == '/weather/forecast') return DemoResponse(_forecast());
    if (p == '/legal-documents/terms/status') {
      return const DemoResponse({'needs_acceptance': false});
    }
    if (p == '/app-version') {
      return const DemoResponse({
        'minimum_version': '0.0.0',
        'latest_version': '0.0.0',
      });
    }
    if (p == '/firmware/latest') {
      return const DemoResponse({'version': '1.4.0'});
    }
    if (seg.length == 3 &&
        seg[0] == 'controller-devices' &&
        seg[2] == 'firmware') {
      return const DemoResponse({
        'controller_uuid': demoControllerUuid,
        'current_version': '1.4.0',
        'latest_version': '1.4.0',
        'update_available': false,
        'auto_update': true,
      });
    }
    // Lists the demo has nothing for (FAQs, tutorials, support chat...).
    return const DemoResponse([]);
  }

  DemoResponse _post(String p, List<String> seg, Map<String, dynamic> data) {
    if (seg.length == 3 &&
        seg[0] == 'controller-devices' &&
        seg[2] == 'invites') {
      final code = 'DEMO-${(1000 + _random.nextInt(9000))}';
      final invite = {
        'uuid': 'demo-invite-${_seq++}',
        'role': data['role'] ?? 'VIEWER',
        'created_at': _now(),
        'expires_at': DateTime.now()
            .add(const Duration(days: 3))
            .toUtc()
            .toIso8601String(),
      };
      _invites.add(invite);
      return DemoResponse({...invite, 'code': code}, 201);
    }
    if (p == '/controller-invites/accept') {
      return const DemoResponse({
        'error': 'invite code is invalid, expired or already used',
      }, 404);
    }
    if (p == '/notification-channels/whatsapp/verify') {
      final code = data['code']?.toString() ?? '';
      if (!RegExp(r'^\d{6}$').hasMatch(code)) {
        return const DemoResponse({
          'error': 'the code is wrong or expired',
        }, 400);
      }
      _whatsapp = {
        ..._whatsapp,
        'verified': true,
        'enabled': true,
        'code_pending': false,
      };
      return DemoResponse(_whatsapp);
    }
    if (p == '/irrigation/commands') {
      return _command(
        data['device_id']?.toString() ?? '',
        data['action']?.toString() ?? 'START',
      );
    }
    if (seg.length == 3 &&
        seg[0] == 'device-groups' &&
        seg[2] == 'irrigation-commands') {
      final action = data['action']?.toString() ?? 'START';
      return DemoResponse([
        for (final z in _groupZones().where((z) => z.online))
          _command(z.uuid, action).data,
      ]);
    }
    if (p == '/irrigation/schedules') {
      final s = {
        ..._schedule(
          data['name']?.toString() ?? 'Rega',
          data['device_uuid']?.toString() ?? _zones.first.uuid,
          data['start_time']?.toString() ?? '06:00',
          (data['duration_seconds'] as num?)?.toInt() ?? 600,
          data['days_of_week']?.toString() ?? '1,2,3,4,5',
        ),
        'irrigation_mode': data['irrigation_mode'] ?? 'DURATION',
        'moisture_threshold': data['moisture_threshold'],
      };
      _schedules.add(s);
      return DemoResponse(s, 201);
    }
    if (p == '/irrigation_preference') {
      final uuid = data['device_uuid']?.toString() ?? '';
      final zone = _zone(uuid);
      if (zone == null) return const DemoResponse({'error': 'not found'}, 404);
      _preferences[uuid] = {..._defaultPreference(zone), ...data};
      return DemoResponse(_preferences[uuid], 201);
    }
    return const DemoResponse({}, 201);
  }

  DemoResponse _put(String p, List<String> seg, Map<String, dynamic> data) {
    if (seg.length == 4 &&
        seg[0] == 'controller-devices' &&
        seg[2] == 'members') {
      for (final m in _members.where((m) => m['user_uuid'] == seg[3])) {
        m['role'] = data['role'] ?? m['role'];
      }
      return const DemoResponse({}, 204);
    }
    if (p == '/notification-channels/whatsapp') {
      if (data.containsKey('phone')) {
        final digits = data['phone'].toString().replaceAll(RegExp(r'\D'), '');
        _whatsapp = {
          ..._whatsapp,
          'phone': digits.length <= 11 ? '+55$digits' : '+$digits',
          'verified': false,
          'enabled': false,
          'code_pending': true,
        };
        return DemoResponse(_whatsapp, 202);
      }
      if (data.containsKey('enabled')) {
        _whatsapp = {..._whatsapp, 'enabled': data['enabled'] == true};
      }
      return DemoResponse(_whatsapp);
    }
    if (seg.length == 2 && seg[0] == 'irrigation_preference') {
      final entry = _preferences.entries.where(
        (e) => e.value['uuid'] == seg[1],
      );
      if (entry.isEmpty) return const DemoResponse({'error': 'not found'}, 404);
      final updated = {...entry.first.value, ...data}
        ..removeWhere(
          (k, v) => v == null && k != 'start_hour' && k != 'end_hour',
        );
      updated['irrigation_mode'] =
          data['irrigation_mode'] ?? entry.first.value['irrigation_mode'];
      _preferences[entry.first.key] = updated;
      return DemoResponse(updated);
    }
    if (seg.length == 3 && seg[0] == 'irrigation' && seg[1] == 'schedules') {
      final i = _schedules.indexWhere((s) => s['uuid'] == seg[2]);
      if (i < 0) return const DemoResponse({'error': 'not found'}, 404);
      _schedules[i] = {..._schedules[i], ...data};
      return DemoResponse(_schedules[i]);
    }
    if (seg.length == 2 && seg[0] == 'notifications' && seg[1] == 'read-all') {
      for (final n in _notifications) {
        n['read_at'] ??= _now();
      }
      return const DemoResponse({});
    }
    if (seg.length == 3 && seg[0] == 'notifications' && seg[2] == 'read') {
      final n = _notifications.where((n) => n['uuid'] == seg[1]);
      if (n.isNotEmpty) n.first['read_at'] ??= _now();
      return DemoResponse(n.isEmpty ? {} : n.first);
    }
    return const DemoResponse({});
  }

  DemoResponse _delete(String p, List<String> seg) {
    if (seg.length == 4 && seg[0] == 'controller-devices') {
      if (seg[2] == 'members') {
        _members.removeWhere((m) => m['user_uuid'] == seg[3]);
      } else if (seg[2] == 'invites') {
        _invites.removeWhere((i) => i['uuid'] == seg[3]);
      }
    }
    if (p == '/notification-channels/whatsapp') {
      _whatsapp = {
        'available': true,
        'verified': false,
        'enabled': false,
        'code_pending': false,
      };
    }
    if (seg.length == 3 && seg[0] == 'irrigation' && seg[1] == 'schedules') {
      _schedules.removeWhere((s) => s['uuid'] == seg[2]);
    }
    return const DemoResponse({}, 204);
  }

  // ----------------------------------------------------------- simulation

  DemoResponse _command(String deviceUuid, String action) {
    final zone = _zone(deviceUuid);
    if (zone == null) return const DemoResponse({'error': 'not found'}, 404);
    if (!zone.online) {
      return const DemoResponse({
        'error': 'device is offline',
        'code': 'device_offline',
      }, 409);
    }
    final start = action == 'START';
    final command = {
      'uuid': _id('c0'),
      'device_id': deviceUuid,
      'action': action,
      'status': 'PENDING',
    };
    _commands[command['uuid']!] = command;

    // The "sensor" answers a moment later, as the real one would.
    Timer(const Duration(milliseconds: 1200), () {
      command['status'] = 'SUCCESS';
      _setIrrigating(zone, start);
    });
    return DemoResponse(command, 201);
  }

  void _setIrrigating(_Zone zone, bool on) {
    zone.stopTimer?.cancel();
    zone.irrigating = on;
    if (on) {
      zone.stopTimer = Timer(irrigationDemoDuration, () {
        _setIrrigating(zone, false);
        _pushNotification(
          'AUTO_IRRIGATION_START',
          'Irrigação concluída',
          '${zone.name} foi irrigada e está com ${zone.moisture.round()}% de umidade.',
        );
      });
    }
    _emit({
      'type': 'device_state',
      'device_uid': zone.uid,
      'controller_uuid': demoControllerUuid,
      'is_online': zone.online,
      'is_irrigating': zone.irrigating,
      'soil_moisture': zone.moisture.round(),
    });
  }

  void _tick() {
    for (final z in _zones.where((z) => z.online)) {
      // Wetter while watering, slowly drying otherwise, with a bit of noise.
      final delta = z.irrigating ? 4 + _random.nextDouble() * 3 : -0.4;
      z.moisture = (z.moisture + delta + (_random.nextDouble() - 0.5))
          .clamp(12, 88)
          .toDouble();
      _emit({
        'type': 'device_telemetry',
        'device_uid': z.uid,
        'soil_moisture': z.moisture.round(),
        'sensor_ok': true,
        'battery': z.battery,
      });
    }
  }

  void _pushNotification(String type, String title, String body) {
    final n = _notification(type, title, body, hoursAgo: 0);
    _notifications.insert(0, n);
    _emit({
      'type': 'notification',
      'notification_uuid': n['uuid'],
      'notification_type': type,
      'title': title,
      'body': body,
    });
  }

  void _emit(Map<String, dynamic> event) {
    if (!_events.isClosed) _events.add(event);
  }

  // --------------------------------------------------------------- data

  _Zone? _zone(String uuid) {
    for (final z in _zones) {
      if (z.uuid == uuid) return z;
    }
    return null;
  }

  List<_Zone> _groupZones() => _zones.sublist(0, 2);

  Map<String, dynamic> _controller() => {
    'uuid': demoControllerUuid,
    'name': 'Sítio Boa Vista',
    'hardware_uid': 'DEC0000000C1',
    'controller_uid': 'DEC0000000C1',
    'firmware_version': '1.4.0',
    'status': 'ATIVO',
    'is_online': true,
    'is_irrigating': _zones.any((z) => z.irrigating),
    'wifi_ssid': 'SitioBoaVista',
    'last_seen': _now(),
    'role': 'OWNER',
  };

  Map<String, dynamic> _group() {
    final zones = _groupZones();
    final online = zones.where((z) => z.online).toList();
    return {
      'uuid': demoGroupUuid,
      'name': 'Horta e tomates',
      'device_count': zones.length,
      'online_count': online.length,
      'irrigating_count': zones.where((z) => z.irrigating).length,
      'avg_soil_moisture': online.isEmpty
          ? null
          : online.map((z) => z.moisture).reduce((a, b) => a + b) /
                online.length,
    };
  }

  Map<String, dynamic> _defaultPreference(_Zone z) => {
    'uuid': _id('p0'),
    'device_id': 0,
    'enabled': z.name.startsWith('Horta'),
    'irrigation_mode': z.name.startsWith('Horta') ? 'INTELIGENTE' : 'MANUAL',
    'moisture_threshold': z.name.startsWith('Horta') ? 55 : 35,
    'dry_time_minutes': 20,
    'irrigation_duration_seconds': 480,
    'max_irrigations_per_day': 4,
    'flow_rate_lpm': 6.0,
    'skip_when_rain': true,
    if (z.name.startsWith('Horta')) ...{
      'crop': 'alface',
      'crop_phase': 'crescimento',
      'soil_type': 'medio',
    },
  };

  Map<String, dynamic> _withAutoState(String uuid, Map<String, dynamic> pref) {
    final zone = _zone(uuid);
    final dry =
        zone != null &&
        zone.moisture < ((pref['moisture_threshold'] as num?) ?? 0);
    return {
      ...pref,
      'auto_runs_today': pref['irrigation_mode'] == 'INTELIGENTE' ? 2 : 0,
      if (dry)
        'dry_since': DateTime.now()
            .subtract(const Duration(minutes: 12))
            .toUtc()
            .toIso8601String(),
      if (pref['irrigation_mode'] == 'INTELIGENTE')
        'last_auto_run_at': DateTime.now()
            .subtract(const Duration(hours: 3, minutes: 10))
            .toUtc()
            .toIso8601String(),
    };
  }

  Map<String, dynamic> _schedule(
    String name,
    String deviceUuid,
    String start,
    int seconds,
    String days,
  ) => {
    'uuid': _id('s0'),
    'device_uuid': deviceUuid,
    'name': name,
    'start_time': start,
    'duration_seconds': seconds,
    'days_of_week': days,
    'enabled': true,
    'irrigation_mode': 'DURATION',
  };

  Map<String, dynamic> _notification(
    String type,
    String title,
    String body, {
    required int hoursAgo,
    bool read = false,
  }) {
    final at = DateTime.now().subtract(Duration(hours: hoursAgo)).toUtc();
    return {
      'uuid': _id('n0'),
      'type': type,
      'title': title,
      'body': body,
      'source': 'SYSTEM',
      'created_at': at.toIso8601String(),
      'read_at': read ? at.toIso8601String() : null,
    };
  }

  /// Past irrigations: a couple per day per zone over the last weeks.
  List<Map<String, dynamic>> _history(String? deviceUuid, int limit) {
    final out = <Map<String, dynamic>>[];
    final now = DateTime.now();
    final zones = deviceUuid == null
        ? _zones
        : _zones.where((z) => z.uuid == deviceUuid).toList();
    for (var day = 0; day < 14 && out.length < limit; day++) {
      for (final z in zones) {
        final start = DateTime(now.year, now.month, now.day, 6, 30)
            .subtract(Duration(days: day))
            .add(Duration(minutes: z.uid.hashCode % 50));
        if (start.isAfter(now)) continue;
        final seconds = 420 + (z.uid.hashCode + day * 37) % 480;
        out.add({
          'uuid': _id('h0'),
          'device_uuid': z.uuid,
          'device_name': z.name,
          'status': 'FINALIZADO',
          'trigger_type': day % 3 == 0 ? 'AUTOMATIC' : 'SCHEDULE',
          'started_at': start.toUtc().toIso8601String(),
          'finished_at': start
              .add(Duration(seconds: seconds))
              .toUtc()
              .toIso8601String(),
          'duration_seconds': seconds,
          'water_volume_ml': seconds * 100,
          'created_at': start.toUtc().toIso8601String(),
        });
      }
    }
    return out.take(limit).toList();
  }

  Map<String, dynamic> _consumption(String period) {
    const week = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sab', 'Dom'];
    final points = period == 'month'
        ? [
            for (var w = 1; w <= 4; w++)
              {'label': 'Sem $w', 'water_volume_ml': 180000 + w * 9000},
          ]
        : [
            for (var i = 0; i < 7; i++)
              {
                'label': week[i],
                'water_volume_ml': 21000 + ((i * 7919) % 9000),
                'duration_seconds': 3600 + i * 120,
              },
          ];
    final total = points
        .map((p) => (p['water_volume_ml'] as num).toDouble())
        .reduce((a, b) => a + b);
    final previous = total * 1.28;
    return {
      'period': period,
      'points': points,
      'current_total_ml': total,
      'previous_total_ml': previous,
      'difference_ml': total - previous,
      'change_percent': (total - previous) / previous * 100,
      'current_total_seconds': (total / 100).round(),
      'volume_complete': true,
    };
  }

  Map<String, dynamic> _statistics(String period, String? deviceUuid) => {
    'date': _now().substring(0, 10),
    'period': period,
    'device_uuid': deviceUuid,
    'generated_at': _now(),
    'device_statistics': {
      'online': _zones.where((z) => z.online).length,
      'total': _zones.length,
    },
    'water_consumption': _consumption(period),
    'irrigation_history': _history(deviceUuid, 8),
  };

  Map<String, dynamic> _groupStatistics(String? period) {
    final zones = _groupZones();
    final values = zones.map((z) => z.moisture.round()).toList();
    return {
      ..._group(),
      'period': period ?? 'week',
      'min_soil_moisture': values.reduce(min),
      'max_soil_moisture': values.reduce(max),
      'water_consumption': _consumption(period ?? 'week'),
      'irrigation_history': [for (final z in zones) ..._history(z.uuid, 4)],
    };
  }

  Map<String, dynamic> _soilHealth() {
    String state(_Zone z) {
      if (!z.online) return 'OFFLINE';
      if (z.moisture < 35) return 'DRY';
      if (z.moisture > 80) return 'WET';
      return 'OK';
    }

    final sensors = [
      for (final z in _zones)
        {
          'uuid': z.uuid,
          'name': z.name,
          'state': state(z),
          'soil_moisture': z.online ? z.moisture.round() : null,
          'ideal_min': 35,
          'ideal_max': 80,
          'time_in_range_24h': z.online ? (z.moisture < 35 ? 58 : 91) : null,
          'readings_24h': z.online ? 288 : 140,
          'score': z.online ? (z.moisture < 35 ? 62 : 90) : null,
          'last_seen': z.toJson()['last_seen'],
        },
    ];
    int count(String s) => sensors.where((x) => x['state'] == s).length;
    final online = _zones.where((z) => z.online).toList();
    return {
      'status': count('DRY') > 0 ? 'ATTENTION' : 'GOOD',
      'score': 81,
      'avg_moisture':
          (online.map((z) => z.moisture).reduce((a, b) => a + b) /
                  online.length)
              .round(),
      'summary': {
        'total': sensors.length,
        'ok': count('OK'),
        'dry': count('DRY'),
        'wet': count('WET'),
        'offline': count('OFFLINE'),
        'fault': 0,
        'no_data': 0,
      },
      'sensors': sensors,
    };
  }

  Map<String, dynamic> _forecast() {
    final now = DateTime.now();
    return {
      'city': {'name': 'Campinas'},
      'list': [
        for (var i = 0; i < 16; i++)
          {
            'dt':
                now.add(Duration(hours: 3 * i)).millisecondsSinceEpoch ~/ 1000,
            'pop': i >= 9 && i <= 11 ? 0.8 : 0.1,
            if (i >= 9 && i <= 11) 'rain': {'3h': 4.2},
            'main': {'temp': 22 + (i % 8)},
            'weather': [
              {'main': i >= 9 && i <= 11 ? 'Rain' : 'Clouds', 'icon': '03d'},
            ],
          },
      ],
    };
  }

  static const _cropCatalog = {
    'crops': [
      {
        'key': 'alface',
        'name': 'Alface e folhosas',
        'phases': [
          {'key': 'muda', 'name': 'Muda / pegamento'},
          {'key': 'crescimento', 'name': 'Crescimento'},
        ],
      },
      {
        'key': 'tomate',
        'name': 'Tomate',
        'phases': [
          {'key': 'crescimento', 'name': 'Crescimento'},
          {
            'key': 'floracao',
            'name': 'Floração e frutificação',
            'notes':
                'Fase mais sensível: falta de água causa queda de flores e fundo-preto.',
          },
        ],
      },
      {
        'key': 'gramado',
        'name': 'Gramado',
        'phases': [
          {'key': 'manutencao', 'name': 'Manutenção'},
        ],
      },
    ],
    'soils': [
      {'key': 'arenoso', 'name': 'Arenoso (solto, seca rápido)'},
      {'key': 'medio', 'name': 'Médio (terra de horta)'},
      {'key': 'argiloso', 'name': 'Argiloso (barro, segura água)'},
    ],
  };

  Map<String, dynamic> _suggest(String? crop, String? phase, String? soil) {
    const base = {
      'alface:muda': [60, 15, 300, 6],
      'alface:crescimento': [55, 20, 480, 4],
      'tomate:crescimento': [50, 30, 600, 3],
      'tomate:floracao': [55, 30, 900, 3],
      'gramado:manutencao': [35, 240, 1200, 1],
    };
    final v = base['$crop:$phase'] ?? const [45, 60, 480, 2];
    final offset = soil == 'arenoso' ? 5 : (soil == 'argiloso' ? -5 : 0);
    final factor = soil == 'arenoso' ? 0.6 : (soil == 'argiloso' ? 1.4 : 1.0);
    return {
      'crop': crop,
      'phase': phase,
      'soil': soil,
      'moisture_threshold': v[0] + offset,
      'dry_time_minutes': v[1],
      'irrigation_duration_seconds': ((v[2] * factor) / 60).round() * 60,
      'max_irrigations_per_day': v[3],
      if (crop == 'tomate' && phase == 'floracao')
        'notes':
            'Fase mais sensível: falta de água causa queda de flores e fundo-preto.',
    };
  }

  String _now() => DateTime.now().toUtc().toIso8601String();

  String _id(String prefix) {
    _seq++;
    final hex = _seq.toRadixString(16).padLeft(12, '0');
    return '0d3c${prefix.padRight(4, '0')}-0000-4000-8000-$hex';
  }
}
