import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../services/auth_service.dart';
import '../../../services/settings_service.dart';
import 'first_run_setup.dart';
import 'inactivity_lock_region.dart';
import 'pin_lock_screen.dart';

class _StartupState {
  const _StartupState(
    this.hasOwner,
    this.storeName,
    this.setupStage,
    this.ownerName,
  );
  final bool hasOwner;
  final String? storeName;
  final String ownerName;
  final OwnerSetupStage? setupStage;

  bool get pendingOwnerSetup =>
      hasOwner && setupStage != null && setupStage != OwnerSetupStage.complete;
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.auth, required this.builder});
  final AuthService auth;
  final Widget Function(UserRole role, VoidCallback lock) builder;
  @override
  State<AuthGate> createState() => _State();
}

class _State extends State<AuthGate> {
  String pin = '';
  final keyboardFocus = FocusNode();
  late Future<_StartupState> configured;
  late Future<List<StaffAccount>> staff;
  UserRole? role, sessionRole;
  StaffAccount? selectedStaff;
  Widget? session;
  String? error;
  bool submitting = false;
  bool showSetupSuccess = false;
  bool incorrect = false;
  bool choosingAccount = false;

  @override
  void initState() {
    super.initState();
    configured = _loadStartup();
    staff = widget.auth.staffAccounts(activeOnly: true);
  }

  @override
  void dispose() {
    keyboardFocus.dispose();
    super.dispose();
  }

  void retry() => setState(() {
    configured = _loadStartup();
    staff = widget.auth.staffAccounts(activeOnly: true);
  });

  Future<_StartupState> _loadStartup() async {
    final settings = SettingsService(widget.auth.db);
    final hasOwner = await widget.auth.hasOwner;
    final name = await settings.savedStoreName;
    final stage = await settings.ownerSetupStage;
    final ownerName = hasOwner ? (await settings.storeProfile).ownerName : '';
    return _StartupState(
      hasOwner,
      name,
      stage,
      ownerName.isEmpty ? name ?? 'Owner' : ownerName,
    );
  }

  bool get busy => submitting || choosingAccount;

  void digit(String value) {
    if (busy || pin.length >= 4) return;
    HapticFeedback.selectionClick();
    setState(() {
      pin += value;
      error = null;
    });
    if (pin.length == 4) unawaited(submit());
  }

  void backspace() {
    if (busy || pin.isEmpty) return;
    setState(() => pin = pin.substring(0, pin.length - 1));
  }

  Future<void> submit() async {
    if (busy || pin.length != 4) return;
    setState(() => submitting = true);
    try {
      final found = await widget.auth.verify(pin, staffId: selectedStaff?.id);
      final remaining = found == null ? await widget.auth.remainingAttempts : 5;
      if (!mounted) return;
      if (found == null) {
        setState(() {
          incorrect = true;
          error = remaining > 0
              ? 'Incorrect PIN. Try again.'
              : 'Too many attempts. Please wait before trying again.';
        });
        await Future<void>.delayed(const Duration(milliseconds: 480));
        return;
      }
      final startup = await configured;
      if (!mounted) return;
      setState(() {
        if (startup.pendingOwnerSetup) {
          if (found == UserRole.owner) {
            showSetupSuccess = true;
          } else {
            error = 'Complete Owner setup before using a staff account.';
          }
        } else {
          role = found;
          CurrentActor.staffName = found == UserRole.staff
              ? selectedStaff?.name
              : null;
        }
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is StateError
              ? e.message
              : 'Could not verify PIN. Try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          pin = '';
          incorrect = false;
          submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (role != null) {
      if (session == null || sessionRole != role) {
        sessionRole = role;
        session = InactivityLockRegion(
          settings: SettingsService(widget.auth.db),
          onTimeout: _lock,
          child: widget.builder(role!, _lock),
        );
      }
      return session!;
    }
    return FutureBuilder<_StartupState>(
      future: configured,
      builder: (_, state) {
        if (state.hasError) return _startupError();
        if (!state.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final startup = state.data!;
        if (showSetupSuccess) {
          return FirstRunSetup(
            auth: widget.auth,
            settings: SettingsService(widget.auth.db),
            initialName: startup.storeName,
            initialStep: FirstRunStep.complete,
            onComplete: () => setState(() => role = UserRole.owner),
          );
        }
        if (!startup.hasOwner) {
          return FirstRunSetup(
            auth: widget.auth,
            settings: SettingsService(widget.auth.db),
            initialName: startup.storeName,
            initialStep: startup.storeName == null
                ? FirstRunStep.welcome
                : FirstRunStep.ownerPin,
            onComplete: () => setState(() => role = UserRole.owner),
          );
        }
        return _login(startup);
      },
    );
  }

  void _lock() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() {
      CurrentActor.staffName = null;
      role = null;
      configured = _loadStartup();
      showSetupSuccess = false;
      selectedStaff = null;
      pin = '';
      error = null;
      staff = widget.auth.staffAccounts(activeOnly: true);
    });
  }

  Future<void> _switchAccount(
    String ownerName,
    List<StaffAccount> accounts,
  ) async {
    if (busy) return;
    setState(() {
      choosingAccount = true;
      pin = '';
      error = null;
    });
    try {
      // Index zero selects the owner. A dismissed sheet has no result.
      final index = await showModalBottomSheet<int>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        builder: (context) => SafeArea(
          top: false,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: accounts.length + 1,
            itemBuilder: (context, i) {
              final account = i == 0 ? null : accounts[i - 1];
              final name = account?.name ?? ownerName;
              final label = account == null ? 'Owner' : 'Staff';
              return ListTile(
                title: Text(name),
                subtitle: name == label ? null : Text(label),
                trailing: selectedStaff?.id == account?.id
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.pop(context, i),
              );
            },
          ),
        ),
      );
      if (mounted && index != null) {
        selectedStaff = index == 0 ? null : accounts[index - 1];
      }
    } finally {
      if (mounted) setState(() => choosingAccount = false);
    }
  }

  Widget _login(_StartupState startup) => KeyboardListener(
    autofocus: true,
    focusNode: keyboardFocus,
    onKeyEvent: (event) {
      if (event is! KeyDownEvent || busy) return;
      final key = event.logicalKey.keyLabel;
      if (RegExp(r'^\d$').hasMatch(key)) digit(key);
      if (event.logicalKey == LogicalKeyboardKey.backspace) backspace();
    },
    child: FutureBuilder<List<StaffAccount>>(
      future: staff,
      builder: (_, snapshot) => PinLockScreen(
        name: selectedStaff?.name ?? startup.ownerName,
        isStaff: selectedStaff != null,
        count: pin.length,
        incorrect: incorrect,
        error: error,
        onDigit: busy ? null : digit,
        onBackspace: busy || pin.isEmpty ? null : backspace,
        onSwitch: startup.pendingOwnerSetup
            ? null
            : () =>
                  _switchAccount(startup.ownerName, snapshot.data ?? const []),
        canSwitch: !busy && snapshot.hasData,
      ),
    ),
  );

  Widget _startupError() => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 56),
          const SizedBox(height: 12),
          const Text('Could not load security settings.'),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: retry,
            icon: const Icon(Icons.refresh),
            label: const Text('Try Again'),
          ),
        ],
      ),
    ),
  );
}
