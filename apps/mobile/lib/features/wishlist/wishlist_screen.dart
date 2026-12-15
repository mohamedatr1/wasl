import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

class WishlistScreen extends ConsumerWidget {
  const WishlistScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final WishlistState state = ref.watch(wishlistProvider);
    final bool loggedIn = ref.watch(authProvider).isLoggedIn;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('saved')),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.t('compare_title'),
            icon: const Icon(Icons.compare_arrows),
            onPressed: () => context.push('/compare'),
          ),
        ],
        bottom: loggedIn
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(36),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      l10n.t('not_signed_in_body'),
                      style: const TextStyle(
                          fontSize: 12.5, color: AppColors.muted),
                    ),
                  ),
                ),
              ),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(wishlistProvider.notifier).load(),
        child: _buildBody(context, ref, state, l10n),
      ),
    );
  }

  Widget _buildBody(BuildContext context, WidgetRef ref,
      WishlistState state, AppLocalizations l10n) {
    final Set<String> alertProductIds = <String>{
      for (final ProductAlert a
          in ref.watch(alertsProvider).valueOrNull ?? const <ProductAlert>[])
        if (a.product != null) a.product!.id,
    };
    if (state.loading && state.items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: ProductGridSkeleton(count: 4),
      );
    }
    if (state.failure != null && state.items.isEmpty) {
      return ErrorState(
        message: state.failure!.friendlyMessage(l10n),
        onRetry: () => ref.read(wishlistProvider.notifier).load(),
      );
    }
    if (state.items.isEmpty) {
      return EmptyState(
        icon: Icons.favorite_border,
        title: l10n.t('saved_empty_title'),
        body: l10n.t('saved_empty_body'),
        actionLabel: l10n.t('explore_products'),
        onAction: () => context.go('/explore'),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      gridDelegate: productGridDelegate(context, footer: true),
      itemCount: state.items.length,
      itemBuilder: (BuildContext context, int index) {
        final Product p = state.items[index];
        return Column(
          children: <Widget>[
            ProductCard(product: p, showSeller: true),
            if (alertProductIds.contains(p.id))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.notifications_active_outlined,
                        size: 14, color: AppColors.accent),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        l10n.t('alerts'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                            color: AppColors.accent),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: p.inStock
                        ? () async {
                            final bool ok = await ref
                                .read(cartProvider.notifier)
                                .addItem(p);
                            if (!context.mounted) return;
                            if (ok) {
                              showAppSnack(context, l10n.t('added_to_cart'));
                            } else {
                              final failure =
                                  ref.read(cartProvider).failure;
                              if (failure != null &&
                                  failure.isUnauthorized) {
                                await showLoginRequired(context);
                              } else if (context.mounted) {
                                showAppSnack(
                                    context,
                                    failure?.friendlyMessage(l10n) ??
                                        l10n.t('something_went_wrong'));
                              }
                            }
                          }
                        : null,
                    icon: const Icon(Icons.shopping_bag_outlined, size: 17),
                    label: Text(l10n.t('add_to_cart'),
                        style: const TextStyle(fontSize: 12.5)),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: l10n.t('remove'),
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () =>
                      ref.read(wishlistProvider.notifier).toggle(p),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
