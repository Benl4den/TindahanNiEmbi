part of 'phone_dashboard.dart';

enum _Detail { sales, utang, expenses, financial, wallets, collections }

String _dateLabel(BuildContext context, DateTimeRange dates) {
  final format = MaterialLocalizations.of(context).formatShortDate;
  return dates.start == dates.end
      ? format(dates.start)
      : '${format(dates.start)} – ${format(dates.end)}';
}

typedef _Figures = List<(String, int?)>;

_Figures _sales(DailyClosingSummary x) => [
  ('Cash', x.cashSales),
  ('GCash', x.gcashSales),
  ('Maya', x.mayaSales),
  ('UTANG sales', x.newUtang),
];

_Figures _financial(_Overview data) => [
  ('Est. gross profit', data.report.grossProfit),
  ('Est. operating profit', data.report.operatingProfit),
  ('UTANG payments', data.report.summary.payments),
  ('Supplier payables now', data.balances.supplier),
  ('Operating expenses', data.report.summary.operatingExpenses),
];

_Figures _wallets(DashboardBalances balances) => [
  ('GCash', balances.gcash),
  ('Maya', balances.maya),
];

int _late(AccountAges? account, DateTime now) =>
    account?.charges.fold<int>(
      0,
      (sum, charge) =>
          sum + ((charge.daysAt(now) ?? 0) >= 31 ? charge.balance : 0),
    ) ??
    0;

class _ReportSections extends StatelessWidget {
  const _ReportSections({
    required this.inventory,
    required this.accounts,
    required this.data,
    required this.hidden,
    required this.twoColumns,
    required this.tablet,
    required this.openDetail,
    required this.openClosing,
    required this.openRanking,
    required this.navigate,
  });

  final Widget inventory;
  final ValueChanged<String> accounts;
  final _Overview data;
  final bool hidden, twoColumns, tablet;
  final ValueChanged<_Detail> openDetail;
  final VoidCallback openClosing, openRanking;
  final ValueChanged<AppDestination> navigate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final x = data.report.summary;
    final closing = data.closing;
    const gap = SizedBox(height: 12);
    Widget pair(Widget first, Widget second) => twoColumns
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: first),
              const SizedBox(width: 16),
              Expanded(child: second),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, gap, second],
          );

    final now = DateTime.now();
    final unpaid = data.debts.values.fold<int>(0, (sum, a) => sum + a.balance);
    final late = data.debts.values.fold<int>(
      0,
      (sum, a) => sum + _late(a, now),
    );
    String money(int value) => hidden ? '₱••••••' : standardMoney(value);
    Widget link(String label, String value, VoidCallback action) => InkWell(
      onTap: action,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                children: [
                  Text(label),
                  Text(value, style: theme.textTheme.labelLarge),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 18),
          ],
        ),
      ),
    );
    final alerts = [
      if (data.stock.outOfStock > 0)
        link(
          'Out of stock',
          '${data.stock.outOfStock}',
          () => navigate(AppDestination.inventory),
        ),
      if (data.stock.lowStock > 0)
        link(
          'Low stock',
          '${data.stock.lowStock}',
          () => navigate(AppDestination.restock),
        ),
      if (late > 0)
        link('Unpaid 31+ days now', money(late), () => accounts('late')),
      if (data.balances.supplier > 0)
        link(
          'Supplier payable now',
          money(data.balances.supplier),
          () => navigate(AppDestination.consignment),
        ),
      if (tablet)
        link(
          'Daily Closing',
          closing == null
              ? 'Pending'
              : 'Closed · ${TimeOfDay.fromDateTime(closing.closedAt).format(context)}',
          openClosing,
        )
      else if (closing == null)
        link('Today’s closing', 'Pending', openClosing),
    ];
    final debt = _Panel(
      title: 'UTANG Overview',
      icon: Icons.people_outline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          link('Outstanding now', money(unpaid), () => accounts('all')),
          link(
            'Customers with balances',
            '${data.debts.length}',
            () => accounts('all'),
          ),
          link('Unpaid 31+ days now', money(late), () => accounts('late')),
          if (!tablet) ...[
            const Divider(),
            Text('Selected period', style: theme.textTheme.labelMedium),
            link(
              'New UTANG sales',
              money(x.newUtang),
              () => openDetail(_Detail.utang),
            ),
            link(
              'Payments collected',
              money(x.payments),
              () => openDetail(_Detail.utang),
            ),
          ],
          if (!tablet && data.report.utangAdded != x.newUtang)
            link(
              'Existing balance changes',
              money(data.report.utangAdded - x.newUtang),
              () => openDetail(_Detail.utang),
            ),
        ],
      ),
    );
    final wallet = _Panel(
      title: 'GCash & Maya',
      icon: Icons.account_balance_wallet_outlined,
      onTap: () => openDetail(_Detail.wallets),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Current balances', style: theme.textTheme.labelLarge),
          _FiguresList([
            ..._wallets(data.balances),
            ('Total balance', data.balances.gcash + data.balances.maya),
          ], hidden: hidden),
          if (!tablet) ...[
            const Divider(),
            Text(
              'Service fees · Selected period',
              style: theme.textTheme.labelLarge,
            ),
            _FiguresList([
              ('GCash fees', x.serviceFeeIncome),
              ('Maya fees', x.mayaServiceFeeIncome),
              ('Total fees', x.serviceFeeIncome + x.mayaServiceFeeIncome),
            ], hidden: hidden),
          ],
        ],
      ),
    );
    final reports = pair(
      _Panel(
        title: 'Sales Breakdown',
        icon: Icons.point_of_sale_outlined,
        onTap: () => openDetail(_Detail.sales),
        child: _FiguresList(_sales(x), hidden: hidden),
      ),
      _Panel(
        title: 'Financial Overview',
        icon: Icons.insights_outlined,
        onTap: () => openDetail(_Detail.financial),
        child: _FiguresList(_financial(data), hidden: hidden),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        gap,
        if (tablet) ...[
          Text('Store status now', style: theme.textTheme.titleLarge),
          gap,
          pair(
            _Panel(
              title: alerts.length == 1
                  ? 'Today’s checklist'
                  : 'Needs Attention Now',
              icon: alerts.length == 1
                  ? Icons.lock_clock_outlined
                  : Icons.notifications_active_outlined,
              child: Column(children: alerts),
            ),
            inventory,
          ),
          gap,
          pair(debt, wallet),
          const SizedBox(height: 20),
          Text('Selected period', style: theme.textTheme.titleLarge),
          Text(
            _dateLabel(
              context,
              DateTimeRange(
                start: data.report.start,
                end: DateUtils.dateOnly(data.report.points.last.at),
              ),
            ),
            style: theme.textTheme.bodySmall,
          ),
          gap,
          Card(
            shape: _tabletShape(context),
            margin: EdgeInsets.zero,
            elevation: 0,
            child: ExpansionTile(
              key: const PageStorageKey('tablet-dashboard-reports'),
              leading: const Icon(Icons.assessment_outlined),
              title: const Text('Detailed reports'),
              subtitle: const Text('Sales, expenses, UTANG and wallet fees'),
              childrenPadding: const EdgeInsets.all(10),
              children: [
                reports,
                gap,
                pair(
                  _Panel(
                    title: 'UTANG activity',
                    icon: Icons.people_outline,
                    onTap: () => openDetail(_Detail.utang),
                    child: _FiguresList([
                      ('New UTANG sales', x.newUtang),
                      ('Payments collected', x.payments),
                      (
                        'Existing balance changes',
                        data.report.utangAdded - x.newUtang,
                      ),
                    ], hidden: hidden),
                  ),
                  _Panel(
                    title: 'Service fees',
                    icon: Icons.account_balance_wallet_outlined,
                    onTap: () => openDetail(_Detail.wallets),
                    child: _FiguresList([
                      ('GCash fees', x.serviceFeeIncome),
                      ('Maya fees', x.mayaServiceFeeIncome),
                      (
                        'Total fees',
                        x.serviceFeeIncome + x.mayaServiceFeeIncome,
                      ),
                    ], hidden: hidden),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => openDetail(_Detail.sales),
                  icon: const Icon(Icons.assessment_outlined),
                  label: const Text('View Reports'),
                ),
              ],
            ),
          ),
        ] else ...[
          if (alerts.isEmpty)
            debt
          else
            pair(
              _Panel(
                title: 'Needs Attention Now',
                icon: Icons.notifications_active_outlined,
                child: Column(children: alerts),
              ),
              debt,
            ),
          gap,
          pair(inventory, wallet),
          gap,
          if (PhoneTheme.isPhone(context))
            ExpansionTile(
              title: const Text('Detailed reports'),
              children: [reports],
            )
          else
            reports,
          TextButton.icon(
            onPressed: () => openDetail(_Detail.sales),
            icon: const Icon(Icons.assessment_outlined),
            label: const Text('View Reports'),
          ),
          if (closing != null)
            _Panel(
              title: 'Daily Closing',
              icon: Icons.lock_clock_outlined,
              onTap: openClosing,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Text(
                    'Today • Closed at ${TimeOfDay.fromDateTime(closing.closedAt).format(context)}',
                  ),
                  FilledButton.tonal(
                    onPressed: openClosing,
                    child: const Text('View Closing'),
                  ),
                ],
              ),
            ),
        ],
        gap,
        pair(
          _Panel(
            title: 'Top-Selling Products',
            icon: Icons.trending_up_rounded,
            onTap: openRanking,
            child: x.topProducts.isEmpty
                ? const Text('No completed product sales in this period.')
                : Column(
                    children: [
                      for (final (index, row) in x.topProducts.take(3).indexed)
                        _RankingRow(index, row, hidden: hidden),
                    ],
                  ),
          ),
          _Panel(
            title: 'Recent Activity',
            icon: Icons.history_rounded,
            onTap: () => navigate(AppDestination.transactionHistory),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (tablet)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Latest across all dates',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                if (data.activity.isEmpty) const Text('No transactions yet.'),
                for (final entry in data.activity) ...[
                  if (entry.type == 'INVENTORY')
                    Text(hidden ? 'Inventory activity' : entry.title)
                  else
                    _FiguresList([
                      (
                        hidden ? _activityType(entry.type) : entry.title,
                        entry.amountCentavos,
                      ),
                    ], hidden: hidden),
                  Text(
                    _activityTime(context, entry),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 6),
                ],
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () =>
                        navigate(AppDestination.transactionHistory),
                    child: const Text('View All'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _activityType(String type) => switch (type) {
    'CASH' => 'Sale',
    'UTANG' => 'UTANG',
    'PAYMENT' => 'UTANG payment',
    'EXPENSE' => 'Expense',
    'GCASH_SERVICE' => 'GCash service',
    'MAYA_SERVICE' => 'Maya service',
    'CONSIGNMENT' => 'Consignment received',
    _ => 'Transaction',
  };

  String _activityTime(BuildContext context, TransactionHistoryEntry entry) {
    final at = entry.occurredAt.toLocal();
    final date = MaterialLocalizations.of(context).formatShortDate(at);
    final time = TimeOfDay.fromDateTime(at).format(context);
    return entry.status == 'POSTED'
        ? '$date • $time'
        : '$date • $time • Reversed';
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.icon,
    required this.child,
    this.onTap,
  });
  final String title;
  final IconData icon;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(icon, size: 21, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (onTap != null) const Icon(Icons.chevron_right_rounded),
                ],
              ),
              const SizedBox(height: 10),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _FiguresList extends StatelessWidget {
  const _FiguresList(this.figures, {this.hidden = false});
  final _Figures figures;
  final bool hidden;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (label, value) in figures)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            children: [
              Text(label),
              Text(
                hidden
                    ? '₱••••••'
                    : value == null
                    ? 'Cost unavailable'
                    : standardMoney(value),
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
    ],
  );
}

class _RankingRow extends StatelessWidget {
  const _RankingRow(this.index, this.row, {this.hidden = false});
  final int index;
  final Map<String, Object?> row;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final count = row['sale_count']! as int;
    final quantity = baseQuantityText(
      row['quantity']! as int,
      baseUnitCode: row['base_unit_code'] as String? ?? 'PIECE',
      baseUnitLabel: row['base_unit_label'] as String? ?? 'piece',
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Text('${index + 1}.', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row['name']! as String,
                  style: const TextStyle(fontWeight: FontWeight.w400),
                ),
                Text(
                  [
                    '$count ${count == 1 ? 'sale' : 'sales'}',
                    quantity,
                    if (!hidden) standardMoney(row['sales_amount']! as int),
                  ].join(' • '),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

void _showRanking(BuildContext context, Database db, PhoneSalesReport report) {
  final ranking = productSalesRanking(
    db,
    start: report.start.toUtc().toIso8601String(),
    end: report.endExclusive.toUtc().toIso8601String(),
    useSaleSnapshots: true,
  );
  Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (context) => Scaffold(
        appBar: AppBar(title: const Text('Top-Selling Products')),
        body: SafeArea(
          child: FutureBuilder<List<Map<String, Object?>>>(
            future: ranking,
            builder: (context, snapshot) {
              if (snapshot.hasError)
                return const Center(
                  child: Text('Could not load product rankings.'),
                );
              final rows = snapshot.data;
              if (rows == null)
                return const Center(child: CircularProgressIndicator());
              if (rows.isEmpty)
                return const Center(
                  child: Text('No completed product sales in this period.'),
                );
              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: rows.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (_, index) => _RankingRow(index, rows[index]),
              );
            },
          ),
        ),
      ),
    ),
  );
}

void _showReport(
  BuildContext context,
  Database db,
  _Overview data,
  _Detail detail,
) {
  final report = data.report;
  final x = report.summary;
  final dates = DateTimeRange(
    start: report.start,
    end: DateUtils.dateOnly(report.points.last.at),
  );
  final tab = switch (detail) {
    _Detail.utang => ReportTab.utang,
    _Detail.expenses => ReportTab.expenses,
    _ => ReportTab.sales,
  };
  _Figures figuresFor(_Detail selection) => switch (selection) {
    _Detail.sales => [('Total Sales', report.total), ..._sales(x)],
    _Detail.collections => [
      ('Total Money Collected', x.totalSales + x.payments),
      ('Paid Sales', x.totalSales),
      ('UTANG Payments Received', x.payments),
      ('Cash collected', x.cashSales + x.cashPayments),
      ('GCash collected', x.gcashSales + x.gcashPayments),
      ('Maya collected', x.mayaSales + x.mayaPayments),
    ],
    _Detail.utang => [
      ('Net UTANG added', report.utangAdded),
      ('Product sales', x.newUtang),
      ('Existing balance changes', report.utangAdded - x.newUtang),
      ('Payments received', x.payments),
    ],
    _Detail.expenses => [
      ('Net expense movement', x.operatingExpenses),
      ('Cash', x.cashExpenses),
      ('GCash', x.gcashExpenses),
      ('Maya', x.mayaExpenses),
    ],
    _Detail.financial => [
      ('Total Sales', report.total),
      ('Product costs', report.costOfSales),
      ..._financial(data),
      ('GCash fees', x.serviceFeeIncome),
      ('Maya fees', x.mayaServiceFeeIncome),
      (
        'Supplier payments',
        x.cashRemittances + x.gcashRemittances + x.mayaRemittances,
      ),
    ],
    _Detail.wallets => [
      ('GCash fees', x.serviceFeeIncome),
      ('Maya fees', x.mayaServiceFeeIncome),
      ('GCash cash-in fees', x.cashInServiceFees),
      ('GCash cash-out fees', x.cashOutServiceFees),
      ('GCash cash-in principal', x.cashInServicePrincipal),
      ('GCash cash-out principal', x.cashOutServicePrincipal),
      ('GCash in', x.gcashMoneyIn),
      ('GCash out', x.gcashMoneyOut),
      ('Maya in', x.mayaMoneyIn),
      ('Maya out', x.mayaMoneyOut),
      ('GCash now', data.balances.gcash),
      ('Maya now', data.balances.maya),
    ],
  };
  Widget summary(_Detail selection) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: _Panel(
      title: _dateLabel(context, dates),
      icon: Icons.date_range_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _FiguresList(figuresFor(selection)),
          if (selection == _Detail.collections)
            const Text(
              'Includes paid product sales and UTANG payments, net of reversals. Excludes new credit sales and wallet services.',
            ),
          if (selection == _Detail.financial)
            const Text(
              'Gross profit uses recorded sale costs or the latest priced purchase at the time of sale. Estimated operating profit adds GCash and Maya fees to gross profit and deducts operating expenses.',
            ),
          if (selection == _Detail.expenses)
            const Text(
              'Net movement includes reversals on the date they were recorded. The category report below uses posted expenses.',
            ),
        ],
      ),
    ),
  );
  Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (context) => ReportsScreen(
        repository: ReportsRepository(db),
        initialTab: tab,
        dates: dates,
        periodSummaries: {
          ReportTab.sales: summary(
            tab == ReportTab.sales ? detail : _Detail.sales,
          ),
          ReportTab.utang: summary(_Detail.utang),
          ReportTab.expenses: summary(_Detail.expenses),
        },
      ),
    ),
  );
}
