import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/core/demo/demo_backend.dart';
import 'package:ground_guard_app/features/alerts/data/whatsapp_channel.dart';
import 'package:ground_guard_app/features/controllers/data/models/controller_device_model.dart';
import 'package:ground_guard_app/features/sharing/data/sharing_api.dart';

Map<String, dynamic> _map(dynamic v) => Map<String, dynamic>.from(v as Map);

void main() {
  group('controller role', () {
    ControllerDeviceModel parse(String? role) => ControllerDeviceModel.fromJson(
      {'uuid': 'c1', 'name': 'Sítio', 'role': ?role},
    );

    test('older servers send no role: the user owns everything listed', () {
      final c = parse(null);
      expect(c.isOwner, isTrue);
      expect(c.canOperate, isTrue);
    });

    test('operators irrigate but do not own', () {
      final c = parse('OPERATOR');
      expect(c.isOwner, isFalse);
      expect(c.canOperate, isTrue);
    });

    test('viewers only watch', () {
      final c = parse('VIEWER');
      expect(c.isOwner, isFalse);
      expect(c.canOperate, isFalse);
    });

    test('role survives a round trip', () {
      expect(
        ControllerDeviceModel.fromJson(parse('VIEWER').toJson()).role,
        'VIEWER',
      );
    });
  });

  test('role labels', () {
    expect(PropertyRole.label('OPERATOR'), 'Operador');
    expect(PropertyRole.label('VIEWER'), 'Visualizador');
    expect(PropertyRole.label(null), 'Dono');
  });

  group('demo', () {
    late DemoBackend backend;
    setUp(() => backend = DemoMode.start());
    tearDown(DemoMode.stop);

    test('members and invites', () {
      final path = '/controller-devices/$demoControllerUuid';
      final members = (backend.handle('GET', '$path/members').data as List)
          .map((m) => PropertyMember.fromJson(_map(m)))
          .toList();
      expect(members.single.role, PropertyRole.viewer);

      final created = backend.handle(
        'POST',
        '$path/invites',
        body: {'role': 'OPERATOR'},
      );
      expect(created.statusCode, 201);
      final invite = PropertyInvite.fromJson(_map(created.data));
      expect(invite.code, startsWith('DEMO-'));
      expect(backend.handle('GET', '$path/invites').data as List, hasLength(1));

      backend.handle(
        'PUT',
        '$path/members/${members.single.userUuid}',
        body: {'role': 'OPERATOR'},
      );
      expect(
        PropertyMember.fromJson(
          _map((backend.handle('GET', '$path/members').data as List).single),
        ).role,
        PropertyRole.operator,
      );
    });

    test('whatsapp verification', () {
      const path = '/notification-channels/whatsapp';
      var c = WhatsappChannel.fromJson(_map(backend.handle('GET', path).data));
      expect(c.available, isTrue);
      expect(c.verified, isFalse);

      c = WhatsappChannel.fromJson(
        _map(
          backend.handle('PUT', path, body: {'phone': '(11) 99999-8888'}).data,
        ),
      );
      expect(c.codePending, isTrue);
      expect(c.phone, '+5511999998888');

      expect(
        backend.handle('POST', '$path/verify', body: {'code': '12'}).statusCode,
        400,
      );
      c = WhatsappChannel.fromJson(
        _map(
          backend.handle('POST', '$path/verify', body: {'code': '123456'}).data,
        ),
      );
      expect(c.verified, isTrue);
      expect(c.enabled, isTrue);

      c = WhatsappChannel.fromJson(
        _map(backend.handle('PATCH', path, body: {'enabled': false}).data),
      );
      expect(c.enabled, isFalse);
    });
  });
}
