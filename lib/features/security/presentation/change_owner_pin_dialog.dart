import 'package:tindahan_ni_embi/widgets/input_guidance.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../services/auth_service.dart';

class ChangeOwnerPinDialog extends StatefulWidget {
  const ChangeOwnerPinDialog({super.key, required this.auth});
  final AuthService auth;

  @override
  State<ChangeOwnerPinDialog> createState() => _ChangeOwnerPinDialogState();
}

class _ChangeOwnerPinDialogState extends State<ChangeOwnerPinDialog> {
  final form = GlobalKey<FormState>();
  final current = TextEditingController();
  final replacement = TextEditingController();
  final confirmation = TextEditingController();
  bool saving = false;
  String? error;

  @override
  void dispose() {
    current.dispose();
    replacement.dispose();
    confirmation.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving || !await guideForm(form.currentState!) || !mounted) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final changed = await widget.auth.changeOwnerPin(
        currentPin: current.text,
        newPin: replacement.text,
      );
      if (!mounted) return;
      if (changed) {
        Navigator.pop(context, true);
        return;
      }
      final remaining = await widget.auth.remainingAttempts;
      error = remaining == 0
          ? 'Too many attempts. Try again in 30 seconds.'
          : 'The current Owner PIN is incorrect.';
    } on PinLockoutException {
      error = 'Too many attempts. Try again later.';
    } catch (_) {
      error = 'Could not change the Owner PIN. Please try again.';
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget pinField(String label, TextEditingController controller) =>
      TextFormField(
        controller: controller,
        enabled: !saving,
        obscureText: true,
        enableSuggestions: false,
        autocorrect: false,
        keyboardType: TextInputType.number,
        textInputAction: controller == confirmation
            ? TextInputAction.done
            : TextInputAction.next,
        inputFormatters: [GuidedInput.pin, LengthLimitingTextInputFormatter(4)],
        decoration: InputDecoration(labelText: label, errorMaxLines: 2),
        validator: (value) {
          if (value?.length != 4) return 'Enter a 4-digit PIN.';
          if (controller == confirmation && value != replacement.text) {
            return 'PINs do not match.';
          }
          if (controller == replacement && value == current.text) {
            return 'Choose a different PIN.';
          }
          return null;
        },
        onFieldSubmitted: controller == confirmation ? (_) => save() : null,
      );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      title: const Text('Change Owner PIN'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              pinField('Current Owner PIN', current),
              const SizedBox(height: 12),
              pinField('New 4-digit PIN', replacement),
              const SizedBox(height: 12),
              pinField('Confirm new PIN', confirmation),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: saving ? null : save,
          child: Text(saving ? 'Saving…' : 'Save PIN'),
        ),
      ],
    ),
  );
}
