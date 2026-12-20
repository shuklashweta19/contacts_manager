final _emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
final _phoneAllowedCharsRegex = RegExp(r'^[0-9+\-\s()]+$');
final _digitRegex = RegExp(r'\d');

String? validateFirstName(String? value) {
  if (value == null || value.trim().isEmpty) {
    return 'First name is required.';
  }
  return null;
}

String? validateEmail(String? value) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) {
    return 'Email is required.';
  }
  if (!_emailRegex.hasMatch(trimmed)) {
    return 'Enter a valid email address.';
  }
  return null;
}

String? validatePhone(String? value) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) {
    return 'Phone number is required.';
  }
  if (!_phoneAllowedCharsRegex.hasMatch(trimmed)) {
    return 'Use only digits, +, -, spaces, or parentheses.';
  }
  final digitCount = _digitRegex.allMatches(trimmed).length;
  if (digitCount < 7 || digitCount > 15) {
    return 'Phone number must have 7 to 15 digits.';
  }
  return null;
}
