import 'package:flutter_test/flutter_test.dart';
import 'package:vorio_marketplace/core/config/app_config.dart';
import 'package:vorio_marketplace/core/utils/formatters.dart';

void main() {
  group('formatMoneyMinor', () {
    test('formats whole dinars with thousands grouping (en)', () {
      expect(formatMoneyMinor(2490000, 'en'), '24,900 DA');
      expect(formatMoneyMinor(1690000, 'en'), '16,900 DA');
      expect(formatMoneyMinor(40000, 'en'), '400 DA');
      expect(formatMoneyMinor(0, 'en'), '0 DA');
    });

    test('uses space grouping and comma decimals (fr)', () {
      expect(formatMoneyMinor(2490000, 'fr'), '24 900 DA');
      expect(formatMoneyMinor(123450, 'fr'), '1 234,50 DA');
    });

    test('keeps centimes when present (en/ar)', () {
      expect(formatMoneyMinor(123450, 'en'), '1,234.50 DA');
      expect(formatMoneyMinor(123405, 'ar'), '1,234.05 DA');
    });

    test('handles negatives (discounts)', () {
      expect(formatMoneyMinor(-50000, 'en'), '-500 DA');
    });
  });

  group('formatCompactCount', () {
    test('compacts thousands', () {
      expect(formatCompactCount(999), '999');
      expect(formatCompactCount(1200), '1.2k');
      expect(formatCompactCount(2000), '2k');
      expect(formatCompactCount(1245000), '1245k');
    });
  });

  group('parsePriceToMinor', () {
    test('parses grouped and decimal prices', () {
      expect(parsePriceToMinor('24 900'), 2490000);
      expect(parsePriceToMinor('24,900.50'), 2490050);
      expect(parsePriceToMinor('abc'), isNull);
      expect(parsePriceToMinor(''), isNull);
      expect(parsePriceToMinor('-5'), isNull);
    });
  });

  group('validators', () {
    test('email', () {
      expect(isValidEmail('user@example.dz'), isTrue);
      expect(isValidEmail('not-an-email'), isFalse);
    });

    test('algerian phone', () {
      expect(isValidAlgerianPhone('0550 12 34 56'), isTrue);
      expect(isValidAlgerianPhone('+213550123456'), isTrue);
      expect(isValidAlgerianPhone('1234'), isFalse);
    });
  });

  group('release https assertion', () {
    test('release requires https, debug allows local http', () {
      expect(
        () => AppConfig.assertReleaseBaseUrl('http://10.0.2.2:8000/api/v1',
            isRelease: true),
        throwsStateError,
      );
      AppConfig.assertReleaseBaseUrl('https://api.vorio.example/api/v1',
          isRelease: true);
      AppConfig.assertReleaseBaseUrl('http://10.0.2.2:8000/api/v1',
          isRelease: false);
      expect(AppConfig.isHttpsUrl('https://x.dz'), isTrue);
      expect(AppConfig.isHttpsUrl('http://localhost:8000'), isFalse);
    });
  });

  group('formatDate', () {
    test('localizes month names', () {
      final DateTime d = DateTime(2026, 12, 15);
      expect(formatDate(d, 'en'), 'Dec 15, 2026');
      expect(formatDate(d, 'fr'), 'déc. 15, 2026');
      expect(formatDate(d, 'ar'), contains('2026'));
      expect(formatDate(null, 'en'), '');
    });
  });
}
