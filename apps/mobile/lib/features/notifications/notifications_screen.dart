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

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  IconData _iconFor(String type) {
    final String t = type.toLowerCase();
    if (t.contains('order') || t.contains('ship') || t.contains('track')) {
      return LucideIcons.truck;
    }
    if (t.contains('price')) return Icons.price_check_outlined;
    if (t.contains('stock')) return LucideIcons.package;
    if (t.contains('offer') || t.contains('promo')) {
      return Icons.local_offer_outlined;
    }
    return LucideIcons.bell;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<List<AppNotification>> async =
        ref.watch(notificationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('notifications')),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.t('notification_preferences'),
            icon: const Icon(LucideIcons.settings),
            onPressed: () => context.push('/notifications/preferences'),
          ),
          IconButton(
            tooltip: l10n.t('mark_all_read'),
            icon: const Icon(Icons.done_all),
            onPressed: () async {
              // No backend mark-all route: PATCH each unread item.
              final List<AppNotification> items =
                  ref.read(notificationsProvider).value ??
                      const <AppNotification>[];
              final repo = ref.read(userRepositoryProvider);
              for (final AppNotification n
                  in items.where((AppNotification n) => !n.isRead)) {
                try {
                  await repo.markRead(n.id);
                } catch (_) {
                  // Continue with the remaining notifications.
                }
              }
              ref.invalidate(notificationsProvider);
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(notificationsProvider);
          await ref
              .read(notificationsProvider.future)
              .catchError((Object _) => const <AppNotification>[]);
        },
        child: async.when(
          loading: () => ListView(
            padding: const EdgeInsets.all(16),
            children: const <Widget>[
              SkeletonBox(height: 76, radius: 16),
              SizedBox(height: 12),
              SkeletonBox(height: 76, radius: 16),
              SizedBox(height: 12),
              SkeletonBox(height: 76, radius: 16),
            ],
          ),
          error: (Object error, StackTrace _) => ErrorState(
            message: error is ApiFailure
                ? error.friendlyMessage(l10n)
                : l10n.t('something_went_wrong'),
            onRetry: () => ref.invalidate(notificationsProvider),
          ),
          data: (List<AppNotification> items) {
            if (items.isEmpty) {
              return EmptyState(
                icon: LucideIcons.bell,
                title: l10n.t('no_notifications_title'),
                body: l10n.t('no_notifications_body'),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: items.length,
              separatorBuilder: (BuildContext context, int index) =>
                  const SizedBox(height: 10),
              itemBuilder: (BuildContext context, int index) {
                final AppNotification n = items[index];
                return Card(
                  margin: EdgeInsets.zero,
                  color: n.isRead ? AppColors.surface : AppColors.softGreen,
                  child: InkWell(
                    onTap: () async {
                      if (!n.isRead) {
                        try {
                          await ref.read(userRepositoryProvider).markRead(n.id);
                          ref.invalidate(notificationsProvider);
                        } catch (_) {
                          // navigation still proceeds
                        }
                      }
                      if (!context.mounted) return;
                      if (n.conversationId.isNotEmpty) {
                        context.push('/messages/${n.conversationId}');
                      } else if (n.productId.isNotEmpty) {
                        context.push('/product/${n.productId}');
                      } else if (n.orderId.isNotEmpty) {
                        context.push('/order/${n.orderId}');
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Container(
                            width: 44,
                            height: 44,
                            decoration: const BoxDecoration(
                              color: AppColors.surface,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(_iconFor(n.type),
                                color: AppColors.primary, size: 21),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  n.title.isEmpty ? n.type : n.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700),
                                ),
                                if (n.body.isNotEmpty) ...<Widget>[
                                  const SizedBox(height: 3),
                                  Text(
                                    n.body,
                                    style: const TextStyle(
                                        color: AppColors.muted, height: 1.35),
                                  ),
                                ],
                                const SizedBox(height: 5),
                                Text(
                                  formatDate(n.createdAt, l10n.languageCode),
                                  style: const TextStyle(
                                      fontSize: 12, color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                          if (!n.isRead)
                            Container(
                              margin: const EdgeInsets.only(top: 6),
                              width: 9,
                              height: 9,
                              decoration: const BoxDecoration(
                                color: AppColors.accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class NotificationPreferencesScreen extends ConsumerStatefulWidget {
  const NotificationPreferencesScreen({super.key});

  @override
  ConsumerState<NotificationPreferencesScreen> createState() =>
      _NotificationPreferencesScreenState();
}

class _NotificationPreferencesScreenState
    extends ConsumerState<NotificationPreferencesScreen> {
  Map<String, bool> _prefs = <String, bool>{
    'orders': true,
    'offers': true,
    'price_alerts': true,
    'stock_alerts': true,
    'email': true,
    'push': true,
  };
  bool _loading = true;
  bool _saving = false;

  static const List<MapEntry<String, String>> _keys =
      <MapEntry<String, String>>[
    MapEntry<String, String>('orders', 'pref_orders'),
    MapEntry<String, String>('offers', 'pref_offers'),
    MapEntry<String, String>('price_alerts', 'pref_price_alerts'),
    MapEntry<String, String>('stock_alerts', 'pref_stock_alerts'),
    MapEntry<String, String>('email', 'pref_email'),
    MapEntry<String, String>('push', 'pref_push'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final Map<String, bool> prefs =
        await ref.read(userRepositoryProvider).getNotificationPreferences();
    if (!mounted) return;
    setState(() {
      _prefs = prefs;
      _loading = false;
    });
  }

  Future<void> _toggle(String key, bool value) async {
    final AppLocalizations l10n = context.l10n;
    setState(() {
      _prefs[key] = value;
      _saving = true;
    });
    try {
      await ref
          .read(userRepositoryProvider)
          .saveNotificationPreferences(_prefs);
    } catch (e) {
      if (mounted) {
        showAppSnack(
          context,
          e is ApiFailure
              ? e.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
        );
        setState(() => _prefs[key] = !value);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('notification_preferences'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                Card(
                  margin: EdgeInsets.zero,
                  child: Column(
                    children: _keys.map((MapEntry<String, String> entry) {
                      return SwitchListTile(
                        title: Text(l10n.t(entry.value)),
                        value: _prefs[entry.key] ?? true,
                        onChanged:
                            _saving ? null : (bool v) => _toggle(entry.key, v),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
    );
  }
}
