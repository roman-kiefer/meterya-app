import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'app_theme.dart';
import 'l10n/app_localizations.dart';
import 'main.dart' show registerName, errorText;
import 'models.dart';
import 'register_tabs.dart';

class VirtualReadingsView extends StatefulWidget {
  final Point point;
  final int? year;
  const VirtualReadingsView({super.key, required this.point, this.year});
  @override
  State<VirtualReadingsView> createState() => _VirtualReadingsViewState();
}

class _VirtualReadingsViewState extends State<VirtualReadingsView> {
  String? selectedRegister;
  @override
  void didUpdateWidget(covariant VirtualReadingsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.point.id != widget.point.id) selectedRegister = null;
  }

  @override
  Widget build(BuildContext context) {
    final point = widget.point;
    final year = widget.year;
    final l = AppLocalizations.of(context);
    final register =
        point.registers.where((r) => r.id == selectedRegister).firstOrNull ??
        point.registers.firstOrNull;
    final periods = point.virtualPeriods
        .where(
          (p) =>
              p['register_id'] == register?.id &&
              (year == null ||
                  (p['start_date'] as String).compareTo('${year + 1}-01-01') <
                          0 &&
                      (p['end_date'] as String).compareTo('$year-01-01') > 0),
        )
        .toList();
    String date(String value) =>
        DateFormat.yMd(l.localeName).format(DateTime.parse(value));
    String name(String id) =>
        point.virtualSources
                .where((p) => p['point_id'] == id)
                .firstOrNull?['name']
            as String? ??
        id;
    String kwh(Object? value) => value == null
        ? '—'
        : '${displayQuantity(value as String, locale: l.localeName)} kWh';
    final total = point.annual
        ?.where((s) => s.year == year)
        .firstOrNull
        ?.positions
        .where((p) => p.registerId == register?.id)
        .firstOrNull;
    final totalText = total == null || total.from.isEmpty
        ? '—'
        : '${displayQuantity(total.quantity, locale: l.localeName)} ${total.unit}';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(l.virtualPeriods, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(l.virtualHelp),
        if (register != null)
          RegisterTabs(
            registers: point.registers,
            selectedId: register.id,
            onChanged: (id) => setState(() => selectedRegister = id),
          ),
        for (final flag in point.virtualFlags) Text(errorText(l, flag)),
        if (periods.isEmpty) ...[
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(l.overviewNoConsumption),
          ),
          if (total != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.readingYearTotal,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text('${registerName(l, register!)}: $totalText'),
                  ],
                ),
              ),
            ),
        ] else ...[
          const SizedBox(height: 20),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: LayoutBuilder(
              builder: (context, constraints) => _table(
                context,
                register: register!,
                periods: periods,
                narrow: constraints.maxWidth < 600,
                date: date,
                name: name,
                kwh: kwh,
                totalText: total == null ? null : totalText,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _table(
    BuildContext context, {
    required Register register,
    required List<Map<String, dynamic>> periods,
    required bool narrow,
    required String Function(String) date,
    required String Function(String) name,
    required String Function(Object?) kwh,
    required String? totalText,
  }) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    // Only grid-split heat totals carry these values; other virtual meters
    // must not show empty columns.
    final hasSplit = periods.any((p) => p['grid_quantity'] != null);
    final splitColumns = hasSplit && !narrow;
    Widget cell(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
      child: child,
    );
    Widget header(String text, {bool right = false}) => cell(
      Text(
        text,
        textAlign: right ? TextAlign.right : TextAlign.left,
        style: theme.textTheme.labelMedium,
      ),
    );
    Widget right(String text, {TextStyle? style}) =>
        cell(Text(text, textAlign: TextAlign.right, style: style));
    final columnCount = splitColumns ? 5 : 3;
    List<Widget> padded(List<Widget> cells) => [
      ...cells,
      for (var i = cells.length; i < columnCount; i++) const SizedBox.shrink(),
    ];
    return Table(
      columnWidths: {
        0: FlexColumnWidth(narrow ? 1.2 : 1.4),
        1: const FlexColumnWidth(1),
        if (splitColumns) ...{
          2: const FlexColumnWidth(1),
          3: const FlexColumnWidth(1),
          4: const FlexColumnWidth(1.3),
        } else
          2: FlexColumnWidth(narrow ? 1 : 1.3),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: TableBorder(horizontalInside: BorderSide(color: colors.table)),
      children: [
        TableRow(
          decoration: BoxDecoration(color: colors.table),
          children: [
            header(l.reportCoverage),
            header(l.reportQuantity, right: true),
            if (splitColumns) ...[
              header(l.importRegister, right: true),
              header(l.virtualPV, right: true),
            ],
            header(l.virtualSourceColumn),
          ],
        ),
        for (final p in periods)
          TableRow(
            key: ValueKey('virtual-period-${register.id}-${p['start_date']}'),
            children: [
              cell(
                Text(
                  '${date(p['start_date'] as String)} – ${date(p['end_date'] as String)}',
                ),
              ),
              cell(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${displayQuantity(p['quantity'] as String, locale: l.localeName)} ${p['unit']}',
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (hasSplit && !splitColumns && p['grid_quantity'] != null)
                      Text(
                        '${l.importRegister}: ${kwh(p['grid_quantity'])}\n'
                        '${l.virtualPV}: ${kwh(p['house_pv_quantity'])}',
                        textAlign: TextAlign.right,
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              if (splitColumns) ...[
                right(kwh(p['grid_quantity'])),
                right(kwh(p['house_pv_quantity'])),
              ],
              cell(
                Text(
                  (p['source_ids'] as List).cast<String>().map(name).join(', '),
                ),
              ),
            ],
          ),
        if (totalText != null)
          TableRow(
            key: const ValueKey('virtual-period-year-total'),
            decoration: BoxDecoration(color: colors.table),
            children: padded([
              cell(
                Text(
                  l.readingYearTotal,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              right(
                totalText,
                style: TextStyle(
                  color: registerAccent(register.direction, context),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ]),
          ),
      ],
    );
  }
}
