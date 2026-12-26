import '../../../services/utang_export_service.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/formatters/number_format.dart';
import '../../../core/theme/phone_theme.dart';
import '../../../repositories/dashboard_repository.dart';
import '../../../repositories/inventory_repository.dart';
import '../../../repositories/operations_repository.dart';
import '../../../repositories/product_sales_ranking.dart';
import '../../../repositories/reports_repository.dart';
import '../../../repositories/transaction_history_repository.dart';
import '../../../services/app_refresh_controller.dart';
import '../../../services/settings_service.dart';
import '../../../widgets/brand_logo.dart';
import '../../operations/presentation/daily_closing_screen.dart';
import '../../reports/presentation/reports_screen.dart';
import '../../shell/app_destination.dart';
import 'sales_trend_chart.dart';
import '../../../services/utang_aging.dart';
import '../../../models/customer.dart';
import '../../../repositories/customer_repository.dart';
import '../../../repositories/payment_repository.dart';
import '../../../repositories/product_repository.dart';
import '../../../repositories/utang_repository.dart';
import '../../../repositories/reversal_repository.dart';
import '../../utang/presentation/utang_flow.dart';
import '../../payments/presentation/payment_screen.dart';

import '../../../repositories/cash_sale_repository.dart';
import '../../cash_sales/presentation/daily_sales_screen.dart';
import '../../cash_sales/presentation/sale_details_screen.dart';
import '../../inventory/presentation/inventory_screen.dart';

import '../../../repositories/expense_repository.dart';
import '../../../services/auth_service.dart';
import '../../expenses/presentation/expenses_screen.dart';

part 'dashboard_sections.dart';
part 'tablet_overview.dart';

bool _shortScreen(BuildContext context) =>
    MediaQuery.sizeOf(context).height < 720;

class PhoneDashboard extends StatefulWidget {
  const PhoneDashboard({
    super.key,
    required this.database,
    required this.navigate,
    required this.refreshRevision,
    this.initialRange = SalesRange.today,
    this.onRangeChanged,
    this.tabletLayout = false,
  });
  final SalesRange initialRange;
  final ValueChanged<SalesRange>? onRangeChanged;
  final bool tabletLayout;
  final Database database;
  final ValueChanged<AppDestination> navigate;
  final int refreshRevision;

  @override
  State<PhoneDashboard> createState() => _PhoneDashboardState();
}

typedef _Overview = ({
  Map<int, AccountAges> debts,
  StoreProfile profile,
  OwnedInventoryHealth stock,
  PhoneSalesReport report,
  DashboardBalances balances,
  DailyClosingSnapshot? closing,
  List<TransactionHistoryEntry> activity,
  DateTimeRange? dates,
});

class _PhoneDashboardState extends State<PhoneDashboard>
    with WidgetsBindingObserver {
  late SalesRange range = widget.initialRange;
  DateTimeRange? dates;
  _Overview? overview;
  bool hidden = true, failed = false, saving = false;
  Timer? boundary;
  int request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppRefreshController.instance.addListener(_refresh);
    _load();
  }

  @override
  void didUpdateWidget(PhoneDashboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.database != widget.database ||
        oldWidget.refreshRevision != widget.refreshRevision) {
      if (oldWidget.database != widget.database) overview = null;
      _refresh();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    boundary?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    AppRefreshController.instance.removeListener(_refresh);
    super.dispose();
  }

  bool _queued = false;
  void _refresh() {
    if (_queued) return;
    _queued = true;
    scheduleMicrotask(() {
      _queued = false;
      if (mounted) unawaited(_load());
    });
  }

  Future<void> _load({bool periodOnly = false}) async {
    final revision = ++request;
    final now = DateTime.now();
    boundary?.cancel();
    final next = DateTime(
      now.year,
      now.month,
      now.day,
      range.isDay ? now.hour + 1 : 24,
    );
    boundary = Timer(next.difference(now), _refresh);
    final db = widget.database;
    final cached = periodOnly ? overview : null;
    final settings = SettingsService(db);
    try {
      final (
        profile,
        stock,
        report,
        preference,
        balances,
        closing,
        activity,
        debts,
      ) = await (
        cached == null ? settings.storeProfile : Future.value(cached.profile),
        cached == null
            ? InventoryRepository(db).ownedHealth()
            : Future.value(cached.stock),
        OperationsRepository(db).phoneSales(
          range,
          now: now,
          customStart: dates?.start,
          customEnd: dates?.end,
        ),
        overview == null ? settings.dashboardAmountsHidden : Future.value(null),
        cached == null
            ? DashboardRepository(db).currentBalances()
            : Future.value(cached.balances),
        OperationsRepository(db).snapshotFor(now),
        cached == null
            ? TransactionHistoryRepository(db).dashboardActivity()
            : Future.value(cached.activity),
        cached == null ? loadUtangAges(db) : Future.value(cached.debts),
      ).wait;
      if (!mounted || revision != request) return;
      setState(() {
        overview = (
          debts: debts,
          profile: profile,
          stock: stock,
          report: report,
          balances: balances,
          closing: closing,
          activity: activity,
          dates: dates,
        );
        if (preference != null) hidden = preference;
        failed = false;
      });
    } catch (_) {
      if (mounted && revision == request) setState(() => failed = true);
    }
  }

  Future<void> _selectRange(SalesRange next) async {
    DateTimeRange? picked;
    if (next == SalesRange.single) {
      final day = await showDatePicker(
        context: context,
        helpText: 'Select a date',
        confirmText: 'Apply',
        initialDate: dates?.start ?? overview?.report.start ?? DateTime.now(),
        firstDate: DateTime(2020),
        lastDate: DateTime.now(),
      );
      if (!mounted || day == null) return;
      picked = DateTimeRange(start: day, end: day);
    } else if (next == SalesRange.custom) {
      picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime.now(),
        initialDateRange: dates,
      );
      if (!mounted || picked == null) return;
    }
    await _applyRange(next, picked);
  }

  Future<void> _applyRange(SalesRange next, DateTimeRange? picked) async {
    if (range == next && picked == dates) return;
    setState(() {
      range = next;
      dates = picked;
    });
    widget.onRangeChanged?.call(next);
    await _load(periodOnly: true);
  }

  Widget _dayNavigation(DateTime day) {
    final today = DateUtils.dateOnly(DateTime.now());
    void move(int offset) {
      final target = DateTime(day.year, day.month, day.day + offset);
      if (target.isAfter(today) || target.isBefore(DateTime(2020))) return;
      if (target == today) {
        _applyRange(SalesRange.today, null);
      } else {
        _applyRange(
          SalesRange.single,
          DateTimeRange(start: target, end: target),
        );
      }
    }

    return Row(
      children: [
        IconButton(
          tooltip: 'Previous day',
          icon: const Icon(Icons.chevron_left),
          onPressed: day.isAfter(DateTime(2020)) ? () => move(-1) : null,
        ),
        Expanded(
          child: TextButton.icon(
            onPressed: () => _selectRange(SalesRange.single),
            icon: const Icon(Icons.calendar_today_outlined, size: 18),
            label: Text(
              MaterialLocalizations.of(context).formatFullDate(day),
              style: const TextStyle(fontWeight: FontWeight.w400),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Next day',
          icon: const Icon(Icons.chevron_right),
          onPressed: day.isBefore(today) ? () => move(1) : null,
        ),
      ],
    );
  }

  Future<void> _chooseAccount(String kind) async {
    final db = widget.database;
    final customers = SqliteCustomerRepository(db);
    final products = SqliteProductRepository(db);
    final payments = PaymentRepository(db, actorRole: 'OWNER');
    final credit = UtangRepository(db, actorRole: 'OWNER');
    final now = DateTime.now();
    final debts = overview!.debts;
    final list = customers.searchActive();
    var query = '';
    final customer = await showModalBottomSheet<Customer>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
        child: FractionallySizedBox(
          heightFactor: .85,
          child: StatefulBuilder(
            builder: (context, update) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: TextField(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      labelText: switch (kind) {
                        'utang' => 'New UTANG · Select customer',
                        'payment' => 'Record payment · Select customer',
                        'late' => 'Unpaid for 31+ days',
                        _ => 'Customers with balances',
                      },
                    ),
                    onChanged: (v) =>
                        update(() => query = v.trim().toLowerCase()),
                  ),
                ),
                Expanded(
                  child: FutureBuilder<List<Customer>>(
                    future: list,
                    builder: (_, snapshot) {
                      if (snapshot.hasError)
                        return const Center(
                          child: Text('Could not load customers.'),
                        );
                      if (!snapshot.hasData)
                        return const Center(child: CircularProgressIndicator());
                      final matches = snapshot.data!
                          .where(
                            (c) =>
                                (kind == 'utang' || c.balanceCentavos > 0) &&
                                (kind != 'late' ||
                                    _late(debts[c.id], now) > 0) &&
                                '${c.fullName} ${c.nickname ?? ''}'
                                    .toLowerCase()
                                    .contains(query),
                          )
                          .toList();
                      if (matches.isEmpty)
                        return Center(
                          child: TextButton(
                            onPressed: () {
                              Navigator.pop(sheet);
                              widget.navigate(AppDestination.utang);
                            },
                            child: const Text(
                              'No matches · Open customer list',
                            ),
                          ),
                        );
                      return ListView.builder(
                        itemCount: matches.length,
                        itemBuilder: (_, i) {
                          final c = matches[i];
                          return ListTile(
                            title: Text(c.fullName),
                            subtitle: hidden
                                ? null
                                : Text(
                                    kind == 'late'
                                        ? '31+ days · ${standardMoney(_late(debts[c.id], now))}'
                                        : 'Balance · ${standardMoney(c.balanceCentavos)}',
                                  ),
                            onTap: () => Navigator.pop(sheet, c),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || customer == null) return;
    if (kind == 'payment') {
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => Dialog(
          insetPadding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620, maxHeight: 620),
            child: PaymentScreen(customer: customer, repository: payments),
          ),
        ),
      );
    } else {
      final items = kind == 'utang' ? await products.searchActive() : null;
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => items != null
              ? UtangProductsScreen(
                  customer: customer,
                  products: items,
                  customers: customers,
                  utang: credit,
                )
              : CustomerUtangScreen(
                  customerId: customer.id,
                  customers: customers,
                  products: products,
                  utang: credit,
                  payments: payments,
                  reversals: ReversalRepository(db),
                ),
        ),
      );
    }
    if (mounted) _refresh();
  }

  Future<void> _salesHistory(DateTime day) async {
    final repo = CashSaleRepository(widget.database, actorRole: 'OWNER');
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (ctx) => DailySalesScreen(
          repo: repo,
          initialDay: day,
          receipt: (entry) => showSaleReceipt(
            ctx,
            repo,
            entry,
            reversals: ReversalRepository(widget.database),
          ),
        ),
      ),
    );
  }

  Future<void> _openExpenses(PhoneSalesReport report) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ExpensesScreen(
          repository: ExpenseRepository(widget.database),
          auth: AuthService(widget.database),
          initialDates: DateTimeRange(
            start: report.start,
            end: DateUtils.dateOnly(report.points.last.at),
          ),
          initialPeriod: report.range,
        ),
      ),
    );
    if (mounted) _refresh();
  }

  Future<void> _addExpense() async {
    final saved = await showExpenseEditor(
      context,
      ExpenseRepository(widget.database),
      AuthService(widget.database),
    );
    if (saved && mounted) _refresh();
  }

  Future<void> _stockIn() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => InventoryScreen(
          repository: InventoryRepository(widget.database, actorRole: 'OWNER'),
          openStockIn: true,
        ),
      ),
    );
  }

  Future<void> _openClosing() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DailyClosingScreen(
          exportService: UtangExportService(
            widget.database,
            actorRole: 'OWNER',
          ),
          repository: OperationsRepository(widget.database),
        ),
      ),
    );
    if (mounted) _refresh();
  }

  Future<void> _toggle() async {
    if (saving) return;
    setState(() {
      hidden = !hidden;
      saving = true;
    });
    try {
      await SettingsService(widget.database).setDashboardAmountsHidden(hidden);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save your visibility preference.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final background = theme.scaffoldBackgroundColor;
    final data = overview;
    final tight = _shortScreen(context);
    final tablet = widget.tabletLayout;
    final size = MediaQuery.sizeOf(context);
    final landscapeTablet = tablet && size.width > size.height;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: background,
            systemNavigationBarIconBrightness: dark
                ? Brightness.light
                : Brightness.dark,
          ),
      child: Scaffold(
        body: SafeArea(
          child: failed
              ? Center(
                  child: TextButton(
                    onPressed: _refresh,
                    child: const Text('Could not load overview. Try again'),
                  ),
                )
              : data == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      tablet ? (landscapeTablet ? 16 : 20) : 16,
                      tablet ? (landscapeTablet ? 14 : 20) : (tight ? 8 : 16),
                      tablet ? (landscapeTablet ? 16 : 20) : 16,
                      tablet ? (landscapeTablet ? 16 : 20) : 16,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: tablet
                              ? (landscapeTablet ? 1180 : 760)
                              : 640,
                        ),
                        child: LayoutBuilder(
                          builder: (context, box) => _sections(
                            context,
                            data,
                            twoColumns:
                                tablet &&
                                box.maxWidth >=
                                    MediaQuery.textScalerOf(context).scale(14) *
                                        41,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _sections(
    BuildContext context,
    _Overview data, {
    required bool twoColumns,
  }) {
    final tablet = widget.tabletLayout;
    final tight = _shortScreen(context);
    final gap = tablet
        ? 10.0
        : tight
        ? 12.0
        : 18.0;
    void history() => _salesHistory(
      data.report.range.isDay ? data.report.start : DateTime.now(),
    );
    final ready = data.report.range == range && data.dates == dates;
    final heading = Theme.of(context).textTheme.titleLarge?.copyWith(
      fontSize: widget.tabletLayout ? 21 : 19,
      fontWeight: FontWeight.w500,
    );
    void openDetail(_Detail detail) {
      if (tablet && detail == _Detail.expenses) {
        _openExpenses(data.report);
      } else {
        _showReport(context, widget.database, data, detail);
      }
    }

    final summary = ready
        ? _FinancialCard(
            tablet: tablet,
            onSales: tablet && data.report.range.isDay ? history : null,
            report: data.report,
            hidden: hidden,
            onToggle: _toggle,
            openDetail: openDetail,
          )
        : const SizedBox(
            height: 196,
            child: Center(child: CircularProgressIndicator()),
          );
    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Quick Actions', style: heading),
        SizedBox(height: tight ? 8 : 12),
        _QuickActions(
          onHistory: tablet ? history : null,
          stockIn: tablet ? _stockIn : null,
          customerAction: (id) => _chooseAccount(id),
          navigate: (target) {
            if (tablet && target == AppDestination.expenses) {
              _addExpense();
            } else if (target == AppDestination.dailyClosing) {
              _openClosing();
            } else {
              widget.navigate(target);
            }
          },
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tablet)
          _tabletHeader(data, ready)
        else
          _header(context, data.profile),
        SizedBox(height: tight ? 8 : 14),
        if (tablet)
          _TabletPeriods(range, _selectRange)
        else
          _PeriodSelector(range: range, onChange: _selectRange),
        if (!tablet && range.isDay && ready)
          _dayNavigation(data.report.start)
        else if (!range.isDay && dates != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _dateLabel(context, dates!),
              textAlign: TextAlign.center,
            ),
          ),
        SizedBox(height: gap),
        summary,
        if (tablet && ready) ...[
          const SizedBox(height: 10),
          _TabletMoney(data.report, hidden, openDetail),
        ],
        SizedBox(height: gap),
        if (tablet)
          Card(
            elevation: 0,
            margin: EdgeInsets.zero,
            shape: _tabletShape(context),
            child: Padding(padding: const EdgeInsets.all(12), child: actions),
          )
        else
          actions,
        SizedBox(height: tight ? 4 : 10),
        if (ready)
          _ReportSections(
            tablet: tablet,
            inventory: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => widget.navigate(AppDestination.inventory),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('Current Inventory', style: heading),
                        ),
                        const Tooltip(
                          message: 'Open Inventory',
                          child: Icon(Icons.chevron_right_rounded, size: 26),
                        ),
                      ],
                    ),
                  ),
                  _StockSummary(stock: data.stock),
                ],
              ),
            ),
            accounts: (kind) => _chooseAccount(kind),
            data: data,
            hidden: hidden,
            twoColumns: twoColumns,
            openDetail: openDetail,
            openClosing: _openClosing,
            openRanking: () =>
                _showRanking(context, widget.database, data.report),
            navigate: widget.navigate,
          ),
      ],
    );
  }

  Widget _tabletHeader(_Overview data, bool ready) {
    final profile = data.profile;
    final name = profile.ownerName.isEmpty
        ? profile.storeName
        : profile.ownerName;
    final title = Text(
      'Good day, $name!',
      style: Theme.of(context).textTheme.titleLarge
          ?.copyWith(fontWeight: FontWeight.w600),
    );
    final date = range.isDay && ready
        ? _dayNavigation(data.report.start)
        : Text(
            MaterialLocalizations.of(context).formatFullDate(DateTime.now()),
            style: Theme.of(context).textTheme.bodyMedium,
          );
    final bell = IconButton(
      tooltip: 'Stock alerts',
      onPressed: () => widget.navigate(AppDestination.restock),
      icon: const Icon(Icons.notifications_none_rounded),
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= MediaQuery.textScalerOf(context).scale(14) * 42) {
          return Row(
            children: [
              Expanded(child: title),
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(14) * 24,
                child: Center(child: date),
              ),
              bell,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: title),
                bell,
              ],
            ),
            date,
          ],
        );
      },
    );
  }

  Widget _header(BuildContext context, StoreProfile profile) {
    final theme = Theme.of(context);
    final name = profile.ownerName.isNotEmpty
        ? profile.ownerName
        : profile.storeName;
    final now = DateTime.now();
    final weekday = const [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ][now.weekday - 1];
    final month = const [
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
    ][now.month - 1];
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFF009865),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const BrandLogo(size: 34, dark: true),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Good day, $name!',
                key: const ValueKey('phone-dashboard-store-name'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontFamily: 'Inter',
                  fontSize: 20,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -.45,
                ),
              ),
              Text(
                '$weekday, $month ${now.day}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontFamily: 'Inter',
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Stock alerts',
          icon: const Icon(Icons.notifications_none_rounded, size: 26),
          onPressed: () => widget.navigate(AppDestination.restock),
        ),
      ],
    );
  }
}

Duration _duration(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 270);

class _PeriodSelector extends StatelessWidget {
  const _PeriodSelector({required this.range, required this.onChange});
  final SalesRange range;
  final ValueChanged<SalesRange> onChange;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = PhoneTheme.accent(theme);
    return LayoutBuilder(
      builder: (context, box) {
        const labels = {
          SalesRange.today: 'Today',
          SalesRange.yesterday: 'Yesterday',
          SalesRange.week: 'This Week',
          SalesRange.month: 'This Month',
          SalesRange.single: 'Single Date',
          SalesRange.custom: 'Date Range',
        };
        final unit = MediaQuery.textScalerOf(context).scale(14) * 7.3;
        final columns =
            !PhoneTheme.isPhone(context) && box.maxWidth >= unit * 6 + 4
            ? 6
            : box.maxWidth >= unit * 3 + 4
            ? 3
            : 2;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainer,
            borderRadius: BorderRadius.circular(columns == 6 ? 30 : 18),
          ),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Column(
              children: [
                for (var i = 0; i < labels.length; i += columns)
                  Row(
                    children: [
                      for (final period in labels.keys.skip(i).take(columns))
                        Expanded(
                          child: Semantics(
                            selected: period == range,
                            button: true,
                            child: InkWell(
                              key: ValueKey('phone-period-${period.index}'),
                              customBorder: const StadiumBorder(),
                              onTap: () => onChange(period),
                              child: AnimatedContainer(
                                duration: _duration(context),
                                alignment: Alignment.center,
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                padding: const EdgeInsets.all(4),
                                decoration: ShapeDecoration(
                                  color: period == range
                                      ? accent
                                      : Colors.transparent,
                                  shape: const StadiumBorder(),
                                ),
                                child: Text(
                                  labels[period]!,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: range == period
                                        ? FontWeight.w500
                                        : FontWeight.w400,
                                    color: range != period
                                        ? colors.onSurface
                                        : theme.brightness == Brightness.dark
                                        ? const Color(0xFF08251A)
                                        : Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({
    required this.navigate,
    required this.customerAction,
    this.onHistory,
    this.stockIn,
  });
  final VoidCallback? onHistory, stockIn;
  final ValueChanged<String> customerAction;
  final ValueChanged<AppDestination> navigate;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = PhoneTheme.accent(theme);
    final actions = [
      (
        'sale',
        'Start Sale',
        Icons.shopping_cart_outlined,
        AppDestination.sales,
      ),
      ('utang', 'New UTANG', Icons.person_add_alt, AppDestination.utang),
      (
        'payment',
        'Record Payment',
        Icons.payments_outlined,
        AppDestination.utang,
      ),
      (
        'expense',
        'Add Expense',
        Icons.receipt_long_outlined,
        AppDestination.expenses,
      ),
      (
        'stock',
        stockIn == null ? 'Receive Stock' : 'Stock In',
        Icons.inventory_2_outlined,
        AppDestination.restock,
      ),
      if (onHistory != null)
        ('history', 'Sales History', Icons.history, AppDestination.sales)
      else
        (
          'closing',
          'Daily Closing',
          Icons.lock_clock_outlined,
          AppDestination.dailyClosing,
        ),
    ];
    return LayoutBuilder(
      builder: (_, box) {
        final size = _shortScreen(context) ? 48.0 : 54.0;
        final columns =
            onHistory != null &&
                box.maxWidth >= MediaQuery.textScalerOf(context).scale(12) * 46
            ? 6
            : box.maxWidth >= MediaQuery.textScalerOf(context).scale(12) * 27
            ? 3
            : 2;
        return Wrap(
          runSpacing: 12,
          children: [
            for (final (id, label, icon, target) in actions)
              SizedBox(
                width: box.maxWidth / columns,
                child: InkWell(
                  key: ValueKey('phone-quick-$id'),
                  onTap: id == "history"
                      ? onHistory
                      : id == "stock" && stockIn != null
                      ? stockIn
                      : () => target == AppDestination.utang
                            ? customerAction(id)
                            : navigate(target),
                  borderRadius: BorderRadius.circular(14),
                  child: Column(
                    children: [
                      Ink(
                        width: size,
                        height: size,
                        decoration: BoxDecoration(
                          color: id == 'sale'
                              ? accent
                              : accent.withValues(alpha: dark ? .10 : .08),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          icon,
                          size: 26,
                          color: id != 'sale'
                              ? accent
                              : dark
                              ? const Color(0xFF08251A)
                              : Colors.white,
                        ),
                      ),
                      SizedBox(height: _shortScreen(context) ? 4 : 7),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w400,
                          letterSpacing: -.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _StockSummary extends StatelessWidget {
  const _StockSummary({required this.stock});
  final OwnedInventoryHealth stock;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final values = [
      (
        'active',
        'Active Products',
        stock.activeProducts,
        PhoneTheme.accent(theme),
      ),
      (
        'low',
        'Low Stock',
        stock.lowStock,
        dark ? const Color(0xFFFFCA43) : const Color(0xFF955D00),
      ),
      (
        'out',
        'Out of Stock',
        stock.outOfStock,
        dark ? const Color(0xFFFF807E) : const Color(0xFFBC3434),
      ),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark
            ? theme.colorScheme.surfaceContainer
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: _shortScreen(context) ? 9 : 14,
          horizontal: 4,
        ),
        child: LayoutBuilder(
          builder: (_, box) {
            final stacked =
                box.maxWidth < MediaQuery.textScalerOf(context).scale(12) * 19;
            Widget item(int i) {
              final (id, label, value, color) = values[i];
              final count = Text(
                '$value',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontFamily: 'Inter',
                  fontSize: stacked ? 20 : 28,
                  height: 1.1,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              );
              final caption = Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'Inter',
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              );
              return Padding(
                key: ValueKey('phone-stock-$id'),
                padding: EdgeInsets.symmetric(horizontal: stacked ? 10 : 4),
                child: stacked
                    ? Row(
                        children: [
                          Expanded(child: caption),
                          Flexible(child: count),
                        ],
                      )
                    : Column(
                        children: [count, const SizedBox(height: 4), caption],
                      ),
              );
            }

            if (stacked) {
              return Column(
                spacing: 8,
                children: [for (var i = 0; i < 3; i++) item(i)],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0)
                    SizedBox(
                      height: 48,
                      child: VerticalDivider(
                        width: 1,
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  Expanded(child: item(i)),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FinancialCard extends StatelessWidget {
  const _FinancialCard({
    required this.report,
    required this.hidden,
    required this.onToggle,
    required this.tablet,
    this.onSales,
    required this.openDetail,
  });
  final ValueChanged<_Detail> openDetail;
  final PhoneSalesReport report;
  final bool hidden;
  final VoidCallback onToggle;
  final bool tablet;
  final VoidCallback? onSales;
  static const _mint = Color(0xFF9AF5C6);
  static const _muted = Color(0xFFC1E8D6);
  static const _line = Color(0x50FFFFFF);
  static const _metricStyle = TextStyle(
    fontFamily: 'Inter',
    fontWeight: FontWeight.w500,
    fontSize: 18,
    color: Colors.white,
    letterSpacing: -.35,
  );
  String _comparison(int previous) {
    final delta = report.total - previous;
    final change = previous > 0
        ? '${delta > 0 ? '+' : ''}${(100 * delta / previous).toStringAsFixed(1)}%'
        : '${delta > 0 ? '+' : ''}${standardMoney(delta)}';
    return 'Yesterday by this time  ${standardMoney(previous)}  •  Change $change';
  }

  String amount(int cents) => hidden ? '₱••••••' : standardMoney(cents);
  String count(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';

  double _width(BuildContext context, String value, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF07543B), Color(0xFF033B29)]
              : const [Color(0xFF006747), Color(0xFF004D36)],
        ),
      ),
      child: Padding(
        padding: _shortScreen(context)
            ? const EdgeInsets.fromLTRB(16, 2, 16, 10)
            : const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: LayoutBuilder(
          builder: (context, box) {
            final value = amount(report.total);
            final style = TextStyle(
              fontFamily: 'Inter',
              fontSize: box.maxWidth < 330 ? 30 : 33,
              fontWeight: FontWeight.w600,
              letterSpacing: -.8,
              height: 1.15,
              color: Colors.white,
            );
            final width = _width(context, value, style);
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final stacked =
                box.maxWidth < 142 * scale + 118 || width + 120 > box.maxWidth;
            final totals = GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onSales ?? () => openDetail(_Detail.sales),
              child: Column(
                key: const ValueKey('phone-metric-sales'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Flexible(
                        child: Text(
                          'Total Sales',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            color: Colors.white,
                            fontWeight: FontWeight.w400,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: onToggle,
                        tooltip: hidden ? 'Show amounts' : 'Hide amounts',
                        icon: AnimatedSwitcher(
                          duration: _duration(context),
                          child: Icon(
                            hidden
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            key: ValueKey(hidden),
                            size: 21,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(value, style: style),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    count(report.salesCount, 'transaction'),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      color: _mint,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            );
            final chart = tablet && !hidden
                ? _TabletChart(report)
                : SizedBox(
                    height: stacked ? 76 : 88,
                    child: hidden
                        ? null
                        : SalesTrendChart(
                            points: report.points,
                            hourly: report.range.isDay,
                          ),
                  );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (stacked) ...[
                  totals,
                  if (!hidden) chart,
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      SizedBox(
                        width: (width + 2).clamp(
                          142 * scale,
                          box.maxWidth - 118,
                        ),
                        child: totals,
                      ),
                      const SizedBox(width: 6),
                      Expanded(child: chart),
                    ],
                  ),
                Divider(
                  height: _shortScreen(context) ? 18 : 28,
                  color: _line,
                  thickness: 1,
                ),
                if (tablet)
                  _SaleSplit(report, hidden, openDetail)
                else
                  _metrics(context, box.maxWidth),
                if (!hidden && report.previousDay != null)
                  _historicalComparison(context, report.previousDay!),
                if (!hidden && report.yesterdayAtSameTime != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      _comparison(report.yesterdayAtSameTime!),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _historicalComparison(BuildContext context, DayComparison prior) {
    final delta = report.total - prior.sales;
    final change = prior.sales > 0
        ? '${delta > 0 ? '+' : ''}${(100 * delta / prior.sales).toStringAsFixed(1)}%'
        : '${delta > 0 ? '+' : ''}${standardMoney(delta)}';
    String value(int? cents) =>
        cents == null ? 'Unavailable' : standardMoney(cents);
    final label = MaterialLocalizations.of(context).formatMediumDate;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        iconColor: Colors.white,
        collapsedIconColor: Colors.white,
        title: Text(
          'Sales vs ${label(prior.date)}  •  $change',
          style: const TextStyle(color: Colors.white, fontSize: 13),
        ),
        children: [
          for (final row in [
            ('Sales', report.total, prior.sales),
            ('Est. gross profit', report.grossProfit, prior.gross),
            ('Expenses', report.summary.operatingExpenses, prior.expenses),
            ('Est. operating profit', report.operatingProfit, prior.operating),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    row.$1,
                    style: const TextStyle(
                      color: _mint,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    children: [
                      Text(
                        '${label(report.start)}  ${value(row.$2)}',
                        style: const TextStyle(color: Colors.white),
                      ),
                      Text(
                        '${label(prior.date)}  ${value(row.$3)}',
                        style: const TextStyle(color: _muted),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _metrics(BuildContext context, double width) {
    final summary = report.summary;
    String estimate(int? n) => hidden
        ? '₱••••••'
        : n == null
        ? 'Unavailable'
        : amount(n);
    final metrics = [
      (
        _Detail.financial,
        'Gross profit',
        estimate(report.grossProfit),
        'Estimated',
      ),
      (
        _Detail.expenses,
        'Expenses',
        amount(summary.operatingExpenses),
        count(summary.expenseCount ?? 0, 'expense'),
      ),
      (
        _Detail.financial,
        'Operating profit',
        estimate(report.operatingProfit),
        'Est. incl. fees',
      ),
    ];
    final stacked =
        width < MediaQuery.textScalerOf(context).scale(12) * 23 ||
        metrics.any(
          (m) => _width(context, m.$3, _metricStyle) > (width - 26) / 3,
        );
    Widget item(int i) {
      final (id, label, value, caption) = metrics[i];
      final title = Text(
        label,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          color: Colors.white,
          fontWeight: FontWeight.w400,
        ),
      );
      final money = FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          value,
          style: _metricStyle.copyWith(
            color: i == 1 ? const Color(0xFFFFD19C) : _mint,
          ),
        ),
      );
      final detail = Text(
        caption,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 12,
          color: _muted,
        ),
      );
      return GestureDetector(
        key: ValueKey('phone-metric-${id.name}-$i'),
        behavior: HitTestBehavior.opaque,
        onTap: () => openDetail(id),
        child: stacked
            ? Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [title, detail],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(child: money),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title,
                  const SizedBox(height: 4),
                  money,
                  const SizedBox(height: 2),
                  detail,
                ],
              ),
      );
    }

    if (stacked) {
      return Column(
        spacing: 10,
        children: [for (var i = 0; i < 3; i++) item(i)],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0)
            const SizedBox(
              height: 55,
              child: VerticalDivider(width: 13, color: _line, thickness: 1),
            ),
          Expanded(child: item(i)),
        ],
      ],
    );
  }
}
