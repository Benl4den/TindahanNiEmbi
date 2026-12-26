part of 'daily_sales_screen.dart';

extension _TabletHistory on _DailySalesScreenState {
  void choosePeriod(String label, DateTime start, [DateTime? end]) {
    preset = label;
    through = DateUtils.isSameDay(start, end) ? null : end;
    load(start);
  }

  Future<void> custom(bool range) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final first = DateTime(1900);
    if (range) {
      final result = await showDateRangePicker(
        context: context,
        firstDate: first,
        lastDate: today,
        initialDateRange: DateTimeRange(start: day, end: through ?? day),
      );
      if (mounted && result != null) {
        choosePeriod('Custom Date', result.start, result.end);
      }
    } else {
      final result = await showDatePicker(
        context: context,
        firstDate: first,
        lastDate: today,
        initialDate: day,
      );
      if (mounted && result != null) choosePeriod('Custom Date', result);
    }
  }

  Widget ledger(
    List<SoldLine> periodLines,
    List<SalesGroup> groups,
    SalesGroup summary,
    int products,
    int receipts,
    DateTime today,
  ) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final accent = dark ? const Color(0xff50e99e) : const Color(0xff006c47);
    final colors = {
      'Cash': accent,
      'GCash': dark ? const Color(0xff72bcff) : const Color(0xff005eb0),
      'Maya': dark ? const Color(0xffc4a1ff) : const Color(0xff6931ae),
      'UTANG': dark ? const Color(0xffffc451) : const Color(0xff8e5000),
    };
    final local = MaterialLocalizations.of(context);
    final yesterday = DateUtils.addDaysToDate(today, -1);
    final periods = {
      'Today': today,
      'Yesterday': yesterday,
      'This Week': DateUtils.addDaysToDate(today, 1 - today.weekday),
      'This Month': DateTime(today.year, today.month),
    };
    final active =
        preset ??
        (day == today
            ? 'Today'
            : day == yesterday
            ? 'Yesterday'
            : 'Custom Date');
    final totals = <String, int>{};
    for (final l in periodLines) {
      if ((l.sale.status != "POSTED") != cancelled) continue;
      totals[l.method] = (totals[l.method] ?? 0) + l.amount;
    }
    final metrics = {
      cancelled
          ? 'Excluded amount'
          : query.trim().isEmpty && method == 'All'
          ? 'Total Sales'
          : 'Matching sales': standardMoney(
        summary.total,
      ),
      if (owner && !cancelled) 'Est. gross profit': profit(summary),
      'Transactions': '$receipts',
      'Unique Products': '$products',
    };
    final tab = cancelled
        ? 'Cancelled'
        : transactions
        ? 'Transactions'
        : 'Products Sold';
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final width = MediaQuery.sizeOf(context).width / scale;
    final compact = width < 800;
    const bold = TextStyle(fontWeight: FontWeight.w700);
    BoxDecoration panel({Color? tint}) => BoxDecoration(
      color: tint ?? c.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: c.outlineVariant),
    );
    Widget dateButton(String name, VoidCallback? action) => OutlinedButton(
      style: OutlinedButton.styleFrom(
        backgroundColor: active == name ? accent : c.surfaceContainerLow,
        foregroundColor: active == name
            ? (dark ? Colors.black : Colors.white)
            : c.onSurface,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: action,
      child: name == 'Custom Date'
          ? const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.calendar_today_outlined, size: 17),
                SizedBox(width: 8),
                Text('Custom Date'),
              ],
            )
          : Text(name),
    );
    Widget tiles(List<Widget> children) => LayoutBuilder(
      builder: (_, box) {
        final count = compact ? 2 : children.length;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final child in children)
              SizedBox(width: (box.maxWidth + 8) / count - 8, child: child),
          ],
        );
      },
    );
    Widget payment(String name, {bool breakdown = false}) {
      final color = colors[name] ?? c.primary;
      final selected = breakdown && method == name;
      return Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: selected ? Border.all(color: color) : null,
            color: breakdown && !selected
                ? Colors.transparent
                : color.withValues(alpha: .13),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: () => refresh(() => method = method == name ? 'All' : name),
            child: Container(
              alignment: Alignment.center,
              constraints: BoxConstraints(minHeight: breakdown ? 44 : 32),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                children: [
                  Icon(Icons.circle, size: 10, color: color),
                  Text(
                    name,
                    style: bold.copyWith(
                      color: breakdown ? c.onSurface : color,
                    ),
                  ),
                  if (breakdown)
                    Text(standardMoney(totals[name] ?? 0), style: bold),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget menu(
      String label,
      List<String> values,
      ValueChanged<String> change,
    ) => PopupMenuButton<String>(
      onSelected: change,
      itemBuilder: (_) => [
        for (final v in values) PopupMenuItem(value: v, child: Text(v)),
      ],
      child: Container(
        decoration: panel(),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label),
            const SizedBox(width: 12),
            const Icon(Icons.expand_more),
          ],
        ),
      ),
    );
    final field = TextField(
      key: const ValueKey('dailySearch'),
      controller: search,
      onChanged: (v) => refresh(() => query = v),
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          vertical: 12,
          horizontal: 12,
        ),
        prefixIcon: const Icon(Icons.search),
        hintText: transactions
            ? 'Search product or receipt'
            : 'Search products',
        suffixIcon: query.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  search.clear();
                  refresh(() => query = '');
                },
              ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
    final filters = Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        menu(method == 'All' ? 'All payments' : method, [
          'All',
          ...colors.keys,
        ], (v) => refresh(() => method = v)),
        if (!transactions)
          menu('Sort by $sort', [
            'Sales',
            'Quantity',
            'Name',
            if (owner) 'Profit',
          ], (v) => refresh(() => sort = v)),
      ],
    );
    Widget row([SalesGroup? g]) {
      final header = g == null;
      final names =
          g?.lines
              .take(2)
              .map((l) {
                if (l.unit.toLowerCase() == 'piece') {
                  return l.qty == 1 ? l.name : '${l.name} ×${l.qty}';
                }
                return '${l.name} · ${l.qty} ${l.unit}';
              })
              .join(', ') ??
          '';
      final customer = g?.sale.customerName;
      final items = header
          ? 'Items'
          : '$names${g.lines.length > 2 ? " +${g.lines.length - 2} more" : ""}';
      final amount = header ? 'Total' : standardMoney(g.total);
      final amountText = Text(
        amount,
        textAlign: TextAlign.end,
        style: bold.copyWith(
          color: cancelled && !header ? c.error : c.onSurface,
        ),
      );
      final description = Text(
        transactions ? items : g?.name ?? 'Product',
        style: TextStyle(color: c.onSurface),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
      final info = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          description,
          if (transactions && customer != null)
            Text(customer, style: theme.textTheme.bodySmall),
        ],
      );
      final methodCell = header
          ? const Text('Payment')
          : payment(g.lines.first.method);
      return InkWell(
        onTap: header ? null : () => transactions ? open(g.sale) : breakdown(g),
        child: Container(
          constraints: BoxConstraints(minHeight: header ? 36 : 48),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.outlineVariant)),
          ),
          child: DefaultTextStyle.merge(
            style: header ? bold : null,
            child: width < 535 && !header
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      info,
                      Wrap(
                        spacing: 14,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (transactions) ...[
                            Text(time(g.sale)),
                            SizedBox(width: 110 * scale, child: methodCell),
                          ] else ...[
                            Text(g.quantity),
                            if (owner) Text('Profit ${profit(g)}'),
                          ],
                          amountText,
                        ],
                      ),
                    ],
                  )
                : Row(
                    children: [
                      if (transactions)
                        Expanded(
                          flex: 18,
                          child: Text(header ? 'Time' : time(g.sale)),
                        ),
                      Expanded(flex: 40, child: info),
                      if (transactions)
                        Expanded(
                          flex: 19,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: 106 * scale,
                              ),
                              child: methodCell,
                            ),
                          ),
                        )
                      else ...[
                        Expanded(
                          flex: 22,
                          child: Text(g?.quantity ?? 'Quantity'),
                        ),
                        if (owner)
                          Expanded(
                            flex: 22,
                            child: Text(
                              header ? 'Est. profit' : profit(g),
                              textAlign: TextAlign.end,
                            ),
                          ),
                      ],
                      Expanded(flex: 23, child: amountText),
                      SizedBox(
                        width: 28,
                        child: header
                            ? null
                            : const Icon(Icons.chevron_right, size: 20),
                      ),
                    ],
                  ),
          ),
        ),
      );
    }

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final e in periods.entries)
                  dateButton(
                    e.key,
                    () => choosePeriod(
                      e.key,
                      e.value,
                      e.key.startsWith('This') ? today : null,
                    ),
                  ),
                MenuAnchor(
                  builder: (_, controller, child) => dateButton(
                    'Custom Date',
                    () => controller.isOpen
                        ? controller.close()
                        : controller.open(),
                  ),
                  menuChildren: [
                    MenuItemButton(
                      onPressed: () => custom(false),
                      child: const Text('Single day'),
                    ),
                    MenuItemButton(
                      onPressed: () => custom(true),
                      child: const Text('Date range'),
                    ),
                  ],
                ),
              ],
            ),
            Text(
              [day, ?through].map(local.formatShortDate).join(' – '),
              style: bold.copyWith(color: accent),
            ),
          ],
        ),
        const SizedBox(height: 8),
        tiles([
          for (final e in metrics.entries)
            Container(
              decoration: panel(),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.key),
                  Text(
                    e.value,
                    style: bold.copyWith(
                      fontSize: 22,
                      color: e.key == metrics.keys.first
                          ? (cancelled ? c.error : accent)
                          : c.onSurface,
                    ),
                  ),
                ],
              ),
            ),
        ]),
        const SizedBox(height: 8),
        Container(
          decoration: panel(),
          child: tiles([
            for (final name in colors.keys) payment(name, breakdown: true),
          ]),
        ),
        Wrap(
          children: [
            for (final name in ['Transactions', 'Products Sold', 'Cancelled'])
              Semantics(
                selected: tab == name,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 3,
                        color: tab == name ? accent : Colors.transparent,
                      ),
                    ),
                  ),
                  child: TextButton(
                    onPressed: () => refresh(() {
                      transactions = name != 'Products Sold';
                      cancelled = name == 'Cancelled';
                      search.clear();
                      query = '';
                    }),
                    child: Text(
                      name,
                      style: bold.copyWith(
                        color: tab == name ? accent : c.onSurfaceVariant,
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
          const SizedBox(height: 6),
          filters,
        ] else
          Row(
            children: [
              Expanded(child: field),
              const SizedBox(width: 12),
              filters,
            ],
          ),
        if (groups.isEmpty)
          Padding(
            padding: const EdgeInsets.all(28),
            child: Text(
              cancelled
                  ? 'No cancelled sales found.'
                  : method != 'All' || query.isNotEmpty
                  ? 'No matching sales.'
                  : 'No sales recorded for this period.',
              textAlign: TextAlign.center,
            ),
          )
        else if (width >= 535)
          row(),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 52,
        title: const Text('Sales History'),
        actions: [
          if (owner)
            TextButton.icon(
              onPressed: sharing || groups.isEmpty
                  ? null
                  : () => export(groups, summary),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Share PDF'),
            ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
        itemCount: groups.length + 1,
        itemBuilder: (_, index) {
          if (index == 0) return header;
          final g = groups[index - 1];
          final date = g.sale.occurredAt.toLocal();
          if (transactions &&
              through != null &&
              (index == 1 ||
                  !DateUtils.isSameDay(
                    date,
                    groups[index - 2].sale.occurredAt.toLocal(),
                  ))) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: c.surfaceContainerHigh,
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    local.formatMediumDate(date),
                    style: bold.copyWith(color: accent),
                  ),
                ),
                row(g),
              ],
            );
          }
          return row(g);
        },
      ),
    );
  }
}
