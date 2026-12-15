import 'package:lucide_icons_flutter/lucide_icons.dart';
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
            : const Icon(LucideIcons.image, color: AppColors.muted, size: 32),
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
  bool compareToggle = false,
}) {
  final double w = MediaQuery.sizeOf(context).width;
  final double cellW = ((w - 44) / 2).clamp(120, 1000);
  final double extent =
      cellW / 0.95 + (footer ? 182 : 122) + (compareToggle ? 28 : 0);
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 2,
    mainAxisSpacing: 16,
    crossAxisSpacing: 12,
    mainAxisExtent: extent,
  );
}

class _StarClipper extends CustomClipper<Rect> {
  const _StarClipper(this.fill);
  final double fill;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * fill, size.height);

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

class WaslLogo extends StatelessWidget {
  const WaslLogo({super.key, this.compact = false, this.iconOnly = false});

  final bool compact;
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    final bool arabic = Localizations.localeOf(context).languageCode == 'ar';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          width: compact ? 30 : 38,
          height: (compact ? 30 : 38) * 0.76,
          child: CustomPaint(painter: _WMarkPainter()),
        ),
        if (!iconOnly) ...<Widget>[
          const SizedBox(width: 8),
          Text(
            arabic ? 'وَصْل' : 'WASL',
            style: TextStyle(
              fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
              fontSize: compact ? 18 : 23,
              fontWeight: FontWeight.w800,
              letterSpacing: arabic ? 0 : 0.6,
              height: 1.1,
              color: VColors.ink,
            ),
          ),
        ],
      ],
    );
  }
}

class _WMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    double x(double v) => w * v / 34;
    double y(double v) => h * v / 26;
    final Path path = Path()
      ..moveTo(x(1), y(4))
      ..lineTo(x(8.5), y(4))
      ..lineTo(x(13), y(15))
      ..lineTo(x(17), y(6))
      ..lineTo(x(21), y(15))
      ..lineTo(x(25.5), y(4))
      ..lineTo(x(33), y(4))
      ..lineTo(x(24.5), y(22))
      ..lineTo(x(19.5), y(22))
      ..lineTo(x(17), y(13.5))
      ..lineTo(x(14.5), y(22))
      ..lineTo(x(9.5), y(22))
      ..close();
    canvas.drawPath(path, Paint()..color = VColors.primary);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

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
    final bool isFav =
        isFavouriteOverride ?? ref.watch(wishlistProvider).contains(product.id);
    final bool isCompared = isComparedOverride ??
        (showCompareToggle
            ? ref.watch(compareProvider).contains(product.id)
            : false);
    final int pct = product.hasDiscount ? product.discountPercent : 0;
    final String brand = product.brand.name.trim();

    return InkWell(
      onTap: onTap ?? () => context.push('/product/${product.routeId}'),
      borderRadius: BorderRadius.circular(VRadius.image),
      child: SizedBox(
        width: width,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool compact =
                constraints.maxWidth.isFinite && constraints.maxWidth < 160;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(VRadius.image),
                  child: AspectRatio(
                    aspectRatio: compact ? 1.12 : 0.95,
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        AppNetworkImage(
                          url: product.imageUrl,
                          width: double.infinity,
                          cacheWidth: 480,
                          fallbackLabel: product.name,
                        ),
                        PositionedDirectional(
                          top: 8,
                          end: 8,
                          child: Container(
                            width: 34,
                            height: 34,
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
                                  minWidth: 34, minHeight: 34),
                              icon: AnimatedScale(
                                scale: isFav ? 1.12 : 1.0,
                                duration: VMotion.fast,
                                curve: VMotion.curve,
                                child: Icon(
                                  isFav ? LucideIcons.heart : LucideIcons.heart,
                                  color: isFav ? VColors.clayDark : VColors.ink,
                                  size: 18,
                                ),
                              ),
                              onPressed: onFavouriteToggle ??
                                  () => ref
                                      .read(wishlistProvider.notifier)
                                      .toggle(product),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (!compact && brand.isNotEmpty) ...<Widget>[
                  Text(
                    brand.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      letterSpacing: 1.1,
                      fontWeight: FontWeight.w700,
                      color: VColors.clayDark,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 3),
                ],
                Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 12.5 : 13.5,
                    fontWeight: FontWeight.w600,
                    color: VColors.text,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 3),
                RatingView(
                  rating: product.rating,
                  count: product.ratingCount,
                ),
                if (showSeller && product.seller.name.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Row(
                    children: <Widget>[
                      const Icon(LucideIcons.store,
                          size: 13, color: VColors.muted),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          product.seller.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11.5,
                              height: 1.3,
                              color: VColors.muted),
                        ),
                      ),
                      if (product.seller.verified)
                        const Icon(LucideIcons.badgeCheck,
                            size: 13, color: VColors.ink),
                    ],
                  ),
                ],
                const SizedBox(height: 5),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: <Widget>[
                    Flexible(
                      child: PriceText(
                        minor: product.priceMinor,
                        oldMinor: product.oldPriceMinor,
                        style: TextStyle(
                          fontSize: compact ? 14 : 15.5,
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
                    if (pct > 0 && !compact) ...<Widget>[
                      const SizedBox(width: 6),
                      Text(
                        '-$pct%',
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.3,
                          fontWeight: FontWeight.w800,
                          color: VColors.clayDark,
                        ),
                      ),
                    ],
                  ],
                ),
                if (!product.inStock) ...<Widget>[
                  const SizedBox(height: 3),
                  Text(
                    l10n.t('out_of_stock'),
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      color: VColors.error,
                    ),
                  ),
                ] else if (product.stockDeclared &&
                    product.stock > 0 &&
                    product.stock <= 5) ...<Widget>[
                  const SizedBox(height: 3),
                  Text(
                    l10n.t('only_left', <String, String>{
                      'count': '${product.stock}',
                    }),
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      color: VColors.warningText,
                    ),
                  ),
                ],
                if (showCompareToggle) ...<Widget>[
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: onCompareToggle,
                    child: Row(
                      children: <Widget>[
                        Icon(
                          isCompared
                              ? LucideIcons.circleCheck
                              : LucideIcons.arrowLeftRight,
                          size: 16,
                          color: isCompared ? VColors.ink : VColors.muted,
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
                              color: isCompared ? VColors.ink : VColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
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
      padding: const EdgeInsetsDirectional.only(top: 26, bottom: 12),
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
            const SizedBox(height: 3),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Flexible(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    color: VColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(height: 1, color: VColors.border),
              ),
              if (actionLabel != null) ...<Widget>[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: onAction,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(48, 40),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: VColors.clayDark,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          actionLabel!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: VColors.clayDark,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(LucideIcons.arrowRight, size: 16),
                    ],
                  ),
                ),
              ],
            ],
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
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(LucideIcons.minus, size: 18),
            onPressed:
                enabled && quantity > 1 ? () => onChanged(quantity - 1) : null,
          ),
          SizedBox(
            width: 32,
            child: Text(
              '$quantity',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(LucideIcons.plus, size: 18),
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
