import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/errors/api_error.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../catalog/catalog_screen.dart';
import '../catalog/filter_sheet.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounce;

  List<String> _suggestions = const <String>[];
  bool _suggestionLoading = false;

  ProductQuery _query = const ProductQuery();
  final List<Product> _items = <Product>[];
  bool _submitted = false;
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _total = 0;
  ApiFailure? _failure;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onTextChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() => _suggestions = const <String>[]);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      if (!mounted) return;
      setState(() => _suggestionLoading = true);
      final List<String> result = await ref
          .read(catalogRepositoryProvider)
          .getSuggestions(value.trim());
      if (!mounted) return;
      setState(() {
        _suggestions = result;
        _suggestionLoading = false;
      });
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final ScrollPosition pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 320 &&
        _hasMore &&
        !_loadingMore &&
        _submitted) {
      _load(reset: false);
    }
  }

  Future<void> _submitSearch(String raw) async {
    final String queryText = raw.trim();
    if (queryText.isEmpty) return;
    await ref.read(searchHistoryProvider.notifier).add(queryText);
    setState(() {
      _submitted = true;
      _query = _query.copyWith(search: queryText, page: 1);
      _suggestions = const <String>[];
    });
    await _load(reset: true);
    if (mounted && _scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  Future<void> _load({required bool reset}) async {
    if (!reset && _loadingMore) return;
    setState(() {
      if (reset) {
        _loading = true;
        _failure = null;
      } else {
        _loadingMore = true;
      }
    });
    try {
      final ProductQuery q = reset
          ? _query.copyWith(page: 1)
          : _query.copyWith(page: _query.page + 1);
      final ProductPage page =
          await ref.read(catalogRepositoryProvider).getProducts(q);
      if (!mounted) return;
      setState(() {
        _query = q;
        if (reset) _items.clear();
        _items.addAll(page.items);
        _total = page.total;
        _hasMore = page.hasMore && page.items.isNotEmpty;
        _loading = false;
        _loadingMore = false;
      });
    } on ApiFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _failure = e;
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  Future<void> _openFilters() async {
    final ProductQuery? result = await FilterSheet.show(context, _query);
    if (result == null || !mounted) return;
    setState(() {
      _query = result.copyWith(search: _controller.text.trim());
      _submitted = true;
    });
    await _load(reset: true);
  }

  Future<void> _openSort() async {
    final String? picked = await showSortPicker(context, _query.sort);
    if (picked == null || !mounted) return;
    setState(() => _query = _query.copyWith(sort: picked, page: 1));
    await _load(reset: true);
  }

  void _clearSearch() {
    _controller.clear();
    setState(() {
      _submitted = false;
      _items.clear();
      _suggestions = const <String>[];
      _failure = null;
      _query = const ProductQuery();
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: Text(l10n.t('explore')),
        actions: <Widget>[
          IconButton(
            icon: const Icon(LucideIcons.slidersHorizontal),
            tooltip: l10n.t('filters'),
            onPressed: _openFilters,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: _onTextChanged,
              onSubmitted: _submitSearch,
              decoration: InputDecoration(
                hintText: l10n.t('search_hint'),
                prefixIcon: const Icon(LucideIcons.search, size: 20),
                suffixIcon: _controller.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(LucideIcons.x, size: 18),
                        onPressed: _clearSearch,
                      ),
                filled: true,
                fillColor: AppColors.imageBackground,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide:
                      const BorderSide(color: AppColors.primary, width: 1.2),
                ),
              ),
            ),
          ),
        ),
      ),
      body: _submitted ? _buildResults(l10n) : _buildIdle(l10n),
      floatingActionButton: const CompareNowFab(),
    );
  }

  Widget _buildIdle(AppLocalizations l10n) {
    final List<String> recent = ref.watch(searchHistoryProvider);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: <Widget>[
        if (_controller.text.trim().isNotEmpty) ...<Widget>[
          if (_suggestionLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: LinearProgressIndicator(),
            )
          else if (_suggestions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                l10n.t('type_to_search'),
                style: const TextStyle(color: AppColors.muted),
              ),
            )
          else
            ..._suggestions.map(
              (String s) => ListTile(
                leading: const Icon(LucideIcons.search, color: AppColors.muted),
                title: Text(s),
                trailing: const Icon(Icons.arrow_upward,
                    size: 18, color: AppColors.muted),
                onTap: () {
                  _controller.text = s;
                  _submitSearch(s);
                },
              ),
            ),
        ] else ...<Widget>[
          if (recent.isNotEmpty) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: SectionHeader(title: l10n.t('search_recent')),
                ),
                TextButton(
                  onPressed: () =>
                      ref.read(searchHistoryProvider.notifier).clear(),
                  child: Text(l10n.t('clear_history')),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: recent
                  .map(
                    (String term) => ActionChip(
                      avatar: const Icon(LucideIcons.history, size: 16),
                      label: Text(term),
                      onPressed: () {
                        _controller.text = term;
                        _submitSearch(term);
                      },
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 8),
          ],
          SectionHeader(title: l10n.t('search_popular')),
          FutureBuilder<List<String>>(
            future: ref.read(catalogRepositoryProvider).getPopularSearches(),
            builder:
                (BuildContext context, AsyncSnapshot<List<String>> snapshot) {
              final List<String> popular = snapshot.data ?? const <String>[];
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Column(
                  children: <Widget>[
                    SkeletonBox(width: 160, height: 34, radius: 20),
                    SizedBox(height: 10),
                    SkeletonBox(width: 220, height: 34, radius: 20),
                  ],
                );
              }
              if (popular.isEmpty) {
                return Text(
                  l10n.t('type_to_search'),
                  style: const TextStyle(color: AppColors.muted),
                );
              }
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: popular
                    .map(
                      (String term) => ActionChip(
                        avatar: const Icon(Icons.trending_up, size: 16),
                        label: Text(term),
                        onPressed: () {
                          _controller.text = term;
                          _submitSearch(term);
                        },
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildResults(AppLocalizations l10n) {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  _loading
                      ? '…'
                      : l10n.t('results_found',
                          <String, String>{'count': '$_total'}),
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _openSort,
                icon: const Icon(LucideIcons.arrowUpDown, size: 17),
                label: Text(sortLabel(l10n, _query.sort),
                    style: const TextStyle(fontSize: 13)),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _openFilters,
                icon: const Icon(LucideIcons.slidersHorizontal, size: 17),
                label: Text(l10n.t('filter'),
                    style: const TextStyle(fontSize: 13)),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildResultBody(l10n)),
      ],
    );
  }

  Widget _buildResultBody(AppLocalizations l10n) {
    if (_loading) {
      return const SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: ProductGridSkeleton(count: 6),
      );
    }
    if (_failure != null && _items.isEmpty) {
      return ErrorState(
        message: _failure!.friendlyMessage(l10n),
        onRetry: () => _load(reset: true),
      );
    }
    if (_items.isEmpty) {
      return EmptyState(
        icon: LucideIcons.searchX,
        title: l10n.t('no_results_title'),
        body: l10n.t('no_results_body'),
        actionLabel: l10n.t('clear_all'),
        onAction: () {
          setState(() => _query = ProductQuery(search: _query.search));
          _load(reset: true);
        },
      );
    }
    return GridView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      gridDelegate: productGridDelegate(context, footer: false),
      itemCount: _items.length + (_loadingMore ? 1 : 0),
      itemBuilder: (BuildContext context, int index) {
        if (index >= _items.length) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        return ProductCard(
          product: _items[index],
          onTap: () {
            final Product tapped = _items[index];
            final String q = _controller.text.trim();
            if (q.isNotEmpty) {
              unawaited(ref
                  .read(apiClientProvider)
                  .post('/search/events/click', data: <String, dynamic>{
                'product_id': tapped.id,
                'query': q,
              }).catchError((Object _) => null));
            }
            context.push('/product/${tapped.routeId}');
          },
          showCompareToggle: true,
          onCompareToggle: () async {
            final Product p = _items[index];
            final bool ok = await ref.read(compareProvider.notifier).toggle(p);
            if (!mounted) return;
            if (!ok) showAppSnack(context, l10n.t('compare_full'));
          },
        );
      },
    );
  }
}
