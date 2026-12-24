import 'daily_sales_screen.dart';

import 'package:tindahan_ni_embi/widgets/input_guidance.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../widgets/app_back_navigation.dart';

import '../../../models/product.dart';
import '../../../core/formatters/number_format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/utang_draft.dart';
import '../../../models/product_unit.dart';
import '../../../models/payment_method.dart';
import '../../../repositories/cash_sale_repository.dart';
import '../../../repositories/reversal_repository.dart';
import '../../../repositories/product_unit_repository.dart';
import '../../../repositories/sale_draft_repository.dart';
import '../../../widgets/app_search_field.dart';
import '../../../widgets/app_alerts.dart';
import '../../../widgets/product_grid_delegate.dart';
import '../../../widgets/product_image.dart';
import '../../transactions/product_selection_controller.dart';
import 'sale_details_screen.dart';
import 'sale_history_dialog.dart';
import '../../help/help_button.dart';
import '../../help/help_content.dart';

class CashSaleScreen extends StatefulWidget {
  const CashSaleScreen({
    super.key,
    required this.products,
    this.repository,
    this.saveSale,
    this.loadProducts,
    this.embedded = false,
    this.phoneShell = false,
    this.tabletCatalogColumns,
    this.onUtang,
    this.categoryNames = const {},
    this.frequentProductNames = const {},
    this.frequentProductIds = const [],
    this.selectaProductIds = const {},
    this.reversals,
    this.drafts,
    this.onPhoneDetailVisibilityChanged,
    this.cashServicesLauncher,
  }) : assert(repository != null || saveSale != null);
  final List<Product> products;
  final CashSaleRepository? repository;
  final Future<int> Function(List<UtangItemDraft>)? saveSale;
  final Future<List<Product>> Function()? loadProducts;
  final bool embedded;
  // The tablet sidebar can leave a phone-sized workspace.
  final bool phoneShell;
  final int? tabletCatalogColumns;
  final Future<bool> Function(List<UtangItemDraft>)? onUtang;
  final Map<int, String> categoryNames;
  final Set<String> frequentProductNames;
  final List<int> frequentProductIds;
  final Set<int> selectaProductIds;
  final ReversalRepository? reversals;
  final SaleDraftRepository? drafts;
  final ValueChanged<bool>? onPhoneDetailVisibilityChanged;
  final Widget? cashServicesLauncher;
  @override
  State<CashSaleScreen> createState() => _State();
}

class _State extends State<CashSaleScreen> {
  late ProductSelectionController c;
  late List<Product> products;
  final _search = TextEditingController();
  final _catalogKey = GlobalKey();
  String filter = 'ALL';
  bool saving = false;
  SalesHistoryEntry? lastTransaction;
  int todaySalesTotal = 0;
  int todayTransactionCount = 0;
  Map<int, List<SellingOption>> options = const {};
  int _optionsRevision = 0;
  Future<void> _draftWrite = Future.value();
  final _cartScroll = ScrollController();
  final _cartViewport = GlobalKey();
  final _cartKeys = <String, GlobalKey>{};
  Timer? _feedbackTimer;
  String? _highlightedLine;
  String? _cartFeedback;
  bool _phoneCartOpen = false;
  CashSaleResult? _phoneCompletedSale;
  PaymentMethod _phonePaymentMethod = PaymentMethod.cash;
  bool _utangSubmitting = false;
  final Set<int> _addingProducts = {};

  double get _textScale =>
      math.max(1, MediaQuery.textScalerOf(context).scale(14) / 14);

  // Embedded Sales gets its device layout from the shell before navigation
  // takes space. Only catalog density depends on the remaining workspace.
  bool get _phoneLayout =>
      widget.embedded ? widget.phoneShell : _compactCatalog;

  bool get _compactCatalog {
    final size = MediaQuery.sizeOf(context);
    return widget.phoneShell ||
        size.width < 840 * _textScale ||
        size.height < 540 * _textScale;
  }

  void _showPhoneCart() {
    if (saving || c.lines.isEmpty) return;
    setState(() => _phoneCartOpen = true);
    widget.onPhoneDetailVisibilityChanged?.call(true);
  }

  void _closePhoneDetail() {
    setState(() {
      if (_phoneCompletedSale != null) {
        _phonePaymentMethod = PaymentMethod.cash;
      }
      _phoneCartOpen = false;
      _phoneCompletedSale = null;
    });
    widget.onPhoneDetailVisibilityChanged?.call(false);
  }

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    _cartScroll.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    products = widget.products.where((x) => !x.isArchived).toList();
    c = ProductSelectionController(products);
    _loadSummary();
    _loadOptions();
    _restoreDraft();
  }

  Future<void> _restoreDraft() async {
    final repository = widget.drafts;
    if (repository == null) return;
    final lines = await repository.load(products);
    if (!mounted || lines.isEmpty) return;
    setState(() => c.restore(lines));
    await _loadOptions();
  }

  void _changeCart(VoidCallback change) {
    final previous = {for (final line in c.lines) line.key: line.baseQuantity};
    try {
      setState(change);
    } on StateError {
      guideInput(
        context,
        'Insufficient stock',
        'This quantity exceeds the remaining stock. Reduce the quantity in your cart or choose another product.',
        action: 'Review cart',
      );
      return;
    }
    _cartKeys.removeWhere((key, _) => !c.lines.any((line) => line.key == key));
    for (final line in c.lines) {
      if (line.baseQuantity > (previous[line.key] ?? 0)) {
        _highlightedLine = line.key;
        _cartFeedback =
            '${line.product.name} ${previous.containsKey(line.key) ? 'updated' : 'added'} → ${line.displayQuantity}';
        _feedbackTimer?.cancel();
        _feedbackTimer = Timer(const Duration(seconds: 2), () {
          if (mounted) {
            setState(() {
              _highlightedLine = null;
              _cartFeedback = null;
            });
          }
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_cartScroll.hasClients) return;
          final itemContext = _cartKeys[line.key]?.currentContext;
          final item = itemContext?.findRenderObject();
          final viewport = _cartViewport.currentContext?.findRenderObject();
          if (item is RenderBox && viewport is RenderBox) {
            final top = item.localToGlobal(Offset.zero).dy;
            final visibleTop = viewport.localToGlobal(Offset.zero).dy;
            if (top < visibleTop ||
                top + item.size.height > visibleTop + viewport.size.height) {
              Scrollable.ensureVisible(
                itemContext!,
                duration: const Duration(milliseconds: 220),
                alignment: top < visibleTop ? 0 : 1,
              );
            }
          }
        });
        break;
      }
    }
    if (c.lines.isEmpty) {
      _highlightedLine = null;
      _cartFeedback = null;
    }
    final repository = widget.drafts;
    if (repository != null) {
      final snapshot = List<SaleCartLine>.of(c.lines);
      _draftWrite = _draftWrite
          .then((_) => repository.save(snapshot))
          .catchError((Object error, StackTrace stack) {
            if (mounted) {
              showFriendlyError(
                context,
                title: 'Could Not Save Current Sale',
                message: 'The cart is still open, but it could not be saved for recovery.',
              );
            }
          });
    }
  }

  Future<void> _clearSavedDraft() async {
    await _draftWrite;
    await widget.drafts?.clear();
  }

  @override
  void reassemble() {
    super.reassemble();
    _refreshCatalog();
  }

  Future<void> _refreshCatalog() async {
    final loader = widget.loadProducts;
    if (loader == null) return;
    final active = (await loader()).where((x) => !x.isArchived).toList();
    if (!mounted) return;
    setState(() {
      products = active;
      c = ProductSelectionController(products);
      options = const {};
    });
    await _loadOptions();
  }

  @override
  void didUpdateWidget(covariant CashSaleScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final active = widget.products.where((x) => !x.isArchived).toList();
    if (!identical(widget.products, oldWidget.products)) {
      final lines = c.lines;
      products = active;
      c = ProductSelectionController(products);
      c.restore(
        lines
            .where((line) => active.any((p) => p.id == line.product.id))
            .map(
              (line) => SaleCartLine(
                product: active.firstWhere((p) => p.id == line.product.id),
                option: line.option,
                quantityValue: line.quantityValue,
                quantityScale: line.quantityScale,
              ),
            ),
      );
      options = const {};
      _loadOptions();
    }
  }

  Future<void> _loadOptions() async {
    final revision = ++_optionsRevision;
    final repository = widget.repository;
    if (repository == null) return;
    final units = ProductUnitRepository(repository.db);
    final loaded = await units.catalogOptions(products.map((p) => p.id));
    if (mounted && revision == _optionsRevision) {
      final refreshed = <SaleCartLine>[];
      for (final line in c.lines) {
        final product = products
            .where((p) => p.id == line.product.id)
            .firstOrNull;
        if (product == null) continue;
        final option = line.option.id < 0
            ? SellingOption(
                id: line.option.id,
                productId: product.id,
                name: line.option.name,
                baseQuantity: line.option.baseQuantity,
                priceCentavos: product.sellingPriceCentavos,
                isDefault: true,
              )
            : loaded[product.id]
                  ?.where((o) => o.id == line.option.id)
                  .firstOrNull;
        if (option == null) continue;
        refreshed.add(
          SaleCartLine(
            product: product,
            option: option,
            quantityValue: line.quantityValue,
            quantityScale: line.quantityScale,
          ),
        );
      }
      setState(() {
        options = loaded;
        c.restore(refreshed);
      });
    }
  }

  Future<void> _addProduct(Product product) async {
    if (!_addingProducts.add(product.id)) return;
    try {
      await _addProductUnlocked(product);
    } finally {
      _addingProducts.remove(product.id);
    }
  }

  Future<void> _addProductUnlocked(Product product) async {
    if (saving || _utangSubmitting) return;
    if (product.currentQuantity <= 0) {
      await showStockAlert(context, product.name, product.currentQuantity);
      return;
    }
    List<SellingOption> choices;
    if (options.containsKey(product.id)) {
      choices = options[product.id]!;
    } else if (widget.repository != null) {
      try {
        choices = await ProductUnitRepository(widget.repository!.db)
            .sellingOptions(product.id);
      } catch (_) {
        if (mounted) {
          await showFriendlyError(
            context,
            title: 'Could Not Load Selling Options',
            message: 'Please try this product again in a moment.',
          );
        }
        return;
      }
      if (!mounted) return;
    } else {
      choices = const <SellingOption>[];
    }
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
      _changeCart(() => c.add(product, usable.single));
      return;
    }
    if (_compactCatalog) {
      final result = await _phoneOptionSheet(product, usable);
      if (result != null && mounted) {
        _changeCart(
          () => c.add(
            product,
            result.option,
            quantityValue: result.value,
            quantityScale: result.scale,
          ),
        );
      }
      return;
    }
    var selected = usable.where((x) => x.isDefault).firstOrNull ?? usable.first;
    final quantity = TextEditingController(text: '1');
    String? error;
    final result = await showDialog<({SellingOption option, int value, int scale})>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          title: Text(product.name),
          content: SizedBox(
            width: 430,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<SellingOption>(
                  isExpanded: true,
                  initialValue: selected,
                  decoration: const InputDecoration(
                    labelText: 'How do you sell this product?',
                  ),
                  items: usable
                      .map(
                        (x) => DropdownMenuItem(
                          value: x,
                          child: Text('${x.name} — ${money(x.priceCentavos)}'),
                        ),
                      )
                      .toList(),
                  onChanged: (x) {
                    if (x != null) {
                      setDialogState(() {
                        selected = x;
                        error = null;
                      });
                    }
                  },
                ),
                const SizedBox(height: 14),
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
                const SizedBox(height: 10),
                Text(
                  '1 ${selected.name} uses ${selected.baseQuantity} ${product.baseUnitLabel}',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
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
                      .fold<int>(0, (total, line) => total + line.baseQuantity);
                  final available = product.currentQuantity - reserved;
                  if (parsed.value * selected.baseQuantity ~/ parsed.scale >
                      available) {
                    guideStock(
                      dialogContext,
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
                  Navigator.pop(dialogContext, (
                    option: selected,
                    value: parsed.value,
                    scale: parsed.scale,
                  ));
                } on FormatException catch (e) {
                  setDialogState(() => error = e.message);
                }
              },
              child: const Text('Add to Sale'),
            ),
          ],
        ),
      ),
    );
    if (result != null && mounted) {
      try {
        _changeCart(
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

  Future<({SellingOption option, int value, int scale})?> _phoneOptionSheet(
    Product product,
    List<SellingOption> usable,
  ) async {
    var selected = usable.where((x) => x.isDefault).firstOrNull ?? usable.first;
    final quantity = TextEditingController(text: '1');
    String? error;
    final result =
        await showModalBottomSheet<
          ({SellingOption option, int value, int scale})
        >(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          builder: (sheetContext) => StatefulBuilder(
            builder: (_, setSheetState) {
              final measured =
                  (product.baseUnitCode == 'GRAM' ||
                      product.baseUnitCode == 'MILLILITER') &&
                  selected.baseQuantity == 1000;
              ({int value, int scale})? parsed;
              try {
                parsed = parseSaleQuantity(quantity.text, measured: measured);
              } on FormatException {
                // Keep the preview blank until a valid quantity is entered.
              }
              final total = parsed == null
                  ? 0
                  : (selected.priceCentavos * parsed.value +
                            parsed.scale ~/ 2) ~/
                        parsed.scale;
              void adjust(int direction) {
                final current = double.tryParse(quantity.text) ?? 0;
                final next = current + (measured ? .25 : 1) * direction;
                quantity.text = next <= 0
                    ? (measured ? '0.25' : '1')
                    : measured
                    ? next
                          .toStringAsFixed(3)
                          .replaceFirst(RegExp(r'0+$'), '')
                          .replaceFirst(RegExp(r'\.$'), '')
                    : next.toInt().toString();
                setSheetState(() => error = null);
              }

              return Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight:
                        (MediaQuery.sizeOf(sheetContext).height -
                            MediaQuery.viewInsetsOf(sheetContext).bottom) *
                        .85,
                  ),
                  child: Center(
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                SizedBox(
                                  width: 58,
                                  height: 58,
                                  child: ProductImage(path: product.photoPath),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        product.name,
                                        style: Theme.of(sheetContext)
                                            .textTheme
                                            .titleLarge,
                                      ),
                                      const Text('Select selling option'),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Close',
                                  onPressed: () => Navigator.pop(sheetContext),
                                  icon: const Icon(Icons.close),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Selling Option',
                              style: Theme.of(sheetContext)
                                  .textTheme
                                  .titleSmall,
                            ),
                            const SizedBox(height: 6),
                            for (final option in usable)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 7),
                                child: Material(
                                  color: selected.id == option.id
                                      ? Theme.of(sheetContext)
                                            .colorScheme
                                            .primaryContainer
                                      : Theme.of(sheetContext)
                                            .colorScheme
                                            .surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(12),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => setSheetState(() {
                                      selected = option;
                                      quantity.text = '1';
                                      error = null;
                                    }),
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Row(
                                        children: [
                                          Icon(
                                            selected.id == option.id
                                                ? Icons.radio_button_checked
                                                : Icons.radio_button_unchecked,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(child: Text(option.name)),
                                          Text(
                                            money(option.priceCentavos),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            const SizedBox(height: 10),
                            Text(
                              measured ? 'Quantity (kg)' : 'Quantity',
                              style: Theme.of(sheetContext)
                                  .textTheme
                                  .titleSmall,
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                IconButton.filledTonal(
                                  onPressed: () => adjust(-1),
                                  icon: const Icon(Icons.remove),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    inputFormatters: [
                                      measured
                                          ? GuidedInput.measured
                                          : GuidedInput.whole,
                                    ],
                                    controller: quantity,
                                    textAlign: TextAlign.center,
                                    keyboardType:
                                        TextInputType.numberWithOptions(
                                          decimal: measured,
                                        ),
                                    onChanged: (_) =>
                                        setSheetState(() => error = null),
                                    decoration: InputDecoration(
                                      errorText: error,
                                      border: const OutlineInputBorder(),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconButton.filled(
                                  onPressed: () => adjust(1),
                                  icon: const Icon(Icons.add),
                                ),
                              ],
                            ),
                            if (measured) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                children: [
                                  for (final amount in const [
                                    '0.25',
                                    '0.5',
                                    '1',
                                    '2',
                                    '5',
                                  ])
                                    ActionChip(
                                      label: Text(amount),
                                      onPressed: () => setSheetState(() {
                                        quantity.text = amount;
                                        error = null;
                                      }),
                                    ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 8),
                            Text('Available stock: ${_stockText(product)}'),
                            const Divider(height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Total',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  money(total),
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () {
                                try {
                                  final chosen = parseSaleQuantity(
                                    quantity.text,
                                    measured: measured,
                                  );
                                  if (chosen.value *
                                          selected.baseQuantity %
                                          chosen.scale !=
                                      0) {
                                    throw const FormatException(
                                      'Quantity cannot be converted exactly.',
                                    );
                                  }
                                  final reserved = c.lines
                                      .where(
                                        (line) => line.product.id == product.id,
                                      )
                                      .fold<int>(
                                        0,
                                        (sum, line) => sum + line.baseQuantity,
                                      );
                                  if (reserved +
                                          chosen.value *
                                              selected.baseQuantity ~/
                                              chosen.scale >
                                      product.currentQuantity) {
                                    guideStock(
                                      sheetContext,
                                      quantity,
                                      product.currentQuantity - reserved,
                                      selected.baseQuantity,
                                      selected.name,
                                      measured,
                                    ).then((_) {
                                      if (sheetContext.mounted)
                                        setSheetState(() => error = null);
                                    });
                                    return;
                                  }
                                  Navigator.pop(sheetContext, (
                                    option: selected,
                                    value: chosen.value,
                                    scale: chosen.scale,
                                  ));
                                } on FormatException catch (e) {
                                  setSheetState(() => error = e.message);
                                }
                              },
                              child: const Text('Add to Sale'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
    quantity.dispose();
    return result;
  }

  Future<void> _loadSummary() async {
    if (widget.repository == null) return;
    final values = await Future.wait<Object?>([
      widget.repository!.latestTransaction(),
      widget.repository!.dailySummary(),
    ]);
    if (mounted) {
      final today = values[1]! as ({int total, int count});
      setState(() {
        lastTransaction = values[0] as SalesHistoryEntry?;
        todaySalesTotal = today.total;
        todayTransactionCount = today.count;
      });
    }
  }

  String money(int cents) => standardMoney(cents);

  bool _reviewingSale = false;
  String? _lastCart;
  DateTime? _lastPosted;

  Future<void> save() async {
    if (saving || _reviewingSale || _utangSubmitting || c.totalCentavos == 0)
      return;
    _reviewingSale = true;
    try {
      await _reviewAndSave();
    } finally {
      _reviewingSale = false;
    }
  }

  Future<void> _reviewAndSave() async {
    final signature =
        (c.lines
                .map(
                  (line) =>
                      '${line.key}/${line.baseQuantity}/${line.lineTotalCentavos}',
                )
                .toList()
              ..sort())
            .join('|');
    if (_lastCart == signature &&
        _lastPosted != null &&
        DateTime.now().difference(_lastPosted!) < const Duration(seconds: 30)) {
      final separate = await guideInput(
        context,
        'Possible duplicate sale',
        'The same items and quantities were sold less than 30 seconds ago. Check the last receipt before continuing.',
        action: 'Review cart',
        suggestion: 'New sale',
      );
      if (!mounted || !separate) return;
    }
    var paymentMethod = _phonePaymentMethod;
    final saleTotal = c.totalCentavos;
    var received = (saleTotal / 100).toStringAsFixed(2);
    final receivedController = TextEditingController(text: received);
    int receivedCents() {
      return parseMoneyCentavos(received) ?? 0;
    }

    var switchToCredit = false;
    var confirmed = false;
    var reference = '';
    final yes = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (x) => StatefulBuilder(
        builder: (_, setDialog) => AlertDialog(
          scrollable: true,
          title: const Row(
            children: [
              Icon(Icons.receipt_long),
              SizedBox(width: 10),
              Expanded(child: Text('Review Sale')),
            ],
          ),
          contentPadding: const EdgeInsets.fromLTRB(24, 14, 24, 16),
          content: SizedBox(
            width: 560,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!_phoneLayout)
                  SegmentedButton<PaymentMethod>(
                    segments: const [
                      ButtonSegment(
                        value: PaymentMethod.cash,
                        icon: Icon(Icons.payments_outlined),
                        label: Text('Cash'),
                      ),
                      ButtonSegment(
                        value: PaymentMethod.gcash,
                        icon: Icon(Icons.phone_android),
                        label: Text('GCash'),
                      ),
                      ButtonSegment(
                        value: PaymentMethod.maya,
                        icon: Icon(Icons.account_balance_wallet_outlined),
                        label: Text('Maya'),
                      ),
                    ],
                    selected: {paymentMethod},
                    onSelectionChanged: (value) =>
                        setDialog(() => paymentMethod = value.single),
                  ),
                if (paymentMethod != PaymentMethod.cash) ...[
                  const SizedBox(height: 10),
                  TextField(
                    inputFormatters: [GuidedInput.reference],
                    onChanged: (value) => reference = value,
                    decoration: InputDecoration(
                      labelText: paymentMethod == PaymentMethod.maya
                          ? 'Maya Reference (optional)'
                          : 'GCash Reference (optional)',
                      prefixIcon: Icon(Icons.tag),
                    ),
                  ),
                ],
                const Divider(),
                for (var i = 0; i < c.lines.length; i++) ...[
                  if (i > 0) const Divider(height: 12),
                  Builder(
                    builder: (_) {
                      final line = c.lines[i], p = line.product;
                      return Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${line.quantityText}${line.option.id < 0 ? '' : ' ${line.option.name}'} × ${money(line.option.priceCentavos)}',
                                ),
                              ],
                            ),
                          ),
                          Text(
                            money(line.lineTotalCentavos),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      );
                    },
                  ),
                ],
                const Divider(),
                if (paymentMethod == PaymentMethod.cash)
                  Column(
                    children: [
                      TextFormField(
                        inputFormatters: [GuidedInput.money],
                        controller: receivedController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onTap: () {
                          if (receivedController.text.isNotEmpty) {
                            receivedController.selection = TextSelection(
                              baseOffset: 0,
                              extentOffset: receivedController.text.length,
                            );
                          }
                        },
                        onChanged: (value) => setDialog(() => received = value),
                        decoration: InputDecoration(
                          labelText: 'Amount received',
                          prefixText: '₱ ',
                          errorText: receivedCents() < saleTotal
                              ? 'Amount must cover the total'
                              : null,
                          helperText:
                              'Change: ${money((receivedCents() - saleTotal).clamp(0, 1 << 53))}',
                        ),
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'QUICK CASH AMOUNT',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => setDialog(() {
                              received = (saleTotal / 100).toStringAsFixed(2);
                              receivedController.text = received;
                            }),
                            icon: const Icon(
                              Icons.check_circle_outline,
                              size: 18,
                            ),
                            label: const Text('Exact amount'),
                          ),
                          for (final cents in const [
                            2000,
                            5000,
                            10000,
                            20000,
                            50000,
                            100000,
                          ])
                            OutlinedButton(
                              onPressed: () => setDialog(() {
                                received = (cents / 100).toStringAsFixed(0);
                                receivedController.text = received;
                              }),
                              child: Text(money(cents)),
                            ),
                        ],
                      ),
                    ],
                  ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'TOTAL',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      money(c.totalCentavos),
                      style: TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(x, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed:
                  paymentMethod == PaymentMethod.cash &&
                      receivedCents() < saleTotal
                  ? () async {
                      final change = await guideInput(
                        x,
                        'Check cash received',
                        'Sale total ${money(saleTotal)}. Short by ${money(saleTotal - receivedCents())}. Enter the actual cash received.${widget.onUtang == null ? '' : ' Switching to UTANG puts the entire sale on credit. Return any cash received first.'}',
                        action: 'Edit cash',
                        controller: receivedController,
                        suggestion: widget.onUtang == null
                            ? null
                            : 'Switch to UTANG',
                      );
                      if (change && x.mounted) {
                        switchToCredit = true;
                        Navigator.pop(x, false);
                      }
                    }
                  : () async {
                      if (confirmed) return;
                      confirmed = true;
                      final repo = widget.repository;
                      if (repo != null &&
                          paymentMethod != PaymentMethod.cash &&
                          reference.isNotEmpty) {
                        final receipt = (paymentMethod, reference);
                        final approved = await reviewReference(
                          x,
                          repo.db,
                          paymentMethod,
                          reference,
                        );
                        if (!x.mounted) return;
                        if (!approved ||
                            receipt != (paymentMethod, reference)) {
                          confirmed = false;
                          return;
                        }
                      }
                      Navigator.pop(x, true);
                    },
              child: const Text('Complete Sale'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (switchToCredit) {
      await checkoutUtang();
      return;
    }
    final amountReceived = paymentMethod == PaymentMethod.cash
        ? receivedCents()
        : saleTotal;
    if (yes != true) return;
    setState(() => saving = true);
    var committed = false;
    try {
      await _draftWrite;
      final items = c.drafts;
      CashSaleResult? result;
      if (widget.saveSale != null) {
        await widget.saveSale!(items);
      } else {
        result = await widget.repository!.saveWithResult(
          items,
          paymentMethod: paymentMethod,
          gcashReference: reference,
        );
      }
      committed = true;
      _lastCart = signature;
      _lastPosted = DateTime.now();
      if (mounted) {
        setState(() {
          c.clear();
          _phonePaymentMethod = PaymentMethod.cash;
          _phoneCartOpen = false;
        });
        widget.onPhoneDetailVisibilityChanged?.call(false);
      }
      final fresh =
          await (widget.loadProducts?.call() ?? Future.value(products));
      if (!mounted) return;
      setState(() {
        products = fresh;
        c = ProductSelectionController(fresh);
      });
      await _clearSavedDraft();
      await _loadSummary();
      if (result != null && mounted) {
        if (_phoneLayout) {
          setState(() {
            _phoneCartOpen = false;
            _phoneCompletedSale = result;
          });
          widget.onPhoneDetailVisibilityChanged?.call(true);
          return;
        }
        await showDialog<void>(
          context: context,
          builder: (x) => AlertDialog(
            title: Column(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: Theme.of(x).colorScheme.primaryContainer,
                  child: Icon(
                    Icons.check_rounded,
                    color: x.semanticColors.success,
                    size: 40,
                  ),
                ),
                SizedBox(height: 16),
                const Text('Sale Completed'),
              ],
            ),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Payment recorded. Ready for your next customer.'),
                  const SizedBox(height: 20),
                  Text(
                    money(result!.totalCentavos),
                    style: Theme.of(context).textTheme.headlineLarge,
                  ),
                  Text(result.paymentMethod.label),
                  Text(
                    '${result.itemCount} ${result.itemCount == 1 ? 'item' : 'items'}',
                  ),
                  const Divider(height: 32),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Amount received'),
                      Text(money(amountReceived)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Change'),
                      Text(
                        money(amountReceived - result.totalCentavos),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(x),
                child: const Text('New Sale'),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        await showFriendlyError(
          context,
          title: committed ? 'Sale Saved' : 'Could Not Complete Sale',
          message: committed
              ? 'Your sale was saved, but the screen could not refresh. Do not enter this sale again. Reopen Sales to refresh the catalog.'
              : transactionFailureMessage(error),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  List<UtangItemDraft> get _items => c.drafts;
  Future<void> checkoutUtang() async {
    if (_utangSubmitting || widget.onUtang == null || c.totalCentavos == 0) {
      return;
    }
    setState(() => _utangSubmitting = true);
    try {
      final ok = await widget.onUtang!(_items);
      if (ok) {
        final fresh =
            await (widget.loadProducts?.call() ?? Future.value(products));
        if (mounted) {
          setState(() {
            products = fresh;
            c = ProductSelectionController(fresh);
          });
          await _clearSavedDraft();
          await _loadSummary();
          if (mounted && _phoneCartOpen) {
            _phonePaymentMethod = PaymentMethod.cash;
            _closePhoneDetail();
          }
        }
      }
    } finally {
      if (mounted) setState(() => _utangSubmitting = false);
    }
  }

  Future<bool> _handleDeviceBack() async {
    if (saving) return true;
    if (_phoneCompletedSale != null || _phoneCartOpen) {
      _closePhoneDetail();
      return true;
    }
    if (c.lines.isEmpty) return false;
    final leave = await confirmLeavingPage(
      context,
      title: 'Leave TindaSari PH?',
      message: widget.drafts == null
          ? 'The current sale has not been completed. Leave the app?'
          : 'The current sale has not been completed. Your cart is saved for recovery. Leave the app?',
      actionLabel: 'Leave App',
    );
    if (!mounted || !leave || saving) return true;
    await _draftWrite;
    return false;
  }

  Future<void> clearCart() async {
    if (c.selectedProducts.isEmpty) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (x) => AlertDialog(
        title: const Text('Clear current sale?'),
        content: const Text('The selected products will be removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(x, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(x, true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            child: const Text('Clear Sale'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) {
      _changeCart(c.clear);
      await _clearSavedDraft();
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = _phoneCompletedSale != null
        ? _phoneSuccess(_phoneCompletedSale!)
        : !_phoneLayout
        ? _tabletSale()
        : _phoneCartOpen
        ? _phoneCurrentSale()
        : Column(
            children: [
              Expanded(child: _catalogWithShortcut()),
              if (c.lines.isNotEmpty) _phoneCartBar(),
            ],
          );
    if (widget.embedded) {
      return SectionBackHandler(onBack: _handleDeviceBack, child: content);
    }
    return PageBackGuard(
      busy: saving,
      hasUnsavedChanges: c.lines.isNotEmpty,
      title: 'Leave current sale?',
      message: 'The current sale has not been completed.',
      actionLabel: 'Leave Sale',
      beforeLeave: () async => await _draftWrite,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Sales'),
          actions: const [HelpButton(topic: HelpTopicId.cashSale)],
        ),
        body: content,
      ),
    );
  }

  Widget _tabletSale() => LayoutBuilder(
    builder: (context, box) {
      final tabletShell = widget.tabletCatalogColumns != null;
      final panelWidth = tabletShell
          ? (box.maxWidth * .35).clamp(284.0, 440.0)
          : (box.maxWidth * .44).clamp(284.0, 360.0);
      final stacked = box.maxWidth < (tabletShell ? 540 : 620);
      final minimum = 420.0 * _textScale;
      final panelHeight = stacked
          ? math.min(minimum, math.max(box.maxHeight * .5, box.maxHeight - 160))
          : box.maxHeight;
      final cart = _cart(stacked ? box.maxWidth : panelWidth);
      return Flex(
        direction: stacked ? Axis.vertical : Axis.horizontal,
        children: [
          Expanded(child: _catalogWithShortcut()),
          SizedBox(
            width: stacked ? double.infinity : panelWidth,
            height: panelHeight,
            child: panelHeight >= minimum
                ? cart
                : SingleChildScrollView(
                    primary: false,
                    child: SizedBox(height: minimum, child: cart),
                  ),
          ),
        ],
      );
    },
  );

  Widget _catalogWithShortcut() {
    return KeyedSubtree(key: _catalogKey, child: _catalog());
  }

  Widget _phoneCartBar() => SafeArea(
    top: false,
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 5, 12, 8),
      child: Material(
        key: const ValueKey('phone-current-sale-bar'),
        color: Theme.of(context).colorScheme.primary,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _showPhoneCart,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                const Icon(Icons.shopping_cart_outlined, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: DefaultTextStyle.merge(
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 8,
                      children: [
                        Text(
                          '${c.lines.length} ${c.lines.length == 1 ? 'item' : 'items'}',
                        ),
                        if (widget.phoneShell &&
                            MediaQuery.sizeOf(context).width >=
                                340 * _textScale)
                          const Text('View Cart'),
                        Text(money(c.totalCentavos)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _phoneCurrentSale() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    // Compact tablet workspaces also use this page. Only restyle phone shells.
    final phone = widget.phoneShell;
    final size = MediaQuery.sizeOf(context);
    final font = (size.shortestSide / 28).clamp(13.0, 14.0);
    final label = phone
        ? TextStyle(
            fontFamily: 'Inter',
            fontSize: font,
            fontWeight: FontWeight.w600,
          )
        : null;
    final actionStyle = phone
        ? ButtonStyle(
            textStyle: WidgetStatePropertyAll(label),
            minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
            tapTargetSize: MaterialTapTargetSize.padded,
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            ),
            iconSize: const WidgetStatePropertyAll(18),
          )
        : null;
    final clear = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(foregroundColor: colors.error)
          .merge(actionStyle),
      onPressed: c.lines.isEmpty || saving ? null : clearCart,
      icon: const Icon(Icons.delete_outline),
      label: const Text('Clear Sale'),
    );
    final utang = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.orange.shade800,
        textStyle: label,
      ).merge(actionStyle),
      onPressed: c.totalCentavos == 0 || saving || _utangSubmitting
          ? null
          : checkoutUtang,
      child: const Text('UTANG'),
    );
    final lines = c.lines;
    final sideBySide =
        phone && size.width >= 580 * _textScale && size.height < 500;
    final payment = <Widget>[
      OutlinedButton.icon(
        style: actionStyle,
        onPressed: saving ? null : _closePhoneDetail,
        icon: const Icon(Icons.add),
        label: const Text('Add more products'),
      ),
      if (phone) ...[
        const SizedBox(height: 6),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(
                  'Total (${c.lines.length} ${c.lines.length == 1 ? 'item' : 'items'})',
                  style: label,
                ),
                Text(
                  money(c.totalCentavos),
                  style: TextStyle(
                    fontSize: font + 4,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ] else ...[
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    children: [
                      Text('Items (${c.lines.length})'),
                      Text(money(c.totalCentavos)),
                    ],
                  ),
                ),
                const Divider(height: 20),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Total',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          money(c.totalCentavos),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 20,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
      SizedBox(height: phone ? 8 : 12),
      if (sideBySide || size.width < 360 * _textScale)
        DropdownButtonFormField<PaymentMethod>(
          isExpanded: true,
          initialValue: _phonePaymentMethod,
          style: phone
              ? theme.textTheme.bodyMedium?.copyWith(fontSize: font)
              : null,
          decoration: InputDecoration(
            isDense: phone ? true : null,
            labelStyle: label,
            labelText: 'Payment Method',
          ),
          items: const [
            DropdownMenuItem(value: PaymentMethod.cash, child: Text('Cash')),
            DropdownMenuItem(value: PaymentMethod.gcash, child: Text('GCash')),
            DropdownMenuItem(value: PaymentMethod.maya, child: Text('Maya')),
          ],
          onChanged: saving
              ? null
              : (value) {
                  if (value != null) {
                    setState(() => _phonePaymentMethod = value);
                  }
                },
        )
      else ...[
        Text('Payment Method', style: label ?? theme.textTheme.titleSmall),
        SizedBox(height: phone ? 2 : 8),
        SegmentedButton<PaymentMethod>(
          style: phone
              ? SegmentedButton.styleFrom(textStyle: label, iconSize: 17)
              : null,
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(
              value: PaymentMethod.cash,
              label: Text('Cash'),
              icon: Icon(Icons.payments_outlined),
            ),
            ButtonSegment(value: PaymentMethod.gcash, label: Text('GCash')),
            ButtonSegment(value: PaymentMethod.maya, label: Text('Maya')),
          ],
          selected: {_phonePaymentMethod},
          onSelectionChanged: saving
              ? null
              : (value) => setState(() => _phonePaymentMethod = value.single),
        ),
      ],
    ];
    final actions = <Widget>[
      if (!sideBySide) SizedBox(height: phone ? 8 : 18),
      SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: actionStyle?.copyWith(
            textStyle: WidgetStatePropertyAll(
              label?.copyWith(fontSize: font + 1, fontWeight: FontWeight.w700),
            ),
            minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
          ),
          onPressed: c.totalCentavos == 0 || saving ? null : save,
          child: Text(saving ? 'Saving…' : 'Complete Sale'),
        ),
      ),
      SizedBox(height: phone ? 2 : 8),
      if (widget.onUtang == null)
        clear
      else
        LayoutBuilder(
          builder: (_, box) {
            // Leave room for the delete icon, label and padding on each side.
            final fits = (box.maxWidth - 8) / 2 >= 124 * _textScale;
            if (phone && fits) {
              return Row(
                children: [
                  Expanded(child: utang),
                  const SizedBox(width: 8),
                  Expanded(child: clear),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                utang,
                SizedBox(height: phone ? 2 : 8),
                clear,
              ],
            );
          },
        ),
    ];
    return SafeArea(
      minimum: EdgeInsets.only(bottom: phone ? 8 : 0),
      child: Column(
        children: [
          Padding(
            padding: phone
                ? const EdgeInsets.only(left: 4, right: 12)
                : const EdgeInsets.fromLTRB(8, 6, 12, 6),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Add more products',
                  onPressed: saving ? null : _closePhoneDetail,
                  icon: const Icon(Icons.arrow_back),
                ),
                Expanded(
                  child: Text(
                    'Current Sale',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: phone ? font + 4 : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: phone
                ? _pinnedPhoneCart(lines, payment, actions, sideBySide)
                : ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      for (final line in lines) _currentSaleCard(line),
                      ...payment,
                      ...actions,
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _pinnedPhoneCart(
    List<SaleCartLine> lines,
    List<Widget> payment,
    List<Widget> actions,
    bool sideBySide,
  ) {
    Widget stack(List<Widget> children) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
    return LayoutBuilder(
      builder: (_, box) {
        // Reserve space for a cart row even when the keyboard or large text
        // leaves too little height for the full checkout panel.
        final reserved = math.min(112.0, box.maxHeight * .35);
        return Column(
          children: [
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                itemCount: lines.length,
                itemBuilder: (_, index) => _currentSaleCard(lines[index]),
                separatorBuilder: (_, _) => const SizedBox(height: 6),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight - reserved),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  border: Border(
                    top: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                ),
                child: SingleChildScrollView(
                  primary: false,
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                  child: sideBySide
                      ? Row(
                          children: [
                            Expanded(child: stack(payment)),
                            const SizedBox(width: 12),
                            Expanded(child: stack(actions)),
                          ],
                        )
                      : stack([...payment, ...actions]),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _currentSaleCard(SaleCartLine line) {
    final phone = widget.phoneShell;
    final theme = Theme.of(context);
    final bold = TextStyle(
      fontSize: phone ? theme.textTheme.bodyMedium?.fontSize : null,
      fontWeight: FontWeight.w700,
    );
    final image = SizedBox.square(
      dimension: phone ? 36 : 54,
      child: ProductImage(
        path: line.product.photoPath,
        borderRadius: phone ? 8 : 0,
      ),
    );
    final name = Text(
      line.product.name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: bold,
    );
    final price = Text(
      '${money(line.option.priceCentavos)} / ${line.displayUnit}',
      style: theme.textTheme.bodySmall,
    );
    final menu = PopupMenuButton<String>(
      tooltip: 'Item actions',
      onSelected: (_) => _changeCart(() => c.removeLine(line)),
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'remove', child: Text('Remove item')),
      ],
    );
    final quantity = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: phone ? 4 : 8,
      children: [
        IconButton.filledTonal(
          iconSize: phone ? 19 : null,
          tooltip: 'Decrease quantity',
          onPressed: saving
              ? null
              : () => _changeCart(() => c.adjustLine(line, -1)),
          icon: const Icon(Icons.remove),
        ),
        Text(line.quantityText, style: bold),
        IconButton.filledTonal(
          iconSize: phone ? 19 : null,
          tooltip: 'Increase quantity',
          onPressed: saving
              ? null
              : () => _changeCart(() => c.adjustLine(line, 1)),
          icon: const Icon(Icons.add),
        ),
      ],
    );
    final subtotal = Text(money(line.lineTotalCentavos), style: bold);
    if (phone) {
      return Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  image,
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [name, price],
                    ),
                  ),
                  menu,
                ],
              ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  quantity,
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: subtotal,
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                image,
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: name),
                          menu,
                        ],
                      ),
                      price,
                      const SizedBox(height: 8),
                      quantity,
                    ],
                  ),
                ),
              ],
            ),
            Align(alignment: Alignment.centerRight, child: subtotal),
          ],
        ),
      ),
    );
  }

  Widget _phoneSuccess(CashSaleResult result) {
    final local = result.occurredAt.toLocal();
    final date = MaterialLocalizations.of(context).formatMediumDate(local);
    final time = TimeOfDay.fromDateTime(local).format(context);
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 30),
          Center(
            child: CircleAvatar(
              radius: 44,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: Icon(
                Icons.check,
                size: 54,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(height: 22),
          Center(
            child: Text(
              'Sale Completed!',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          const SizedBox(height: 6),
          const Center(child: Text('Transaction has been recorded.')),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const Text('Total Amount'),
                  Text(
                    money(result.totalCentavos),
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const Divider(height: 26),
                  _successRow(
                    'Items',
                    '${result.itemCount} ${result.itemCount == 1 ? 'item' : 'items'}',
                  ),
                  _successRow('Payment Method', result.paymentMethod.label),
                  _successRow('Date & Time', '$date $time'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _closePhoneDetail,
            icon: const Icon(Icons.add_shopping_cart),
            label: const Text('New Sale'),
          ),
          const SizedBox(height: 18),
          Text('Last Sale', style: Theme.of(context).textTheme.titleMedium),
          Card(
            child: ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text(money(result.totalCentavos)),
              subtitle: Text(
                '${result.itemCount} ${result.itemCount == 1 ? 'item' : 'items'} • ${result.paymentMethod.label} • $time',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _showHistory(todayOnly: true),
            ),
          ),
        ],
      ),
    );
  }

  Widget _successRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );

  Widget _dailyButton() => FilledButton.tonalIcon(
    key: ValueKey(widget.phoneShell),
    style: FilledButton.styleFrom(
      backgroundColor: widget.phoneShell ? null : Colors.transparent,
      foregroundColor: widget.phoneShell
          ? null
          : Theme.of(context).colorScheme.primary,
      side: widget.phoneShell
          ? null
          : BorderSide(color: Theme.of(context).colorScheme.primary),
      textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    ),
    icon: const Icon(Icons.history, size: 20),
    label: const Text('Sales History'),
    onPressed: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DailySalesScreen(
          repo: widget.repository!,
          receipt: _showHistoryDetails,
        ),
      ),
    ),
  );

  Widget _catalog() {
    final query = _search.text.toLowerCase();
    final shown = products
        .where((p) => query.isEmpty || p.name.toLowerCase().contains(query))
        .where(
          (p) => switch (filter) {
            'FREQUENT' => widget.frequentProductIds.contains(p.id),
            'SELECTA' => widget.selectaProductIds.contains(p.id),
            'ALL' => true,
            _ => p.categoryId.toString() == filter,
          },
        )
        .toList();
    if ((filter == 'ALL' || filter == 'FREQUENT') &&
        widget.frequentProductIds.isNotEmpty) {
      shown.sort((a, b) {
        final left = widget.frequentProductIds.indexOf(a.id);
        final right = widget.frequentProductIds.indexOf(b.id);
        return (left < 0 ? 1 << 30 : left).compareTo(
          right < 0 ? 1 << 30 : right,
        );
      });
    }
    final compact = _compactCatalog;
    final phone = widget.phoneShell;
    final tabletColumns = widget.tabletCatalogColumns;
    final theme = Theme.of(context);
    final search = AppSearchField(
      hintText: 'Search products...',
      controller: _search,
      onChanged: (_) => setState(() {}),
    );
    final padding = phone ? 12.0 : 16.0;
    final cardHeight = (MediaQuery.sizeOf(context).height * .24).clamp(
      150.0,
      170.0,
    );
    final header = Column(
      children: [
        if (widget.phoneShell)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Text(
                    'Sales',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  if (widget.repository != null) _dailyButton(),
                  if (MediaQuery.viewInsetsOf(context).bottom == 0 &&
                      widget.cashServicesLauncher != null)
                    widget.cashServicesLauncher!,
                ],
              ),
            ),
          )
        else if (widget.embedded ||
            widget.repository != null ||
            widget.cashServicesLauncher != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                children: [
                  if (widget.embedded)
                    Text('Sales', style: theme.textTheme.headlineSmall),
                  if (widget.cashServicesLauncher != null)
                    widget.cashServicesLauncher!,
                  if (widget.repository != null) _dailyButton(),
                ],
              ),
            ),
          ),
        Padding(
          padding: phone
              ? const EdgeInsets.symmetric(horizontal: 12)
              : const EdgeInsets.fromLTRB(12, 6, 8, 2),
          child: phone
              ? Theme(
                  data: theme.copyWith(
                    textTheme: theme.textTheme.copyWith(
                      bodyLarge: theme.textTheme.bodyLarge?.copyWith(
                        fontSize: 14,
                      ),
                    ),
                    inputDecorationTheme: theme.inputDecorationTheme.copyWith(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      hintStyle: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 13,
                      ),
                    ),
                  ),
                  child: search,
                )
              : Row(
                  children: [
                    Expanded(child: search),
                    if (widget.embedded) ...[
                      const SizedBox(width: 8),
                      const HelpButton(topic: HelpTopicId.cashSale),
                    ],
                  ],
                ),
        ),
        if (!phone)
          _tabletCategories()
        else
          SizedBox(
            height: 48 * _textScale,
            child: ListView(
              padding: EdgeInsets.symmetric(horizontal: padding),
              scrollDirection: Axis.horizontal,
              children: [
                for (final item in <(String, String)>[
                  ('ALL', 'All'),
                  ('FREQUENT', 'Popular'),
                  if (widget.selectaProductIds.isNotEmpty)
                    ('SELECTA', 'Selecta'),
                  ...widget.categoryNames.entries.map(
                    (entry) => (entry.key.toString(), entry.value),
                  ),
                ])
                  Padding(
                    padding: EdgeInsets.only(right: phone ? 6 : 8),
                    child: ChoiceChip(
                      labelStyle: phone
                          ? const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            )
                          : null,
                      padding: phone
                          ? const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            )
                          : null,
                      labelPadding: phone
                          ? const EdgeInsets.symmetric(horizontal: 5)
                          : null,
                      avatar: item.$1 == 'FREQUENT' && filter != item.$1
                          ? const Icon(Icons.star_outline, size: 18)
                          : null,
                      label: Text(item.$2),
                      selected: filter == item.$1,
                      onSelected: (_) => setState(() => filter = item.$1),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
    final grid = CustomScrollView(
      primary: phone ? null : false,
      slivers: [
        if (phone) SliverToBoxAdapter(child: header),
        if (shown.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.shopping_bag_outlined, size: 44),
                  const SizedBox(height: 12),
                  Text(
                    filter == 'FREQUENT'
                        ? 'Frequently sold products will appear after sales.'
                        : 'No matching products',
                  ),
                  TextButton(
                    onPressed: () => setState(() => filter = 'ALL'),
                    child: const Text('Browse All Products'),
                  ),
                ],
              ),
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(padding, 0, padding, 16),
            sliver: tabletColumns != null
                ? _tabletCatalogGrid(shown, tabletColumns)
                : SliverGrid.builder(
                    gridDelegate: ProductGridDelegate(
                      context: context,
                      minTileWidth: phone ? 136 : (compact ? 150 : 184),
                      tileHeight: phone ? cardHeight : (compact ? 230 : 360),
                      spacing: compact ? 8 : 12,
                    ),
                    itemCount: shown.length,
                    itemBuilder: (_, i) => phone
                        ? _saleTile(shown[i])
                        : compact
                        ? _phoneProduct(shown[i])
                        : _product(shown[i]),
                  ),
          ),
      ],
    );

    if (phone) return grid;
    return LayoutBuilder(
      builder: (_, box) => Column(
        children: [
          // Only allow header overflow scrolling when the keyboard or text scale leaves too little space.
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.max(
                0,
                box.maxHeight - math.min(100, box.maxHeight * .35),
              ),
            ),
            child: SingleChildScrollView(primary: false, child: header),
          ),
          Expanded(child: grid),
        ],
      ),
    );
  }

  Widget _tabletCategories() => LayoutBuilder(
    builder: (_, box) {
      final items = <String, String>{
        'ALL': 'All',
        'FREQUENT': 'Popular',
        if (widget.selectaProductIds.isNotEmpty) 'SELECTA': 'Selecta',
        for (final e in widget.categoryNames.entries) e.key.toString(): e.value,
      };
      final width = box.maxWidth / _textScale;
      final quick = items.keys
          .take(
            width >= 600
                ? 4
                : width >= 340
                ? 3
                : width >= 250
                ? 2
                : 1,
          )
          .toList();
      if (!quick.contains(filter) &&
          items.containsKey(filter) &&
          quick.length > 2)
        quick.last = filter;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          children: [
            for (final key in quick)
              Flexible(
                flex: key == 'ALL' ? 2 : 4,
                child: Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: ChoiceChip(
                    padding: EdgeInsets.zero,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                    showCheckmark: false,
                    label: Text(
                      items[key]!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    selected: filter == key,
                    onSelected: (_) => setState(() => filter = key),
                  ),
                ),
              ),
            if (items.length > quick.length)
              Expanded(
                flex: 5,
                child: PopupMenuButton<String>(
                  tooltip: 'Categories',
                  initialValue: filter,
                  onSelected: (v) => setState(() => filter = v),
                  itemBuilder: (_) => [
                    for (final e in items.entries)
                      PopupMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  child: SizedBox(
                    height: 48,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            quick.contains(filter)
                                ? 'Categories'
                                : items[filter] ?? 'Categories',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.expand_more, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );

  Widget _tabletCatalogGrid(
    List<Product> shown,
    int columns,
  ) => SliverLayoutBuilder(
    builder: (_, box) {
      const gap = 8.0;
      columns = math.max(
        1,
        math.min(columns, (box.crossAxisExtent / (122 * _textScale)).floor()),
      );
      final tileWidth = (box.crossAxisExtent - gap * (columns - 1)) / columns;
      return SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: gap,
          mainAxisSpacing: gap,
          mainAxisExtent: 184 * _textScale,
        ),
        itemCount: shown.length,
        itemBuilder: (_, index) =>
            _saleTile(shown[index], narrow: tileWidth < 120 * _textScale),
      );
    },
  );

  Widget _saleTile(Product p, {bool narrow = false}) {
    final colors = Theme.of(context).colorScheme;
    final out = p.currentQuantity <= 0;
    final low = p.currentQuantity <= p.minimumStockLevel;
    final choices = options[p.id] ?? const <SellingOption>[];
    final unit = choices.where((o) => o.isDefault).firstOrNull;
    final price = money(unit?.priceCentavos ?? p.sellingPriceCentavos);
    final lines = c.lines.where((line) => line.product.id == p.id);
    final line = lines.singleOrNull;
    final step =
        !out &&
        line != null &&
        line.quantityScale == 1 &&
        choices.length <= 1 &&
        p.baseUnitCode != 'GRAM';
    void add() => _addProduct(p);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: lines.isEmpty
            ? BorderSide(color: colors.outlineVariant)
            : BorderSide(color: colors.primary, width: 2),
      ),
      child: InkWell(
        onTap: out ? null : add,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ColoredBox(
                color: colors.surfaceContainerLow,
                child: widget.phoneShell
                    ? ProductImage(path: p.photoPath)
                    : Stack(
                        fit: StackFit.expand,
                        children: [
                          Opacity(
                            opacity: out ? 0.42 : 1,
                            child: ProductImage(path: p.photoPath),
                          ),
                          if (lines.isNotEmpty)
                            Positioned(
                              right: 5,
                              top: 5,
                              child: Badge(
                                backgroundColor: colors.primary,
                                textColor: colors.onPrimary,
                                label: Text(
                                  line?.quantityText ?? '${lines.length} lines',
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      height: 1.15,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      unit == null ? price : '$price / ${unit.name}',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.25,
                        color: colors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (narrow)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
                child: Text(
                  out
                      ? 'Out of Stock'
                      : low
                      ? '${_stockText(p)} left'
                      : _stockText(p),
                  style: Theme.of(context).textTheme.bodySmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              )
            else if (step)
              ColoredBox(
                color: colors.primaryContainer,
                child: Row(
                  children: [
                    IconButton(
                      iconSize: 18,
                      tooltip: 'Remove one ${p.name}',
                      onPressed: () => _changeCart(() => c.decreaseLine(line)),
                      icon: const Icon(Icons.remove),
                    ),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(line.quantityText),
                      ),
                    ),
                    IconButton(
                      iconSize: 18,
                      tooltip: 'Add ${p.name}',
                      onPressed: add,
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
              )
            else
              Row(
                children: [
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      out
                          ? 'Out of Stock'
                          : low
                          ? '${_stockText(p)} left'
                          : _stockText(p),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        height: 1.15,
                        color: out
                            ? colors.error
                            : low
                            ? (Theme.of(context).brightness == Brightness.dark
                                  ? Colors.orange.shade200
                                  : Colors.orange.shade900)
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (!out)
                    IconButton(
                      style: IconButton.styleFrom(
                        minimumSize: const Size.square(48),
                      ),
                      tooltip: 'Add ${p.name}',
                      onPressed: add,
                      icon: CircleAvatar(
                        radius: 16,
                        backgroundColor: colors.primary,
                        child: Icon(
                          Icons.add,
                          size: 19,
                          color: colors.onPrimary,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _phoneProduct(Product p) {
    final out = p.currentQuantity <= 0;
    final low = !out && p.currentQuantity <= p.minimumStockLevel;
    final productOptions = options[p.id] ?? const <SellingOption>[];
    final chosen = productOptions.where((x) => x.isDefault).firstOrNull;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _addProduct(p),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainer,
                child: ProductImage(path: p.photoPath),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 36 * _textScale,
                    child: Text(
                      p.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    money(chosen?.priceCentavos ?? p.sellingPriceCentavos),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    _stockText(p),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    out
                        ? 'Out of Stock'
                        : low
                        ? 'Low Stock'
                        : 'In Stock',
                    style: TextStyle(
                      color: out
                          ? Theme.of(context).colorScheme.error
                          : low
                          ? Colors.orange.shade800
                          : context.semanticColors.success,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _product(Product p) {
    final q = c.quantityFor(p),
        out = p.currentQuantity == 0,
        low = !out && p.currentQuantity <= p.minimumStockLevel;
    final productOptions = options[p.id] ?? const <SellingOption>[];
    final defaultOption = productOptions.where((x) => x.isDefault).firstOrNull;
    final displayPrice = defaultOption?.priceCentavos ?? p.sellingPriceCentavos;
    final priceUnit = defaultOption?.name;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _addProduct(p),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainer,
                child: ProductImage(path: p.photoPath),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 56 * _textScale,
                    child: Text(
                      p.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '${money(displayPrice)}${priceUnit == null ? '' : ' / $priceUnit'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  Text(
                    out
                        ? 'Out of Stock'
                        : low
                        ? '${_stockText(p)} left • Low Stock'
                        : '${_stockText(p)} available',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: out
                          ? Colors.red.shade700
                          : low
                          ? Colors.orange.shade800
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(
                    height: 48,
                    child: q > 0
                        ? Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton.filledTonal(
                                onPressed: () =>
                                    _changeCart(() => c.decrease(p)),
                                icon: const Icon(Icons.remove),
                              ),
                              Text(
                                '$q',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              IconButton.filled(
                                onPressed: () => _addProduct(p),
                                icon: const Icon(Icons.add),
                              ),
                            ],
                          )
                        : SizedBox(
                            width: double.infinity,
                            child: FilledButton.tonal(
                              onPressed: () => _addProduct(p),
                              child: const Text('Add'),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _stockText(Product product) {
    if (product.baseUnitCode == 'GRAM') {
      return '${_friendlyDecimal(product.currentQuantity, 1000)} kg';
    }
    if (product.baseUnitCode == 'MILLILITER' &&
        product.currentQuantity >= 1000) {
      return '${_friendlyDecimal(product.currentQuantity, 1000)} L';
    }
    return '${standardNumber(product.currentQuantity)} ${product.baseUnitLabel}${product.currentQuantity == 1 ? '' : 's'}';
  }

  String _friendlyDecimal(int value, int scale) =>
      standardNumber(value / scale);

  Widget _cart(double width) => Material(
    color: Theme.of(context).colorScheme.surface,
    child: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Current Sale',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                  ),
                ),
                if (width < 350 * _textScale)
                  IconButton(
                    tooltip: 'Clear Sale',
                    onPressed: c.selectedProducts.isEmpty ? null : clearCart,
                    icon: const Icon(Icons.delete_outline),
                    color: Theme.of(context).colorScheme.error,
                  )
                else
                  OutlinedButton.icon(
                    onPressed: c.selectedProducts.isEmpty ? null : clearCart,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                      backgroundColor: Colors.red.shade50,
                      side: BorderSide(color: Colors.red.shade300),
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Clear Sale'),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Text(
              c.selectedProducts.length == 1
                  ? '1 product in cart'
                  : '${c.selectedProducts.length} products in cart',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (_cartFeedback != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _cartFeedback!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.semanticColors.success,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          const Divider(height: 1),
          Expanded(
            child: c.selectedProducts.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      primary: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.shopping_basket_outlined,
                            size: 42,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Your cart is empty.\nSelect products to begin a sale.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  )
                : Scrollbar(
                    controller: _cartScroll,
                    thumbVisibility: true,
                    trackVisibility: true,
                    interactive: true,
                    child: SingleChildScrollView(
                      key: _cartViewport,
                      controller: _cartScroll,
                      padding: const EdgeInsets.only(
                        right: 10,
                        top: 8,
                        bottom: 8,
                      ),
                      child: Column(
                        children: c.lines.map((line) {
                          final p = line.product;
                          return AnimatedContainer(
                            key: _cartKeys.putIfAbsent(
                              line.key,
                              () => GlobalKey(),
                            ),
                            duration: const Duration(milliseconds: 180),
                            margin: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: _highlightedLine == line.key
                                  ? Theme.of(context)
                                        .colorScheme
                                        .primaryContainer
                                  : context.semanticColors.surfaceContainer,
                              border: Border.all(
                                color: _highlightedLine == line.key
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context).colorScheme.outline,
                                width: _highlightedLine == line.key ? 2 : 1,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: ProductImage(path: p.photoPath),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              p.name,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 16,
                                              ),
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Remove item',
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: () => _changeCart(
                                              () => c.removeLine(line),
                                            ),
                                            icon: const Icon(
                                              Icons.close,
                                              size: 19,
                                            ),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        '${line.displayQuantity} × ${money(line.option.priceCentavos)}/${line.displayUnit}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          IconButton.filledTonal(
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: () => _changeCart(
                                              () => c.decreaseLine(line),
                                            ),
                                            icon: const Icon(
                                              Icons.remove,
                                              size: 18,
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                            child: Text(
                                              line.quantityText,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          IconButton.filled(
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: line.quantityScale != 1
                                                ? null
                                                : () => _changeCart(
                                                    () => c.increaseLine(line),
                                                  ),
                                            icon: const Icon(
                                              Icons.add,
                                              size: 18,
                                            ),
                                          ),
                                        ],
                                      ),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: Text(
                                          money(line.lineTotalCentavos),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    const Text(
                      'TOTAL',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      money(c.totalCentavos),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: c.totalCentavos == 0 || saving ? null : save,
                  icon: const Icon(Icons.check_circle, size: 18),
                  label: Text(saving ? 'Saving...' : 'Review & Complete Sale'),
                ),
                if (widget.onUtang != null) ...[
                  const SizedBox(height: 4),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xffbf5000),
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(42),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: c.totalCentavos == 0 || saving
                        ? null
                        : checkoutUtang,
                    icon: const Icon(Icons.people_alt, size: 18),
                    label: const Text('UTANG'),
                  ),
                ],
                const SizedBox(height: 5),
                _lastTransactionCard(),
              ],
            ),
          ),
        ],
      ),
    ),
  );
  Widget _lastTransactionCard() {
    final sale = lastTransaction;
    final utang = sale?.isUtang ?? false;
    final accent = utang
        ? Colors.orange.shade800
        : Theme.of(context).colorScheme.primary;
    return Card(
      margin: EdgeInsets.zero,
      color: accent.withValues(alpha: .08),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: accent.withValues(alpha: .35)),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: sale == null ? null : () => _showHistoryDetails(sale),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: sale == null
              ? const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LAST TRANSACTION',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    SizedBox(height: 10),
                    Text('No sales recorded yet.'),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'LAST TRANSACTION',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          money(sale.totalCentavos),
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                        const Icon(Icons.chevron_right, size: 18),
                      ],
                    ),
                    Text(
                      '${utang ? 'UTANG • ${sale.customerName}' : sale.paymentMethod.label} • ${saleWhen(context, sale.occurredAt.toLocal())}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Future<void> _showHistory({bool todayOnly = false}) => showSalesHistoryDialog(
    context,
    widget.repository!,
    todayOnly: todayOnly,
    onSelected: _showHistoryDetails,
  );
  Future<void> _showHistoryDetails(SalesHistoryEntry entry) => showSaleReceipt(
    context,
    widget.repository!,
    entry,
    reversals: widget.reversals,
  );
}
