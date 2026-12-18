import 'package:flutter/material.dart';

import '../../../models/customer.dart';
import '../../../services/utang_aging.dart';
import '../../../core/formatters/number_format.dart';
import '../../../services/utang_export_service.dart';
import 'utang_export_screen.dart';

class UtangAccountsLayout extends StatelessWidget {
  const UtangAccountsLayout({
    super.key,
    required this.all,
    required this.customers,
    required this.search,
    required this.onSearch,
    required this.onAdd,
    required this.onOpen,
    required this.onRetry,
    required this.phone,
    this.ages,
    this.ageError = false,
    this.export,
  });
  final Future<List<Customer>> all, customers;
  final TextEditingController search;
  final ValueChanged<String> onSearch;
  final VoidCallback onAdd, onRetry;
  final ValueChanged<Customer> onOpen;
  final bool phone;
  final Map<int, UtangAge>? ages;
  final bool ageError;
  final UtangExportService? export;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final debt = dark ? const Color(0xffffb547) : const Color(0xff965000);
    final green = dark ? const Color(0xff62d9a4) : const Color(0xff176640);
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    String date(DateTime? value) => value == null
        ? '—'
        : MaterialLocalizations.of(context).formatMediumDate(value.toLocal());
    Widget metric(
      String label,
      String value,
      Color ink, {
      bool large = false,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: TextStyle(
            color: ink,
            fontWeight: FontWeight.w700,
            fontSize: large ? 28 : 23,
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        final wide = !phone && box.maxWidth >= 650 * scale;
        final padding = phone ? 12.0 : 20.0;
        final top = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (export != null)
              Align(
                alignment: Alignment.centerRight,
                child: UtangExportCard(service: export!, compact: true),
              ),
            FutureBuilder<List<Customer>>(
              future: all,
              builder: (context, snapshot) {
                if (snapshot.hasError)
                  return TextButton(
                    onPressed: onRetry,
                    child: const Text('Could not load summary. Retry'),
                  );
                if (!snapshot.hasData) return const LinearProgressIndicator();
                final list = snapshot.data!;
                final owing = list.where((c) => c.balanceCentavos > 0).toList();
                final total = owing.fold<int>(
                  0,
                  (n, c) => n + c.balanceCentavos,
                );
                final recent = list
                    .where(
                      (c) =>
                          c.lastPaymentAt?.isAfter(
                            DateTime.now().subtract(const Duration(days: 7)),
                          ) ??
                          false,
                    )
                    .length;
                final balance = metric(
                  'Outstanding UTANG',
                  standardMoney(total),
                  debt,
                  large: true,
                );
                final counts = [
                  metric(
                    'Customers with balance',
                    '${owing.length}',
                    colors.onSurface,
                  ),
                  metric('Paid in last 7 days', '$recent', green),
                ];
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: dark ? .12 : .06),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: .18),
                    ),
                  ),
                  child: wide
                      ? Row(
                          children: [
                            Expanded(flex: 2, child: balance),
                            for (final count in counts) ...[
                              const SizedBox(width: 20),
                              Expanded(child: count),
                            ],
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            balance,
                            const Divider(height: 24),
                            Wrap(spacing: 24, runSpacing: 12, children: counts),
                          ],
                        ),
                );
              },
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final field = TextField(
                  controller: search,
                  onChanged: onSearch,
                  decoration: const InputDecoration(
                    hintText: 'Search customers…',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(12)),
                    ),
                  ),
                );
                final add = FilledButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add),
                  label: const Text('Add Customer'),
                );
                return constraints.maxWidth >= 620 * scale
                    ? Row(
                        children: [
                          Expanded(child: field),
                          const SizedBox(width: 12),
                          add,
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              Text(
                                'Customers',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              add,
                            ],
                          ),
                          const SizedBox(height: 8),
                          field,
                        ],
                      );
              },
            ),
            const SizedBox(height: 14),
            if (wide)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    const Expanded(flex: 3, child: Text('Customer')),
                    const Expanded(flex: 2, child: Text('Last UTANG')),
                    const Expanded(flex: 2, child: Text('Last payment')),
                    const Expanded(
                      flex: 2,
                      child: Text('Balance', textAlign: TextAlign.right),
                    ),
                    const SizedBox(width: 28),
                  ],
                ),
              ),
          ],
        );
        String ageLabel(Customer c) {
          if (c.balanceCentavos == 0) return 'Settled';
          if (ageError) return 'Age unavailable';
          if (ages == null) return 'Checking age…';
          final age = ages![c.id];
          if (age == null || age.balance != c.balanceCentavos) {
            return 'Age unavailable';
          }
          final days = age.daysAt(DateTime.now());
          if (days == null) {
            return 'Age unknown · Recorded ${date(age.recordedAt)}';
          }
          final status = switch (days) {
            <= 7 => 'Recent',
            <= 30 => 'Follow up',
            <= 60 => 'Long outstanding',
            _ => 'Needs attention',
          };
          final duration = days == 1 ? '1 day' : '$days days';
          return 'Oldest unpaid · $duration · $status';
        }

        Widget customerTile(Customer c) {
          final identity = Row(
            children: [
              CircleAvatar(
                backgroundColor: colors.primary.withValues(alpha: .12),
                child: Text(
                  c.fullName.isEmpty ? '?' : c.fullName.characters.first,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (c.balanceCentavos >= 0)
                      Text(ageLabel(c), style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          );
          final amount = Text(
            standardMoney(c.balanceCentavos),
            textAlign: TextAlign.right,
            style: TextStyle(
              color: c.balanceCentavos > 0 ? debt : colors.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          );
          return Material(
            color: colors.surfaceContainerLow,
            child: InkWell(
              onTap: () => onOpen(c),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: wide
                    ? Row(
                        children: [
                          Expanded(flex: 3, child: identity),
                          Expanded(flex: 2, child: Text(date(c.lastUtangAt))),
                          Expanded(flex: 2, child: Text(date(c.lastPaymentAt))),
                          Expanded(flex: 2, child: amount),
                          const SizedBox(width: 8),
                          const Icon(Icons.chevron_right, size: 20),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: identity),
                              const Icon(Icons.chevron_right, size: 20),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: amount,
                          ),
                          if (c.lastUtangAt != null ||
                              c.lastPaymentAt != null) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              children: [
                                if (c.lastUtangAt != null)
                                  Text(
                                    'Last UTANG · ${date(c.lastUtangAt)}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                if (c.lastPaymentAt != null)
                                  Text(
                                    'Last payment · ${date(c.lastPaymentAt)}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
              ),
            ),
          );
        }

        Widget records(bool scroll) => FutureBuilder<List<Customer>>(
          future: customers,
          builder: (context, snapshot) {
            if (snapshot.hasError)
              return TextButton(
                onPressed: onRetry,
                child: const Text('Could not load customers. Retry'),
              );
            if (!snapshot.hasData)
              return const Center(child: CircularProgressIndicator());
            if (snapshot.data!.isEmpty)
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No customers found.'),
              );
            final list = snapshot.data!;
            return ListView.builder(
              physics: scroll ? null : const NeverScrollableScrollPhysics(),
              itemCount: list.length,
              itemBuilder: (context, index) => Column(
                children: [
                  customerTile(list[index]),
                  if (index + 1 < list.length)
                    Divider(height: 1, color: colors.outlineVariant),
                ],
              ),
            );
          },
        );
        // Short windows and enlarged text keep every control reachable by scrolling.
        final fixedTop = wide && box.maxHeight >= 540 * scale;
        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.all(padding),
            child: fixedTop
                ? Column(
                    children: [
                      top,
                      Expanded(child: records(true)),
                    ],
                  )
                : FutureBuilder<List<Customer>>(
                    future: customers,
                    builder: (context, snapshot) {
                      final slivers = <Widget>[SliverToBoxAdapter(child: top)];
                      if (snapshot.hasError) {
                        slivers.add(
                          SliverToBoxAdapter(
                            child: TextButton(
                              onPressed: onRetry,
                              child: const Text(
                                'Could not load customers. Retry',
                              ),
                            ),
                          ),
                        );
                      } else if (!snapshot.hasData) {
                        slivers.add(
                          const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.all(24),
                              child: Center(child: CircularProgressIndicator()),
                            ),
                          ),
                        );
                      } else if (snapshot.data!.isEmpty) {
                        slivers.add(
                          const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.all(24),
                              child: Text('No customers found.'),
                            ),
                          ),
                        );
                      } else {
                        final list = snapshot.data!;
                        slivers.add(
                          SliverList(
                            delegate: SliverChildBuilderDelegate((
                              context,
                              index,
                            ) {
                              return Column(
                                children: [
                                  customerTile(list[index]),
                                  if (index + 1 < list.length)
                                    Divider(
                                      height: 1,
                                      color: colors.outlineVariant,
                                    ),
                                ],
                              );
                            }, childCount: list.length),
                          ),
                        );
                      }
                      return CustomScrollView(slivers: slivers);
                    },
                  ),
          ),
        );
      },
    );
  }
}
