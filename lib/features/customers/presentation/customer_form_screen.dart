import 'package:tindahan_ni_embi/widgets/input_guidance.dart';
import 'package:tindahan_ni_embi/core/theme/tablet_theme.dart';

import '../../../core/layout/tablet_layout.dart';

import 'package:flutter/material.dart';

import '../../../widgets/app_back_navigation.dart';

import '../../../core/constants/app_strings.dart';
import '../../../models/customer.dart';
import '../../../core/formatters/input_rules.dart';
import 'customer_layout.dart';
import '../../../repositories/customer_repository.dart';

class CustomerFormScreen extends StatefulWidget {
  const CustomerFormScreen({
    super.key,
    required this.repository,
    this.customer,
    this.compact = false,
  });
  final CustomerRepository repository;
  final Customer? customer;
  final bool compact;
  @override
  State<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends State<CustomerFormScreen> {
  final _key = GlobalKey<FormState>();
  late final List<TextEditingController> _c;
  bool _saving = false;
  @override
  void initState() {
    super.initState();
    final x = widget.customer;
    _c = [
      TextEditingController(text: x?.fullName),
      TextEditingController(text: x?.nickname),
      TextEditingController(text: x?.mobileNumber),
      TextEditingController(text: x?.address),
      TextEditingController(text: x?.notes),
    ];
  }

  @override
  void dispose() {
    for (final c in _c) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !await guideForm(_key.currentState!) || !mounted || _saving)
      return;
    setState(() => _saving = true);
    final d = CustomerDraft(
      fullName: _c[0].text,
      nickname: _c[1].text,
      mobileNumber: _c[2].text,
      address: _c[3].text,
      notes: _c[4].text,
    );
    try {
      final x = widget.customer;
      if (x == null) {
        final matches = await widget.repository.searchActive(d.fullName.trim());
        if (!mounted) return;
        if (matches.any(
          (item) =>
              item.fullName.toLowerCase() == d.fullName.trim().toLowerCase(),
        )) {
          if (!await guideInput(
                context,
                'Possible duplicate customer',
                'A customer with this name already exists. Check the name or create a separate account if this is a different person.',
                controller: _c[0],
                action: 'Edit name',
                suggestion: 'Create separately',
              ) ||
              !mounted)
            return;
        }
        await widget.repository.create(d);
      } else {
        await widget.repository.update(x.id, d);
      }
      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text(AppStrings.couldNotSave)));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => PageBackGuard(
    controllers: _c,
    busy: _saving,
    child: widget.compact
        ? CustomerLayout(builder: _buildContent)
        : _buildContent(context),
  );

  Widget _buildContent(BuildContext context) {
    final small = widget.compact && isCustomerPhone(context);
    final form = Form(
      key: _key,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _field(0, AppStrings.name, required: true),
          if (!widget.compact || widget.customer != null) ...[
            _field(1, AppStrings.nickname),
            _field(3, AppStrings.address),
          ],
          _field(2, AppStrings.phone, phone: true),
          _field(4, AppStrings.customerNotes, lines: small ? 2 : 3),
          SizedBox(height: small ? 0 : 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow = small
                  ? constraints.maxWidth <
                        (widget.customer == null ? 192 : 252) *
                            MediaQuery.textScalerOf(context).scale(13) /
                            13
                  : constraints.maxWidth < 360;
              final cancel = OutlinedButton(
                onPressed: _saving ? null : () => Navigator.maybePop(context),
                child: const Text('Cancel'),
              );
              final save = FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(
                  _saving
                      ? 'Saving…'
                      : widget.customer != null
                      ? 'Save Changes'
                      : AppStrings.save,
                ),
              );
              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [cancel, const SizedBox(height: 8), save],
                );
              }
              return Row(
                children: [
                  Expanded(child: cancel),
                  const SizedBox(width: 12),
                  Expanded(child: save),
                ],
              );
            },
          ),
        ],
      ),
    );
    if (widget.compact) {
      final media = MediaQuery.of(context);
      final availableHeight =
          media.size.height -
          media.padding.vertical -
          media.viewInsets.bottom -
          48;
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 520,
            maxHeight: availableHeight.clamp(240.0, double.infinity),
          ),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(small ? 16 : 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.customer == null
                      ? AppStrings.newCustomer
                      : 'Edit Customer',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                SizedBox(height: small ? 12 : 20),
                form,
              ],
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.customer == null ? AppStrings.newCustomer : AppStrings.edit,
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: TabletTheme.pagePadding(context, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: TabletLayout.customerForm,
              child: form,
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(
    int i,
    String label, {
    bool required = false,
    bool phone = false,
    int lines = 1,
  }) {
    final small = widget.compact && isCustomerPhone(context);
    return Padding(
      padding: EdgeInsets.only(bottom: small ? 12 : 16),
      child: TextFormField(
        inputFormatters: [
          if (phone) GuidedInput.phone else if (i == 0) GuidedInput.person,
        ],
        controller: _c[i],
        maxLines: lines,
        keyboardType: phone ? TextInputType.phone : TextInputType.text,
        style: TextStyle(fontSize: small ? 14 : 20),
        decoration: InputDecoration(
          labelText: label,
          hintText: phone
              ? '09171234567'
              : required
              ? 'Juan Dela Cruz'
              : null,
          errorMaxLines: 5,
          border: const OutlineInputBorder(),
          contentPadding: EdgeInsets.all(small ? 12 : 20),
        ),
        autovalidateMode: AutovalidateMode.onUserInteraction,
        validator: (value) {
          if (phone && value != widget.customer?.mobileNumber)
            return mobileIssue(value);
          if (required && value != widget.customer?.fullName)
            return customerNameIssue(value);
          return null;
        },
      ),
    );
  }
}
