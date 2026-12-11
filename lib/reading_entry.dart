import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'adaptive_form_dialog.dart';
import 'l10n/app_localizations.dart';
import 'main.dart';
import 'models.dart';
import 'view_model.dart';
import 'photo_entry_view.dart';
import 'overview_frame.dart';

Future<void> showReadingEntry(BuildContext context, ViewModel model) async {
  if (!model.signedIn || model.workspace?.canRecord != true) return;
  final workspaceId = model.workspace?.id;
  if (model.activePhysicalPoints.isEmpty) return;
  final l = AppLocalizations.of(context);
  final method = await Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (context) => WorkspaceScaffold(
        appBar: WorkspaceAppBar(
          model: model,
          title: const SizedBox.shrink(),
          automaticallyImplyLeading: false,
          showBillingYear: false,
        ),
        body: AppNavigationFrame(
          model: model,
          selectedIndex: -1,
          sectionRoot: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Text(
                    l.recordReading,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(l.readingEntryHelp),
                  const SizedBox(height: 24),
                  Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(24),
                      leading: const Icon(Icons.camera_alt_outlined),
                      title: Text(l.photoEntryTitle),
                      subtitle: Text(l.readingPhotoHelp),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.pop(context, 'photo'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(24),
                      leading: const Icon(Icons.edit_outlined),
                      title: Text(l.photoManual),
                      subtitle: Text(l.readingManualHelp),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.pop(context, 'manual'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  if (!context.mounted ||
      method == null ||
      model.workspace?.id != workspaceId) {
    return;
  }
  if (model.busy || !model.signedIn || model.workspace?.canRecord != true) {
    return;
  }
  final currentPoints = model.activePhysicalPoints.toList();
  if (currentPoints.isEmpty) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => method == 'photo'
        ? PhotoEntryView(model: model)
        : ReadingDialog(model: model, points: currentPoints),
  );
}

class ReadingDialog extends StatefulWidget {
  final ViewModel model;
  final List<Point> points;
  const ReadingDialog({super.key, required this.model, required this.points});
  @override
  State<ReadingDialog> createState() => _ReadingDialogState();
}

class _ReadingDialogState extends State<ReadingDialog> {
  final form = GlobalKey<FormState>();
  final date = TextEditingController(
    text: DateTime.now().toIso8601String().substring(0, 10),
  );
  final value = TextEditingController();
  late Point? selectedPoint = widget.points.length == 1
      ? widget.points.single
      : null;
  late Register register = selectedPoint!.registers.first;
  String? error;
  String key = const Uuid().v4();
  bool saving = false;
  @override
  void dispose() {
    date.dispose();
    value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final point = selectedPoint;
    void cancel() => Navigator.of(context).pop();
    final actions = [
      TextButton(onPressed: saving ? null : cancel, child: Text(l.cancel)),
      if (point != null)
        FilledButton(
          onPressed: saving ? null : () => save(point),
          child: Text(l.save),
        ),
    ];
    return PopScope(
      canPop: !saving,
      child: AdaptiveFormDialog(
        title: l.recordReading,
        closeLabel: l.cancel,
        onClose: saving ? null : cancel,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                key: ValueKey(point?.id),
                padding: const EdgeInsets.all(24),
                children: [
                  if (point == null) ...[
                    Text(
                      l.chooseReadingMeter,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final meter in widget.points)
                      ListTile(
                        autofocus: meter == widget.points.first,
                        title: Text('${meter.name} · ${meter.serial}'),
                        onTap: () => setState(() => selectedPoint = meter),
                      ),
                  ] else
                    Form(
                      key: form,
                      onChanged: () {
                        if (!saving) key = const Uuid().v4();
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (widget.points.length > 1) Text(point.name),
                          DropdownButtonFormField<String>(
                            isExpanded: true,
                            autofocus: true,
                            initialValue: register.id,
                            decoration: InputDecoration(labelText: l.register),
                            items: point.registers
                                .map(
                                  (r) => DropdownMenuItem(
                                    value: r.id,
                                    child: Text(
                                      '${registerName(l, r)} (${r.unit})',
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: saving
                                ? null
                                : (id) {
                                    register = point.registers.firstWhere(
                                      (r) => r.id == id,
                                    );
                                    key = const Uuid().v4();
                                  },
                          ),
                          TextFormField(
                            controller: date,
                            enabled: !saving,
                            decoration: InputDecoration(labelText: l.date),
                            validator: (v) => v != null && validDate(v)
                                ? null
                                : l.invalidDate,
                          ),
                          TextFormField(
                            controller: value,
                            enabled: !saving,
                            decoration: InputDecoration(labelText: l.value),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            validator: (v) => normalizeReading(v ?? '') == null
                                ? l.invalidValue
                                : null,
                          ),
                          if (error != null)
                            Semantics(
                              liveRegion: true,
                              child: Text(errorText(l, error!)),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 8,
                children: actions,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> save(Point point) async {
    if (!form.currentState!.validate()) return;
    setState(() => saving = true);
    final success = await widget.model.record(
      point,
      register,
      date.text,
      normalizeReading(value.text)!,
      key,
    );
    if (!mounted) return;
    if (success) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        saving = false;
        error = widget.model.error;
      });
    }
  }
}
