import 'package:tindahan_ni_embi/widgets/input_guidance.dart';

import 'utang_accounts_layout.dart';
import 'tablet_accounts.dart';
import 'debt_badge.dart';
import '../../../services/utang_aging.dart';

import 'package:tindahan_ni_embi/core/theme/tablet_theme.dart';

import 'dart:io';

import '../../../services/utang_export_service.dart';
import 'utang_export_screen.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../widgets/app_back_navigation.dart';
import '../../../widgets/product_grid_delegate.dart';

import '../../../core/formatters/display_labels.dart';
import '../../../core/formatters/record_reference.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/formatters/record_date.dart';
import '../../../core/formatters/number_format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/customer.dart';
import '../../../models/product.dart';
import '../../../models/product_unit.dart';
import '../../../models/utang_draft.dart';
import '../../../repositories/customer_repository.dart';
import '../../../repositories/product_repository.dart';
import '../../../repositories/product_unit_repository.dart';
import '../../../repositories/payment_repository.dart';
import '../../../repositories/reversal_repository.dart';
import '../../../repositories/correction_repository.dart';
import '../../../services/auth_service.dart';
import '../../../services/app_refresh_controller.dart';
import '../../payments/presentation/payment_screen.dart';
import '../../../repositories/utang_repository.dart';
import '../../customers/presentation/customer_form_screen.dart';
import '../../transactions/product_selection_controller.dart';
import 'utang_customer_card.dart';
import '../../../widgets/app_search_field.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_alerts.dart';
import '../../help/help_button.dart';
import '../../help/help_content.dart';
import '../../customers/presentation/customer_layout.dart';
import 'customer_account_details_view.dart';

class UtangCustomerScreen extends StatefulWidget {
  const UtangCustomerScreen({
    super.key,
    required this.customers,
    required this.products,
    required this.utang,
    required this.payments,
    this.reversals,
    this.phoneShell,
  });
  final bool? phoneShell;
  final CustomerRepository customers;
  final ProductRepository products;
  final UtangRepository utang;
  final PaymentRepository payments;
  final ReversalRepository? reversals;
  @override
  State<UtangCustomerScreen> createState() => _UtangCustomerScreenState();
}

class _UtangCustomerScreenState extends State<UtangCustomerScreen> {
  // Keep the same editable field when the keyboard moves the tablet header
  // between the fixed column and the scrolling list.
  final _tabletSearchKey = GlobalKey();
  final q = TextEditingController();
  late Future<List<Customer>> list;
  late Future<List<Customer>> allCustomers;
  late Future<Map<int, AccountAges>> ages;
  DebtBand? ageFilter;
  @override
  void initState() {
    super.initState();
    reload();
    AppRefreshController.instance.addListener(_refreshFromChange);
  }

  void _refreshFromChange() {
    if (mounted) setState(reload);
  }

  @override
  void dispose() {
    AppRefreshController.instance.removeListener(_refreshFromChange);
    super.dispose();
  }

  void reload() {
    allCustomers = widget.customers.searchActive();
    list = q.text.trim().isEmpty ? allCustomers : allCustomers.matching(q.text);
    ages = loadUtangAges(widget.utang.db);
  }

  Future<void> create() async {
    final existingIds = (await widget.customers.searchActive())
        .map((customer) => customer.id)
        .toSet();
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) =>
          CustomerFormScreen(repository: widget.customers, compact: true),
    );
    if (ok == true && mounted) {
      final customers = await widget.customers.searchActive();
      if (!mounted) return;
      setState(reload);
      final created = customers.where((c) => !existingIds.contains(c.id));
      if (created.isNotEmpty) await openCustomer(created.first);
    }
  }

  Future<void> newUtang(Customer c) async {
    final p = await widget.products.searchActive();
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UtangProductsScreen(
          customer: c,
          products: p,
          customers: widget.customers,
          utang: widget.utang,
        ),
      ),
    );
  }

  Future<void> openCustomer(Customer c) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerUtangScreen(
          customerId: c.id,
          customers: widget.customers,
          products: widget.products,
          utang: widget.utang,
          payments: widget.payments,
          reversals: widget.reversals,
        ),
      ),
    );
    if (mounted) setState(reload);
  }

  @override
  Widget build(BuildContext context) {
    // A tablet sidebar can leave a phone-sized workspace.
    if (widget.phoneShell ?? isCustomerPhone(context)) {
      return CustomerLayout(builder: (context) => _page(context, true));
    }
    return _page(context, false);
  }

  Widget _page(BuildContext context, bool phone) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final headerExport =
          !phone && scale <= 1.15 && box.maxWidth >= 600 * scale;
      return Scaffold(
        appBar: AppBar(
          titleSpacing: phone ? 12 : null,
          title: const Text('Mga Nangutang'),
          actions: [
            if (headerExport && widget.utang.actorRole == 'OWNER')
              UtangExportCard(
                compact: true,
                inHeader: true,
                service: UtangExportService(
                  widget.utang.db,
                  actorRole: widget.utang.actorRole,
                ),
              ),
            const HelpButton(topic: HelpTopicId.utang),
          ],
        ),
        body: FutureBuilder<Map<int, AccountAges>>(
          future: ages,
          builder: (context, snapshot) {
            final layout = UtangAccountsLayout(
              ages: snapshot.connectionState == ConnectionState.done
                  ? snapshot.data
                  : null,
              ageError: snapshot.hasError,
              ageFilter: ageFilter,
              onAgeFilter: (value) => setState(() => ageFilter = value),
              all: allCustomers,
              customers: list,
              search: q,
              searchKey: phone ? null : _tabletSearchKey,
              phone: phone,
              onSearch: (value) => setState(() {
                list = value.trim().isEmpty
                    ? allCustomers
                    : allCustomers.matching(value);
              }),
              onAdd: create,
              onOpen: openCustomer,
              onRetry: () => setState(reload),
              export: !headerExport && widget.utang.actorRole == 'OWNER'
                  ? UtangExportService(
                      widget.utang.db,
                      actorRole: widget.utang.actorRole,
                    )
                  : null,
            );
            if (phone) return layout;
            return TabletAccounts(
              layout: layout,
              payments: widget.payments,
              onSale: newUtang,
            );
          },
        ),
      );
    },
  );
  Widget _customerTools(BuildContext context, bool phone) {
    final search = AppSearchField(
      controller: q,
      hintText: 'Search customers...',
      onChanged: (_) => setState(reload),
    );
    final add = FilledButton.icon(
      onPressed: create,
      icon: Icon(phone ? Icons.add : Icons.person_add),
      label: Text(phone ? 'Add Customer' : 'Add New Customer'),
    );
    if (phone) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                'Customers',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              add,
            ],
          ),
          const SizedBox(height: 4),
          search,
          const SizedBox(height: 6),
        ],
      );
    }
    return LayoutBuilder(
      builder: (_, box) => box.maxWidth >= 620
          ? Row(
              children: [
                Expanded(child: search),
                const SizedBox(width: 12),
                add,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [search, const SizedBox(height: 10), add],
            ),
    );
  }

  Widget _phoneSummary(BuildContext context, int total, int owing, int recent) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final ink = dark ? colors.onPrimaryContainer : colors.onPrimary;
    final caption = theme.textTheme.bodySmall?.copyWith(
      color: ink.withValues(alpha: .90),
    );
    Widget count(String label, int number) => Row(
      children: [
        Text(
          '$number',
          style: theme.textTheme.titleMedium?.copyWith(
            color: ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: caption)),
      ],
    );
    final customers = count('Customers with balance', owing);
    final paid = count('Paid in last 7 days', recent);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: dark ? colors.primaryContainer : colors.primary,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Outstanding UTANG',
            style: caption?.copyWith(fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              standardMoney(total),
              style: theme.textTheme.headlineSmall?.copyWith(
                color: ink,
                fontSize: 26,
                height: 1.15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Divider(height: 18, color: ink.withValues(alpha: .24)),
          LayoutBuilder(
            builder: (context, box) {
              if (box.maxWidth <
                  250 * MediaQuery.textScalerOf(context).scale(12) / 12) {
                return Column(
                  children: [customers, const SizedBox(height: 4), paid],
                );
              }
              return Row(
                children: [
                  Expanded(child: customers),
                  Container(
                    width: 1,
                    height: 26,
                    margin: const EdgeInsets.symmetric(horizontal: 12),
                    color: ink.withValues(alpha: .24),
                  ),
                  Expanded(child: paid),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _utangMetric(String label, String value, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .08),
      border: Border.all(color: color.withValues(alpha: .3)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label),
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class UtangProductsScreen extends StatefulWidget {
  const UtangProductsScreen({
    super.key,
    required this.customer,
    required this.products,
    required this.customers,
    required this.utang,
  });
  final Customer customer;
  final List<Product> products;
  final CustomerRepository customers;
  final UtangRepository utang;
  @override
  State<UtangProductsScreen> createState() => _UtangProductsScreenState();
}

class _UtangProductsScreenState extends State<UtangProductsScreen> {
  late final ProductSelectionController c;
  Map<int, List<SellingOption>> options = const {};
  String q = '';
  @override
  void initState() {
    super.initState();
    c = ProductSelectionController(widget.products);
    _loadOptions();
  }

  Future<void> _loadOptions() async {
    final loaded = await ProductUnitRepository(widget.utang.db)
        .catalogOptions(widget.products.map((p) => p.id));
    if (mounted) setState(() => options = loaded);
  }

  Future<void> _addProduct(Product product) async {
    final choices =
        options[product.id] ??
        await ProductUnitRepository(widget.utang.db).sellingOptions(product.id);
    if (!mounted) return;
    final usable = choices.isEmpty
        ? [
            SellingOption(
              id: -product.id,
              productId: product.id,
              name: 'Piece',
              baseQuantity: 1,
              priceCentavos: product.sellingPriceCentavos,
              isDefault: true,
            ),
          ]
        : choices;
    final measured =
        (product.baseUnitCode == 'GRAM' ||
            product.baseUnitCode == 'MILLILITER') &&
        usable.any((x) => x.baseQuantity >= 1000);
    if (usable.length == 1 && !measured) {
      try {
        setState(() => c.add(product, usable.single));
      } on StateError {
        await guideInput(
          context,
          'Insufficient stock',
          'There is not enough ${product.name} left for another ${usable.single.name}. Reduce the quantity in your cart or choose another product.',
          action: 'Review items',
        );
      }
      return;
    }
    var selected = usable.first;
    String? error;
    final quantity = TextEditingController(text: '1');
    final result =
        await showDialog<({SellingOption option, int value, int scale})>(
          context: context,
          builder: (dialog) => StatefulBuilder(
            builder: (_, setLocal) => AlertDialog(
              scrollable: true,
              title: Text(product.name),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<SellingOption>(
                      isExpanded: true,
                      initialValue: selected,
                      decoration: const InputDecoration(
                        labelText: 'Selling option',
                      ),
                      items: usable
                          .map(
                            (x) => DropdownMenuItem(
                              value: x,
                              child: Text(
                                '${x.name} — ${standardMoney(x.priceCentavos)}',
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (x) {
                        if (x != null) setLocal(() => selected = x);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      inputFormatters: [
                        (product.baseUnitCode == 'GRAM' ||
                                    product.baseUnitCode == 'MILLILITER') &&
                                selected.baseQuantity >= 1000
                            ? GuidedInput.measured
                            : GuidedInput.whole,
                      ],
                      controller: quantity,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText:
                            (product.baseUnitCode == 'GRAM' ||
                                    product.baseUnitCode == 'MILLILITER') &&
                                selected.baseQuantity >= 1000
                            ? (product.baseUnitCode == 'GRAM'
                                  ? 'Quantity in kg'
                                  : 'Quantity in liters')
                            : 'Quantity',
                        errorText: error,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    try {
                      final parsed = parseSaleQuantity(
                        quantity.text,
                        measured:
                            (product.baseUnitCode == 'GRAM' ||
                                product.baseUnitCode == 'MILLILITER') &&
                            selected.baseQuantity >= 1000,
                      );
                      if (parsed.value * selected.baseQuantity % parsed.scale !=
                          0) {
                        throw const FormatException(
                          'Quantity cannot be converted exactly.',
                        );
                      }
                      final reserved = c.lines
                          .where((line) => line.product.id == product.id)
                          .fold<int>(
                            0,
                            (total, line) => total + line.baseQuantity,
                          );
                      final available = product.currentQuantity - reserved;
                      if (parsed.value * selected.baseQuantity ~/ parsed.scale >
                          available) {
                        guideStock(
                          dialog,
                          quantity,
                          available,
                          selected.baseQuantity,
                          selected.name,
                          (product.baseUnitCode == 'GRAM' ||
                                  product.baseUnitCode == 'MILLILITER') &&
                              selected.baseQuantity >= 1000,
                        );
                        return;
                      }
                      Navigator.pop(dialog, (
                        option: selected,
                        value: parsed.value,
                        scale: parsed.scale,
                      ));
                    } on FormatException catch (e) {
                      setLocal(() => error = e.message);
                    }
                  },
                  child: const Text('Add'),
                ),
              ],
            ),
          ),
        );
    if (result != null && mounted) {
      try {
        setState(
          () => c.add(
            product,
            result.option,
            quantityValue: result.value,
            quantityScale: result.scale,
          ),
        );
      } catch (_) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Not enough stock for that quantity.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = c.products
        .where((p) => p.name.toLowerCase().contains(q.toLowerCase()))
        .toList();
    return PageBackGuard(
      hasUnsavedChanges: c.lines.isNotEmpty,
      title: 'Discard current UTANG sale?',
      message: 'This UTANG sale has not been saved.',
      child: _buildSelection(context, shown),
    );
  }

  Widget _buildSelection(BuildContext context, List<Product> shown) => Scaffold(
    appBar: AppBar(title: Text('New UTANG Sale — ${widget.customer.fullName}')),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            decoration: const InputDecoration(
              labelText: AppStrings.searchProducts,
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (v) => setState(() => q = v),
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: ProductGridDelegate(
              context: context,
              minTileWidth: 180,
              tileHeight: 280,
              spacing: 12,
            ),
            itemCount: shown.length,
            itemBuilder: (_, i) {
              final p = shown[i], qty = c.quantityFor(p);
              return Card(
                child: Column(
                  children: [
                    Expanded(
                      child: Image.file(
                        File(p.photoPath),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.inventory_2, size: 60),
                      ),
                    ),
                    Text(
                      p.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      '${standardMoney(p.sellingPriceCentavos)} • Stock: ${productQuantityText(p, p.currentQuantity)}',
                    ),
                    if (p.currentQuantity == 0)
                      const Text(AppStrings.outOfStock)
                    else
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          IconButton.filled(
                            onPressed: () => setState(() => c.decrease(p)),
                            icon: const Icon(Icons.remove),
                            iconSize: 30,
                          ),
                          Text(
                            '$qty',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          IconButton.filled(
                            onPressed: () => _addProduct(p),
                            icon: const Icon(Icons.add),
                            iconSize: 30,
                          ),
                        ],
                      ),
                    const SizedBox(height: 8),
                  ],
                ),
              );
            },
          ),
        ),
        if (MediaQuery.viewInsetsOf(context).bottom == 0)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: OverflowBar(
                  alignment: MainAxisAlignment.spaceBetween,
                  overflowAlignment: OverflowBarAlignment.end,
                  spacing: 8,
                  children: [
                    Text(
                      'Total: ${standardMoney(c.totalCentavos)}',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    FilledButton(
                      onPressed: c.totalCentavos == 0
                          ? null
                          : () async {
                              final saved = await Navigator.push<bool>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => UtangReviewScreen(
                                    customer: widget.customer,
                                    selection: c,
                                    customers: widget.customers,
                                    utang: widget.utang,
                                  ),
                                ),
                              );
                              if (saved == true && context.mounted) {
                                Navigator.pop(context, true);
                              }
                            },
                      child: const Text('Review UTANG Sale'),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class UtangReviewScreen extends StatefulWidget {
  const UtangReviewScreen({
    super.key,
    required this.customer,
    required this.selection,
    required this.customers,
    required this.utang,
  });
  final Customer customer;
  final ProductSelectionController selection;
  final CustomerRepository customers;
  final UtangRepository utang;
  @override
  State<UtangReviewScreen> createState() => _UtangReviewScreenState();
}

class _UtangReviewScreenState extends State<UtangReviewScreen> {
  late final _preview = widget.customers.details(widget.customer.id);
  bool saving = false;
  Future<void> save() async {
    if (saving) return;
    setState(() => saving = true);
    try {
      final account = await widget.customers.details(widget.customer.id);
      if (!mounted || !await reviewOlderDebt(context, account) || !mounted)
        return;
      await widget.utang.save(
        UtangDraft(
          customerId: widget.customer.id,
          items: widget.selection.drafts,
        ),
      );
      widget.selection.clear();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('UTANG sale saved.')));
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) {
        await showFriendlyError(
          context,
          title: 'Could Not Complete UTANG Sale',
          message: transactionFailureMessage(error),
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
    future: _preview,
    builder: (_, s) {
      if (!s.hasData) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final old = s.data!.customer.balanceCentavos,
          newDebt = widget.selection.totalCentavos;
      return Scaffold(
        appBar: AppBar(title: const Text('Review UTANG Sale')),
        body: ListView(
          padding: EdgeInsets.all(isCustomerPhone(context) ? 14 : 24),
          children: [
            Text(
              widget.customer.fullName,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            ...widget.selection.lines.map(
              (line) => ListTile(
                title: Text(line.product.name),
                subtitle: Text(
                  '${line.displayQuantity} × ${standardMoney(line.option.priceCentavos)}/${line.displayUnit}',
                ),
                trailing: Text(standardMoney(line.lineTotalCentavos)),
              ),
            ),
            Text('New UTANG: ${standardMoney(newDebt)}'),
            Text('Previous Balance: ${standardMoney(old)}'),
            Text(
              'Total UTANG Balance: ${standardMoney(old + newDebt)}',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            SizedBox(height: isCustomerPhone(context) ? 12 : 24),
            FilledButton(
              onPressed: saving ? null : save,
              child: const Text('Save UTANG Sale'),
            ),
            OutlinedButton(
              onPressed: saving ? null : () => Navigator.maybePop(context),
              child: const Text(AppStrings.back),
            ),
          ],
        ),
      );
    },
  );
}

class CustomerUtangScreen extends StatefulWidget {
  const CustomerUtangScreen({
    super.key,
    required this.customerId,
    required this.customers,
    required this.products,
    required this.utang,
    required this.payments,
    this.reversals,
  });
  final int customerId;
  final CustomerRepository customers;
  final ProductRepository products;
  final UtangRepository utang;
  final PaymentRepository payments;
  final ReversalRepository? reversals;
  @override
  State<CustomerUtangScreen> createState() => _CustomerUtangState();
}

class _CustomerUtangState extends State<CustomerUtangScreen> {
  late Future<CustomerDetails> data;
  int? visibleBalanceCentavos;
  String filter = 'All';
  @override
  void initState() {
    super.initState();
    reload();
    AppRefreshController.instance.addListener(_refreshDetails);
  }

  void _refreshDetails() {
    if (mounted) refreshDetailsNow();
  }

  @override
  void dispose() {
    AppRefreshController.instance.removeListener(_refreshDetails);
    super.dispose();
  }

  void reload() => data = widget.customers.details(widget.customerId);

  Future<void> refreshDetailsNow() async {
    final refreshed = await widget.customers.details(widget.customerId);
    if (!mounted) return;
    setState(() {
      data = Future.value(refreshed);
      visibleBalanceCentavos = null;
    });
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

  Future<void> newUtang(Customer customer) async {
    final products = await widget.products.searchActive();
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UtangProductsScreen(
          customer: customer,
          products: products,
          customers: widget.customers,
          utang: widget.utang,
        ),
      ),
    );
    if (mounted) setState(reload);
  }

  Future<void> _addExistingUtang(Customer customer) async {
    DateTime? originalDate;
    final amount = TextEditingController();
    final note = TextEditingController();
    var submitted = false, saving = false;
    String? error;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (_, set) => AlertDialog(
          scrollable: true,
          title: const Text('Add Existing UTANG Amount'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Use this for a balance the customer already owed before you started using the app. It does not create a sale or change stock.',
                ),
                const SizedBox(height: 16),
                TextField(
                  inputFormatters: [GuidedInput.money],
                  controller: amount,
                  onChanged: (_) => set(() {}),
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Existing UTANG amount',
                    prefixText: '₱ ',
                    errorText:
                        submitted &&
                            (parseMoneyCentavos(amount.text) == null ||
                                parseMoneyCentavos(amount.text)! <= 0)
                        ? 'Enter an amount greater than ₱0 (up to two decimals).'
                        : null,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: note,
                  decoration: const InputDecoration(
                    labelText: 'Note or reference (optional)',
                  ),
                ),
                _OriginalDateField(
                  date: originalDate,
                  latest: DateTime.now(),
                  onChanged: saving
                      ? null
                      : (date) => set(() => originalDate = date),
                ),
                if (error != null) Text(error!),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      final cents = parseMoneyCentavos(amount.text);
                      set(() => submitted = true);
                      if (cents == null || cents <= 0) {
                        await guideInput(
                          dialog,
                          'Check existing UTANG',
                          'Enter a positive unpaid balance, like 500 or 125.50.',
                          controller: amount,
                          action: 'Edit amount',
                        );
                        return;
                      }
                      set(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        await widget.utang.addExistingBalance(
                          originalDebtDate: originalDate,
                          customerId: customer.id,
                          amountCentavos: cents,
                          note: note.text,
                        );
                        if (dialog.mounted) Navigator.pop(dialog, true);
                      } catch (_) {
                        if (dialog.mounted) {
                          set(() {
                            saving = false;
                            error = 'Could not add the existing balance. Please retry.';
                          });
                        }
                      }
                    },
              child: const Text('Add Amount'),
            ),
          ],
        ),
      ),
    );
    if (result == true && mounted) await refreshDetailsNow();
  }

  @override
  Widget build(BuildContext context) => CustomerLayout(builder: _accountPage);

  Widget _accountPage(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Customer Account Details'),
      actions: [
        if (widget.utang.actorRole == 'OWNER')
          IconButton(
            tooltip: 'Export Statement',
            icon: const Icon(Icons.picture_as_pdf),
            onPressed: () => openUtangExport(
              context,
              UtangExportService(
                widget.utang.db,
                actorRole: widget.utang.actorRole,
              ),
              customerId: widget.customerId,
            ),
          ),
      ],
    ),
    body: FutureBuilder<CustomerDetails>(
      future: data,
      builder: (_, s) {
        if (s.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load this customer account.'),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => setState(reload),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        if (!s.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final d = s.data!;
        final currentBalance =
            visibleBalanceCentavos ?? d.customer.balanceCentavos;
        final breakdown = DebtBreakdown(d);
        return CustomerAccountDetailsView(
          details: d,
          currentBalanceCentavos: currentBalance,
          debtBreakdown: breakdown,
          outstandingCount: breakdown.remaining.values
              .where((due) => due > 0)
              .length,
          filter: filter,
          onFilterChanged: (value) => setState(() => filter = value),
          onEditProfile: () async {
            final changed = await showDialog<bool>(
              context: context,
              builder: (_) => CustomerFormScreen(
                repository: widget.customers,
                customer: d.customer,
                compact: true,
              ),
            );
            if (changed == true && mounted) await refreshDetailsNow();
          },
          onRecordPayment: () async {
            final ok = await showDialog<bool>(
              context: context,
              barrierDismissible: false,
              builder: (_) => Dialog(
                insetPadding: const EdgeInsets.all(16),
                clipBehavior: Clip.antiAlias,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 620,
                    maxHeight: 620,
                  ),
                  child: PaymentScreen(
                    customer: d.customer,
                    repository: widget.payments,
                    onRecorded: (amount) =>
                        applyCommittedPayment(currentBalance, amount),
                  ),
                ),
              ),
            );
            if (ok == true && mounted) await refreshDetailsNow();
          },
          onNewUtang: () => newUtang(d.customer),
          onAddExisting: () => _addExistingUtang(d.customer),
          onViewEntry: (entry) {
            if (entry.type == 'UTANG' && entry.utangTransactionId != null) {
              _showDetails(d, entry);
            } else if (entry.type == 'PAYMENT' && entry.paymentId != null) {
              _showPaymentDetails(entry, d.customer);
            }
          },
        );
      },
    ),
  );
  String _money(int c) => standardMoney(c);

  String _date(DateTime d) =>
      '${MaterialLocalizations.of(context).formatMediumDate(d)} • ${TimeOfDay.fromDateTime(d).format(context)}';
  Future<void> _showDetails(
    CustomerDetails details,
    CustomerLedgerEntry entry,
  ) {
    final ordered = details.ledger.toList()
      ..sort((a, b) {
        final time = a.occurredAt.compareTo(b.occurredAt);
        return time != 0 ? time : a.id.compareTo(b.id);
      });
    var previous = 0;
    for (final item in ordered) {
      if (item.id == entry.id) break;
      previous += item.amountCentavos;
    }
    return showDialog<void>(
      context: context,
      builder: (_) => UtangDetailsDialog(
        repository: widget.customers,
        transactionId: entry.utangTransactionId!,
        remaining: DebtBreakdown(details).remaining[entry.id],
        accountBalance: details.customer.balanceCentavos,
        originalDate: entry.originalDebtDate,
        dateRepository: widget.utang.actorRole == 'OWNER' ? widget.utang : null,
        previousCentavos: previous,
        resultingCentavos: previous + entry.amountCentavos,
        reversals: widget.reversals,
      ),
    );
  }

  Future<void> _reversePayment(CustomerLedgerEntry entry) async {
    final reason = TextEditingController(), pin = TextEditingController();
    String? error;
    String? pinError;
    var submitted = false, saving = false;
    final done = await showDialog<bool>(
      context: context,
      builder: (x) => StatefulBuilder(
        builder: (_, set) => AlertDialog(
          scrollable: true,
          title: const Text('Cancel Payment Record?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: reason,
                onChanged: (_) => set(() {}),
                decoration: InputDecoration(
                  labelText: 'Reason',
                  border: const OutlineInputBorder(),
                  errorText: submitted && reason.text.trim().isEmpty
                      ? 'Enter a reason.'
                      : null,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pin,
                onChanged: (_) => set(() => pinError = null),
                obscureText: true,
                inputFormatters: [GuidedInput.pin],
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Owner PIN',
                  border: const OutlineInputBorder(),
                  errorText:
                      pinError ??
                      (submitted && pin.text.trim().isEmpty
                          ? 'Enter the Owner PIN.'
                          : null),
                ),
              ),
              if (error != null) Text(error!),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(x, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
              ),
              onPressed: saving
                  ? null
                  : () async {
                      set(() => submitted = true);
                      if (reason.text.trim().isEmpty ||
                          pin.text.trim().isEmpty) {
                        return;
                      }
                      set(() => saving = true);
                      try {
                        final authorized =
                            await AuthService(widget.reversals!.db)
                                .verify(pin.text) ==
                            UserRole.owner;
                        if (!authorized) {
                          if (x.mounted) {
                            set(() {
                              saving = false;
                              pinError = 'Incorrect Owner PIN.';
                            });
                          }
                          return;
                        }
                        await widget.reversals!.reversePayment(
                          entry.paymentId!,
                          reason.text,
                          ownerPinAuthorized: true,
                        );
                        if (x.mounted) Navigator.pop(x, true);
                      } catch (e) {
                        if (x.mounted) {
                          set(() {
                            saving = false;
                            error = e is ReversalException
                                ? e.message
                                : 'Could not cancel payment.';
                          });
                        }
                      }
                    },
              child: const Text('Confirm Cancellation'),
            ),
          ],
        ),
      ),
    );
    if (done == true && mounted) setState(reload);
  }

  Future<void> _showPaymentDetails(
    CustomerLedgerEntry entry,
    Customer customer,
  ) async {
    final relation = widget.reversals == null
        ? null
        : await CorrectionRepository(widget.reversals!.db)
              .relationship('PAYMENT', entry.paymentId!);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('Payment Details'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                customer.fullName,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(_date(entry.occurredAt.toLocal())),
              Text(
                _money(entry.amountCentavos.abs()),
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              if (entry.paymentStatus == 'REVERSED')
                const Text('Status: Reversed'),
              if (relation != null)
                Text(
                  relation['original_entity_id'] == entry.paymentId
                      ? 'Status: ${DisplayLabels.status('CORRECTED')}\nA corrected payment was recorded.\nRecorded by: ${relation['actor_name'] ?? 'Not recorded'}\nFixed at: ${displayRecordDate(context, relation['occurred_at'])}\nReason: ${relation['reason']}'
                      : 'Status: ${DisplayLabels.status('POSTED')} • Replaces a corrected payment',
                ),
            ],
          ),
        ),
        actions: [
          if (relation == null &&
              widget.reversals != null &&
              entry.paymentStatus != 'REVERSED')
            TextButton(
              onPressed: () async {
                Navigator.pop(dialog);
                await _correctPayment(entry, customer);
              },
              child: const Text('Fix Payment Details'),
            ),
          if (relation == null &&
              widget.reversals != null &&
              entry.paymentStatus != 'REVERSED')
            TextButton(
              onPressed: () async {
                Navigator.pop(dialog);
                await _reversePayment(entry);
              },
              child: const Text('Cancel Payment Record'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _correctPayment(
    CustomerLedgerEntry entry,
    Customer customer,
  ) async {
    final amount = TextEditingController(),
        reason = TextEditingController(),
        pin = TextEditingController();
    String? error;
    var saving = false;
    var submitted = false;
    String? pinError;
    final done = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (_, set) {
          final cents = parseMoneyCentavos(amount.text);
          final maxPayment =
              customer.balanceCentavos + entry.amountCentavos.abs();
          final content = AlertDialog(
            scrollable: true,
            title: const Text('Fix Payment Details'),
            content: SizedBox(
              width: 520,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${customer.fullName}\nOriginal Payment: ${_money(entry.amountCentavos.abs())}',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    inputFormatters: [GuidedInput.money],
                    controller: amount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => set(() {}),
                    decoration: InputDecoration(
                      labelText: 'Updated Payment',
                      prefixText: '₱ ',
                      border: const OutlineInputBorder(),
                      errorText:
                          submitted &&
                              (cents == null ||
                                  cents <= 0 ||
                                  cents > maxPayment)
                          ? 'Enter ₱0.01 to ${standardMoney(maxPayment)}.'
                          : null,
                    ),
                  ),
                  Text(
                    'Resulting UTANG Balance: ${_money(maxPayment - (cents ?? 0))}',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reason,
                    onChanged: (_) => set(() {}),
                    decoration: InputDecoration(
                      labelText: 'Reason for this fix',
                      border: const OutlineInputBorder(),
                      errorText: submitted && reason.text.trim().isEmpty
                          ? 'Enter a reason.'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pin,
                    onChanged: (_) => set(() => pinError = null),
                    obscureText: true,
                    inputFormatters: [GuidedInput.pin],
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Owner PIN',
                      border: const OutlineInputBorder(),
                      errorText:
                          pinError ??
                          (submitted && pin.text.trim().isEmpty
                              ? 'Enter the Owner PIN.'
                              : null),
                    ),
                  ),
                  if (error != null) Text(error!),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dialog, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        set(() => submitted = true);
                        if (cents == null ||
                            cents <= 0 ||
                            cents > maxPayment ||
                            reason.text.trim().isEmpty ||
                            pin.text.trim().isEmpty) {
                          return;
                        }
                        set(() => saving = true);
                        try {
                          final authorized =
                              await AuthService(widget.reversals!.db)
                                  .verify(pin.text) ==
                              UserRole.owner;
                          if (!authorized) {
                            if (dialog.mounted) {
                              set(() {
                                saving = false;
                                pinError = 'Incorrect Owner PIN.';
                              });
                            }
                            return;
                          }
                          await CorrectionRepository(widget.reversals!.db)
                              .correctPayment(
                                originalId: entry.paymentId!,
                                correctedAmountCentavos: cents,
                                reason: reason.text,
                                ownerPinAuthorized: authorized,
                              );
                          if (dialog.mounted) Navigator.pop(dialog, true);
                        } catch (e) {
                          if (dialog.mounted) {
                            set(() {
                              saving = false;
                              error = e is CorrectionException
                                  ? e.message
                                  : 'Could not save payment changes.';
                            });
                          }
                        }
                      },
                child: const Text('Save Changes'),
              ),
            ],
          );
          return PageBackGuard(
            controllers: [amount, reason, pin],
            busy: saving,
            child: content,
          );
        },
      ),
    );
    if (done == true && mounted) setState(reload);
  }
}

class _OriginalDateField extends StatelessWidget {
  const _OriginalDateField({
    required this.date,
    required this.latest,
    required this.onChanged,
  });
  final DateTime? date;
  final DateTime latest;
  final ValueChanged<DateTime?>? onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: TextButton.icon(
          icon: const Icon(Icons.calendar_today_outlined),
          label: Text(
            date == null
                ? 'Set original debt date (optional)'
                : 'Original debt date · ${MaterialLocalizations.of(context).formatShortDate(date!)}',
          ),
          onPressed: onChanged == null
              ? null
              : () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: date ?? latest,
                    firstDate: DateTime(1900),
                    lastDate: latest,
                    helpText: 'Original debt date',
                  );
                  if (context.mounted && picked != null) onChanged!(picked);
                },
        ),
      ),
      if (date != null)
        IconButton(
          tooltip: 'Clear original date',
          icon: const Icon(Icons.clear),
          onPressed: onChanged == null ? null : () => onChanged!(null),
        ),
    ],
  );
}

class UtangDetailsDialog extends StatelessWidget {
  const UtangDetailsDialog({
    super.key,
    required this.repository,
    required this.transactionId,
    required this.previousCentavos,
    required this.resultingCentavos,
    this.remaining,
    this.accountBalance,
    this.originalDate,
    this.dateRepository,
    this.reversals,
  });
  final CustomerRepository repository;
  final int transactionId;
  final int previousCentavos, resultingCentavos;
  final int? remaining, accountBalance;
  final DateTime? originalDate;
  final UtangRepository? dateRepository;
  final ReversalRepository? reversals;
  @override
  Widget build(BuildContext context) => Dialog(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 680,
        maxHeight: MediaQuery.sizeOf(context).height * .86,
      ),
      child: FutureBuilder<Map<String, Object?>>(
        future: repository.utangDetails(transactionId),
        builder: (_, s) {
          if (!s.hasData) {
            return const SizedBox(
              height: 240,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final d = s.data!, items = d['items']! as List<Map<String, Object?>>;
          final isExistingBalance = d['is_existing_balance'] == 1;
          final note = (d['notes'] as String?)?.trim() ?? '';
          final at = DateTime.parse(d['occurred_at']! as String).toLocal();
          return Padding(
            padding: TabletTheme.pagePadding(context, 24),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _transactionSummary(
                    context,
                    d,
                    at,
                    note,
                    items,
                    isExistingBalance: isExistingBalance,
                  ),
                  if (d['status'] == 'REVERSED')
                    Chip(label: Text(DisplayLabels.status('REVERSED'))),
                  if (d['status'] == 'REVERSED')
                    FutureBuilder<Map<String, Object?>?>(
                      future: reversals?.cancellation(
                        utangTransactionId: transactionId,
                      ),
                      builder: (_, snapshot) {
                        final cancellation = snapshot.data;
                        if (cancellation == null) {
                          return const SizedBox.shrink();
                        }
                        return Text(
                          'Cancelled by: ${cancellation['actor_name'] ?? 'Not recorded'}\nCancelled at: ${displayRecordDate(context, cancellation['occurred_at'])}\nReason: ${cancellation['reason']}',
                        );
                      },
                    ),
                  if (reversals != null)
                    FutureBuilder<Map<String, Object?>?>(
                      future: CorrectionRepository(reversals!.db)
                          .relationship('UTANG', transactionId),
                      builder: (_, s) {
                        final r = s.data;
                        if (r == null) return const SizedBox.shrink();
                        return Text(
                          r['original_entity_id'] == transactionId
                              ? '${DisplayLabels.status('CORRECTED')} • A corrected sale was recorded.\nRecorded by: ${r['actor_name'] ?? 'Not recorded'}\nFixed at: ${displayRecordDate(context, r['occurred_at'])}\nReason: ${r['reason']}'
                              : 'This sale replaces a corrected entry.',
                        );
                      },
                    ),
                  const Divider(height: 28),
                  OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    overflowAlignment: OverflowBarAlignment.end,
                    spacing: 12,
                    overflowSpacing: 8,
                    children: [
                      if (reversals != null && d['status'] == 'POSTED') ...[
                        if (!isExistingBalance)
                          TextButton(
                            onPressed: () => _correct(context, d),
                            child: const Text('Fix details'),
                          ),
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: Theme.of(context)
                                .colorScheme
                                .error,
                          ),
                          onPressed: () => _cancel(
                            context,
                            isExistingBalance: isExistingBalance,
                          ),
                          child: const Text('Reverse transaction'),
                        ),
                      ],
                      FilledButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Done'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );

  Widget _transactionSummary(
    BuildContext context,
    Map<String, Object?> details,
    DateTime occurredAt,
    String note,
    List<Map<String, Object?>> items, {
    required bool isExistingBalance,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final localizations = MaterialLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isExistingBalance ? 'Existing UTANG' : 'UTANG Sale',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    details['full_name']! as String,
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(
                    'Recorded ${localizations.formatShortDate(occurredAt)} · ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(occurredAt))}',
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => Navigator.pop(context),
              tooltip: 'Close',
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        if (!isExistingBalance && items.isNotEmpty) ...[
          const SizedBox(height: 20),
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: colors.outlineVariant),
              borderRadius: BorderRadius.circular(12),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ColoredBox(
                  color: colors.surfaceContainerLow,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Text(
                      'Products on UTANG',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                ),
                for (final (index, item) in items.indexed) ...[
                  if (index > 0) const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item['product_name_snapshot']! as String,
                                style: theme.textTheme.titleSmall,
                              ),
                              Text(
                                _snapshotSubtitle(item),
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            standardMoney(item['line_total_centavos']! as int),
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: colors.onSurface),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    spacing: 12,
                    overflowSpacing: 4,
                    children: [
                      const Text(
                        'Amount added',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        standardMoney(details['total_centavos']! as int),
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: theme.brightness == Brightness.dark
                              ? Colors.amber.shade300
                              : const Color(0xff965000),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  _balance('Previous balance', standardMoney(previousCentavos)),
                  _balance(
                    isExistingBalance
                        ? 'Balance after entry'
                        : 'Balance after sale',
                    standardMoney(resultingCentavos),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (details['status'] == 'POSTED' && remaining != null) ...[
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text('Payment status', style: theme.textTheme.titleMedium),
              DebtBadge(
                remaining == 0
                    ? 'Fully paid'
                    : remaining! < (details['total_centavos'] as int)
                    ? 'Partially paid'
                    : 'Unpaid',
                remaining == 0 ? DebtBand.settled : DebtBand.follow,
              ),
            ],
          ),
          _balance(
            'Amount paid',
            standardMoney((details['total_centavos'] as int) - remaining!),
          ),
          _balance('Remaining on this entry', standardMoney(remaining!)),
          if (accountBalance != null)
            _balance('Current account balance', standardMoney(accountBalance!)),
        ],
        if (isExistingBalance) ...[
          _balance(
            'Original debt date',
            originalDate == null
                ? 'Unknown'
                : localizations.formatShortDate(originalDate!),
          ),
          if (dateRepository != null && details['status'] == 'POSTED')
            _OriginalDateField(
              date: originalDate,
              latest: occurredAt,
              onChanged: (date) async {
                try {
                  await dateRepository!.setOriginalDate(transactionId, date);
                  if (context.mounted) Navigator.pop(context);
                } catch (_) {
                  if (context.mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Could not save the original date.'),
                      ),
                    );
                }
              },
            ),
        ],
        if (note.isNotEmpty) ...[
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Note or reference',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(note),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _cancel(
    BuildContext context, {
    required bool isExistingBalance,
  }) async {
    final reason = TextEditingController(), pin = TextEditingController();
    String? error;
    String? pinError;
    var submitted = false, saving = false;
    final done = await showDialog<bool>(
      context: context,
      builder: (x) => StatefulBuilder(
        builder: (_, set) => AlertDialog(
          scrollable: true,
          title: Text(
            isExistingBalance
                ? 'Reverse existing UTANG entry?'
                : 'Reverse UTANG sale?',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: reason,
                onChanged: (_) => set(() {}),
                decoration: InputDecoration(
                  labelText: 'Reason',
                  border: const OutlineInputBorder(),
                  errorText: submitted && reason.text.trim().isEmpty
                      ? 'Enter a reason.'
                      : null,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pin,
                onChanged: (_) => set(() => pinError = null),
                obscureText: true,
                inputFormatters: [GuidedInput.pin],
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Owner PIN',
                  border: const OutlineInputBorder(),
                  errorText:
                      pinError ??
                      (submitted && pin.text.trim().isEmpty
                          ? 'Enter the Owner PIN.'
                          : null),
                ),
              ),
              if (error != null) Text(error!),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(x, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
              ),
              onPressed: saving
                  ? null
                  : () async {
                      set(() => submitted = true);
                      if (reason.text.trim().isEmpty ||
                          pin.text.trim().isEmpty) {
                        return;
                      }
                      set(() => saving = true);
                      try {
                        final authorized =
                            await AuthService(reversals!.db).verify(pin.text) ==
                            UserRole.owner;
                        if (!authorized) {
                          if (x.mounted) {
                            set(() {
                              saving = false;
                              pinError = 'Incorrect Owner PIN.';
                            });
                          }
                          return;
                        }
                        await reversals!.reverseUtang(
                          transactionId,
                          reason.text,
                          ownerPinAuthorized: true,
                        );
                        if (x.mounted) {
                          Navigator.pop(x, true);
                        }
                      } catch (e) {
                        if (x.mounted) {
                          set(() {
                            saving = false;
                            error = e is ReversalException
                                ? e.message
                                : (isExistingBalance
                                      ? 'Could not cancel the existing UTANG entry.'
                                      : 'Could not cancel UTANG sale.');
                          });
                        }
                      }
                    },
              child: const Text('Reverse transaction'),
            ),
          ],
        ),
      ),
    );
    if (done == true && context.mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> _correct(
    BuildContext context,
    Map<String, Object?> details,
  ) async {
    final db = reversals!.db;
    final products = await db.rawQuery(CorrectionLines.productsSql);
    final customers = await db.query(
      'customers',
      where: 'is_archived=0',
      orderBy: 'full_name COLLATE NOCASE',
    );
    if (!context.mounted) return;
    final originalItems = details['items']! as List<Map<String, Object?>>;
    final lines = CorrectionLines(originalItems, products);
    final quantities = lines.quantities;
    final names = lines.names;
    var customerId = details['customer_id']! as int;
    int? addId = products.isEmpty ? null : products.first['id']! as int;
    final reason = TextEditingController(), pin = TextEditingController();
    String? error;
    var saving = false;
    var submitted = false;
    String? pinError;
    final done = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (_, set) => AlertDialog(
          title: const Text('Fix UTANG Sale Details'),
          content: SizedBox(
            width: 680,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ORIGINAL UTANG SALE — ${displayRecordReference(details['reference']! as String)}\n${details['full_name']} • ${standardMoney(details['total_centavos']! as int)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const Divider(),
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: customerId,
                    decoration: const InputDecoration(labelText: 'Customer'),
                    items: customers
                        .map(
                          (c) => DropdownMenuItem(
                            value: c['id']! as int,
                            child: Text(c['full_name']! as String),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => customerId = v!,
                  ),
                  ...quantities.keys.toList().map(
                    (id) => Row(
                      children: [
                        Expanded(child: Text(names[id] ?? 'Product')),
                        IconButton(
                          onPressed: quantities[id]! > 1
                              ? () => set(
                                  () => quantities[id] = quantities[id]! - 1,
                                )
                              : null,
                          icon: const Icon(Icons.remove),
                        ),
                        Text('${quantities[id]}'),
                        IconButton(
                          onPressed: () =>
                              set(() => quantities[id] = quantities[id]! + 1),
                          icon: const Icon(Icons.add),
                        ),
                        IconButton(
                          onPressed: () => set(() => quantities.remove(id)),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                  ),
                  if (products.isNotEmpty)
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            isExpanded: true,
                            initialValue: addId,
                            decoration: const InputDecoration(
                              labelText: 'Add product',
                            ),
                            items: products
                                .map(
                                  (p) => DropdownMenuItem(
                                    value: p['id']! as int,
                                    child: Text(p['name']! as String),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) => addId = v,
                          ),
                        ),
                        IconButton(
                          onPressed: () => set(() {
                            if (addId != null) {
                              quantities.update(
                                addId!,
                                (v) => v + 1,
                                ifAbsent: () => 1,
                              );
                            }
                          }),
                          icon: const Icon(Icons.add_circle),
                        ),
                      ],
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reason,
                    onChanged: (_) => set(() {}),
                    decoration: InputDecoration(
                      labelText: 'Reason for this fix',
                      border: const OutlineInputBorder(),
                      errorText: submitted && reason.text.trim().isEmpty
                          ? 'Enter a reason.'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pin,
                    onChanged: (_) => set(() => pinError = null),
                    obscureText: true,
                    inputFormatters: [GuidedInput.pin],
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Owner PIN',
                      border: const OutlineInputBorder(),
                      errorText:
                          pinError ??
                          (submitted && pin.text.trim().isEmpty
                              ? 'Enter the Owner PIN.'
                              : null),
                    ),
                  ),
                  if (error != null) Text(error!),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      set(() => submitted = true);
                      if (quantities.isEmpty) {
                        set(
                          () => error = 'Keep at least one item in the sale.',
                        );
                        return;
                      }
                      if (reason.text.trim().isEmpty ||
                          pin.text.trim().isEmpty) {
                        return;
                      }
                      set(() => saving = true);
                      try {
                        final authorized =
                            await AuthService(db).verify(pin.text) ==
                            UserRole.owner;
                        if (!authorized) {
                          if (dialog.mounted) {
                            set(() {
                              saving = false;
                              pinError = 'Incorrect Owner PIN.';
                            });
                          }
                          return;
                        }
                        await CorrectionRepository(db).correctUtang(
                          originalId: transactionId,
                          corrected: UtangDraft(
                            customerId: customerId,
                            items: quantities.entries.map(lines.draft).toList(),
                          ),
                          reason: reason.text,
                          ownerPinAuthorized: authorized,
                        );
                        if (dialog.mounted) Navigator.pop(dialog, true);
                      } catch (e) {
                        if (dialog.mounted) {
                          set(() {
                            saving = false;
                            error = e is CorrectionException
                                ? e.message
                                : 'Could not save UTANG sale changes.';
                          });
                        }
                      }
                    },
              child: const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );
    if (done == true && context.mounted) Navigator.pop(context);
  }

  String _snapshotQuantity(Map<String, Object?> x) {
    final value =
        (x['selling_quantity_value'] as int?) ?? x['quantity']! as int;
    final scale = (x['selling_quantity_scale'] as int?) ?? 1;
    return scale == 1
        ? '$value'
        : (value / scale)
              .toStringAsFixed(3)
              .replaceFirst(RegExp(r'0+$'), '')
              .replaceFirst(RegExp(r'\.$'), '');
  }

  String _snapshotSubtitle(Map<String, Object?> x) {
    if (x['selling_quantity_value'] == null) {
      return '${x['quantity']} × ${_money(x['unit_price_centavos']! as int)}';
    }
    return '${_snapshotQuantity(x)} ${x['selling_option_name_snapshot'] ?? 'Piece'} × ${_money((x['selling_unit_price_centavos'] as int?) ?? x['unit_price_centavos']! as int)}';
  }

  String _money(int centavos) => standardMoney(centavos);

  Widget _balance(String label, String value) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(child: Text(label)),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}
