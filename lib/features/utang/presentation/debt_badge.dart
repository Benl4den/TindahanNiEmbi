import 'package:flutter/material.dart';
import '../../../services/utang_aging.dart';

class DebtBadge extends StatelessWidget {
  const DebtBadge(this.label, this.band, {super.key});
  final String label;
  final DebtBand? band;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = switch (band) {
      DebtBand.recent || DebtBand.settled => dark ? Colors.green.shade200 : Colors.green.shade900,
      DebtBand.follow => dark ? Colors.yellow.shade200 : const Color(0xff745500),
      DebtBand.late => dark ? Colors.orange.shade200 : const Color(0xff9a4000),
      DebtBand.urgent => dark ? Colors.red.shade200 : Colors.red.shade900,
      _ => Theme.of(context).colorScheme.onSurfaceVariant,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: ink.withValues(alpha: .11), borderRadius: BorderRadius.circular(10)),
      child: Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: ink, fontWeight: FontWeight.w700)),
    );
  }
}
