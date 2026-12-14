import 'package:flutter/material.dart';

import '../../../core/formatters/number_format.dart';
import '../../../core/theme/app_theme.dart';

import '../../../models/customer.dart';

class CustomerBalanceRow extends StatelessWidget {
  const CustomerBalanceRow({
    super.key,
    required this.customer,
    required this.onTap,
  });
  final Customer customer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final owes = customer.balanceCentavos > 0;
    final accent = owes ? context.semanticColors.utang : colors.primary;
    final text = theme.textTheme;
    final name = customer.fullName.trim();
    final nickname = customer.nickname?.trim();
    final count = customer.transactionCount;
    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (nickname != null && nickname.isNotEmpty)
          Text(nickname, style: text.bodySmall),
        Text(
          '$count ${count == 1 ? 'transaction' : 'transactions'}',
          style: text.bodySmall,
        ),
      ],
    );
    final balance = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            standardMoney(customer.balanceCentavos),
            style: text.titleLarge?.copyWith(
              color: accent,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(owes ? 'With balance' : 'Settled', style: text.bodySmall),
      ],
    );
    String date(DateTime time) =>
        MaterialLocalizations.of(context).formatMediumDate(time.toLocal());
    final lastSale = customer.lastUtangAt;
    final lastPayment = customer.lastPaymentAt;
    return Material(
      color: colors.surface,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: colors.primary.withValues(alpha: .1),
                    foregroundColor: colors.primary,
                    child: FittedBox(
                      child: Text(
                        name.characters.take(1).toString().toUpperCase(),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        if (box.maxWidth <
                            195 *
                                MediaQuery.textScalerOf(context).scale(13) /
                                13) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              identity,
                              const SizedBox(height: 4),
                              balance,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: identity),
                            const SizedBox(width: 6),
                            Expanded(child: balance),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
              if (lastSale != null || lastPayment != null) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 2,
                  children: [
                    if (lastSale != null)
                      Text(
                        'Last UTANG: ${date(lastSale)}',
                        style: text.bodySmall,
                      ),
                    if (lastPayment != null)
                      Text(
                        'Last payment: ${date(lastPayment)}',
                        style: text.bodySmall,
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
}

class UtangCustomerCard extends StatelessWidget {
  const UtangCustomerCard({
    super.key,
    this.compact = false,
    required this.customer,
    required this.onTap,
  });
  final bool compact;
  final Customer customer;
  final VoidCallback onTap;
  String get initials => customer.fullName
      .trim()
      .split(RegExp(r'\s+'))
      .take(2)
      .map((x) => x[0].toUpperCase())
      .join();
  @override
  Widget build(BuildContext context) {
    final outstanding = customer.balanceCentavos > 0;
    final amountColor = outstanding
        ? context.semanticColors.utang
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Semantics(
      label: outstanding ? 'Outstanding UTANG' : 'Zero UTANG Balance',
      button: true,
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: outstanding
                ? context.semanticColors.utang.withValues(alpha: .45)
                : Theme.of(context).colorScheme.outline,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: EdgeInsets.all(compact ? 12 : 18),
            child: LayoutBuilder(
              builder: (_, constraints) => constraints.maxWidth < 600
                  ? _compactContent(context, outstanding, amountColor)
                  : Row(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: context.semanticColors.utang
                              .withValues(alpha: .18),
                          foregroundColor: context.semanticColors.utang,
                          child: Text(initials),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                customer.fullName,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              if (customer.nickname?.isNotEmpty == true)
                                Text(customer.nickname!),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 12,
                                runSpacing: 2,
                                children: [
                                  Text(
                                    'Last UTANG Sale: ${_date(context, customer.lastUtangAt)}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                  Text(
                                    'Last payment: ${_date(context, customer.lastPaymentAt)}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                  Text(
                                    _transactionCountLabel,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: outstanding
                                    ? context.semanticColors.utang.withValues(
                                        alpha: .18,
                                      )
                                    : Theme.of(context)
                                          .colorScheme
                                          .surfaceContainer,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                outstanding ? 'With balance' : 'Settled',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              standardMoney(customer.balanceCentavos),
                              style: TextStyle(
                                fontSize: 25,
                                fontWeight: FontWeight.w700,
                                color: amountColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _compactContent(
    BuildContext context,
    bool outstanding,
    Color amountColor,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          CircleAvatar(
            radius: compact ? 18 : 24,
            backgroundColor: context.semanticColors.utang.withValues(
              alpha: .18,
            ),
            foregroundColor: context.semanticColors.utang,
            child: Text(initials),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  customer.fullName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (customer.nickname?.isNotEmpty == true)
                  Text(
                    customer.nickname!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 12,
        runSpacing: 2,
        children: [
          Text(
            'Last UTANG Sale: ${_date(context, customer.lastUtangAt)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Text(
            'Last payment: ${_date(context, customer.lastPaymentAt)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Text(
            _transactionCountLabel,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: outstanding
                  ? context.semanticColors.utang.withValues(alpha: .18)
                  : Theme.of(context).colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              outstanding ? 'With balance' : 'Settled',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  standardMoney(customer.balanceCentavos),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: compact ? 18 : 24,
                    fontWeight: FontWeight.w700,
                    color: amountColor,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ],
  );

  String get _transactionCountLabel =>
      '${customer.transactionCount} ${customer.transactionCount == 1 ? 'transaction' : 'transactions'}';

  String _date(BuildContext context, DateTime? value) => value == null
      ? '—'
      : MaterialLocalizations.of(context).formatMediumDate(value.toLocal());
}
