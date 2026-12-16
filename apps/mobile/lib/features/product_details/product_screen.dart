import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../core/design_system/components.dart';
import '../../core/design_system/tokens.dart';
import '../../core/errors/api_error.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';
import '../reviews/review_section.dart';
import '../messages/messages_screen.dart';

class ProductScreen extends ConsumerStatefulWidget {
  const ProductScreen({super.key, required this.productId});

  final String productId;

  @override
  ConsumerState<ProductScreen> createState() => _ProductScreenState();
}

class _ProductScreenState extends ConsumerState<ProductScreen> {
  final PageController _galleryController = PageController();
  final GlobalKey _reviewsKey = GlobalKey();
  int _galleryIndex = 0;
  int _quantity = 1;
  Map<String, String> _selection = <String, String>{};
  bool _selectionInitialized = false;
  bool _recentRecorded = false;
  bool _adding = false;

  ProductVariant? _matchedVariant(Product product) {
    if (product.variants.isEmpty) return null;
    for (final ProductVariant v in product.variants) {
      if (v.attributes.isEmpty) continue;
      bool matches = true;
      _selection.forEach((String key, String value) {
        if (v.attributes[key] != value) matches = false;
      });
      if (matches && _selection.isNotEmpty) return v;
    }
    // Variant-name-only products: selection stored under '__variant'.
    final String? chosen = _selection['__variant'];
    if (chosen != null) {
      for (final ProductVariant v in product.variants) {
        if (v.id == chosen) return v;
      }
    }
    return product.variants.firstWhere(
      (ProductVariant v) => v.isDefault,
      orElse: () => product.variants.first,
    );
  }

  void _initSelection(Product product) {
    if (_selectionInitialized) return;
    _selectionInitialized = true;
    if (product.variants.isEmpty) return;
    final ProductVariant first = product.variants.firstWhere(
      (ProductVariant v) => v.isDefault,
      orElse: () => product.variants.first,
    );
    if (first.attributes.isNotEmpty) {
      _selection = Map<String, String>.from(first.attributes);
    } else {
      _selection = <String, String>{'__variant': first.id};
    }
  }

  List<String> _attributeNames(Product product) {
    final List<String> names = <String>[];
    for (final ProductVariant v in product.variants) {
      for (final String key in v.attributes.keys) {
        if (!names.contains(key)) names.add(key);
      }
    }
    return names;
  }

  Future<bool> _requireLogin() async {
    final String? token = await ref.read(tokenStorageProvider).accessToken();
    if (token != null && token.isNotEmpty) return true;
    if (mounted) await showLoginRequired(context);
    return false;
  }

  Future<void> _addToCart(Product product, ProductVariant? variant) async {
    final AppLocalizations l10n = context.l10n;
    setState(() => _adding = true);
    final bool ok = await ref.read(cartProvider.notifier).addItem(
          product,
          variantId: variant?.id ?? '',
          quantity: _quantity,
        );
    if (!mounted) return;
    setState(() => _adding = false);
    if (ok) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(l10n.t('added_to_cart')),
            action: SnackBarAction(
              label: l10n.t('view_cart'),
              onPressed: () => context.push('/cart'),
            ),
          ),
        );
    } else {
      final ApiFailure? failure = ref.read(cartProvider).failure;
      if (failure != null && failure.isUnauthorized) {
        await showLoginRequired(context);
      } else {
        showAppSnack(
          context,
          failure != null
              ? failure.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
        );
      }
    }
  }

  Future<void> _share(Product product) async {
    final AppLocalizations l10n = context.l10n;
    final String text =
        '${product.name} · ${formatMoneyMinor(product.priceMinor, l10n.languageCode)}\nWASL /product/${product.routeId}';
    try {
      await Share.share(text, subject: product.name);
    } catch (_) {
      if (mounted) showAppSnack(context, l10n.t('link_copied'));
    }
  }

  Future<void> _toggleFavourite(Product product) async {
    await ref.read(wishlistProvider.notifier).toggle(product);
  }

  Future<void> _toggleCompare(Product product) async {
    final AppLocalizations l10n = context.l10n;
    final bool ok = await ref.read(compareProvider.notifier).toggle(product);
    if (!mounted) return;
    if (!ok) showAppSnack(context, l10n.t('compare_full'));
  }

  Future<void> _priceAlert(Product product) async {
    final AppLocalizations l10n = context.l10n;
    if (!(await _requireLogin())) return;
    if (!mounted) return;
    final TextEditingController ctrl =
        TextEditingController(text: '${(product.priceMinor ~/ 100)}');
    final int? target = await showDialog<int>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.t('set_price_alert')),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: l10n.t('target_price'),
            prefixIcon: const Icon(LucideIcons.bell),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(parsePriceToMinor(ctrl.text)),
            child: Text(l10n.t('confirm')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (target == null || target <= 0 || !mounted) return;
    try {
      await ref
          .read(userRepositoryProvider)
          .createPriceAlert(product.id, target);
      if (mounted) showAppSnack(context, l10n.t('alert_created'));
    } catch (e) {
      if (mounted) {
        showAppSnack(
          context,
          e is ApiFailure
              ? e.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
        );
      }
    }
  }

  Future<void> _stockAlert(Product product) async {
    final AppLocalizations l10n = context.l10n;
    if (!(await _requireLogin())) return;
    try {
      await ref.read(userRepositoryProvider).createStockAlert(product.id);
      if (mounted) showAppSnack(context, l10n.t('alert_created'));
    } catch (e) {
      if (mounted) {
        showAppSnack(
          context,
          e is ApiFailure
              ? e.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
        );
      }
    }
  }

  void _scrollToReviews() {
    final BuildContext? target = _reviewsKey.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
  }

  @override
  void dispose() {
    _galleryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<Product> productAsync =
        ref.watch(productDetailProvider(widget.productId));

    final int cartCount = ref.watch(cartProvider).itemCount;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: VColors.ink,
        leading: Padding(
          padding: const EdgeInsetsDirectional.only(start: 12, top: 8),
          child: Container(
            decoration: BoxDecoration(
              color: VColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: VColors.border),
            ),
            child: const BackButton(),
          ),
        ),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 16, top: 8),
            child: Container(
              decoration: BoxDecoration(
                color: VColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: VColors.border),
              ),
              child: IconButton(
                tooltip: l10n.t('your_bag'),
                icon: Badge(
                  isLabelVisible: cartCount > 0,
                  label: Text('$cartCount'),
                  backgroundColor: VColors.clay,
                  child: const Icon(LucideIcons.shoppingBag),
                ),
                onPressed: () => context.push('/cart'),
              ),
            ),
          ),
        ],
      ),
      body: productAsync.when(
        loading: () => const _ProductSkeleton(),
        error: (Object error, StackTrace _) => ErrorState(
          message: error is ApiFailure
              ? error.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
          onRetry: () =>
              ref.invalidate(productDetailProvider(widget.productId)),
        ),
        data: (Product product) {
          _initSelection(product);
          if (!_recentRecorded) {
            _recentRecorded = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              ref.read(recentProvider.notifier).add(product);
            });
          }
          return _buildBody(context, product, l10n);
        },
      ),
    );
  }

  Widget _buildBody(
      BuildContext context, Product product, AppLocalizations l10n) {
    final ProductVariant? variant = _matchedVariant(product);
    final int price = variant?.priceMinor ?? product.priceMinor;
    final int oldPrice = variant != null && variant.oldPriceMinor > 0
        ? variant.oldPriceMinor
        : product.oldPriceMinor;
    final bool inStock = variant != null ? variant.inStock : product.inStock;
    final int stock = variant?.stock ?? product.stock;
    final List<String> images = <String>[];
    void addImage(String u) {
      if (u.isNotEmpty && !images.contains(u)) images.add(u);
    }

    if (variant != null) addImage(variant.imageUrl);
    for (final String u in product.galleryImages(variant?.id ?? '')) {
      addImage(u);
    }
    final String lang = l10n.languageCode;
    final String wilaya = ref.watch(wilayaProvider);
    final bool isFav = ref.watch(wishlistProvider).contains(product.id);
    final bool isCompared = ref.watch(compareProvider).contains(product.id);
    final bool isBestseller =
        product.badges.any((String b) => b.toLowerCase().contains('best')) ||
            product.soldCount >= 500;

    return Column(
      children: <Widget>[
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 28),
            children: <Widget>[
              // Gallery (full-bleed)
              SizedBox(
                height: 400,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    if (images.isEmpty)
                      AppNetworkImage(
                        url: product.imageUrl,
                        height: 400,
                        cacheWidth: 1080,
                        fallbackLabel: product.name,
                      )
                    else
                      PageView.builder(
                        controller: _galleryController,
                        itemCount: images.length,
                        onPageChanged: (int i) =>
                            setState(() => _galleryIndex = i),
                        itemBuilder: (BuildContext context, int index) =>
                            AppNetworkImage(
                          url: images[index],
                          height: 400,
                          cacheWidth: 1080,
                          fallbackLabel: product.name,
                        ),
                      ),
                    if (isBestseller)
                      PositionedDirectional(
                        top: 16,
                        start: 16,
                        child: _chip(
                            l10n.t('bestseller'), VColors.ink, Colors.white),
                      ),
                    if (oldPrice > price && oldPrice > 0)
                      PositionedDirectional(
                        top: 16,
                        end: 16,
                        child: _chip(
                            l10n.t('off', <String, String>{
                              'percent':
                                  '${((1 - price / oldPrice) * 100).round()}',
                            }),
                            VColors.clay,
                            Colors.white),
                      ),
                    PositionedDirectional(
                      bottom: 16,
                      end: 16,
                      child: Row(
                        children: <Widget>[
                          _galleryAction(
                            icon: LucideIcons.maximize2,
                            tooltip: l10n.t('fullscreen'),
                            onPressed: () =>
                                _openFullscreen(context, images, _galleryIndex),
                          ),
                          const SizedBox(width: 8),
                          _galleryAction(
                            icon: LucideIcons.share2,
                            tooltip: l10n.t('share'),
                            onPressed: () => _share(product),
                          ),
                          const SizedBox(width: 8),
                          _galleryAction(
                            icon: isCompared
                                ? LucideIcons.circleCheck
                                : LucideIcons.arrowLeftRight,
                            color: isCompared ? VColors.ink : VColors.ink,
                            tooltip: isCompared
                                ? l10n.t('compare_remove')
                                : l10n.t('compare_add'),
                            onPressed: () => _toggleCompare(product),
                          ),
                          const SizedBox(width: 8),
                          _galleryAction(
                            icon: isFav ? LucideIcons.heart : LucideIcons.heart,
                            color: isFav ? VColors.clayDark : VColors.ink,
                            tooltip: isFav
                                ? l10n.t('remove_from_saved')
                                : l10n.t('add_to_saved'),
                            onPressed: () => _toggleFavourite(product),
                          ),
                        ],
                      ),
                    ),
                    if (images.length > 1)
                      PositionedDirectional(
                        bottom: 18,
                        start: 0,
                        end: 0,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children:
                              List<Widget>.generate(images.length, (int i) {
                            final bool active = i == _galleryIndex;
                            return AnimatedContainer(
                              duration: VMotion.fast,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              width: active ? 18 : 7,
                              height: 3,
                              decoration: BoxDecoration(
                                color: active
                                    ? Colors.white
                                    : Colors.white.withOpacity(0.45),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            );
                          }),
                        ),
                      ),
                  ],
                ),
              ),
              if (images.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                  child: SizedBox(
                    height: 54,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: images.length,
                      separatorBuilder: (BuildContext context, int index) =>
                          const SizedBox(width: 8),
                      itemBuilder: (BuildContext context, int index) {
                        final bool selected = index == _galleryIndex;
                        return InkWell(
                          onTap: () => _galleryController.animateToPage(
                            index,
                            duration: VMotion.base,
                            curve: VMotion.curve,
                          ),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color:
                                    selected ? VColors.primary : VColors.border,
                                width: selected ? 2 : 1,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: AppNetworkImage(
                              url: images[index],
                              width: 54,
                              height: 54,
                              cacheWidth: 200,
                              fallbackLabel: product.name,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (product.brand.name.isNotEmpty) ...<Widget>[
                      Text(
                        product.brand.name.toUpperCase(),
                        style: VType.kicker(Theme.of(context)
                                .textTheme
                                .bodyMedium!
                                .fontFamily ??
                            'Inter'),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(
                      product.name,
                      style:
                          Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                height: 1.25,
                              ),
                    ),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: _scrollToReviews,
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: RatingView(
                              rating: product.rating,
                              count: product.ratingCount,
                              size: 16,
                            ),
                          ),
                          Icon(
                            Icons.circle,
                            size: 9,
                            color: inStock ? VColors.success : VColors.error,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            !inStock
                                ? l10n.t('out_of_stock')
                                : (stock > 0 && stock <= 5
                                    ? l10n.t('only_left',
                                        <String, String>{'count': '$stock'})
                                    : l10n.t('in_stock')),
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                              color: !inStock
                                  ? VColors.error
                                  : (stock > 0 && stock <= 5
                                      ? VColors.warningText
                                      : VColors.success),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    PriceText(
                      minor: price,
                      oldMinor: oldPrice,
                      style: const TextStyle(
                        fontSize: 24,
                        height: 1.25,
                        fontWeight: FontWeight.w800,
                        color: VColors.ink,
                      ),
                      oldStyle: const TextStyle(
                        fontSize: 15,
                        height: 1.3,
                        color: VColors.muted,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                    if (oldPrice > price) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        l10n.t('you_save_amount', <String, String>{
                          'amount': formatMoneyMinor(oldPrice - price, lang),
                        }),
                        style: const TextStyle(
                          fontSize: 13.5,
                          height: 1.35,
                          fontWeight: FontWeight.w700,
                          color: VColors.clayDark,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    ..._buildVariantOptions(product),
                    Row(
                      children: <Widget>[
                        Text(
                          l10n.t('quantity'),
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                        const Spacer(),
                        QtyStepper(
                          quantity: _quantity,
                          enabled: inStock,
                          onChanged: (int v) => setState(() => _quantity = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Divider(height: 1),
                    if (product.seller.name.isNotEmpty)
                      InkWell(
                        onTap: () {
                          final String slug = product.seller.slug.isNotEmpty
                              ? product.seller.slug
                              : product.seller.id;
                          if (slug.isNotEmpty) {
                            context.push('/store/${Uri.encodeComponent(slug)}');
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Row(
                            children: <Widget>[
                              Container(
                                width: 44,
                                height: 44,
                                decoration: const BoxDecoration(
                                  color: VColors.mineralTint,
                                  shape: BoxShape.circle,
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: product.seller.avatarUrl.isNotEmpty
                                    ? AppNetworkImage(
                                        url: product.seller.avatarUrl,
                                        width: 44,
                                        height: 44,
                                        cacheWidth: 200,
                                        fallbackLabel: product.seller.name,
                                      )
                                    : Center(
                                        child: Text(
                                          product.seller.name.characters.first,
                                          style: const TextStyle(
                                            color: VColors.ink,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 16,
                                          ),
                                        ),
                                      ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Row(
                                      children: <Widget>[
                                        Flexible(
                                          child: Text(
                                            product.seller.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 15,
                                                height: 1.3),
                                          ),
                                        ),
                                        if (product
                                            .seller.verified) ...<Widget>[
                                          const SizedBox(width: 4),
                                          const Icon(LucideIcons.badgeCheck,
                                              size: 16, color: VColors.ink),
                                        ],
                                      ],
                                    ),
                                    if (product.seller.rating > 0)
                                      Text(
                                        '${formatRating(product.seller.rating)} ★ · ${l10n.t('visit_store')}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 12.5,
                                            height: 1.3,
                                            color: VColors.muted),
                                      ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: l10n.t('message_seller'),
                                icon: const Icon(LucideIcons.messageCircle,
                                    color: VColors.primary, size: 21),
                                onPressed: () => openConversationWith(
                                  context,
                                  ref,
                                  sellerId: product.seller.id.isNotEmpty
                                      ? product.seller.id
                                      : null,
                                  storeSlug: product.seller.slug.isNotEmpty
                                      ? product.seller.slug
                                      : null,
                                ),
                              ),
                              const Icon(
                                LucideIcons.chevronRight,
                                color: VColors.muted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: VColors.mineralTint,
                              borderRadius:
                                  BorderRadius.circular(VRadius.button),
                            ),
                            child: const Icon(LucideIcons.truck,
                                color: VColors.ink, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  l10n.t('delivery_estimate'),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      height: 1.3),
                                ),
                                Text(
                                  _deliveryText(product, l10n, wilaya),
                                  style: const TextStyle(
                                      color: VColors.muted,
                                      fontSize: 13,
                                      height: 1.35),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    const SizedBox(height: 14),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: VButton(
                            kind: VButtonKind.secondary,
                            small: true,
                            icon: Icons.price_check_outlined,
                            label: l10n.t('price_alert'),
                            onPressed: () => _priceAlert(product),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: VButton(
                            kind: VButtonKind.secondary,
                            small: true,
                            icon: LucideIcons.bell,
                            label: l10n.t('stock_alert'),
                            onPressed:
                                inStock ? null : () => _stockAlert(product),
                          ),
                        ),
                      ],
                    ),
                    if (product.attributes.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 26),
                      Text(
                        l10n.t('specifications'),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      ...product.attributes.entries.map(
                        (MapEntry<String, String> e) => Column(
                          children: <Widget>[
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Expanded(
                                    flex: 2,
                                    child: Text(
                                      e.key,
                                      style: const TextStyle(
                                          color: VColors.muted,
                                          fontSize: 13.5,
                                          height: 1.35,
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      e.value,
                                      style: const TextStyle(
                                          fontSize: 13.5,
                                          height: 1.35,
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Divider(height: 1),
                          ],
                        ),
                      ),
                    ],
                    if (product.brand.name.isNotEmpty ||
                        product.category.name.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            if (product.brand.name.isNotEmpty)
                              _chip(product.brand.name, VColors.mineralTint,
                                  VColors.ink),
                            if (product.category.name.isNotEmpty)
                              _chip(product.category.name, VColors.surface,
                                  VColors.text),
                          ],
                        ),
                      ),
                    const SizedBox(height: 26),
                    Container(
                      key: _reviewsKey,
                      child: ReviewSection(product: product),
                    ),
                    const SizedBox(height: 26),
                    _RelatedProducts(product: product),
                  ],
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            decoration: const BoxDecoration(
              color: VColors.surface,
              border: Border(top: BorderSide(color: VColors.border)),
            ),
            child: Row(
              children: <Widget>[
                VIconButton(
                  icon: isFav ? LucideIcons.heart : LucideIcons.heart,
                  color: isFav ? VColors.clayDark : VColors.ink,
                  tooltip: isFav
                      ? l10n.t('remove_from_saved')
                      : l10n.t('add_to_saved'),
                  onPressed: () => _toggleFavourite(product),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: VButton(
                    label:
                        '${l10n.t('add_to_cart')} · ${formatMoneyMinor(price, lang)}',
                    icon: LucideIcons.shoppingBag,
                    loading: _adding,
                    onPressed: (!inStock || _adding)
                        ? null
                        : () => _addToCart(product, variant),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _chip(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: VColors.border),
      ),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }

  String _deliveryText(Product product, AppLocalizations l10n, String wilaya) {
    if (product.deliveryEstimateText.isNotEmpty) {
      return product.deliveryEstimateText;
    }
    if (product.deliveryMinDays != null && product.deliveryMaxDays != null) {
      return '${l10n.t('deliver_to')} $wilaya · ${l10n.t('days_range', <String, String>{
            'min': '${product.deliveryMinDays}',
            'max': '${product.deliveryMaxDays}',
          })}';
    }
    return '${l10n.t('deliver_to')} $wilaya · ${l10n.t('delivery_at_checkout')}';
  }

  void _openFullscreen(BuildContext context, List<String> images, int initial) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black,
      builder: (BuildContext dialogContext) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          leading: const CloseButton(),
        ),
        body: PageView.builder(
          controller: PageController(initialPage: initial),
          itemCount: images.length,
          itemBuilder: (BuildContext context, int i) => InteractiveViewer(
            child: Center(
              child: AppNetworkImage(
                url: images[i],
                fit: BoxFit.contain,
                cacheWidth: 1400,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _galleryAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    Color color = VColors.ink,
  }) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: VColors.surface,
        shape: BoxShape.circle,
        border: Border.all(color: VColors.border),
      ),
      child: IconButton(
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        icon: Icon(icon, size: 19, color: color),
        onPressed: onPressed,
      ),
    );
  }

  Widget _variantChip({
    required String label,
    required bool selected,
    required bool available,
    required VoidCallback? onTap,
  }) {
    final Color bg = !available
        ? VColors.surfaceAlt
        : selected
            ? VColors.ink
            : VColors.surface;
    final Color fg = !available
        ? VColors.muted
        : selected
            ? Colors.white
            : VColors.text;
    return InkWell(
      onTap: available ? onTap : null,
      borderRadius: BorderRadius.circular(VRadius.button),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(VRadius.button),
          border: Border.all(
            color: selected && available ? VColors.ink : VColors.border,
            width: selected && available ? 1.4 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.3,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: fg,
            decoration:
                available ? TextDecoration.none : TextDecoration.lineThrough,
          ),
        ),
      ),
    );
  }

  bool _valueAvailable(Product product, String name, String value) {
    final Map<String, String> candidate = <String, String>{
      ..._selection,
      name: value,
    };
    for (final ProductVariant v in product.variants) {
      if (!v.isActive || v.stock <= 0) continue;
      bool matches = true;
      candidate.forEach((String k, String val) {
        if (v.attributes.containsKey(k) && v.attributes[k] != val) {
          matches = false;
        }
      });
      if (matches) return true;
    }
    return false;
  }

  List<Widget> _buildVariantOptions(Product product) {
    if (product.variants.isEmpty) return <Widget>[];
    final List<String> names = _attributeNames(product);
    final List<Widget> widgets = <Widget>[];
    if (names.isNotEmpty) {
      for (final String name in names) {
        final List<String> values = <String>[];
        for (final ProductVariant v in product.variants) {
          final String? value = v.attributes[name];
          if (value != null && !values.contains(value)) values.add(value);
        }
        widgets.addAll(<Widget>[
          Text(
            '$name:',
            style: const TextStyle(
                fontWeight: FontWeight.w700, fontSize: 14, height: 1.3),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: values.map((String value) {
              final bool selected = _selection[name] == value;
              final bool available = _valueAvailable(product, name, value);
              return _variantChip(
                label: value,
                selected: selected,
                available: available,
                onTap: () {
                  setState(() {
                    _selection[name] = value;
                    final ProductVariant? match = _matchedVariant(product);
                    if (match != null &&
                        match.attributes.isNotEmpty &&
                        match.attributes.keys.every((String k) =>
                            _selection[k] == match.attributes[k])) {
                      _selection = Map<String, String>.from(match.attributes);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
        ]);
      }
    } else {
      widgets.addAll(<Widget>[
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: product.variants.map((ProductVariant v) {
            final bool selected = _selection['__variant'] == v.id;
            return _variantChip(
              label: v.name.isNotEmpty ? v.name : v.sku,
              selected: selected,
              available: v.isActive && v.inStock,
              onTap: () => setState(() => _selection['__variant'] = v.id),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
      ]);
    }
    return widgets;
  }
}

class _RelatedProducts extends ConsumerWidget {
  const _RelatedProducts({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final String categoryId = product.category.id.isNotEmpty
        ? product.category.id
        : product.category.slug;
    if (categoryId.isEmpty) return const SizedBox.shrink();
    return FutureBuilder<ProductPage>(
      future: ref
          .read(catalogRepositoryProvider)
          .getProducts(ProductQuery(categoryId: categoryId, limit: 12)),
      builder: (BuildContext context, AsyncSnapshot<ProductPage> snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        final List<Product> related = snapshot.data!.items
            .where((Product p) => p.id != product.id)
            .take(10)
            .toList();
        if (related.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              l10n.t('related_products'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 304,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: related.length,
                separatorBuilder: (BuildContext context, int index) =>
                    const SizedBox(width: 12),
                itemBuilder: (BuildContext context, int index) =>
                    ProductCard(product: related[index], width: 165),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ProductSkeleton extends StatelessWidget {
  const _ProductSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const <Widget>[
        SkeletonBox(height: 320, radius: 16),
        SizedBox(height: 20),
        SkeletonBox(width: 220, height: 24),
        SizedBox(height: 10),
        SkeletonBox(width: 150, height: 16),
        SizedBox(height: 12),
        SkeletonBox(width: 130, height: 28),
        SizedBox(height: 20),
        SkeletonBox(height: 64, radius: 12),
        SizedBox(height: 12),
        SkeletonBox(height: 64, radius: 12),
      ],
    );
  }
}
