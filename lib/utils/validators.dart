// Checks for the fields on the login and sign up screens.
// Each one gives back the text to show under the field, or null if it is ok.

const maxNameLength = 40;
const maxEmailLength = 100;
const minPasswordLength = 6;
const maxPasswordLength = 64;

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

String? checkName(String? value) {
  final name = value?.trim() ?? '';
  if (name.isEmpty) return 'Enter your name';
  if (name.length > maxNameLength) {
    return 'Use at most $maxNameLength characters';
  }
  return null;
}

String? checkEmail(String? value) {
  final email = value?.trim() ?? '';
  if (email.isEmpty) return 'Enter your email';
  if (email.length > maxEmailLength || !_emailPattern.hasMatch(email)) {
    return 'Enter a valid email address';
  }
  return null;
}

String? checkNewPassword(String? value) {
  final password = value ?? '';
  if (password.isEmpty) return 'Enter a password';
  if (password.length < minPasswordLength) {
    return 'Use at least $minPasswordLength characters';
  }
  if (password.length > maxPasswordLength) {
    return 'Use at most $maxPasswordLength characters';
  }
  return null;
}
