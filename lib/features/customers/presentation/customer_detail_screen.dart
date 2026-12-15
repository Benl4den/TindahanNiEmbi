import 'package:tindahan_ni_embi/core/theme/tablet_theme.dart';
import 'package:flutter/material.dart';

import '../../../core/formatters/display_labels.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/formatters/number_format.dart';
import '../../../models/customer.dart';
import '../../../repositories/customer_repository.dart';
import '../../../repositories/payment_repository.dart';
import '../../payments/presentation/payment_screen.dart';

class CustomerDetailScreen extends StatefulWidget {
  const CustomerDetailScreen({
    super.key,
    required this.repository,
    required this.payments,
    required this.customerId,
  });
  final CustomerRepository repository;
  final PaymentRepository payments;
  final int customerId;
  @override
  State<CustomerDetailScreen> createState() => _State();
}

class _State extends State<CustomerDetailScreen> {
  late Future<CustomerDetails> data;
  int? visibleBalanceCentavos;
  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() => data = widget.repository.details(widget.customerId);
  Future<void> refreshDetailsNow() async {
    try {
      final refreshed = await widget.repository.details(widget.customerId);
      if (!mounted) return;
      setState(() {
        data = Future.value(refreshed);
        visibleBalanceCentavos = null;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not refresh this account. The recorded payment is saved. Reopen the account to check its latest balance.',
          ),
        ),
      );
    }
  }

  void applyCommittedPayment(int previousBalance, int amountCentavos) {
    if (!mounted) return;
    setState(() {
      visibleBalanceCentavos = (previousBalance - amountCentavos).clamp(
        0,
        previousBalance,
      );
    });
    refreshDetailsNow();
  }

  String type(String x) => DisplayLabels.movement(x);
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(AppStrings.customers)),
    body: SafeArea(
      top: false,
      child: FutureBuilder<CustomerDetails>(
        future: data,
        builder: (context, s) {
          if (s.hasError) {
            return Center(
              child: TextButton(
                onPressed: () => setState(reload),
                child: const Text('Could not load this account. Try again'),
              ),
            );
          }
          if (!s.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final d = s.data!;
          final currentBalance =
              visibleBalanceCentavos ?? d.customer.balanceCentavos;
          final compact = MediaQuery.sizeOf(context).width < 600;
          return ListView(
            padding: EdgeInsets.fromLTRB(
              compact ? 16 : 24,
              compact ? 16 : 24,
              compact ? 16 : 24,
              compact ? 32 : 24,
            ),
            children: [
              Text(
                d.customer.fullName,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Card(
                child: Padding(
                  padding: TabletTheme.pagePadding(context, 24),
                  child: Column(
                    children: [
                      const Text(AppStrings.totalUtang),
                      Text(
                        standardMoney(currentBalance),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      FilledButton(
                        onPressed: currentBalance == 0
                            ? null
                            : () async {
                                final ok = await Navigator.push<bool>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => PaymentScreen(
                                      customer: d.customer,
                                      repository: widget.payments,
                                      onRecorded: (amount) =>
                                          applyCommittedPayment(
                                            currentBalance,
                                            amount,
                                          ),
                                    ),
                                  ),
                                );
                                if (ok == true && mounted) {
                                  await refreshDetailsNow();
                                }
                              },
                        child: const Text('Payment'),
                      ),
                    ],
                  ),
                ),
              ),
              ...d.ledger.map((e) {
                final amount =
                    '${e.amountCentavos < 0 ? '-' : '+'}${standardMoney(e.amountCentavos.abs())}';
                if (compact) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            type(e.type),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(e.occurredAt.toLocal().toString()),
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              amount,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return ListTile(
                  title: Text(type(e.type)),
                  subtitle: Text(e.occurredAt.toLocal().toString()),
                  trailing: Text(amount),
                );
              }),
            ],
          );
        },
      ),
    ),
  );
}
