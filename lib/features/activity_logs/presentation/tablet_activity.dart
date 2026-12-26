part of 'activity_logs_screen.dart';

enum _Group {
  sales('Sales', Icons.receipt_long_outlined, 0xff6ce7ab, 0xff006c47),
  credit('UTANG', Icons.people_outline, 0xffffce70, 0xff8c5500),
  stock('Inventory', Icons.inventory_2_outlined, 0xffc8a6ff, 0xff6a3aa6),
  security('Security', Icons.shield_outlined, 0xff93d4ff, 0xff10568c),
  backup('Backup', Icons.cloud_done_outlined, 0xff67e5e4, 0xff006769),
  expenses(
    'Expenses',
    Icons.account_balance_wallet_outlined,
    0xffffafa3,
    0xffa33128,
  ),
  wallets('Wallets', Icons.phone_android, 0xff93b7ff, 0xff234ca8),
  other('Other', Icons.history, 0xffc3d3cc, 0xff40544b);

  const _Group(this.label, this.icon, this.light, this.dark);
  final String label;
  final IconData icon;
  final int light, dark;
  Color color(BuildContext context) =>
      Color(Theme.of(context).brightness == Brightness.dark ? light : dark);

  static _Group of(ActivityLog log) {
    final type = log.eventType;
    final entity = log.relatedEntityType;
    if (type.startsWith('EXPENSE') || entity == 'EXPENSE') return expenses;
    if (type.startsWith('BACKUP')) return backup;
    if (type.startsWith('AUTH') ||
        type.startsWith('STAFF') ||
        type.startsWith('SECURITY')) {
      return security;
    }
    if (type.contains('UTANG') ||
        entity == 'UTANG' ||
        entity == 'PAYMENT' ||
        type.startsWith('PAYMENT')) {
      return credit;
    }
    if (type.contains('SALE') || entity == 'CASH_SALE') return sales;
    if (type.contains('INVENTORY') ||
        type.startsWith('PRODUCT') ||
        type.startsWith('CONSIGNMENT') ||
        type.contains('STOCK')) {
      return stock;
    }
    if (type.startsWith('GCASH') || type.startsWith('MAYA')) return wallets;
    return other;
  }
}

class _Entry {
  _Entry(this.log) : group = _Group.of(log), date = log.createdAt.toLocal();
  final ActivityLog log;
  final _Group group;
  final DateTime date;
  late final String role = switch (log.actorRole) {
    'OWNER' => 'Owner',
    'STAFF' => 'Staff',
    null || 'SYSTEM' => 'System',
    final value => _eventLabel(value),
  };
  late final String actor = _actor();
  String _actor() {
    var name = log.actorName?.trim() ?? '';
    if (name == 'Not recorded') name = '';
    // Some older sign-ins only stored the account name in the description.
    if (name.isEmpty && log.eventType == 'AUTH_LOGIN' && role == 'Staff') {
      name =
          RegExp(r'^(.+) logged in$').firstMatch(log.description)?.group(1) ??
          '';
    }
    return name.isEmpty || name.toLowerCase() == role.toLowerCase()
        ? role
        : '$name · $role';
  }

  late final String description = _displayDescription(log.description);
  late final String action = switch (log.eventType) {
    'AUTH_LOGIN' => 'Signed in',
    'AUTH_LOGOUT' => 'Signed out',
    'BACKUP_CREATED' => 'Backup created',
    'BACKUP_RESTORED' => 'Backup restored',
    'SALES_CASH_SALE' => description.replaceFirst(
      RegExp(r' sale \S+ completed — '),
      ' sale · ',
    ),
    'EXPENSE_ADDED' => description.replaceFirst(
      RegExp(r'^EXP-\d+ added\. '),
      '',
    ),
    _ => description.isEmpty ? _eventLabel(log.eventType) : description,
  };
  late final String searchable =
      '$action $description $actor ${group.label} ${_eventLabel(log.eventType)}'
          .toLowerCase();
}

class _TabletActivity extends StatefulWidget {
  const _TabletActivity(this.repo, this.storeName);
  final ActivityLogRepository repo;
  final String? storeName;
  @override
  State<_TabletActivity> createState() => _TabletActivityState();
}

class _TabletActivityState extends State<_TabletActivity> {
  final _search = TextEditingController();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static const presets = ['Today', 'Yesterday', 'This Week', 'This Month'];
  late DateTime start = DateUtils.dateOnly(DateTime.now()), end = start;
  late Future<List<_Entry>> entries = _load();
  String period = 'Today', query = '', role = 'All roles';
  _Group? group;
  bool newest = true;

  Future<List<_Entry>> _load() async =>
      (await widget.repo.forDate(start, through: end)).map(_Entry.new).toList();
  Future<void> _refresh() async {
    setState(() => entries = _load());
    await entries;
  }

  Future<void> _select(String label) async {
    final today = DateUtils.dateOnly(DateTime.now());
    DateTime first = today, last = today;
    switch (label) {
      case 'Yesterday':
        first = last = DateUtils.addDaysToDate(today, -1);
      case 'This Week':
        first = DateUtils.addDaysToDate(today, 1 - today.weekday);
      case 'This Month':
        first = DateTime(today.year, today.month);
      case 'Single day':
        final picked = await showDatePicker(
          context: context,
          initialDate: start,
          firstDate: DateTime(1900),
          lastDate: today,
        );
        if (picked == null) return;
        first = last = picked;
      case 'Date range':
        final picked = await showDateRangePicker(
          context: context,
          initialDateRange: DateTimeRange(start: start, end: end),
          firstDate: DateTime(1900),
          lastDate: today,
        );
        if (picked == null) return;
        first = picked.start;
        last = picked.end;
    }
    if (!mounted) return;
    setState(() {
      period = presets.contains(label) ? label : 'Custom Date';
      start = first;
      end = last;
      entries = _load();
    });
  }

  Widget _badge(_Group group) {
    final color = group.color(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .15),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        group.label,
        style: TextStyle(
          color: color,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  void _details(_Entry e) {
    final local = MaterialLocalizations.of(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Activity Details'),
        content: SizedBox(
          width: 470,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _badge(e.group),
              const SizedBox(height: 14),
              Text(e.action, style: Theme.of(context).textTheme.titleLarge),
              if (e.action != e.description && e.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(e.description),
                ),
              const Divider(height: 26),
              for (final (label, value) in [
                ('Performed by', e.actor),
                (
                  'Date and time',
                  '${local.formatShortDate(e.date)} · ${TimeOfDay.fromDateTime(e.date).format(context)}',
                ),
                (
                  'Action',
                  switch (e.log.eventType) {
                    'AUTH_LOGIN' => 'Sign in',
                    'AUTH_LOGOUT' => 'Sign out',
                    'SALES_CASH_SALE' => 'Sale completed',
                    'INVENTORY_STOCK_IN' => 'Stock added',
                    'UTANG_PAYMENT' => 'UTANG payment',
                    'UTANG_CREATED' => 'New UTANG',
                    _ => _eventLabel(e.log.eventType),
                  },
                ),
                if (e.log.relatedEntityType != null)
                  ('Related record', _eventLabel(e.log.relatedEntityType!)),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 2, child: Text(label)),
                      Expanded(
                        flex: 3,
                        child: Text(
                          value,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _controls(bool compact) {
    final c = Theme.of(context).colorScheme;
    final accent = _Group.sales.color(context);
    Widget button(String label, VoidCallback press) => OutlinedButton(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        backgroundColor: label == period ? accent : c.surfaceContainerLow,
        foregroundColor: label == period
            ? (Theme.of(context).brightness == Brightness.dark
                  ? Colors.black
                  : Colors.white)
            : c.onSurface,
      ),
      onPressed: press,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!compact || label == 'Custom Date') ...[
            Icon(
              label == 'Yesterday'
                  ? Icons.history
                  : Icons.calendar_today_outlined,
              size: 17,
            ),
            const SizedBox(width: 8),
          ],
          Text(label),
        ],
      ),
    );
    Widget filter(
      String label,
      List<String> choices,
      ValueChanged<String> select,
    ) => PopupMenuButton<String>(
      onSelected: select,
      itemBuilder: (_) => [
        for (final name in choices)
          CheckedPopupMenuItem(
            value: name,
            checked: name == label,
            child: Text(name),
          ),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: c.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: c.outlineVariant),
        ),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            const Icon(Icons.expand_more),
          ],
        ),
      ),
    );
    final filters = Row(
      children: [
        Expanded(
          flex: 6,
          child: filter(
            group?.label ?? 'All categories',
            ['All categories', for (final g in _Group.values) g.label],
            (v) => setState(
              () =>
                  group = _Group.values.where((g) => g.label == v).firstOrNull,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 5,
          child: filter(role, [
            'All roles',
            'Owner',
            'Staff',
            'System',
          ], (v) => setState(() => role = v)),
        ),
      ],
    );
    final search = AppSearchField(
      controller: _search,
      hintText: 'Search actions, products or people',
      onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          alignment: WrapAlignment.spaceBetween,
          children: [
            for (final name in presets) button(name, () => _select(name)),
            MenuAnchor(
              builder: (_, controller, child) => button(
                'Custom Date',
                () =>
                    controller.isOpen ? controller.close() : controller.open(),
              ),
              menuChildren: [
                for (final v in ['Single day', 'Date range'])
                  MenuItemButton(onPressed: () => _select(v), child: Text(v)),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (compact) ...[
          search,
          const SizedBox(height: 8),
          filters,
        ] else
          Row(
            children: [
              Expanded(child: search),
              const SizedBox(width: 12),
              Expanded(child: filters),
            ],
          ),
      ],
    );
  }

  Widget _row(_Entry? e, bool compact) {
    final c = Theme.of(context).colorScheme;
    final heading = e == null;
    final time = Text(
      heading ? 'Time' : TimeOfDay.fromDateTime(e.date).format(context),
    );
    final category = heading ? const Text('Category') : _badge(e.group);
    final actor = heading
        ? const Text('Performed by')
        : Text(e.actor, maxLines: 2, overflow: TextOverflow.ellipsis);
    final action = heading
        ? const Text('Activity')
        : Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  color: e.group.color(context).withValues(alpha: .12),
                ),
                child: Icon(
                  e.group.icon,
                  size: 19,
                  color: e.group.color(context),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  e.action,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          );
    return InkWell(
      onTap: heading ? null : () => _details(e),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        constraints: BoxConstraints(minHeight: heading ? 36 : 48),
        decoration: BoxDecoration(
          color: heading ? c.surfaceContainerHigh : null,
          border: Border(bottom: BorderSide(color: c.outlineVariant)),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(
            color: heading ? c.onSurfaceVariant : c.onSurface,
            fontWeight: heading ? FontWeight.w600 : FontWeight.w400,
          ),
          child: Row(
            children: [
              if (compact)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      action,
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 12,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [time, category, actor],
                      ),
                    ],
                  ),
                )
              else ...[
                Expanded(flex: 14, child: time),
                Expanded(
                  flex: 42,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: action,
                  ),
                ),
                Expanded(
                  flex: 20,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: category,
                  ),
                ),
                Expanded(
                  flex: 22,
                  child: Row(
                    children: [
                      if (!heading) ...[
                        const Icon(Icons.person_outline, size: 19),
                        const SizedBox(width: 6),
                      ],
                      Expanded(child: actor),
                    ],
                  ),
                ),
              ],
              SizedBox(
                width: 20,
                child: heading
                    ? null
                    : const Icon(Icons.chevron_right, size: 20),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 52,
        title: const Text('Activity Log'),
        actions: [
          if (widget.storeName != null)
            Padding(
              padding: const EdgeInsets.only(right: 18),
              child: Row(
                children: [
                  Icon(
                    Icons.storefront_outlined,
                    color: _Group.sales.color(context),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * .3,
                    ),
                    child: Text(
                      widget.storeName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (_, box) {
            final width =
                (box.maxWidth - 32) *
                14 /
                MediaQuery.textScalerOf(context).scale(14);
            final compact = width < 640;
            return FutureBuilder<List<_Entry>>(
              future: entries,
              builder: (_, s) {
                final ready =
                    s.connectionState == ConnectionState.done && !s.hasError;
                final matches = ready
                    ? s.data!
                          .where(
                            (e) =>
                                (group == null || group == e.group) &&
                                (role == 'All roles' || role == e.role) &&
                                (query.isEmpty || e.searchable.contains(query)),
                          )
                          .toList()
                    : <_Entry>[];
                final rows = newest ? matches : matches.reversed.toList();
                final dates = start == end
                    ? local.formatFullDate(start)
                    : '${local.formatShortDate(start)} – ${local.formatShortDate(end)}';
                return RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: rows.length + 1,
                    itemBuilder: (_, i) {
                      if (i == 0) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _controls(width < 720),
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 12,
                              children: [
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 10,
                                  children: [
                                    Icon(
                                      Icons.calendar_month_outlined,
                                      color: _Group.sales.color(context),
                                      size: 20,
                                    ),
                                    Text(
                                      dates,
                                      style: theme.textTheme.titleMedium,
                                    ),
                                    if (ready)
                                      Text(
                                        rows.length == 1
                                            ? '1 activity'
                                            : '${rows.length} activities',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                  ],
                                ),
                                TextButton.icon(
                                  onPressed: () =>
                                      setState(() => newest = !newest),
                                  icon: Icon(
                                    newest
                                        ? Icons.arrow_downward
                                        : Icons.arrow_upward,
                                    size: 18,
                                  ),
                                  label: Text(
                                    newest ? 'Newest first' : 'Oldest first',
                                  ),
                                ),
                              ],
                            ),
                            if (s.hasError)
                              TextButton(
                                onPressed: _refresh,
                                child: const Text(
                                  'Could not load activity. Retry',
                                ),
                              )
                            else if (!ready)
                              const LinearProgressIndicator()
                            else if (rows.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(30),
                                child: Text(
                                  s.data!.isEmpty
                                      ? 'No activity recorded for this period.'
                                      : 'No matching activity.',
                                  textAlign: TextAlign.center,
                                ),
                              )
                            else if (!compact)
                              _row(null, false),
                          ],
                        );
                      }
                      final e = rows[i - 1];
                      if (start != end &&
                          (i == 1 ||
                              !DateUtils.isSameDay(e.date, rows[i - 2].date))) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(10),
                              child: Text(
                                local.formatMediumDate(e.date),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: _Group.sales.color(context),
                                ),
                              ),
                            ),
                            _row(e, compact),
                          ],
                        );
                      }
                      return _row(e, compact);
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
