import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/formatters/number_format.dart';
import '../../../models/customer.dart';
import '../../../repositories/payment_repository.dart';
import '../../../services/utang_aging.dart';
import '../../payments/presentation/payment_screen.dart';
import 'debt_badge.dart';
import 'utang_accounts_layout.dart';
import 'utang_export_screen.dart';

enum _Order { original, name, balance, oldest }

class TabletAccounts extends StatefulWidget {
  const TabletAccounts({
    super.key,
    required this.layout,
    required this.payments,
    required this.onSale,
  });
  final UtangAccountsLayout layout;
  final PaymentRepository payments;
  final ValueChanged<Customer> onSale;

  @override
  State<TabletAccounts> createState() => _TabletAccountsState();
}

class _TabletAccountsState extends State<TabletAccounts> {
  UtangAccountsLayout get data => widget.layout;
  bool hidden = false, owingOnly = false;
  _Order order = _Order.original;
  late Future<int?> payments;

  Timer? midnight;

  @override
  void initState() {
    super.initState();
    payments = _today();
    scheduleRefresh();
  }

  void scheduleRefresh() {
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day + 1);
    midnight = Timer(next.difference(now), () {
      data.onRetry();
      scheduleRefresh();
    });
  }

  @override
  void dispose() {
    midnight?.cancel();
    super.dispose();
  }

  Future<int?> _today() async {
    try {
      final source = data.all;
      await source;
      if (!mounted || source != data.all) return null;
      return await _postedPayments();
    } catch (_) {
      // The payment query may finish before the customer summary mounts.
      return null;
    }
  }

  Future<int> _postedPayments() async {
    final now = DateTime.now();
    final rows = await widget.payments.db.rawQuery(
      "SELECT COALESCE(SUM(amount_centavos),0) AS total FROM utang_payments WHERE status='POSTED' AND paid_at >= ? AND paid_at < ?",
      [
        for (final offset in [0, 1])
          DateTime(
            now.year,
            now.month,
            now.day + offset,
          ).toUtc().toIso8601String(),
      ],
    );
    return rows.single['total'] as int;
  }

  @override
  void didUpdateWidget(TabletAccounts oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.layout.all != data.all) payments = _today();
  }

  String money(int amount) => hidden ? '••••' : standardMoney(amount);

  Widget summary(
    List<Customer> customers,
    DateTime now,
    double width,
    double scale,
  ) {
    final owing = customers.where((c) => c.balanceCentavos > 0);
    final total = owing.fold<int>(0, (n, c) => n + c.balanceCentavos);
    int lateAmount = 0;
    bool complete = data.ages != null;
    for (final c in owing) {
      final account = data.ages?[c.id];
      if (account == null || account.balance != c.balanceCentavos) {
        complete = false;
        continue;
      }
      for (final charge in account.charges) {
        if ((charge.daysAt(now) ?? 0) >= 31) lateAmount += charge.balance;
      }
    }
    final columns = width >= 590 * scale
        ? 4
        : width >= 330 * scale
        ? 2
        : 1;
    Widget metric(int index, String title, String value, Color color) =>
        Container(
          width: (width - 16) / columns,
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            border: index % columns == 0
                ? null
                : const Border(left: BorderSide(color: Colors.white24)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(right: index == 0 ? 19 : 0),
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 5),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: index == 0 ? 24 : 21,
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          colors: [Color(0xff086743), Color(0xff003f30)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: Wrap(
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Tooltip(
              message: hidden ? 'Show amounts' : 'Hide amounts',
              child: InkWell(
                onTap: () => setState(() => hidden = !hidden),
                child: Stack(
                  children: [
                    metric(0, 'Outstanding UTANG', money(total), Colors.white),
                    Positioned(
                      right: 7,
                      top: 3,
                      child: Icon(
                        hidden
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            metric(
              1,
              'Customers with balance',
              '${owing.length}',
              Colors.white,
            ),
            FutureBuilder<int?>(
              future: payments,
              builder: (_, snap) =>
                  snap.connectionState == ConnectionState.done && !snap.hasData
                  ? SizedBox(
                      width: (width - 16) / columns,
                      child: TextButton(
                        onPressed: data.onRetry,
                        child: const Text(
                          'Retry payments',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    )
                  : metric(
                      2,
                      'Payments received today',
                      snap.connectionState == ConnectionState.done
                          ? money(snap.data!)
                          : '…',
                      const Color(0xffa4f6cc),
                    ),
            ),
            metric(
              3,
              'Unpaid for 31+ days',
              complete
                  ? money(lateAmount)
                  : data.ages == null && !data.ageError
                  ? '…'
                  : '—',
              const Color(0xffffcea1),
            ),
          ],
        ),
      ),
    );
  }

  Widget filters() {
    final band = data.ageFilter;
    final dated = band != null && band != DebtBand.settled;
    void select(bool owing, DebtBand? value) {
      setState(() => owingOnly = owing);
      data.onAgeFilter(value);
    }

    Widget chip(String label, bool active, VoidCallback tap) => ChoiceChip(
      label: Text(label),
      selected: active,
      padding: const EdgeInsets.symmetric(horizontal: 3),
      labelPadding: const EdgeInsets.symmetric(horizontal: 6),
      onSelected: (_) => tap(),
    );
    Widget menu<T>(
      String label,
      Map<T, String> items,
      T? current,
      ValueChanged<T> choose,
    ) => PopupMenuButton<T>(
      initialValue: current,
      onSelected: choose,
      itemBuilder: (_) => [
        for (final e in items.entries)
          CheckedPopupMenuItem(
            value: e.key,
            checked: current == e.key,
            child: Text(e.value),
          ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Center(
          widthFactor: 1,
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.expand_more, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
    const names = {
      _Order.original: 'Default',
      _Order.name: 'Name',
      _Order.balance: 'Highest balance',
      _Order.oldest: 'Longest unpaid',
    };
    return Wrap(
      spacing: 7,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        chip('All', !owingOnly && band == null, () => select(false, null)),
        chip(
          'With balance',
          owingOnly && band == null,
          () => select(true, null),
        ),
        chip(
          'Fully paid',
          band == DebtBand.settled,
          () => select(false, DebtBand.settled),
        ),
        menu<DebtBand>(
          dated ? band.label : 'Days unpaid',
          {
            for (final b in DebtBand.values)
              if (b != DebtBand.settled) b: b.label,
          },
          band,
          (v) => select(false, v),
        ),
        menu<_Order>(
          order == _Order.original ? 'Sort' : names[order]!,
          names,
          order,
          (v) => setState(() => order = v),
        ),
      ],
    );
  }

  Widget columns(
    Widget name,
    Widget days,
    Widget paid,
    Widget balance,
    Widget actions,
  ) => Row(
    children: [
      Expanded(flex: 37, child: name),
      Expanded(flex: 23, child: days),
      Expanded(flex: 18, child: paid),
      Expanded(flex: 22, child: balance),
      SizedBox(width: 48, child: actions),
    ],
  );

  Widget row(Customer c, UtangAge? age, DateTime now, bool wide) {
    final colors = Theme.of(context).colorScheme;
    String date(DateTime? value) => value == null
        ? 'None yet'
        : MaterialLocalizations.of(context)
                  .formatShortMonthDay(value.toLocal()) +
              (value.toLocal().year == now.year
                  ? ''
                  : ', ${value.toLocal().year}');
    final settled = c.balanceCentavos == 0;
    final days = age?.daysAt(now);
    final band = settled ? DebtBand.settled : DebtBand.fromDays(days);
    final badge = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!settled && age == null)
          Text(data.ageError || data.ages != null ? 'Unavailable' : 'Checking…')
        else
          DebtBadge(days == null ? band.label : DebtBand.duration(days), band),
        if (!hidden &&
            data.ageFilter != null &&
            age != null &&
            age.balance < c.balanceCentavos)
          Text(
            '${money(age.balance)} of total',
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
    final name = Row(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: colors.primaryContainer,
          foregroundColor: colors.onPrimaryContainer,
          child: Text(c.fullName.isEmpty ? '?' : c.fullName.characters.first),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                c.fullName,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                'Last UTANG ${date(c.lastUtangAt)}',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
      ],
    );
    final amount = Align(
      alignment: Alignment.centerRight,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          money(c.balanceCentavos),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: settled ? colors.primary : colors.onSurface,
          ),
        ),
      ),
    );
    final actions = PopupMenuButton<String>(
      tooltip: 'Actions for ${c.fullName}',
      onSelected: (value) async {
        if (value == 'open') return data.onOpen(c);
        if (value == 'sale') return widget.onSale(c);
        await showDialog<bool>(
          context: context,
          builder: (_) => Dialog(
            insetPadding: const EdgeInsets.all(16),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620, maxHeight: 620),
              child: PaymentScreen(customer: c, repository: widget.payments),
            ),
          ),
        );
        if (mounted) data.onRetry();
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'open', child: Text('View account')),
        if (!settled)
          const PopupMenuItem(value: 'payment', child: Text('Record Payment')),
        const PopupMenuItem(value: 'sale', child: Text('New UTANG Sale')),
      ],
    );
    return Material(
      color: colors.surface,
      child: InkWell(
        onTap: () => data.onOpen(c),
        child: Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          padding: const EdgeInsets.fromLTRB(12, 5, 0, 5),
          child: wide
              ? columns(
                  name,
                  badge,
                  Text(date(c.lastPaymentAt)),
                  amount,
                  actions,
                )
              : Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: name),
                        actions,
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 12, bottom: 6),
                      child: Row(
                        children: [
                          Expanded(child: badge),
                          Expanded(child: amount),
                        ],
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Last payment · ${date(c.lastPaymentAt)}'),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: LayoutBuilder(
      builder: (context, box) {
        final now = DateTime.now();
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final colors = Theme.of(context).colorScheme;
        final padding = box.maxWidth < 700 ? 12.0 : 20.0;
        final width = box.maxWidth - 2 * padding;
        final wide = width >= 550 * scale;
        final field = TextField(
          key: data.searchKey,
          controller: data.search,
          onChanged: data.onSearch,
          decoration: const InputDecoration(
            hintText: 'Search customers…',
            prefixIcon: Icon(Icons.search),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
            ),
          ),
        );
        final add = FilledButton.icon(
          onPressed: data.onAdd,
          icon: const Icon(Icons.add),
          label: const Text('Add Customer'),
        );
        Widget retry(String label) =>
            TextButton(onPressed: data.onRetry, child: Text(label));
        final top = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (data.export != null)
              Align(
                alignment: Alignment.centerRight,
                child: UtangExportCard(service: data.export!, compact: true),
              ),
            FutureBuilder<List<Customer>>(
              future: data.all,
              builder: (_, s) => s.hasError
                  ? retry('Could not load summary. Retry')
                  : s.hasData
                  ? summary(s.data!, now, width, scale)
                  : const LinearProgressIndicator(),
            ),
            const SizedBox(height: 12),
            if (width >= 450 * scale)
              Row(
                children: [
                  Expanded(child: field),
                  const SizedBox(width: 12),
                  add,
                ],
              )
            else ...[
              field,
              const SizedBox(height: 8),
              add,
            ],
            const SizedBox(height: 4),
            filters(),
            if (data.ageError) retry('Could not load days unpaid. Retry'),
            const SizedBox(height: 6),
            if (wide)
              Container(
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: .09),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(12),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(12, 10, 0, 10),
                child: DefaultTextStyle.merge(
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  child: columns(
                    const Text('Customer'),
                    const Text('Days unpaid'),
                    const Text('Last payment'),
                    const Text('Balance', textAlign: TextAlign.right),
                    const SizedBox.shrink(),
                  ),
                ),
              ),
          ],
        );
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: padding),
          child: FutureBuilder<List<Customer>>(
            future: data.customers,
            builder: (_, snapshot) {
              final matches = <int, UtangAge?>{};
              final list = <Customer>[];
              for (final c in snapshot.data ?? const <Customer>[]) {
                final account = data.ages?[c.id];
                if (account != null && account.balance == c.balanceCentavos)
                  matches[c.id] = account.matching(data.ageFilter, now);
                if (owingOnly && c.balanceCentavos <= 0) continue;
                if (data.ageFilter == DebtBand.settled
                    ? c.balanceCentavos != 0
                    : data.ageFilter != null && matches[c.id] == null)
                  continue;
                list.add(c);
              }
              int duration(Customer c) =>
                  matches[c.id]?.daysAt(now) ??
                  (c.balanceCentavos > 0 ? -1 : -2);
              if (order != _Order.original)
                list.sort((a, b) {
                  final diff = switch (order) {
                    _Order.balance => b.balanceCentavos.compareTo(
                      a.balanceCentavos,
                    ),
                    _Order.oldest => duration(b).compareTo(duration(a)),
                    _ => 0,
                  };
                  return diff != 0
                      ? diff
                      : a.fullName.toLowerCase().compareTo(
                          b.fullName.toLowerCase(),
                        );
                });
              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: top,
                    ),
                  ),
                  if (snapshot.hasError)
                    SliverToBoxAdapter(
                      child: retry('Could not load customers. Retry'),
                    )
                  else if (!snapshot.hasData ||
                      (data.ageFilter != null &&
                          data.ageFilter != DebtBand.settled &&
                          data.ages == null &&
                          !data.ageError))
                    const SliverToBoxAdapter(child: LinearProgressIndicator())
                  else if (list.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('No customers found.'),
                      ),
                    )
                  else
                    SliverList.builder(
                      itemCount: list.length,
                      itemBuilder: (_, i) =>
                          row(list[i], matches[list[i].id], now, wide),
                    ),
                ],
              );
            },
          ),
        );
      },
    ),
  );
}
