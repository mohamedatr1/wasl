import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/config/app_config.dart';
import '../../core/design_system/components.dart';
import '../../core/design_system/tokens.dart';
import '../../core/errors/api_error.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/widgets/common_widgets.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final PageController _promoController = PageController();
  int _heroIndex = 0;

  @override
  void dispose() {
    _promoController.dispose();
    super.dispose();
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
                    icon: const Icon(LucideIcons.x),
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
                  final bool selected = wilaya == current;
                  return ListTile(
                    leading: Icon(
                      selected ? LucideIcons.mapPin : LucideIcons.mapPin,
                      color: selected ? VColors.ink : VColors.mineral,
                    ),
                    title: Text(wilaya),
                    trailing: selected
                        ? const Icon(LucideIcons.check, color: VColors.ink)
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
      context.push(
          '/category/${Uri.encodeComponent(value.isNotEmpty ? value : promo.id)}');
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
    final String? raw =
        product.attributes['offer_ends_at'] ?? product.attributes['ends_at'];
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
    final bool loggedIn = ref.watch(authProvider).isLoggedIn;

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
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: <Widget>[
                      WaslLogo(
                        compact: true,
                        iconOnly: MediaQuery.sizeOf(context).width < 360,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: InkWell(
                            onTap: _openLocationPicker,
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: VColors.surfaceAlt,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: VColors.border),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  const Icon(LucideIcons.mapPin,
                                      size: 15, color: VColors.primary),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      wilaya,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        height: 1.3,
                                        color: VColors.ink,
                                      ),
                                    ),
                                  ),
                                  const Icon(LucideIcons.chevronDown,
                                      size: 15, color: VColors.muted),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      VIconButton(
                        icon: LucideIcons.bell,
                        tooltip: l10n.t('notifications'),
                        onPressed: () => context.push('/notifications'),
                      ),
                      const SizedBox(width: 8),
                      Badge(
                        isLabelVisible: cartCount > 0,
                        label: Text('$cartCount'),
                        backgroundColor: VColors.clay,
                        child: VIconButton(
                          icon: LucideIcons.shoppingBag,
                          tooltip: l10n.t('your_bag'),
                          filled: true,
                          onPressed: () => context.push('/cart'),
                        ),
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
                    borderRadius: BorderRadius.circular(VRadius.input),
                    child: Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: VColors.surface,
                        borderRadius: BorderRadius.circular(VRadius.input),
                        border: Border.all(color: VColors.border),
                      ),
                      child: Row(
                        children: <Widget>[
                          const Icon(LucideIcons.search,
                              size: 20, color: VColors.mineral),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              l10n.t('search_hint'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: VColors.muted, fontSize: 14),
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
                  // Honest labeling: "picked for you" only when signed in
                  // (signals exist); anonymous shoppers get the trending
                  // velocity list under its real name.
                  final List<Product> picked =
                      loggedIn ? home.pickedForYou : home.trending;
                  final String pickedTitle = loggedIn
                      ? l10n.t('picked_for_you')
                      : l10n.t('trending_now');
                  final List<Product> limited = home.limitedOffers
                      .where((Product p) => p.hasDiscount)
                      .toList();
                  return SliverList.list(
                    children: <Widget>[
                      _buildHero(home),
                      if (home.categories.isNotEmpty)
                        _buildCategories(home.categories),
                      if (picked.isNotEmpty) _buildPicked(picked, pickedTitle),
                      if (limited.isNotEmpty) _buildLimited(limited),
                      if (home.collections.isNotEmpty)
                        _buildCollections(home.collections),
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

  Widget _buildHero(HomeData home) {
    final AppLocalizations l10n = context.l10n;
    final List<Promotion> promos = home.promotions;
    if (promos.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        child: SizedBox(
          height: 268,
          child: _heroCard(
            title: home.heroTitle.isNotEmpty
                ? home.heroTitle
                : l10n.t('onboarding_title_1'),
            subtitle: home.heroSubtitle.isNotEmpty
                ? home.heroSubtitle
                : l10n.t('tagline_sub'),
            imageUrl: '',
            onTap: () => context.go('/explore'),
            l10n: l10n,
          ),
        ),
      );
    }
    final int index = _heroIndex.clamp(0, promos.length - 1);
    return SizedBox(
      height: 268,
      child: Stack(
        children: <Widget>[
          PageView.builder(
            controller: _promoController,
            itemCount: promos.length,
            onPageChanged: (int i) => setState(() => _heroIndex = i),
            itemBuilder: (BuildContext context, int i) {
              final Promotion p = promos[i];
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: _heroCard(
                  title: p.title,
                  subtitle: p.subtitle,
                  imageUrl: p.imageUrl,
                  onTap: () => _openPromotion(p),
                  l10n: l10n,
                ),
              );
            },
          ),
          if (promos.length > 1)
            PositionedDirectional(
              bottom: 14,
              end: 20,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: List<Widget>.generate(promos.length, (int i) {
                  final bool active = i == index;
                  return GestureDetector(
                    onTap: () {
                      setState(() => _heroIndex = i);
                      _promoController.animateToPage(
                        i,
                        duration: VMotion.base,
                        curve: VMotion.curve,
                      );
                    },
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: Center(
                        child: AnimatedContainer(
                          duration: VMotion.fast,
                          width: active ? 18 : 6,
                          height: 4,
                          decoration: BoxDecoration(
                            color: active
                                ? VColors.clay
                                : Colors.white.withOpacity(0.55),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
        ],
      ),
    );
  }

  Widget _heroCard({
    required String title,
    required String subtitle,
    required String imageUrl,
    required VoidCallback onTap,
    required AppLocalizations l10n,
  }) {
    final bool rtl = Directionality.of(context) == TextDirection.rtl;
    final String sub = subtitle.trim();
    final bool chip = sub.isNotEmpty && sub.length <= 28;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: VColors.ink,
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (imageUrl.isNotEmpty)
              AppNetworkImage(
                url: imageUrl,
                cacheWidth: 1080,
                fallbackLabel: title,
              ),
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    Colors.transparent,
                    Color(0xE00F1F2A),
                  ],
                  stops: <double>[0.32, 1],
                ),
              ),
            ),
            if (chip)
              PositionedDirectional(
                top: 14,
                start: 14,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: VColors.surface.withOpacity(0.92),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    sub.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: VColors.ink,
                      fontSize: 10,
                      letterSpacing: 1.1,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                ),
              ),
            PositionedDirectional(
              bottom: 0,
              start: 0,
              end: 0,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        height: 1.18,
                      ),
                    ),
                    if (sub.isNotEmpty && !chip) ...<Widget>[
                      const SizedBox(height: 7),
                      Text(
                        sub,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 9),
                        decoration: BoxDecoration(
                          color: VColors.clay,
                          borderRadius: BorderRadius.circular(VRadius.button),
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
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              rtl
                                  ? LucideIcons.arrowLeft
                                  : LucideIcons.arrowRight,
                              size: 15,
                              color: Colors.white,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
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
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SectionHeader(title: l10n.t('shop_by_category')),
        ),
        SizedBox(
          height: 130,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: categories.length,
            separatorBuilder: (BuildContext context, int index) =>
                const SizedBox(width: 12),
            itemBuilder: (BuildContext context, int index) {
              final Category c = categories[index];
              return CategoryRailItem(
                category: c,
                onTap: () => context.push(
                    '/category/${Uri.encodeComponent(c.id.isNotEmpty ? c.id : c.slug)}?name=${Uri.encodeQueryComponent(c.name)}'),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPicked(List<Product> products, String title) {
    final AppLocalizations l10n = context.l10n;
    final List<Product> shown = products.take(4).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionHeader(
            title: title,
            actionLabel: l10n.t('see_all'),
            onAction: () => context.go('/explore'),
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: productGridDelegate(context),
            itemCount: shown.length,
            itemBuilder: (BuildContext context, int index) =>
                ProductCard(product: shown[index]),
          ),
        ],
      ),
    );
  }

  Widget _horizontalProducts(String title, List<Product> products,
      {bool limited = false}) {
    final AppLocalizations l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SectionHeader(title: title),
        ),
        SizedBox(
          height: limited ? 356 : 340,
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
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: <Widget>[
                            const Icon(LucideIcons.timer,
                                size: 15, color: VColors.warningText),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                countdown,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  height: 1.3,
                                  fontWeight: FontWeight.w700,
                                  color: VColors.warningText,
                                ),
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

  Widget _buildLimited(List<Product> products) {
    final AppLocalizations l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SectionHeader(
            title: l10n.t('limited_offers'),
            actionLabel: l10n.t('see_all'),
            onAction: () => context.go('/explore'),
          ),
        ),
        SizedBox(
          height: 134,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: products.length,
            separatorBuilder: (BuildContext context, int index) =>
                const SizedBox(width: 12),
            itemBuilder: (BuildContext context, int index) {
              final Product p = products[index];
              final String? countdown = _offerCountdown(p, l10n);
              final int pct = p.hasDiscount ? p.discountPercent : 0;
              return InkWell(
                onTap: () => context.push('/product/${p.routeId}'),
                borderRadius: BorderRadius.circular(VRadius.card),
                child: Container(
                  width: 288,
                  decoration: BoxDecoration(
                    color: VColors.surface,
                    borderRadius: BorderRadius.circular(VRadius.card),
                    border: Border.all(color: VColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Row(
                    children: <Widget>[
                      SizedBox(
                        width: 112,
                        child: AppNetworkImage(
                          url: p.imageUrl,
                          width: 112,
                          height: 134,
                          cacheWidth: 400,
                          fallbackLabel: p.name,
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              if (countdown != null)
                                Row(
                                  children: <Widget>[
                                    const Icon(LucideIcons.timer,
                                        size: 13, color: VColors.warningText),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        countdown,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          height: 1.3,
                                          fontWeight: FontWeight.w700,
                                          color: VColors.warningText,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              Text(
                                p.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: VColors.text,
                                  height: 1.3,
                                ),
                              ),
                              const Spacer(),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: <Widget>[
                                  Flexible(
                                    child: PriceText(
                                      minor: p.priceMinor,
                                      oldMinor: p.oldPriceMinor,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        height: 1.3,
                                        fontWeight: FontWeight.w800,
                                        color: VColors.ink,
                                      ),
                                      oldStyle: const TextStyle(
                                        fontSize: 12,
                                        height: 1.3,
                                        color: VColors.muted,
                                        decoration: TextDecoration.lineThrough,
                                      ),
                                    ),
                                  ),
                                  if (pct > 0) ...<Widget>[
                                    const SizedBox(width: 6),
                                    Text(
                                      '-$pct%',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        height: 1.3,
                                        fontWeight: FontWeight.w800,
                                        color: VColors.clayDark,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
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

  Widget _buildCollections(List<HomeCollection> collections) {
    final AppLocalizations l10n = context.l10n;
    final bool rtl = Directionality.of(context) == TextDirection.rtl;
    void open(HomeCollection col) {
      if (col.products.isNotEmpty) {
        context.push('/collection', extra: <String, dynamic>{
          'title': col.title,
          'products': col.products,
        });
      } else if (col.categoryId.isNotEmpty || col.categorySlug.isNotEmpty) {
        context.push(
            '/category/${Uri.encodeComponent(col.categoryId.isNotEmpty ? col.categoryId : col.categorySlug)}?name=${Uri.encodeQueryComponent(col.title)}');
      } else if (col.query.isNotEmpty) {
        context.push(
            '/products?search=${Uri.encodeQueryComponent(col.query)}&title=${Uri.encodeQueryComponent(col.title)}');
      } else {
        context.go('/explore');
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SectionHeader(title: l10n.t('collections')),
        ),
        ...collections.map((HomeCollection col) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: InkWell(
                onTap: () => open(col),
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  height: 164,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    color: VColors.surfaceAlt,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      AppNetworkImage(
                        url: col.imageUrl,
                        cacheWidth: 1080,
                        fallbackLabel: col.title,
                      ),
                      Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: <Color>[
                              Colors.transparent,
                              Color(0xB30F1F2A),
                            ],
                            stops: <double>[0.35, 1],
                          ),
                        ),
                      ),
                      PositionedDirectional(
                        bottom: 14,
                        start: 16,
                        end: 56,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              col.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              l10n.t('products_count', <String, String>{
                                'count': '${col.products.length}',
                              }),
                              maxLines: 1,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                      PositionedDirectional(
                        bottom: 14,
                        end: 14,
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: VColors.surface,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            rtl
                                ? LucideIcons.arrowLeft
                                : LucideIcons.arrowRight,
                            size: 17,
                            color: VColors.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )),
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
        SkeletonBox(height: 224, radius: 12),
        SizedBox(height: 24),
        SkeletonBox(width: 160, height: 22),
        SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(child: SkeletonBox(height: 90, radius: 12)),
            SizedBox(width: 12),
            Expanded(child: SkeletonBox(height: 90, radius: 12)),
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
