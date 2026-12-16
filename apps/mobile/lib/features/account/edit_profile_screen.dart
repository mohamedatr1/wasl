import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../core/design_system/components.dart';
import '../../core/design_system/tokens.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';

/// Edit profile: name, phone, avatar URL and locale (PATCH /auth/me),
/// plus change-password and account deletion. Email/role/member-since are
/// read-only context shown at the top.
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _avatar;
  final TextEditingController _currentPw = TextEditingController();
  final TextEditingController _newPw = TextEditingController();
  final TextEditingController _confirmPw = TextEditingController();
  String _locale = 'en';
  bool _saving = false;
  bool _changingPw = false;
  bool _uploadingAvatar = false;

  Future<void> _pickAvatar() async {
    final AppLocalizations l10n = context.l10n;
    try {
      final XFile? picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      setState(() => _uploadingAvatar = true);
      final String url =
          await ref.read(authRepositoryProvider).uploadAvatar(picked.path);
      if (!mounted) return;
      setState(() => _avatar.text = url);
    } catch (_) {
      if (mounted) {
        showAppSnack(context, l10n.t('something_went_wrong'));
      }
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  AppUser? get _user => ref.read(authProvider).user;

  @override
  void initState() {
    super.initState();
    final AppUser? user = _user;
    _name = TextEditingController(text: user?.name ?? '');
    _phone = TextEditingController(text: user?.phone ?? '');
    _avatar = TextEditingController(text: user?.avatarUrl ?? '');
    _locale = (user?.language.isNotEmpty ?? false) ? user!.language : 'en';
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _avatar.dispose();
    _currentPw.dispose();
    _newPw.dispose();
    _confirmPw.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final AppLocalizations l10n = context.l10n;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref.read(authRepositoryProvider).updateMe(
            fullName: _name.text.trim(),
            phone: _phone.text.trim(),
            locale: _locale,
            avatarUrl: _avatar.text.trim(),
          );
      await ref.read(authProvider.notifier).refreshProfile();
      if (!mounted) return;
      showAppSnack(context, l10n.t('profile_saved'));
      context.pop();
    } catch (_) {
      if (!mounted) return;
      showAppSnack(context, l10n.t('something_went_wrong'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changePassword() async {
    final AppLocalizations l10n = context.l10n;
    if (_newPw.text != _confirmPw.text) {
      showAppSnack(context, l10n.t('passwords_dont_match'));
      return;
    }
    if (_newPw.text.length < 8) {
      showAppSnack(context, l10n.t('password_too_short'));
      return;
    }
    setState(() => _changingPw = true);
    try {
      await ref
          .read(authRepositoryProvider)
          .changePassword(_currentPw.text, _newPw.text);
      await ref.read(authProvider.notifier).logout();
      if (!mounted) return;
      showAppSnack(context, l10n.t('password_changed'));
      context.go('/auth');
    } catch (_) {
      if (!mounted) return;
      showAppSnack(context, l10n.t('something_went_wrong'));
    } finally {
      if (mounted) setState(() => _changingPw = false);
    }
  }

  Future<void> _deleteAccount() async {
    final AppLocalizations l10n = context.l10n;
    final TextEditingController pw = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.t('delete_account')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(l10n.t('delete_account_body')),
            const SizedBox(height: 14),
            TextField(
              controller: pw,
              obscureText: true,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.t('password'),
                prefixIcon: const Icon(LucideIcons.lock),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.t('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: VColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.t('delete_account')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(authRepositoryProvider).deleteAccount(pw.text);
      await ref.read(authProvider.notifier).logout();
      if (!mounted) return;
      context.go('/auth');
    } catch (_) {
      if (!mounted) return;
      showAppSnack(context, l10n.t('something_went_wrong'));
    }
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 26, bottom: 12),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.1,
          color: VColors.muted,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final AppUser? user = ref.watch(authProvider).user;
    final String avatar = _avatar.text.trim();
    final String roleLabel = switch (user?.role ?? 'customer') {
      'seller' => l10n.t('role_seller'),
      'admin' || 'super_admin' => l10n.t('role_admin'),
      _ => l10n.t('role_customer'),
    };

    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('edit_profile'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Center(
                    child: ClipOval(
                      child: Container(
                        width: 92,
                        height: 92,
                        color: VColors.primaryLight,
                        child: avatar.isNotEmpty
                            ? AppNetworkImage(
                                url: avatar,
                                width: 92,
                                height: 92,
                                cacheWidth: 300,
                                fallbackLabel: _name.text.trim(),
                              )
                            : const Center(
                                child: Icon(LucideIcons.user,
                                    size: 38, color: VColors.primary),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: TextButton.icon(
                      onPressed: _uploadingAvatar ? null : _pickAvatar,
                      icon: _uploadingAvatar
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(LucideIcons.upload, size: 16),
                      label: Text(l10n.t('upload_photo')),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: Text(
                      user?.email ?? '',
                      style:
                          const TextStyle(color: VColors.muted, fontSize: 13),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Center(
                    child: Text(
                      '$roleLabel${user?.createdAt != null ? ' · ${l10n.t('member_since')} ${formatDate(user!.createdAt, l10n.languageCode)}' : ''}',
                      style:
                          const TextStyle(color: VColors.muted, fontSize: 12.5),
                    ),
                  ),
                  const SizedBox(height: 22),
                  TextFormField(
                    controller: _name,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: l10n.t('name'),
                      prefixIcon: const Icon(LucideIcons.user),
                    ),
                    validator: (String? v) => (v == null || v.trim().isEmpty)
                        ? l10n.t('required_field')
                        : null,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: l10n.t('phone'),
                      prefixIcon: const Icon(LucideIcons.phone),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _avatar,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      labelText: l10n.t('avatar_url'),
                      prefixIcon: const Icon(LucideIcons.image),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    value: _locale,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: l10n.t('language'),
                      prefixIcon: const Icon(LucideIcons.languages),
                    ),
                    items: const <DropdownMenuItem<String>>[
                      DropdownMenuItem<String>(
                          value: 'en', child: Text('English')),
                      DropdownMenuItem<String>(
                          value: 'fr', child: Text('Français')),
                      DropdownMenuItem<String>(
                          value: 'ar', child: Text('العربية')),
                    ],
                    onChanged: (String? v) {
                      if (v != null) setState(() => _locale = v);
                    },
                  ),
                  const SizedBox(height: 22),
                  VButton(
                    label: l10n.t('save'),
                    loading: _saving,
                    onPressed: _saving ? null : _save,
                  ),
                ],
              ),
            ),
            _sectionLabel(l10n.t('change_password')),
            TextField(
              controller: _currentPw,
              obscureText: true,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: l10n.t('current_password'),
                prefixIcon: const Icon(LucideIcons.keyRound),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _newPw,
              obscureText: true,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: l10n.t('new_password'),
                prefixIcon: const Icon(LucideIcons.lock),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirmPw,
              obscureText: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _changePassword(),
              decoration: InputDecoration(
                labelText: l10n.t('confirm_password'),
                prefixIcon: const Icon(LucideIcons.lock),
              ),
            ),
            const SizedBox(height: 16),
            VButton(
              kind: VButtonKind.secondary,
              label: l10n.t('change_password'),
              icon: LucideIcons.keyRound,
              loading: _changingPw,
              onPressed: _changingPw ? null : _changePassword,
            ),
            _sectionLabel(l10n.t('delete_account')),
            OutlinedButton.icon(
              onPressed: _deleteAccount,
              icon: const Icon(LucideIcons.trash2, size: 18),
              label: Text(l10n.t('delete_account')),
              style: OutlinedButton.styleFrom(
                foregroundColor: VColors.error,
                side: const BorderSide(color: VColors.error),
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(VRadius.button),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
