import 'dart:convert';

/// Rules the API enforces for a new password: 8 to 72 bytes in UTF-8
/// (72 is the most bcrypt takes into account). Checked in the forms so the
/// user gets the reason before a request is made. Login never uses this:
/// an existing password must keep working whatever its length.
const passwordMinLength = 8;
const passwordMaxBytes = 72;

const passwordPolicyHint = 'Use pelo menos $passwordMinLength caracteres.';

/// Returns the problem with [password], or null when it is acceptable.
String? validateNewPassword(String password) {
  if (password.length < passwordMinLength) {
    return 'A senha precisa ter pelo menos $passwordMinLength caracteres.';
  }
  if (utf8.encode(password).length > passwordMaxBytes) {
    return 'A senha é longa demais (máximo de $passwordMaxBytes bytes).';
  }
  return null;
}
