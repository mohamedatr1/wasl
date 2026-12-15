import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/design_system/components.dart';
import '../../core/design_system/tokens.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  final TextEditingController _coupon = TextEditingController();
  bool _applyingCoupon = false;
  bool _clearing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(cartProvider.notifier).load();
    });
  }

  @override
  void dispose() {
    _coupon.dispose();
    super.dispose();
  }

  Future<void> _applyCoupon() async {
    final AppLocalizations l10n = context.l10n;
    final String code = _coupon.text.trim();
    if (code.isEmpty) return;
    setState(() => _applyingCoupon = true);
    final bool ok = await ref.read(cartProvider.notifier).applyCoupon(code);
    if (!mounted) return;
    setState(() => _applyingCoupon = false);
    showAppSnack(
        context, ok ? l10n.t('promo_applied') : l10n.t('promo_invalid'));
  }

  Future<void> _clearCart(List<CartItem> items) async {
    final AppLocalizations l10n = context.l10n;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.t('your_bag')),
        content: Text(l10n.t('clear')),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.t('confirm')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _clearing = true);
    final repo = ref.read(cartRepositoryProvider);
    for (final CartItem item in items.reversed.toList()) {
      try {
        await repo.removeItem(item.id);
      } catch (_) {
        // continue clearing the rest
      }
    }
    await ref.read(cartProvider.notifier).load();
    if (mounted) setState(() => _clearing = false);
  }

  Future<void> _goCheckout() async {
    final AppLocalizations l10n = context.l10n;
    final String? token = await ref.read(tokenStorageProvider).accessToken();
    if (!mounted) return;
    if (token == null || token.isEmpty) {
      await showDialog<void>(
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
      return;
    }
    context.push('/checkout');
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final CartState state = ref.watch(cartProvider);
    final Cart cart = state.cart;
    final CartTotals totals = cart.totals;
    final int subtotal = totals.subtotalMinor > 0
        ? totals.subtotalMinor
        : cart.computedSubtotalMinor;
    final int displayTotal = totals.totalMinor > 0
        ? totals.totalMinor
        : subtotal -
            totals.discountMinor +
            totals.shippingMinor +
            totals.taxMinor;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('your_bag')),
        actions: <Widget>[
          if (cart.items.isNotEmpty)
            IconButton(
              tooltip: l10n.t('clear'),
              icon: _clearing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(LucideIcons.trash2),
              onPressed: _clearing ? null : () => _clearCart(cart.items),
            ),
        ],
      ),
      body: cart.items.isEmpty && !state.loading
          ? EmptyState(
              icon: LucideIcons.shoppingBag,
              title: l10n.t('cart_empty_title'),
              body: l10n.t('cart_empty_body'),
              actionLabel: l10n.t('start_shopping'),
              onAction: () => context.go('/explore'),
            )
          : RefreshIndicator(
              onRefresh: () => ref.read(cartProvider.notifier).load(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: <Widget>[
                  if (state.loading)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 16),
                      child: LinearProgressIndicator(),
                    ),
                  if (state.failure != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        state.failure!.friendlyMessage(l10n),
                        style: const TextStyle(color: AppColors.error),
                      ),
                    ),
                  ...cart.groupedItems.map((CartGroup group) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        // Seller header (multi-seller grouping)
                        Padding(
                          padding: const EdgeInsets.only(top: 16, bottom: 10),
                          child: Row(
                            children: <Widget>[
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: VColors.primaryLight,
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: const Icon(LucideIcons.store,
                                    size: 19, color: VColors.primary),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  group.sellerName.isNotEmpty
                                      ? group.sellerName
                                      : l10n.t('seller'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                      color: VColors.ink),
                                ),
                              ),
                              Text(
                                formatMoneyMinor(
                                    group.subtotalMinor, l10n.languageCode),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                  color: VColors.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                        ...group.items.map(
                            (CartItem item) => _itemTile(context, item, l10n)),
                      ],
                    );
                  }),
                  const SizedBox(height: 20),
                  // Coupon
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: VColors.surfaceAlt,
                      borderRadius: BorderRadius.circular(VRadius.card),
                      border: Border.all(color: VColors.border),
                    ),
                    child: Row(
                      children: <Widget>[
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: VColors.clayTint,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(LucideIcons.percent,
                              color: VColors.clayDark, size: 19),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: totals.couponCode.isNotEmpty
                              ? Text(
                                  '${l10n.t('promo_code')}: ${totals.couponCode}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: VColors.ink),
                                )
                              : TextField(
                                  controller: _coupon,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  decoration: InputDecoration(
                                    hintText: l10n.t('promo_hint'),
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    filled: false,
                                    contentPadding: EdgeInsets.zero,
                                  ),
                                ),
                        ),
                        if (totals.couponCode.isEmpty)
                          TextButton(
                            onPressed: _applyingCoupon ? null : _applyCoupon,
                            style: TextButton.styleFrom(
                              foregroundColor: VColors.primary,
                              textStyle:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            child: _applyingCoupon
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : Text(l10n.t('apply')),
                          )
                        else
                          const Icon(LucideIcons.circleCheck,
                              color: VColors.success),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: VColors.surface,
                      borderRadius: BorderRadius.circular(VRadius.card),
                      border: Border.all(color: VColors.border),
                    ),
                    child: Column(
                      children: <Widget>[
                        _totalRow(
                            l10n.t('subtotal'), subtotal, l10n.languageCode),
                        if (totals.discountMinor > 0)
                          _totalRow(
                            l10n.t('discount'),
                            -totals.discountMinor,
                            l10n.languageCode,
                            valueColor: VColors.success,
                          ),
                        _totalRow(
                          l10n.t('delivery'),
                          totals.shippingMinor,
                          l10n.languageCode,
                        ),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            l10n.t('delivery_at_checkout'),
                            style: const TextStyle(
                                fontSize: 12,
                                height: 1.35,
                                color: VColors.muted),
                          ),
                        ),
                        const Divider(height: 24),
                        Row(
                          children: <Widget>[
                            Text(
                              l10n.t('total'),
                              style: const TextStyle(
                                fontSize: 16,
                                height: 1.3,
                                fontWeight: FontWeight.w800,
                                color: VColors.text,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              formatMoneyMinor(displayTotal, l10n.languageCode),
                              style: const TextStyle(
                                fontSize: 20,
                                height: 1.3,
                                fontWeight: FontWeight.w800,
                                color: VColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: VColors.primaryLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: <Widget>[
                        const Icon(LucideIcons.shieldCheck,
                            color: AppColors.primary, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            l10n.t('secure_checkout_note'),
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  VButton(
                    label: l10n.t('continue_to_checkout'),
                    icon: LucideIcons.arrowRight,
                    loading: state.busy,
                    onPressed: state.busy ? null : _goCheckout,
                  ),
                ],
              ),
            ),
    );
  }

  Widget _itemTile(BuildContext context, CartItem item, AppLocalizations l10n) {
    final String lang = l10n.languageCode;
    final Product? product = item.product;
    final int lineTotal =
        item.lineTotalMinor > 0 ? item.lineTotalMinor : item.computedLineTotal;
    String variantLabel = '';
    if (product != null && item.variantId.isNotEmpty) {
      for (final ProductVariant v in product.variants) {
        if (v.id == item.variantId) {
          variantLabel =
              v.name.isNotEmpty ? v.name : v.attributes.values.join(' · ');
          break;
        }
      }
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: VColors.surface,
        borderRadius: BorderRadius.circular(VRadius.card),
        border: Border.all(color: VColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          InkWell(
            onTap: product == null
                ? null
                : () => context.push('/product/${product.routeId}'),
            borderRadius: BorderRadius.circular(10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: AppNetworkImage(
                url: item.imageUrl,
                width: 72,
                height: 72,
                cacheWidth: 300,
                fallbackLabel: item.name,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            height: 1.3,
                            color: VColors.text),
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.t('remove'),
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 36, minHeight: 36),
                      icon: const Icon(LucideIcons.trash2,
                          color: VColors.muted, size: 18),
                      onPressed: () =>
                          ref.read(cartProvider.notifier).removeItem(item.id),
                    ),
                  ],
                ),
                if (variantLabel.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      variantLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12.5, height: 1.35, color: VColors.muted),
                    ),
                  ),
                const SizedBox(height: 3),
                Text(
                  formatMoneyMinor(
                      item.unitPriceMinor > 0
                          ? item.unitPriceMinor
                          : (product?.priceMinor ?? 0),
                      lang),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                    color: VColors.ink,
                  ),
                ),
                if (!item.inStock)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: <Widget>[
                        const Icon(LucideIcons.triangleAlert,
                            size: 14, color: VColors.warningText),
                        const SizedBox(width: 4),
                        Text(
                          l10n.t('out_of_stock'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                            color: VColors.warningText,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    QtyStepper(
                      quantity: item.quantity,
                      enabled: !ref.read(cartProvider).busy,
                      onChanged: (int v) => ref
                          .read(cartProvider.notifier)
                          .updateQuantity(item.id, v),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        formatMoneyMinor(lineTotal, lang),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: VColors.ink),
                      ),
                    ),

                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _totalRow(String label, int minor, String lang, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: <Widget>[
          Text(label,
              style: const TextStyle(color: AppColors.muted, fontSize: 14)),
          const Spacer(),
          Text(
            formatMoneyMinor(minor, lang),
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: valueColor ?? AppColors.charcoal,
            ),
          ),
        ],
      ),
    );
  }
}
