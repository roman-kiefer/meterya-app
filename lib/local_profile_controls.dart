import 'package:flutter/material.dart';
import 'api_service.dart';
import 'l10n/app_localizations.dart';
import 'navigation.dart';

String _error(AppLocalizations l, Object e, String fallback) => switch (e) {
  ApiException(code: 'MFA_REQUIRED') => l.pilotRecentLogin,
  ApiException(code: 'EMAIL_LIMIT') => l.localLimited,
  _ => fallback,
};

class LocalEmailControl extends StatefulWidget {
  final ApiService api;
  const LocalEmailControl({super.key, required this.api});
  @override
  State<LocalEmailControl> createState() => _LocalEmailControlState();
}

class _LocalEmailControlState extends State<LocalEmailControl> {
  final address = TextEditingController(), code = TextEditingController();
  bool busy = false, sent = false;
  String? error;
  @override
  void dispose() {
    address.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final l = AppLocalizations.of(context);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.request(
        sent ? '/api/v1/profile/email/confirm' : '/api/v1/profile/email',
        body: {'value': (sent ? code : address).text.trim()},
      );
      if (!mounted) return;
      if (sent) {
        navigate('/pilot');
        return;
      }
      setState(() => sent = true);
    } catch (e) {
      if (mounted) setState(() => error = _error(l, e, l.localEmailError));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.localEmailHint),
        const SizedBox(height: 16),
        TextField(
          controller: address,
          enabled: !busy && !sent,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(labelText: l.localNewEmail),
        ),
        if (sent) ...[
          const SizedBox(height: 12),
          TextField(
            controller: code,
            enabled: !busy,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(labelText: l.localEmailCode),
          ),
        ],
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: busy ? null : submit,
              child: Text(sent ? l.localConfirmEmail : l.localSendCode),
            ),
            if (sent)
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        sent = false;
                        code.clear();
                        error = null;
                      }),
                child: Text(l.cancel),
              ),
          ],
        ),
      ],
    );
  }
}

class LocalAccounts extends StatefulWidget {
  final ApiService api;
  const LocalAccounts({super.key, required this.api});
  @override
  State<LocalAccounts> createState() => _LocalAccountsState();
}

class _LocalAccountsState extends State<LocalAccounts> {
  List<Map<String, dynamic>> rows = [];
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load([Map<String, dynamic>? account]) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final data = await widget.api.request(
        '/api/v1/profile/accounts',
        body: account == null
            ? null
            : {
                'subject': account['subject'],
                'locked': account['locked'] != true,
              },
      );
      if (mounted) {
        setState(() => rows = (data as List).cast<Map<String, dynamic>>());
      }
    } catch (e) {
      if (mounted) {
        final l = AppLocalizations.of(context);
        setState(() => error = _error(l, e, l.genericError));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> change(Map<String, dynamic> account, String label) async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: Text(account['email'] as String),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await load(account);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.localAccounts, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Text(l.localLockHint),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        for (final account in rows)
          Builder(
            builder: (context) {
              final label = account['locked'] == true
                  ? l.localUnlock
                  : l.localLock;
              return Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 16,
                  children: [
                    Text(account['email'] as String),
                    OutlinedButton(
                      onPressed: busy ? null : () => change(account, label),
                      child: Text(label),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
