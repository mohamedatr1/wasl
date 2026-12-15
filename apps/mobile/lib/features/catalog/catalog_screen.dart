import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/design_system/tokens.dart';
import '../../core/errors/api_error.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/category_icon.dart';
import '../../core/widgets/common_widgets.dart';
import 'filter_sheet.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  late Future<ProductPage> _featuredFuture;

  @override
  void initState() {
    super.initState();
    _featuredFuture = ref
        .read(catalogRepositoryProvider)
        .getProducts(const ProductQuery(limit: 10));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<List<Category>> categories = ref.watch(categoriesProvider);
    final AsyncValue<List<Store>> stores = ref.watch(storesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('explore')),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.t('compare_title'),
            icon: const Icon(LucideIcons.arrowLeftRight),
            onPressed: () => context.push('/compare'),
          ),
          IconButton(
            tooltip: l10n.t('your_bag'),
            icon: const Icon(LucideIcons.shoppingBag),
            onPressed: () => context.push('/cart'),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: InkWell(
              onTap: () => context.push('/search'),
              borderRadius: BorderRadius.circular(28),
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: <Widget>[
                    const Icon(LucideIcons.search, color: AppColors.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        l10n.t('search_hint'),
                        style: const TextStyle(
                            color: AppColors.muted, fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(categoriesProvider);
          ref.invalidate(storesProvider);
          await ref
              .read(categoriesProvider.future)
              .catchError((Object _) => <Category>[]);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: <Widget>[
            SectionHeader(title: l10n.t('shop_by_category')),
            categories.when(
              loading: () => const ProductGridSkeleton(count: 4),
              error: (Object e, StackTrace _) => ErrorState(
                message: e is ApiFailure
                    ? e.friendlyMessage(l10n)
                    : l10n.t('something_went_wrong'),
                onRetry: () => ref.invalidate(categoriesProvider),
              ),
              data: (List<Category> cats) {
                if (cats.isEmpty) {
                  return EmptyState(
                    icon: Icons.category_outlined,
                    title: l10n.t('empty_title'),
                    body: l10n.t('no_results_body'),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      height: 150,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: cats.length > 3 ? 3 : cats.length,
                        separatorBuilder: (BuildContext context, int index) =>
                            const SizedBox(width: 12),
                        itemBuilder: (BuildContext context, int index) {
                          final Category c = cats[index];
                          return InkWell(
                            onTap: () => context.push(
                                '/category/${Uri.encodeComponent(c.id.isNotEmpty ? c.id : c.slug)}?name=${Uri.encodeQueryComponent(c.name)}'),
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              width: 236,
                              decoration: BoxDecoration(
                                color: VColors.surfaceAlt,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: VColors.border),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Stack(
                                fit: StackFit.expand,
                                children: <Widget>[
                                  if (c.imageUrl.isNotEmpty)
                                    AppNetworkImage(
                                      url: c.imageUrl,
                                      cacheWidth: 640,
                                      fallbackLabel: c.name,
                                    )
                                  else
                                    Center(
                                      child: CategoryIcon(
                                        slug: c.slug,
                                        name: c.name,
                                        iconSlug: c.icon,
                                        size: 44,
                                        color: VColors.primary,
                                      ),
                                    ),
                                  PositionedDirectional(
                                    bottom: 0,
                                    start: 0,
                                    end: 0,
                                    child: Container(
                                      padding: const EdgeInsets.fromLTRB(
                                          14, 24, 14, 12),
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: <Color>[
                                            Colors.transparent,
                                            Color(0xB3152238),
                                          ],
                                        ),
                                      ),
                                      child: Text(
                                        c.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          height: 1.3,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 18),
                    ...cats.map(
                      (Category c) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                          onTap: () => context.push(
                              '/category/${Uri.encodeComponent(c.id.isNotEmpty ? c.id : c.slug)}?name=${Uri.encodeQueryComponent(c.name)}'),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            decoration: BoxDecoration(
                              color: VColors.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: VColors.border),
                            ),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            child: Row(
                              children: <Widget>[
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: VColors.primaryLight,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Center(
                                    child: CategoryIcon(
                                      slug: c.slug,
                                      name: c.name,
                                      iconSlug: c.icon,
                                      size: 22,
                                      color: VColors.primary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        c.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                          color: VColors.text,
                                          height: 1.3,
                                        ),
                                      ),
                                      if (c.productCount > 0)
                                        Text(
                                          l10n.t(
                                              'products_count',
                                              <String, String>{
                                                'count': '${c.productCount}',
                                              }),
                                          maxLines: 1,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            height: 1.3,
                                            color: VColors.muted,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Transform.scale(
                                  scaleX: Directionality.of(context) ==
                                          TextDirection.rtl
                                      ? -1
                                      : 1,
                                  child: const Icon(
                                    LucideIcons.chevronRight,
                                    color: VColors.muted,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            stores.when(
              loading: () => const SizedBox.shrink(),
              error: (Object _, StackTrace __) => const SizedBox.shrink(),
              data: (List<Store> storeList) {
                if (storeList.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SectionHeader(title: l10n.t('stores')),
                    SizedBox(
                      height: 150,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: storeList.length,
                        separatorBuilder: (BuildContext context, int index) =>
                            const SizedBox(width: 12),
                        itemBuilder: (BuildContext context, int index) {
                          final Store s = storeList[index];
                          return InkWell(
                            onTap: () => context.push(
                                '/store/${Uri.encodeComponent(s.slug.isNotEmpty ? s.slug : s.id)}'),
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              width: 200,
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppColors.border),
                              ),
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Row(
                                    children: <Widget>[
                                      ClipOval(
                                        child: SizedBox(
                                          width: 44,
                                          height: 44,
                                          child: s.logoUrl.isNotEmpty
                                              ? AppNetworkImage(
                                                  url: s.logoUrl,
                                                  cacheWidth: 300,
                                                  fallbackLabel: s.name)
                                              : Container(
                                                  color: AppColors.softGreen,
                                                  child: const Icon(
                                                      LucideIcons.store,
                                                      color: AppColors.primary),
                                                ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          s.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                      if (s.verified)
                                        const Icon(LucideIcons.badgeCheck,
                                            size: 16, color: AppColors.primary),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  if (s.rating > 0)
                                    Row(
                                      children: <Widget>[
                                        RatingStars(rating: s.rating, size: 13),
                                        const SizedBox(width: 6),
                                        Text(
                                          '${s.rating.toStringAsFixed(1)}',
                                          style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600),
                                        ),
                                      ],
                                    ),
                                  const SizedBox(height: 4),
                                  Text(
                                    l10n.t('products_count', <String, String>{
                                      'count': '${s.productsCount}',
                                    }),
                                    style: const TextStyle(
                                        fontSize: 12, color: AppColors.muted),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
            SectionHeader(
              title: l10n.t('all_products'),
              actionLabel: l10n.t('see_all'),
              onAction: () => context.push('/products'),
            ),
            FutureBuilder<ProductPage>(
              future: _featuredFuture,
              builder:
                  (BuildContext context, AsyncSnapshot<ProductPage> snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const ProductGridSkeleton(count: 4);
                }
                if (snapshot.hasError || !snapshot.hasData) {
                  final Object? error = snapshot.error;
                  return ErrorState(
                    message: error is ApiFailure
                        ? error.friendlyMessage(l10n)
                        : l10n.t('something_went_wrong'),
                    onRetry: () {
                      setState(() {
                        _featuredFuture = ref
                            .read(catalogRepositoryProvider)
                            .getProducts(const ProductQuery(limit: 10));
                      });
                    },
                  );
                }
                final List<Product> items = snapshot.data!.items;
                if (items.isEmpty) {
                  return EmptyState(
                    icon: LucideIcons.package,
                    title: l10n.t('empty_title'),
                    body: l10n.t('no_results_body'),
                  );
                }
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: productGridDelegate(context, footer: false),
                  itemCount: items.length,
                  itemBuilder: (BuildContext context, int index) =>
                      ProductCard(product: items[index]),
                );
              },
            ),
          ],
        ),
      ),
      floatingActionButton: const CompareNowFab(showCompareToggle: true),
    );
  }
}

/// Floating "Compare now (n)" button, visible once 2+ products are picked.
class CompareNowFab extends ConsumerWidget {
  const CompareNowFab({super.key, this.showCompareToggle = false});

  final bool showCompareToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int count = ref.watch(compareProvider).items.length;
    if (count < 2) return const SizedBox.shrink();
    final AppLocalizations l10n = context.l10n;
    return FloatingActionButton.extended(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      icon: const Icon(LucideIcons.arrowLeftRight),
      label: Text('${l10n.t('compare_now')} ($count)'),
      onPressed: () => context.push('/compare'),
    );
  }
}

/// Paginated product listing used for categories and filtered queries
/// (skeleton / empty / error states + infinite scroll).
class CatalogProductsScreen extends ConsumerStatefulWidget {
  const CatalogProductsScreen({
    super.key,
    this.title,
    required this.initialQuery,
    this.seededItems,
  });

  final String? title;
  final ProductQuery initialQuery;

  /// Pre-loaded products (e.g. a home collection's products) shown
  /// without an initial fetch; filters/sort reload from the API.
  final List<Product>? seededItems;

  @override
  ConsumerState<CatalogProductsScreen> createState() =>
      _CatalogProductsScreenState();
}

class _CatalogProductsScreenState extends ConsumerState<CatalogProductsScreen> {
  late ProductQuery _query;
  final List<Product> _items = <Product>[];
  final ScrollController _scrollController = ScrollController();
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _total = 0;
  ApiFailure? _failure;

  @override
  void initState() {
    super.initState();
    _query = widget.initialQuery;
    _scrollController.addListener(_onScroll);
    if (widget.seededItems != null && widget.seededItems!.isNotEmpty) {
      _items.addAll(widget.seededItems!);
      _total = widget.seededItems!.length;
      _loading = false;
      _hasMore = false;
    } else {
      _load(reset: true);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final ScrollPosition pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 320 && _hasMore && !_loadingMore) {
      _load(reset: false);
    }
  }

  Future<void> _load({required bool reset}) async {
    if (!reset && _loadingMore) return;
    setState(() {
      if (reset) {
        _loading = true;
        _failure = null;
      } else {
        _loadingMore = true;
      }
    });
    try {
      final ProductQuery q = reset
          ? _query.copyWith(page: 1)
          : _query.copyWith(page: _query.page + 1);
      final ProductPage page =
          await ref.read(catalogRepositoryProvider).getProducts(q);
      if (!mounted) return;
      setState(() {
        _query = q;
        if (reset) _items.clear();
        _items.addAll(page.items);
        _total = page.total;
        _hasMore = page.hasMore && page.items.isNotEmpty;
        _loading = false;
        _loadingMore = false;
      });
    } on ApiFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _failure = e;
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  Future<void> _applyQuery(ProductQuery q) async {
    setState(() => _query = q.copyWith(page: 1));
    await _load(reset: true);
  }

  ProductQuery _patched({
    String? search,
    String? brandId,
    String? sort,
    bool clearPrices = false,
    bool clearRating = false,
    bool? inStock,
  }) {
    return ProductQuery(
      search: search ?? _query.search,
      categoryId: _query.categoryId,
      brandId: brandId ?? _query.brandId,
      sellerId: _query.sellerId,
      minPriceMinor: clearPrices ? null : _query.minPriceMinor,
      maxPriceMinor: clearPrices ? null : _query.maxPriceMinor,
      minRating: clearRating ? null : _query.minRating,
      inStock: inStock ?? _query.inStock,
      sort: sort ?? _query.sort,
      page: 1,
      limit: _query.limit,
    );
  }

  List<Widget> _activeChips(AppLocalizations l10n) {
    final List<BrandRef> brands =
        ref.watch(brandsProvider).value ?? const <BrandRef>[];
    String brandName(String id) {
      for (final BrandRef b in brands) {
        if (b.id == id) return b.name;
      }
      return id;
    }

    Widget chip(String label, VoidCallback onClear) {
      return Chip(
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        deleteIcon: const Icon(LucideIcons.x, size: 16),
        onDeleted: onClear,
        visualDensity: VisualDensity.compact,
      );
    }

    final List<Widget> chips = <Widget>[];
    if (_query.search.isNotEmpty) {
      chips.add(chip(_query.search, () => _applyQuery(_patched(search: ''))));
    }
    if (_query.brandId.isNotEmpty) {
      chips.add(chip(
          brandName(_query.brandId), () => _applyQuery(_patched(brandId: ''))));
    }
    if (_query.minPriceMinor != null || _query.maxPriceMinor != null) {
      final String lang = l10n.languageCode;
      final List<String> parts = <String>[
        if (_query.minPriceMinor != null)
          '≥ ${formatMoneyMinor(_query.minPriceMinor!, lang)}',
        if (_query.maxPriceMinor != null)
          '≤ ${formatMoneyMinor(_query.maxPriceMinor!, lang)}',
      ];
      chips.add(chip(
          parts.join(' '), () => _applyQuery(_patched(clearPrices: true))));
    }
    if (_query.minRating != null) {
      chips.add(chip('${_query.minRating!.round()}★+',
          () => _applyQuery(_patched(clearRating: true))));
    }
    if (_query.inStock) {
      chips.add(chip(l10n.t('in_stock_only'),
          () => _applyQuery(_patched(inStock: false))));
    }
    if (_query.sort.isNotEmpty) {
      chips.add(chip(
          sortLabel(l10n, _query.sort), () => _applyQuery(_patched(sort: ''))));
    }
    return chips;
  }

  Future<void> _openFilters() async {
    final ProductQuery? result = await FilterSheet.show(context, _query);
    if (result == null || !mounted) return;
    setState(() => _query = result);
    await _load(reset: true);
    if (mounted && _scrollController.hasClients) _scrollController.jumpTo(0);
  }

  Future<void> _openSort() async {
    final String? picked = await showSortPicker(context, _query.sort);
    if (picked == null || !mounted) return;
    setState(() => _query = _query.copyWith(sort: picked, page: 1));
    await _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final String title = (widget.title != null && widget.title!.isNotEmpty)
        ? widget.title!
        : (_query.search.isNotEmpty ? _query.search : l10n.t('all_products'));

    return Scaffold(
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.t('search'),
            icon: const Icon(LucideIcons.search),
            onPressed: () => context.push('/search'),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(_activeChips(l10n).isEmpty ? 52 : 98),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        _loading
                            ? '…'
                            : l10n.t('results_found',
                                <String, String>{'count': '$_total'}),
                        style:
                            const TextStyle(color: VColors.muted, fontSize: 13),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _openSort,
                      icon: const Icon(LucideIcons.arrowUpDown, size: 17),
                      label: Text(sortLabel(l10n, _query.sort),
                          style: const TextStyle(fontSize: 13)),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _openFilters,
                      icon: const Icon(LucideIcons.slidersHorizontal, size: 17),
                      label: Text(l10n.t('filter'),
                          style: const TextStyle(fontSize: 13)),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                    ),
                  ],
                ),
                if (_activeChips(l10n).isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _activeChips(l10n)
                          .map((Widget c) => Padding(
                                padding:
                                    const EdgeInsetsDirectional.only(end: 8),
                                child: c,
                              ))
                          .toList(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: _buildBody(l10n),
      ),
      floatingActionButton: const CompareNowFab(),
    );
  }

  Widget _buildBody(AppLocalizations l10n) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: ProductGridSkeleton(count: 6),
      );
    }
    if (_failure != null && _items.isEmpty) {
      return ErrorState(
        message: _failure!.friendlyMessage(l10n),
        onRetry: () => _load(reset: true),
      );
    }
    if (_items.isEmpty) {
      return EmptyState(
        icon: LucideIcons.searchX,
        title: l10n.t('no_results_title'),
        body: l10n.t('no_results_body'),
        actionLabel: l10n.t('clear_all'),
        onAction: () async {
          setState(() {
            _query = ProductQuery(
              search: widget.initialQuery.search,
              categoryId: widget.initialQuery.categoryId,
              page: 1,
            );
          });
          await _load(reset: true);
        },
      );
    }
    return GridView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      gridDelegate:
          productGridDelegate(context, footer: false, compareToggle: true),
      itemCount: _items.length + (_loadingMore ? 1 : 0),
      itemBuilder: (BuildContext context, int index) {
        if (index >= _items.length) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        return ProductCard(
          product: _items[index],
          showCompareToggle: true,
          onCompareToggle: () async {
            final Product p = _items[index];
            final bool ok = await ref.read(compareProvider.notifier).toggle(p);
            if (!mounted) return;
            if (!ok) showAppSnack(context, l10n.t('compare_full'));
          },
        );
      },
    );
  }
}
