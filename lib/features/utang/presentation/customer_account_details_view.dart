import 'debt_badge.dart';
import '../../../services/utang_aging.dart';
import 'package:flutter/material.dart';

import '../../../core/formatters/display_labels.dart';
import '../../../core/formatters/record_reference.dart';
import '../../../core/formatters/number_format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/customer.dart';
import '../../customers/presentation/customer_layout.dart';

/// Presentation only: all balances come from the existing customer ledger.
class CustomerAccountDetailsView extends StatelessWidget {
  const CustomerAccountDetailsView({
    super.key,
    required this.details,
    required this.currentBalanceCentavos,
    required this.outstandingCount,
    this.debtBreakdown,
    required this.filter,
    required this.onFilterChanged,
    required this.onEditProfile,
    required this.onRecordPayment,
    required this.onNewUtang,
    this.onAddExisting,
    required this.onViewEntry,
  });

  final CustomerDetails details;
  final int currentBalanceCentavos;
  final int outstandingCount;
  final DebtBreakdown? debtBreakdown;
  final String filter;
  final ValueChanged<String> onFilterChanged;
  final VoidCallback onEditProfile, onRecordPayment, onNewUtang;
  final VoidCallback? onAddExisting;
  final ValueChanged<CustomerLedgerEntry> onViewEntry;

  static const filters = ['All', 'UTANG', 'Payments', 'Products on UTANG'];

  @override
  Widget build(BuildContext context) {
    final phone = isCustomerPhone(context);
    final entries = details.ledger.where((e) {
      if (filter == 'All') return true;
      if (filter == 'UTANG') return e.type.startsWith('UTANG');
      return filter == 'Payments' && e.type.startsWith('PAYMENT');
    }).toList();
    final breakdown = debtBreakdown ?? DebtBreakdown(details);
    final balances = _balancesAfter(details.ledger);
    final groups = <String, List<CustomerLedgerEntry>>{};
    for (final entry in entries) {
      final day = entry.occurredAt.toLocal();
      groups
          .putIfAbsent('${day.year}-${day.month}-${day.day}', () => [])
          .add(entry);
    }
    return SafeArea(
      top: false,
      bottom: !phone,
      child: LayoutBuilder(builder: (context, space) {
        final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, double.infinity);
        if (!phone && space.maxWidth >= 720 * scale && space.maxHeight >= 420 * scale) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(24, 10, 24, 12),
            child: Column(
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: space.maxHeight * .32),
                  child: SingleChildScrollView(primary: false, child: _profile(context)),
                ),
                const SizedBox(height: 6),
                Expanded(child: _tabletColumns(context, groups, balances, breakdown)),
              ],
            ),
          );
        }
        return _stackedAccount(context, phone, groups, balances, breakdown);
      }),
    );
  }

  Widget _stackedAccount(
    BuildContext context,
    bool phone,
    Map<String, List<CustomerLedgerEntry>> groups,
    Map<int, int> balances,
    DebtBreakdown breakdown,
  ) => ListView(
      padding: phone
          ? EdgeInsets.fromLTRB(
              12,
              10,
              12,
              MediaQuery.paddingOf(context).bottom + 16,
            )
          : EdgeInsets.fromLTRB(
              MediaQuery.sizeOf(context).width < 600 ? 16 : 24,
              20,
              MediaQuery.sizeOf(context).width < 600 ? 16 : 24,
              32,
            ),
      children: [
        _profile(context),
        SizedBox(height: phone ? 10 : 20),
        _balanceCard(context, breakdown),
        SizedBox(height: phone ? 10 : 20),
        if (!phone) Text('Account History', style: Theme.of(context).textTheme.titleLarge),
        Wrap(
          spacing: phone ? 6 : 10,
          runSpacing: phone ? 0 : 8,
          children: filters.map((value) {
            final selected = value == filter;
            return ChoiceChip(
              label: Text(value),
              avatar: selected && value == 'All'
                  ? Icon(
                      Icons.check,
                      size: 18,
                      color: Theme.of(context).colorScheme.onPrimary,
                    )
                  : null,
              selected: selected,
              onSelected: (_) => onFilterChanged(value),
              labelStyle: TextStyle(
                fontSize: phone ? 12 : null,
                fontWeight: FontWeight.w600,
                color: selected
                    ? Theme.of(context).colorScheme.onPrimary
                    : null,
              ),
              selectedColor: Theme.of(context).colorScheme.primary,
              side: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              padding: phone
                  ? const EdgeInsets.symmetric(horizontal: 4, vertical: 4)
                  : const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            );
          }).toList(),
        ),
        SizedBox(height: phone ? 8 : 18),
        if (filter == 'Products on UTANG')
          if (details.products.isEmpty)
            _empty(context, 'No products on UTANG yet.')
          else
            ...details.products.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _surface(
                  context,
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final identity = Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _icon(context, Icons.shopping_bag_outlined),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.name,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  Text(
                                    '${item.quantity} ${item.option} • ${_dateTime(context, item.occurredAt.toLocal())}',
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                        final amount = Text(
                          standardMoney(item.lineTotalCentavos),
                          style: Theme.of(context).textTheme.titleMedium,
                        );
                        return box.maxWidth >= 560 * MediaQuery.textScalerOf(context).scale(14) / 14
                            ? Row(
                                children: [
                                  Expanded(child: identity),
                                  const SizedBox(width: 12),
                                  Flexible(child: amount),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  identity,
                                  const SizedBox(height: 8),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: amount,
                                  ),
                                ],
                              );
                      },
                    ),
                  ),
                ),
              ),
            )
        else if (groups.isEmpty)
          _empty(context, 'No transactions in this view yet.')
        else
          ...groups.values.map(
            (group) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _historyCard(context, group, balances, breakdown),
            ),
          ),
      ],
    );
  Widget _tabletColumns(
    BuildContext context,
    Map<String, List<CustomerLedgerEntry>> groups,
    Map<int, int> balances,
    DebtBreakdown breakdown,
  ) => LayoutBuilder(
    builder: (context, box) {
      final historyEntries = <Widget>[];
      if (filter == 'Products on UTANG') {
        if (details.products.isEmpty) {
          historyEntries.add(_empty(context, 'No products on UTANG yet.'));
        } else {
          historyEntries.addAll(
            details.products.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _surface(
                  context,
                  ListTile(
                    dense: true,
                    leading: _icon(context, Icons.shopping_bag_outlined),
                    title: Text(
                      item.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${item.quantity} ${item.option} • ${_dateTime(context, item.occurredAt.toLocal())}',
                    ),
                    trailing: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: box.maxWidth * .22),
                      child: Text(
                      standardMoney(item.lineTotalCentavos),
                      style: TextStyle(
                        color: context.semanticColors.utang,
                        fontWeight: FontWeight.w700,
                      ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }
      } else if (groups.isEmpty) {
        historyEntries.add(_empty(context, 'No transactions in this view yet.'));
      } else {
        historyEntries.addAll(
          groups.values.map(
            (group) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _historyCard(context, group, balances, breakdown),
            ),
          ),
        );
      }
      final history = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Account History',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          _filterChips(context),
          const SizedBox(height: 10),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.zero,
              child: Column(children: historyEntries),
            ),
          ),
        ],
      );
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: box.maxWidth * .32, child: SingleChildScrollView(
            primary: false,
            child: _balanceCard(context, breakdown),
          )),
          const SizedBox(width: 18),
          Expanded(child: history),
        ],
      );
    },
  );

  Widget _filterChips(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 4,
    children: filters.map((value) {
      final selected = value == filter;
      return ChoiceChip(
        label: Text(value),
        avatar: selected && value == 'All'
            ? Icon(
                Icons.check,
                size: 15,
                color: Theme.of(context).colorScheme.onPrimary,
              )
            : null,
        selected: selected,
        onSelected: (_) => onFilterChanged(value),
        labelStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: selected ? Theme.of(context).colorScheme.onPrimary : null,
        ),
        selectedColor: Theme.of(context).colorScheme.primary,
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      );
    }).toList(),
  );

  Widget _profile(BuildContext context) {
    final phone = isCustomerPhone(context);
    final customer = details.customer;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return LayoutBuilder(
      builder: (context, box) {
        final edit = OutlinedButton.icon(
          onPressed: onEditProfile,
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Edit Profile'),
        );
        final identity = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: phone ? 24 : 44,
              backgroundColor: context.semanticColors.success.withValues(
                alpha: .22,
              ),
              foregroundColor: context.semanticColors.success,
              child: Icon(Icons.person, size: phone ? 24 : 42),
            ),
            SizedBox(width: phone ? 10 : 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    customer.fullName,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontSize: phone ? null : 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  _profileLine(
                    Icons.phone_outlined,
                    customer.mobileNumber?.trim().isNotEmpty == true
                        ? customer.mobileNumber!.trim()
                        : 'No contact number',
                    muted,
                  ),
                  if (customer.address?.trim().isNotEmpty == true)
                    _profileLine(
                      Icons.location_on_outlined,
                      customer.address!.trim(),
                      muted,
                    ),
                ],
              ),
            ),
          ],
        );
        return box.maxWidth >= (phone ? 340 : 620) *
                MediaQuery.textScalerOf(context).scale(13) / 13
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: identity),
                  const SizedBox(width: 16),
                  edit,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  identity,
                  SizedBox(height: phone ? 0 : 12),
                  Align(alignment: Alignment.centerRight, child: edit),
                ],
              );
      },
    );
  }

  Widget _profileLine(IconData icon, String text, Color muted) => Padding(
    padding: const EdgeInsets.only(top: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: muted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: TextStyle(color: muted)),
        ),
      ],
    ),
  );

  Widget _balanceCard(BuildContext context, DebtBreakdown breakdown) => _surface(
    context,
    Padding(
              padding: EdgeInsets.all(isCustomerPhone(context) ? 12 : 12),
      child: LayoutBuilder(
        builder: (context, box) {
          final phone = isCustomerPhone(context);
          final wide = box.maxWidth >= 880;
          final actionWidth = wide ? (box.maxWidth - 28) * 2 / 5 : box.maxWidth;
          final financial = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Current UTANG Balance',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  standardMoney(currentBalanceCentavos),
                  maxLines: 1,
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    fontSize: phone ? 26 : 28,
                    fontWeight: FontWeight.w800,
                    color: context.semanticColors.utang,
                  ),
                ),
              ),
            ],
          );
          final summary = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (currentBalanceCentavos > 0 && currentBalanceCentavos == details.customer.balanceCentavos) ...[
                const SizedBox(height: 10),
                Text('Outstanding balance breakdown', style: Theme.of(context).textTheme.titleSmall),
                for (final band in DebtBand.values)
                  if (breakdown.totals.containsKey(band))
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          DebtBadge(band.label, band),
                          Text(standardMoney(breakdown.totals[band]!), style: Theme.of(context).textTheme.titleSmall),
                        ],
                      ),
                    ),
                const Divider(height: 18),
              ],
              const SizedBox(height: 8),
              for (final (label, value) in [
                ('Outstanding UTANG', '$outstandingCount ${outstandingCount == 1 ? 'transaction' : 'transactions'}'),
                ('Last UTANG', _lastDate(context, 'UTANG')),
                ('Last Payment', _lastDate(context, 'PAYMENT')),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    children: [
                      Text(label, style: Theme.of(context).textTheme.bodySmall),
                      Text(value, style: Theme.of(context).textTheme.titleSmall),
                    ],
                  ),
                ),
            ],
          );
          Widget action(String label, IconData icon, Color color, VoidCallback? onTap) =>
              FilledButton.icon(
                onPressed: onTap,
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Colors.white,
                  iconColor: Colors.white,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  textStyle: TextStyle(
                    fontSize: phone ? 14 : 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                icon: Icon(icon, size: 20),
                label: Text(label, textAlign: TextAlign.center),
              );

          final sale = action('New UTANG Sale', Icons.add,
              const Color(0xffb45309), onNewUtang);
          final existing = onAddExisting == null
              ? null
              : action('Add Existing UTANG Amount', Icons.receipt_long_outlined,
                  const Color(0xff2563eb), onAddExisting);
          final actions = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              action('Record Payment', Icons.payments_outlined,
                  const Color(0xff087f52),
                  currentBalanceCentavos > 0 ? onRecordPayment : null),
              const SizedBox(height: 6),
              if (actionWidth >= 540 && existing != null)
                Row(
                  children: [
                    Expanded(child: sale),
                    const SizedBox(width: 10),
                    Expanded(child: existing),
                  ],
                )
              else ...[
                sale,
                if (existing != null) ...[
                  const SizedBox(height: 6),
                  existing,
                ],
              ],
            ],
          );
          return wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(flex: 3, child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [financial, summary],
                    )),
                    const SizedBox(width: 28),
                    Expanded(flex: 2, child: actions),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    financial,
                    const SizedBox(height: 8),
                    actions,
                    summary,
                  ],
                );
        },
      ),
    ),
  );

  Widget _metric(BuildContext context, String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          fontSize: isCustomerPhone(context) ? null : 11,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        value,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontSize: isCustomerPhone(context) ? null : 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );

  Widget _historyCard(
    BuildContext context,
    List<CustomerLedgerEntry> group,
    Map<int, int> balances,
    DebtBreakdown breakdown,
  ) {
    final date = group.first.occurredAt.toLocal();
    return _surface(
      context,
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: PageStorageKey(
            'utang-day-${date.year}-${date.month}-${date.day}',
          ),
          initiallyExpanded: true,
          tilePadding: isCustomerPhone(context)
              ? const EdgeInsets.symmetric(horizontal: 12)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 1),
          childrenPadding: isCustomerPhone(context)
              ? const EdgeInsets.symmetric(horizontal: 12)
              : const EdgeInsets.fromLTRB(20, 0, 20, 12),
          iconColor: Theme.of(context).colorScheme.primary,
          collapsedIconColor: Theme.of(context).colorScheme.primary,
          title: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            children: [
              Text(
                _shortDate(date),
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${group.length} ${group.length == 1 ? 'transaction' : 'transactions'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          children: [
            Divider(
              height: 1,
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
            for (var i = 0; i < group.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              _entryRow(context, group[i], balances[group[i].id] ?? 0, breakdown),
            ],
          ],
        ),
      ),
    );
  }

  Widget _entryRow(
    BuildContext context,
    CustomerLedgerEntry entry,
    int balanceAfter,
    DebtBreakdown breakdown,
  ) {
    final isUtang = entry.type.startsWith('UTANG');
    final isReversal = entry.type.endsWith('REVERSAL');
    final positive = entry.amountCentavos >= 0;
    final isProductSale = entry.type == 'UTANG' && !entry.isExistingBalance;
    final product = entry.firstProductName?.trim() ?? '';
    final otherItems = (entry.itemCount ?? 1) - 1;
    final title = switch (entry.type) {
      'UTANG_REVERSAL' => 'UTANG Sale Reversed',
      'PAYMENT_REVERSAL' => 'Payment Reversed',
      _ when entry.isExistingBalance => 'Existing UTANG',
      _ when isProductSale && product.isNotEmpty =>
        otherItems > 0 ? '$product + $otherItems more' : product,
      _ when isUtang => 'UTANG Sale',
      _ => 'Payment Received',
    };
    final amountLabel = isReversal
        ? positive
              ? 'Amount restored'
              : 'Amount reversed'
        : isUtang
        ? 'Amount added'
        : 'Amount paid';
    final amountText =
        '${positive ? '+' : '-'}${standardMoney(entry.amountCentavos.abs())}';
    final amountColor = positive
        ? context.semanticColors.utang
        : context.semanticColors.success;
    final time = TimeOfDay.fromDateTime(entry.occurredAt.toLocal())
        .format(context);
    final id = isUtang
        ? 'UTG-${(entry.utangTransactionId ?? 0).toString().padLeft(6, '0')}'
        : 'PAY-${(entry.paymentId ?? 0).toString().padLeft(6, '0')}';
    final notePreview =
        entry.utangNote?.trim().replaceAll(RegExp(r'\s+'), ' ') ?? '';
    final metadata = [
      time,
      if (!isUtang && entry.paymentMethod != null)
        DisplayLabels.paymentMethod(entry.paymentMethod),
      if (entry.isExistingBalance) ...[
        if (notePreview.isNotEmpty) notePreview,
      ] else if (isProductSale) ...[
        if (product.isNotEmpty) 'UTANG Sale',
      ] else
        displayRecordReference(id),
      if (isUtang &&
          !entry.isExistingBalance &&
          !isProductSale &&
          entry.itemCount != null)
        '${entry.itemCount} ${entry.itemCount == 1 ? 'item' : 'items'}',
      if (!isUtang && entry.paymentReference?.isNotEmpty == true)
        entry.paymentReference!,
    ].join(' • ');
    final canView = isUtang
        ? entry.type == 'UTANG' && entry.utangTransactionId != null
        : entry.type == 'PAYMENT' && entry.paymentId != null;
    final due = breakdown.remaining[entry.id];
    final days = breakdown.days(entry);
    final info = Row(
      children: [
        _icon(
          context,
          isUtang ? Icons.receipt_long_outlined : Icons.payments_outlined,
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontSize: isCustomerPhone(context) ? null : 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                metadata,
                style: Theme.of(context).textTheme.bodySmall,
                maxLines: entry.isExistingBalance ? 1 : null,
                overflow: entry.isExistingBalance
                    ? TextOverflow.ellipsis
                    : null,
              ),
              if (entry.type == 'UTANG' && currentBalanceCentavos == details.customer.balanceCentavos) ...[
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (due == null)
                    const DebtBadge('Reversed', null)
                  else ...[
                    DebtBadge(due == 0 ? DebtBand.settled.label : due < entry.amountCentavos ? 'Partially paid' : 'Unpaid',
                        due == 0 ? DebtBand.settled : DebtBand.fromDays(days)),
                    Text('Remaining ${standardMoney(due)}', style: Theme.of(context).textTheme.titleSmall),
                    if (due > 0)
                      Text(days == null ? DebtBand.unknown.label : days == 0 ? 'Today' : DebtBand.duration(days),
                          style: Theme.of(context).textTheme.bodySmall),
                  ],
                ]),
              ],
            ],
          ),
        ),
      ],
    );
    final balance = _metric(
      context,
      'Balance after',
      standardMoney(balanceAfter),
    );
    final button = canView
        ? OutlinedButton.icon(
            onPressed: () => onViewEntry(entry),
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.chevron_right),
            label: const Text('View Details'),
          )
        : null;
    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: isCustomerPhone(context) ? 8 : 10,
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth >= 900 * MediaQuery.textScalerOf(context).scale(14) / 14) {
            return Row(
              children: [
                Expanded(flex: 5, child: info),
                const SizedBox(width: 22),
                Expanded(
                  flex: 2,
                  child: _amountMetric(
                    context,
                    amountLabel,
                    amountText,
                    amountColor,
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 1,
                  height: 44,
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                const SizedBox(width: 22),
                Expanded(flex: 2, child: balance),
                if (button != null) ...[const SizedBox(width: 20), button],
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              info,
              SizedBox(height: isCustomerPhone(context) ? 8 : 14),
              Wrap(
                spacing: isCustomerPhone(context) ? 12 : 24,
                runSpacing: isCustomerPhone(context) ? 4 : 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _amountMetric(context, amountLabel, amountText, amountColor),
                  balance,
                  ?button,
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _amountMetric(
    BuildContext context,
    String label,
    String value,
    Color color,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 3),
      Text(
        value,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );

  Widget _icon(BuildContext context, IconData icon) => CircleAvatar(
    radius: isCustomerPhone(context) ? 18 : 22,
    backgroundColor: context.semanticColors.success.withValues(alpha: .22),
    foregroundColor: context.semanticColors.success,
    child: Icon(icon, size: isCustomerPhone(context) ? 18 : 20),
  );

  Widget _surface(BuildContext context, Widget child) => Material(
    color: context.semanticColors.surfaceContainer,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: child,
  );

  Widget _empty(BuildContext context, String message) => _surface(
    context,
    Padding(padding: const EdgeInsets.all(24), child: Text(message)),
  );

  String _lastDate(BuildContext context, String type) {
    final matching = details.ledger.where((e) => e.type == type).toList()
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return matching.isEmpty
        ? 'None yet'
        : _dateTime(context, matching.first.occurredAt.toLocal());
  }

  String _dateTime(BuildContext context, DateTime date) =>
      '${_shortDate(date)} • ${TimeOfDay.fromDateTime(date).format(context)}';

  String _shortDate(DateTime date) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${weekdays[date.weekday - 1]}, ${months[date.month - 1]} ${date.day}';
  }

  Map<int, int> _balancesAfter(List<CustomerLedgerEntry> entries) {
    final chronological = entries.toList()
      ..sort((a, b) {
        final byTime = a.occurredAt.compareTo(b.occurredAt);
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });
    var running = 0;
    return {
      for (final entry in chronological)
        entry.id: (running += entry.amountCentavos),
    };
  }
}
