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
import '../catalog/filter_sheet.dart';
import '../messages/messages_screen.dart';

class StoreScreen extends ConsumerStatefulWidget {
  const StoreScreen({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends ConsumerState<StoreScreen> {
  String _sort = '';
  int _page = 1;
  final List<Product> _items = <Product>[];
  bool _loading = true;
  ApiFailure? _failure;
  int _total = 0;

  Store? _store;
  bool _followBusy = false;

  @override
  void initState() {
    super.initState();
    _loadStore();
  }

  Future<void> _loadStore() async {
    try {
      final Store store =
          await ref.read(catalogRepositoryProvider).getStore(widget.slug);
      if (!mounted) return;
      setState(() => _store = store);
      await _loadProducts(reset: true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failure = e is ApiFailure ? e : null;
      });
    }
  }

  Future<void> _loadProducts({required bool reset}) async {
    final Store? store = _store;
    if (store == null) return;
    if (reset) setState(() => _loading = true);
    try {
      final int page = reset ? 1 : _page + 1;
      final ProductPage result =
          await ref.read(catalogRepositoryProvider).getProducts(ProductQuery(
                sellerId: store.id,
                sort: _sort,
                page: page,
                limit: 24,
              ));
      if (!mounted) return;
      setState(() {
        _page = page;
        if (reset) _items.clear();
        _items.addAll(result.items);
        _total = result.total;
        _loading = false;
        _failure = null;
      });
    } on ApiFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failure = e;
      });
    }
  }

  Future<void> _openSort() async {
    final String? picked = await showSortPicker(context, _sort);
    if (picked == null || !mounted) return;
    setState(() => _sort = picked);
    await _loadProducts(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(_store?.name ?? l10n.t('stores')),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.t('message_store'),
            icon: const Icon(LucideIcons.messageCircle),
            onPressed: () =>
                openConversationWith(context, ref, storeSlug: widget.slug),
          ),
          IconButton(
            tooltip: l10n.t('your_bag'),
            icon: const Icon(LucideIcons.shoppingBag),
            onPressed: () => context.push('/cart'),
          ),
        ],
      ),
      body: _loading && _store == null
          ? const _StoreSkeleton()
          : _failure != null && _store == null
              ? ErrorState(
                  message: _failure!.friendlyMessage(l10n),
                  onRetry: _loadStore,
                )
              : _buildContent(l10n),
    );
  }

  Future<void> _toggleFollow() async {
    final Store? store = _store;
    if (store == null || _followBusy) return;
    setState(() => _followBusy = true);
    try {
      final Map<String, dynamic> r = store.isFollowing
          ? await ref.read(userRepositoryProvider).unfollowSeller(store.id)
          : await ref.read(userRepositoryProvider).followSeller(store.id);
      if (!mounted) return;
      ref.invalidate(followingProvider);
      setState(() {
        _store = Store(
          id: store.id,
          name: store.name,
          slug: store.slug,
          logoUrl: store.logoUrl,
          bannerUrl: store.bannerUrl,
          description: store.description,
          rating: store.rating,
          ratingCount: store.ratingCount,
          productsCount: store.productsCount,
          followersCount:
              (r['follower_count'] as num?)?.toInt() ?? store.followersCount,
          city: store.city,
          verified: store.verified,
          isFollowing: r['following'] == true,
        );
      });
    } catch (_) {
      if (!mounted) return;
      showAppSnack(context, context.l10n.t('something_went_wrong'));
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  Widget _buildContent(AppLocalizations l10n) {
    final Store store = _store!;
    return RefreshIndicator(
      onRefresh: () => _loadProducts(reset: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: <Widget>[
          // Banner
          if (store.bannerUrl.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AppNetworkImage(
                  url: store.bannerUrl,
                  height: 130,
                  cacheWidth: 1080,
                  fallbackLabel: store.name),
            ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _followBusy ? null : _toggleFollow,
                  icon: Icon(
                    _store!.isFollowing
                        ? LucideIcons.heartHandshake
                        : LucideIcons.heart,
                    size: 18,
                  ),
                  label: Text(
                    _store!.isFollowing
                        ? '${l10n.t('following')} · ${_store!.followersCount}'
                        : '${l10n.t('follow')} · ${_store!.followersCount}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => openConversationWith(context, ref,
                      storeSlug: widget.slug),
                  icon: const Icon(LucideIcons.messageCircle, size: 18),
                  label: Text(l10n.t('message_store')),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              ClipOval(
                child: SizedBox(
                  width: 62,
                  height: 62,
                  child: store.logoUrl.isNotEmpty
                      ? AppNetworkImage(
                          url: store.logoUrl,
                          cacheWidth: 300,
                          fallbackLabel: store.name)
                      : Container(
                          color: AppColors.softGreen,
                          child: Center(
                            child: Text(
                              store.name.isNotEmpty
                                  ? store.name.characters.first
                                  : '?',
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            store.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 19, fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (store.verified) ...<Widget>[
                          const SizedBox(width: 6),
                          const Icon(LucideIcons.badgeCheck,
                              size: 18, color: AppColors.primary),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 12,
                      children: <Widget>[
                        if (store.rating > 0)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              RatingStars(rating: store.rating, size: 14),
                              const SizedBox(width: 4),
                              Text(
                                '${formatRating(store.rating)} (${formatCompactCount(store.ratingCount)})',
                                style: const TextStyle(
                                    fontSize: 12.5, color: AppColors.muted),
                              ),
                            ],
                          ),
                        if (store.city.isNotEmpty)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              const Icon(LucideIcons.mapPin,
                                  size: 15, color: AppColors.muted),
                              const SizedBox(width: 3),
                              Text(
                                store.city,
                                style: const TextStyle(
                                    fontSize: 12.5, color: AppColors.muted),
                              ),
                            ],
                          ),
                        Text(
                          l10n.t('products_count', <String, String>{
                            'count': '${store.productsCount}',
                          }),
                          style: const TextStyle(
                              fontSize: 12.5, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (store.description.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              store.description,
              style: const TextStyle(color: AppColors.muted, height: 1.45),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l10n.t('products_from_store'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              OutlinedButton.icon(
                onPressed: _openSort,
                icon: const Icon(LucideIcons.arrowUpDown, size: 17),
                label: Text(sortLabel(l10n, _sort),
                    style: const TextStyle(fontSize: 13)),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            l10n.t('results_found', <String, String>{'count': '$_total'}),
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const ProductGridSkeleton(count: 4)
          else if (_failure != null && _items.isEmpty)
            ErrorState(
              message: _failure!.friendlyMessage(l10n),
              onRetry: () => _loadProducts(reset: true),
            )
          else if (_items.isEmpty)
            EmptyState(
              icon: LucideIcons.package,
              title: l10n.t('empty_title'),
              body: l10n.t('no_results_body'),
            )
          else ...<Widget>[
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: productGridDelegate(context, footer: false),
              itemCount: _items.length,
              itemBuilder: (BuildContext context, int index) =>
                  ProductCard(product: _items[index]),
            ),
            if (_items.length < _total)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: OutlinedButton(
                  onPressed: () => _loadProducts(reset: false),
                  child: Text(l10n.t('see_all')),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _StoreSkeleton extends StatelessWidget {
  const _StoreSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const <Widget>[
        SkeletonBox(height: 130, radius: 16),
        SizedBox(height: 20),
        Row(
          children: <Widget>[
            SkeletonBox(width: 62, height: 62, radius: 31),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SkeletonBox(width: 150, height: 20),
                  SizedBox(height: 8),
                  SkeletonBox(width: 110, height: 14),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: 24),
        ProductGridSkeleton(count: 4),
      ],
    );
  }
}
