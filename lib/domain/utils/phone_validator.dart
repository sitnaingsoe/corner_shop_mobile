/// Validates optional phone numbers across Customer, Supplier, and Shop forms.
///
/// Accepts Myanmar mobile (`09...`, `+959...`, `959...`), Myanmar landline
/// (`01...`–`08...`), and standard international (`+<8-15 digits>`) numbers.
/// Spaces and hyphens are allowed for readability.
class PhoneValidator {
  const PhoneValidator._();

  static final RegExp _allowedChars = RegExp(r'^\+?[0-9\s\-]+$');
  static final RegExp _myanmarMobileLocal = RegExp(r'^09\d{7,9}$');
  static final RegExp _myanmarMobileIntl = RegExp(r'^\+?959\d{7,9}$');
  static final RegExp _myanmarLandline = RegExp(r'^0[1-8]\d{6,8}$');
  static final RegExp _international = RegExp(r'^\+\d{8,15}$');

  /// Strips spaces and hyphens while preserving an optional leading `+`.
  static String normalize(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    return trimmed.replaceAll(RegExp(r'[\s\-]+'), '');
  }

  /// Returns `true` when [raw] is empty or matches a valid phone format.
  static bool isValidOptional(String? raw) => validateOptional(raw) == null;

  /// Returns a Burmese error message when [raw] is non-empty and invalid,
  /// or `null` when valid / empty.
  static String? validateOptional(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return null;

    if (!_allowedChars.hasMatch(trimmed)) {
      return 'ဖုန်းနံပါတ်တွင် ဂဏန်း၊ +၊ - နှင့် space သာ ထည့်သွင်းပါ။';
    }

    final compact = normalize(trimmed);
    if (_myanmarMobileLocal.hasMatch(compact) ||
        _myanmarMobileIntl.hasMatch(compact) ||
        _myanmarLandline.hasMatch(compact) ||
        _international.hasMatch(compact)) {
      return null;
    }

    return 'ဖုန်းနံပါတ် ပုံစံ မမှန်ကန်ပါ (ဥပမာ - 09123456789 သို့မဟုတ် +959123456789)။';
  }
}
