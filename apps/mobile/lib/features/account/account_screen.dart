import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/errors/api_error.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';
import '../checkout/checkout_screen.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AuthState auth = ref.watch(authProvider);
    final AppUser? user = auth.user;
    final Locale locale = ref.watch(localeProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('account'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: <Widget>[
          // Profile header / guest CTA
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: auth.isLoggedIn
                  ? Row(
                      children: <Widget>[
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: AppColors.softGreen,
                          child: user != null && user.avatarUrl.isNotEmpty
                              ? ClipOval(
                                  child: AppNetworkImage(
                                      url: user.avatarUrl,
                                      width: 56,
                                      height: 56,
                                      cacheWidth: 300,
                                      fallbackLabel: user.name),
                                )
                              : Text(
                                  _initials(user?.name ?? ''),
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                (user?.name.isNotEmpty ?? false)
                                    ? user!.name
                                    : l10n.t('profile'),
                                style: const TextStyle(
                                    fontSize: 17, fontWeight: FontWeight.w800),
                              ),
                              if (user != null && user.email.isNotEmpty)
                                Text(
                                  user.email,
                                  style: const TextStyle(
                                      color: AppColors.muted, fontSize: 13),
                                ),
                              if (user != null && user.createdAt != null)
                                Text(
                                  formatDate(user.createdAt, l10n.languageCode),
                                  style: const TextStyle(
                                      color: AppColors.muted, fontSize: 12),
                                ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            const CircleAvatar(
                              radius: 28,
                              backgroundColor: AppColors.imageBackground,
                              child: Icon(LucideIcons.user,
                                  size: 28, color: AppColors.muted),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    l10n.t('guest_user'),
                                    style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800),
                                  ),
                                  Text(
                                    l10n.t('guest_user_body'),
                                    style: const TextStyle(
                                        color: AppColors.muted,
                                        fontSize: 13,
                                        height: 1.35),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () => context.push('/auth'),
                          child: Text(l10n.t('login')),
                        ),
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed: () => context.push('/auth'),
                          child: Text(l10n.t('create_account')),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 20),
          Card(
            child: Column(
              children: <Widget>[
                _tile(
                  context,
                  icon: LucideIcons.userRound,
                  title: l10n.t('my_profile'),
                  subtitle: l10n.t('view_profile'),
                  onTap: () {
                    if (auth.isLoggedIn) {
                      context.push('/profile');
                    } else {
                      showLoginRequired(context);
                    }
                  },
                ),
                const Divider(height: 1, indent: 18, endIndent: 18),
                _tile(
                  context,
                  icon: LucideIcons.mapPin,
                  title: l10n.t('my_addresses'),
                  subtitle: l10n.t('delivery_address'),
                  onTap: () {
                    if (auth.isLoggedIn) {
                      context.push('/addresses');
                    } else {
                      showLoginRequired(context);
                    }
                  },
                ),
                const Divider(height: 1, indent: 18, endIndent: 18),
                _tile(
                  context,
                  icon: LucideIcons.bell,
                  title: l10n.t('notifications'),
                  subtitle: l10n.t('notification_preferences'),
                  onTap: () => context.push('/notifications'),
                ),
                const Divider(height: 1, indent: 18, endIndent: 18),
                _tile(
                  context,
                  icon: LucideIcons.bellRing,
                  title: l10n.t('alerts'),
                  subtitle:
                      '${l10n.t('price_alerts')} · ${l10n.t('stock_alerts')}',
                  onTap: () {
                    if (auth.isLoggedIn) {
                      context.push('/alerts');
                    } else {
                      showLoginRequired(context);
                    }
                  },
                ),
                const Divider(height: 1, indent: 18, endIndent: 18),
                _tile(
                  context,
                  icon: LucideIcons.arrowLeftRight,
                  title: l10n.t('compare_title'),
                  subtitle: l10n.t('compare_empty_body'),
                  onTap: () => context.push('/compare'),
                ),
                const Divider(height: 1, indent: 18, endIndent: 18),
                _tile(
                  context,
                  icon: LucideIcons.history,
                  title: l10n.t('recently_viewed'),
                  subtitle: l10n.t('clear_recently_viewed'),
                  onTap: () => context.push('/recently-viewed'),
                ),
                const Divider(height: 1, indent: 18, endIndent: 18),
                _tile(
                  context,
                  icon: LucideIcons.messageCircle,
                  title: l10n.t('messages_title'),
                  subtitle: l10n.t('messages_empty_body'),
                  onTap: () => context.push('/messages'),
                ),
                const Divider(height: 1, indent: 18, endIndent: 18),
                _tile(
                  context,
                  icon: LucideIcons.heartHandshake,
                  title: l10n.t('following_title'),
                  subtitle: l10n.t('following_empty'),
                  onTap: () {
                    if (auth.isLoggedIn) {
                      context.push('/following');
                    } else {
                      showLoginRequired(context);
                    }
                  },
                ),
                const Divider(height: 1, indent: 18, endIndent: 18),
                _tile(
                  context,
                  icon: LucideIcons.ticketPercent,
                  title: l10n.t('offers_coupons'),
                  subtitle: l10n.t('coupons_empty'),
                  onTap: () {
                    if (auth.isLoggedIn) {
                      context.push('/coupons');
                    } else {
                      showLoginRequired(context);
                    }
                  },
                ),
                const Divider(height: 1, indent: 18, endIndent: 18),
                _tile(
                  context,
                  icon: LucideIcons.lifeBuoy,
                  title: l10n.t('help_support'),
                  subtitle: 'support@wasl.dz',
                  onTap: () => context.push('/help'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (auth.isLoggedIn &&
              (user?.role ?? 'customer') == 'customer') ...<Widget>[
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              child: Column(
                children: <Widget>[
                  _tile(
                    context,
                    icon: LucideIcons.store,
                    title: l10n.t('start_selling'),
                    subtitle: l10n.t('start_selling_body'),
                    onTap: () => context.push('/start-selling'),
                  ),
                ],
              ),
            ),
          ],
          _sectionLabel(l10n.t('settings')),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(LucideIcons.languages),
                  title: Text(l10n.t('language')),
                  subtitle: Text(_localeName(locale.languageCode)),
                  trailing: const Icon(LucideIcons.chevronRight,
                      color: AppColors.muted),
                  onTap: () => _pickLanguage(context, ref, locale, l10n),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(LucideIcons.pencil),
                  title: Text(l10n.t('edit_profile')),
                  trailing: const Icon(LucideIcons.chevronRight,
                      color: AppColors.muted),
                  onTap: () => context.push('/edit-profile'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(LucideIcons.history),
                  title: Text(l10n.t('clear_history')),
                  onTap: () async {
                    await ref.read(searchHistoryProvider.notifier).clear();
                    await ref.read(recentProvider.notifier).clear();
                    if (context.mounted) {
                      showAppSnack(context, l10n.t('done'));
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(LucideIcons.shieldCheck),
                  title: Text(l10n.t('legal_title')),
                  subtitle: Text(l10n.t('privacy_policy')),
                  trailing: const Icon(LucideIcons.chevronRight,
                      color: AppColors.muted),
                  onTap: () => context.push('/legal'),
                ),
              ],
            ),
          ),
          if (auth.isLoggedIn) ...<Widget>[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () async {
                await ref.read(authProvider.notifier).logout();
                await ref.read(wishlistProvider.notifier).load();
                await ref.read(cartProvider.notifier).load();
                if (context.mounted) {
                  showAppSnack(context, l10n.t('done'));
                }
              },
              icon: const Icon(LucideIcons.logOut, size: 19),
              label: Text(l10n.t('logout')),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(color: AppColors.error),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _initials(String name) {
    final List<String> parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((String s) => s.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.characters.first.toUpperCase();
    return '${parts[0].characters.first}${parts[1].characters.first}'
        .toUpperCase();
  }

  String _localeName(String code) {
    switch (code) {
      case 'ar':
        return 'العربية';
      case 'fr':
        return 'Français';
      default:
        return 'English';
    }
  }

  Future<void> _pickLanguage(BuildContext context, WidgetRef ref,
      Locale current, AppLocalizations l10n) async {
    final Locale? picked = await showModalBottomSheet<Locale>(
      context: context,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  l10n.t('app_language'),
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
              ),
            ),
            ...<Locale>[
              const Locale('ar'),
              const Locale('fr'),
              const Locale('en')
            ].map(
              (Locale l) => ListTile(
                title: Text(_localeName(l.languageCode)),
                trailing: l.languageCode == current.languageCode
                    ? const Icon(LucideIcons.check, color: AppColors.primary)
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(l),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (picked != null) {
      await ref.read(localeProvider.notifier).setLocale(picked);
    }
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppColors.charcoal),
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: AppColors.softGreen,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: AppColors.primary, size: 20),
      ),
      title: Text(title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700, height: 1.3)),
      subtitle: Text(subtitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12.5, height: 1.35)),
      trailing: const Icon(LucideIcons.chevronRight, color: AppColors.muted),
      onTap: onTap,
    );
  }
}

/// Addresses CRUD (account area).
class AddressesScreen extends ConsumerWidget {
  const AddressesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<List<Address>> async = ref.watch(addressesProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('my_addresses'))),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(LucideIcons.mapPinPlus),
        label: Text(l10n.t('add_address')),
        onPressed: () => _editAddress(context, ref, l10n),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => ErrorState(
          message: error is ApiFailure
              ? error.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
          onRetry: () => ref.invalidate(addressesProvider),
        ),
        data: (List<Address> addresses) {
          if (addresses.isEmpty) {
            return EmptyState(
              icon: LucideIcons.mapPin,
              title: l10n.t('no_address_body'),
              body: l10n.t('add_address'),
              actionLabel: l10n.t('add_address'),
              onAction: () => _editAddress(context, ref, l10n),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: addresses.length,
            separatorBuilder: (BuildContext context, int index) =>
                const SizedBox(height: 10),
            itemBuilder: (BuildContext context, int index) {
              final Address a = addresses[index];
              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading:
                      const Icon(LucideIcons.house, color: AppColors.primary),
                  title: Text(
                    a.label.isNotEmpty ? a.label : a.fullName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                      '${a.fullName} · ${a.phone}\n${a.summary}${a.line2.isNotEmpty ? '\n${a.line2}' : ''}${a.lat != null && a.lng != null ? '\n${a.lat!.toStringAsFixed(4)}, ${a.lng!.toStringAsFixed(4)}' : ''}'),
                  isThreeLine: true,
                  trailing: Wrap(
                    spacing: 4,
                    children: <Widget>[
                      IconButton(
                        tooltip: l10n.t('edit'),
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: () =>
                            _editAddress(context, ref, l10n, initial: a),
                      ),
                      IconButton(
                        tooltip: l10n.t('delete'),
                        icon: const Icon(LucideIcons.trash2, size: 20),
                        onPressed: () => _deleteAddress(context, ref, l10n, a),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _editAddress(
      BuildContext context, WidgetRef ref, AppLocalizations l10n,
      {Address? initial}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                initial == null
                    ? l10n.t('add_address')
                    : l10n.t('edit_address'),
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              AddressEditorForm(
                initial: initial,
                saveLabel:
                    initial == null ? l10n.t('add_address') : l10n.t('save'),
                onSave: (Address address) async {
                  try {
                    if (initial == null) {
                      await ref
                          .read(userRepositoryProvider)
                          .createAddress(address);
                    } else {
                      await ref
                          .read(userRepositoryProvider)
                          .updateAddress(address);
                    }
                    ref.invalidate(addressesProvider);
                    if (sheetContext.mounted) {
                      Navigator.of(sheetContext).pop();
                    }
                  } catch (e) {
                    if (sheetContext.mounted) {
                      showAppSnack(
                        sheetContext,
                        e is ApiFailure
                            ? e.friendlyMessage(l10n)
                            : l10n.t('something_went_wrong'),
                      );
                    }
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteAddress(BuildContext context, WidgetRef ref,
      AppLocalizations l10n, Address address) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.t('delete')),
        content: Text(address.summary),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: Text(l10n.t('delete')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(userRepositoryProvider).deleteAddress(address.id);
      ref.invalidate(addressesProvider);
      if (context.mounted) showAppSnack(context, l10n.t('done'));
    } catch (e) {
      if (context.mounted) {
        showAppSnack(
          context,
          e is ApiFailure
              ? e.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
        );
      }
    }
  }
}

/// Price & stock alerts list.
class AlertsScreen extends ConsumerWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<List<ProductAlert>> async = ref.watch(alertsProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('alerts'))),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => ErrorState(
          message: error is ApiFailure
              ? error.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
          onRetry: () => ref.invalidate(alertsProvider),
        ),
        data: (List<ProductAlert> alerts) {
          if (alerts.isEmpty) {
            return EmptyState(
              icon: LucideIcons.bell,
              title: l10n.t('no_alerts_title'),
              body: l10n.t('no_alerts_body'),
              actionLabel: l10n.t('explore_products'),
              onAction: () => context.push('/explore'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            itemCount: alerts.length,
            separatorBuilder: (BuildContext context, int index) =>
                const SizedBox(height: 10),
            itemBuilder: (BuildContext context, int index) {
              final ProductAlert alert = alerts[index];
              final Product? p = alert.product;
              final bool isPrice = alert.type == 'price';
              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: p != null && p.imageUrl.isNotEmpty
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: AppNetworkImage(
                              url: p.imageUrl,
                              width: 48,
                              height: 48,
                              cacheWidth: 300,
                              fallbackLabel: p.name),
                        )
                      : Container(
                          width: 48,
                          height: 48,
                          decoration: const BoxDecoration(
                            color: AppColors.softGreen,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            isPrice
                                ? LucideIcons.bellRing
                                : LucideIcons.package,
                            color: AppColors.primary,
                          ),
                        ),
                  title: Text(
                    p?.name ??
                        (isPrice
                            ? l10n.t('price_alert')
                            : l10n.t('stock_alert')),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    isPrice
                        ? '${l10n.t('target_price')}: ${formatMoneyMinor(alert.targetPriceMinor, l10n.languageCode)}'
                        : l10n.t('stock_alert'),
                  ),
                  trailing: IconButton(
                    tooltip: l10n.t('delete'),
                    icon: const Icon(LucideIcons.trash2),
                    onPressed: () async {
                      try {
                        await ref
                            .read(userRepositoryProvider)
                            .deleteAlert(alert.id);
                        ref.invalidate(alertsProvider);
                        if (context.mounted) {
                          showAppSnack(context, l10n.t('alert_deleted'));
                        }
                      } catch (e) {
                        if (context.mounted) {
                          showAppSnack(
                            context,
                            e is ApiFailure
                                ? e.friendlyMessage(l10n)
                                : l10n.t('something_went_wrong'),
                          );
                        }
                      }
                    },
                  ),
                  onTap: p == null
                      ? null
                      : () => context.push('/product/${p.routeId}'),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Recently viewed products.
class RecentlyViewedScreen extends ConsumerWidget {
  const RecentlyViewedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final List<Product> items = ref.watch(recentProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('recently_viewed')),
        actions: <Widget>[
          if (items.isNotEmpty)
            IconButton(
              tooltip: l10n.t('clear_recently_viewed'),
              icon: const Icon(LucideIcons.trash2),
              onPressed: () => ref.read(recentProvider.notifier).clear(),
            ),
        ],
      ),
      body: items.isEmpty
          ? EmptyState(
              icon: LucideIcons.history,
              title: l10n.t('empty_title'),
              body: l10n.t('no_results_body'),
              actionLabel: l10n.t('explore_products'),
              onAction: () => context.go('/explore'),
            )
          : GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              gridDelegate: productGridDelegate(context, footer: false),
              itemCount: items.length,
              itemBuilder: (BuildContext context, int index) =>
                  ProductCard(product: items[index]),
            ),
    );
  }
}
