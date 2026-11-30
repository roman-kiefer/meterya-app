import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'adaptive_form_dialog.dart';
import 'l10n/app_localizations.dart';
import 'main.dart';
import 'models.dart';
import 'navigation.dart';
import 'transition_view_model.dart';
import 'view_model.dart';
import 'virtual_point_dialog.dart';

class TransitionView extends StatefulWidget {
  final ViewModel model;
  const TransitionView({super.key, required this.model});
  @override
  State<TransitionView> createState() => _TransitionViewState();
}

class _TransitionViewState extends State<TransitionView> {
  late final initialWorkspace = widget.model.workspace!;
  late final vm = TransitionViewModel(
    widget.model.repository,
    widget.model.workspace!.id,
  );
  late final date = TextEditingController(
    text: DateTime.now().toIso8601String().substring(0, 10),
  );
  String? oldID, continuation;
  bool createVirtual = false;
  bool saving = false;
  final selected = <String>{};
  String key = const Uuid().v4();
  @override
  void initState() {
    super.initState();
    vm.load();
  }

  @override
  void dispose() {
    vm.dispose();
    date.dispose();
    super.dispose();
  }

  String name(String id, AppLocalizations l) =>
      widget.model.points.where((p) => p.id == id).firstOrNull?.name ??
      l.transitionDeleted;

  Future<void> _confirmReplacement(
    AppLocalizations l,
    Workspace workspace,
    Point old,
    List<Point> replacements,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.transitionConfirm),
        content: Text(
          '${date.text}\n${l.transitionLink(old.name, replacements.map((p) => p.name).join(', '))}\n\n${l.transitionWarning}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.save),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => saving = true);
    final saved = await vm.save(
      workspace,
      old,
      replacements,
      date.text,
      key,
      continuation: continuation,
    );
    if (!mounted) return;
    if (!saved) {
      setState(() => saving = false);
      return;
    }

    final model = widget.model;
    await model.refresh();
    if (!mounted) return;
    if (createVirtual &&
        model.signedIn &&
        model.workspace?.id == workspace.id &&
        model.workspace?.isAdmin == true) {
      await showVirtualPointDialog(context, model, root: old.id);
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: vm,
    builder: (context, _) {
      final l = AppLocalizations.of(context);
      final points = widget.model.physicalPoints;
      final ws = widget.model.workspace ?? initialWorkspace;
      final old = points.where((p) => p.id == oldID).firstOrNull;
      final replacements = points
          .where((p) => selected.contains(p.id))
          .toList();
      final busy = vm.busy || saving;
      return PopScope(
        canPop: !busy,
        child: AdaptiveFormDialog(
          title: l.transitionTitle,
          closeLabel: l.close,
          onClose: busy ? null : () => Navigator.maybePop(context),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(l.transitionHelp),
              if (busy) const LinearProgressIndicator(),
              if (vm.error != null)
                Text(
                  errorText(l, vm.error!),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (vm.error == 'AUTHENTICATION_REQUIRED' ||
                  vm.error == 'MFA_REQUIRED')
                FilledButton(
                  onPressed: () => navigate('/auth/login?mfa=1'),
                  child: Text(l.login),
                ),
              for (final v in vm.records)
                Card(
                  child: ListTile(
                    title: Text(
                      DateFormat.yMd(
                        l.localeName,
                      ).format(DateTime.parse(v.date)),
                    ),
                    trailing: ws.isAdmin
                        ? IconButton(
                            tooltip: l.virtualCreate,
                            icon: const Icon(Icons.calculate_outlined),
                            onPressed: busy || widget.model.busy
                                ? null
                                : () => showVirtualPointDialog(
                                    context,
                                    widget.model,
                                    root: v.oldPoint,
                                  ),
                          )
                        : null,
                    subtitle: Text(
                      l.transitionLink(
                        name(v.oldPoint, l),
                        v.newPoints.map((id) => name(id, l)).join(', '),
                      ),
                    ),
                  ),
                ),
              if (widget.model.signedIn &&
                  ws.id == vm.workspace &&
                  ws.isAdmin) ...[
                const SizedBox(height: 24),
                TextField(
                  controller: date,
                  decoration: InputDecoration(labelText: l.transitionDate),
                  onChanged: (_) => setState(() {
                    key = const Uuid().v4();
                  }),
                  enabled: !busy,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey(oldID),
                  initialValue: oldID,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l.transitionOld),
                  items: points
                      .map(
                        (p) => DropdownMenuItem(
                          value: p.id,
                          child: Text(
                            '${p.name} · ${p.serial}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: busy
                      ? null
                      : (id) => setState(() {
                          oldID = id;
                          selected.remove(id);
                          key = const Uuid().v4();
                        }),
                ),
                const SizedBox(height: 16),
                Text(l.transitionNew),
                for (final p in points.where(
                  (p) => !p.archived && p.id != oldID,
                ))
                  CheckboxListTile(
                    title: Text(p.name),
                    subtitle: Text(p.serial),
                    value: selected.contains(p.id),
                    onChanged:
                        busy ||
                            (!selected.contains(p.id) && selected.length >= 2)
                        ? null
                        : (value) => setState(() {
                            if (value == true) {
                              selected.add(p.id);
                            } else {
                              selected.remove(p.id);
                            }
                            key = const Uuid().v4();
                          }),
                  ),
                if (selected.length > 1)
                  DropdownButtonFormField<String>(
                    key: ValueKey(selected.join(',')),
                    isExpanded: true,
                    initialValue: selected.contains(continuation)
                        ? continuation
                        : null,
                    decoration: InputDecoration(
                      labelText: l.virtualContinuation,
                    ),
                    items: [
                      for (final id in selected)
                        DropdownMenuItem(
                          value: id,
                          child: Text(
                            name(id, l),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: busy
                        ? null
                        : (id) => setState(() => continuation = id),
                  ),
                CheckboxListTile(
                  value: createVirtual,
                  onChanged: busy
                      ? null
                      : (value) =>
                            setState(() => createVirtual = value == true),
                  title: Text(l.virtualCreate),
                ),
                if (old != null && replacements.isNotEmpty) ...[
                  Text(l.transitionReadings),
                  for (final p in [old, ...replacements])
                    ListTile(
                      title: Text(p.name),
                      subtitle: Text(
                        p.registers
                            .map((reg) {
                              final r = p.readings
                                  .where(
                                    (r) =>
                                        r.registerId == reg.id &&
                                        r.date == date.text,
                                  )
                                  .firstOrNull;
                              return '${registerName(l, reg)}: ${r == null ? l.transitionMissing : displayQuantity(r.value, locale: l.localeName)} ${reg.unit}';
                            })
                            .join('\n'),
                      ),
                    ),
                ],
                FilledButton(
                  onPressed:
                      busy ||
                          old == null ||
                          replacements.isEmpty ||
                          (selected.length > 1 &&
                              (continuation == null ||
                                  !selected.contains(continuation)))
                      ? null
                      : () => _confirmReplacement(l, ws, old, replacements),
                  child: Text(l.transitionSave),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
