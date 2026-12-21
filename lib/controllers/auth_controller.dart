import 'package:flutter/foundation.dart';

import '../models/auth_models.dart';
import '../services/api_exceptions.dart';
import '../services/debug_log_store.dart';
import '../services/khemra_api_client.dart';
import '../services/storage_service.dart';

class AuthController extends ChangeNotifier {
  AuthController({
    required this._storage,
    required this._api,
    required this._debugLog,
  }) {
    _baseUrl = _storage.baseUrl;
    _languageCode = _storage.languageCode;
    _api.setOnSessionExpired(_handleSessionExpired);
  }

  final StorageService _storage;
  final KhemraApiClient _api;
  final DebugLogStore _debugLog;

  bool _isInitializing = true;
  bool _isAuthenticated = false;
  bool _isBusy = false;
  late String _baseUrl;
  late String _languageCode;
  UserProfile? _userProfile;
  SendOtpResponse? _lastOtpResponse;
  String? _errorMessage;
  String? _infoMessage;

  bool get isInitializing => _isInitializing;
  bool get isAuthenticated => _isAuthenticated;
  bool get isBusy => _isBusy;
  String get baseUrl => _baseUrl;
  String get languageCode => _languageCode;
  UserProfile? get userProfile => _userProfile;
  SendOtpResponse? get lastOtpResponse => _lastOtpResponse;
  String? get errorMessage => _errorMessage;
  String? get infoMessage => _infoMessage;
  String get lastPhone => _storage.lastPhone;
  String get lastFullname => _storage.lastFullname;

  Future<void> initialize() async {
    _isInitializing = true;
    notifyListeners();

    final token = _storage.accessToken;
    if (token != null && token.isNotEmpty) {
      try {
        _userProfile = await _api.getMyProfile(languageCode: _languageCode);
        _isAuthenticated = true;
        _debugLog.info(
          'Restored authenticated session',
          detail:
              '${_userProfile?.displayName} (${_userProfile?.userCode ?? "-"})',
        );
      } catch (e) {
        _debugLog.error('Stored session invalid, clearing tokens', detail: '$e');
        await _storage.clearTokens();
        _isAuthenticated = false;
        _userProfile = null;
      }
    }

    _isInitializing = false;
    notifyListeners();
  }

  Future<void> updateBaseUrl(String rawUrl) async {
    await _storage.setBaseUrl(rawUrl);
    _baseUrl = _storage.baseUrl;
    _debugLog.info('Updated API_BASE_URL', detail: _baseUrl);
    notifyListeners();
  }

  Future<bool> checkServerHealth() async {
    _setBusy(true);
    try {
      await _api.checkHealth();
      _errorMessage = null;
      _infoMessage = 'Server reachable: $_baseUrl/health/ (200 OK)';
      return true;
    } on ApiException catch (e) {
      _errorMessage = 'Health check failed (${e.displayMessage}).';
      _infoMessage = null;
      return false;
    } catch (e) {
      _errorMessage = 'Health check failed: $e';
      _infoMessage = null;
      return false;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> setLanguageCode(String code) async {
    final normalized = code == 'EN' ? 'EN' : 'KH';
    await _storage.setLanguageCode(normalized);
    _languageCode = normalized;
    notifyListeners();
  }

  void clearMessages() {
    _errorMessage = null;
    _infoMessage = null;
    notifyListeners();
  }

  Future<bool> sendOtp(String phoneNumber) async {
    final trimmed = phoneNumber.trim();
    if (trimmed.isEmpty) {
      _errorMessage = 'Please enter a phone number (e.g. +85512345678).';
      notifyListeners();
      return false;
    }

    _setBusy(true);
    try {
      await _storage.setLastPhone(trimmed);
      final res = await _api.sendOtp(trimmed);
      _lastOtpResponse = res;
      _infoMessage = res.checkUser
          ? 'OTP sent (${res.devcode}) • Existing user found. Dev OTP: 123456'
          : 'OTP sent (${res.devcode}) • New user registration. Dev OTP: 123456';
      _errorMessage = null;
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _setBusy(false);
    }
  }

  Future<bool> verifyOtpAndLogin({
    required String phoneNumber,
    required String pinCode,
    required String fullname,
  }) async {
    if (phoneNumber.trim().isEmpty || pinCode.trim().isEmpty) {
      _errorMessage = 'Phone number and OTP pin code are required.';
      notifyListeners();
      return false;
    }

    _setBusy(true);
    try {
      await _storage.setLastPhone(phoneNumber);
      await _storage.setLastFullname(fullname);
      final tokens = await _api.verifyOtpAndRegister(
        phoneNumber: phoneNumber,
        pinCode: pinCode,
        fullname: fullname,
      );
      if (tokens.accessToken.isEmpty) {
        throw const ApiException(
          statusCode: 500,
          message: 'Server returned an empty access_token.',
        );
      }
      await _storage.saveTokens(
        accessToken: tokens.accessToken,
        refreshToken: tokens.refreshToken,
      );
      await _loadProfileAfterLogin(fallbackUserCode: tokens.userCode);
      _isAuthenticated = true;
      _errorMessage = null;
      _infoMessage = null;
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.displayMessage;
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _setBusy(false);
    }
  }

  Future<bool> adminLogin({
    required String username,
    required String password,
  }) async {
    if (username.trim().isEmpty || password.isEmpty) {
      _errorMessage = 'Username and password are required.';
      notifyListeners();
      return false;
    }

    _setBusy(true);
    try {
      final tokens = await _api.adminLogin(
        username: username,
        password: password,
      );
      if (tokens.accessToken.isEmpty) {
        throw const ApiException(
          statusCode: 500,
          message: 'Server returned an empty access_token.',
        );
      }
      await _storage.saveTokens(
        accessToken: tokens.accessToken,
        refreshToken: tokens.refreshToken,
      );
      await _loadProfileAfterLogin();
      _isAuthenticated = true;
      _errorMessage = null;
      _infoMessage = null;
      return true;
    } on ApiException catch (e) {
      if (e.statusCode == 403) {
        _errorMessage =
            '${e.displayMessage}\nNote: /api/v1/auth/login is for Admin/Staff only. Standard mobile users must use Phone OTP login.';
      } else {
        _errorMessage = e.displayMessage;
      }
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> refreshProfile() async {
    try {
      _userProfile = await _api.getMyProfile(languageCode: _languageCode);
      notifyListeners();
    } catch (e) {
      _debugLog.error('Failed to refresh profile', detail: '$e');
    }
  }

  Future<void> logout() async {
    _setBusy(true);
    try {
      await _api.logout();
      _debugLog.info('Logged out cleanly via /api/v1/auth/logout');
    } catch (e) {
      _debugLog.error('Logout endpoint returned error (clearing local tokens)', detail: '$e');
    } finally {
      await _storage.clearTokens();
      _isAuthenticated = false;
      _userProfile = null;
      _lastOtpResponse = null;
      _errorMessage = null;
      _infoMessage = 'Logged out.';
      _setBusy(false);
    }
  }

  Future<void> _loadProfileAfterLogin({String? fallbackUserCode}) async {
    try {
      _userProfile = await _api.getMyProfile(languageCode: _languageCode);
    } catch (e) {
      _debugLog.error('my-profile failed right after login', detail: '$e');
      _userProfile = UserProfile(
        displayName: _storage.lastFullname,
        userCode: fallbackUserCode,
        phoneNumber: _storage.lastPhone,
      );
    }
  }

  void _handleSessionExpired() {
    if (!_isAuthenticated) return;
    _isAuthenticated = false;
    _userProfile = null;
    _errorMessage = 'Session expired (TokenInvalid401). Please log in again.';
    _infoMessage = null;
    notifyListeners();
  }

  void _setBusy(bool busy) {
    _isBusy = busy;
    notifyListeners();
  }
}
