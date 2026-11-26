import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../domain/ledger.dart';
import '../../domain/models.dart';
import '../../ui/common.dart';
import '../transactions/txn_presenter.dart';
import 'drilldown_screen.dart';

class ReportFilter {
  const ReportFilter({required this.month, this.activityId, this.accountId});

  final Month month;
  final int? activityId;
  final int? accountId;

  MonthSummary apply(Ledger l, [Month? m]) =>
      l.summarize(m ?? month, activityId: activityId, accountId: accountId);
}

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  Month _month = Month.of(DateTime.now());
  int? _activityId;
  int? _accountId;

  ReportFilter get _filter => ReportFilter(
    month: _month,
    activityId: _activityId,
    accountId: _accountId,
  );

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(ledgerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: '$e'),
        data: (l) => _body(l),
      ),
    );
  }

  void _drill(String title, bool Function(FlowItem) test) {
    final filter = _filter;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DrilldownScreen(
          title: title,
          subtitle: monthLabel(filter.month),
          items: (l) => filter.apply(l).itemsWhere(test),
        ),
      ),
    );
  }

  Widget _body(Ledger l) {
    final s = _filter.apply(l);
    final t = Theme.of(context).textTheme;
    final p = TxnPresenter(l);
    final filtered = _activityId != null || _accountId != null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Previous month',
              onPressed: () => setState(() => _month = _month.previous),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                monthLabel(_month),
                style: t.titleLarge,
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              tooltip: 'Next month',
              onPressed: () => setState(() => _month = _month.next),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _FilterDropdown(
                label: 'Activity',
                value: _activityId,
                options: [for (final a in l.activities) (a.id, a.name)],
                onChanged: (v) => setState(() => _activityId = v),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _FilterDropdown(
                label: 'Account',
                value: _accountId,
                options: [for (final a in l.accounts) (a.id, a.name)],
                onChanged: (v) => setState(() => _accountId = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Column(
            children: [
              _TotalRow(
                label: 'Money in',
                minor: s.moneyInMinor,
                tone: AmountTone.moneyIn,
                onTap: () => _drill(
                  'Money in',
                  (i) => i.direction == FlowDirection.moneyIn,
                ),
              ),
              _TotalRow(
                label: 'Money out',
                minor: s.moneyOutMinor,
                tone: AmountTone.moneyOut,
                onTap: () => _drill(
                  'Money out',
                  (i) => i.direction == FlowDirection.moneyOut,
                ),
              ),
              const Divider(height: 1),
              _TotalRow(
                label: 'Net cash flow',
                minor: s.netCashFlowMinor,
                tone: AmountTone.neutral,
                bold: true,
                onTap: () => _drill('All money in and out', (_) => true),
              ),
            ],
          ),
        ),
        if (filtered)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              'Filtered. Transfers between accounts are never counted.',
              style: t.bodySmall,
            ),
          ),

        SectionHeader(
          'Money received by source',
          subtitle: 'Grouped by activity',
        ),
        _BreakdownCard(
          empty: 'No money received this month',
          tone: AmountTone.moneyIn,
          rows: [
            for (final e in s.moneyInByActivity.entries)
              _Row(
                p.activityName(e.key) ?? 'No activity',
                e.value,
                () => _drill(
                  'Received: ${p.activityName(e.key) ?? 'No activity'}',
                  (i) =>
                      i.direction == FlowDirection.moneyIn &&
                      i.txn.activityId == e.key,
                ),
              ),
          ],
        ),
        if (s.moneyInByCategory.length > 1) ...[
          const SizedBox(height: 8),
          _BreakdownCard(
            empty: '',
            tone: AmountTone.moneyIn,
            title: 'By category',
            rows: [
              for (final e in s.moneyInByCategory.entries)
                _Row(
                  p.categoryName(e.key) ?? 'Uncategorised',
                  e.value,
                  () => _drill(
                    'Received: ${p.categoryName(e.key) ?? 'Uncategorised'}',
                    (i) =>
                        i.direction == FlowDirection.moneyIn &&
                        i.categoryId == e.key,
                  ),
                ),
            ],
          ),
        ],

        const SectionHeader('Spending by category'),
        _BreakdownCard(
          empty: 'No spending this month',
          tone: AmountTone.moneyOut,
          rows: [
            for (final e in s.moneyOutByCategory.entries)
              _Row(
                p.categoryName(e.key) ?? 'Uncategorised',
                e.value,
                () => _drill(
                  'Spent: ${p.categoryName(e.key) ?? 'Uncategorised'}',
                  (i) =>
                      i.direction == FlowDirection.moneyOut &&
                      i.categoryId == e.key,
                ),
              ),
          ],
        ),

        const SectionHeader('Personal vs business spending'),
        _SplitCard(
          personal: s.personalSpendingMinor,
          business: s.businessSpendingMinor,
          onPersonal: () => _drill(
            'Personal spending',
            (i) =>
                i.direction == FlowDirection.moneyOut &&
                !(l.activityById[i.txn.activityId]?.isBusiness ?? false),
          ),
          onBusiness: () => _drill(
            'Business spending',
            (i) =>
                i.direction == FlowDirection.moneyOut &&
                (l.activityById[i.txn.activityId]?.isBusiness ?? false),
          ),
        ),

        const SectionHeader(
          'Product sales',
          subtitle: 'Profit uses the cost of the units actually sold',
        ),
        Card(
          child: Column(
            children: [
              _TotalRow(
                label: 'Sales revenue',
                minor: s.salesRevenueMinor,
                tone: AmountTone.neutral,
                onTap: () =>
                    _drill('Product sales', (i) => i.txn.type == TxnType.sale),
              ),
              _TotalRow(
                label: 'Cost of units sold',
                minor: s.costOfUnitsSoldMinor,
                tone: AmountTone.neutral,
                onTap: () =>
                    _drill('Product sales', (i) => i.txn.type == TxnType.sale),
              ),
              const Divider(height: 1),
              _TotalRow(
                label: 'Gross profit',
                minor: s.grossProfitMinor,
                tone: AmountTone.neutral,
                bold: true,
                onTap: () =>
                    _drill('Product sales', (i) => i.txn.type == TxnType.sale),
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.inventory_2_outlined),
                title: const Text('Unsold stock now (at cost)'),
                trailing: Text(
                  formatKsh(l.stockOnHandAtCostMinor),
                  style: t.bodyLarge,
                ),
              ),
            ],
          ),
        ),

        const SectionHeader(
          'Last 6 months',
          subtitle: 'Money in and out, same filters',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
            child: _TrendChart(ledger: l, filter: _filter),
          ),
        ),
      ],
    );
  }
}

class _Row {
  const _Row(this.label, this.minor, this.onTap);

  final String label;
  final int minor;
  final VoidCallback onTap;
}

class _FilterDropdown extends StatelessWidget {
  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final int? value;
  final List<(int, String)> options;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<int?>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        const DropdownMenuItem<int?>(value: null, child: Text('All')),
        for (final (id, name) in options)
          DropdownMenuItem<int?>(
            value: id,
            child: Text(name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({
    required this.label,
    required this.minor,
    required this.tone,
    required this.onTap,
    this.bold = false,
  });

  final String label;
  final int minor;
  final AmountTone tone;
  final VoidCallback onTap;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListTile(
      title: Text(label, style: bold ? t.titleMedium : t.bodyLarge),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AmountText(
            minor,
            tone: tone,
            style: bold
                ? t.titleMedium?.copyWith(fontWeight: FontWeight.w600)
                : t.titleMedium,
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right, size: 20),
        ],
      ),
      onTap: onTap,
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({
    required this.rows,
    required this.empty,
    required this.tone,
    this.title,
  });

  final List<_Row> rows;
  final String empty;
  final AmountTone tone;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (rows.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(empty, style: TextStyle(color: scheme.onSurfaceVariant)),
        ),
      );
    }
    final max = rows.map((r) => r.minor).fold(0, (a, b) => a > b ? a : b);
    final colors = MoneyColors.of(context);
    final barColor = tone == AmountTone.moneyIn
        ? colors.moneyIn
        : colors.moneyOut;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                title!,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          for (final r in rows)
            InkWell(
              onTap: r.onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(r.label)),
                        Text(
                          formatKsh(r.minor),
                          style: const TextStyle(
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const Icon(Icons.chevron_right, size: 20),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: max == 0 ? 0 : r.minor / max,
                        minHeight: 6,
                        color: barColor,
                        backgroundColor: scheme.surfaceContainerHighest,
                        semanticsLabel: '${r.label} share',
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SplitCard extends StatelessWidget {
  const _SplitCard({
    required this.personal,
    required this.business,
    required this.onPersonal,
    required this.onBusiness,
  });

  final int personal;
  final int business;
  final VoidCallback onPersonal;
  final VoidCallback onBusiness;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = personal + business;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (total > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 12,
                  child: LayoutBuilder(
                    builder: (context, c) => Row(
                      children: [
                        Container(
                          width: c.maxWidth * personal / total,
                          color: scheme.tertiary,
                        ),
                        Container(
                          width: c.maxWidth * business / total,
                          color: scheme.primary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ListTile(
            leading: Icon(Icons.person_outline, color: scheme.tertiary),
            title: const Text('Personal'),
            subtitle: total > 0
                ? Text('${(personal * 100 / total).round()}%')
                : null,
            trailing: Text(
              formatKsh(personal),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            onTap: onPersonal,
          ),
          ListTile(
            leading: Icon(Icons.work_outline, color: scheme.primary),
            title: const Text('Business'),
            subtitle: total > 0
                ? Text(
                    '${(business * 100 / total).round()}% · includes stock purchases',
                  )
                : null,
            trailing: Text(
              formatKsh(business),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            onTap: onBusiness,
          ),
        ],
      ),
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.ledger, required this.filter});

  final Ledger ledger;
  final ReportFilter filter;

  @override
  Widget build(BuildContext context) {
    final months = <Month>[];
    var m = filter.month;
    for (var i = 0; i < 6; i++) {
      months.insert(0, m);
      m = m.previous;
    }
    final sums = [for (final mo in months) filter.apply(ledger, mo)];
    final maxMinor = sums.fold<int>(
      0,
      (a, s) =>
          [a, s.moneyInMinor, s.moneyOutMinor].reduce((x, y) => x > y ? x : y),
    );
    if (maxMinor == 0) {
      return const SizedBox(
        height: 80,
        child: Center(child: Text('No money in or out in the last 6 months')),
      );
    }
    final colors = MoneyColors.of(context);
    final t = Theme.of(context).textTheme;
    final description = [
      for (var i = 0; i < months.length; i++)
        '${DateFormat('MMM').format(DateTime(months[i].year, months[i].month))}: '
            'in ${formatKsh(sums[i].moneyInMinor)}, out ${formatKsh(sums[i].moneyOutMinor)}',
    ].join('; ');

    return Semantics(
      label: 'Money in and out by month. $description',
      excludeSemantics: true,
      child: Column(
        children: [
          SizedBox(
            height: 180,
            child: BarChart(
              BarChartData(
                maxY: maxMinor / minorPerShilling * 1.1,
                barTouchData: BarTouchData(enabled: false),
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: const AxisTitles(),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (v, meta) {
                        final mo = months[v.toInt()];
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(
                            DateFormat('MMM')
                                .format(DateTime(mo.year, mo.month)),
                            style: t.labelSmall,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < months.length; i++)
                    BarChartGroupData(
                      x: i,
                      barsSpace: 3,
                      barRods: [
                        BarChartRodData(
                          toY: sums[i].moneyInMinor / minorPerShilling,
                          color: colors.moneyIn,
                          width: 10,
                        ),
                        BarChartRodData(
                          toY: sums[i].moneyOutMinor / minorPerShilling,
                          color: colors.moneyOut,
                          width: 10,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.south_west, size: 16, color: colors.moneyIn),
              const Text(' Money in   '),
              Icon(Icons.north_east, size: 16, color: colors.moneyOut),
              const Text(' Money out'),
            ],
          ),
        ],
      ),
    );
  }
}
