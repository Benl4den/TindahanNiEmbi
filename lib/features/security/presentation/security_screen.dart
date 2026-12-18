import 'package:tindahan_ni_embi/widgets/input_guidance.dart';
import 'package:tindahan_ni_embi/core/theme/tablet_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../widgets/app_back_navigation.dart';

import '../../../services/auth_service.dart';
import '../../../services/settings_service.dart';
import 'change_owner_pin_dialog.dart';

class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key, required this.auth});
  final AuthService auth;
  @override
  State<SecurityScreen> createState() => _State();
}

class _State extends State<SecurityScreen> {
  late Future<List<StaffAccount>> staff;
  late Future<int> autoLockMinutes;
  @override
  void initState() {
    super.initState();
    staff = widget.auth.staffAccounts();
    autoLockMinutes = SettingsService(widget.auth.db).autoLockMinutes;
  }

  void reload() => staff = widget.auth.staffAccounts();

  Future<void> staffDialog({StaffAccount? account}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _StaffEditorDialog(auth: widget.auth, account: account),
    );
    if (saved == true && mounted) setState(reload);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Security & Staff')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => staffDialog(),
      icon: const Icon(Icons.person_add_alt_1),
      label: const Text('Add Staff'),
    ),
    body: ListView(
      padding: TabletTheme.pagePadding(context, 24),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.lock_outline),
            title: const Text('Change Owner PIN'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final changed = await showDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (_) => ChangeOwnerPinDialog(auth: widget.auth),
              );
              if (changed == true && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Owner PIN changed.')),
                );
              }
            },
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Staff Accounts',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        const Text(
          'PINs are securely protected. You can reset a PIN, but stored PINs cannot be viewed.',
        ),
        const SizedBox(height: 16),
        FutureBuilder<List<StaffAccount>>(
          future: staff,
          builder: (_, snapshot) {
            if (snapshot.hasError) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Could not load staff accounts. Reopen Settings to try again.',
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.data!.isEmpty) {
              return const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No staff accounts yet. Select Add Staff to create one.',
                  ),
                ),
              );
            }
            return Column(children: snapshot.data!.map(_staffCard).toList());
          },
        ),
        const SizedBox(height: 28),
        Text(
          'Automatic Lock',
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        FutureBuilder<int>(
          future: autoLockMinutes,
          builder: (_, s) => DropdownButtonFormField<int>(
            isExpanded: true,
            initialValue: s.data,
            decoration: const InputDecoration(
              labelText: 'Lock after inactivity',
              prefixIcon: Icon(Icons.timer_outlined),
            ),
            items: const [
              DropdownMenuItem(value: 0, child: Text('Off')),
              DropdownMenuItem(value: 5, child: Text('5 minutes')),
              DropdownMenuItem(value: 10, child: Text('10 minutes')),
              DropdownMenuItem(value: 15, child: Text('15 minutes')),
              DropdownMenuItem(value: 30, child: Text('30 minutes')),
            ],
            onChanged: s.hasData
                ? (v) {
                    if (v != null) {
                      SettingsService(widget.auth.db).setAutoLockMinutes(v);
                    }
                  }
                : null,
          ),
        ),
        const SizedBox(height: 90),
      ],
    ),
  );

  Widget _staffCard(StaffAccount account) {
    final compact = MediaQuery.sizeOf(context).width < 520;
    Future<void> setActive(bool value) async {
      await widget.auth.setStaffActive(account.id, value);
      if (mounted) setState(reload);
    }

    final resetButton = TextButton.icon(
      onPressed: () => staffDialog(account: account),
      icon: const Icon(Icons.password),
      label: const Text('Reset PIN'),
    );
    final activeControl = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(account.active ? 'Active' : 'Disabled'),
        Switch(value: account.active, onChanged: setActive),
      ],
    );

    if (compact) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    child: Text(account.name.substring(0, 1).toUpperCase()),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '${account.active ? 'Active' : 'Disabled'}${account.lastLoginAt == null ? ' • Never logged in' : ' • Last login recorded'}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [resetButton, activeControl],
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: ListTile(
        leading: CircleAvatar(
          child: Text(account.name.substring(0, 1).toUpperCase()),
        ),
        title: Text(
          account.name,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${account.active ? 'Active' : 'Disabled'}${account.lastLoginAt == null ? ' • Never logged in' : ' • Last login recorded'}',
        ),
        trailing: Wrap(spacing: 8, children: [resetButton, activeControl]),
      ),
    );
  }
}

class _StaffEditorDialog extends StatefulWidget {
  const _StaffEditorDialog({required this.auth, this.account});
  final AuthService auth;
  final StaffAccount? account;
  @override
  State<_StaffEditorDialog> createState() => _StaffEditorDialogState();
}

class _StaffEditorDialogState extends State<_StaffEditorDialog> {
  late final TextEditingController name;
  final pin = TextEditingController(), confirm = TextEditingController();
  String? error;
  bool saving = false, visible = false, submitted = false;

  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.account?.name ?? '');
  }

  @override
  void dispose() {
    name.dispose();
    pin.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    if (name.text.trim().isEmpty ||
        !RegExp(r'^\d{4}$').hasMatch(pin.text) ||
        pin.text != confirm.text) {
      setState(() => submitted = true);
      final missingName = name.text.trim().isEmpty;
      await guideInput(
        context,
        'Check staff details',
        missingName
            ? 'Enter the staff member’s name.'
            : 'Enter the same four digits in both PIN fields.',
        controller: missingName
            ? name
            : pin.text.length != 4
            ? pin
            : confirm,
        action: missingName ? 'Edit name' : 'Edit PIN',
      );
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (widget.account == null) {
        await widget.auth.addStaff(name.text, pin.text);
      } else {
        await widget.auth.resetStaffPin(widget.account!.id, pin.text);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = e.toString().contains('UNIQUE')
              ? 'That staff name already exists.'
              : 'Could not save the staff account.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PageBackGuard(
    controllers: [name, pin, confirm],
    busy: saving,
    child: _buildContent(context),
  );

  Widget _buildContent(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.account == null ? 'Add Staff' : 'Reset Staff PIN'),
    content: SizedBox(
      width: 460,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight:
              (MediaQuery.sizeOf(context).height -
                  MediaQuery.viewInsetsOf(context).bottom) *
              .55,
        ),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.account == null)
                TextField(
                  inputFormatters: [GuidedInput.person],
                  controller: name,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Staff name',
                    prefixIcon: const Icon(Icons.person_outline),
                    errorText: submitted && name.text.trim().isEmpty
                        ? 'Enter a staff name.'
                        : null,
                  ),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: pin,
                onChanged: (_) => setState(() {}),
                obscureText: !visible,
                inputFormatters: [GuidedInput.pin],
                keyboardType: TextInputType.number,
                maxLength: 4,
                decoration: InputDecoration(
                  labelText: 'New 4-digit PIN',
                  errorText:
                      submitted &&
                          (pin.text.length != 4 ||
                              !RegExp(r'^\d{4}$').hasMatch(pin.text))
                      ? 'Enter a 4-digit PIN.'
                      : null,
                  prefixIcon: const Icon(Icons.pin_outlined),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => visible = !visible),
                    icon: Icon(
                      visible ? Icons.visibility_off : Icons.visibility,
                    ),
                  ),
                ),
              ),
              TextField(
                controller: confirm,
                onChanged: (_) => setState(() {}),
                obscureText: !visible,
                inputFormatters: [GuidedInput.pin],
                keyboardType: TextInputType.number,
                maxLength: 4,
                decoration: InputDecoration(
                  labelText: 'Confirm PIN',
                  prefixIcon: const Icon(Icons.verified_user_outlined),
                  errorText: submitted && confirm.text != pin.text
                      ? 'PINs do not match.'
                      : null,
                ),
              ),
              if (error != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: saving ? null : () => Navigator.maybePop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: saving ? null : save,
        child: Text(saving ? 'Saving…' : 'Save'),
      ),
    ],
  );
}
