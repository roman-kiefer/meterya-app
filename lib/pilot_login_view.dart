import 'package:flutter/material.dart';

import 'brand.dart';
import 'l10n/app_localizations.dart';
import 'navigation.dart';
import 'pilot_login_service.dart';
import 'pilot_passkey.dart';

class PilotLoginView extends StatefulWidget {
  final PilotLoginService service;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic>)?
  createPasskey;
  final String? resetToken;
  final String? inviteToken;
  final void Function(String) redirect;

  const PilotLoginView({
    super.key,
    required this.service,
    this.createPasskey,
    this.resetToken,
    this.inviteToken,
    this.redirect = navigate,
  });

  @override
  State<PilotLoginView> createState() => _PilotLoginViewState();
}

class _PilotLoginViewState extends State<PilotLoginView> {
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  final _current = TextEditingController();
  final _code = TextEditingController();
  PilotState? _state;
  String? _error;
  bool _busy = false;
  bool _usingRecovery = false;
  bool _usingTotp = false;
  bool get _canEnrollPasskey =>
      _state?.passkey == true &&
      (widget.createPasskey != null || pilotPasskeysSupported);

  Future<void> _enrollPasskey(String csrf) => _handle(() async {
    final options = await _service.enrollmentOptions(csrf, _password.text);
    final credential =
        await (widget.createPasskey?.call(options) ??
            requestPilotPasskey(options, register: true));
    return _service.enrollPasskey(csrf, credential);
  }, invalidMessage: _l.pilotPasskeyEnrollmentError);

  void _toggleEnrollment() => setState(() {
    _usingTotp = !_usingTotp;
    _code.clear();
    _error = null;
  });

  PilotLoginService get _service => widget.service;
  AppLocalizations get _l => AppLocalizations.of(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_state == null && _error == null && !_busy) {
      if (widget.inviteToken != null) {
        _state = PilotState.fromJson({'stage': 'invitation'});
      } else if (widget.resetToken != null) {
        _state = PilotState.fromJson({'stage': 'resetPassword'});
      } else {
        _load();
      }
    }
  }

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    _current.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _execute(
    Future<void> Function() action, {
    String? invalidMessage,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on PilotRequestException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = switch (error.status) {
          429 => _l.pilotRateLimited,
          400 || 401 || 403 => invalidMessage ?? _l.pilotTryAgain,
          _ => _l.pilotTryAgain,
        };
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = invalidMessage ?? _l.pilotTryAgain);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _apply(PilotState state) {
    if (!mounted) return;
    if (state.stage == PilotStage.redirect) {
      final location = state.location;
      if (location == null) throw StateError('Missing Keycloak redirect');
      widget.redirect(location);
      return;
    }
    if (state.stage == PilotStage.complete) {
      widget.redirect('/');
      return;
    }
    _code.clear();
    _current.clear();
    _password.clear();
    setState(() {
      _state = state;
      _usingTotp = false;
      _usingRecovery = false;
    });
  }

  Future<void> _load() => _execute(() async => _apply(await _service.state()));

  Future<void> _handle(
    Future<PilotState> Function() action, {
    String? invalidMessage,
  }) => _execute(
    () async => _apply(await action()),
    invalidMessage: invalidMessage,
  );

  Future<void> _submitPassword() {
    final identifier = _identifier.text.trim();
    final password = _password.text;
    return _handle(
      () => _service.password(identifier, password),
      invalidMessage: _l.pilotInvalidPassword,
    );
  }

  Future<void> _usePasskey(String csrf, {required bool register}) => _execute(
    () async {
      final options = await _service.passkeyOptions(csrf, register);
      final credential = await requestPilotPasskey(options, register: register);
      await _service.finishPasskey(csrf, register, credential);
      if (!mounted) return;
      if (register) {
        _apply(await _service.state());
      } else if (_state?.reset == true) {
        _apply(PilotState.fromJson({'stage': 'resetDone'}));
      } else {
        widget.redirect('/');
      }
    },
    invalidMessage: _l.pilotPasskeyFailed,
  );

  void _toggleRecovery() {
    _code.clear();
    setState(() {
      _usingRecovery = !_usingRecovery;
      _error = null;
    });
  }

  Widget _passwordField({required bool enroll}) => TextField(
    controller: _password,
    obscureText: true,
    enabled: !_busy,
    autocorrect: false,
    enableSuggestions: false,
    autofillHints: [
      if (enroll) AutofillHints.newPassword else AutofillHints.password,
    ],
    textInputAction: enroll ? TextInputAction.next : TextInputAction.done,
    onSubmitted: enroll ? null : (_) => _submitPassword(),
    decoration: InputDecoration(
      labelText: enroll ? _l.pilotNewPassword : _l.pilotPassword,
    ),
  );

  Widget _codeField(String label, {bool recovery = false}) => Semantics(
    container: true,
    child: TextField(
      controller: _code,
      enabled: !_busy,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: recovery ? TextInputType.text : TextInputType.number,
      autofillHints: recovery ? null : const [AutofillHints.oneTimeCode],
      decoration: InputDecoration(labelText: label),
    ),
  );

  Widget _button(String label, VoidCallback action, {bool secondary = false}) =>
      secondary
      ? OutlinedButton(onPressed: _busy ? null : action, child: Text(label))
      : FilledButton(onPressed: _busy ? null : action, child: Text(label));

  String _stamp(String raw) {
    final time = DateTime.parse(raw).toLocal();
    final l = MaterialLocalizations.of(context);
    return '${l.formatShortDate(time)} ${l.formatTimeOfDay(TimeOfDay.fromDateTime(time))}';
  }

  Future<void> _device(
    String csrf,
    String action,
    String id,
    String name,
  ) async {
    final rename = action == 'rename';
    final title = switch (action) {
      'rename' => _l.pilotRename,
      'remove' => _l.pilotRemove,
      _ => _l.pilotRevoke,
    };
    var label = name;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: rename
            ? TextFormField(
                initialValue: name,
                maxLength: 64,
                onChanged: (value) => label = value,
                decoration: InputDecoration(labelText: _l.pilotLabel),
              )
            : Text(name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(rename ? _l.save : title),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await _handle(
        () => _service.manage(csrf, action, {
          'id': id,
          if (rename) 'label': label.trim(),
        }),
      );
    }
  }

  Widget _keyRow(PilotState state, Map<String, dynamic> key) {
    final id = key['id'] as String;
    final name = key['label'] == ''
        ? 'Passkey · ${id.substring(0, 8)}'
        : key['label'] as String;
    return Row(
      children: [
        Expanded(child: Text(name)),
        if (state.manageRecovery) ...[
          for (final action in [
            'rename',
            if (!state.passkeyOnly || state.passkeyCount > 1) 'remove',
          ])
            IconButton(
              tooltip: action == 'rename' ? _l.pilotRename : _l.pilotRemove,
              onPressed: _busy
                  ? null
                  : () => _device(state.csrf!, action, id, name),
              icon: Icon(
                action == 'rename' ? Icons.edit_outlined : Icons.delete_outline,
              ),
            ),
        ],
      ],
    );
  }

  Widget _sessionRow(PilotState state, Map<String, dynamic> session) {
    final current = session['current'] == true;
    final name =
        '${_l.pilotStarted} ${_stamp(session['started'])} · ${(session['id'] as String).substring(0, 6)}';
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (current)
                Text(
                  _l.pilotCurrentSession,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              Text(name),
              Text(
                '${_l.pilotSeen} ${_stamp(session['seen'])}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        if (!current && state.manageRecovery)
          IconButton(
            tooltip: _l.pilotRevoke,
            onPressed: _busy
                ? null
                : () => _device(state.csrf!, 'revoke', session['id'], name),
            icon: const Icon(Icons.logout),
          ),
      ],
    );
  }

  List<Widget> _content(PilotState state) {
    final csrf = state.csrf ?? '';
    return switch (state.stage) {
      PilotStage.invitation => [
        Text(_l.pilotInvitationHint),
        _button(
          _l.pilotAcceptInvitation,
          () => _handle(
            () => _service.invitation(widget.inviteToken!),
            invalidMessage: _l.pilotInviteInvalid,
          ),
        ),
      ],
      PilotStage.inviteLogin => [
        Text(_l.pilotInviteLogin),
        _button(_l.login, () => widget.redirect('/pilot')),
      ],
      PilotStage.resetRequest => [
        TextField(
          controller: _identifier,
          enabled: !_busy,
          decoration: InputDecoration(labelText: _l.pilotIdentifier),
        ),
        _button(
          _l.pilotSendReset,
          () => _handle(() => _service.requestReset(_identifier.text.trim())),
        ),
        _button(_l.login, _load, secondary: true),
      ],
      PilotStage.resetSent || PilotStage.resetDone => [
        Text(
          state.stage == PilotStage.resetSent
              ? _l.pilotResetSent
              : _l.pilotResetDone,
        ),
        _button(_l.login, () => widget.redirect('/pilot')),
      ],
      PilotStage.resetPassword => [
        Text(_l.pilotResetHint),
        _passwordField(enroll: true),
        _button(
          _l.pilotReset,
          () => _handle(
            () => _service.startReset(widget.resetToken!, _password.text),
            invalidMessage: _l.pilotResetInvalid,
          ),
        ),
        _button(_l.login, () => widget.redirect('/pilot'), secondary: true),
      ],
      PilotStage.login => [
        if (state.enrolled) Text(_l.pilotEnrollmentComplete),
        AutofillGroup(
          child: Column(
            children: [
              TextField(
                controller: _identifier,
                enabled: !_busy,
                autocorrect: false,
                autofillHints: const [AutofillHints.username],
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(labelText: _l.pilotIdentifier),
              ),
              const SizedBox(height: 12),
              _passwordField(enroll: false),
            ],
          ),
        ),
        _button(_l.login, _submitPassword),
        if (state.resetEnabled)
          _button(
            _l.pilotForgot,
            () => _apply(PilotState.fromJson({'stage': 'resetRequest'})),
            secondary: true,
          ),
        if (!state.localOnly)
          _button(
            _l.pilotKeycloakLogin,
            () => widget.redirect('/auth/login?return_to=%2Fpilot'),
            secondary: true,
          ),
      ],
      PilotStage.start => [
        Text(_l.pilotMigrationHint),
        _button(
          _l.pilotVerifyKeycloak,
          () => _handle(() => _service.start(csrf)),
        ),
      ],
      PilotStage.enroll when state.passkeyOnly && !_canEnrollPasskey => [
        Text(_l.pilotUnsupportedPasskey),
      ],
      PilotStage.enroll
          when _canEnrollPasskey && (!_usingTotp || state.passkeyOnly) =>
        [
          Text(_l.pilotPasskeySetup),
          _passwordField(enroll: true),
          _button(_l.pilotCreatePasskey, () => _enrollPasskey(csrf)),
          if (!state.passkeyOnly)
            _button(_l.pilotChooseTotp, _toggleEnrollment, secondary: true),
        ],
      PilotStage.enroll => [
        Text(_l.pilotAuthenticatorSetup),
        SelectableText(state.seed ?? ''),
        _passwordField(enroll: true),
        _codeField(_l.pilotTotpCode),
        _button(
          _l.pilotActivate,
          () => _handle(
            () => _service.enroll(csrf, _password.text, _code.text.trim()),
            invalidMessage: _l.pilotInvalidEnrollment,
          ),
        ),
        if (_canEnrollPasskey)
          _button(_l.pilotUsePasskey, _toggleEnrollment, secondary: true),
      ],
      PilotStage.factor when _usingRecovery => [
        if (state.reset) Text(_l.pilotConfirmReset),
        _codeField(_l.pilotRecoveryCode, recovery: true),
        _button(
          _l.pilotBeginRecovery,
          () => _handle(
            () => _service.startRecovery(csrf, _code.text.trim()),
            invalidMessage: _l.pilotInvalidRecoveryCode,
          ),
        ),
        _button(_l.pilotOtherFactors, _toggleRecovery, secondary: true),
      ],
      PilotStage.factor => [
        if (state.reset) Text(_l.pilotConfirmReset),
        if (state.passkey && pilotPasskeysSupported)
          _button(_l.pilotUsePasskey, () => _usePasskey(csrf, register: false)),
        if (state.passkeyOnly && !pilotPasskeysSupported)
          Text(_l.pilotUnsupportedPasskey),
        if (!state.passkeyOnly) ...[
          _codeField(_l.pilotTotpCode),
          _button(
            _l.pilotVerifyTotp,
            () => _handle(
              () => _service.totp(csrf, _code.text.trim()),
              invalidMessage: _l.pilotInvalidTotp,
            ),
            secondary: state.passkey && pilotPasskeysSupported,
          ),
        ],
        if (state.recoveryCount > 0)
          TextButton(
            onPressed: _busy ? null : _toggleRecovery,
            child: Text(_l.pilotUseRecoveryCode),
          ),
      ],
      PilotStage.recover => [
        Text(_l.pilotRecoverySetup),
        SelectableText(state.seed ?? ''),
        _codeField(_l.pilotNewTotpCode),
        _button(
          _l.pilotConfirmFactor,
          () => _handle(
            () => _service.confirmRecovery(csrf, _code.text.trim()),
            invalidMessage: _l.pilotInvalidReplacement,
          ),
        ),
      ],
      PilotStage.changePassword => [
        Text(_l.pilotPasswordHint),
        TextField(
          controller: _current,
          enabled: !_busy,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          autofillHints: const [AutofillHints.password],
          decoration: InputDecoration(labelText: _l.pilotCurrentPassword),
        ),
        _passwordField(enroll: true),
        _button(
          _l.save,
          () => _handle(
            () => _service.manage(csrf, 'password', {
              'current': _current.text,
              'password': _password.text,
            }),
            invalidMessage: _l.pilotChangeFailed,
          ),
        ),
        _button(_l.cancel, _load, secondary: true),
      ],
      PilotStage.changeTotp => [
        Text(_l.pilotTotpHint),
        SelectableText(state.seed ?? ''),
        _codeField(_l.pilotNewTotpCode),
        _button(
          _l.pilotConfirmFactor,
          () => _handle(
            () => _service.manage(csrf, 'totp-confirm', {
              'code': _code.text.trim(),
            }),
            invalidMessage: _l.pilotInvalidReplacement,
          ),
        ),
        _button(
          _l.cancel,
          () => _handle(() => _service.manage(csrf, 'totp-cancel')),
          secondary: true,
        ),
      ],
      PilotStage.totpDone => [
        Text(_l.pilotTotpDone),
        _button(_l.login, () => widget.redirect('/pilot')),
      ],
      PilotStage.security => [
        Text(_l.pilotSecurityCounts(state.passkeyCount, state.recoveryCount)),
        if (!state.manageRecovery) Text(_l.pilotRecentLogin),
        if (state.manageRecovery) ...[
          _button(
            _l.changePassword,
            () => _apply(
              PilotState.fromJson({'stage': 'changePassword', 'csrf': csrf}),
            ),
            secondary: true,
          ),
          _button(
            _l.pilotChangeTotp,
            () => _handle(() => _service.manage(csrf, 'totp-start')),
            secondary: true,
          ),
        ],
        const Divider(),
        for (final key in state.keys) _keyRow(state, key),
        if (state.passkey && pilotPasskeysSupported)
          _button(_l.pilotAddPasskey, () => _usePasskey(csrf, register: true)),
        if (state.manageRecovery) ...[
          if (state.recoveryCount > 0) Text(_l.pilotCodesReplace),
          _button(
            _l.pilotGenerateCodes,
            () => _handle(() => _service.generateRecoveryCodes(csrf)),
            secondary: true,
          ),
        ],
        const Divider(),
        Text(_l.pilotSessions, style: Theme.of(context).textTheme.titleMedium),
        for (final session in state.sessions) _sessionRow(state, session),
        _button(_l.pilotContinue, () => widget.redirect('/'), secondary: true),
      ],
      PilotStage.recoveryCodes => [
        Text(_l.pilotSaveCodes),
        SelectableText(state.recoveryCodes.join('\n')),
        _button(_l.pilotBackToSecurity, _load, secondary: true),
      ],
      PilotStage.redirect || PilotStage.refresh || PilotStage.complete => [],
    };
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [
                    const MeteryaBrand(),
                    Text(
                      _l.pilotSecurity,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (_error case final error?)
                      Text(
                        error,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    if (_state case final state?) ..._content(state),
                    if (_state == null && !_busy)
                      _button(_l.pilotRetry, _load, secondary: true),
                    if (_busy) const LinearProgressIndicator(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
