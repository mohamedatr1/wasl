import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../design_system/tokens.dart';
import '../localization/app_localizations.dart';
import '../models/market_models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// Network image with the warm product background and a graceful
/// fallback (product initial on soft bg — never a broken-image icon).
/// [cacheWidth] caps decode memory to the rendered slot size.
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.heroTag,
    this.cacheWidth,
    this.fallbackLabel = '',
  });

  final String url;
  final BoxFit fit;
  final double? width;
  final double? height;
  final String? heroTag;
  final int? cacheWidth;
  final String fallbackLabel;

  Widget _fallback() {
    final String label = fallbackLabel.trim();
    return Container(
      width: width,
      height: height,
      color: AppColors.imageBackground,
      child: Center(
        child: label.isNotEmpty
            ? Text(
                label.characters.first.toUpperCase(),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              )
            : const Icon(Icons.image_outlined,
                color: AppColors.muted, size: 32),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) return _fallback();
    Widget image = CachedNetworkImage(
      imageUrl: url,
      fit: fit,
      width: width,
      height: height,
      memCacheWidth: cacheWidth,
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (BuildContext context, String _) => Container(
        width: width,
        height: height,
        color: AppColors.imageBackground,
        child: const Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      errorWidget: (BuildContext context, String _, Object __) => _fallback(),
    );
    if (heroTag != null) image = Hero(tag: heroTag!, child: image);
    return image;
  }
}

class RatingStars extends StatelessWidget {
  const RatingStars({super.key, required this.rating, this.size = 14});

  final double rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List<Widget>.generate(5, (int i) {
        final double fill = (rating - i).clamp(0.0, 1.0);
        return Stack(
          children: <Widget>[
            Icon(Icons.star_outline, size: size, color: AppColors.amber),
            if (fill > 0)
              ClipRect(
                clipper: _StarClipper(fill),
                child: Icon(Icons.star, size: size, color: AppColors.amber),
              ),
          ],
        );
      }),
    );
  }
}

/// Rating presentation: with no reviews shows a muted localized
/// "No reviews yet" (never "0.0" with five empty stars); otherwise
/// stars + average + compact count.
class RatingView extends StatelessWidget {
  const RatingView({
    super.key,
    required this.rating,
    required this.count,
    this.size = 13,
  });

  final double rating;
  final int count;
  final double size;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    if (count <= 0) {
      return Text(
        l10n.t('no_reviews_yet'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 12,
          height: 1.3,
          color: VColors.muted,
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        RatingStars(rating: rating, size: size),
        const SizedBox(width: 4),
        Text(
          formatRating(rating),
          style: const TextStyle(
            fontSize: 12,
            height: 1.3,
            fontWeight: FontWeight.w700,
            color: VColors.text,
          ),
        ),
        Flexible(
          child: Text(
            ' (${formatCompactCount(count)})',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              height: 1.3,
              color: VColors.muted,
            ),
          ),
        ),
      ],
    );
  }
}

/// Responsive product-grid delegate. The aspect is derived from the
/// v2 card's intrinsic layout (4/5-ish image + fixed text block) so
/// cells neither overflow nor leave dead space — this replaces the old
/// fixed 0.68 aspect that clipped prices at common widths.
SliverGridDelegateWithFixedCrossAxisCount productGridDelegate(
  BuildContext context, {
  bool footer = false,
}) {
  final double w = MediaQuery.sizeOf(context).width;
  final double aspect =
      w < 360 ? (footer ? 0.49 : 0.58) : (footer ? 0.46 : 0.53);
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 2,
    mainAxisSpacing: 12,
    crossAxisSpacing: 12,
    childAspectRatio: aspect,
  );
}

class _StarClipper extends CustomClipper<Rect> {
  const _StarClipper(this.fill);
  final double fill;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * fill, size.height);

  @override
  bool shouldReclip(_StarClipper old) => old.fill != fill;
}

class PriceText extends StatelessWidget {
  const PriceText({
    super.key,
    required this.minor,
    this.oldMinor = 0,
    this.style,
    this.oldStyle,
  });

  final int minor;
  final int oldMinor;
  final TextStyle? style;
  final TextStyle? oldStyle;

  @override
  Widget build(BuildContext context) {
    final String lang = context.l10n.languageCode;
    final bool hasOld = oldMinor > minor && minor >= 0;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      children: <Widget>[
        Text(
          formatMoneyMinor(minor, lang),
          style: style ??
              const TextStyle(
                fontSize: 16,
                height: 1.3,
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
        ),
        if (hasOld)
          Text(
            formatMoneyMinor(oldMinor, lang),
            style: oldStyle ??
                const TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  color: AppColors.muted,
                  decoration: TextDecoration.lineThrough,
                ),
          ),
      ],
    );
  }
}

class VorioLogo extends StatelessWidget {
  const VorioLogo({super.key, this.compact = false, this.iconOnly = false});

  final bool compact;
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // Geometric "V" mark echoing the showcase identity.
        SizedBox(
          width: compact ? 26 : 32,
          height: compact ? 26 : 32,
          child: CustomPaint(painter: _VMarkPainter()),
        ),
        if (!iconOnly) ...<Widget>[
          const SizedBox(width: 8),
        RichText(
          text: TextSpan(
            style: TextStyle(
              fontSize: compact ? 17 : 22,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: VColors.ink,
            ),
            children: const <TextSpan>[
              TextSpan(text: 'VORIO'),
              TextSpan(
                text: '.',
                style: TextStyle(color: VColors.clay),
              ),
            ],
          ),
        ),
        ],
      ],
    );
  }
}

class _VMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Paint green = Paint()..color = AppColors.primary;
    final Paint terracotta = Paint()..color = AppColors.accent;
    final double w = size.width;
    final double h = size.height;
    final Path left = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.42, 0)
      ..lineTo(w * 0.62, h * 0.52)
      ..lineTo(w * 0.34, h)
      ..lineTo(0, h)
      ..close();
    final Path right = Path()
      ..moveTo(w * 0.42, 0)
      ..lineTo(w, 0)
      ..lineTo(w * 0.62, h * 0.52)
      ..lineTo(w * 0.66, h * 0.38)
      ..close();
    canvas.drawPath(left, green);
    canvas.drawPath(right, terracotta);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Showcase-style product card: image, favourite heart, name, amber rating,
/// green price, seller line and discount badge.
class ProductCard extends ConsumerWidget {
  const ProductCard({
    super.key,
    required this.product,
    this.onTap,
    this.onFavouriteToggle,
    this.isFavouriteOverride,
    this.showCompareToggle = false,
    this.isComparedOverride,
    this.onCompareToggle,
    this.width,
    this.showSeller = false,
  });

  final Product product;
  final VoidCallback? onTap;
  final VoidCallback? onFavouriteToggle;
  final bool? isFavouriteOverride;
  final bool showCompareToggle;
  final bool? isComparedOverride;
  final VoidCallback? onCompareToggle;
  final double? width;

  /// Seller line is noisy in discovery grids; enable in list contexts
  /// (wishlist) where seller identity helps the purchase decision.
  final bool showSeller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final bool isFav = isFavouriteOverride ??
        ref.watch(wishlistProvider).contains(product.id);
    final bool isCompared = isComparedOverride ??
        (showCompareToggle
            ? ref.watch(compareProvider).contains(product.id)
            : false);

    return SizedBox(
      width: width,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool compact = constraints.maxWidth.isFinite &&
              constraints.maxWidth < 160;
          return Card(
            clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap ??
              () => context.push('/product/${product.routeId}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Stack(
                children: <Widget>[
                  AspectRatio(
                    aspectRatio: compact ? 1.05 : 0.85,
                    child: AppNetworkImage(
                      url: product.imageUrl,
                      width: double.infinity,
                      cacheWidth: 400,
                      fallbackLabel: product.name,
                    ),
                  ),
                  if (product.hasDiscount)
                    PositionedDirectional(
                      top: 8,
                      start: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: VColors.clayTint,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          l10n.t('off', <String, String>{
                            'percent': '${product.discountPercent}',
                          }),
                          style: const TextStyle(
                            color: VColors.clayDark,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ),
                  PositionedDirectional(
                    top: 8,
                    end: 8,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: VColors.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: VColors.border),
                      ),
                      child: IconButton(
                        tooltip: isFav
                            ? l10n.t('remove_from_saved')
                            : l10n.t('add_to_saved'),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                            minWidth: 36, minHeight: 36),
                        icon: AnimatedScale(
                          scale: isFav ? 1.12 : 1.0,
                          duration: VMotion.fast,
                          curve: VMotion.curve,
                          child: Icon(
                            isFav ? Icons.favorite : Icons.favorite_border,
                            color: isFav
                                ? VColors.clayDark
                                : VColors.ink,
                            size: 19,
                          ),
                        ),
                        onPressed: onFavouriteToggle ??
                            () => ref
                                .read(wishlistProvider.notifier)
                                .toggle(product),
                      ),
                    ),
                  ),
                  if (!product.inStock)
                    PositionedDirectional(
                      bottom: 8,
                      start: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: VColors.ink.withOpacity(0.88),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          l10n.t('out_of_stock'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            height: 1.2,
                          ),
                        ),
                      ),
                    )
                  else if (product.stockDeclared &&
                      product.stock > 0 &&
                      product.stock <= 5)
                    PositionedDirectional(
                      bottom: 8,
                      start: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: VColors.clayTint,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          l10n.t('only_left', <String, String>{
                            'count': '${product.stock}',
                          }),
                          style: const TextStyle(
                            color: VColors.warningText,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                    compact ? 8 : 10, compact ? 6 : 8, compact ? 8 : 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 12.5 : 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.charcoal,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 4),
                    RatingView(
                      rating: product.rating,
                      count: product.ratingCount,
                    ),
                    if (showSeller && product.seller.name.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Row(
                        children: <Widget>[
                          const Icon(Icons.storefront_outlined,
                              size: 13, color: AppColors.muted),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              product.seller.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 11.5,
                                  height: 1.3,
                                  color: AppColors.muted),
                            ),
                          ),
                          if (product.seller.verified)
                            const Icon(Icons.verified,
                                size: 13, color: AppColors.primary),
                        ],
                      ),
                    ],
                    SizedBox(height: compact ? 3 : 6),
                    PriceText(
                      minor: product.priceMinor,
                      oldMinor: compact ? 0 : product.oldPriceMinor,
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.3,
                        fontWeight: FontWeight.w800,
                        color: VColors.ink,
                      ),
                    ),
                    if (showCompareToggle) ...<Widget>[
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: onCompareToggle,
                        child: Row(
                          children: <Widget>[
                            Icon(
                              isCompared
                                  ? Icons.check_circle
                                  : Icons.compare_arrows,
                              size: 16,
                              color: isCompared
                                  ? AppColors.primary
                                  : AppColors.muted,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                isCompared
                                    ? l10n.t('compare_remove')
                                    : l10n.t('compare_add'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isCompared
                                      ? AppColors.primary
                                      : AppColors.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
          );
        },
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.kicker,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? kicker;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 28, bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (kicker != null && kicker!.isNotEmpty) ...<Widget>[
                  Text(
                    kicker!.toUpperCase(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: VColors.clayDark,
                      letterSpacing: 1.4,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(48, 40),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Flexible(
                    child: Text(actionLabel!,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  const SizedBox(width: 2),
                  const Icon(Icons.arrow_forward,
                      size: 16),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 88,
              height: 88,
              decoration: const BoxDecoration(
                color: AppColors.softGreen,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 40, color: AppColors.primary),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, height: 1.4),
            ),
            if (actionLabel != null) ...<Widget>[
              const SizedBox(height: 20),
              FilledButton(
                onPressed: onAction,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  child: Text(actionLabel!),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    return EmptyState(
      icon: Icons.cloud_off_outlined,
      title: l10n.t('something_went_wrong'),
      body: message,
      actionLabel: onRetry == null ? null : l10n.t('try_again'),
      onAction: onRetry,
    );
  }
}

/// Simple pulsing skeleton block (no shimmer package needed).
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({super.key, this.width, this.height = 16, this.radius = 8});

  final double? width;
  final double height;
  final double radius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 0.85).animate(_controller),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: AppColors.border.withOpacity(0.7),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

class ProductGridSkeleton extends StatelessWidget {
  const ProductGridSkeleton({super.key, this.count = 6});

  final int count;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.55,
      ),
      itemCount: count,
      itemBuilder: (BuildContext context, int index) => const Card(
        child: Padding(
          padding: EdgeInsets.fromLTRB(10, 10, 10, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              AspectRatio(
                aspectRatio: 0.85,
                child: SkeletonBox(height: double.infinity, radius: 12),
              ),
              SizedBox(height: 12),
              SkeletonBox(height: 14),
              SizedBox(height: 6),
              SkeletonBox(width: 90, height: 13),
              SizedBox(height: 8),
              SkeletonBox(width: 70, height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class QtyStepper extends StatelessWidget {
  const QtyStepper({
    super.key,
    required this.quantity,
    required this.onChanged,
    this.enabled = true,
  });

  final int quantity;
  final ValueChanged<int> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(28),
        color: AppColors.surface,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          IconButton(
            constraints:
                const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.remove, size: 18),
            onPressed: enabled && quantity > 1
                ? () => onChanged(quantity - 1)
                : null,
          ),
          SizedBox(
            width: 32,
            child: Text(
              '$quantity',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            constraints:
                const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.add, size: 18),
            onPressed: enabled ? () => onChanged(quantity + 1) : null,
          ),
        ],
      ),
    );
  }
}

/// Shows the shared "sign in required" dialog and navigates to login.
Future<void> showLoginRequired(BuildContext context) {
  final AppLocalizations l10n = context.l10n;
  return showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: Text(l10n.t('login_to_continue')),
      content: Text(l10n.t('login_required_body')),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(l10n.t('cancel')),
        ),
        FilledButton(
          onPressed: () {
            Navigator.of(dialogContext).pop();
            context.push('/auth');
          },
          child: Text(l10n.t('go_to_login')),
        ),
      ],
    ),
  );
}

/// Snackbars + authed-action helper shared by feature screens.
void showAppSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

String orderStatusLabel(AppLocalizations l10n, String status) {
  final String key = 'status_${status.toLowerCase()}';
  final String label = l10n.t(key);
  return label == key ? l10n.t('status_unknown') : label;
}

Color orderStatusColor(String status) {
  switch (status.toLowerCase()) {
    case 'delivered':
      return VColors.success;
    case 'cancelled':
    case 'returned':
    case 'refunded':
      return VColors.error;
    case 'pending_payment':
    case 'pending':
      return VColors.warningText;
    case 'shipped':
    case 'out_for_delivery':
    case 'processing':
    case 'confirmed':
      return VColors.ink;
    default:
      return VColors.warningText;
  }
}
