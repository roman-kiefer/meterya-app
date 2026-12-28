bool get pilotPasskeysSupported => false;

Future<Map<String, dynamic>> requestPilotPasskey(
  Map<String, dynamic> options, {
  required bool register,
}) async => throw UnsupportedError('WebAuthn is unavailable');
