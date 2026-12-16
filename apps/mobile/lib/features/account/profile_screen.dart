import 'package:flutter/material.dart';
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

/// Own-profile overview: identity, role, contact, locale, membership and
/// quick stats. [userOverride] exists for widget tests.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, this.userOverride});

  final AppUser? userOverride;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AppUser? user = userOverride ?? ref.watch(authProvider).user;
    final int savedCount = ref.watch(wishlistProvider).items.length;
    final int followingCount = userOverride != null
        ? 0
        : (ref.watch(followingProvider).valueOrNull?.length ?? 0);

    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.t('my_profile'))),
        body: EmptyState(
          icon: LucideIcons.userRound,
          title: l10n.t('login_to_continue'),
          body: l10n.t('login_required_body'),
          actionLabel: l10n.t('login'),
          onAction: () => context.push('/auth'),
        ),
      );
    }

    final String roleLabel = switch (user.role) {
      'seller' => l10n.t('role_seller'),
      'admin' || 'super_admin' => l10n.t('role_admin'),
      _ => l10n.t('role_customer'),
    };

    Widget infoRow(IconData icon, String label, String value) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 19, color: VColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label,
                  style: const TextStyle(color: VColors.muted, fontSize: 13)),
            ),
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: VColors.text,
                    fontSize: 14),
              ),
            ),
          ],
        ),
      );
    }

    Widget stat(String label, String value) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: VColors.surfaceAlt,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: <Widget>[
              Text(value,
                  style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: VColors.ink)),
              const SizedBox(height: 2),
              Text(label,
                  style: const TextStyle(color: VColors.muted, fontSize: 12)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('my_profile'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: <Widget>[
          Center(
            child: ClipOval(
              child: Container(
                width: 96,
                height: 96,
                color: VColors.primaryLight,
                child: user.avatarUrl.isNotEmpty
                    ? AppNetworkImage(
                        url: user.avatarUrl,
                        width: 96,
                        height: 96,
                        cacheWidth: 300,
                        fallbackLabel: user.name,
                      )
                    : Center(
                        child: Text(
                          user.name.isNotEmpty
                              ? user.name.characters.first.toUpperCase()
                              : '?',
                          style: const TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                              color: VColors.primary),
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            user.name.isNotEmpty ? user.name : user.email,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 21, fontWeight: FontWeight.w800, color: VColors.ink),
          ),
          const SizedBox(height: 8),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: VColors.primaryLight,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(LucideIcons.badgeCheck,
                      size: 14, color: VColors.primary),
                  const SizedBox(width: 5),
                  Text(roleLabel,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: VColors.primary,
                          fontSize: 12.5)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: <Widget>[
              stat(l10n.t('saved'), '$savedCount'),
              const SizedBox(width: 10),
              stat(l10n.t('following_title'), '$followingCount'),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: VColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: VColors.border),
            ),
            child: Column(
              children: <Widget>[
                infoRow(LucideIcons.mail, l10n.t('email'), user.email),
                const Divider(height: 1),
                infoRow(LucideIcons.phone, l10n.t('phone'),
                    user.phone.isNotEmpty ? user.phone : '—'),
                const Divider(height: 1),
                infoRow(
                    LucideIcons.globe,
                    l10n.t('language'),
                    user.language.isNotEmpty
                        ? user.language.toUpperCase()
                        : '—'),
                const Divider(height: 1),
                infoRow(
                    LucideIcons.clock,
                    l10n.t('member_since'),
                    user.createdAt != null
                        ? formatDate(user.createdAt, l10n.languageCode)
                        : '—'),
              ],
            ),
          ),
          const SizedBox(height: 22),
          VButton(
            label: l10n.t('edit_profile'),
            icon: LucideIcons.pencil,
            onPressed: () => context.push('/edit-profile'),
          ),
        ],
      ),
    );
  }
}
