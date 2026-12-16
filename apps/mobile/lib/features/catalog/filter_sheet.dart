import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/design_system/components.dart';
import '../../core/design_system/tokens.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/utils/formatters.dart';

const List<String> kSortOptions = <String>[
  '',
  'featured',
  'price_asc',
  'price_desc',
  'newest',
  'rating',
  'popularity',
];

String sortLabel(AppLocalizations l10n, String sort) {
  switch (sort) {
    case 'price_asc':
      return l10n.t('sort_price_asc');
    case 'price_desc':
      return l10n.t('sort_price_desc');
    case 'newest':
      return l10n.t('sort_newest');
    case 'rating':
      return l10n.t('sort_rating');
    case 'popularity':
    case 'best_selling':
      return l10n.t('sort_best_selling');
    default:
      return l10n.t('sort_featured');
  }
}

/// Sort picker (grouped radio list in a bottom sheet).
Future<String?> showSortPicker(BuildContext context, String current) {
  final AppLocalizations l10n = context.l10n;
  return showModalBottomSheet<String>(
    context: context,
    builder: (BuildContext sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                l10n.t('sort'),
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: kSortOptions
                  .map(
                    (String option) => RadioListTile<String>(
                      value: option,
                      groupValue: current,
                      title: Text(sortLabel(l10n, option)),
                      onChanged: (String? v) =>
                          Navigator.of(sheetContext).pop(v ?? ''),
                    ),
                  )
                  .toList(),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
}

class FilterSheet extends ConsumerStatefulWidget {
  const FilterSheet({super.key, required this.initial});

  final ProductQuery initial;

  static Future<ProductQuery?> show(
      BuildContext context, ProductQuery initial) {
    return showModalBottomSheet<ProductQuery>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) => FilterSheet(initial: initial),
    );
  }

  @override
  ConsumerState<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<FilterSheet> {
  late String _categoryId;
  late String _brandId;
  late double? _minRating;
  late bool _inStock;
  late String _sort;
  final TextEditingController _minPrice = TextEditingController();
  final TextEditingController _maxPrice = TextEditingController();

  @override
  void initState() {
    super.initState();
    _categoryId = widget.initial.categoryId;
    _brandId = widget.initial.brandId;
    _minRating = widget.initial.minRating;
    _inStock = widget.initial.inStock;
    _sort = widget.initial.sort;
    if (widget.initial.minPriceMinor != null) {
      _minPrice.text = '${widget.initial.minPriceMinor! ~/ 100}';
    }
    if (widget.initial.maxPriceMinor != null) {
      _maxPrice.text = '${widget.initial.maxPriceMinor! ~/ 100}';
    }
  }

  @override
  void dispose() {
    _minPrice.dispose();
    _maxPrice.dispose();
    super.dispose();
  }

  ProductQuery _result() {
    return ProductQuery(
      search: widget.initial.search,
      categoryId: _categoryId,
      brandId: _brandId,
      sellerId: widget.initial.sellerId,
      minPriceMinor: parsePriceToMinor(_minPrice.text),
      maxPriceMinor: parsePriceToMinor(_maxPrice.text),
      minRating: _minRating,
      inStock: _inStock,
      sort: _sort,
      page: 1,
      limit: widget.initial.limit,
    );
  }

  void _clearAll() {
    setState(() {
      _categoryId = '';
      _brandId = '';
      _minRating = null;
      _inStock = false;
      _sort = '';
      _minPrice.clear();
      _maxPrice.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final List<Category> categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final List<BrandRef> brands =
        ref.watch(brandsProvider).value ?? const <BrandRef>[];

    // Include the active value as an extra row when the server list has
    // not loaded it (e.g. deep-linked by slug).
    final List<Category> catOptions = <Category>[
      ...categories,
      if (_categoryId.isNotEmpty &&
          !categories.any(
              (Category c) => (c.id.isNotEmpty ? c.id : c.slug) == _categoryId))
        Category(id: _categoryId, slug: _categoryId, name: _categoryId),
    ];
    final List<BrandRef> brandOptions = <BrandRef>[
      ...brands,
      if (_brandId.isNotEmpty && !brands.any((BrandRef b) => b.id == _brandId))
        BrandRef(id: _brandId, name: _brandId),
    ];

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          l10n.t('filters'),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.x),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _sectionLabel(l10n.t('category')),
                  ...<Widget>[
                    RadioListTile<String>(
                      value: '',
                      groupValue: _categoryId,
                      dense: true,
                      title: Text(l10n.t('any')),
                      onChanged: (String? v) =>
                          setState(() => _categoryId = v ?? ''),
                    ),
                    ...catOptions.map(
                      (Category c) => RadioListTile<String>(
                        value: c.id.isNotEmpty ? c.id : c.slug,
                        groupValue: _categoryId,
                        dense: true,
                        title: Text(c.name, maxLines: 2),
                        onChanged: (String? v) =>
                            setState(() => _categoryId = v ?? ''),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  _sectionLabel(l10n.t('brand')),
                  RadioListTile<String>(
                    value: '',
                    groupValue: _brandId,
                    dense: true,
                    title: Text(l10n.t('any')),
                    onChanged: (String? v) =>
                        setState(() => _brandId = v ?? ''),
                  ),
                  ...brandOptions.map(
                    (BrandRef b) => RadioListTile<String>(
                      value: b.id,
                      groupValue: _brandId,
                      dense: true,
                      title: Text(b.name, maxLines: 2),
                      onChanged: (String? v) =>
                          setState(() => _brandId = v ?? ''),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _sectionLabel(l10n.t('price_range')),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _minPrice,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: l10n.t('min_price'),
                            prefixIcon: const Icon(LucideIcons.banknote),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _maxPrice,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: l10n.t('max_price'),
                            prefixIcon: const Icon(LucideIcons.banknote),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _sectionLabel(l10n.t('rating')),
                  Wrap(
                    spacing: 8,
                    children: <Widget>[
                      ChoiceChip(
                        label: Text(l10n.t('any')),
                        selected: _minRating == null,
                        onSelected: (_) => setState(() => _minRating = null),
                      ),
                      for (final double r in <double>[3.0, 4.0, 4.5])
                        ChoiceChip(
                          label: Text('${r.round()}★+'),
                          selected: _minRating == r,
                          onSelected: (_) => setState(() => _minRating = r),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _sectionLabel(l10n.t('sort')),
                  ...kSortOptions.map(
                    (String s) => RadioListTile<String>(
                      value: s,
                      groupValue: _sort,
                      dense: true,
                      title: Text(sortLabel(l10n, s)),
                      onChanged: (String? v) => setState(() => _sort = v ?? ''),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.t('in_stock_only')),
                    value: _inStock,
                    onChanged: (bool v) => setState(() => _inStock = v),
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            decoration: const BoxDecoration(
              color: VColors.surface,
              border: Border(top: BorderSide(color: VColors.border)),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: VButton(
                    kind: VButtonKind.secondary,
                    label: l10n.t('clear_all'),
                    onPressed: _clearAll,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: VButton(
                    label: l10n.t('apply_filters'),
                    onPressed: () => Navigator.of(context).pop(_result()),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text,
          style: const TextStyle(
              fontSize: 14,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: VColors.text),
        ),
      );
}
