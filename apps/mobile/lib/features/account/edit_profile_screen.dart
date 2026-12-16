import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../core/design_system/components.dart';
import '../../core/design_system/tokens.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/widgets/common_widgets.dart';

/// Edit the signed-in user's profile: name, phone, locale (managed from
/// Account settings) and avatar photo URL. Persists via PATCH /auth/me.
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
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final AppUser? user = ref.read(authProvider).user;
    _name = TextEditingController(text: user?.name ?? '');
    _phone = TextEditingController(text: user?.phone ?? '');
    _avatar = TextEditingController(text: user?.avatarUrl ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _avatar.dispose();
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

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final String avatar = _avatar.text.trim();
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('edit_profile'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        child: Form(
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
              const SizedBox(height: 26),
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
                onFieldSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  labelText: l10n.t('avatar_url'),
                  prefixIcon: const Icon(LucideIcons.image),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 24),
              VButton(
                label: l10n.t('save'),
                loading: _saving,
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
