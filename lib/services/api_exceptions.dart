class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.message,
    this.devcode,
    this.validations,
    this.rawBody,
  });

  final int statusCode;
  final String message;
  final String? devcode;
  final dynamic validations;
  final String? rawBody;

  bool get isTokenInvalid =>
      statusCode == 401 ||
      devcode == 'TokenInvalid401' ||
      (statusCode == 403 && devcode == 'TokenInvalid401');

  bool get isActiveSessionUseLiveChat =>
      devcode == 'AiLiveSessionActiveUseLiveChat409';

  bool get isSessionConflict =>
      devcode == 'AiLiveSessionConflict409' ||
      (statusCode == 409 &&
          !isActiveSessionUseLiveChat &&
          devcode != 'MT409');

  bool get isSessionNotResumable =>
      devcode == 'AiLiveSessionNotResumable400';

  bool get isContinueUnsupportedMode =>
      devcode == 'AiLiveContinueUnsupportedMode400';

  bool get isTextInputRejected =>
      devcode != null && devcode!.startsWith('TEXT_INPUT_');

  bool get isMinuteTrackerConflict =>
      statusCode == 409 || devcode == 'MT409';

  bool get isNotFound =>
      statusCode == 404 || devcode == 'NOTFOUND404';

  bool get isAiGatewayQuotaExceeded =>
      statusCode == 402 || devcode == 'AIGW402';

  bool get isAiGatewayRateLimited =>
      statusCode == 429 || devcode == 'AIGW429';

  bool get isAiGatewayError =>
      statusCode == 502 || devcode == 'AIGW502';

  bool get isStorageUnavailable =>
      statusCode == 503 || devcode == 'STORAGE500';

  bool get isShopAccessDenied =>
      devcode == 'AiLiveShopAccessDenied403' ||
      (statusCode == 403 && !isTokenInvalid);

  bool get isProviderUnavailable =>
      statusCode == 502 ||
      statusCode == 503 ||
      devcode == 'AiLiveRoomProvider502' ||
      devcode == 'AiLiveServiceUnavailable503' ||
      devcode == 'AIGW502' ||
      devcode == 'STORAGE500';

  String? get validationSummary {
    final v = validations;
    if (v == null) return null;
    if (v is Map && v.isNotEmpty) {
      final parts = <String>[];
      v.forEach((key, value) {
        if (value is List) {
          parts.add('$key: ${value.join(", ")}');
        } else {
          parts.add('$key: $value');
        }
      });
      return parts.join(' • ');
    }
    final str = v.toString().trim();
    return str.isEmpty ? null : str;
  }

  String get displayMessage {
    final base = (devcode != null && devcode!.isNotEmpty)
        ? '[$devcode] $message'
        : message;
    final val = validationSummary;
    if (val != null && !message.contains(val)) {
      return '$base ($val)';
    }
    return base;
  }

  @override
  String toString() => 'ApiException($statusCode, $devcode): $message';
}
