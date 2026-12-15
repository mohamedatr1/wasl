/// Money is transported as integer minor units (centimes).
/// 2490000 centimes -> "24,900 DA".
String formatMoneyMinor(int minor, String languageCode) {
  final bool isFr = languageCode == 'fr';
  final String groupSep = isFr ? ' ' : ',';
  final String decimalSep = isFr ? ',' : '.';
  final bool negative = minor < 0;
  final int abs = minor.abs();
  final int major = abs ~/ 100;
  final int cents = abs % 100;
  final String grouped = _groupThousands(major, groupSep);
  final String sign = negative ? '-' : '';
  if (cents == 0) return '$sign$grouped DA';
  return '$sign$grouped$decimalSep${cents.toString().padLeft(2, '0')} DA';
}

String _groupThousands(int value, String sep) {
  final String digits = value.toString();
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(sep);
    out.write(digits[i]);
  }
  return out.toString();
}

/// Compact review counts: 1245 -> "1.2k".
String formatCompactCount(int value) {
  if (value < 1000) return value.toString();
  final double k = value / 1000;
  String s = k.toStringAsFixed(1);
  if (s.endsWith('.0')) s = s.substring(0, s.length - 2);
  return '${s}k';
}

String formatRating(double rating) {
  if (rating <= 0) return '0.0';
  return rating.toStringAsFixed(1);
}

const Map<String, List<String>> _months = <String, List<String>>{
  'en': <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ],
  'fr': <String>[
    'janv.',
    'févr.',
    'mars',
    'avr.',
    'mai',
    'juin',
    'juil.',
    'août',
    'sept.',
    'oct.',
    'nov.',
    'déc.',
  ],
  'ar': <String>[
    'يناير',
    'فبراير',
    'مارس',
    'أفريل',
    'ماي',
    'جوان',
    'جويلية',
    'أوت',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ],
};

String formatDate(DateTime? date, String languageCode) {
  if (date == null) return '';
  final List<String> months = _months[languageCode] ?? _months['en']!;
  final String month = months[date.month - 1];
  if (languageCode == 'ar') return '${date.day} $month ${date.year}';
  return '$month ${date.day}, ${date.year}';
}

/// Parses a user-entered price in DA (e.g. "24 900" or "24,900.50")
/// into minor units. Returns null when unparseable.
int? parsePriceToMinor(String raw) {
  String s =
      raw.replaceAll(' ', '').replaceAll('\u202F', '').replaceAll('\u00A0', '');
  if (s.contains(',') && s.contains('.')) {
    // "24,900.50" — comma is a thousands separator.
    s = s.replaceAll(',', '');
  } else if (s.contains(',')) {
    if (RegExp(r'^\d{1,3}(,\d{3})+$').hasMatch(s)) {
      s = s.replaceAll(',', '');
    } else {
      // Decimal comma, e.g. fr "1234,50".
      s = s.replaceAll(',', '.');
    }
  }
  if (s.isEmpty) return null;
  final double? value = double.tryParse(s);
  if (value == null || value < 0) return null;
  return (value * 100).round();
}

bool isValidEmail(String value) {
  final String v = value.trim();
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v);
}

bool isValidAlgerianPhone(String value) {
  final String v = value.replaceAll(' ', '').replaceAll('-', '');
  return RegExp(r'^(\+213|00213|0)(5|6|7)[0-9]{8}$').hasMatch(v);
}
