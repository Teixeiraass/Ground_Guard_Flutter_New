import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/core/util/password_policy.dart';

void main() {
  test('aceita senhas de 8 caracteres a 72 bytes', () {
    expect(validateNewPassword('12345678'), isNull);
    expect(validateNewPassword('a' * 72), isNull);
    expect(validateNewPassword('uma frase longa com espaços'), isNull);
  });

  test('recusa senha curta', () {
    for (final short in ['', '1234567', 'abc']) {
      expect(validateNewPassword(short), contains('pelo menos 8'));
    }
  });

  test('o limite superior é em bytes, não em caracteres', () {
    expect(validateNewPassword('a' * 73), contains('longa demais'));
    // 40 letras acentuadas são 80 bytes em UTF-8.
    expect(validateNewPassword('ç' * 40), contains('longa demais'));
    expect(validateNewPassword('ç' * 36), isNull);
  });
}
