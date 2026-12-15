import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/theme/app_theme.dart';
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

/// Sort dropdown chip used on search & catalog screens.
Future<String?> showSortPicker(BuildContext context, String current) {
  final AppLocalizations l10n = context.l10n;
  return showModalBottomSheet<String>(
    context: context,
    builder: (BuildContext sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(16),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                l10n.t('sort'),
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
            ),
          ),
          for (final String option in kSortOptions)
            ListTile(
              title: Text(sortLabel(l10n, option)),
              trailing: option == current
                  ? const Icon(Icons.check, color: AppColors.primary)
                  : null,
              onTap: () => Navigator.of(sheetContext).pop(option),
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
    // Constructed directly so cleared price/rating fields really clear.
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

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<List<Category>> categories = ref.watch(categoriesProvider);
    final AsyncValue<List<BrandRef>> brands = ref.watch(brandsProvider);

    String categoryName(String id) {
      if (id.isEmpty) return l10n.t('any');
      final List<Category> list = categories.value ?? const <Category>[];
      for (final Category c in list) {
        if (c.id == id || c.slug == id) return c.name;
      }
      return id;
    }

    String brandName(String id) {
      if (id.isEmpty) return l10n.t('any');
      final List<BrandRef> list = brands.value ?? const <BrandRef>[];
      for (final BrandRef b in list) {
        if (b.id == id) return b.name;
      }
      return id;
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    l10n.t('filters'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _categoryId = '';
                      _brandId = '';
                      _minRating = null;
                      _inStock = false;
                      _sort = '';
                      _minPrice.clear();
                      _maxPrice.clear();
                    });
                  },
                  child: Text(l10n.t('clear_all')),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _label(l10n.t('category')),
            DropdownButtonFormField<String>(
              value: _categoryId,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.category_outlined),
              ),
              items: <DropdownMenuItem<String>>[
                DropdownMenuItem<String>(
                    value: '', child: Text(l10n.t('any'))),
                if (_categoryId.isNotEmpty &&
                    !(categories.value ?? const <Category>[]).any(
                        (Category c) =>
                            (c.id.isNotEmpty ? c.id : c.slug) == _categoryId))
                  DropdownMenuItem<String>(
                    value: _categoryId,
                    child: Text(categoryName(_categoryId)),
                  ),
                ...(categories.value ?? const <Category>[]).map(
                  (Category c) => DropdownMenuItem<String>(
                    value: c.id.isNotEmpty ? c.id : c.slug,
                    child: Text(c.name),
                  ),
                ),
              ],
              onChanged: (String? v) =>
                  setState(() => _categoryId = v ?? ''),
            ),
            Text(
              categoryName(_categoryId),
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            _label(l10n.t('brand')),
            DropdownButtonFormField<String>(
              value: _brandId,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.branding_watermark_outlined),
              ),
              items: <DropdownMenuItem<String>>[
                DropdownMenuItem<String>(
                    value: '', child: Text(l10n.t('any'))),
                if (_brandId.isNotEmpty &&
                    !(brands.value ?? const <BrandRef>[])
                        .any((BrandRef b) => b.id == _brandId))
                  DropdownMenuItem<String>(
                    value: _brandId,
                    child: Text(brandName(_brandId)),
                  ),
                ...(brands.value ?? const <BrandRef>[]).map(
                  (BrandRef b) => DropdownMenuItem<String>(
                    value: b.id,
                    child: Text(b.name),
                  ),
                ),
              ],
              onChanged: (String? v) => setState(() => _brandId = v ?? ''),
            ),
            Text(
              brandName(_brandId),
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            _label(l10n.t('price_range')),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _minPrice,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: l10n.t('min_price'),
                      prefixIcon: const Icon(Icons.attach_money),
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
                      prefixIcon: const Icon(Icons.attach_money),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _label(l10n.t('rating')),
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
            _label(l10n.t('sort')),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: kSortOptions
                  .map(
                    (String s) => ChoiceChip(
                      label: Text(sortLabel(l10n, s)),
                      selected: _sort == s,
                      onSelected: (_) => setState(() => _sort = s),
                    ),
                  )
                  .toList(),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.t('in_stock_only')),
              value: _inStock,
              onChanged: (bool v) => setState(() => _inStock = v),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(_result()),
              child: Text(l10n.t('apply_filters')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          text,
          style: const TextStyle(
              fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.charcoal),
        ),
      );
}
