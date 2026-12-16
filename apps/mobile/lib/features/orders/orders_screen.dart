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
import '../../core/widgets/common_widgets.dart';
import '../messages/messages_screen.dart';

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AuthState auth = ref.watch(authProvider);
    final AsyncValue<List<Order>> ordersAsync = ref.watch(ordersProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('orders'))),
      body: !auth.isLoggedIn && auth.status != AuthStatus.unknown
          ? EmptyState(
              icon: LucideIcons.package,
              title: l10n.t('sign_in_to_view_orders'),
              body: l10n.t('no_orders_body'),
              actionLabel: l10n.t('go_to_login'),
              onAction: () => context.push('/auth'),
            )
          : RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(ordersProvider);
                await ref
                    .read(ordersProvider.future)
                    .catchError((Object _) => const <Order>[]);
              },
              child: ordersAsync.when(
                loading: () => const _OrdersSkeleton(),
                error: (Object error, StackTrace _) => ErrorState(
                  message: error is ApiFailure
                      ? error.friendlyMessage(l10n)
                      : l10n.t('something_went_wrong'),
                  onRetry: () => ref.invalidate(ordersProvider),
                ),
                data: (List<Order> orders) {
                  if (orders.isEmpty) {
                    return EmptyState(
                      icon: LucideIcons.package,
                      title: l10n.t('no_orders_title'),
                      body: l10n.t('no_orders_body'),
                      actionLabel: l10n.t('start_shopping'),
                      onAction: () => context.go('/explore'),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    itemCount: orders.length,
                    separatorBuilder: (BuildContext context, int index) =>
                        const SizedBox(height: 12),
                    itemBuilder: (BuildContext context, int index) =>
                        _orderCard(context, orders[index], l10n),
                  );
                },
              ),
            ),
    );
  }

  Widget _orderCard(BuildContext context, Order order, AppLocalizations l10n) {
    final Color statusColor = orderStatusColor(order.status);
    final String firstImage =
        order.items.isNotEmpty ? order.items.first.imageUrl : '';
    final bool rtl = Directionality.of(context) == TextDirection.rtl;
    return Material(
      color: VColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: VColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/order/${order.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (firstImage.isNotEmpty) ...<Widget>[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: AppNetworkImage(
                          url: firstImage,
                          width: 56,
                          height: 56,
                          cacheWidth: 300,
                          fallbackLabel: order.items.isNotEmpty
                              ? order.items.first.name
                              : ''),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          order.number.isNotEmpty
                              ? l10n.t('order_number',
                                  <String, String>{'number': order.number})
                              : '#${order.id}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: VColors.ink),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.t('ordered_on', <String, String>{
                            'date':
                                formatDate(order.createdAt, l10n.languageCode),
                          }),
                          style: const TextStyle(
                              color: VColors.muted, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: statusColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          orderStatusLabel(l10n, order.status),
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(height: 1, color: VColors.divider),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Text(
                    l10n.t('items_count', <String, String>{
                      'count':
                          '${order.items.fold<int>(0, (int s, OrderItem i) => s + i.quantity)}',
                    }),
                    style: const TextStyle(color: VColors.muted),
                  ),
                  const Spacer(),
                  Text(
                    formatMoneyMinor(order.totalMinor, l10n.languageCode),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: VColors.ink,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Transform.scale(
                    scaleX: rtl ? -1 : 1,
                    child: const Icon(LucideIcons.chevronRight,
                        color: VColors.muted, size: 20),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class OrderDetailScreen extends ConsumerWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<Order> orderAsync =
        ref.watch(orderDetailProvider(orderId));
    final AsyncValue<List<OrderEvent>> trackingAsync =
        ref.watch(trackingProvider(orderId));

    return Scaffold(
      appBar: AppBar(
        title:
            Text(l10n.t('order_number', <String, String>{'number': orderId})),
      ),
      body: orderAsync.when(
        loading: () => const _OrdersSkeleton(),
        error: (Object error, StackTrace _) => ErrorState(
          message: error is ApiFailure
              ? error.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
          onRetry: () => ref.invalidate(orderDetailProvider(orderId)),
        ),
        data: (Order order) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: orderStatusColor(order.status).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    orderStatusLabel(l10n, order.status),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: orderStatusColor(order.status),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (order.paymentStatus.isNotEmpty) ...<Widget>[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.imageBackground,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        () {
                          final String key =
                              'pay_status_${order.paymentStatus}';
                          final String label = l10n.t(key);
                          return label == key ? order.paymentStatus : label;
                        }(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                          color: AppColors.charcoal,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    l10n.t('ordered_on', <String, String>{
                      'date': formatDate(order.createdAt, l10n.languageCode),
                    }),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: const TextStyle(color: AppColors.muted),
                  ),
                ),
              ],
            ),
            if (order.trackingNumber.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  const Icon(Icons.qr_code_outlined,
                      color: AppColors.primary, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    order.trackingNumber,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            _sectionTitle(context, l10n.t('tracking')),
            trackingAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: LinearProgressIndicator(),
              ),
              error: (Object _, StackTrace __) =>
                  _timeline(context, order, _fallbackEvents(order, l10n), l10n),
              data: (List<OrderEvent> events) => _timeline(
                context,
                order,
                events.isNotEmpty ? events : _fallbackEvents(order, l10n),
                l10n,
              ),
            ),
            const SizedBox(height: 20),
            _sectionTitle(context, l10n.t('order_summary')),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: <Widget>[
                    ...order.items.map(
                      (OrderItem item) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: <Widget>[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: AppNetworkImage(
                                  url: item.imageUrl,
                                  width: 44,
                                  height: 44,
                                  cacheWidth: 300,
                                  fallbackLabel: item.name),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    item.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600),
                                  ),
                                  Text(
                                    '× ${item.quantity}',
                                    style: const TextStyle(
                                        color: AppColors.muted, fontSize: 12.5),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: <Widget>[
                                Text(
                                  formatMoneyMinor(
                                      item.unitPriceMinor * item.quantity,
                                      l10n.languageCode),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700),
                                ),
                                // Backend reviews require a delivered
                                // order item (verified purchase).
                                if (order.status == 'delivered' &&
                                    item.id.isNotEmpty)
                                  TextButton(
                                    onPressed: () => _writeReviewForItem(
                                        context, ref, l10n, item),
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    child: Text(l10n.t('write_review')),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 24),
                    _row(l10n.t('subtotal'), order.subtotalMinor,
                        l10n.languageCode),
                    if (order.discountMinor > 0)
                      _row(l10n.t('discount'), -order.discountMinor,
                          l10n.languageCode),
                    _row(l10n.t('delivery'), order.shippingMinor,
                        l10n.languageCode),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: <Widget>[
                          Text(
                            l10n.t('total'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                          const Spacer(),
                          Text(
                            formatMoneyMinor(
                                order.totalMinor, l10n.languageCode),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (order.addressSummary.isNotEmpty) ...<Widget>[
              const SizedBox(height: 20),
              _sectionTitle(context, l10n.t('delivery_address')),
              Text(order.addressSummary,
                  style: const TextStyle(color: AppColors.muted)),
            ],
            const SizedBox(height: 24),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => openConversationWith(context, ref,
                        sellerId:
                            order.sellerId.isNotEmpty ? order.sellerId : null,
                        storeSlug: order.sellerSlug.isNotEmpty
                            ? order.sellerSlug
                            : null,
                        orderId: order.id),
                    icon: const Icon(LucideIcons.messageCircle, size: 18),
                    label: Text(l10n.t('message_seller')),
                  ),
                ),
                const SizedBox(width: 10),
                if (order.canCancel)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _cancelOrder(context, ref, l10n),
                      icon: const Icon(LucideIcons.x, size: 18),
                      label: Text(l10n.t('cancel_order')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: const BorderSide(color: AppColors.error),
                      ),
                    ),
                  ),
                if (order.canCancel && order.canReturn)
                  const SizedBox(width: 10),
                if (order.canReturn)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _requestReturn(context, ref, l10n),
                      icon: const Icon(LucideIcons.rotateCcw, size: 18),
                      label: Text(l10n.t('return_item')),
                    ),
                  ),
              ],
            ),
            if (order.status == 'delivered' ||
                order.status == 'returned') ...<Widget>[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _reorder(context, ref, l10n, order),
                  icon: const Icon(LucideIcons.rotateCcw, size: 18),
                  label: Text(l10n.t('order_again')),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _reorder(BuildContext context, WidgetRef ref,
      AppLocalizations l10n, Order order) async {
    final repo = ref.read(cartRepositoryProvider);
    var added = 0;
    for (final OrderItem item in order.items) {
      if (item.productId.isEmpty || item.variantId.isEmpty) continue;
      try {
        await repo.addItem(item.productId,
            variantId: item.variantId, quantity: item.quantity);
        added++;
      } catch (_) {}
    }
    await ref.read(cartProvider.notifier).load();
    if (!context.mounted) return;
    showAppSnack(context, l10n.t('added_to_cart'));
    if (added > 0) context.push('/cart');
  }

  List<OrderEvent> _fallbackEvents(Order order, AppLocalizations l10n) {
    if (order.events.isNotEmpty) return order.events;
    return <OrderEvent>[
      OrderEvent(
        status: 'pending',
        title: orderStatusLabel(l10n, 'pending'),
        createdAt: order.createdAt,
      ),
      if (order.status != 'pending')
        OrderEvent(
          status: order.status,
          title: orderStatusLabel(l10n, order.status),
          createdAt: order.createdAt,
        ),
    ];
  }

  Widget _timeline(BuildContext context, Order order, List<OrderEvent> events,
      AppLocalizations l10n) {
    if (events.isEmpty) {
      return Text(
        orderStatusLabel(l10n, order.status),
        style: const TextStyle(color: AppColors.muted),
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: events.asMap().entries.map((MapEntry<int, OrderEvent> e) {
            final int i = e.key;
            final OrderEvent event = e.value;
            final bool isLast = i == events.length - 1;
            final String title = event.title.isNotEmpty
                ? event.title
                : orderStatusLabel(l10n, event.status);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Column(
                  children: <Widget>[
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: orderStatusColor(event.status),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(LucideIcons.check,
                          size: 15, color: Colors.white),
                    ),
                    if (!isLast)
                      Container(
                        width: 2,
                        height: 30,
                        color: AppColors.border,
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          title,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 14.5),
                        ),
                        if (event.description.isNotEmpty)
                          Text(
                            event.description,
                            style: const TextStyle(color: AppColors.muted),
                          ),
                        if (event.createdAt != null)
                          Text(
                            formatDate(event.createdAt, l10n.languageCode),
                            style: const TextStyle(
                                color: AppColors.muted, fontSize: 12.5),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(title, style: Theme.of(context).textTheme.titleLarge),
    );
  }

  Widget _row(String label, int minor, String lang) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: <Widget>[
          Text(label, style: const TextStyle(color: AppColors.muted)),
          const Spacer(),
          Text(formatMoneyMinor(minor, lang),
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Future<void> _cancelOrder(
      BuildContext context, WidgetRef ref, AppLocalizations l10n) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.t('cancel_order')),
        content: Text(l10n.t('cancel_order_confirm')),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.t('back')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: Text(l10n.t('cancel_order')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(orderRepositoryProvider).cancelOrder(orderId);
      ref.invalidate(orderDetailProvider(orderId));
      ref.invalidate(ordersProvider);
      ref.invalidate(trackingProvider(orderId));
      if (context.mounted) showAppSnack(context, l10n.t('done'));
    } catch (e) {
      if (context.mounted) {
        showAppSnack(
          context,
          e is ApiFailure
              ? e.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
        );
      }
    }
  }

  Future<void> _writeReviewForItem(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    OrderItem item,
  ) async {
    int rating = 5;
    final TextEditingController bodyCtrl = TextEditingController();
    final bool? submitted = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return AlertDialog(
              title: Text(l10n.t('write_review')),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    item.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.t('your_rating'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: List<Widget>.generate(5, (int i) {
                      return IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: Icon(
                          i < rating ? Icons.star : Icons.star_border,
                          color: AppColors.amber,
                          size: 34,
                        ),
                        onPressed: () => setState(() => rating = i + 1),
                      );
                    }),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: bodyCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: l10n.t('comment'),
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(l10n.t('cancel')),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(l10n.t('submit_review')),
                ),
              ],
            );
          },
        );
      },
    );
    if (submitted != true) {
      bodyCtrl.dispose();
      return;
    }
    try {
      await ref.read(reviewRepositoryProvider).addReview(
            orderItemId: item.id,
            rating: rating,
            body: bodyCtrl.text,
          );
      ref.invalidate(reviewsProvider(item.productId));
      if (context.mounted) showAppSnack(context, l10n.t('thanks_review'));
    } catch (e) {
      if (context.mounted) {
        showAppSnack(
          context,
          e is ApiFailure
              ? e.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
        );
      }
    } finally {
      bodyCtrl.dispose();
    }
  }

  Future<void> _requestReturn(
      BuildContext context, WidgetRef ref, AppLocalizations l10n) async {
    final TextEditingController ctrl = TextEditingController();
    final String? reason = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.t('return_item')),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: l10n.t('return_reason'),
            alignLabelWithHint: true,
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(ctrl.text),
            child: Text(l10n.t('submit_return')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (reason == null || reason.trim().isEmpty) return;
    try {
      await ref
          .read(orderRepositoryProvider)
          .requestReturn(orderId, reason.trim());
      ref.invalidate(orderDetailProvider(orderId));
      if (context.mounted) showAppSnack(context, l10n.t('return_submitted'));
    } catch (e) {
      if (context.mounted) {
        showAppSnack(
          context,
          e is ApiFailure
              ? e.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
        );
      }
    }
  }
}

class _OrdersSkeleton extends StatelessWidget {
  const _OrdersSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const <Widget>[
        SkeletonBox(height: 96, radius: 16),
        SizedBox(height: 12),
        SkeletonBox(height: 96, radius: 16),
        SizedBox(height: 12),
        SkeletonBox(height: 96, radius: 16),
      ],
    );
  }
}
