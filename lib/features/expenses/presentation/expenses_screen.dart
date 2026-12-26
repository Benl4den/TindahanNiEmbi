import 'package:tindahan_ni_embi/widgets/input_guidance.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../widgets/app_back_navigation.dart';

import '../../../core/formatters/display_labels.dart';
import '../../../core/formatters/record_reference.dart';

import '../../../widgets/overview_banner.dart';

import '../../../core/formatters/number_format.dart';

import '../../../models/expense.dart';
import '../../../models/payment_method.dart';
import '../../../repositories/expense_repository.dart';
import '../../../services/auth_service.dart';
import '../../../widgets/summary_card.dart';

import '../../../core/layout/tablet_layout.dart';
import '../../../repositories/operations_repository.dart' show SalesRange;

part 'tablet_expenses.dart';

Future<bool> showExpenseEditor(
  BuildContext context,
  ExpenseRepository repository,
  AuthService auth, {
  Expense? original,
}) async {
  final categories = await repository.categories();
  if (!context.mounted) return false;
  if (categories.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Add an active expense category first.')),
    );
    return false;
  }
  return await showDialog<bool>(
        context: context,
        builder: (_) => _ExpenseForm(
          repository: repository,
          auth: auth,
          categories: categories,
          original: original,
        ),
      ) ??
      false;
}

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({
    super.key,
    required this.repository,
    required this.auth,
    this.openAdd = false,
    this.initialDates,
    this.initialPeriod = SalesRange.today,
  });
  final ExpenseRepository repository;
  final AuthService auth;
  final bool openAdd;
  final DateTimeRange? initialDates;
  final SalesRange initialPeriod;
  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  late DateTimeRange period = widget.initialDates ?? _day(DateTime.now());
  late SalesRange selectedPeriod = widget.initialPeriod;
  PaymentMethod? payment;
  String tab = 'Expense History';
  bool? tablet;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wide = TabletLayout.usesSidebar(context);
    if (wide == tablet) return;
    tablet = wide;
    _reload();
  }

  void update(VoidCallback fn) => setState(fn);
  final search = TextEditingController();
  int? categoryId;
  DateTime? date;
  late Future<List<ExpenseCategory>> categoryData;
  late Future<List<Expense>> data;
  late Future<ExpenseSummary> summary;

  @override
  void initState() {
    super.initState();
    if (widget.openAdd) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _edit();
      });
    }
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void _reload() {
    if (tablet == true) {
      data = widget.repository.list(
        from: period.start,
        to: DateUtils.addDaysToDate(period.end, 1),
      );
      return;
    }
    categoryData = widget.repository.categories(activeOnly: false);
    final from = date == null
        ? null
        : DateTime(date!.year, date!.month, date!.day);
    data = widget.repository.list(
      query: search.text,
      categoryId: categoryId,
      from: from,
      to: from?.add(const Duration(days: 1)),
    );
    summary = widget.repository.summary(DateTime.now());
  }

  void _refresh() => setState(_reload);
  String money(int value) => standardMoney(value);

  @override
  Widget build(BuildContext context) =>
      tablet! ? tabletExpenses() : _phoneScreen(context);
  Widget _phoneScreen(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Expenses'),
      actions: [
        IconButton(
          tooltip: 'Manage categories',
          icon: const Icon(Icons.category_outlined),
          onPressed: _manageCategories,
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _edit(),
      icon: const Icon(Icons.add),
      label: const Text('Add Expense'),
    ),
    body: RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          MediaQuery.sizeOf(context).width < 600 ? 16 : 20,
          MediaQuery.sizeOf(context).width < 600 ? 16 : 20,
          MediaQuery.sizeOf(context).width < 600 ? 16 : 20,
          MediaQuery.sizeOf(context).width < 600 ? 112 : 20,
        ),
        children: [
          Text(
            "TODAY'S EXPENSES",
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          FutureBuilder<ExpenseSummary>(
            future: summary,
            builder: (_, s) {
              if (s.hasError) {
                return TextButton(
                  onPressed: () => setState(_reload),
                  child: const Text('Could not load expense totals. Try again'),
                );
              }
              if (s.hasError) return _error(s.error);
              if (!s.hasData) return const LinearProgressIndicator();
              final x = s.data!;
              return LayoutBuilder(
                builder: (context, constraints) {
                  final cards = [
                    SummaryCard(
                      label: 'Total Expenses Today',
                      value: money(x.total),
                    ),
                    SummaryCard(
                      label: 'Number of Expenses',
                      value: '${x.count}',
                    ),
                    SummaryCard(
                      label: 'Largest Expense',
                      value: money(x.largest),
                    ),
                    SummaryCard(
                      label: 'Most Used Category',
                      value: x.topCategory ?? '—',
                    ),
                  ];
                  if (constraints.maxWidth < 600) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [for (final card in cards) card],
                    );
                  }
                  return Wrap(spacing: 12, runSpacing: 12, children: cards);
                },
              );
            },
          ),
          const SizedBox(height: 18),
          TextField(
            controller: search,
            onChanged: (_) => _refresh(),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Search expenses',
            ),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) => Wrap(
              spacing: 12,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: constraints.maxWidth < 300
                      ? constraints.maxWidth
                      : 300,
                  child: FutureBuilder<List<ExpenseCategory>>(
                    future: categoryData,
                    builder: (_, snapshot) => DropdownButtonFormField<int?>(
                      isExpanded: true,
                      initialValue: categoryId,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.category_outlined),
                        labelText: 'Category',
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('All Categories'),
                        ),
                        ...?snapshot.data
                            ?.where((x) => !x.isArchived)
                            .map(
                              (x) => DropdownMenuItem<int?>(
                                value: x.id,
                                child: Text(x.name),
                              ),
                            ),
                      ],
                      onChanged: (value) {
                        categoryId = value;
                        _refresh();
                      },
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_month),
                  label: Text(
                    date == null
                        ? 'All Dates'
                        : MaterialLocalizations.of(context)
                              .formatMediumDate(date!),
                  ),
                  onPressed: _pickDate,
                ),
                if (date != null)
                  TextButton(
                    onPressed: () {
                      date = null;
                      _refresh();
                    },
                    child: const Text('Clear date'),
                  ),
              ],
            ),
          ),
          FutureBuilder<List<Expense>>(
            future: data,
            builder: (_, s) {
              if (s.hasError) return _error(s.error);
              if (!s.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (s.data!.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(
                    child: Text('No expenses match these filters.'),
                  ),
                );
              }
              return Column(
                children: s.data!
                    .map(
                      (x) => Card(
                        child: MediaQuery.sizeOf(context).width < 600
                            ? InkWell(
                                onTap: () => _details(x.id),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        x.description,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${x.categoryName}\n${_when(x.expenseDateTime.toLocal())} • ${x.status}',
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        money(x.amountCentavos),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge,
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : ListTile(
                                minVerticalPadding: 16,
                                leading: const CircleAvatar(
                                  child: Icon(Icons.receipt_long),
                                ),
                                title: Text(
                                  x.description,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  '${x.categoryName}\n${_when(x.expenseDateTime.toLocal())} • ${x.status}',
                                ),
                                trailing: Text(
                                  money(x.amountCentavos),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                onTap: () => _details(x.id),
                              ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
          const SizedBox(height: 90),
        ],
      ),
    ),
  );

  Widget _error(Object? e) => const Padding(
    padding: EdgeInsets.all(20),
    child: Text(
      'Expenses could not be loaded. Please try again.',
      style: TextStyle(color: Colors.red),
    ),
  );
  String _when(DateTime d) =>
      '${MaterialLocalizations.of(context).formatMediumDate(d)} • ${TimeOfDay.fromDateTime(d).format(context)}';
  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: date ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      date = picked;
      _refresh();
    }
  }

  Future<void> _edit({Expense? original}) async {
    final saved = await showExpenseEditor(
      context,
      widget.repository,
      widget.auth,
      original: original,
    );
    if (saved && mounted) _refresh();
  }

  Future<void> _details(int id) async {
    final expense = await widget.repository.get(id);
    if (!mounted) return;
    final action = await showDialog<String>(
      context: context,
      builder: (c) => tablet!
          ? _TabletDetails(expense)
          : AlertDialog(
              title: const Text('Expense details'),
              content: SizedBox(
                width: 600,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OverviewBanner(
                        title: expense.categoryName,
                        value: money(expense.amountCentavos),
                        caption:
                            '${displayRecordReference(expense.reference)} • ${_displayStatus(expense.status)}',
                        icon: Icons.receipt_long_outlined,
                      ),
                      const SizedBox(height: 20),
                      _detail('Status', _displayStatus(expense.status)),
                      _detail('Category', expense.categoryName),
                      _detail('Amount', money(expense.amountCentavos)),
                      _detail('Paid via', expense.paymentMethod.label),
                      if (expense.gcashReference != null)
                        _detail('GCash Reference', expense.gcashReference!),
                      _detail(
                        'Expense date/time',
                        _when(expense.expenseDateTime.toLocal()),
                      ),
                      _detail('Description', expense.description),
                      if (expense.notes != null)
                        _detail('Notes', expense.notes!),
                      if (expense.referenceNo != null)
                        _detail('Reference No.', expense.referenceNo!),
                      _detail('Created', _when(expense.createdAt.toLocal())),
                      if (expense.correctedByReference != null)
                        _detail(
                          'Updated record',
                          displayRecordReference(expense.correctedByReference!),
                        ),
                      if (expense.correctionOfReference != null)
                        _detail(
                          'Original record',
                          displayRecordReference(
                            expense.correctionOfReference!,
                          ),
                        ),
                      if (expense.reason != null)
                        _detail('Reason', expense.reason!),
                      if (expense.changedByName != null)
                        _detail(
                          expense.status == 'REVERSED'
                              ? 'Cancelled By'
                              : 'Fixed By',
                          expense.changedByName!,
                        ),
                      if (expense.changedAt != null)
                        _detail('Changed', _when(expense.changedAt!.toLocal())),
                    ],
                  ),
                ),
              ),
              actions: [
                if (expense.status == 'POSTED')
                  TextButton(
                    onPressed: () => Navigator.pop(c, 'reverse'),
                    child: const Text('Cancel Expense Record'),
                  ),
                if (expense.status == 'POSTED')
                  FilledButton(
                    onPressed: () => Navigator.pop(c, 'correct'),
                    child: const Text('Fix Expense Details'),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: const Text('Close'),
                ),
              ],
            ),
    );
    if (!mounted) return;
    if (action == 'correct') await _edit(original: expense);
    if (action == 'reverse') await _reverse(expense);
  }

  Widget _detail(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const Divider(height: 16),
      ],
    ),
  );

  String _displayStatus(String status) => DisplayLabels.status(status);

  Future<void> _reverse(Expense expense) async {
    final reason = TextEditingController(), pin = TextEditingController();
    var busy = false, error = '', submitted = false;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (outer) => StatefulBuilder(
        builder: (_, setLocal) => AlertDialog(
          scrollable: true,
          title: const Text('Cancel Expense Record?'),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'This will cancel this saved expense. The original record will remain in history.',
                ),
                TextField(
                  controller: reason,
                  onChanged: (_) {
                    if (submitted) setLocal(() {});
                  },
                  decoration: InputDecoration(
                    labelText: 'Reason',
                    errorText: submitted && reason.text.trim().isEmpty
                        ? 'Enter a reason for cancellation.'
                        : null,
                  ),
                ),
                TextField(
                  controller: pin,
                  onChanged: (_) {
                    if (submitted || error == 'Incorrect Owner PIN.') {
                      setLocal(() => error = '');
                    }
                  },
                  obscureText: true,
                  inputFormatters: [GuidedInput.pin],
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Owner PIN',
                    errorText: submitted && pin.text.isEmpty
                        ? 'Enter your Owner PIN.'
                        : error == 'Incorrect Owner PIN.'
                        ? error
                        : null,
                  ),
                ),
                if (error.isNotEmpty && error != 'Incorrect Owner PIN.')
                  Text(error, style: const TextStyle(color: Colors.red)),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(outer, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (reason.text.trim().isEmpty || pin.text.isEmpty) {
                        setLocal(() {
                          submitted = true;
                          error = '';
                        });
                        return;
                      }
                      setLocal(() {
                        busy = true;
                        error = '';
                      });
                      try {
                        final role = await widget.auth.verify(pin.text);
                        if (role != UserRole.owner) {
                          throw const ExpenseException('Incorrect Owner PIN.');
                        }
                        await widget.repository.reverse(
                          expense.id,
                          reason: reason.text,
                          ownerPinAuthorized: true,
                        );
                        if (outer.mounted) Navigator.pop(outer, true);
                      } catch (e) {
                        if (outer.mounted) {
                          setLocal(() {
                            busy = false;
                            error = e is ExpenseException ? e.message : 'Expense could not be cancelled. Please try again.';
                          });
                        }
                      }
                    },
              child: Text(busy ? 'Cancelling…' : 'Confirm Cancellation'),
            ),
          ],
        ),
      ),
    );
    reason.dispose();
    pin.dispose();
    if (ok == true && mounted) _refresh();
  }

  Future<void> _manageCategories() async {
    await showDialog<void>(
      context: context,
      builder: (c) => _CategoryManager(repository: widget.repository),
    );
    if (mounted) _refresh();
  }
}

class _ExpenseForm extends StatefulWidget {
  const _ExpenseForm({
    required this.repository,
    required this.auth,
    required this.categories,
    this.original,
  });
  final ExpenseRepository repository;
  final AuthService auth;
  final List<ExpenseCategory> categories;
  final Expense? original;
  @override
  State<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<_ExpenseForm> {
  late int categoryId;
  late DateTime when;
  late final TextEditingController amount,
      description,
      notes,
      reference,
      gcashReference,
      reason,
      pin;
  late PaymentMethod paymentMethod;
  String error = '';
  bool busy = false;
  bool submitted = false;
  String? pinIssue;
  @override
  void initState() {
    super.initState();
    final x = widget.original;
    categoryId = x?.categoryId ?? widget.categories.first.id;
    when = x?.expenseDateTime.toLocal() ?? DateTime.now();
    paymentMethod = x?.paymentMethod ?? PaymentMethod.cash;
    amount = TextEditingController(
      text: x == null ? '' : (x.amountCentavos / 100).toStringAsFixed(2),
    );
    description = TextEditingController(text: x?.description);
    notes = TextEditingController(text: x?.notes);
    reference = TextEditingController(text: x?.referenceNo);
    gcashReference = TextEditingController(text: x?.gcashReference);
    reason = TextEditingController();
    pin = TextEditingController();
  }

  @override
  void dispose() {
    for (final x in [
      amount,
      description,
      notes,
      reference,
      gcashReference,
      reason,
      pin,
    ]) {
      x.dispose();
    }
    super.dispose();
  }

  int? get cents {
    return parseMoneyCentavos(amount.text);
  }

  String? get amountError {
    if (!submitted) return null;
    if (amount.text.trim().isEmpty) return 'Enter an amount.';
    if (cents == null) return 'Use pesos with up to two decimal places.';
    if (cents! <= 0) return 'Amount must be greater than ₱0.00.';
    return null;
  }

  String? get descriptionError => submitted && description.text.trim().isEmpty
      ? 'Enter a description or purpose.'
      : null;

  String? get reasonError =>
      submitted && widget.original != null && reason.text.trim().isEmpty
      ? 'Enter a reason for this fix.'
      : null;

  String? get pinError =>
      submitted && widget.original != null && pin.text.isEmpty
      ? 'Enter your Owner PIN.'
      : pinIssue;

  @override
  Widget build(BuildContext context) => PageBackGuard(
    controllers: [
      amount,
      description,
      notes,
      reference,
      gcashReference,
      reason,
      pin,
    ],
    changeToken: (categoryId, when, paymentMethod),
    busy: busy,
    child: TabletLayout.usesSidebar(context)
        ? tabletEditor()
        : _buildContent(context),
  );

  void edit(VoidCallback fn) => setState(fn);
  Widget _buildContent(BuildContext context) => AlertDialog(
    title: Text(
      widget.original == null ? 'Add Expense' : 'Fix Expense Details',
    ),
    content: SizedBox(
      width: 650,
      child: SingleChildScrollView(
        child: Column(
          children: [
            if (widget.original != null)
              Card(
                child: ListTile(
                  title: const Text('ORIGINAL'),
                  subtitle: Text(
                    '${widget.original!.categoryName} • ${standardMoney(widget.original!.amountCentavos)}\n${widget.original!.description}',
                  ),
                ),
              ),
            DropdownButtonFormField<int>(
              isExpanded: true,
              initialValue: categoryId,
              decoration: const InputDecoration(labelText: 'Expense Category'),
              items: widget.categories
                  .map(
                    (x) => DropdownMenuItem(value: x.id, child: Text(x.name)),
                  )
                  .toList(),
              onChanged: busy ? null : (v) => setState(() => categoryId = v!),
            ),
            TextField(
              inputFormatters: [GuidedInput.money],
              controller: amount,
              onChanged: (_) {
                if (submitted) setState(() {});
              },
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Amount (₱)',
                errorText: amountError,
              ),
            ),
            const SizedBox(height: 12),
            if (MediaQuery.sizeOf(context).width < 600)
              DropdownButtonFormField<PaymentMethod>(
                isExpanded: true,
                initialValue: paymentMethod,
                decoration: const InputDecoration(labelText: 'Paid via'),
                items: const [
                  DropdownMenuItem(
                    value: PaymentMethod.cash,
                    child: Text('Cash'),
                  ),
                  DropdownMenuItem(
                    value: PaymentMethod.gcash,
                    child: Text('GCash'),
                  ),
                  DropdownMenuItem(
                    value: PaymentMethod.maya,
                    child: Text('Maya'),
                  ),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => paymentMethod = value!),
              )
            else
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
                onSelectionChanged: busy
                    ? null
                    : (value) => setState(() => paymentMethod = value.single),
              ),
            if (paymentMethod != PaymentMethod.cash)
              TextField(
                inputFormatters: [GuidedInput.reference],
                controller: gcashReference,
                decoration: InputDecoration(
                  labelText: paymentMethod == PaymentMethod.maya
                      ? 'Maya Reference (optional)'
                      : 'GCash Reference (optional)',
                  prefixIcon: Icon(Icons.tag),
                ),
              ),
            TextField(
              controller: description,
              onChanged: (_) {
                if (submitted) setState(() {});
              },
              decoration: InputDecoration(
                labelText: 'Description / Purpose',
                errorText: descriptionError,
              ),
            ),
            TextField(
              controller: notes,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
            ),
            TextField(
              controller: reference,
              decoration: const InputDecoration(
                labelText: 'Reference No. (optional)',
              ),
            ),
            ListTile(
              title: const Text('Date and time'),
              subtitle: Text(
                '${when.month}/${when.day}/${when.year} • ${TimeOfDay.fromDateTime(when).format(context)}',
              ),
              trailing: const Icon(Icons.edit_calendar),
              onTap: busy ? null : _pickWhen,
            ),
            if (widget.original != null) ...[
              Card(
                child: ListTile(
                  title: const Text('FIXED'),
                  subtitle: Text(
                    'New amount: ${standardMoney(cents ?? 0)}\nDifference: ${_difference()}',
                  ),
                ),
              ),
              TextField(
                controller: reason,
                onChanged: (_) {
                  if (submitted) setState(() {});
                },
                decoration: InputDecoration(
                  labelText: 'Reason for this fix',
                  errorText: reasonError,
                ),
              ),
              TextField(
                controller: pin,
                onChanged: (_) {
                  if (submitted || pinIssue != null) {
                    setState(() => pinIssue = null);
                  }
                },
                obscureText: true,
                inputFormatters: [GuidedInput.pin],
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Owner PIN',
                  errorText: pinError,
                ),
              ),
            ],
            if (error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(error, style: const TextStyle(color: Colors.red)),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.maybePop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: busy ? null : _save,
        child: Text(busy ? 'Saving…' : 'Save'),
      ),
    ],
  );
  String _difference() {
    final diff = (cents ?? 0) - widget.original!.amountCentavos;
    return '${diff < 0
        ? '-'
        : diff > 0
        ? '+'
        : ''}${standardMoney(diff.abs())}';
  }

  Future<void> _pickWhen() async {
    final d = await showDatePicker(
      context: context,
      initialDate: when,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(when),
    );
    if (t != null) {
      setState(() => when = DateTime(d.year, d.month, d.day, t.hour, t.minute));
    }
  }

  Future<void> _save() async {
    if (busy) return;
    setState(() {
      submitted = true;
      error = '';
    });
    if (!widget.categories.any((c) => c.id == categoryId)) {
      setState(() => error = 'Choose an active expense category.');
      return;
    }
    if (amountError != null ||
        descriptionError != null ||
        reasonError != null ||
        pinError != null) {
      await guideInput(
        context,
        'Check the expense',
        amountError ?? descriptionError ?? reasonError ?? pinError!,
        controller: amountError != null
            ? amount
            : descriptionError != null
            ? description
            : reasonError != null
            ? reason
            : pin,
        action: 'Fix now',
      );
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      if (widget.original == null &&
          !await reviewReference(
            context,
            widget.repository.db,
            paymentMethod,
            gcashReference.text,
          )) {
        if (mounted) setState(() => busy = false);
        return;
      }
      if (!mounted) return;
      final draft = ExpenseDraft(
        categoryId: categoryId,
        amountCentavos: cents!,
        description: description.text,
        expenseDateTime: when,
        notes: notes.text,
        referenceNo: reference.text,
        paymentMethod: paymentMethod,
        gcashReference: paymentMethod != PaymentMethod.cash
            ? gcashReference.text
            : null,
      );
      if (widget.original == null) {
        await widget.repository.add(draft);
      } else {
        final role = await widget.auth.verify(pin.text);
        if (role != UserRole.owner) {
          throw const ExpenseException('Incorrect Owner PIN.');
        }
        await widget.repository.correct(
          widget.original!.id,
          draft,
          reason: reason.text,
          ownerPinAuthorized: true,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          if (e is ExpenseException && e.message == 'Incorrect Owner PIN.') {
            pinIssue = e.message;
          } else {
            error = e is ExpenseException
                ? e.message
                : 'Expense could not be saved. Please try again.';
          }
        });
      }
    }
  }
}

class _CategoryManager extends StatefulWidget {
  const _CategoryManager({required this.repository});
  final ExpenseRepository repository;
  @override
  State<_CategoryManager> createState() => _CategoryManagerState();
}

class _CategoryManagerState extends State<_CategoryManager> {
  final name = TextEditingController();
  late Future<List<ExpenseCategory>> data;
  String error = '';
  bool submitted = false;
  @override
  void initState() {
    super.initState();
    data = widget.repository.categories(activeOnly: false);
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void reload() =>
      setState(() => data = widget.repository.categories(activeOnly: false));
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Expense Categories'),
    content: SizedBox(
      width: 520,
      height: 500,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: name,
                  onChanged: (_) {
                    if (submitted) setState(() {});
                  },
                  decoration: InputDecoration(
                    labelText: 'New category',
                    errorText: submitted && name.text.trim().isEmpty
                        ? 'Enter a category name.'
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _add, child: const Text('Add')),
            ],
          ),
          if (error.isNotEmpty)
            Text(error, style: const TextStyle(color: Colors.red)),
          Expanded(
            child: FutureBuilder<List<ExpenseCategory>>(
              future: data,
              builder: (_, snapshot) => ListView(
                children: (snapshot.data ?? const <ExpenseCategory>[])
                    .map(
                      (x) => ListTile(
                        title: Text(x.name),
                        subtitle: Text(x.isArchived ? 'Archived' : 'Active'),
                        trailing: x.isArchived
                            ? null
                            : IconButton(
                                tooltip: 'Archive',
                                icon: const Icon(Icons.archive_outlined),
                                onPressed: () async {
                                  await widget.repository.archiveCategory(x.id);
                                  reload();
                                },
                              ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ],
      ),
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
  Future<void> _add() async {
    setState(() => submitted = true);
    if (name.text.trim().isEmpty) return;
    try {
      await widget.repository.addCategory(name.text);
      name.clear();
      error = '';
      submitted = false;
      reload();
    } catch (e) {
      setState(
        () => error = e is ExpenseException
            ? e.message
            : 'Category could not be added.',
      );
    }
  }
}
