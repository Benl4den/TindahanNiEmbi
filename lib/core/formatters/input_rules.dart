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
  // Older records may contain short contact entries (for example "0912").
  // Accept those when entered or edited while still rejecting letters and
  // implausibly long values. Do not force existing stores to rewrite contacts.
  return RegExp(r'^(?:0|\+63)?[0-9]{4,15}$').hasMatch(value)
      ? null
      : 'Enter 4–15 digits, optionally starting with +63. You can also leave this field blank.';
}
