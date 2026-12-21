class SendOtpResponse {
  const SendOtpResponse({
    required this.devcode,
    required this.checkUser,
    this.text,
  });

  final String devcode;
  final bool checkUser;
  final String? text;

  factory SendOtpResponse.fromJson(Map<String, dynamic> json) {
    final success =
        (json['success'] as Map<String, dynamic>?) ??
        (json['messages'] as Map<String, dynamic>?) ??
        json;
    return SendOtpResponse(
      devcode: success['devcode']?.toString() ?? '',
      checkUser: success['check_user'] == true,
      text: success['text']?.toString(),
    );
  }
}

class AuthTokens {
  const AuthTokens({
    required this.accessToken,
    required this.refreshToken,
    this.userCode,
    this.newUser,
    this.firstTime,
  });

  final String accessToken;
  final String refreshToken;
  final String? userCode;
  final bool? newUser;
  final bool? firstTime;

  factory AuthTokens.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>?;
    final results = (data?['results'] as Map<String, dynamic>?) ?? json;
    return AuthTokens(
      accessToken: results['access_token']?.toString() ?? '',
      refreshToken: results['refresh_token']?.toString() ?? '',
      userCode: results['user_code']?.toString(),
      newUser: results['new_user'] is bool ? results['new_user'] as bool : null,
      firstTime:
          results['first_time'] is bool ? results['first_time'] as bool : null,
    );
  }
}

class UserProfile {
  const UserProfile({
    required this.displayName,
    this.userCode,
    this.phoneNumber,
    this.username,
    this.email,
    this.raw = const {},
  });

  final String displayName;
  final String? userCode;
  final String? phoneNumber;
  final String? username;
  final String? email;
  final Map<String, dynamic> raw;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>?;
    final results = (data?['results'] as Map<String, dynamic>?) ?? json;

    String? pickString(List<String> keys) {
      for (final key in keys) {
        final value = results[key];
        if (value != null && value.toString().trim().isNotEmpty) {
          return value.toString().trim();
        }
      }
      return null;
    }

    final firstName = pickString(['first_name', 'firstname']);
    final lastName = pickString(['last_name', 'lastname']);
    final combined = [
      ?firstName,
      ?lastName,
    ].join(' ').trim();

    final displayName =
        pickString(['fullname', 'full_name', 'name']) ??
        (combined.isNotEmpty ? combined : null) ??
        pickString(['username', 'phone_number', 'phone', 'user_code']) ??
        'Khemra User';

    return UserProfile(
      displayName: displayName,
      userCode: pickString(['user_code', 'code']),
      phoneNumber: pickString(['phone_number', 'phone']),
      username: pickString(['username']),
      email: pickString(['email']),
      raw: results,
    );
  }
}
