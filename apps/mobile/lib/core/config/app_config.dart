import 'package:flutter/foundation.dart';

class AppConfig {
  AppConfig._();

  /// Base URL of the WASL API including the version prefix.
  ///
  /// Override at build time:
  ///   flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8000/api/v1
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  static String get apiBaseUrl {
    if (baseUrl.isNotEmpty) return baseUrl;
    // Android emulator reaches the dev host machine via 10.0.2.2.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000/api/v1';
    }
    return 'http://localhost:8000/api/v1';
  }

  static bool isHttpsUrl(String url) =>
      url.trim().toLowerCase().startsWith('https://');

  /// Release builds must talk to an HTTPS API; plain HTTP is only allowed
  /// for debug/emulator development against 10.0.2.2/localhost.
  static void assertReleaseBaseUrl(
    String url, {
    required bool isRelease,
    bool allowInsecure = false,
  }) {
    if (isRelease && !allowInsecure && !isHttpsUrl(url)) {
      throw StateError(
        'Release builds require an https API_BASE_URL (got: $url). '
        'Pass --dart-define=API_BASE_URL=https://…',
      );
    }
  }
}

/// Algerian wilayas (58) formatted as "<code> – <name>".
/// The first entry is the default (Algiers, as in the showcase design).
const List<String> kWilayas = <String>[
  '16 – Alger',
  '01 – Adrar',
  '02 – Chlef',
  '03 – Laghouat',
  '04 – Oum El Bouaghi',
  '05 – Batna',
  '06 – Béjaïa',
  '07 – Biskra',
  '08 – Béchar',
  '09 – Blida',
  '10 – Bouira',
  '11 – Tamanrasset',
  '12 – Tébessa',
  '13 – Tlemcen',
  '14 – Tiaret',
  '15 – Tizi Ouzou',
  '17 – Djelfa',
  '18 – Jijel',
  '19 – Sétif',
  '20 – Saïda',
  '21 – Skikda',
  '22 – Sidi Bel Abbès',
  '23 – Annaba',
  '24 – Guelma',
  '25 – Constantine',
  '26 – Médéa',
  '27 – Mostaganem',
  '28 – M\'Sila',
  '29 – Mascara',
  '30 – Ouargla',
  '31 – Oran',
  '32 – El Bayadh',
  '33 – Illizi',
  '34 – Bordj Bou Arréridj',
  '35 – Boumerdès',
  '36 – El Tarf',
  '37 – Tindouf',
  '38 – Tissemsilt',
  '39 – El Oued',
  '40 – Khenchela',
  '41 – Souk Ahras',
  '42 – Tipaza',
  '43 – Mila',
  '44 – Aïn Defla',
  '45 – Naâma',
  '46 – Aïn Témouchia',
  '47 – Ghardaïa',
  '48 – Relizane',
  '49 – Timimoun',
  '50 – Bordj Badji Mokhtar',
  '51 – Ouled Djellal',
  '52 – Béni Abbès',
  '53 – In Salah',
  '54 – In Guezzam',
  '55 – Touggourt',
  '56 – Djanet',
  '57 – El M\'Ghair',
  '58 – El Meniaa',
];

const String kDefaultWilaya = '16 – Alger';
