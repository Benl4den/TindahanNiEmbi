part of 'phone_dashboard.dart';

RoundedRectangleBorder _tabletShape(BuildContext context) =>
    RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    );

class _TabletPeriods extends StatelessWidget {
  const _TabletPeriods(this.range, this.change);
  final SalesRange range;
  final ValueChanged<SalesRange> change;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const presets = {
      SalesRange.today: 'Today',
      SalesRange.yesterday: 'Yesterday',
      SalesRange.week: 'This Week',
      SalesRange.month: 'This Month',
    };
    return LayoutBuilder(
      builder: (context, box) {
        final unit = MediaQuery.textScalerOf(context).scale(14);
        if (box.maxWidth < unit * 37) {
          return _PeriodSelector(range: range, onChange: change);
        }
        Widget chip(
          String label,
          bool selected, {
          VoidCallback? tap,
          bool calendar = false,
        }) {
          final text = Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w500,
              color: selected ? colors.onPrimary : colors.onSurface,
            ),
          );
          return Semantics(
            selected: selected,
            button: true,
            child: Material(
              color: selected ? colors.primary : colors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
                side: BorderSide(
                  color: selected ? colors.primary : colors.outlineVariant,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: tap,
                child: Container(
                  alignment: Alignment.center,
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.all(4),
                  child: calendar
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.calendar_month_outlined,
                              size: 18,
                              color: selected
                                  ? colors.onPrimary
                                  : colors.primary,
                            ),
                            const SizedBox(width: 5),
                            Flexible(child: text),
                          ],
                        )
                      : text,
                ),
              ),
            ),
          );
        }

        return Row(
          spacing: 7,
          children: [
            for (final e in presets.entries)
              Expanded(
                flex: 5,
                child: chip(e.value, e.key == range, tap: () => change(e.key)),
              ),
            Expanded(
              flex: 7,
              child: PopupMenuButton<SalesRange>(
                tooltip: 'Select date or range',
                onSelected: change,
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: SalesRange.single,
                    child: Text('Single Date'),
                  ),
                  PopupMenuItem(
                    value: SalesRange.custom,
                    child: Text('Date Range'),
                  ),
                ],
                child: chip(
                  range == SalesRange.custom ? 'Date Range' : 'Select Date',
                  !presets.containsKey(range),
                  calendar: true,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TabletChart extends StatelessWidget {
  const _TabletChart(this.report);
  final PhoneSalesReport report;
  @override
  Widget build(BuildContext context) {
    final points = report.points;
    if (points.isEmpty) return const SizedBox.shrink();
    String label(int index) {
      final d = points[index].at;
      return report.range.isDay
          ? '${d.hour % 12 == 0 ? 12 : d.hour % 12} ${d.hour < 12 ? "AM" : "PM"}'
          : '${d.month}/${d.day}';
    }

    return LayoutBuilder(
      builder: (context, box) {
        final count =
            (box.maxWidth / (MediaQuery.textScalerOf(context).scale(11) * 6))
                .floor()
                .clamp(1, 5)
                .clamp(1, points.length);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: _shortScreen(context) ? 76 : 94,
              child: SalesTrendChart(
                points: points,
                hourly: report.range.isDay,
                grid: true,
              ),
            ),
            Row(
              mainAxisAlignment: count == 1
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < count; i++)
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label(
                          count == 1
                              ? points.length - 1
                              : (i * (points.length - 1) / (count - 1)).round(),
                        ),
                        style: const TextStyle(
                          color: Color(0xFFCBF2DF),
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

// Use the actual panel width after the sidebar, and stack for enlarged text.
class _MetricRow extends StatelessWidget {
  const _MetricRow(this.children, {required this.minWidth, this.divider});
  final List<Widget> children;
  final double minWidth;
  final Color? divider;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final stacked =
          box.maxWidth <
          children.length *
              MediaQuery.textScalerOf(context).scale(14) *
              minWidth /
              14;
      if (stacked) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: children,
        );
      }
      return Row(
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0)
              SizedBox(
                width: 12,
                child: divider == null
                    ? null
                    : Center(
                        child: Container(height: 38, width: 1, color: divider),
                      ),
              ),
            Expanded(child: child),
          ],
        ],
      );
    },
  );
}

class _SaleSplit extends StatelessWidget {
  const _SaleSplit(this.report, this.hidden, this.open);
  final PhoneSalesReport report;
  final bool hidden;
  final ValueChanged<_Detail> open;
  @override
  Widget build(BuildContext context) {
    Widget tile(String title, int value, Color color, _Detail detail) =>
        InkWell(
          onTap: () => open(detail),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    hidden ? '₱••••••' : standardMoney(value),
                    style: TextStyle(
                      color: color,
                      fontSize: 21,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
    return _MetricRow(
      [
        tile(
          'Paid Sales',
          report.summary.totalSales,
          _FinancialCard._mint,
          _Detail.sales,
        ),
        tile(
          'New UTANG Sales',
          report.summary.newUtang,
          const Color(0xFFFFD2A8),
          _Detail.utang,
        ),
      ],
      minWidth: 184,
      divider: Colors.white38,
    );
  }
}

class _TabletMoney extends StatelessWidget {
  const _TabletMoney(this.report, this.hidden, this.open);
  final PhoneSalesReport report;
  final bool hidden;
  final ValueChanged<_Detail> open;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final x = report.summary;
    Widget metric(
      String label,
      int? value,
      IconData icon,
      _Detail detail, {
      String? hint,
      bool collection = false,
    }) {
      final color = detail == _Detail.expenses || (value ?? 0) < 0
          ? colors.error
          : colors.primary;
      final content = InkWell(
        key: ValueKey('tablet-metric-$label'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => open(detail),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: LayoutBuilder(
            builder: (context, box) => Row(
              children: [
                if (box.maxWidth >=
                    MediaQuery.textScalerOf(context).scale(14) * 13) ...[
                  Icon(icon, color: color, size: collection ? 28 : 22),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          hidden
                              ? '₱••••••'
                              : value == null
                              ? 'Unavailable'
                              : standardMoney(value),
                          style: TextStyle(
                            color: color,
                            fontSize: collection ? 22 : 20,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (hint != null)
                        Text(
                          hint,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return collection
          ? content
          : Card(
              elevation: 0,
              margin: EdgeInsets.zero,
              shape: _tabletShape(context),
              child: content,
            );
    }

    return Column(
      spacing: 10,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: dark ? const Color(0xFF113E31) : const Color(0xFFDCF6EA),
          borderRadius: BorderRadius.circular(16),
          child: _MetricRow(
            [
              metric(
                'UTANG Payments Received',
                x.payments,
                Icons.toll_outlined,
                _Detail.utang,
                collection: true,
              ),
              metric(
                'Total Money Collected',
                x.totalSales + x.payments,
                Icons.payments_outlined,
                _Detail.collections,
                collection: true,
                hint: 'Paid sales + UTANG payments',
              ),
            ],
            minWidth: 236,
            divider: colors.outlineVariant,
          ),
        ),
        _MetricRow([
          metric(
            'Gross Profit',
            report.grossProfit,
            Icons.trending_up,
            _Detail.financial,
            hint: 'Estimated',
          ),
          metric(
            'Expenses',
            x.operatingExpenses,
            Icons.receipt_long_outlined,
            _Detail.expenses,
            hint:
                '${x.expenseCount ?? 0} ${x.expenseCount == 1 ? "expense" : "expenses"}',
          ),
          metric(
            'Operating Profit',
            report.operatingProfit,
            Icons.insights_outlined,
            _Detail.financial,
            hint: 'Est. incl. fees',
          ),
        ], minWidth: 170),
      ],
    );
  }
}
