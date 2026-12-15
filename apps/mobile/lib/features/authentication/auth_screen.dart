import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _isRegister = false;
  bool _obscure = true;
  bool _submitting = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final AppLocalizations l10n = context.l10n;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    final AuthNotifier notifier = ref.read(authProvider.notifier);
    final bool ok = _isRegister
        ? await notifier.register(
            _name.text, _email.text.trim(), _password.text)
        : await notifier.login(_email.text.trim(), _password.text);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      // Sync guest-saved items and the server cart now that we have tokens.
      final int mergeFailures =
          await ref.read(wishlistProvider.notifier).mergeGuestWishlist();
      if (mergeFailures > 0 && mounted) {
        showAppSnack(context, l10n.t('wishlist_merge_partial'));
      }
      await ref.read(cartProvider.notifier).load();
      if (!mounted) return;
      context.go('/home');
    } else {
      showAppSnack(
        context,
        _isRegister ? l10n.t('register_failed') : l10n.t('login_failed'),
      );
    }
  }

  Future<void> _showResetDialog() async {
    final AppLocalizations l10n = context.l10n;
    final TextEditingController emailCtrl =
        TextEditingController(text: _email.text);
    final TextEditingController tokenCtrl = TextEditingController();
    final TextEditingController passwordCtrl = TextEditingController();
    int step = 0;
    bool busy = false;

    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            Widget content;
            if (step == 0) {
              content = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: l10n.t('email'),
                      prefixIcon: const Icon(Icons.mail_outline),
                    ),
                  ),
                ],
              );
            } else {
              content = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  TextField(
                    controller: tokenCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.t('reset_token'),
                      prefixIcon: const Icon(Icons.key_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passwordCtrl,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: l10n.t('new_password'),
                      prefixIcon: const Icon(Icons.lock_outline),
                    ),
                  ),
                ],
              );
            }
            return AlertDialog(
              title: Text(l10n.t('reset_password')),
              content: content,
              actions: <Widget>[
                TextButton(
                  onPressed: busy
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: Text(l10n.t('cancel')),
                ),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          setDialogState(() => busy = true);
                          try {
                            final repo =
                                ref.read(authRepositoryProvider);
                            if (step == 0) {
                              if (!isValidEmail(emailCtrl.text)) {
                                showAppSnack(context, l10n.t('invalid_email'));
                                return;
                              }
                              await repo.requestPasswordReset(emailCtrl.text);
                              if (!context.mounted) return;
                              showAppSnack(context, l10n.t('reset_sent'));
                              setDialogState(() => step = 1);
                            } else {
                              if (passwordCtrl.text.length < 8) {
                                showAppSnack(
                                    context, l10n.t('password_too_short'));
                                return;
                              }
                              await repo.confirmPasswordReset(
                                  tokenCtrl.text, passwordCtrl.text);
                              if (!context.mounted) return;
                              Navigator.of(dialogContext).pop();
                              showAppSnack(
                                  context, l10n.t('password_reset_done'));
                            }
                          } catch (_) {
                            if (context.mounted) {
                              showAppSnack(
                                  context, l10n.t('something_went_wrong'));
                            }
                          } finally {
                            if (context.mounted) {
                              setDialogState(() => busy = false);
                            }
                          }
                        },
                  child: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : Text(step == 0
                          ? l10n.t('send_reset_link')
                          : l10n.t('confirm_reset')),
                ),
              ],
            );
          },
        );
      },
    );
    emailCtrl.dispose();
    tokenCtrl.dispose();
    passwordCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
            }
          },
        ),
        title: const VorioLogo(compact: true),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              24, 16, 24, 32 + MediaQuery.of(context).viewInsets.bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                _isRegister ? l10n.t('register') : l10n.t('welcome_back'),
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                _isRegister
                    ? l10n.t('register_subtitle')
                    : l10n.t('login_subtitle'),
                style: const TextStyle(color: AppColors.muted, height: 1.45),
              ),
              const SizedBox(height: 24),
              SegmentedButton<bool>(
                segments: <ButtonSegment<bool>>[
                  ButtonSegment<bool>(
                    value: false,
                    label: Text(l10n.t('login')),
                    icon: const Icon(Icons.login, size: 18),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    label: Text(l10n.t('register')),
                    icon: const Icon(Icons.person_add_alt, size: 18),
                  ),
                ],
                selected: <bool>{_isRegister},
                onSelectionChanged: (Set<bool> selection) {
                  setState(() => _isRegister = selection.first);
                },
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  shape: WidgetStateProperty.all(
                    RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (_isRegister) ...<Widget>[
                      TextFormField(
                        controller: _name,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: l10n.t('name'),
                          prefixIcon: const Icon(Icons.person_outline),
                        ),
                        validator: (String? v) =>
                            (v == null || v.trim().isEmpty)
                                ? l10n.t('required_field')
                                : null,
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: l10n.t('email'),
                        prefixIcon: const Icon(Icons.mail_outline),
                      ),
                      validator: (String? v) =>
                          (v == null || !isValidEmail(v))
                              ? l10n.t('invalid_email')
                              : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _password,
                      obscureText: _obscure,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: l10n.t('password'),
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(_obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                          onPressed: () =>
                              setState(() => _obscure = !_obscure),
                        ),
                      ),
                      validator: (String? v) =>
                          (v == null || v.length < 8)
                              ? l10n.t('password_too_short')
                              : null,
                    ),
                    if (!_isRegister)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton(
                          onPressed: _showResetDialog,
                          child: Text(l10n.t('forgot_password')),
                        ),
                      ),
                    const SizedBox(height: 10),
                    ElevatedButton(
                      onPressed: _submitting ? null : _submit,
                      child: _submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : Text(_isRegister
                              ? l10n.t('create_account')
                              : l10n.t('login')),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              TextButton(
                onPressed: () => setState(() => _isRegister = !_isRegister),
                child: Text(_isRegister
                    ? l10n.t('already_have_account')
                    : l10n.t('no_account_yet')),
              ),
              TextButton(
                onPressed: () => context.go('/home'),
                child: Text(l10n.t('continue_as_guest')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
