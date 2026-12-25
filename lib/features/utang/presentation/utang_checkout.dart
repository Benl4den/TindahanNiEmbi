import 'package:tindahan_ni_embi/widgets/input_guidance.dart';
import 'package:flutter/material.dart';

import '../../../core/formatters/number_format.dart';

import '../../../widgets/app_alerts.dart';

import '../../../models/customer.dart';
import '../../../models/product.dart';
import '../../../models/utang_draft.dart';
import '../../../repositories/customer_repository.dart';
import '../../../repositories/utang_repository.dart';
import '../../customers/presentation/customer_form_screen.dart';
import '../../customers/presentation/customer_layout.dart';
import 'utang_customer_card.dart';
import '../../../widgets/app_search_field.dart';

class UtangCheckoutPicker extends StatefulWidget {
  const UtangCheckoutPicker({
    super.key,
    required this.customers,
    required this.utang,
    required this.products,
    required this.items,
  });
  final CustomerRepository customers;
  final UtangRepository utang;
  final List<Product> products;
  final List<UtangItemDraft> items;
  @override
  State<UtangCheckoutPicker> createState() => _State();
}

class _State extends State<UtangCheckoutPicker> {
  final _searchKey = GlobalKey();
  final search = TextEditingController();
  late Future<List<Customer>> data, allCustomers;
  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() {
    allCustomers = widget.customers.searchActive();
    data = allCustomers.matching(search.text);
  }

  Future<void> select(Customer customer) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720, maxHeight: 820),
          child: UtangCheckoutReview(
            customer: customer,
            customers: widget.customers,
            utang: widget.utang,
            products: widget.products,
            items: widget.items,
          ),
        ),
      ),
    );
    if (saved == true && mounted) Navigator.pop(context, true);
  }

  Future<void> create() async {
    final before = (await widget.customers.searchActive())
        .map((x) => x.id)
        .toSet();
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) =>
          CustomerFormScreen(repository: widget.customers, compact: true),
    );
    if (ok == true) {
      final all = await widget.customers.searchActive();
      if (mounted)
        setState(() {
          allCustomers = Future.value(all);
          data = allCustomers.matching(search.text);
        });
      final created = all.where((x) => !before.contains(x.id));
      if (created.isNotEmpty && mounted) await select(created.first);
    }
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomerLayout(
    builder: (context) {
      final phone = isCustomerPhone(context);
      final field = AppSearchField(
        key: _searchKey,
        controller: search,
        hintText: 'Search customers...',
        onChanged: (text) => setState(() {
          data = allCustomers.matching(text);
        }),
      );
      final add = FilledButton.icon(
        onPressed: create,
        icon: const Icon(Icons.person_add),
        label: const Text('Add New Customer'),
      );
      final controls = Padding(
        padding: phone
            ? const EdgeInsets.fromLTRB(12, 12, 12, 4)
            : const EdgeInsets.all(20),
        child: phone
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [field, const SizedBox(height: 6), add],
              )
            : Row(
                children: [
                  Expanded(child: field),
                  const SizedBox(width: 12),
                  add,
                ],
              ),
      );
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context, false),
          ),
          title: Text(phone ? 'Select Customer' : 'SELECT CUSTOMER'),
        ),
        body: Column(
          children: [
            if (!phone) controls,
            Expanded(
              child: CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.manual,
                slivers: [
                  if (phone) SliverToBoxAdapter(child: controls),
                  FutureBuilder<List<Customer>>(
                    future: data,
                    builder: (_, s) {
                      if (s.hasError) {
                        return SliverToBoxAdapter(
                          child: TextButton(
                            onPressed: () => setState(reload),
                            child: const Text(
                              'Could not load customers. Retry',
                            ),
                          ),
                        );
                      }
                      final rows = s.data;
                      if (rows == null || rows.isEmpty) {
                        return SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: rows == null
                                ? const CircularProgressIndicator()
                                : Text(
                                    search.text.trim().isEmpty
                                        ? 'No customers yet. Add one to get started.'
                                        : 'No matching customers.',
                                    textAlign: TextAlign.center,
                                  ),
                          ),
                        );
                      }
                      return SliverPadding(
                        padding: EdgeInsets.all(phone ? 10 : 20),
                        sliver: SliverList.separated(
                          itemCount: rows.length,
                          separatorBuilder: (_, _) =>
                              SizedBox(height: phone ? 6 : 10),
                          itemBuilder: (_, i) => UtangCustomerCard(
                            compact: phone,
                            customer: rows[i],
                            onTap: () => select(rows[i]),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class UtangCheckoutReview extends StatefulWidget {
  const UtangCheckoutReview({
    super.key,
    required this.customer,
    required this.customers,
    required this.utang,
    required this.products,
    required this.items,
  });
  final Customer customer;
  final CustomerRepository customers;
  final UtangRepository utang;
  final List<Product> products;
  final List<UtangItemDraft> items;
  @override
  State<UtangCheckoutReview> createState() => _ReviewState();
}

class _ReviewState extends State<UtangCheckoutReview> {
  bool saving = false;
  int get total => widget.items.fold(
    0,
    (n, x) =>
        n +
        x.lineTotalCentavos(
          x.unitPriceCentavos ??
              widget.products
                  .firstWhere((p) => p.id == x.productId)
                  .sellingPriceCentavos,
        ),
  );
  Future<void> confirm() async {
    if (saving) return;
    setState(() => saving = true);
    try {
      final account = await widget.customers.details(widget.customer.id);
      if (!mounted || !await reviewOlderDebt(context, account) || !mounted)
        return;
      await widget.utang.save(
        UtangDraft(customerId: widget.customer.id, items: widget.items),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(transactionFailureMessage(error))),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !saving,
    child: CustomerLayout(builder: _buildContent),
  );

  Widget _buildContent(BuildContext context) => FutureBuilder<CustomerDetails>(
    future: widget.customers.details(widget.customer.id),
    builder: (_, s) {
      if (!s.hasData) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final phone = isCustomerPhone(context);
      final previous = s.data!.customer.balanceCentavos;
      return Scaffold(
        appBar: AppBar(title: const Text('Review UTANG Sale')),
        body: ListView(
          padding: EdgeInsets.all(phone ? 14 : 24),
          children: [
            const Text('Customer'),
            Text(
              widget.customer.fullName,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            SizedBox(height: phone ? 10 : 20),
            Text('Products', style: Theme.of(context).textTheme.titleLarge),
            ...widget.items.map((x) {
              final p = x.isQuick
                  ? null
                  : widget.products.firstWhere((p) => p.id == x.productId);
              final price = x.unitPriceCentavos ?? p!.sellingPriceCentavos;
              return ListTile(
                dense: phone ? true : null,
                contentPadding: phone ? EdgeInsets.zero : null,
                title: Text(p?.name ?? '${x.quickName} (Quick Item)'),
                subtitle: Text(
                  '${_quantity(x)} ${x.sellingOptionName ?? 'Piece'} × ${standardMoney(price)}',
                ),
                trailing: Text(standardMoney(x.lineTotalCentavos(price))),
              );
            }),
            const Divider(),
            _amount('Previous Balance', previous),
            _amount('New UTANG', total),
            _amount('Total UTANG Balance', previous + total, important: true),
            SizedBox(height: phone ? 12 : 24),
            LayoutBuilder(
              builder: (context, box) {
                final cancel = OutlinedButton(
                  onPressed: saving ? null : () => Navigator.pop(context),
                  child: const Text('Cancel'),
                );
                final submit = FilledButton(
                  onPressed: saving ? null : confirm,
                  child: const Text(
                    'Confirm UTANG Sale',
                    textAlign: TextAlign.center,
                  ),
                );
                if (phone &&
                    box.maxWidth <
                        268 * MediaQuery.textScalerOf(context).scale(13) / 13) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [submit, cancel],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: cancel),
                    SizedBox(width: phone ? 8 : 12),
                    Expanded(flex: phone ? 2 : 1, child: submit),
                  ],
                );
              },
            ),
          ],
        ),
      );
    },
  );
  Widget _amount(String label, int cents, {bool important = false}) {
    if (isCustomerPhone(context)) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(label),
            Text(
              standardMoney(cents),
              style: TextStyle(
                fontSize: important ? 18 : 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            standardMoney(cents),
            style: TextStyle(
              fontSize: important ? 24 : 18,
              fontWeight: important ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  String _quantity(UtangItemDraft x) => x.quantityScale == 1
      ? '${x.effectiveQuantityValue}'
      : (x.effectiveQuantityValue / x.quantityScale)
            .toStringAsFixed(3)
            .replaceFirst(RegExp(r'0+$'), '')
            .replaceFirst(RegExp(r'\.$'), '');
}
