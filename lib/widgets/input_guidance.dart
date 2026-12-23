import '../models/customer.dart';
import '../services/utang_aging.dart';

import 'package:sqflite/sqflite.dart';

import '../models/payment_method.dart';
import '../core/formatters/number_format.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Explain one correction at a time. A suggestion only edits the field.
Future<bool> guideInput(
  BuildContext context,
  String title,
  String message, {
  String action = 'Edit field',
  String? suggestion,
  TextEditingController? controller,
  FocusNode? focus,
}) async {
  if (!context.mounted || ModalRoute.of(context)?.isCurrent == false)
    return false;
  final accepted = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      icon: Icon(
        Icons.info_outline,
        color: Theme.of(dialog).colorScheme.primary,
      ),
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: Text(action),
        ),
        if (suggestion != null)
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(suggestion),
          ),
      ],
    ),
  );
  if (!context.mounted || ModalRoute.of(context)?.isCurrent == false)
    return false;
  FocusNode? target = focus;
  if (controller != null) {
    void find(Element element) {
      final widget = element.widget;
      if (widget is EditableText && widget.controller == controller)
        target = widget.focusNode;
      if (target == null) element.visitChildren(find);
    }

    context.visitChildElements(find);
  }
  final field = target?.context;
  if (field != null && field.mounted) {
    target!.requestFocus();
    Scrollable.ensureVisible(
      field,
      alignment: .35,
      duration: const Duration(milliseconds: 200),
    );
  }
  return accepted == true;
}

Future<bool> guideForm(FormState form) async {
  final invalid = form.validateGranularly();
  if (invalid.isEmpty) return true;
  final first = invalid.first;
  final error = first.errorText;
  await guideInput(
    first.context,
    'Check this entry',
    'Please correct this field.\n\n${error ?? 'Review this field and enter a valid value.'}',
    action: 'Fix now',
  );
  if (first.mounted) {
    Scrollable.ensureVisible(first.context, alignment: .35);
    void focus(Element element) {
      final widget = element.widget;
      if (widget is EditableText) {
        widget.focusNode.requestFocus();
      } else {
        element.visitChildren(focus);
      }
    }

    first.context.visitChildElements(focus);
  }
  return false;
}

enum GuidedInput implements TextInputFormatter {
  whole(
    'Whole numbers only',
    r'^[0-9]{1,12}$',
    'Enter digits like 1, 5 or 20. Leave out decimals, signs and unit names.',
    'Edit quantity',
  ),
  measured(
    'Check the quantity',
    r'^[0-9]{1,12}(?:\.[0-9]{0,3})?$',
    'Use up to three decimal places, like 0.25 or 1.125. Leave out the unit.',
    'Edit quantity',
  ),
  money(
    'Check the amount',
    r'^[0-9]{1,10}(?:\.[0-9]{0,2})?$',
    'Use pesos with up to two decimal places, like 1250 or 12.50. Leave out the peso sign and commas.',
    'Edit amount',
  ),
  pin(
    'Four-digit PIN',
    r'^[0-9]{1,4}$',
    'Use exactly four digits, without spaces or letters.',
    'Edit PIN',
  ),
  phone(
    'Check the contact number',
    r'^\+?[0-9 ()-]*$',
    'Use digits with an optional leading +, spaces, hyphens or parentheses.',
    'Edit number',
  ),
  person(
    'Check the name',
    r"^[\p{L}\p{M} .’'\-]+$",
    'Use letters, spaces, periods, apostrophes or hyphens, like María-José Cruz.',
    'Edit name',
  ),
  reference(
    'Check the reference',
    r'^[\p{L}\p{N} ./_:#\-]+$',
    'Copy the transaction reference from the receipt. Use letters, numbers and common separators.',
    'Edit reference',
  );

  const GuidedInput(this.title, this.pattern, this.message, this.action);
  final String title, pattern, message, action;
  static final _last = Expando<DateTime>();
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue next,
  ) {
    if (next.text.isEmpty ||
        next.text == oldValue.text ||
        RegExp(pattern, unicode: true).hasMatch(next.text))
      return next;
    final focus = FocusManager.instance.primaryFocus;
    if (focus != null &&
        DateTime.now().difference(_last[focus] ?? DateTime(0)).inMilliseconds >
            1200) {
      _last[focus] = DateTime.now();
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final context = focus.context;
        if (context == null || !context.mounted || !focus.hasPrimaryFocus)
          return;
        await guideInput(
          context,
          title,
          '$message\n\nThe last edit was rejected. Your previous entry is unchanged.',
          action: action,
          focus: focus,
        );
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
    // Reject the whole change. Filtering individual characters can turn 1.5 into 15.
    return oldValue;
  }
}

Future<bool> guidePayment(
  BuildContext context,
  TextEditingController field,
  int? cents,
  int balance,
) async {
  if (cents != null && cents > 0 && cents <= balance) return false;
  final entered = cents ?? 0;
  final excess = entered > balance && balance > 0;
  final use = await guideInput(
    context,
    balance <= 0
        ? 'No balance due'
        : excess
        ? 'Payment exceeds balance'
        : 'Check the payment',
    balance <= 0
        ? 'There is no remaining balance to pay. Close this form and review the account.'
        : excess
        ? 'Remaining balance   ${standardMoney(balance)}\nEntered payment   ${standardMoney(entered)}\nExcess   ${standardMoney(entered - balance)}\n\nReview the amount before confirming.'
        : 'Enter an amount greater than zero, like 100 or 125.50.',
    action: 'Edit amount',
    controller: field,
    suggestion: excess ? 'Use ${standardMoney(balance)}' : null,
  );
  if (!use || !context.mounted) return false;
  field.text =
      '${balance ~/ 100}.${(balance % 100).toString().padLeft(2, '0')}';
  return true;
}

Future<void> guideStock(
  BuildContext context,
  TextEditingController field,
  int available,
  int perUnit,
  String unit,
  bool measured,
) async {
  final maximum = available <= 0 ? 0 : available ~/ perUnit;
  final display = measured && perUnit == 1000 && available > 0
      ? (available / 1000).toStringAsFixed(3)
      : maximum.toString();
  final use = await guideInput(
    context,
    'Insufficient stock',
    'Available after items already in the cart — $display $unit. Choose a smaller quantity or review your cart.',
    controller: field,
    action: 'Edit quantity',
    suggestion: display == '0' ? null : 'Use $display',
  );
  if (use && context.mounted) field.text = display;
}

/// Warn on repeated external receipt IDs without assuming they are globally unique.
Future<bool> reviewReference(
  BuildContext context,
  Database db,
  PaymentMethod method,
  String input,
) async {
  final value = input.trim();
  if (method == PaymentMethod.cash || value.isEmpty) return true;
  final maya = method == PaymentMethod.maya;
  final table = maya ? 'maya_ledger_entries' : 'gcash_ledger_entries';
  final column = maya ? 'wallet_reference' : 'gcash_reference';
  try {
    final rows = await db.rawQuery(
      'SELECT 1 FROM $table WHERE trim($column)=? COLLATE NOCASE LIMIT 1',
      [value],
    );
    if (!context.mounted || ModalRoute.of(context)?.isCurrent == false)
      return false;
    if (rows.isEmpty) return true;
    return guideInput(
      context,
      'Reference already used',
      'This ${method.label} reference appears in your records. Check the receipt before recording another transaction.',
      action: 'Review receipt',
      suggestion: 'Continue anyway',
    );
  } catch (_) {
    if (context.mounted)
      await guideInput(
        context,
        'Reference check unavailable',
        'Could not check this receipt. Review the wallet history and try again.',
        action: 'Go back',
      );
    return false;
  }
}

Future<bool> reviewOlderDebt(
  BuildContext context,
  CustomerDetails details,
) async {
  if (!context.mounted) return false;
  final debt = DebtBreakdown(details);
  final late =
      (debt.totals[DebtBand.late] ?? 0) + (debt.totals[DebtBand.urgent] ?? 0);
  if (late == 0) return true;
  return guideInput(
    context,
    'Review unpaid UTANG',
    '${details.customer.fullName} has ${standardMoney(late)} unpaid for more than 30 days. Confirm the customer and balance before extending more credit.',
    action: 'Review sale',
    suggestion: 'Confirm new UTANG',
  );
}
