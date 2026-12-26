import 'package:flutter/material.dart';

import '../../../core/theme/phone_theme.dart';

import '../../../core/formatters/activity_description.dart';
import '../../../models/activity_log.dart';
import '../../../repositories/activity_log_repository.dart';
import '../../../widgets/app_search_field.dart';

part 'tablet_activity.dart';

class ActivityLogsScreen extends StatefulWidget {
  const ActivityLogsScreen({
    super.key,
    required this.repository,
    this.storeName,
  });
  final String? storeName;
  final ActivityLogRepository repository;
  @override
  State<ActivityLogsScreen> createState() => _State();
}

class _State extends State<ActivityLogsScreen> {
  DateTime date = DateTime.now();
  String query = '', category = 'All';
  late Future<List<ActivityLog>> logs = widget.repository.forDate(date);
  void reload() => logs = widget.repository.forDate(
    date,
    category: category == 'All'
        ? null
        : category == 'UTANG'
        ? 'UTANG'
        : category.toUpperCase(),
    query: query,
  );
  void select(DateTime value) => setState(() {
    date = value;
    reload();
  });
  @override
  Widget build(BuildContext context) => PhoneTheme.isPhone(context)
      ? _phoneLog(context)
      : _TabletActivity(widget.repository, widget.storeName);

  Widget _phoneLog(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final local = MaterialLocalizations.of(context);
    final today = DateUtils.dateOnly(DateTime.now());
    final yesterday = DateUtils.addDaysToDate(today, -1);
    Widget day(String label, DateTime target) => ChoiceChip(
      label: Text(label),
      showCheckmark: false,
      selected: DateUtils.isSameDay(date, target),
      onSelected: (_) => select(target),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Activity Log')),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppSearchField(
                      hintText: 'Search activity',
                      onChanged: (v) => setState(() {
                        query = v;
                        reload();
                      }),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        day('Today', today),
                        day('Yesterday', yesterday),
                        IconButton(
                          tooltip: 'Choose Date',
                          icon: const Icon(Icons.calendar_month_outlined),
                          onPressed: _pickDate,
                        ),
                      ],
                    ),
                    const Divider(height: 1),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            local.formatMediumDate(date),
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        Flexible(
                          child: PopupMenuButton<String>(
                            tooltip: 'Filter activity',
                            initialValue: category,
                            onSelected: (v) => setState(() {
                              category = v;
                              reload();
                            }),
                            itemBuilder: (_) => [
                              for (final label in const [
                                'All',
                                'Sales',
                                'UTANG',
                                'Inventory',
                                'Security',
                                'Backup',
                              ])
                                PopupMenuItem(value: label, child: Text(label)),
                            ],
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.tune, size: 18),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      category == 'All'
                                          ? 'All activity'
                                          : category,
                                      style: theme.textTheme.labelLarge,
                                    ),
                                  ),
                                  const Icon(Icons.arrow_drop_down),
                                ],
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
            FutureBuilder<List<ActivityLog>>(
              future: logs,
              builder: (_, snapshot) {
                final entries = snapshot.data ?? const <ActivityLog>[];
                if (entries.isEmpty || snapshot.hasError) {
                  return SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Center(
                        child: snapshot.hasError
                            ? TextButton(
                                onPressed: () => setState(reload),
                                child: const Text(
                                  'Could not load activity. Try again',
                                ),
                              )
                            : !snapshot.hasData
                            ? const CircularProgressIndicator()
                            : const Text('No matching activity.'),
                      ),
                    ),
                  );
                }
                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                  sliver: SliverList.builder(
                    itemCount: entries.length,
                    itemBuilder: (_, i) {
                      final x = entries[i];
                      final time = local.formatTimeOfDay(
                        TimeOfDay.fromDateTime(x.createdAt.toLocal()),
                      );
                      final role = x.actorRole == null
                          ? 'System'
                          : _role(x.actorRole!);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  radius: 16,
                                  backgroundColor: colors.primaryContainer,
                                  foregroundColor: colors.onPrimaryContainer,
                                  child: Tooltip(
                                    message: [
                                      x.eventType == 'AUTH_LOGIN'
                                          ? 'Sign in'
                                          : _eventLabel(x.eventType),
                                      if (x.relatedEntityType != null)
                                        _eventLabel(x.relatedEntityType!),
                                    ].join(' • '),
                                    child: Icon(_icon(x.eventType), size: 18),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        _displayDescription(x.description),
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      const SizedBox(height: 5),
                                      Wrap(
                                        alignment: WrapAlignment.spaceBetween,
                                        spacing: 8,
                                        children: [
                                          Text(
                                            'By $role',
                                            style: theme.textTheme.bodySmall,
                                          ),
                                          Text(
                                            time,
                                            style: theme.textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final selected = await showDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDate: date,
    );
    if (selected != null) select(selected);
  }

  IconData _icon(String type) {
    if (type.startsWith('UTANG') || type.contains('PAYMENT')) {
      return Icons.people_alt_outlined;
    }
    if (type.contains('SALE')) return Icons.point_of_sale_outlined;
    if (type.contains('INVENTORY') || type.contains('STOCK')) {
      return Icons.inventory_2_outlined;
    }
    if (type.contains('SECURITY') || type.contains('PIN')) {
      return Icons.security_outlined;
    }
    if (type.contains('BACKUP')) return Icons.backup_outlined;
    return Icons.history;
  }

  String _role(String role) => role == 'OWNER' ? 'Owner' : 'Staff';
}

String _eventLabel(String type) => switch (type) {
  'TRANSACTION_REVERSED' => 'Transaction Cancelled',
  'TRANSACTION_CORRECTED' => 'Transaction Fixed',
  'EXPENSE_REVERSED' => 'Expense Cancelled',
  'EXPENSE_CORRECTED' => 'Expense Fixed',
  'GCASH_SERVICE_REVERSAL' => 'GCash Service Cancelled',
  _ =>
    type
        .replaceAll('_', ' ')
        .toLowerCase()
        .split(' ')
        .map(
          (word) => word.isEmpty
              ? word
              : '${word[0].toUpperCase()}${word.substring(1)}',
        )
        .join(' '),
};

String _displayDescription(String description) =>
    formatActivityDescription(description)
        .replaceAll(RegExp(r'\bReversal\b'), 'Cancellation')
        .replaceAll(RegExp(r'\breversal\b'), 'cancellation')
        .replaceAll(RegExp(r'\bReversed\b'), 'Cancelled')
        .replaceAll(RegExp(r'\breversed\b'), 'cancelled')
        .replaceAll(RegExp(r'\bCorrected\b'), 'Fixed')
        .replaceAll(RegExp(r'\bcorrected\b'), 'fixed');
