import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/config/app_config.dart';
import '../../core/errors/api_error.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/category_icon.dart';
import '../../core/widgets/common_widgets.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final PageController _promoController = PageController();
  Timer? _promoTimer;
  int _promoPage = 0;

  @override
  void dispose() {
    _promoTimer?.cancel();
    _promoController.dispose();
    super.dispose();
  }

  void _startPromoTimer(int count) {
    _promoTimer?.cancel();
    if (count <= 1) return;
    _promoTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_promoController.hasClients) return;
      final int next = (_promoPage + 1) % count;
      _promoController.animateToPage(
        next,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    });
  }

  Future<void> _openLocationPicker() async {
    final AppLocalizations l10n = context.l10n;
    final String current = ref.read(wilayaProvider);
    final String? picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => SizedBox(
        height: MediaQuery.of(sheetContext).size.height * 0.75,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      l10n.t('select_wilaya'),
                      style: Theme.of(sheetContext).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(sheetContext).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: kWilayas.length,
                itemBuilder: (BuildContext context, int index) {
                  final String wilaya = kWilayas[index];
                  return ListTile(
                    leading: Icon(
                      wilaya == current
                          ? Icons.location_on
                          : Icons.location_on_outlined,
                      color: wilaya == current
                          ? AppColors.primary
                          : AppColors.muted,
                    ),
                    title: Text(wilaya),
                    trailing: wilaya == current
                        ? const Icon(Icons.check, color: AppColors.primary)
                        : null,
                    onTap: () => Navigator.of(sheetContext).pop(wilaya),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) {
      await ref.read(wilayaProvider.notifier).setWilaya(picked);
      if (mounted) showAppSnack(context, l10n.t('location_saved'));
    }
  }

  void _openPromotion(Promotion promo) {
    final String type = promo.linkType.toLowerCase();
    final String value = promo.linkValue;
    if (type.contains('categor')) {
      context.push('/category/${Uri.encodeComponent(value.isNotEmpty ? value : promo.id)}');
    } else if (type.contains('product')) {
      context.push('/product/${Uri.encodeComponent(value)}');
    } else if (type.contains('search')) {
      context.push('/products?search=${Uri.encodeQueryComponent(value)}');
    } else if (value.isNotEmpty) {
      context.push('/products?search=${Uri.encodeQueryComponent(value)}');
    } else {
      context.go('/explore');
    }
  }

  String? _offerCountdown(Product product, AppLocalizations l10n) {
    final String? raw = product.attributes['offer_ends_at'] ??
        product.attributes['ends_at'];
    if (raw == null) return null;
    final DateTime? end = DateTime.tryParse(raw);
    if (end == null) return null;
    final Duration diff = end.difference(DateTime.now());
    if (diff.isNegative) return null;
    final String time = diff.inDays > 0
        ? '${diff.inDays}d ${diff.inHours.remainder(24)}h'
        : '${diff.inHours}h ${diff.inMinutes.remainder(60)}m';
    return l10n.t('ends_in', <String, String>{'time': time});
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<HomeData> homeAsync = ref.watch(homeProvider);
    final String wilaya = ref.watch(wilayaProvider);
    final int cartCount = ref.watch(cartProvider).itemCount;
    final List<Product> recent = ref.watch(recentProvider);

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(homeProvider);
            await ref
                .read(homeProvider.future)
                .catchError((Object _) => const HomeData());
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: <Widget>[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: <Widget>[
                      const VorioLogo(compact: true),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: InkWell(
                            onTap: _openLocationPicker,
                            borderRadius: BorderRadius.circular(24),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 6),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  const Icon(Icons.location_on_outlined,
                                      size: 15, color: AppColors.primary),
                                  const SizedBox(width: 3),
                                  Flexible(
                                    child: Text(
                                      wilaya,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const Icon(Icons.keyboard_arrow_down,
                                      size: 15, color: AppColors.muted),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.t('notifications'),
                        icon: const Icon(Icons.notifications_outlined),
                        onPressed: () => context.push('/notifications'),
                      ),
                      IconButton(
                        tooltip: l10n.t('your_bag'),
                        icon: Badge(
                          isLabelVisible: cartCount > 0,
                          label: Text('$cartCount'),
                          backgroundColor: AppColors.accent,
                          child: const Icon(Icons.shopping_bag_outlined),
                        ),
                        onPressed: () => context.push('/cart'),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: InkWell(
                    onTap: () => context.push('/search'),
                    borderRadius: BorderRadius.circular(28),
                    child: Container(
                      height: 50,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: <Widget>[
                          const Icon(Icons.search, color: AppColors.muted),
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
              homeAsync.when(
                loading: () => const SliverPadding(
                  padding: EdgeInsets.all(16),
                  sliver: SliverToBoxAdapter(child: _HomeSkeleton()),
                ),
                error: (Object error, StackTrace _) => SliverFillRemaining(
                  hasScrollBody: false,
                  child: ErrorState(
                    message: error is ApiFailure
                        ? error.friendlyMessage(l10n)
                        : l10n.t('something_went_wrong'),
                    onRetry: () => ref.invalidate(homeProvider),
                  ),
                ),
                data: (HomeData home) {
                  _startPromoTimer(home.promotions.length);
                  return SliverList.list(
                    children: <Widget>[
                      _buildPromo(home),
                      if (home.categories.isNotEmpty)
                        _buildCategories(home.categories),
                      if (home.pickedForYou.isNotEmpty)
                        _buildPicked(home.pickedForYou),
                      if (home.limitedOffers.isNotEmpty)
                        _buildLimited(home.limitedOffers),
                      if (home.trending.isNotEmpty)
                        _buildTrending(home.trending),
                      if (home.collections.isNotEmpty)
                        _buildCollections(home.collections),
                      if (home.stores.isNotEmpty) _buildStores(home.stores),
                      if (recent.isNotEmpty) _buildRecent(recent),
                      const SizedBox(height: 32),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPromo(HomeData home) {
    final AppLocalizations l10n = context.l10n;
    final List<Promotion> promos = home.promotions;
    // Fallback hero built from backend hero fields / localized copy.
    final Widget fallback = _promoCard(
      title: home.heroTitle.isNotEmpty
          ? home.heroTitle
          : l10n.t('onboarding_title_1'),
      subtitle: home.heroSubtitle.isNotEmpty
          ? home.heroSubtitle
          : l10n.t('tagline_sub'),
      imageUrl: '',
      onTap: () => context.go('/explore'),
      l10n: l10n,
    );
    if (promos.isEmpty) {
      return Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), child: fallback);
    }
    return Column(
      children: <Widget>[
        SizedBox(
          height: 176,
          child: PageView.builder(
            controller: _promoController,
            itemCount: promos.length,
            onPageChanged: (int i) => setState(() => _promoPage = i),
            itemBuilder: (BuildContext context, int index) {
              final Promotion p = promos[index];
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: _promoCard(
                  title: p.title,
                  subtitle: p.subtitle,
                  imageUrl: p.imageUrl,
                  onTap: () => _openPromotion(p),
                  l10n: l10n,
                ),
              );
            },
          ),
        ),
        if (promos.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List<Widget>.generate(promos.length, (int i) {
                final bool active = i == _promoPage;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 18 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: active ? AppColors.primary : AppColors.border,
                    borderRadius: BorderRadius.circular(8),
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }

  Widget _promoCard({
    required String title,
    required String subtitle,
    required String imageUrl,
    required VoidCallback onTap,
    required AppLocalizations l10n,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            colors: <Color>[AppColors.primary, AppColors.primaryDark],
            begin: AlignmentDirectional.centerStart,
            end: AlignmentDirectional.centerEnd,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 8, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 6),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12.5),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Flexible(
                              child: Text(
                                l10n.t('explore_products'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.arrow_forward,
                                size: 14, color: Colors.white),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (imageUrl.isNotEmpty)
                SizedBox(
                  width: 130,
                  child: AppNetworkImage(
                      url: imageUrl,
                      height: 176,
                      cacheWidth: 600,
                      fallbackLabel: title),
                )
              else
                const SizedBox(width: 60),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCategories(List<Category> categories) {
    final AppLocalizations l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: SectionHeader(title: l10n.t('categories')),
        ),
        SizedBox(
          height: 104,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: categories.length,
            separatorBuilder: (BuildContext context, int index) =>
                const SizedBox(width: 14),
            itemBuilder: (BuildContext context, int index) {
              final Category c = categories[index];
              return InkWell(
                onTap: () => context.push(
                    '/category/${Uri.encodeComponent(c.id.isNotEmpty ? c.id : c.slug)}?name=${Uri.encodeQueryComponent(c.name)}'),
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  width: 78,
                  child: Column(
                    children: <Widget>[
                      Container(
                        width: 62,
                        height: 62,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppColors.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: c.imageUrl.isNotEmpty
                            ? AppNetworkImage(
                                url: c.imageUrl,
                                cacheWidth: 200,
                                fallbackLabel: c.name,
                              )
                            : Center(
                                child: CategoryIcon(
                                  slug: c.slug,
                                  name: c.name,
                                  iconSlug: c.icon,
                                  size: 28,
                                ),
                              ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600),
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
  }

  Widget _buildPicked(List<Product> products) {
    final AppLocalizations l10n = context.l10n;
    final List<Product> shown = products.take(4).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionHeader(
            title: l10n.t('picked_for_you'),
            actionLabel: l10n.t('see_all'),
            onAction: () => context.go('/explore'),
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate:
                const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.68,
            ),
            itemCount: shown.length,
            itemBuilder: (BuildContext context, int index) =>
                ProductCard(product: shown[index]),
          ),
        ],
      ),
    );
  }

  Widget _horizontalProducts(
      String title, List<Product> products, {bool limited = false}) {
    final AppLocalizations l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SectionHeader(title: title),
        ),
        SizedBox(
          height: limited ? 292 : 278,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: products.length,
            separatorBuilder: (BuildContext context, int index) =>
                const SizedBox(width: 12),
            itemBuilder: (BuildContext context, int index) {
              final Product p = products[index];
              final String? countdown =
                  limited ? _offerCountdown(p, l10n) : null;
              return SizedBox(
                width: 168,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (countdown != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: <Widget>[
                            const Icon(Icons.timer_outlined,
                                size: 15, color: AppColors.accent),
                            const SizedBox(width: 4),
                            Text(
                              countdown,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ProductCard(product: p, width: 168),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildTrending(List<Product> products) =>
      _horizontalProducts(context.l10n.t('trending_now'), products);

  Widget _buildLimited(List<Product> products) =>
      _horizontalProducts(context.l10n.t('limited_offers'), products,
          limited: true);

  Widget _buildCollections(List<HomeCollection> collections) {
    final AppLocalizations l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SectionHeader(title: l10n.t('collections')),
        ),
        SizedBox(
          height: 128,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: collections.length,
            separatorBuilder: (BuildContext context, int index) =>
                const SizedBox(width: 12),
            itemBuilder: (BuildContext context, int index) {
              final HomeCollection col = collections[index];
              return InkWell(
                onTap: () {
                  if (col.products.isNotEmpty) {
                    context.push('/collection', extra: <String, dynamic>{
                      'title': col.title,
                      'products': col.products,
                    });
                  } else if (col.categoryId.isNotEmpty ||
                      col.categorySlug.isNotEmpty) {
                    context.push(
                        '/category/${Uri.encodeComponent(col.categoryId.isNotEmpty ? col.categoryId : col.categorySlug)}?name=${Uri.encodeQueryComponent(col.title)}');
                  } else if (col.query.isNotEmpty) {
                    context.push(
                        '/products?search=${Uri.encodeQueryComponent(col.query)}&title=${Uri.encodeQueryComponent(col.title)}');
                  } else {
                    context.go('/explore');
                  }
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  width: 220,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    color: AppColors.imageBackground,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      AppNetworkImage(
                          url: col.imageUrl,
                          cacheWidth: 800,
                          fallbackLabel: col.title),
                      PositionedDirectional(
                        bottom: 0,
                        start: 0,
                        end: 0,
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Colors.transparent,
                                Colors.black54,
                              ],
                            ),
                          ),
                          child: Text(
                            col.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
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
      ],
    );
  }

  Widget _buildStores(List<Store> stores) {
    final AppLocalizations l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SectionHeader(title: l10n.t('featured_stores')),
        ),
        SizedBox(
          height: 96,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: stores.length,
            separatorBuilder: (BuildContext context, int index) =>
                const SizedBox(width: 16),
            itemBuilder: (BuildContext context, int index) {
              final Store s = stores[index];
              return InkWell(
                onTap: () => context.push(
                    '/store/${Uri.encodeComponent(s.slug.isNotEmpty ? s.slug : s.id)}'),
                child: SizedBox(
                  width: 84,
                  child: Column(
                    children: <Widget>[
                      ClipOval(
                        child: SizedBox(
                          width: 58,
                          height: 58,
                          child: s.logoUrl.isNotEmpty
                              ? AppNetworkImage(
                                  url: s.logoUrl,
                                  cacheWidth: 300,
                                  fallbackLabel: s.name)
                              : Container(
                                  color: AppColors.softGreen,
                                  child: Center(
                                    child: Text(
                                      s.name.isNotEmpty
                                          ? s.name.characters.first
                                          : '?',
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        s.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600),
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
  }

  Widget _buildRecent(List<Product> recent) {
    final AppLocalizations l10n = context.l10n;
    return _horizontalProducts(l10n.t('recently_viewed'), recent);
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SkeletonBox(height: 176, radius: 16),
        SizedBox(height: 24),
        SkeletonBox(width: 160, height: 22),
        SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(child: SkeletonBox(height: 90, radius: 16)),
            SizedBox(width: 12),
            Expanded(child: SkeletonBox(height: 90, radius: 16)),
          ],
        ),
        SizedBox(height: 24),
        SkeletonBox(width: 180, height: 22),
        SizedBox(height: 12),
        ProductGridSkeleton(count: 4),
      ],
    );
  }
}
