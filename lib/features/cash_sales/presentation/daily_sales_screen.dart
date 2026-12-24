import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/formatters/number_format.dart';
import '../../../repositories/cash_sale_repository.dart';
import '../../../repositories/daily_sales.dart';

class DailySalesScreen extends StatefulWidget {
  const DailySalesScreen({
    super.key,
    required this.repo,
    required this.receipt,
    this.initialDay,
  });
  final DateTime? initialDay;
  final CashSaleRepository repo;
  final Future<void> Function(SalesHistoryEntry) receipt;
  @override
  State<DailySalesScreen> createState() => _DailySalesScreenState();
}

class _DailySalesScreenState extends State<DailySalesScreen> {
  late DateTime day = DateUtils.dateOnly(widget.initialDay ?? DateTime.now());
  late Future<List<SoldLine>> data = widget.repo.soldOn(day);
  bool transactions = false, cancelled = false, sharing = false;
  String method = 'All', query = '', sort = 'Sales';
  bool get owner => widget.repo.actorRole == 'OWNER';
  void load(DateTime date) => setState(() {
    day = date;
    data = widget.repo.soldOn(day);
  });
  String time(SalesHistoryEntry s) =>
      TimeOfDay.fromDateTime(s.occurredAt.toLocal()).format(context);
  String profit(SalesGroup g) =>
      g.profit == null ? 'Unavailable' : standardMoney(g.profit!);
  Future<void> open(SalesHistoryEntry sale) async {
    await widget.receipt(sale);
    if (mounted) load(day);
  }

  Future<void> export(List<SalesGroup> groups, SalesGroup summary) async {
    if (!owner || sharing) return;
    setState(() => sharing = true);
    final date = day.toIso8601String().split('T').first;
    final title = transactions ? 'Transactions' : 'Products Sold';
    final caption =
        '$date  •  $method  •  ${cancelled ? "Cancelled / reversed" : "Posted"}${query.isEmpty ? "" : "  •  Search: $query"}';
    final rows = [
      for (final g in groups)
        [
          if (transactions)
            '${time(g.sale)}  ${g.lines.first.method}\n${g.sale.reference}'
          else
            g.name,
          if (transactions)
            g.lines.map((l) => l.name).join(', ')
          else
            g.quantity,
          standardMoney(g.total),
          if (!cancelled) profit(g),
        ],
    ];
    try {
      final font = pw.Font.ttf(
        await rootBundle.load('assets/fonts/Inter-VariableFont_opsz,wght.ttf'),
      );
      final pdf = pw.Document(
        theme: pw.ThemeData.withFont(base: font, bold: font),
      );
      pdf.addPage(
        pw.MultiPage(
          maxPages: 500,
          build: (_) => [
            pw.Text(
              'Sales History • $title',
              style: const pw.TextStyle(fontSize: 19),
            ),
            pw.Text(caption),
            pw.SizedBox(height: 12),
            pw.Text(
              '${cancelled ? "Excluded amount" : "Total"}  ${standardMoney(summary.total)}',
            ),
            pw.SizedBox(height: 12),
            pw.TableHelper.fromTextArray(
              headers: [
                transactions ? 'Receipt' : 'Product',
                transactions ? 'Items' : 'Quantity',
                'Amount',
                if (!cancelled) 'Est. profit',
              ],
              data: rows,
              cellStyle: const pw.TextStyle(fontSize: 9),
            ),
          ],
        ),
      );
      await Printing.sharePdf(
        bytes: await pdf.save(),
        filename: 'Sales-$date.pdf',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not share PDF. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final local = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Sales History')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 940),
            child: FutureBuilder<List<SoldLine>>(
              future: data,
              builder: (context, s) {
                if (s.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (s.hasError) {
                  return Center(
                    child: TextButton(
                      onPressed: () => load(day),
                      child: const Text('Could not load sales. Retry'),
                    ),
                  );
                }
                final products = <int, SalesGroup>{},
                    receipts = <(String, int), SalesGroup>{};
                final summary = SalesGroup();
                final matches = s.data!
                    .where((l) => method == 'All' || l.method == method)
                    .toList();
                final needle = query.trim().toLowerCase();
                final keys = {
                  for (final l in matches)
                    if (l.name.toLowerCase().contains(needle) ||
                        l.sale.reference.toLowerCase().contains(needle))
                      (l.sale.type, l.sale.id),
                };
                var reversed = false;
                for (final l in matches) {
                  final key = (l.sale.type, l.sale.id);
                  if (transactions
                      ? !keys.contains(key)
                      : !l.name.toLowerCase().contains(needle)) {
                    continue;
                  }
                  final excluded = l.sale.status != 'POSTED';
                  reversed |= excluded;
                  if (excluded != cancelled) continue;
                  (products[l.id] ??= SalesGroup()).add(l);
                  (receipts[key] ??= SalesGroup()).add(l);
                  summary.add(l);
                }
                final groups = transactions
                    ? receipts.values.toList()
                    : products.values.toList();
                if (!transactions) {
                  groups.sort(
                    (a, b) => switch (sort) {
                      'Name' => a.name.toLowerCase().compareTo(
                        b.name.toLowerCase(),
                      ),
                      'Profit' => (b.profit ?? -double.infinity).compareTo(
                        a.profit ?? -double.infinity,
                      ),
                      'Quantity' =>
                        b.quantities.values
                            .fold<int>(0, (a, b) => a + b)
                            .compareTo(
                              a.quantities.values.fold<int>(0, (a, b) => a + b),
                            ),
                      _ => b.total.compareTo(a.total),
                    },
                  );
                }
                final theme = Theme.of(context), colors = theme.colorScheme;
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                  itemCount: groups.length + 1,
                  itemBuilder: (ctx, i) {
                    if (i == 0) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              IconButton(
                                tooltip: 'Previous day',
                                onPressed: () =>
                                    load(DateUtils.addDaysToDate(day, -1)),
                                icon: const Icon(Icons.chevron_left),
                              ),
                              Expanded(
                                child: TextButton.icon(
                                  onPressed: () async {
                                    final picked = await showDatePicker(
                                      context: context,
                                      initialDate: day,
                                      firstDate: DateTime(1900),
                                      lastDate: today,
                                    );
                                    if (mounted && picked != null) load(picked);
                                  },
                                  icon: const Icon(
                                    Icons.calendar_month_outlined,
                                  ),
                                  label: Text(local.formatShortDate(day)),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Next day',
                                onPressed: day.isBefore(today)
                                    ? () =>
                                          load(DateUtils.addDaysToDate(day, 1))
                                    : null,
                                icon: const Icon(Icons.chevron_right),
                              ),
                              if (day != today)
                                TextButton(
                                  onPressed: () => load(today),
                                  child: const Text('Today'),
                                ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: colors.primary,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: DefaultTextStyle(
                              style: theme.textTheme.bodyMedium!.copyWith(
                                color: colors.onPrimary,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    cancelled
                                        ? 'Cancelled • excluded from sales'
                                        : needle.isEmpty
                                        ? 'Total sales'
                                        : 'Matching sales',
                                  ),
                                  Text(
                                    standardMoney(summary.total),
                                    style: theme.textTheme.headlineMedium!
                                        .copyWith(
                                          color: colors.onPrimary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 14,
                                    runSpacing: 6,
                                    children: [
                                      Text('Products  ${products.length}'),
                                      Text('Transactions  ${receipts.length}'),
                                      if (owner && !cancelled)
                                        Text(
                                          'Est. gross profit  ${profit(summary)}',
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final tab in [false, true])
                                ChoiceChip(
                                  showCheckmark: false,
                                  label: Text(
                                    tab ? 'Transactions' : 'Products Sold',
                                  ),
                                  selected: transactions == tab,
                                  onSelected: (_) =>
                                      setState(() => transactions = tab),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            key: const ValueKey('dailySearch'),
                            controller: search,
                            onChanged: (v) => setState(() => query = v),
                            decoration: InputDecoration(
                              isDense: true,
                              prefixIcon: const Icon(Icons.search),
                              hintText: transactions
                                  ? 'Product or receipt'
                                  : 'Search products',
                              suffixIcon: query.isEmpty
                                  ? null
                                  : IconButton(
                                      icon: const Icon(Icons.close),
                                      onPressed: () {
                                        search.clear();
                                        setState(() => query = '');
                                      },
                                    ),
                            ),
                          ),
                          Wrap(
                            spacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              PopupMenuButton<String>(
                                onSelected: (v) => setState(() => method = v),
                                itemBuilder: (_) => [
                                  for (final v in [
                                    'All',
                                    'Cash',
                                    'GCash',
                                    'Maya',
                                    'UTANG',
                                  ])
                                    PopupMenuItem(value: v, child: Text(v)),
                                ],
                                child: chip(
                                  Icons.tune,
                                  method == 'All' ? 'All payments' : method,
                                ),
                              ),
                              if (!transactions)
                                PopupMenuButton<String>(
                                  onSelected: (v) => setState(() => sort = v),
                                  itemBuilder: (_) => [
                                    for (final v in [
                                      'Sales',
                                      'Quantity',
                                      'Name',
                                      if (owner) 'Profit',
                                    ])
                                      PopupMenuItem(value: v, child: Text(v)),
                                  ],
                                  child: chip(Icons.sort, sort),
                                ),
                              if (reversed || cancelled)
                                FilterChip(
                                  label: const Text('Cancelled'),
                                  selected: cancelled,
                                  onSelected: (v) =>
                                      setState(() => cancelled = v),
                                ),
                              if (owner)
                                IconButton(
                                  tooltip: 'Share PDF',
                                  icon: const Icon(
                                    Icons.picture_as_pdf_outlined,
                                  ),
                                  onPressed: sharing || groups.isEmpty
                                      ? null
                                      : () => export(groups, summary),
                                ),
                            ],
                          ),
                          if (groups.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(26),
                              child: Text(
                                cancelled
                                    ? 'No cancelled sales found.'
                                    : needle.isNotEmpty || method != 'All'
                                    ? 'No matching sales.'
                                    : 'No sales recorded for this day.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                        ],
                      );
                    }
                    final g = groups[i - 1];
                    final label = transactions
                        ? '${time(g.sale)} · ${g.lines.first.method}'
                        : g.name;
                    final detail = transactions
                        ? '${g.sale.reference} • ${g.lines.map((l) => l.name).join(", ")}'
                        : g.quantity;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => transactions ? open(g.sale) : breakdown(g),
                        child: Padding(
                          padding: const EdgeInsets.all(15),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: 8,
                                children: [
                                  Text(
                                    label,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  Text(
                                    standardMoney(g.total),
                                    style: theme.textTheme.titleMedium!
                                        .copyWith(
                                          color: cancelled
                                              ? colors.error
                                              : colors.primary,
                                        ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: 8,
                                children: [
                                  Text(detail),
                                  if (owner && !cancelled)
                                    Text(
                                      'Est. profit  ${profit(g)}',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Widget chip(IconData icon, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 5),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [Icon(icon, size: 19), const SizedBox(width: 6), Text(text)],
    ),
  );
  Future<void> breakdown(SalesGroup g) async {
    final selected = await showModalBottomSheet<SalesHistoryEntry>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: g.lines.length + 1,
          itemBuilder: (_, i) {
            if (i == 0) {
              return ListTile(
                title: Text(g.name, style: Theme.of(ctx).textTheme.titleLarge),
                subtitle: Text('${g.quantity} • ${standardMoney(g.total)}'),
              );
            }
            final l = g.lines[i - 1];
            return ListTile(
              title: Text('${time(l.sale)} · ${l.method}'),
              subtitle: Text('${l.qty} ${l.unit} • ${standardMoney(l.amount)}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(ctx, l.sale),
            );
          },
        ),
      ),
    );
    if (mounted && selected != null) await open(selected);
  }
}
