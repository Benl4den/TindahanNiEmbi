import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../../shell/app_destination.dart';
import 'phone_dashboard.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.database,
    required this.navigate,
    this.refreshRevision = 0,
    this.phoneShell,
  });
  final Database database;
  final ValueChanged<AppDestination> navigate;
  final int refreshRevision;
  final bool? phoneShell;

  @override
  Widget build(BuildContext context) => PhoneDashboard(
    database: database,
    navigate: navigate,
    refreshRevision: refreshRevision,
    tabletLayout: !(phoneShell ?? (MediaQuery.sizeOf(context).width < 600)),
  );
}
