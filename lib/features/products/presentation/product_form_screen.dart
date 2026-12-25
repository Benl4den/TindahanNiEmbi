import 'package:tindahan_ni_embi/widgets/input_guidance.dart';

import '../../../core/layout/tablet_layout.dart';

import 'package:tindahan_ni_embi/core/theme/phone_theme.dart';

import 'dart:io';
import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../widgets/app_back_navigation.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/formatters/number_format.dart';
import '../../../models/category.dart';
import '../../../models/product.dart';
import '../../../models/product_unit.dart';
import '../../../repositories/product_repository.dart';
import '../../../services/product_photo_service.dart';
import 'smart_packaging_editor.dart';
import 'tablet_packaging.dart';

class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({
    super.key,
    required this.repository,
    required this.photoService,
    required this.categories,
    this.product,
    this.onSaved,
    this.allowStartingStock = true,
    this.onDraft,
    this.closeAfterDraft = true,
    this.initialCategoryId,
    this.categoryInitiallyLocked = false,
  });
  final ProductRepository repository;
  final ProductPhotoService photoService;
  final List<Category> categories;
  final Product? product;
  final ValueChanged<Product>? onSaved;
  final bool allowStartingStock;
  final ValueChanged<ProductDraft>? onDraft;
  final bool closeAfterDraft;
  final int? initialCategoryId;
  final bool categoryInitiallyLocked;

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _purchase;
  late final TextEditingController _selling;
  late final TextEditingController _starting;
  late final TextEditingController _minimum;
  int? _categoryId;
  String? _photoPath;
  bool _saving = false;
  ProductUnitConfiguration? _units;
  late bool _categoryLocked;
  bool _processingPhoto = false;
  bool _saved = false;
  String? _originalPhotoPath;
  final Set<String> _newPhotoPaths = {};
  String? _initialUnitsFingerprint, _unitsFingerprint;
  bool _unitRefreshScheduled = false;
  ProductUnitConfiguration? _editedPackaging;

  Future<void> _editPackaging() async {
    final product = widget.product!;
    final repo = widget.repository as SqliteProductRepository;
    try {
      final initial =
          _editedPackaging ?? await repo.unitConfiguration(product.id);
      if (!mounted || _saving) return;
      final result = await Navigator.push<ProductUnitConfiguration>(
        context,
        MaterialPageRoute(
          builder: (_) => TabletPackaging(product: product, initial: initial),
        ),
      );
      if (mounted && result != null) setState(() => _editedPackaging = result);
    } catch (_) {
      if (mounted) {
        _message('Could not open packaging. Reopen the product and try again.');
      }
    }
  }

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _name = TextEditingController(text: product?.name ?? '');
    _purchase = TextEditingController(
      text: product == null
          ? ''
          : (product.purchasePriceCentavos / 100).toStringAsFixed(2),
    );
    _selling = TextEditingController(
      text: product == null
          ? ''
          : (product.sellingPriceCentavos / 100).toStringAsFixed(2),
    );
    _starting = TextEditingController(text: '0');
    _minimum = TextEditingController(
      text: product?.minimumStockLevel.toString() ?? '0',
    );
    _categoryId = product?.categoryId ?? widget.initialCategoryId;
    _categoryLocked =
        product == null &&
        widget.categoryInitiallyLocked &&
        _categoryId != null;
    _photoPath = product?.photoPath;
    _originalPhotoPath = _photoPath;
  }

  @override
  void dispose() {
    if (!_saved) {
      for (final path in _newPhotoPaths) {
        unawaited(widget.photoService.delete(path).catchError((_) {}));
      }
    }
    for (final controller in [
      _name,
      _purchase,
      _selling,
      _starting,
      _minimum,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _capture() async {
    await _selectPhoto(widget.photoService.capture);
  }

  Future<void> _gallery() async {
    final service = widget.photoService;
    if (service is ProductGalleryPhotoService) {
      await _selectPhoto(
        (service as ProductGalleryPhotoService).chooseFromGallery,
      );
    }
  }

  Future<void> _selectPhoto(Future<String?> Function() picker) async {
    if (_processingPhoto) return;
    setState(() => _processingPhoto = true);
    try {
      final result = await picker();
      if (result != null && mounted) {
        final previous = _photoPath;
        setState(() => _photoPath = result);
        _newPhotoPaths.add(result);
        if (previous != null &&
            previous != result &&
            _newPhotoPaths.remove(previous)) {
          unawaited(widget.photoService.delete(previous).catchError((_) {}));
        }
      }
    } on PhotoCaptureException catch (error) {
      if (!mounted) return;
      _message(
        error.failure == PhotoCaptureFailure.permissionDenied
            ? AppStrings.cameraDenied
            : AppStrings.cameraUnavailable,
      );
    } finally {
      if (mounted) setState(() => _processingPhoto = false);
    }
  }

  int? _money(String value) => parseMoneyCentavos(value);

  int? _whole(String value) => int.tryParse(numericInput(value));

  Future<void> _save() async {
    if (_photoPath == null) return _message(AppStrings.photoRequired);
    if (widget.product == null && _units == null) {
      return _message(
        'Units and packaging are still loading. Please try again.',
      );
    }
    if (_saving ||
        !await guideForm(_formKey.currentState!) ||
        !mounted ||
        _categoryId == null ||
        _saving) {
      return;
    }
    setState(() => _saving = true);
    try {
      final existing = widget.product;
      if (existing == null || existing.name != _name.text.trim()) {
        final matches = await widget.repository.searchActive(_name.text.trim());
        if (!mounted) return;
        if (matches.any(
          (p) =>
              p.id != existing?.id &&
              p.name.toLowerCase() == _name.text.trim().toLowerCase(),
        )) {
          if (!await guideInput(
                context,
                'Product name already used',
                'Check the existing product in Inventory before adding stock. Continue only for a separate product.',
                action: 'Edit name',
                controller: _name,
                suggestion: 'Continue',
              ) ||
              !mounted) {
            return;
          }
        }
      }
      if (existing == null) {
        final package = _units!.purchasePackages
            .where((p) => p.isDefault)
            .firstOrNull;
        final cost = _money(_purchase.text);
        if (package != null && cost != null && package.baseQuantity > 0) {
          final below = _units!.sellingOptions
              .where(
                (o) =>
                    o.priceCentavos * package.baseQuantity <
                    cost * o.baseQuantity,
              )
              .firstOrNull;
          if (below != null &&
              (!await guideInput(
                    context,
                    'Selling below cost',
                    '${below.name} sells for ${standardMoney(below.priceCentavos)}. Estimated cost per selling unit is ${standardMoney((cost * below.baseQuantity / package.baseQuantity).round())}. Review the package size and price.',
                    action: 'Review price',
                    suggestion: 'Save anyway',
                    controller: _selling,
                  ) ||
                  !mounted)) {
            return;
          }
        }
        final draft = ProductDraft(
          categoryId: _categoryId!,
          name: _name.text,
          photoPath: _photoPath!,
          purchasePriceCentavos: _money(_purchase.text)!,
          sellingPriceCentavos: _money(_selling.text)!,
          startingQuantity: widget.allowStartingStock
              ? _whole(_starting.text)!
              : 0,
          minimumStockLevel: _whole(_minimum.text)!,
          unitConfiguration: _units,
        );
        if (widget.onDraft != null) {
          widget.onDraft!(draft);
          _saved = true;
          if (mounted && widget.closeAfterDraft) Navigator.pop(context, true);
          return;
        }
        final saved = await widget.repository.create(draft);
        widget.onSaved?.call(saved);
      } else {
        final repo = widget.repository;
        final saved = repo is SqliteProductRepository
            ? await repo.updateDetails(
                existing,
                packaging: _editedPackaging,
                name: _name.text,
                categoryId: _categoryId!,
                photoPath: _photoPath!,
                minimum: _whole(_minimum.text)!,
              )
            : await repo.update(
                Product(
                  id: existing.id,
                  name: _name.text,
                  categoryId: _categoryId!,
                  photoPath: _photoPath!,
                  minimumStockLevel: _whole(_minimum.text)!,
                  purchasePriceCentavos: existing.purchasePriceCentavos,
                  sellingPriceCentavos: existing.sellingPriceCentavos,
                  currentQuantity: existing.currentQuantity,
                  isArchived: existing.isArchived,
                  createdAt: existing.createdAt,
                  updatedAt: existing.updatedAt,
                  baseUnitCode: existing.baseUnitCode,
                  baseUnitLabel: existing.baseUnitLabel,
                  unitConfiguration: existing.unitConfiguration,
                ),
              );
        widget.onSaved?.call(saved);
        final original = _originalPhotoPath;
        if (original != null && original != _photoPath) {
          unawaited(widget.photoService.delete(original).catchError((_) {}));
        }
      }
      _saved = true;
      if (mounted) Navigator.pop(context, true);
    } on InvalidProductException catch (error) {
      if (mounted) {
        await guideInput(
          context,
          'Check product details',
          error.message,
          action: 'Review product',
        );
      }
    } catch (_) {
      if (mounted) _message(AppStrings.couldNotSave);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _required(String? value) => value == null || value.trim().isEmpty
      ? AppStrings.requiredCategoryName
      : null;
  String? _number(String? value, {bool money = false}) {
    final parsed = money ? _money(value ?? '') : _whole(value ?? '');
    return parsed == null || parsed < 0 ? AppStrings.invalidNumber : null;
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) => PageBackGuard(
    controllers: [_name, _purchase, _selling, _starting, _minimum],
    changeToken: (_categoryId, _photoPath),
    busy: _saving || _processingPhoto,
    hasUnsavedChanges:
        _editedPackaging != null ||
        _unitsFingerprint != _initialUnitsFingerprint,
    child: _buildContent(context),
  );

  Widget _buildContent(BuildContext context) {
    final creatingWithoutPhoto = widget.product == null && _photoPath == null;
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.product == null ? AppStrings.addProduct : AppStrings.edit,
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(compact ? 16 : 28),
          child: Center(
            child: ConstrainedBox(
              constraints: TabletLayout.productForm,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_photoPath != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: SizedBox(
                        width: double.infinity,
                        height: compact ? 180 : 280,
                        child: ColoredBox(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerLow,
                          child: Image.file(
                            File(_photoPath!),
                            fit: compact ? BoxFit.contain : BoxFit.cover,
                            filterQuality: FilterQuality.medium,
                            errorBuilder: (_, _, _) => const Center(
                              child: Text(
                                'Photo unavailable. Retake or upload an image.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 18),
                  LayoutBuilder(
                    builder: (_, constraints) {
                      final gallery =
                          widget.photoService is ProductGalleryPhotoService;
                      final width = gallery && constraints.maxWidth >= 480
                          ? (constraints.maxWidth - 10) / 2
                          : constraints.maxWidth;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          SizedBox(
                            width: width,
                            child: FilledButton.icon(
                              onPressed: _processingPhoto ? null : _capture,
                              icon: const Icon(Icons.camera_alt_outlined),
                              label: Text(
                                _processingPhoto
                                    ? 'Saving photo…'
                                    : _photoPath == null
                                    ? AppStrings.takePhoto
                                    : AppStrings.retakePhoto,
                              ),
                            ),
                          ),
                          if (gallery)
                            SizedBox(
                              width: width,
                              child: OutlinedButton.icon(
                                onPressed: _processingPhoto ? null : _gallery,
                                icon: const Icon(Icons.photo_library_outlined),
                                label: const Text('Upload Image'),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  if (!creatingWithoutPhoto) ...[
                    const SizedBox(height: 24),
                    Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          _field(
                            _name,
                            AppStrings.productName,
                            validator: _required,
                          ),
                          const SizedBox(height: 16),
                          if (_categoryLocked)
                            LayoutBuilder(
                              builder: (_, constraints) {
                                final categoryName =
                                    widget.categories
                                        .where((x) => x.id == _categoryId)
                                        .map((x) => x.name)
                                        .firstOrNull ??
                                    '';
                                final change = TextButton(
                                  onPressed: () =>
                                      setState(() => _categoryLocked = false),
                                  child: const Text('Change Category'),
                                );
                                final border = RoundedRectangleBorder(
                                  side: BorderSide(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .outlineVariant,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                );
                                if (constraints.maxWidth < 420) {
                                  return Container(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      12,
                                      8,
                                      8,
                                    ),
                                    decoration: ShapeDecoration(shape: border),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Category',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          categoryName,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: change,
                                        ),
                                      ],
                                    ),
                                  );
                                }
                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  shape: border,
                                  title: const Text('Category'),
                                  subtitle: Text(categoryName),
                                  trailing: change,
                                );
                              },
                            )
                          else
                            DropdownButtonFormField<int>(
                              initialValue: _categoryId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: AppStrings.category,
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.all(20),
                              ),
                              style: Theme.of(context).textTheme.titleMedium,
                              items: widget.categories
                                  .map(
                                    (c) => DropdownMenuItem(
                                      value: c.id,
                                      child: Text(
                                        c.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (value) => setState(() {
                                _categoryId = value;
                                _units = null;
                              }),
                              validator: (value) => value == null
                                  ? AppStrings.chooseCategory
                                  : null,
                            ),
                          const SizedBox(height: 16),
                          if (widget.product == null) ...[
                            if (!_usesSmartPackaging)
                              LayoutBuilder(
                                builder: (_, constraints) =>
                                    constraints.maxWidth < 420
                                    ? Column(
                                        children: [
                                          _field(
                                            _purchase,
                                            AppStrings.piecePurchasePrice,
                                            money: true,
                                          ),
                                          const SizedBox(height: 16),
                                          _field(
                                            _selling,
                                            AppStrings.sellingPrice,
                                            money: true,
                                            onChanged: (_) => setState(() {}),
                                          ),
                                        ],
                                      )
                                    : Row(
                                        children: [
                                          Expanded(
                                            child: _field(
                                              _purchase,
                                              AppStrings.piecePurchasePrice,
                                              money: true,
                                            ),
                                          ),
                                          const SizedBox(width: 16),
                                          Expanded(
                                            child: _field(
                                              _selling,
                                              AppStrings.sellingPrice,
                                              money: true,
                                              onChanged: (_) => setState(() {}),
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                            const SizedBox(height: 22),
                            SmartPackagingEditor(
                              key: ValueKey(
                                'units-${_categoryId ?? 0}-${_units == null ? 'preset' : 'loaded'}',
                              ),
                              categoryName:
                                  widget.categories
                                      .where((x) => x.id == _categoryId)
                                      .map((x) => x.preset.template)
                                      .firstOrNull ??
                                  '',
                              sellingPriceCentavos: _money(_selling.text) ?? 0,
                              purchasePriceCentavos:
                                  _money(_purchase.text) ?? 0,
                              initial: _units,
                              startingPackageCount:
                                  widget.product == null &&
                                      widget.allowStartingStock &&
                                      _usesSmartPackaging
                                  ? _starting
                                  : null,
                              onChanged: (value) {
                                final fingerprint = jsonEncode([
                                  value.baseUnit.code,
                                  for (final package in value.purchasePackages)
                                    [
                                      package.name,
                                      package.baseQuantity,
                                      package.isDefault,
                                    ],
                                  for (final option in value.sellingOptions)
                                    [
                                      option.name,
                                      option.baseQuantity,
                                      option.priceCentavos,
                                      option.isDefault,
                                    ],
                                ]);
                                _initialUnitsFingerprint ??= fingerprint;
                                final changed =
                                    _unitsFingerprint != null &&
                                    _unitsFingerprint != fingerprint;
                                _units = value;
                                _unitsFingerprint = fingerprint;
                                if (changed) _scheduleUnitRefresh();
                              },
                              onPricesChanged: (purchase, selling) {
                                _purchase.text = (purchase / 100)
                                    .toStringAsFixed(2);
                                _selling.text = (selling / 100).toStringAsFixed(
                                  2,
                                );
                              },
                            ),
                            const SizedBox(height: 16),
                          ],
                          LayoutBuilder(
                            builder: (_, constraints) {
                              final hasStartingStock =
                                  widget.product == null &&
                                  widget.allowStartingStock &&
                                  !_usesSmartPackaging;
                              final minimum = _field(
                                _minimum,
                                'Low Stock Alert At',
                              );
                              if (!hasStartingStock) return minimum;
                              final starting = _field(
                                _starting,
                                _startingStockLabel,
                              );
                              if (constraints.maxWidth < 420) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [starting, minimum],
                                );
                              }
                              return Row(
                                children: [
                                  Expanded(child: starting),
                                  const SizedBox(width: 16),
                                  Expanded(child: minimum),
                                ],
                              );
                            },
                          ),
                          if (widget.product != null) ...[
                            if (TabletLayout.usesSidebar(context) &&
                                widget.repository is SqliteProductRepository)
                              Card(
                                child: ListTile(
                                  leading: const Icon(
                                    Icons.inventory_2_outlined,
                                  ),
                                  title: const Text('Units & Packaging'),
                                  subtitle: Text(
                                    _editedPackaging == null
                                        ? 'Purchase packages and selling options'
                                        : 'Packaging changed · Save to apply',
                                  ),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: _saving ? null : _editPackaging,
                                ),
                              ),
                            const SizedBox(height: 10),
                            Text(
                              'Stock unit: ${widget.product!.baseUnitLabel}. Manage prices and stock in Inventory.',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(68),
                      ),
                      child: const Text(AppStrings.save),
                    ),
                  ],
                  const SizedBox(height: 14),
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(68),
                    ),
                    child: const Text(AppStrings.back),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Unit editors can report a derived price while they are rebuilding their
  /// own fields.  Defer the parent repaint so Flutter never receives a
  /// `setState` request during that child build.
  void _scheduleUnitRefresh() {
    if (_unitRefreshScheduled) return;
    _unitRefreshScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _unitRefreshScheduled = false;
      if (mounted) setState(() {});
    });
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool money = false,
    String? Function(String?)? validator,
    ValueChanged<String>? onChanged,
  }) => TextFormField(
    inputFormatters: [
      if (controller != _name) money ? GuidedInput.money : GuidedInput.whole,
    ],
    controller: controller,
    style: TextStyle(fontSize: PhoneTheme.isPhone(context) ? 14 : 20),
    keyboardType: money
        ? const TextInputType.numberWithOptions(decimal: true)
        : (controller == _name ? TextInputType.text : TextInputType.number),
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      contentPadding: PhoneTheme.isPhone(context)
          ? null
          : const EdgeInsets.all(20),
      prefixText: money ? '₱ ' : null,
    ),
    onTap: controller == _name
        ? null
        : () {
            if (controller.text == '0' || controller.text == '0.00') {
              controller.selection = TextSelection(
                baseOffset: 0,
                extentOffset: controller.text.length,
              );
            }
          },
    validator: validator ?? (value) => _number(value, money: money),
    onChanged: onChanged,
  );

  String get _startingStockLabel {
    final packages = _units?.purchasePackages ?? const [];
    final defaultPackage = packages.where((x) => x.isDefault).firstOrNull;
    return defaultPackage == null
        ? AppStrings.startingStock
        : 'Starting number of ${defaultPackage.name} packages';
  }

  bool get _usesSmartPackaging => widget.categories.any(
    (x) => x.id == _categoryId && x.preset.template.isNotEmpty,
  );
}
