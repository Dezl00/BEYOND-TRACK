import 'dart:convert';
import 'package:flutter/material.dart';

String passwordHint(bool arabic) => arabic
    ? '٨ خانات على الأقل، ويمكنك استخدام أرقام فقط.'
    : 'At least 8 characters. Digits alone are allowed.';

class FirstPasswordPage extends StatefulWidget {
  const FirstPasswordPage({
    super.key,
    required this.arabic,
    required this.save,
    required this.refresh,
    required this.logout,
  });
  final bool arabic;
  final Future<void> Function(String current, String next) save;
  final Future<void> Function() refresh, logout;

  @override
  State<FirstPasswordPage> createState() => _FirstPasswordPageState();
}

class _FirstPasswordPageState extends State<FirstPasswordPage> {
  final form = GlobalKey<FormState>();
  final current = TextEditingController();
  final next = TextEditingController();
  final confirm = TextEditingController();
  bool busy = false, saved = false;
  String? error;
  String t(String ar, String en) => widget.arabic ? ar : en;

  @override
  void dispose() {
    current.dispose();
    next.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || (!saved && !form.currentState!.validate())) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (!saved) {
        await widget.save(current.text, next.text);
        if (!mounted) return;
        current.clear();
        next.clear();
        confirm.clear();
        setState(() => saved = true);
      }
      // Retry only the profile read if the password was already changed.
      await widget.refresh();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = saved
              ? t(
                  'تم تغيير كلمة المرور. تعذر تحميل الحساب، أعد المحاولة.',
                  'Password changed. Please retry loading your account.',
                )
              : e.toString(),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(TextEditingController controller, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: controller,
      enabled: !busy,
      obscureText: true,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: [
        controller == current
            ? AutofillHints.password
            : AutofillHints.newPassword,
      ],
      textInputAction: controller == confirm
          ? TextInputAction.done
          : TextInputAction.next,
      onFieldSubmitted: controller == confirm ? (_) => submit() : null,
      decoration: InputDecoration(
        labelText: label,
        helperText: controller == next ? passwordHint(widget.arabic) : null,
        helperMaxLines: 3,
        errorMaxLines: 3,
      ),
      validator: (value) {
        final v = value ?? '';
        if (v.isEmpty) return t('هذا الحقل مطلوب', 'Required');
        if (controller == next) {
          if (v.length < 8 || v.trim().isEmpty)
            return passwordHint(widget.arabic);
          if (utf8.encode(v).length > 72)
            return t('الحد الأقصى ٧٢ بايت', 'Maximum 72 bytes');
        }
        if (controller == confirm && v != next.text) {
          return t('كلمتا المرور غير متطابقتين', 'Passwords do not match');
        }
        return null;
      },
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: AutofillGroup(
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      t('تغيير كلمة المرور', 'Change password'),
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 10),
                    if (!saved) ...[
                      Text(
                        t(
                          'غيّر كلمة المرور أولًا للمتابعة إلى التطبيق.',
                          'Change your password to continue to the app.',
                        ),
                      ),
                      const SizedBox(height: 24),
                      field(
                        current,
                        t('كلمة المرور الحالية', 'Current password'),
                      ),
                      field(next, t('كلمة المرور الجديدة', 'New password')),
                      field(
                        confirm,
                        t('تأكيد كلمة المرور الجديدة', 'Confirm new password'),
                      ),
                    ],
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    FilledButton(
                      onPressed: busy ? null : submit,
                      child: busy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              saved
                                  ? t('إعادة المحاولة', 'Retry')
                                  : t('حفظ ومتابعة', 'Save and continue'),
                            ),
                    ),
                    TextButton(
                      onPressed: busy ? null : widget.logout,
                      child: Text(t('تسجيل الخروج', 'Sign out')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
