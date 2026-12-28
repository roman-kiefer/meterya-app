import 'dart:js_interop';

import 'package:web/web.dart' as web;

@JS('PublicKeyCredential.parseCreationOptionsFromJSON')
external JSFunction? get _creationParser;

@JS('PublicKeyCredential.parseRequestOptionsFromJSON')
external JSFunction? get _requestParser;

@JS('PublicKeyCredential.prototype.toJSON')
external JSFunction? get _serializeCredential;

@JS('PublicKeyCredential')
external JSObject? get _publicKeyCredential;

bool get pilotPasskeysSupported =>
    web.window.isSecureContext &&
    _publicKeyCredential != null &&
    _creationParser != null &&
    _requestParser != null &&
    _serializeCredential != null;

extension type _CredentialJSON(JSObject _) implements JSObject {
  external JSObject toJSON();
}

Future<Map<String, dynamic>> requestPilotPasskey(
  Map<String, dynamic> options, {
  required bool register,
}) async {
  final raw = options.jsify() as JSObject;
  final browser = web.window.navigator.credentials;
  final credential = register
      ? await browser
            .create(
              web.CredentialCreationOptions(
                publicKey:
                    _creationParser!.callAsFunction(_publicKeyCredential, raw)
                        as web.PublicKeyCredentialCreationOptions,
              ),
            )
            .toDart
      : await browser
            .get(
              web.CredentialRequestOptions(
                publicKey:
                    _requestParser!.callAsFunction(_publicKeyCredential, raw)
                        as web.PublicKeyCredentialRequestOptions,
              ),
            )
            .toDart;
  if (credential == null) throw StateError('No passkey provided');
  final data = _CredentialJSON(credential).toJSON().dartify() as Map;
  return Map<String, dynamic>.from(data);
}
