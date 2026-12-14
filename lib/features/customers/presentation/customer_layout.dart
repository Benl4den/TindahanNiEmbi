import 'package:flutter/material.dart';

import '../../../core/theme/phone_theme.dart';

bool isCustomerPhone(BuildContext context) => PhoneTheme.isPhone(context);

class CustomerLayout extends StatelessWidget {
  const CustomerLayout({super.key, required this.builder});
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    if (context.dependOnInheritedWidgetOfExactType<PhoneTheme>() != null) {
      return builder(context);
    }
    return PhoneTheme.wrap(context, Builder(builder: builder));
  }
}
