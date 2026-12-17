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

part 'dashboard_sections.dart';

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

  void _refresh() => unawaited(_load());

  Future<void> _load({bool periodOnly = false}) async {
    final revision = ++request;
    final now = DateTime.now();
    boundary?.cancel();
    final next = DateTime(
      now.year,
      now.month,
      now.day,
      range == SalesRange.today ? now.hour + 1 : 24,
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
            ? TransactionHistoryRepository(db).recent(limit: 4)
            : Future.value(cached.activity),
      ).wait;
      if (!mounted || revision != request) return;
      setState(() {
        overview = (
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
    if (next == SalesRange.custom) {
      picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime.now(),
        initialDateRange: dates,
      );
      if (!mounted || picked == null) return;
    }
    if (range == next && picked == dates) return;
    setState(() {
      range = next;
      dates = picked;
    });
    widget.onRangeChanged?.call(next);
    await _load(periodOnly: true);
  }

  Future<void> _openClosing() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DailyClosingScreen(
          exportService: UtangExportService(widget.database, actorRole: 'OWNER'),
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
                      tablet ? 24 : 16,
                      tablet ? (landscapeTablet ? 14 : 20) : (tight ? 8 : 16),
                      tablet ? 24 : 16,
                      tablet ? 24 : 16,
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
                                landscapeTablet &&
                                box.maxWidth >=
                                    MediaQuery.textScalerOf(context).scale(14) *
                                        47,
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
    final tight = _shortScreen(context);
    final gap = tight ? 12.0 : 18.0;
    final ready = data.report.range == range && data.dates == dates;
    final heading = Theme.of(context).textTheme.titleLarge?.copyWith(
      fontSize: widget.tabletLayout ? 21 : 19,
      fontWeight: FontWeight.w700,
    );
    void openDetail(_Detail detail) =>
        _showReport(context, widget.database, data, detail);
    final summary = ready
        ? _FinancialCard(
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
          navigate: (target) {
            if (target == AppDestination.dailyClosing) {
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
        _header(context, data.profile),
        SizedBox(height: tight ? 8 : 14),
        _PeriodSelector(range: range, onChange: _selectRange),
        if (dates != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _dateLabel(context, dates!),
              textAlign: TextAlign.center,
            ),
          ),
        SizedBox(height: gap),
        if (twoColumns)
          Row(
            children: [
              Expanded(flex: 6, child: summary),
              const SizedBox(width: 20),
              Expanded(flex: 5, child: actions),
            ],
          )
        else ...[
          summary,
          SizedBox(height: gap),
          actions,
        ],
        SizedBox(height: tight ? 4 : 10),
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => widget.navigate(AppDestination.inventory),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    Expanded(child: Text('Inventory Summary', style: heading)),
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
        if (ready)
          _ReportSections(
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
                  fontWeight: FontWeight.w700,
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
        final columns =
            box.maxWidth >= MediaQuery.textScalerOf(context).scale(13) * 24
            ? 4
            : 2;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainer,
            borderRadius: BorderRadius.circular(columns == 4 ? 30 : 18),
          ),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Column(
              children: [
                for (var i = 0; i < SalesRange.values.length; i += columns)
                  Row(
                    children: [
                      for (final period
                          in SalesRange.values.skip(i).take(columns))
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
                                  const [
                                    'Today',
                                    'This Week',
                                    'This Month',
                                    'Custom Date',
                                  ][period.index],
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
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
  const _QuickActions({required this.navigate});
  final ValueChanged<AppDestination> navigate;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = PhoneTheme.accent(theme);
    const actions = [
      (
        'sale',
        'Start Sale',
        Icons.shopping_cart_outlined,
        AppDestination.sales,
      ),
      (
        'expense',
        'Add Expense',
        Icons.receipt_long_outlined,
        AppDestination.expenses,
      ),
      (
        'consignment',
        'Receive Consignment',
        Icons.inventory_2_outlined,
        AppDestination.consignment,
      ),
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
            box.maxWidth >= MediaQuery.textScalerOf(context).scale(12) * 27
            ? 4
            : 2;
        return Wrap(
          runSpacing: 12,
          children: [
            for (final (id, label, icon, target) in actions)
              SizedBox(
                width: box.maxWidth / columns,
                child: InkWell(
                  key: ValueKey('phone-quick-$id'),
                  onTap: () => navigate(target),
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
                          fontWeight: FontWeight.w600,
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
                  fontWeight: FontWeight.w800,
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
    required this.openDetail,
  });
  final ValueChanged<_Detail> openDetail;
  final PhoneSalesReport report;
  final bool hidden;
  final VoidCallback onToggle;
  static const _mint = Color(0xFF9AF5C6);
  static const _muted = Color(0xFFC1E8D6);
  static const _line = Color(0x50FFFFFF);
  static const _metricStyle = TextStyle(
    fontFamily: 'Inter',
    fontWeight: FontWeight.w700,
    fontSize: 18,
    color: Colors.white,
    letterSpacing: -.35,
  );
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
              fontWeight: FontWeight.w800,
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
              onTap: () => openDetail(_Detail.sales),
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
                            fontWeight: FontWeight.w600,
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
            final chart = SizedBox(
              height: stacked ? 76 : 88,
              child: hidden
                  ? null
                  : SalesTrendChart(
                      points: report.points,
                      hourly: report.range == SalesRange.today,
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
                _metrics(context, box.maxWidth),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _metrics(BuildContext context, double width) {
    final summary = report.summary;
    final metrics = [
      (
        _Detail.gcash,
        'GCash Fees',
        amount(summary.serviceFeeIncome),
        count(
          summary.cashInServiceCount + summary.cashOutServiceCount,
          'service',
        ),
      ),
      (
        _Detail.utang,
        'New UTANG',
        amount(report.utangAdded),
        count(report.utangCount, 'transaction'),
      ),
      (
        _Detail.expenses,
        'Expenses',
        amount(summary.operatingExpenses),
        count(summary.expenseCount ?? 0, 'expense'),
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
          fontWeight: FontWeight.w600,
        ),
      );
      final money = FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(value, style: _metricStyle),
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
        key: ValueKey('phone-metric-${id.name}'),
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
