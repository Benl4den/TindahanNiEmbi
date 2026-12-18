String? customerNameIssue(String? text) {
  final value = text?.trim() ?? '';
  if (!RegExp(r'\p{L}', unicode: true).hasMatch(value) ||
      !RegExp(r"^[\p{L}\p{M} .’'\-]+$", unicode: true).hasMatch(value)) {
    return 'Enter a name using letters, spaces, periods, apostrophes or hyphens, like Juan Dela Cruz.';
  }
  return null;
}

String? mobileIssue(String? text) {
  if (text == null || text.trim().isEmpty) return null;
  final value = text.replaceAll(RegExp(r'[ ()-]'), '');
  return RegExp(r'^(?:0|\+63)9[0-9]{9}$').hasMatch(value)
      ? null
      : 'Use a Philippine mobile number like 09171234567 or +639171234567.';
}
