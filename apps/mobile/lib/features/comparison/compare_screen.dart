import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/design_system/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';

class CompareScreen extends ConsumerStatefulWidget {
  const CompareScreen({super.key});

  @override
  ConsumerState<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends ConsumerState<CompareScreen> {
  final ScrollController _hController = ScrollController();

  @override
  void dispose() {
    _hController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(compareProvider.notifier).syncFromServer();
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final CompareState state = ref.watch(compareProvider);
    final List<Product> items = state.items;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('compare_title')),
        actions: <Widget>[
          if (items.isNotEmpty)
            IconButton(
              tooltip: l10n.t('clear_compare'),
              icon: const Icon(LucideIcons.trash2),
              onPressed: () => ref.read(compareProvider.notifier).clear(),
            ),
        ],
      ),
      body: items.isEmpty
          ? EmptyState(
              icon: LucideIcons.arrowLeftRight,
              title: l10n.t('compare_empty_title'),
              body: l10n.t('compare_empty_body'),
              actionLabel: l10n.t('explore_products'),
              onAction: () => context.go('/explore'),
            )
          : _buildTable(context, items, l10n),
    );
  }

  Widget _buildTable(
      BuildContext context, List<Product> items, AppLocalizations l10n) {
    // Attribute rows: core fields first, then category-specific attributes.
    final List<String> attrKeys = <String>[];
    for (final Product p in items) {
      for (final String k in p.attributes.keys) {
        if (!attrKeys.contains(k)) attrKeys.add(k);
      }
    }

    final List<List<String>> rows = <List<String>>[
      <String>[
        l10n.t('price'),
        ...items.map((Product p) => p.hasDiscount
            ? '${formatMoneyMinor(p.priceMinor, l10n.languageCode)} (-${p.discountPercent}%)'
            : formatMoneyMinor(p.priceMinor, l10n.languageCode)),
      ],
      <String>[
        l10n.t('was'),
        ...items.map((Product p) => p.hasDiscount
            ? formatMoneyMinor(p.oldPriceMinor, l10n.languageCode)
            : '—'),
      ],
      <String>[
        l10n.t('rating'),
        ...items.map((Product p) => p.ratingCount > 0
            ? '${formatRating(p.rating)} (${formatCompactCount(p.ratingCount)})'
            : l10n.t('no_reviews_yet')),
      ],
      <String>[
        l10n.t('in_stock'),
        ...items.map((Product p) => p.inStock
            ? '${p.stockDeclared ? p.stock : '✓'}'
            : l10n.t('out_of_stock')),
      ],
      <String>[
        l10n.t('seller'),
        ...items.map((Product p) => p.seller.name),
      ],
      <String>[
        l10n.t('brand'),
        ...items.map((Product p) => p.brand.name),
      ],
      <String>[
        l10n.t('category'),
        ...items.map((Product p) => p.category.name),
      ],
      for (final String key in attrKeys)
        <String>[
          key,
          ...items.map((Product p) => p.attributes[key] ?? '—'),
        ],
    ];

    const double labelWidth = 110;
    const double colWidth = 168;

    final Widget headerRow = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const SizedBox(width: labelWidth),
        ...items.map(
          (Product p) => SizedBox(
            width: colWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                InkWell(
                  onTap: () => context.push('/product/${p.routeId}'),
                  borderRadius: BorderRadius.circular(VRadius.card),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(VRadius.card),
                    child: AppNetworkImage(
                      url: p.imageUrl,
                      width: colWidth - 8,
                      height: 140,
                      cacheWidth: 600,
                      fallbackLabel: p.name,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  p.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      height: 1.3,
                      color: VColors.text),
                ),
                const SizedBox(height: 4),
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        formatMoneyMinor(p.priceMinor, l10n.languageCode),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          height: 1.3,
                          color: VColors.ink,
                        ),
                      ),
                    ),
                    if (p.hasDiscount) ...<Widget>[
                      const SizedBox(width: 6),
                      Text(
                        '-${p.discountPercent}%',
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
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            ref.read(compareProvider.notifier).remove(p.id),
                        icon: const Icon(LucideIcons.x, size: 15),
                        label: Text(l10n.t('remove'),
                            style: const TextStyle(fontSize: 12)),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(VRadius.button),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: p.inStock
                            ? () async {
                                final bool ok = await ref
                                    .read(cartProvider.notifier)
                                    .addItem(p);
                                if (!context.mounted) return;
                                showAppSnack(
                                  context,
                                  ok
                                      ? l10n.t('added_to_cart')
                                      : l10n.t('something_went_wrong'),
                                );
                              }
                            : null,
                        icon: const Icon(LucideIcons.shoppingBag, size: 16),
                        label: const SizedBox.shrink(),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(VRadius.button),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          controller: _hController,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: headerRow,
        ),
        const Divider(height: 1),
        Expanded(
          child: SingleChildScrollView(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              controller: _hController,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: rows
                    .asMap()
                    .entries
                    .map((MapEntry<int, List<String>> entry) {
                  final int i = entry.key;
                  final List<String> row = entry.value;
                  final bool differs = row.skip(1).toSet().length > 1;
                  return Container(
                    width: labelWidth + colWidth * items.length,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: i.isOdd
                          ? VColors.surfaceAlt.withOpacity(0.55)
                          : Colors.transparent,
                      border: const Border(
                          bottom: BorderSide(color: VColors.border)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Container(
                          width: labelWidth,
                          color: VColors.surface,
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: Text(
                            row[0],
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              height: 1.3,
                              color: VColors.muted,
                            ),
                          ),
                        ),
                        ...row.skip(1).map(
                              (String value) => SizedBox(
                                width: colWidth,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    if (differs) ...<Widget>[
                                      Container(
                                        margin:
                                            const EdgeInsetsDirectional.only(
                                                top: 5, end: 6),
                                        width: 7,
                                        height: 7,
                                        decoration: const BoxDecoration(
                                          color: VColors.primary,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ],
                                    Flexible(
                                      child: Text(
                                        value.isEmpty ? '—' : value,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          height: 1.35,
                                          fontWeight: (differs || i == 0)
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          color: VColors.text,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
