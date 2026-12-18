import 'package:flutter/material.dart';

import '../../../services/data_integrity_service.dart';

class IntegrityScreen extends StatefulWidget {
  const IntegrityScreen({super.key, required this.service});
  final DataIntegrityService service;
  @override
  State<IntegrityScreen> createState() => _State();
}

class _State extends State<IntegrityScreen> {
  IntegrityResult? result;
  bool checking = false;
  Future<void> check() async {
    if (checking) return;
    setState(() {
      checking = true;
      result = null;
    });
    try {
      final r = await widget.service.check();
      if (mounted) {
        setState(() {
          result = r;
          checking = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => checking = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not complete the integrity check. No data was changed.',
            ),
          ),
        );
      }
    }
  }

  Widget _section(IntegritySection section) {
    final theme = Theme.of(context);
    final color = section.healthy
        ? theme.colorScheme.primary
        : theme.colorScheme.error;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: section.healthy ? theme.colorScheme.outlineVariant : color,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  section.healthy
                      ? Icons.check_circle_outline
                      : Icons.warning_amber_rounded,
                  color: color,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    section.name,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (section.healthy)
              Text(
                'No problems found',
                style: theme.textTheme.bodyMedium?.copyWith(color: color),
              )
            else
              for (final problem in section.problems)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: SelectableText(problem),
                ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final checked = widget.service.lastChecked;
    final local = MaterialLocalizations.of(context);
    final report = result;
    final sections = report?.sections ?? const <IntegritySection>[];
    final passed = sections.where((section) => section.healthy).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Store Records')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: ListView(
              padding: EdgeInsets.all(
                MediaQuery.sizeOf(context).width < 600 ? 16 : 24,
              ),
              children: [
                Text('Data health check', style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                const Text(
                  'Check sales, UTANG, stock, wallet transactions and supplier balances on this device. This check runs offline and leaves your records unchanged.',
                ),
                const SizedBox(height: 10),
                if (checked != null)
                  Text(
                    'Last checked this session · ${local.formatMediumDate(checked)} · ${TimeOfDay.fromDateTime(checked).format(context)}',
                    style: theme.textTheme.bodySmall,
                  ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: checking ? null : check,
                    icon: const Icon(Icons.fact_check_outlined),
                    label: Text(
                      checking
                          ? 'Checking records…'
                          : report == null
                          ? 'Check Store Records'
                          : 'Check again',
                    ),
                  ),
                ),
                if (checking) ...[
                  const SizedBox(height: 18),
                  const LinearProgressIndicator(),
                ],
                if (report != null) ...[
                  const SizedBox(height: 20),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      report.healthy ? 'All checks passed' : 'Problems found',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: report.healthy
                            ? theme.colorScheme.primary
                            : theme.colorScheme.error,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text('$passed of ${sections.length} areas passed'),
                  if (!report.healthy)
                    const Text(
                      'Review the flagged records before making corrections. No repairs were applied.',
                    ),
                  const SizedBox(height: 14),
                  LayoutBuilder(
                    builder: (context, box) {
                      final two =
                          box.maxWidth >=
                          42 * MediaQuery.textScalerOf(context).scale(14);
                      final width = two
                          ? (box.maxWidth - 12) / 2
                          : box.maxWidth;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final section in [
                            ...sections.where((item) => !item.healthy),
                            ...sections.where((item) => item.healthy),
                          ])
                            SizedBox(width: width, child: _section(section)),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
