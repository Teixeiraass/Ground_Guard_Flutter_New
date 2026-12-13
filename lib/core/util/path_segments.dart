/// Validation for values that come from outside the app (a scanned QR code,
/// a BLE peripheral, typed text) and end up inside an API path.
///
/// Interpolating them raw lets `../`, `?` or `#` rewrite the request: a QR
/// reading `../controller-devices/unlink/<uuid>` would become an
/// authenticated call to a different endpoint. Every such value is checked
/// against a strict allowlist and percent-encoded before use.
library;

final _qrToken = RegExp(r'^[A-Za-z0-9_-]{1,128}$');
final _hardwareUid = RegExp(r'^[0-9A-F]{12}$');

class InvalidPathValueException implements Exception {
  final String message;
  const InvalidPathValueException(this.message);

  @override
  String toString() => message;
}

/// The sensor code from its QR label (or typed by hand), ready for a path.
String qrTokenSegment(String raw) {
  final token = raw.trim();
  if (!_qrToken.hasMatch(token)) {
    throw const InvalidPathValueException(
      'Este QR code não é de um sensor Ground Guard.',
    );
  }
  return Uri.encodeComponent(token);
}

/// A controller hardware id (12 hex digits), normalized to upper case, or
/// null when [raw] isn't one.
String? normalizeHardwareUid(String raw) {
  final uid = raw.trim().toUpperCase();
  return _hardwareUid.hasMatch(uid) ? uid : null;
}

/// The controller id reported over BLE (or typed), ready for a path.
String hardwareUidSegment(String raw) {
  final uid = normalizeHardwareUid(raw);
  if (uid == null) {
    throw const InvalidPathValueException(
      'Identificador da controladora inválido.',
    );
  }
  return Uri.encodeComponent(uid);
}
