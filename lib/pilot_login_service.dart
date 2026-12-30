import 'dart:convert';

import 'package:http/http.dart' as http;

enum PilotStage {
  changePassword,
  changeTotp,
  totpDone,
  invitation,
  inviteLogin,
  resetRequest,
  resetSent,
  resetPassword,
  resetDone,
  login,
  start,
  enroll,
  factor,
  recover,
  security,
  recoveryCodes,
  redirect,
  refresh,
  complete,
}

class PilotState {
  final PilotStage stage;
  final String? csrf;
  final String? seed;
  final String? location;
  final bool passkey;
  final bool passkeyOnly;
  final bool manageRecovery;
  final int passkeyCount;
  final int recoveryCount;
  final List<String> recoveryCodes;
  final List<Map<String, dynamic>> keys, sessions;
  final bool enrolled;
  final bool reset, resetEnabled, localOnly;

  PilotState.fromJson(Map<String, dynamic> json)
    : stage = json['stage'] == 'recovery-codes'
          ? PilotStage.recoveryCodes
          : PilotStage.values.byName(json['stage'] as String),
      csrf = json['csrf'] as String?,
      seed = json['seed'] as String?,
      location = json['location'] as String?,
      keys = List<Map<String, dynamic>>.from(json['keys'] ?? const []),
      sessions = List<Map<String, dynamic>>.from(json['sessions'] ?? const []),
      passkeyOnly = json['passkey_only'] == true,
      passkey = json['passkey'] == true,
      manageRecovery = json['manage_recovery'] == true,
      passkeyCount = json['passkey_count'] as int? ?? 0,
      recoveryCount = json['recovery_count'] as int? ?? 0,
      recoveryCodes = List<String>.from(json['codes'] as List? ?? const []),
      localOnly = json['local_only'] == true,
      reset = json['reset'] == true,
      resetEnabled = json['reset_enabled'] == true,
      enrolled = json['notice'] == 'enrolled';
}

class PilotRequestException implements Exception {
  final int status;
  const PilotRequestException(this.status);
}

class PilotLoginService {
  static const _prefix = '/auth/pilot';
  static const _accept = {'Accept': 'application/json'};
  final http.Client client;
  final Uri origin;

  const PilotLoginService(this.client, this.origin);

  Future<({bool enabled, bool account, bool local, bool localOnly})>
  availability() async {
    final response = await client
        .get(origin.resolve('$_prefix/availability'), headers: _accept)
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      return (enabled: false, account: false, local: false, localOnly: false);
    }
    final data = _json(response);
    return (
      enabled: data['enabled'] == true,
      account: data['account'] == true,
      local: data['local'] == true,
      localOnly: data['local_only'] == true,
    );
  }

  Future<PilotState> state() async {
    final response = await client
        .get(origin.resolve('$_prefix/state'), headers: _accept)
        .timeout(const Duration(seconds: 10));
    return PilotState.fromJson(_json(response));
  }

  Future<PilotState> start(String csrf) => _form('/start', {'csrf': csrf});

  Future<PilotState> manage(
    String csrf,
    String action, [
    Map<String, String> values = const {},
  ]) => _form('/account/$action', {'csrf': csrf, ...values});

  Future<PilotState> invitation(String token) =>
      _form('/invitation', {'token': token});
  Future<PilotState> requestReset(String identifier) =>
      _form('/reset/request', {'identifier': identifier});
  Future<PilotState> startReset(String token, String password) =>
      _form('/reset/start', {'token': token, 'password': password});

  Future<PilotState> password(String identifier, String password) =>
      _form('/login', {'identifier': identifier, 'password': password});

  Future<PilotState> enroll(String csrf, String password, String code) =>
      _form('/enroll', {'csrf': csrf, 'password': password, 'code': code});

  Future<PilotState> totp(String csrf, String code) =>
      _form('/factor', {'csrf': csrf, 'code': code});

  Future<PilotState> startRecovery(String csrf, String code) =>
      _form('/recover/start', {'csrf': csrf, 'recovery_code': code});

  Future<PilotState> confirmRecovery(String csrf, String code) =>
      _form('/recover', {'csrf': csrf, 'code': code});

  Future<PilotState> generateRecoveryCodes(String csrf) =>
      _form('/recovery-codes', {'csrf': csrf});

  Future<PilotState> _form(String suffix, Map<String, String> fields) async {
    final response = await client
        .post(origin.resolve('$_prefix$suffix'), headers: _accept, body: fields)
        .timeout(const Duration(seconds: 15));
    final next = PilotState.fromJson(_json(response));
    return next.stage == PilotStage.refresh ? state() : next;
  }

  Future<Map<String, dynamic>> enrollmentOptions(
    String csrf,
    String password,
  ) async {
    final response = await _passkeyPost('enroll/options', csrf, {
      'password': password,
    });
    return _json(response)['publicKey'] as Map<String, dynamic>;
  }

  Future<PilotState> enrollPasskey(
    String csrf,
    Map<String, dynamic> credential,
  ) async => PilotState.fromJson(
    _json(await _passkeyPost('enroll/finish', csrf, credential)),
  );

  Future<Map<String, dynamic>> passkeyOptions(
    String csrf,
    bool register,
  ) async {
    final route = register ? 'register' : 'login';
    final response = await _passkeyPost('$route/options', csrf, const {});
    return _json(response)['publicKey'] as Map<String, dynamic>;
  }

  Future<void> finishPasskey(
    String csrf,
    bool register,
    Map<String, dynamic> credential,
  ) async {
    final route = register ? 'register' : 'login';
    final response = await _passkeyPost('$route/finish', csrf, credential);
    if (response.statusCode != 204) {
      throw PilotRequestException(response.statusCode);
    }
  }

  Future<http.Response> _passkeyPost(
    String endpoint,
    String csrf,
    Map<String, dynamic> body,
  ) => client
      .post(
        origin.resolve('$_prefix/passkeys/$endpoint'),
        headers: {
          ..._accept,
          'Content-Type': 'application/json',
          'X-CSRF-Token': csrf,
        },
        body: jsonEncode(body),
      )
      .timeout(const Duration(seconds: 15));

  Map<String, dynamic> _json(http.Response response) {
    if (response.statusCode != 200) {
      throw PilotRequestException(response.statusCode);
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }
}
