import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../core/design_system/tokens.dart';
import '../../core/errors/api_error.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/widgets/common_widgets.dart';

/// Stores the customer follows (GET /me/follows), with unfollow + navigation.
class FollowingScreen extends ConsumerWidget {
  const FollowingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<List<FollowedStore>> async = ref.watch(followingProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('following_title'))),
      body: async.when(
        loading: () => const _FollowingSkeleton(),
        error: (Object e, StackTrace _) => ErrorState(
          message: e is ApiFailure
              ? e.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
          onRetry: () => ref.invalidate(followingProvider),
        ),
        data: (List<FollowedStore> stores) {
          if (stores.isEmpty) {
            return EmptyState(
              icon: LucideIcons.heartHandshake,
              title: l10n.t('following_title'),
              body: l10n.t('following_empty'),
              actionLabel: l10n.t('explore_products'),
              onAction: () => context.go('/explore'),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(followingProvider),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: stores.length,
              separatorBuilder: (BuildContext context, int index) =>
                  const SizedBox(height: 10),
              itemBuilder: (BuildContext context, int index) {
                final FollowedStore s = stores[index];
                return Material(
                  color: VColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: VColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () =>
                        context.push('/store/${Uri.encodeComponent(s.slug)}'),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: VColors.primaryLight,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: s.logoUrl.isNotEmpty
                                ? AppNetworkImage(
                                    url: s.logoUrl,
                                    width: 52,
                                    height: 52,
                                    cacheWidth: 240,
                                    fallbackLabel: s.storeName,
                                  )
                                : Center(
                                    child: Text(
                                      s.storeName.isNotEmpty
                                          ? s.storeName.characters.first
                                              .toUpperCase()
                                          : '?',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: VColors.primary,
                                          fontSize: 18),
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  s.storeName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                      color: VColors.ink),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  <String>[
                                    if (s.wilaya.isNotEmpty) s.wilaya,
                                    if (s.productCount > 0)
                                      l10n.t('products_count', <String, String>{
                                        'count': '${s.productCount}'
                                      }),
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: VColors.muted, fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton(
                            onPressed: () async {
                              try {
                                await ref
                                    .read(userRepositoryProvider)
                                    .unfollowSeller(s.id);
                                ref.invalidate(followingProvider);
                              } catch (_) {
                                if (context.mounted) {
                                  showAppSnack(
                                      context, l10n.t('something_went_wrong'));
                                }
                              }
                            },
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(96, 48),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              foregroundColor: VColors.muted,
                              side: const BorderSide(color: VColors.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: Text(l10n.t('unfollow'),
                                style: const TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _FollowingSkeleton extends StatelessWidget {
  const _FollowingSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const <Widget>[
        SkeletonBox(height: 76, radius: 14),
        SizedBox(height: 10),
        SkeletonBox(height: 76, radius: 14),
        SizedBox(height: 10),
        SkeletonBox(height: 76, radius: 14),
      ],
    );
  }
}
