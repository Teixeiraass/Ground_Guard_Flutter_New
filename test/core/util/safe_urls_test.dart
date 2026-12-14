import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/core/util/api_config.dart';
import 'package:ground_guard_app/core/util/safe_urls.dart';

void main() {
  group('storeUri', () {
    test('aceita links das lojas', () {
      for (final url in [
        'https://play.google.com/store/apps/details?id=com.groundguard.app',
        'https://apps.apple.com/br/app/ground-guard/id123456789',
        'itms-apps://apps.apple.com/app/id123456789',
        'market://details?id=com.groundguard.app',
        '  https://apps.apple.com/app/id1  ',
      ]) {
        expect(storeUri(url), isNotNull, reason: url);
      }
    });

    test('recusa qualquer outra coisa', () {
      for (final url in [
        '',
        'http://play.google.com/store/apps/details?id=x',
        'https://play.google.com.evil.example/store',
        'https://evil.example/play.google.com',
        'tel:+5511999999999',
        'intent://scan/#Intent;scheme=zxing;end',
        'javascript:alert(1)',
        'file:///etc/passwd',
        'otherapp://open',
        'not a url',
      ]) {
        expect(storeUri(url), isNull, reason: url);
      }
    });
  });

  group('httpsUri', () {
    test('só aceita https com host', () {
      expect(httpsUri('https://youtu.be/abc'), isNotNull);
      for (final url in [
        null,
        '',
        'http://youtu.be/abc',
        'https://',
        'vnd.youtube://abc',
        'javascript:alert(1)',
      ]) {
        expect(httpsUri(url), isNull, reason: '$url');
      }
    });
  });

  group('ApiConfig.checkedOrigin', () {
    test('release só aceita https', () {
      expect(
        ApiConfig.checkedOrigin(
          'https://api.ground-guard.com.br',
          release: true,
        ),
        'https://api.ground-guard.com.br',
      );
      for (final origin in [
        'http://192.168.15.7:8080',
        'http://api.ground-guard.com.br',
        'ftp://x',
        '',
      ]) {
        expect(
          () => ApiConfig.checkedOrigin(origin, release: true),
          throwsStateError,
          reason: origin,
        );
      }
    });

    test('debug continua podendo usar http local', () {
      expect(
        ApiConfig.checkedOrigin('http://192.168.15.7:8080', release: false),
        'http://192.168.15.7:8080',
      );
    });
  });
}
