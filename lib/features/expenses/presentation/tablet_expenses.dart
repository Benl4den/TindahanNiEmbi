part of 'expenses_screen.dart';

DateTimeRange _day(DateTime d) {
  final date = DateUtils.dateOnly(d);
  return DateTimeRange(start: date, end: date);
}

const _strong = TextStyle(fontWeight: FontWeight.w700);
Color _ink(BuildContext context, PaymentMethod method) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (method) {
    PaymentMethod.cash =>
      dark ? const Color(0xff50e99e) : const Color(0xff006c47),
    PaymentMethod.gcash =>
      dark ? const Color(0xff78c3ff) : const Color(0xff0057ae),
    PaymentMethod.maya =>
      dark ? const Color(0xffcbaaff) : const Color(0xff7138a4),
  };
}

Widget _pill(String label, Color color) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
  decoration: BoxDecoration(
    borderRadius: BorderRadius.circular(20),
    color: color.withValues(alpha: .15),
  ),
  child: Text(label, style: _strong.copyWith(color: color)),
);

extension _TabletExpenses on _ExpensesScreenState {
  Future<void> choose(SalesRange value) async {
    final today = DateUtils.dateOnly(DateTime.now());
    DateTimeRange? range;
    switch (value) {
      case SalesRange.today:
        range = _day(today);
      case SalesRange.yesterday:
        range = _day(DateUtils.addDaysToDate(today, -1));
      case SalesRange.week:
        range = DateTimeRange(
          start: DateUtils.addDaysToDate(today, 1 - today.weekday),
          end: today,
        );
      case SalesRange.month:
        range = DateTimeRange(
          start: DateTime(today.year, today.month),
          end: today,
        );
      case SalesRange.single:
        final day = await showDatePicker(
          context: context,
          firstDate: DateTime(1900),
          lastDate: today,
          initialDate: period.start,
        );
        if (day != null) range = _day(day);
      case SalesRange.custom:
        range = await showDateRangePicker(
          context: context,
          firstDate: DateTime(1900),
          lastDate: today,
          initialDateRange: period,
        );
    }
    if (!mounted || range == null) return;
    categoryId = null;
    period = range;
    selectedPeriod = value;
    _refresh();
  }

  Widget tabletExpenses() {
    final theme = Theme.of(context), c = theme.colorScheme;
    final accent = _ink(context, PaymentMethod.cash);
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final local = MaterialLocalizations.of(context);
    final dates = period.start == period.end
        ? local.formatShortDate(period.start)
        : '${local.formatShortDate(period.start)} – ${local.formatShortDate(period.end)}';
    final owner = widget.repository.actorRole == 'OWNER';
    final narrow = MediaQuery.sizeOf(context).width / scale < 710;
    final manage = TextButton.icon(
      onPressed: _manageCategories,
      icon: const Icon(Icons.sell_outlined),
      label: const Text('Manage Categories'),
    );
    final add = FilledButton.icon(
      onPressed: () => _edit(),
      icon: const Icon(Icons.add),
      label: const Text('Add Expense'),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Expenses'),
        toolbarHeight: 54,
        actions: owner
            ? [
                if (narrow)
                  IconButton(
                    tooltip: 'Manage Categories',
                    onPressed: _manageCategories,
                    icon: const Icon(Icons.sell_outlined),
                  )
                else
                  manage,
                const SizedBox(width: 10),
                add,
                const SizedBox(width: 12),
              ]
            : null,
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (_, box) {
            final compact = box.maxWidth / scale < 740;
            final stacked = box.maxWidth / scale < 540;
            BoxDecoration panel() => BoxDecoration(
              border: Border.all(color: c.outlineVariant),
              borderRadius: BorderRadius.circular(12),
              color: c.surfaceContainerLow,
            );
            Widget periodButton(
              SalesRange mode,
              String name,
              VoidCallback press,
            ) {
              final active =
                  mode == selectedPeriod ||
                  mode == SalesRange.custom &&
                      selectedPeriod == SalesRange.single;
              return OutlinedButton(
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  backgroundColor: active ? accent : c.surfaceContainerLow,
                  foregroundColor: active
                      ? (theme.brightness == Brightness.dark
                            ? Colors.black
                            : Colors.white)
                      : c.onSurface,
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                ),
                onPressed: press,
                child: Text(name),
              );
            }

            final calendar = Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Wrap(
                  spacing: 6,
                  children: [
                    for (final (mode, name) in const [
                      (SalesRange.today, 'Today'),
                      (SalesRange.yesterday, 'Yesterday'),
                      (SalesRange.week, 'This Week'),
                      (SalesRange.month, 'This Month'),
                    ])
                      periodButton(mode, name, () => choose(mode)),
                    MenuAnchor(
                      builder: (_, controller, child) => periodButton(
                        SalesRange.custom,
                        'Custom Date',
                        () => controller.isOpen
                            ? controller.close()
                            : controller.open(),
                      ),
                      menuChildren: [
                        MenuItemButton(
                          onPressed: () => choose(SalesRange.single),
                          child: const Text('Single day'),
                        ),
                        MenuItemButton(
                          onPressed: () => choose(SalesRange.custom),
                          child: const Text('Date range'),
                        ),
                      ],
                    ),
                  ],
                ),
                TextButton.icon(
                  onPressed: () => choose(SalesRange.custom),
                  icon: const Icon(Icons.calendar_today_outlined, size: 18),
                  label: Text(dates, style: _strong.copyWith(color: accent)),
                ),
              ],
            );
            return FutureBuilder<List<Expense>>(
              future: data,
              builder: (_, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: TextButton(
                      onPressed: _refresh,
                      child: const Text('Could not load expenses. Retry'),
                    ),
                  );
                }
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final cancelled = tab == 'Cancelled',
                    categories = tab == 'Categories';
                final all = snapshot.data!;
                final names = {
                  for (final e in all) e.categoryId: e.categoryName,
                };
                final needle = search.text.trim().toLowerCase();
                final totals = <PaymentMethod, int>{};
                final amounts = <int, int>{}, counts = <int, int>{};
                final rows = <Expense>[];
                int total = 0, largest = 0;
                for (final e in all) {
                  if ((e.status != 'POSTED') != cancelled) continue;
                  if (categoryId != null && categoryId != e.categoryId) {
                    continue;
                  }
                  if (needle.isNotEmpty &&
                      ![
                        e.description,
                        e.categoryName,
                        e.reference,
                        e.referenceNo,
                        e.notes,
                        e.gcashReference,
                      ].any(
                        (v) => v?.toLowerCase().contains(needle) ?? false,
                      )) {
                    continue;
                  }
                  final n = e.amountCentavos;
                  totals[e.paymentMethod] = (totals[e.paymentMethod] ?? 0) + n;
                  if (payment != null && payment != e.paymentMethod) continue;
                  total += n;
                  if (n > largest) largest = n;
                  amounts[e.categoryId] = (amounts[e.categoryId] ?? 0) + n;
                  counts[e.categoryId] = (counts[e.categoryId] ?? 0) + 1;
                  rows.add(e);
                }
                final ids = amounts.keys.toList()
                  ..sort((a, b) => amounts[b]!.compareTo(amounts[a]!));
                final metrics = [
                  (
                    Icons.receipt_long_outlined,
                    cancelled ? 'Excluded total' : 'Total Expenses',
                    money(total),
                  ),
                  (
                    Icons.layers_outlined,
                    cancelled ? 'Excluded records' : 'Expense Count',
                    '${rows.length}',
                  ),
                  (
                    Icons.trending_up,
                    cancelled ? 'Largest excluded' : 'Largest Expense',
                    money(largest),
                  ),
                  (
                    Icons.calculate_outlined,
                    cancelled ? 'Average excluded' : 'Average Expense',
                    money(rows.isEmpty ? 0 : (total / rows.length).round()),
                  ),
                ];
                final field = TextField(
                  controller: search,
                  onChanged: (_) => update(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search expenses',
                    isDense: true,
                    contentPadding: const EdgeInsets.all(12),
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: search.text.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () => update(search.clear),
                            icon: const Icon(Icons.clear),
                          ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                );
                Widget filter(
                  String label,
                  Map<int, String> choices,
                  ValueChanged<int> select,
                ) => PopupMenuButton<int>(
                  onSelected: select,
                  itemBuilder: (_) => [
                    for (final e in choices.entries)
                      PopupMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  child: Container(
                    decoration: panel(),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.expand_more),
                      ],
                    ),
                  ),
                );
                final filters = Row(
                  children: [
                    Expanded(
                      child: filter(
                        names[categoryId] ?? 'All categories',
                        {-1: 'All categories', ...names},
                        (id) => update(() => categoryId = id == -1 ? null : id),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: filter(
                        payment?.label ?? 'All payments',
                        {
                          -1: 'All payments',
                          for (final m in PaymentMethod.values)
                            m.index: m.label,
                        },
                        (i) => update(
                          () =>
                              payment = i < 0 ? null : PaymentMethod.values[i],
                        ),
                      ),
                    ),
                  ],
                );
                Widget columns(List<Widget> cells) => Row(
                  children: [
                    for (final (i, cell) in cells.indexed)
                      Expanded(
                        flex: categories ? 1 : [17, 31, 20, 17, 19][i],
                        child: Padding(
                          padding: const EdgeInsets.only(right: 5),
                          child: cell,
                        ),
                      ),
                    const SizedBox(width: 20),
                  ],
                );
                final header = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    calendar,
                    const SizedBox(height: 8),
                    LayoutBuilder(
                      builder: (_, b) {
                        final count = compact ? 2 : 4;
                        return Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final (icon, label, value) in metrics)
                              Container(
                                width: (b.maxWidth + 8) / count - 8,
                                decoration: panel(),
                                padding: const EdgeInsets.all(10),
                                child: Row(
                                  children: [
                                    if (b.maxWidth / count > 196 * scale) ...[
                                      Icon(
                                        icon,
                                        color: cancelled ? c.error : accent,
                                      ),
                                      const SizedBox(width: 10),
                                    ],
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            label,
                                            style: theme.textTheme.bodyMedium,
                                          ),
                                          Text(
                                            value,
                                            style: _strong.copyWith(
                                              fontSize: 20,
                                              color: cancelled
                                                  ? c.error
                                                  : c.onSurface,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    Container(
                      decoration: panel(),
                      child: Row(
                        children: [
                          for (final m in PaymentMethod.values)
                            Expanded(
                              child: Semantics(
                                selected: payment == m,
                                child: InkWell(
                                  onTap: () => update(
                                    () => payment = payment == m ? null : m,
                                  ),
                                  child: Container(
                                    alignment: Alignment.center,
                                    constraints: const BoxConstraints(
                                      minHeight: 48,
                                    ),
                                    padding: const EdgeInsets.all(6),
                                    decoration: payment == m
                                        ? BoxDecoration(
                                            border: Border.all(
                                              color: _ink(context, m),
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            color: _ink(
                                              context,
                                              m,
                                            ).withValues(alpha: .1),
                                          )
                                        : null,
                                    child: Wrap(
                                      spacing: 7,
                                      alignment: WrapAlignment.center,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.circle,
                                          size: 11,
                                          color: _ink(context, m),
                                        ),
                                        Text(m.label),
                                        Text(
                                          money(totals[m] ?? 0),
                                          style: _strong.copyWith(
                                            color: c.onSurface,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Wrap(
                      children: [
                        for (final label in [
                          'Expense History',
                          'Categories',
                          'Cancelled',
                        ])
                          Semantics(
                            selected: tab == label,
                            child: Container(
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    width: 3,
                                    color: tab == label
                                        ? accent
                                        : Colors.transparent,
                                  ),
                                ),
                              ),
                              child: TextButton(
                                onPressed: () => update(() => tab = label),
                                child: Text(
                                  label,
                                  style: _strong.copyWith(
                                    color: tab == label
                                        ? accent
                                        : c.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (compact) ...[
                      field,
                      const SizedBox(height: 8),
                      filters,
                    ] else
                      Row(
                        children: [
                          Expanded(child: field),
                          const SizedBox(width: 10),
                          Expanded(child: filters),
                        ],
                      ),
                    if (cancelled)
                      const Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: Text(
                          'Cancelled and corrected originals are excluded from posted expenses.',
                        ),
                      ),
                    if (rows.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          needle.isNotEmpty ||
                                  categoryId != null ||
                                  payment != null
                              ? 'No matching expenses.'
                              : cancelled
                              ? 'No cancelled or corrected records.'
                              : 'No expenses recorded for this period.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    else if (!stacked && !categories)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 8,
                        ),
                        child: DefaultTextStyle.merge(
                          style: _strong,
                          child: columns(const [
                            Text('Time'),
                            Text('Description'),
                            Text('Category'),
                            Text('Paid via'),
                            Text('Amount', textAlign: TextAlign.end),
                          ]),
                        ),
                      ),
                  ],
                );
                return RefreshIndicator(
                  onRefresh: () async {
                    _refresh();
                    await data;
                  },
                  child: ListView.builder(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                    itemCount: 1 + (categories ? ids.length : rows.length),
                    itemBuilder: (_, index) {
                      if (index == 0) return header;
                      final i = index - 1;
                      if (categories) {
                        final id = ids[i];
                        return ListTile(
                          title: Text(names[id]!),
                          subtitle: Text(
                            counts[id] == 1
                                ? '1 expense'
                                : '${counts[id]} expenses',
                          ),
                          trailing: Text(money(amounts[id]!), style: _strong),
                          onTap: () => update(() {
                            categoryId = id;
                            tab = 'Expense History';
                          }),
                        );
                      }
                      final e = rows[i], d = e.expenseDateTime.toLocal();
                      final amount = Text(
                        money(e.amountCentavos),
                        textAlign: TextAlign.end,
                        style: _strong.copyWith(
                          color: cancelled ? c.error : c.onSurface,
                        ),
                      );
                      final time = Text(
                        TimeOfDay.fromDateTime(d).format(context),
                      );
                      final description = Text(
                        cancelled
                            ? '${e.description} · ${_displayStatus(e.status)}'
                            : e.description,
                        style: TextStyle(color: c.onSurface),
                      );
                      final method = _pill(
                        e.paymentMethod.label,
                        _ink(context, e.paymentMethod),
                      );
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (period.start != period.end &&
                              (i == 0 ||
                                  !DateUtils.isSameDay(
                                    d,
                                    rows[i - 1].expenseDateTime.toLocal(),
                                  )))
                            Container(
                              color: c.surfaceContainerHigh,
                              padding: const EdgeInsets.all(10),
                              child: Text(
                                local.formatMediumDate(d),
                                style: _strong.copyWith(color: accent),
                              ),
                            ),
                          const Divider(height: 1),
                          InkWell(
                            onTap: () => _details(e.id),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              child: stacked
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        description,
                                        Wrap(
                                          spacing: 12,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            time,
                                            Text(e.categoryName),
                                            method,
                                            amount,
                                          ],
                                        ),
                                      ],
                                    )
                                  : Stack(
                                      alignment: Alignment.centerRight,
                                      children: [
                                        columns([
                                          time,
                                          description,
                                          Text(e.categoryName),
                                          Align(
                                            alignment: Alignment.centerLeft,
                                            child: method,
                                          ),
                                          amount,
                                        ]),
                                        const Icon(
                                          Icons.chevron_right,
                                          size: 20,
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _TabletDetails extends StatelessWidget {
  const _TabletDetails(this.expense);
  final Expense expense;
  @override
  Widget build(BuildContext context) {
    final e = expense, c = Theme.of(context).colorScheme;
    final posted = e.status == 'POSTED';
    final accent = posted ? _ink(context, PaymentMethod.cash) : c.error;
    String date(DateTime x) {
      final d = x.toLocal();
      return '${MaterialLocalizations.of(context).formatShortDate(d)} · ${TimeOfDay.fromDateTime(d).format(context)}';
    }

    final fields = {
      'Category': e.categoryName,
      'Date and time': date(e.expenseDateTime),
      'Paid via': e.paymentMethod.label,
      if (e.gcashReference != null)
        '${e.paymentMethod.label} reference': e.gcashReference!,
      if (e.referenceNo != null) 'Reference No.': e.referenceNo!,
      if (e.notes != null) 'Notes': e.notes!,
      'Created': date(e.createdAt),
      if (e.correctedByReference != null)
        'Updated record': displayRecordReference(e.correctedByReference!),
      if (e.correctionOfReference != null)
        'Original record': displayRecordReference(e.correctionOfReference!),
      if (e.reason != null) 'Reason': e.reason!,
      if (e.changedByName != null) 'Changed by': e.changedByName!,
      if (e.changedAt != null) 'Changed': date(e.changedAt!),
    };
    return AlertDialog(
      insetPadding: const EdgeInsets.all(16),
      scrollable: true,
      title: Row(
        children: [
          const Expanded(child: Text('Expense Details')),
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
            tooltip: 'Close',
          ),
        ],
      ),
      content: SizedBox(
        width: 540,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: .09),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(Icons.receipt_long_outlined, color: accent, size: 34),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.description,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Wrap(
                          spacing: 14,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              standardMoney(e.amountCentavos),
                              style: _strong.copyWith(
                                fontSize: 26,
                                color: c.onSurface,
                              ),
                            ),
                            _pill(
                              posted
                                  ? 'Posted'
                                  : DisplayLabels.status(e.status),
                              accent,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            for (final field in fields.entries) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(flex: 2, child: Text(field.key)),
                    Expanded(
                      flex: 3,
                      child: field.key == 'Paid via'
                          ? Align(
                              alignment: Alignment.centerLeft,
                              child: _pill(
                                field.value,
                                _ink(context, e.paymentMethod),
                              ),
                            )
                          : Text(
                              field.value,
                              style: _strong.copyWith(color: c.onSurface),
                            ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
            ],
            if (posted)
              const Padding(
                padding: EdgeInsets.only(top: 14),
                child: Row(
                  children: [
                    Icon(Icons.lock_outline, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Corrections and cancellations require an owner PIN and a reason.',
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        if (posted)
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: c.error,
              side: BorderSide(color: c.error),
            ),
            onPressed: () => Navigator.pop(context, 'reverse'),
            child: const Text('Cancel Expense Record'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        if (posted)
          FilledButton(
            onPressed: () => Navigator.pop(context, 'correct'),
            child: const Text('Fix Expense Details'),
          ),
      ],
    );
  }
}

extension _TabletEditor on _ExpenseFormState {
  Widget tabletEditor() {
    final original = widget.original;
    final c = Theme.of(context).colorScheme;
    final accent = _ink(context, paymentMethod);
    final local = MaterialLocalizations.of(context);
    void close() => Navigator.maybePop(context);
    Widget field(
      String label,
      TextEditingController controller, {
      String? issue,
      TextInputFormatter? formatter,
      TextInputType? keyboard,
      bool secret = false,
    }) => TextField(
      key: ObjectKey(controller),
      controller: controller,
      enabled: !busy,
      keyboardType: keyboard,
      obscureText: secret,
      inputFormatters: formatter == null ? null : [formatter],
      onChanged: (_) {
        if (submitted || original != null) {
          edit(() {
            if (controller == pin) pinIssue = null;
          });
        }
      },
      decoration: InputDecoration(
        labelText: label,
        errorText: issue,
        errorMaxLines: 3,
        border: const OutlineInputBorder(),
      ),
    );
    final category = DropdownButtonFormField<int>(
      isExpanded: true,
      initialValue: widget.categories.any((c) => c.id == categoryId)
          ? categoryId
          : null,
      decoration: const InputDecoration(
        labelText: 'Expense Category',
        border: OutlineInputBorder(),
      ),
      items: [
        for (final item in widget.categories)
          DropdownMenuItem(
            value: item.id,
            child: Text(item.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: busy ? null : (id) => edit(() => categoryId = id!),
    );
    final date = InkWell(
      onTap: busy ? null : _pickWhen,
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Date and time',
          prefixIcon: Icon(Icons.calendar_today_outlined),
          border: OutlineInputBorder(),
        ),
        child: Text(
          '${local.formatShortDate(when)} · ${TimeOfDay.fromDateTime(when).format(context)}',
        ),
      ),
    );
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      titlePadding: const EdgeInsets.fromLTRB(22, 10, 12, 0),
      contentPadding: const EdgeInsets.fromLTRB(22, 12, 22, 8),
      actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      title: Row(
        children: [
          Icon(Icons.receipt_long_outlined, color: c.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              original == null ? 'Add Expense' : 'Fix Expense Details',
            ),
          ),
          IconButton(
            tooltip: 'Close',
            onPressed: busy ? null : close,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      content: SizedBox(
        width: 600,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 6),
          child: LayoutBuilder(
            builder: (_, box) {
              final stacked =
                  box.maxWidth <
                  MediaQuery.textScalerOf(context).scale(14) * 34;
              const gap = SizedBox(height: 16);
              Widget pair(Widget a, Widget b) => stacked
                  ? Column(children: [a, gap, b])
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: a),
                        const SizedBox(width: 14),
                        Expanded(child: b),
                      ],
                    );
              final ref = field('Reference No. (optional)', reference);
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (original != null) ...[
                    Text(
                      'Original · ${original.description} · ${original.categoryName} · ${standardMoney(original.amountCentavos)}',
                    ),
                    gap,
                  ],
                  pair(
                    field(
                      'Amount (₱)',
                      amount,
                      issue: amountError,
                      keyboard: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      formatter: GuidedInput.money,
                    ),
                    category,
                  ),
                  const SizedBox(height: 10),
                  const Text('Paid via'),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final m in PaymentMethod.values)
                        SizedBox(
                          width: stacked ? null : (box.maxWidth - 12) / 3,
                          child: Semantics(
                            selected: m == paymentMethod,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                foregroundColor: m == paymentMethod
                                    ? accent
                                    : c.onSurface,
                                backgroundColor: m == paymentMethod
                                    ? accent.withValues(alpha: .15)
                                    : null,
                                side: m == paymentMethod
                                    ? BorderSide(color: accent)
                                    : null,
                              ),
                              onPressed: busy
                                  ? null
                                  : () => edit(() => paymentMethod = m),
                              icon: Icon(
                                m == paymentMethod
                                    ? Icons.check
                                    : m == PaymentMethod.cash
                                    ? Icons.payments_outlined
                                    : Icons.account_balance_wallet_outlined,
                                size: 19,
                              ),
                              label: Text(m.label),
                            ),
                          ),
                        ),
                    ],
                  ),
                  gap,
                  if (paymentMethod != PaymentMethod.cash)
                    pair(
                      field(
                        '${paymentMethod.label} Reference (optional)',
                        gcashReference,
                        formatter: GuidedInput.reference,
                      ),
                      ref,
                    )
                  else
                    ref,
                  gap,
                  pair(
                    field(
                      'Description / Purpose',
                      description,
                      issue: descriptionError,
                    ),
                    date,
                  ),
                  gap,
                  field('Notes (optional)', notes),
                  if (original != null) ...[
                    gap,
                    Text(
                      'New amount: ${standardMoney(cents ?? 0)} · Difference: ${_difference()}',
                    ),
                    gap,
                    pair(
                      field('Reason for this fix', reason, issue: reasonError),
                      field(
                        'Owner PIN',
                        pin,
                        formatter: GuidedInput.pin,
                        keyboard: TextInputType.number,
                        secret: true,
                        issue: pinError,
                      ),
                    ),
                  ],
                  if (error.isNotEmpty)
                    Text(error, style: TextStyle(color: c.error)),
                ],
              );
            },
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: busy ? null : close,
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: busy ? null : _save,
          child: Text(
            busy
                ? 'Saving…'
                : original == null
                ? 'Save Expense'
                : 'Save Changes',
          ),
        ),
      ],
    );
  }
}
