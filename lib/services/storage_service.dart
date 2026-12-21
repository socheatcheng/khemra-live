import 'package:shared_preferences/shared_preferences.dart';

class StorageService {
  StorageService(this._prefs);

  final SharedPreferences _prefs;

  static const _kBaseUrl = 'api_base_url';
  static const _kBaseUrlMigrationVersion = 'api_base_url_migration_version';
  static const _kAccessToken = 'access_token';
  static const _kRefreshToken = 'refresh_token';
  static const _kLanguageCode = 'language_code';
  static const _kLastPhone = 'last_phone';
  static const _kLastFullname = 'last_fullname';

  static const int _currentBaseUrlMigrationVersion = 1;
  static const String devServerBaseUrl = 'https://khemra-dev-api.khemranexus.com';
  static const String defaultBaseUrl = devServerBaseUrl;

  static const Set<String> _legacyLocalBaseUrls = {
    'http://10.0.2.2:8000',
    'http://127.0.0.1:8000',
    'http://172.16.10.197:8000',
  };

  /// One-time migration for existing installs that still have a legacy local
  /// server URL persisted in SharedPreferences. Runs once so any subsequent
  /// manual override in the UI is preserved.
  Future<void> migrateToDefaultServerIfNeeded() async {
    if (_prefs.getInt(_kBaseUrlMigrationVersion) ==
        _currentBaseUrlMigrationVersion) {
      return;
    }
    final stored = _prefs.getString(_kBaseUrl);
    if (stored != null &&
        _legacyLocalBaseUrls.contains(normalizeBaseUrl(stored))) {
      await _prefs.setString(_kBaseUrl, defaultBaseUrl);
      await clearTokens();
    }
    await _prefs.setInt(
      _kBaseUrlMigrationVersion,
      _currentBaseUrlMigrationVersion,
    );
  }

  static String normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed.isEmpty ? defaultBaseUrl : trimmed;
  }

  String get baseUrl =>
      normalizeBaseUrl(_prefs.getString(_kBaseUrl) ?? defaultBaseUrl);

  Future<void> setBaseUrl(String url) =>
      _prefs.setString(_kBaseUrl, normalizeBaseUrl(url));

  String? get accessToken => _prefs.getString(_kAccessToken);
  String? get refreshToken => _prefs.getString(_kRefreshToken);

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _prefs.setString(_kAccessToken, accessToken);
    await _prefs.setString(_kRefreshToken, refreshToken);
  }

  Future<void> updateAccessToken(String accessToken) =>
      _prefs.setString(_kAccessToken, accessToken);

  Future<void> clearTokens() async {
    await _prefs.remove(_kAccessToken);
    await _prefs.remove(_kRefreshToken);
  }

  String get languageCode {
    final stored = _prefs.getString(_kLanguageCode);
    return (stored == 'EN' || stored == 'KH') ? stored! : 'KH';
  }

  Future<void> setLanguageCode(String code) =>
      _prefs.setString(_kLanguageCode, code == 'EN' ? 'EN' : 'KH');

  String get lastPhone => _prefs.getString(_kLastPhone) ?? '+855';

  Future<void> setLastPhone(String phone) =>
      _prefs.setString(_kLastPhone, phone.trim());

  String get lastFullname =>
      _prefs.getString(_kLastFullname) ?? 'AI Live Tester';

  Future<void> setLastFullname(String fullname) =>
      _prefs.setString(_kLastFullname, fullname.trim());
}
