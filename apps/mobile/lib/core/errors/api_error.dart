import '../localization/app_localizations.dart';

/// Typed failure carrying the backend error-envelope code/message.
class ApiFailure implements Exception {
  const ApiFailure({
    required this.code,
    required this.message,
    this.statusCode,
  });

  final String code;
  final String message;
  final int? statusCode;

  bool get isUnauthorized => statusCode == 401 || code == 'unauthorized';

  String friendlyMessage(AppLocalizations l10n) {
    switch (code) {
      case 'network_error':
      case 'connection_error':
        return l10n.t('no_internet');
      case 'unauthorized':
        return l10n.t('session_expired');
      case 'not_found':
        return l10n.t('not_found');
      case 'validation_error':
        return message.isNotEmpty ? message : l10n.t('check_fields');
      default:
        return message.isNotEmpty ? message : l10n.t('something_went_wrong');
    }
  }

  @override
  String toString() => 'ApiFailure($statusCode, $code, $message)';
}

ApiFailure failureFromBody(dynamic body, int? statusCode) {
  String code = 'server_error';
  String message = '';
  if (body is Map) {
    final dynamic err = body['error'];
    if (err is Map) {
      code = (err['code'] ?? code).toString();
      message = (err['message'] ?? '').toString();
    } else {
      message = (body['message'] ?? body['detail'] ?? '').toString();
      if (body['code'] != null) code = body['code'].toString();
    }
  } else if (body is String) {
    message = body;
  }
  return ApiFailure(code: code, message: message, statusCode: statusCode);
}
