import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../core/errors/api_error.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';
import '../reviews/review_section.dart';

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
    final String? token =
        await ref.read(tokenStorageProvider).accessToken();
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
        '${product.name} · ${formatMoneyMinor(product.priceMinor, l10n.languageCode)}\nVORIO /product/${product.routeId}';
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
    final TextEditingController ctrl = TextEditingController(
        text: '${(product.priceMinor ~/ 100)}');
    final int? target = await showDialog<int>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.t('set_price_alert')),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: l10n.t('target_price'),
            prefixIcon: const Icon(Icons.notifications_outlined),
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

    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.t('your_bag'),
            icon: Badge(
              isLabelVisible: ref.watch(cartProvider).itemCount > 0,
              label: Text('${ref.watch(cartProvider).itemCount}'),
              backgroundColor: AppColors.accent,
              child: const Icon(Icons.shopping_bag_outlined),
            ),
            onPressed: () => context.push('/cart'),
          ),
        ],
      ),
      body: productAsync.when(
        loading: () => const _ProductSkeleton(),
        error: (Object error, StackTrace _) => ErrorState(
          message: error is ApiFailure
              ? error.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
          onRetry: () => ref.invalidate(productDetailProvider(widget.productId)),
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
    final bool inStock =
        variant != null ? variant.inStock : product.inStock;
    final int stock = variant?.stock ?? product.stock;
    final List<String> images = <String>[
      if (variant != null && variant.imageUrl.isNotEmpty) variant.imageUrl,
      ...product.images.where((String u) => u.isNotEmpty),
    ];
    final String lang = l10n.languageCode;
    final String wilaya = ref.watch(wilayaProvider);
    final bool isFav = ref.watch(wishlistProvider).contains(product.id);
    final bool isCompared = ref.watch(compareProvider).contains(product.id);
    final bool isBestseller = product.badges
            .any((String b) => b.toLowerCase().contains('best')) ||
        product.soldCount >= 500;

    return Column(
      children: <Widget>[
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: <Widget>[
              // Gallery
              Card(
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: <Widget>[
                    SizedBox(
                      height: 320,
                      child: images.isEmpty
                          ? AppNetworkImage(
                              url: product.imageUrl,
                              height: 320,
                              cacheWidth: 1080,
                              fallbackLabel: product.name,
                            )
                          : PageView.builder(
                              controller: _galleryController,
                              itemCount: images.length,
                              onPageChanged: (int i) =>
                                  setState(() => _galleryIndex = i),
                              itemBuilder: (BuildContext context, int index) =>
                                  AppNetworkImage(
                                url: images[index],
                                height: 320,
                                cacheWidth: 1080,
                                fallbackLabel: product.name,
                              ),
                            ),
                    ),
                    if (isBestseller)
                      PositionedDirectional(
                        top: 12,
                        start: 12,
                        child: _chip(l10n.t('bestseller'), AppColors.softAmber,
                            AppColors.charcoal),
                      ),
                    if (oldPrice > price && oldPrice > 0)
                      PositionedDirectional(
                        top: 12,
                        end: 12,
                        child: _chip(
                            l10n.t('off', <String, String>{
                              'percent':
                                  '${((1 - price / oldPrice) * 100).round()}',
                            }),
                            AppColors.accent,
                            Colors.white),
                      ),
                    PositionedDirectional(
                      bottom: 12,
                      end: 12,
                      child: Row(
                        children: <Widget>[
                          IconButton.filledTonal(
                            tooltip: l10n.t('share'),
                            icon: const Icon(Icons.share_outlined, size: 20),
                            onPressed: () => _share(product),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: isFav
                                ? l10n.t('remove_from_saved')
                                : l10n.t('add_to_saved'),
                            icon: Icon(
                              isFav ? Icons.favorite : Icons.favorite_border,
                              color: isFav ? AppColors.accent : null,
                              size: 20,
                            ),
                            onPressed: () => _toggleFavourite(product),
                          ),
                        ],
                      ),
                    ),
                    if (images.length > 1)
                      PositionedDirectional(
                        bottom: 14,
                        start: 0,
                        end: 0,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List<Widget>.generate(images.length,
                              (int i) {
                            final bool active = i == _galleryIndex;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              width: active ? 16 : 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: active
                                    ? AppColors.primary
                                    : AppColors.border,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            );
                          }),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text(
                product.name,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontSize: 21, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: _scrollToReviews,
                child: Row(
                  children: <Widget>[
                    RatingStars(rating: product.rating, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      formatRating(product.rating),
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                    Text(
                      ' (${formatCompactCount(product.ratingCount)})'
                      ' · ${l10n.t('reviews')}',
                      style: const TextStyle(
                          color: AppColors.muted, fontSize: 13.5),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.circle,
                      size: 9,
                      color: inStock ? AppColors.success : AppColors.error,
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
                        fontWeight: FontWeight.w600,
                        color: inStock && !(stock > 0 && stock <= 5)
                            ? AppColors.success
                            : (inStock ? AppColors.accent : AppColors.error),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              PriceText(
                minor: price,
                oldMinor: oldPrice,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
                oldStyle: const TextStyle(
                  fontSize: 15,
                  color: AppColors.muted,
                  decoration: TextDecoration.lineThrough,
                ),
              ),
              const SizedBox(height: 16),
              // Variants
              ..._buildVariantOptions(product),
              if (product.variants.isNotEmpty) const SizedBox(height: 8),
              // Quantity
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
              const SizedBox(height: 16),
              // Seller card
              if (product.seller.name.isNotEmpty)
                Card(
                  margin: EdgeInsets.zero,
                  child: InkWell(
                    onTap: () {
                      final String slug = product.seller.slug.isNotEmpty
                          ? product.seller.slug
                          : product.seller.id;
                      if (slug.isNotEmpty) {
                        context.push(
                            '/store/${Uri.encodeComponent(slug)}');
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: <Widget>[
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: AppColors.softGreen,
                            child: product.seller.avatarUrl.isNotEmpty
                                ? ClipOval(
                                    child: AppNetworkImage(
                                        url: product.seller.avatarUrl,
                                        width: 40,
                                        height: 40,
                                        cacheWidth: 200,
                                        fallbackLabel: product.seller.name),
                                  )
                                : Text(
                                    product.seller.name.characters.first,
                                    style: const TextStyle(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w800,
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
                                            fontSize: 15),
                                      ),
                                    ),
                                    if (product.seller.verified) ...<Widget>[
                                      const SizedBox(width: 4),
                                      const Icon(Icons.verified,
                                          size: 16, color: AppColors.primary),
                                    ],
                                  ],
                                ),
                                if (product.seller.rating > 0)
                                  Text(
                                    '${formatRating(product.seller.rating)} ★',
                                    style: const TextStyle(
                                        fontSize: 12.5, color: AppColors.muted),
                                  ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right,
                              color: AppColors.muted),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              // Delivery estimate
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: <Widget>[
                      const Icon(Icons.local_shipping_outlined,
                          color: AppColors.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              l10n.t('delivery_estimate'),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                            Text(
                              _deliveryText(product, l10n, wilaya),
                              style: const TextStyle(
                                  color: AppColors.muted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // Alerts
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _priceAlert(product),
                      icon: const Icon(Icons.price_check_outlined, size: 18),
                      label: Text(l10n.t('price_alert')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: inStock ? null : () => _stockAlert(product),
                      icon: const Icon(Icons.notifications_outlined, size: 18),
                      label: Text(l10n.t('stock_alert')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              // Specs
              if (product.attributes.isNotEmpty) ...<Widget>[
                Text(
                  l10n.t('specifications'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 6),
                    child: Column(
                      children: product.attributes.entries
                          .map(
                            (MapEntry<String, String> e) => Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: <Widget>[
                                  Expanded(
                                    flex: 2,
                                    child: Text(
                                      e.key,
                                      style: const TextStyle(
                                          color: AppColors.muted,
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      e.value,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
              // Brand/category meta
              if (product.brand.name.isNotEmpty ||
                  product.category.name.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      if (product.brand.name.isNotEmpty)
                        _chip(product.brand.name, AppColors.softGreen,
                            AppColors.primary),
                      if (product.category.name.isNotEmpty)
                        _chip(product.category.name, AppColors.imageBackground,
                            AppColors.charcoal),
                    ],
                  ),
                ),
              // Reviews (anchor target)
              Container(
                key: _reviewsKey,
                child: ReviewSection(product: product),
              ),
              const SizedBox(height: 24),
              _RelatedProducts(product: product),
            ],
          ),
        ),
        // Sticky action bar
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: <Widget>[
                _roundAction(
                  icon: isFav ? Icons.favorite : Icons.favorite_border,
                  color: isFav ? AppColors.accent : AppColors.charcoal,
                  tooltip: isFav
                      ? l10n.t('remove_from_saved')
                      : l10n.t('add_to_saved'),
                  onPressed: () => _toggleFavourite(product),
                ),
                const SizedBox(width: 8),
                _roundAction(
                  icon: isCompared ? Icons.check_circle : Icons.compare_arrows,
                  color: isCompared ? AppColors.primary : AppColors.charcoal,
                  tooltip: isCompared
                      ? l10n.t('compare_remove')
                      : l10n.t('compare_add'),
                  onPressed: () => _toggleCompare(product),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: (!inStock || _adding)
                        ? null
                        : () => _addToCart(product, variant),
                    icon: _adding
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.shopping_bag_outlined, size: 20),
                    label: Text(
                      '${l10n.t('add_to_cart')} · ${formatMoneyMinor(price, lang)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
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
      ),
      child: Text(
        label,
        style: TextStyle(
            color: fg, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _roundAction({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.border),
      ),
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon, color: color, size: 21),
        onPressed: onPressed,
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
                fontWeight: FontWeight.w700, fontSize: 14),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: values.map((String value) {
              final bool selected = _selection[name] == value;
              return ChoiceChip(
                label: Text(value),
                selected: selected,
                onSelected: (_) {
                  setState(() {
                    _selection[name] = value;
                    // Re-match a variant that satisfies the new selection.
                    final ProductVariant? match = _matchedVariant(product);
                    if (match != null &&
                        match.attributes.isNotEmpty &&
                        match.attributes.keys
                            .every((String k) => _selection[k] == match.attributes[k])) {
                      _selection =
                          Map<String, String>.from(match.attributes);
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
            return ChoiceChip(
              label: Text(v.name.isNotEmpty ? v.name : v.sku),
              selected: selected,
              onSelected: (_) =>
                  setState(() => _selection['__variant'] = v.id),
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
              height: 262,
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
