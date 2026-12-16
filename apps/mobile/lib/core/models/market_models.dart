// Hand-written immutable models with tolerant parsing.
// The API contract tolerates several key spellings (price_minor /
// current_price_minor / sale_price_minor, rating / avg_rating, ...) so the
// client keeps working even if the backend adds fields. Money is always
// integer minor units (centimes) and is only ever *displayed* here —
// authoritative totals always come from the backend.

Map<String, dynamic> _map(dynamic v) => v is Map
    ? v.map((dynamic k, dynamic val) => MapEntry('$k', val))
    : <String, dynamic>{};

List<dynamic> _list(dynamic v) => v is List ? v : <dynamic>[];

int _int(dynamic v, [int fallback = 0]) {
  if (v is num) return v.toInt();
  if (v is String)
    return int.tryParse(v) ?? (double.tryParse(v)?.toInt() ?? fallback);
  return fallback;
}

double _double(dynamic v, [double fallback = 0]) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? fallback;
  return fallback;
}

double? _doubleOrNull(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

String _str(dynamic v, [String fallback = '']) =>
    v == null ? fallback : v.toString();

String _id(dynamic v) => v == null ? '' : v.toString();

bool _bool(dynamic v, [bool fallback = false]) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) return v == 'true' || v == '1';
  return fallback;
}

DateTime? _date(dynamic v) {
  if (v == null) return null;
  return DateTime.tryParse(v.toString());
}

int _firstInt(Map<String, dynamic> m, List<String> keys) {
  for (final String k in keys) {
    if (m[k] != null) return _int(m[k]);
  }
  return 0;
}

double _firstDouble(Map<String, dynamic> m, List<String> keys) {
  for (final String k in keys) {
    if (m[k] != null) return _double(m[k]);
  }
  return 0;
}

String _firstStr(Map<String, dynamic> m, List<String> keys) {
  for (final String k in keys) {
    if (m[k] != null && m[k].toString().isNotEmpty) return m[k].toString();
  }
  return '';
}

Map<String, String> _strMap(dynamic v) {
  final Map<String, String> out = <String, String>{};
  if (v is Map) {
    v.forEach((dynamic k, dynamic val) {
      if (val is Map || val is List) return;
      out['$k'] = val.toString();
    });
  }
  return out;
}

List<String> _imageUrls(dynamic v) {
  final List<String> out = <String>[];
  for (final dynamic item in _list(v)) {
    if (item is String && item.isNotEmpty) {
      out.add(item);
    } else if (item is Map) {
      final Map<String, dynamic> m = _map(item);
      final String url = _firstStr(
          m, <String>['url', 'image_url', 'src', 'thumbnail', 'path']);
      if (url.isNotEmpty) out.add(url);
    }
  }
  return out;
}

/// Extracts a list payload from `{items:[...]}`, `{data:[...]}`, `{products:[...]}`
/// or a raw JSON array.
List<dynamic> extractList(dynamic body) {
  dynamic current = body;
  if (current is Map) {
    final Map<String, dynamic> m = _map(current);
    if (m.containsKey('data') && m['data'] is Map) current = m['data'];
  }
  if (current is List) return current;
  if (current is Map) {
    final Map<String, dynamic> m = _map(current);
    for (final String k in <String>[
      'items',
      'results',
      'products',
      'data',
      'orders',
      'categories',
      'stores'
    ]) {
      if (m[k] is List) return m[k] as List<dynamic>;
    }
  }
  return <dynamic>[];
}

/// Current UI locale code used when resolving backend localized maps
/// (`{en, fr, ar}`). Set from the app widget on every build.
class ApiLocale {
  ApiLocale._();
  static String code = 'en';
}

/// Resolves a backend localized value: maps (`{en,fr,ar}`) pick the current
/// locale with en→fr→ar fallback (mirrors backend `localized()`), plain
/// strings pass through, anything else becomes ''.
String localizedString(dynamic v, [String? locale]) {
  if (v is String) return v;
  if (v is Map) {
    final Map<String, dynamic> m = _map(v);
    final String lang = locale ?? ApiLocale.code;
    for (final String key in <String>[lang, 'en', 'fr', 'ar']) {
      final dynamic val = m[key];
      if (val != null && val.toString().isNotEmpty) return val.toString();
    }
    for (final dynamic val in m.values) {
      if (val != null && val.toString().isNotEmpty) return val.toString();
    }
  }
  return '';
}

dynamic unwrapData(dynamic body) {
  if (body is Map) {
    final Map<String, dynamic> m = _map(body);
    if (m.containsKey('data')) return m['data'];
  }
  return body;
}

class SellerRef {
  const SellerRef({
    this.id = '',
    this.name = '',
    this.slug = '',
    this.avatarUrl = '',
    this.rating = 0,
    this.verified = false,
  });

  final String id;
  final String name;
  final String slug;
  final String avatarUrl;
  final double rating;
  final bool verified;

  factory SellerRef.fromJson(Map<String, dynamic> json) {
    return SellerRef(
      id: _id(json['id']),
      name: _firstStr(json, <String>['name', 'store_name', 'seller_name']),
      slug: _firstStr(json, <String>['slug', 'store_slug']),
      avatarUrl:
          _firstStr(json, <String>['avatar_url', 'logo_url', 'image_url']),
      rating: _firstDouble(json, <String>['rating', 'avg_rating']),
      verified: _bool(json['verified'] ?? json['is_verified']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'slug': slug,
        'avatar_url': avatarUrl,
        'rating': rating,
        'verified': verified,
      };
}

class BrandRef {
  const BrandRef({this.id = '', this.name = '', this.slug = ''});
  final String id;
  final String name;
  final String slug;

  factory BrandRef.fromJson(Map<String, dynamic> json) => BrandRef(
        id: _id(json['id']),
        name: _firstStr(json, <String>['name', 'brand_name']),
        slug: _str(json['slug']),
      );

  Map<String, dynamic> toJson() =>
      <String, dynamic>{'id': id, 'name': name, 'slug': slug};
}

class Category {
  const Category({
    this.id = '',
    this.name = '',
    this.slug = '',
    this.imageUrl = '',
    this.icon = '',
    this.productCount = 0,
    this.children = const <Category>[],
  });

  final String id;
  final String name;
  final String slug;
  final String imageUrl;

  /// Optional icon slug from the API (e.g. "smartphone"); mapped to a
  /// Material icon by CategoryIcon when no image is present.
  final String icon;
  final int productCount;
  final List<Category> children;

  factory Category.fromJson(Map<String, dynamic> json) => Category(
        id: _id(json['id']),
        name: json['names'] != null
            ? localizedString(json['names'])
            : _firstStr(json, <String>['name', 'title']),
        slug: _str(json['slug']),
        icon: _str(json['icon']),
        imageUrl: _firstStr(
            json, <String>['image_url', 'image', 'thumbnail_url', 'icon_url']),
        productCount: _firstInt(
            json, <String>['product_count', 'products_count', 'count']),
        children: _list(json['children'])
            .map((dynamic e) => Category.fromJson(_map(e)))
            .toList(),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'slug': slug,
        'image_url': imageUrl,
        'product_count': productCount,
      };
}

class ProductVariant {
  const ProductVariant({
    this.id = '',
    this.name = '',
    this.sku = '',
    this.priceMinor = 0,
    this.oldPriceMinor = 0,
    this.stock = 0,
    this.imageUrl = '',
    this.attributes = const <String, String>{},
    this.isDefault = false,
    this.isActive = true,
  });

  final String id;
  final String name;
  final String sku;
  final int priceMinor;
  final int oldPriceMinor;
  final int stock;
  final String imageUrl;
  final Map<String, String> attributes;
  final bool isDefault;
  final bool isActive;

  bool get inStock => isActive && stock > 0;

  factory ProductVariant.fromJson(Map<String, dynamic> json) => ProductVariant(
        id: _id(json['id']),
        name: _firstStr(json, <String>['name', 'title', 'label']),
        sku: _str(json['sku']),
        priceMinor: _firstInt(json, <String>[
          'price_minor',
          'current_price_minor',
          'sale_price_minor',
          'price',
        ]),
        oldPriceMinor: _firstInt(json, <String>[
          'compare_at_minor',
          'compare_at_price_minor',
          'old_price_minor',
          'original_price_minor',
          'mrp_minor',
        ]),
        stock: _firstInt(json, <String>['stock_quantity', 'stock', 'quantity']),
        imageUrl: _firstStr(json, <String>['image_url', 'image']),
        attributes: _strMap(json['attributes']),
        isDefault: _bool(json['is_default']),
        isActive: json['is_active'] == null ? true : _bool(json['is_active']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'sku': sku,
        'price_minor': priceMinor,
        'compare_at_minor': oldPriceMinor,
        'stock_quantity': stock,
        'image_url': imageUrl,
        'attributes': attributes,
        'is_default': isDefault,
        'is_active': isActive,
      };
}

class ProductMediaItem {
  const ProductMediaItem({
    this.url = '',
    this.variantId = '',
    this.isPrimary = false,
    this.altText = '',
  });

  final String url;
  final String variantId;
  final bool isPrimary;
  final String altText;

  factory ProductMediaItem.fromJson(Map<String, dynamic> json) =>
      ProductMediaItem(
        url: _str(json['url']),
        variantId: _id(json['variant_id']),
        isPrimary: _bool(json['is_primary']),
        altText: _str(json['alt_text']),
      );
}

class Product {
  const Product({
    this.id = '',
    this.slug = '',
    this.name = '',
    this.description = '',
    this.priceMinor = 0,
    this.oldPriceMinor = 0,
    this.images = const <String>[],
    this.mediaItems = const <ProductMediaItem>[],
    this.thumbnail = '',
    this.rating = 0,
    this.ratingCount = 0,
    this.stock = 0,
    this.stockDeclared = false,
    this.seller = const SellerRef(),
    this.brand = const BrandRef(),
    this.category = const Category(),
    this.variants = const <ProductVariant>[],
    this.attributes = const <String, String>{},
    this.badges = const <String>[],
    this.deliveryMinDays,
    this.deliveryMaxDays,
    this.deliveryEstimateText = '',
    this.soldCount = 0,
    this.isFeatured = false,
    this.createdAt,
  });

  final String id;
  final String slug;
  final String name;
  final String description;
  final int priceMinor;
  final int oldPriceMinor;
  final List<String> images;
  final List<ProductMediaItem> mediaItems;
  final String thumbnail;
  final double rating;
  final int ratingCount;
  final int stock;

  /// Whether the backend actually reported a stock number. When false we
  /// treat the product as in stock (status flags may still say otherwise).
  final bool stockDeclared;
  final SellerRef seller;
  final BrandRef brand;
  final Category category;
  final List<ProductVariant> variants;
  final Map<String, String> attributes;
  final List<String> badges;
  final int? deliveryMinDays;
  final int? deliveryMaxDays;
  final String deliveryEstimateText;
  final int soldCount;
  final bool isFeatured;
  final DateTime? createdAt;

  String get imageUrl {
    if (images.isNotEmpty) return images.first;
    return thumbnail;
  }

  /// Gallery ordered for the selected variant: variant-specific photos first,
  /// then the primary cover, then every remaining photo (all remain viewable).
  List<String> galleryImages(String variantId) {
    if (mediaItems.isEmpty) {
      return images.where((String u) => u.isNotEmpty).toList();
    }
    final List<String> out = <String>[];
    void add(String u) {
      if (u.isNotEmpty && !out.contains(u)) out.add(u);
    }

    if (variantId.isNotEmpty) {
      for (final ProductMediaItem m in mediaItems) {
        if (m.variantId == variantId) add(m.url);
      }
    }
    for (final ProductMediaItem m in mediaItems) {
      if (m.isPrimary) add(m.url);
    }
    for (final ProductMediaItem m in mediaItems) {
      add(m.url);
    }
    return out;
  }

  bool get inStock => !stockDeclared || stock > 0;

  int get discountPercent {
    if (oldPriceMinor <= priceMinor || oldPriceMinor <= 0) return 0;
    return ((1 - priceMinor / oldPriceMinor) * 100).round();
  }

  bool get hasDiscount => discountPercent > 0;

  String get routeId => slug.isNotEmpty ? slug : id;

  factory Product.fromJson(Map<String, dynamic> raw) {
    Map<String, dynamic> json = raw;
    if (raw['product'] is Map) json = _map(raw['product']);

    final SellerRef seller = json['seller'] is Map
        ? SellerRef.fromJson(_map(json['seller']))
        : json['store'] is Map
            ? SellerRef.fromJson(_map(json['store']))
            : SellerRef(
                id: _id(json['seller_id']),
                name: _str(json['seller_name']),
                slug: _str(json['seller_slug']),
              );
    final BrandRef brand = json['brand'] is Map
        ? BrandRef.fromJson(_map(json['brand']))
        : BrandRef(id: _id(json['brand_id']), name: _str(json['brand_name']));
    final Category category = json['category'] is Map
        ? Category.fromJson(_map(json['category']))
        : Category(
            id: _id(json['category_id']), name: _str(json['category_name']));

    // Backend shape: media[] + variants[]; no top-level stock/compare fields.
    final List<ProductMediaItem> mediaItems = _list(json['media'])
        .map((dynamic e) => e is Map
            ? ProductMediaItem.fromJson(_map(e))
            : e is String
                ? ProductMediaItem(url: e)
                : const ProductMediaItem())
        .where((ProductMediaItem m) => m.url.isNotEmpty)
        .toList();
    List<String> images =
        mediaItems.map((ProductMediaItem m) => m.url).toList();
    if (images.isEmpty) images = _imageUrls(json['media']);
    if (images.isEmpty) images = _imageUrls(json['images']);
    if (images.isEmpty && json['image_url'] is String) {
      images.add(json['image_url'] as String);
    }
    if (images.isEmpty && json['image'] is String) {
      images.add(json['image'] as String);
    }

    final List<ProductVariant> variants = _list(json['variants'])
        .map((dynamic e) => ProductVariant.fromJson(_map(e)))
        .toList();
    final List<ProductVariant> activeVariants =
        variants.where((ProductVariant v) => v.isActive).toList();

    final bool hasStock = json['stock'] != null ||
        json['stock_quantity'] != null ||
        json['quantity_available'] != null;
    final String status = _str(json['status']).toLowerCase();
    final bool declaredOut = status == 'out_of_stock' || status == 'sold_out';
    int stock = declaredOut
        ? 0
        : _firstInt(
            json, <String>['stock', 'stock_quantity', 'quantity_available']);
    bool stockDeclared = hasStock || declaredOut;
    int derivedPrice = 0;
    int derivedOldPrice = 0;
    if (activeVariants.isNotEmpty) {
      stock = activeVariants.fold<int>(
          0, (int sum, ProductVariant v) => sum + v.stock);
      stockDeclared = true;
      derivedPrice = activeVariants.first.priceMinor;
      for (final ProductVariant v in activeVariants) {
        if (v.priceMinor < derivedPrice) derivedPrice = v.priceMinor;
      }
    }
    final int topPrice = _firstInt(json, <String>[
      'price_minor',
      'current_price_minor',
      'sale_price_minor',
      'discounted_price_minor',
      'price',
    ]);
    final int topOldPrice = _firstInt(json, <String>[
      'compare_at_minor',
      'old_price_minor',
      'compare_at_price_minor',
      'original_price_minor',
      'mrp_minor',
      'regular_price_minor',
    ]);
    if (activeVariants.isNotEmpty) {
      // Pair compare-at with the variant matching the displayed price
      // (backend top price_minor is the min active variant price), so
      // the strikethrough/-%% badge always belongs to that same variant.
      final int displayedPrice = topPrice > 0 ? topPrice : derivedPrice;
      ProductVariant? match;
      for (final ProductVariant v in activeVariants) {
        if (v.priceMinor == displayedPrice && v.oldPriceMinor > v.priceMinor) {
          if (v.isDefault) {
            match = v;
            break;
          }
          match ??= v;
        }
      }
      match ??= activeVariants.firstWhere(
        (ProductVariant v) => v.isDefault && v.oldPriceMinor > v.priceMinor,
        orElse: () => activeVariants.first,
      );
      if (match.oldPriceMinor > match.priceMinor) {
        derivedOldPrice = match.oldPriceMinor;
      }
    }

    return Product(
      id: _id(json['id']),
      slug: _str(json['slug']),
      name: localizedString(json['title'] ?? json['name']),
      description: localizedString(json['description']),
      priceMinor: topPrice > 0 ? topPrice : derivedPrice,
      oldPriceMinor: topOldPrice > 0 ? topOldPrice : derivedOldPrice,
      images: images,
      mediaItems: mediaItems,
      thumbnail:
          _firstStr(json, <String>['thumbnail', 'thumbnail_url', 'image_url']),
      rating: _firstDouble(
          json, <String>['avg_rating', 'rating', 'average_rating']),
      ratingCount: _firstInt(json, <String>[
        'rating_count',
        'reviews_count',
        'ratings_count',
        'review_count'
      ]),
      stock: declaredOut ? 0 : stock,
      stockDeclared: stockDeclared,
      seller: seller,
      brand: brand,
      category: category,
      variants: variants,
      attributes: _strMap(json['attributes']),
      badges: _list(json['badges']).map((dynamic e) => e.toString()).toList(),
      deliveryMinDays: json['delivery_min_days'] != null
          ? _int(json['delivery_min_days'])
          : null,
      deliveryMaxDays: json['delivery_max_days'] != null
          ? _int(json['delivery_max_days'])
          : null,
      deliveryEstimateText: _firstStr(json, <String>[
        'delivery_estimate',
        'delivery_time',
        'delivery_eta',
      ]),
      soldCount: _firstInt(json, <String>['sold_count', 'sales_count']),
      isFeatured: _bool(json['is_featured']),
      createdAt: _date(json['created_at']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'slug': slug,
        'title': name,
        'name': name,
        'description': description,
        'price_minor': priceMinor,
        'compare_at_minor': oldPriceMinor,
        'media': mediaItems.isNotEmpty
            ? mediaItems
                .map((ProductMediaItem m) => <String, dynamic>{
                      'url': m.url,
                      'variant_id': m.variantId,
                      'is_primary': m.isPrimary,
                      'alt_text': m.altText,
                    })
                .toList()
            : images.map((String u) => <String, dynamic>{'url': u}).toList(),
        'images': images,
        'thumbnail': thumbnail,
        'avg_rating': rating,
        'rating_count': ratingCount,
        'stock': stock,
        'stock_declared': stockDeclared,
        'seller': seller.toJson(),
        'brand': brand.toJson(),
        'category': category.toJson(),
        'variants': variants.map((ProductVariant v) => v.toJson()).toList(),
        'attributes': attributes,
        'badges': badges,
        'sold_count': soldCount,
        'is_featured': isFeatured,
      };
}

class ProductPage {
  const ProductPage({
    required this.items,
    this.total = 0,
    this.page = 1,
    this.limit = 20,
  });

  final List<Product> items;
  final int total;
  final int page;
  final int limit;

  bool get hasMore => items.length + (page - 1) * limit < total;

  factory ProductPage.fromJson(dynamic body, {int page = 1, int limit = 20}) {
    int total = 0;
    int pg = page;
    int lm = limit;
    if (body is Map) {
      final Map<String, dynamic> m =
          _map(unwrapData(body) is Map ? _map(unwrapData(body)) : body);
      total = _firstInt(m, <String>['total', 'total_count', 'count']);
      pg = _int(m['page'], page);
      lm = _int(m['limit'], limit);
    }
    final List<dynamic> raw = extractList(body);
    final List<Product> items = raw
        .map((dynamic e) => Product.fromJson(_map(e)))
        .where((Product p) => p.id.isNotEmpty || p.name.isNotEmpty)
        .toList();
    if (total == 0) total = items.length;
    return ProductPage(items: items, total: total, page: pg, limit: lm);
  }
}

class Promotion {
  const Promotion({
    this.id = '',
    this.title = '',
    this.subtitle = '',
    this.imageUrl = '',
    this.linkType = '',
    this.linkValue = '',
  });

  final String id;
  final String title;
  final String subtitle;
  final String imageUrl;
  final String linkType;
  final String linkValue;

  factory Promotion.fromJson(Map<String, dynamic> json) {
    final String linkUrl =
        _firstStr(json, <String>['link_url', 'link_value', 'url']);
    String linkType = _firstStr(json, <String>['link_type', 'action_type']);
    String linkValue = _firstStr(
        json, <String>['link_value', 'category_slug', 'product_id', 'slug']);
    if (linkUrl.isNotEmpty) {
      // Backend banners carry link_url like "/collections/everyday-tech?…".
      final String path = linkUrl.split('?').first;
      final List<String> segments =
          path.split('/').where((String s) => s.isNotEmpty).toList();
      if (segments.length >= 2 && segments[0] == 'products') {
        if (linkType.isEmpty) linkType = 'product';
        if (linkValue.isEmpty) linkValue = segments[1];
      } else if (segments.length >= 2 && segments[0] == 'collections') {
        if (linkType.isEmpty) linkType = 'category';
        if (linkValue.isEmpty) linkValue = segments[1];
      }
      if (linkValue.isEmpty) linkValue = linkUrl;
    }
    return Promotion(
      id: _id(json['id']),
      title: localizedString(json['title'] ?? json['name'] ?? json['heading']),
      subtitle: json['subtitle'] != null
          ? localizedString(json['subtitle'])
          : localizedString(json['description']),
      imageUrl: _firstStr(
          json, <String>['image_url', 'image', 'banner_url', 'thumbnail_url']),
      linkType: linkType,
      linkValue: linkValue,
    );
  }
}

class HomeCollection {
  const HomeCollection({
    this.id = '',
    this.title = '',
    this.description = '',
    this.imageUrl = '',
    this.categoryId = '',
    this.categorySlug = '',
    this.query = '',
    this.products = const <Product>[],
  });

  final String id;
  final String title;
  final String description;
  final String imageUrl;
  final String categoryId;
  final String categorySlug;
  final String query;
  final List<Product> products;

  factory HomeCollection.fromJson(Map<String, dynamic> json) => HomeCollection(
        id: _id(json['id']),
        title: localizedString(json['title'] ?? json['name']),
        description: localizedString(json['description']),
        imageUrl:
            _firstStr(json, <String>['image_url', 'image', 'thumbnail_url']),
        categoryId: _id(json['category_id']),
        categorySlug: _str(json['category_slug']),
        query: _str(json['search_query']),
        products: _list(json['products'])
            .map((dynamic e) => Product.fromJson(_map(e)))
            .toList(),
      );
}

class Store {
  const Store({
    this.id = '',
    this.name = '',
    this.slug = '',
    this.logoUrl = '',
    this.bannerUrl = '',
    this.description = '',
    this.rating = 0,
    this.ratingCount = 0,
    this.productsCount = 0,
    this.followersCount = 0,
    this.city = '',
    this.verified = false,
    this.isFollowing = false,
  });

  final String id;
  final String name;
  final String slug;
  final String logoUrl;
  final String bannerUrl;
  final String description;
  final double rating;
  final int ratingCount;
  final int productsCount;
  final int followersCount;
  final String city;
  final bool verified;
  final bool isFollowing;

  factory Store.fromJson(Map<String, dynamic> json) => Store(
        id: _id(json['id']),
        name: localizedString(json['store_name'] ?? json['name']),
        slug: _str(json['slug']),
        logoUrl:
            _firstStr(json, <String>['logo_url', 'avatar_url', 'image_url']),
        bannerUrl:
            _firstStr(json, <String>['banner_url', 'cover_url', 'banner']),
        description: localizedString(json['description']),
        rating: _firstDouble(json, <String>['avg_rating', 'rating']),
        ratingCount: _firstInt(json, <String>['rating_count', 'reviews_count']),
        productsCount:
            _firstInt(json, <String>['product_count', 'products_count']),
        followersCount: _firstInt(
            json, <String>['followers_count', 'follower_count', 'followers']),
        city: _firstStr(json, <String>['city', 'wilaya', 'location']),
        verified: _bool(json['verified'] ?? json['is_verified']),
        isFollowing: _bool(json['is_following']),
      );
}

class HomeData {
  const HomeData({
    this.promotions = const <Promotion>[],
    this.categories = const <Category>[],
    this.pickedForYou = const <Product>[],
    this.trending = const <Product>[],
    this.limitedOffers = const <Product>[],
    this.collections = const <HomeCollection>[],
    this.stores = const <Store>[],
    this.heroTitle = '',
    this.heroSubtitle = '',
  });

  final List<Promotion> promotions;
  final List<Category> categories;
  final List<Product> pickedForYou;
  final List<Product> trending;
  final List<Product> limitedOffers;
  final List<HomeCollection> collections;
  final List<Store> stores;
  final String heroTitle;
  final String heroSubtitle;

  static List<Product> _products(Map<String, dynamic> m, String key) =>
      _list(m[key]).map((dynamic e) => Product.fromJson(_map(e))).toList();

  factory HomeData.fromJson(dynamic body) {
    final Map<String, dynamic> m = _map(unwrapData(body));
    List<Product> section(List<String> keys) {
      for (final String k in keys) {
        if (m[k] is List) return _products(m, k);
      }
      return <Product>[];
    }

    final List<Promotion> promotions =
        _list(m['promotions'] ?? m['hero'] ?? m['banners'] ?? m['carousel'])
            .map((dynamic e) => Promotion.fromJson(_map(e)))
            .toList();

    return HomeData(
      promotions: promotions,
      categories: _list(m['categories'])
          .map((dynamic e) => Category.fromJson(_map(e)))
          .toList(),
      pickedForYou: section(<String>[
        'picked_for_you',
        'picked_for_day',
        'featured_products',
        'featured'
      ]),
      trending: section(
          <String>['trending', 'trending_products', 'popular_products']),
      limitedOffers:
          section(<String>['limited_offers', 'offers', 'deals', 'limited']),
      collections: _list(m['collections'])
          .map((dynamic e) => HomeCollection.fromJson(_map(e)))
          .toList(),
      stores: _list(m['stores'] ?? m['featured_stores'])
          .map((dynamic e) => Store.fromJson(_map(e)))
          .toList(),
      heroTitle: _firstStr(m, <String>['hero_title']),
      heroSubtitle: _firstStr(m, <String>['hero_subtitle']),
    );
  }
}

class CartItem {
  const CartItem({
    this.id = '',
    this.productId = '',
    this.variantId = '',
    this.product,
    this.quantity = 1,
    this.unitPriceMinor = 0,
    this.lineTotalMinor = 0,
    this.sellerId = '',
    this.sellerName = '',
    this.inStock = true,
  });

  final String id;
  final String productId;
  final String variantId;
  final Product? product;
  final int quantity;
  final int unitPriceMinor;
  final int lineTotalMinor;
  final String sellerId;
  final String sellerName;

  /// Backend per-line availability (`in_stock` in cart_out).
  final bool inStock;

  String get name => product?.name ?? '';
  String get imageUrl => product?.imageUrl ?? '';

  int get computedLineTotal => unitPriceMinor * quantity;

  factory CartItem.fromJson(Map<String, dynamic> json) {
    final Product? product =
        json['product'] is Map ? Product.fromJson(_map(json['product'])) : null;
    final Map<String, dynamic> sellerMap =
        json['seller'] is Map ? _map(json['seller']) : <String, dynamic>{};
    final Map<String, dynamic> variantMap =
        json['variant'] is Map ? _map(json['variant']) : <String, dynamic>{};
    final String productId =
        _firstStr(json, <String>['product_id', 'productId']);
    final String sellerIdFromProduct = product?.seller.id ?? '';
    final String sellerNameFromProduct = product?.seller.name ?? '';
    return CartItem(
      id: _id(json['id'] ?? json['cart_item_id']),
      productId: productId.isNotEmpty ? productId : (product?.id ?? ''),
      variantId: _str(json['variant_id'] ?? variantMap['id']),
      product: product,
      quantity: _firstInt(json, <String>['quantity', 'qty']),
      unitPriceMinor: _firstInt(json, <String>[
        'unit_price_minor',
        'price_minor',
        'current_price_minor',
      ]),
      lineTotalMinor: _firstInt(json, <String>[
        'line_total_minor',
        'total_minor',
        'subtotal_minor',
      ]),
      sellerId: _str(sellerMap['id']).isNotEmpty
          ? _str(sellerMap['id'])
          : (sellerIdFromProduct.isNotEmpty
              ? sellerIdFromProduct
              : _id(json['seller_id'] ?? product?.seller.id)),
      sellerName: _firstStr(sellerMap, <String>['name', 'store_name']) != ''
          ? _firstStr(sellerMap, <String>['name', 'store_name'])
          : (sellerNameFromProduct.isNotEmpty
              ? sellerNameFromProduct
              : _str(json['seller_name'])),
      inStock: json['in_stock'] == null ? true : _bool(json['in_stock']),
    );
  }
}

class CartGroup {
  const CartGroup({
    this.sellerId = '',
    this.sellerName = '',
    this.sellerSlug = '',
    required this.items,
    this.deliveryFeeMinor = 0,
    this.discountMinor = 0,
    this.explicitSubtotalMinor = 0,
    this.explicitTotalMinor = 0,
  });

  final String sellerId;
  final String sellerName;
  final String sellerSlug;
  final List<CartItem> items;

  /// Backend per-seller figures from checkout preview (0 when absent).
  final int deliveryFeeMinor;
  final int discountMinor;
  final int explicitSubtotalMinor;
  final int explicitTotalMinor;

  int get computedSubtotalMinor => items.fold<int>(
      0,
      (int sum, CartItem i) =>
          sum +
          (i.lineTotalMinor > 0 ? i.lineTotalMinor : i.computedLineTotal));

  int get subtotalMinor =>
      explicitSubtotalMinor > 0 ? explicitSubtotalMinor : computedSubtotalMinor;

  int get totalMinor => explicitTotalMinor > 0
      ? explicitTotalMinor
      : subtotalMinor - discountMinor + deliveryFeeMinor;

  int get itemCount =>
      items.fold<int>(0, (int s, CartItem i) => s + i.quantity);
}

class CartTotals {
  const CartTotals({
    this.subtotalMinor = 0,
    this.discountMinor = 0,
    this.shippingMinor = 0,
    this.taxMinor = 0,
    this.totalMinor = 0,
    this.couponCode = '',
  });

  final int subtotalMinor;
  final int discountMinor;
  final int shippingMinor;
  final int taxMinor;
  final int totalMinor;
  final String couponCode;

  factory CartTotals.fromJson(Map<String, dynamic> json) => CartTotals(
        subtotalMinor: _firstInt(json, <String>['subtotal_minor', 'subtotal']),
        discountMinor: _firstInt(json, <String>['discount_minor', 'discount']),
        shippingMinor: _firstInt(json, <String>[
          'delivery_fee_minor',
          'shipping_minor',
          'delivery_minor',
          'shipping',
        ]),
        taxMinor: _firstInt(json, <String>['tax_minor', 'tax']),
        totalMinor: _firstInt(json, <String>['total_minor', 'total']),
        couponCode: _str(json['coupon_code']),
      );

  static const CartTotals empty = CartTotals();
}

class Cart {
  const Cart({
    required this.items,
    this.groups,
    this.totals = CartTotals.empty,
  });

  final List<CartItem> items;
  final List<CartGroup>? groups;
  final CartTotals totals;

  /// Groups by seller — either as returned by the backend or derived
  /// from the flat item list (never for pricing, only for display layout).
  List<CartGroup> get groupedItems {
    if (groups != null && groups!.isNotEmpty) return groups!;
    final Map<String, CartGroup> bySeller = <String, CartGroup>{};
    final List<String> order = <String>[];
    for (final CartItem item in items) {
      final String key = item.sellerId.isNotEmpty
          ? item.sellerId
          : (item.sellerName.isNotEmpty ? item.sellerName : 'other');
      if (!bySeller.containsKey(key)) {
        bySeller[key] = CartGroup(
          sellerId: item.sellerId,
          sellerName: item.sellerName,
          items: <CartItem>[],
        );
        order.add(key);
      }
      bySeller[key]!.items.add(item);
    }
    return order.map((String k) => bySeller[k]!).toList();
  }

  int get itemCount =>
      items.fold<int>(0, (int s, CartItem i) => s + i.quantity);

  /// Fallback local math used only when the backend omitted totals.
  int get computedSubtotalMinor => items.fold<int>(
      0,
      (int sum, CartItem i) =>
          sum +
          (i.lineTotalMinor > 0 ? i.lineTotalMinor : i.computedLineTotal));

  factory Cart.fromJson(dynamic body) {
    final Map<String, dynamic> m = _map(unwrapData(body));
    final List<CartGroup> parsedGroups = <CartGroup>[];
    final List<CartItem> allItems = <CartItem>[];

    final List<dynamic> rawGroups =
        _list(m['groups'] ?? m['seller_groups'] ?? m['by_seller']);
    for (final dynamic g in rawGroups) {
      final Map<String, dynamic> gm = _map(g);
      final Map<String, dynamic> seller =
          gm['seller'] is Map ? _map(gm['seller']) : <String, dynamic>{};
      final List<CartItem> items = _list(gm['items'])
          .map((dynamic e) => CartItem.fromJson(_map(e)))
          .toList();
      allItems.addAll(items);
      parsedGroups.add(CartGroup(
        sellerId: _firstStr(seller, <String>['id']) != ''
            ? _firstStr(seller, <String>['id'])
            : _id(gm['seller_id']),
        sellerName: _firstStr(seller, <String>['name']) != ''
            ? _firstStr(seller, <String>['name'])
            : _str(gm['seller_name']),
        sellerSlug: _str(seller['slug']),
        items: items,
        deliveryFeeMinor:
            _firstInt(gm, <String>['delivery_fee_minor', 'shipping_minor']),
        discountMinor: _int(gm['discount_minor']),
        explicitSubtotalMinor: _int(gm['subtotal_minor']),
        explicitTotalMinor: _int(gm['total_minor']),
      ));
    }

    List<CartItem> items = allItems;
    if (items.isEmpty) {
      items = _list(m['items'])
          .map((dynamic e) => CartItem.fromJson(_map(e)))
          .toList();
    }

    CartTotals totals = m['totals'] is Map
        ? CartTotals.fromJson(_map(m['totals']))
        : CartTotals.fromJson(m);
    if (totals.couponCode.isEmpty && m['coupon_code'] != null) {
      totals = CartTotals(
        subtotalMinor: totals.subtotalMinor,
        discountMinor: totals.discountMinor,
        shippingMinor: totals.shippingMinor,
        taxMinor: totals.taxMinor,
        totalMinor: totals.totalMinor,
        couponCode: m['coupon_code'].toString(),
      );
    }
    return Cart(
      items: items,
      groups: parsedGroups.isEmpty ? null : parsedGroups,
      totals: totals,
    );
  }

  static const Cart empty = Cart(items: <CartItem>[]);
}

class DeliveryOption {
  const DeliveryOption({
    this.code = '',
    this.name = '',
    this.priceMinor = 0,
    this.etaText = '',
    this.minDays,
    this.maxDays,
  });

  final String code;
  final String name;
  final int priceMinor;
  final String etaText;
  final int? minDays;
  final int? maxDays;

  factory DeliveryOption.fromJson(Map<String, dynamic> json) => DeliveryOption(
        code: _firstStr(json, <String>['code', 'id', 'method']),
        name: _firstStr(json, <String>['name', 'label', 'title']),
        priceMinor:
            _firstInt(json, <String>['price_minor', 'cost_minor', 'price']),
        etaText:
            _firstStr(json, <String>['eta', 'eta_text', 'delivery_estimate']),
        minDays: json['min_days'] != null ? _int(json['min_days']) : null,
        maxDays: json['max_days'] != null ? _int(json['max_days']) : null,
      );
}

class CheckoutPreview {
  const CheckoutPreview({
    this.totals = CartTotals.empty,
    this.deliveryOptions = const <DeliveryOption>[],
    this.paymentMethods = const <String>[],
    this.items = const <CartItem>[],
    this.groups = const <CartGroup>[],
    this.paymentMethod = '',
    this.deliveryMethod = '',
  });

  final CartTotals totals;
  final List<DeliveryOption> deliveryOptions;
  final List<String> paymentMethods;
  final List<CartItem> items;

  /// Per-seller groups with backend delivery fees (preview shape).
  final List<CartGroup> groups;
  final String paymentMethod;
  final String deliveryMethod;

  factory CheckoutPreview.fromJson(dynamic body) {
    final Map<String, dynamic> m = _map(unwrapData(body));
    // Backend preview: totals are flat at top level (subtotal_minor,
    // discount_minor, delivery_fee_minor, total_minor, coupon_code, ...)
    // plus groups/seller_groups. A nested "totals" object is also accepted.
    final CartTotals totals = m['totals'] is Map
        ? CartTotals.fromJson(_map(m['totals']))
        : CartTotals.fromJson(m);

    final List<dynamic> rawGroups = _list(m['groups'] ?? m['seller_groups']);
    final List<CartGroup> groups = <CartGroup>[];
    final List<CartItem> items = <CartItem>[];
    for (final dynamic g in rawGroups) {
      final Map<String, dynamic> gm = _map(g);
      final List<CartItem> groupItems = _list(gm['items']).map((dynamic e) {
        final Map<String, dynamic> im = _map(e);
        final String pid = _id(im['product_id']);
        final String title = localizedString(im['title']);
        return CartItem(
          productId: pid,
          variantId: _id(im['variant_id']),
          product: Product(
            id: pid,
            name: title,
            priceMinor: _int(im['unit_price_minor']),
          ),
          quantity: _firstInt(im, <String>['quantity', 'qty']),
          unitPriceMinor: _int(im['unit_price_minor']),
          lineTotalMinor:
              _firstInt(im, <String>['line_total_minor', 'total_minor']),
          sellerId: _id(gm['seller_id']),
        );
      }).toList();
      items.addAll(groupItems);
      groups.add(CartGroup(
        sellerId: _id(gm['seller_id']),
        items: groupItems,
        deliveryFeeMinor:
            _firstInt(gm, <String>['delivery_fee_minor', 'shipping_minor']),
        discountMinor: _int(gm['discount_minor']),
        explicitSubtotalMinor: _int(gm['subtotal_minor']),
        explicitTotalMinor: _int(gm['total_minor']),
      ));
    }
    if (items.isEmpty) {
      items.addAll(_list(m['items'])
          .map((dynamic e) => CartItem.fromJson(_map(e)))
          .toList());
    }

    return CheckoutPreview(
      totals: totals,
      deliveryOptions: _list(m['delivery_options'] ?? m['delivery_methods'])
          .map((dynamic e) => DeliveryOption.fromJson(_map(e)))
          .toList(),
      paymentMethods: _list(m['payment_methods'])
          .map((dynamic e) => e is Map
              ? _str(_map(e)['code'] ?? _map(e)['method'])
              : e.toString())
          .where((String s) => s.isNotEmpty)
          .toList(),
      items: items,
      groups: groups,
      paymentMethod: _str(m['payment_method']),
      deliveryMethod: _str(m['delivery_method']),
    );
  }
}

/// Extracts the numeric wilaya code from a stored '16 – Alger' label
/// (or returns [fallback] when none is present).
String wilayaCodeOf(String wilaya, [String fallback = '']) {
  final RegExpMatch? m = RegExp(r'^\s*(\d{1,2})\s*[–—-]\s*').firstMatch(wilaya);
  if (m == null) return fallback;
  return m.group(1)!.padLeft(2, '0');
}

/// Clean wilaya name without the code prefix ('Alger' from '16 – Alger').
String wilayaNameOf(String wilaya) {
  final RegExpMatch? m =
      RegExp(r'^\s*\d{1,2}\s*[–—-]\s*(.+)$').firstMatch(wilaya);
  return m != null ? m.group(1)!.trim() : wilaya;
}

class Address {
  const Address({
    this.id = '',
    this.label = '',
    this.fullName = '',
    this.phone = '',
    this.wilaya = '',
    this.wilayaCode = '',
    this.commune = '',
    this.line1 = '',
    this.line2 = '',
    this.postalCode = '',
    this.isDefault = false,
    this.lat,
    this.lng,
  });

  final String id;
  final String label;
  final String fullName;
  final String phone;
  final double? lat;
  final double? lng;

  /// Stored wilaya label as received ('Alger' or '16 – Alger').
  final String wilaya;
  final String wilayaCode;
  final String commune;
  final String line1;
  final String line2;
  final String postalCode;
  final bool isDefault;

  String get wilayaName => wilayaNameOf(wilaya);
  String get effectiveWilayaCode =>
      wilayaCode.isNotEmpty ? wilayaCode : wilayaCodeOf(wilaya);

  String get summary => <String>[
        line1,
        commune,
        wilayaName,
      ].where((String s) => s.isNotEmpty).join(', ');

  factory Address.fromJson(Map<String, dynamic> json) => Address(
        id: _id(json['id']),
        label: _firstStr(json, <String>['label', 'name']),
        fullName: _firstStr(json, <String>['full_name', 'recipient_name']),
        phone: _str(json['phone']),
        wilaya: _firstStr(json, <String>['wilaya', 'state', 'province']),
        wilayaCode: _str(json['wilaya_code']),
        commune: _firstStr(json, <String>['commune', 'city', 'town']),
        line1: _firstStr(json,
            <String>['address_line', 'line1', 'address_line1', 'address']),
        line2: _str(json['line2'] ?? json['address_line2']),
        postalCode: _str(json['postal_code']),
        isDefault: _bool(json['is_default']),
        lat: _doubleOrNull(json['lat'] ?? json['latitude']),
        lng: _doubleOrNull(json['lng'] ?? json['longitude']),
      );

  /// Backend AddressIn contract: `address_line` (required), clean `wilaya`
  /// name plus separate `wilaya_code`.
  Map<String, dynamic> toJson() {
    final Map<String, dynamic> out = <String, dynamic>{
      'label': label.isNotEmpty ? label : null,
      'full_name': fullName,
      'phone': phone,
      'wilaya': wilayaName,
      'commune': commune,
      'address_line':
          <String>[line1, line2].where((String s) => s.isNotEmpty).join(', '),
      'is_default': isDefault,
    };
    final String code = effectiveWilayaCode;
    if (code.isNotEmpty) out['wilaya_code'] = code;
    if (lat != null) out['lat'] = lat;
    if (lng != null) out['lng'] = lng;
    return out;
  }
}

class AppUser {
  const AppUser({
    this.id = '',
    this.name = '',
    this.email = '',
    this.phone = '',
    this.avatarUrl = '',
    this.language = '',
    this.role = 'customer',
    this.createdAt,
  });

  final String id;
  final String name;
  final String email;
  final String phone;
  final String avatarUrl;
  final String language;
  final String role;
  final DateTime? createdAt;

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: _id(json['id']),
        name: _firstStr(json, <String>['name', 'full_name']),
        email: _str(json['email']),
        phone: _str(json['phone']),
        avatarUrl: _firstStr(json, <String>['avatar_url', 'avatar']),
        language: _str(json['language'] ?? json['locale']),
        role: _str(json['role']).isNotEmpty ? _str(json['role']) : 'customer',
        createdAt: _date(json['created_at']),
      );
}

class OrderItem {
  const OrderItem({
    this.id = '',
    this.productId = '',
    this.variantId = '',
    this.name = '',
    this.imageUrl = '',
    this.variantName = '',
    this.sku = '',
    this.quantity = 1,
    this.unitPriceMinor = 0,
  });

  /// Order-item id (backend `id`/`order_item_id`) — required to review.
  final String id;
  final String productId;
  final String variantId;
  final String name;
  final String imageUrl;
  final String variantName;
  final String sku;
  final int quantity;
  final int unitPriceMinor;

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    final Product? product =
        json['product'] is Map ? Product.fromJson(_map(json['product'])) : null;
    final String pid = _firstStr(json, <String>['product_id']);
    // Backend snapshot: title is a localized map; variant is a snapshot map
    // {id, sku, name, attributes}.
    final String nm = localizedString(json['title'] ??
        json['title_snapshot'] ??
        json['name'] ??
        json['product_name']);
    final String img = _firstStr(json, <String>['image_url', 'image']);
    final Map<String, dynamic> variantSnap = json['variant_snapshot'] is Map
        ? _map(json['variant_snapshot'])
        : json['variant'] is Map
            ? _map(json['variant'])
            : <String, dynamic>{};
    String variantLabel =
        _firstStr(variantSnap, <String>['name', 'variant_name']);
    if (variantLabel.isEmpty && variantSnap['attributes'] is Map) {
      variantLabel = _strMap(variantSnap['attributes']).values.join(' · ');
    }
    if (variantLabel.isEmpty) variantLabel = _str(json['variant_name']);
    return OrderItem(
      id: _id(json['order_item_id'] ?? json['id']),
      productId: pid.isNotEmpty ? pid : (product?.id ?? ''),
      variantId: _id(json['variant_id'] ?? variantSnap['id']),
      name: nm.isNotEmpty ? nm : (product?.name ?? ''),
      imageUrl: img.isNotEmpty ? img : (product?.imageUrl ?? ''),
      variantName: variantLabel,
      sku: _firstStr(json, <String>['sku', 'sku_snapshot']),
      quantity: _firstInt(json, <String>['quantity', 'qty']),
      unitPriceMinor:
          _firstInt(json, <String>['unit_price_minor', 'price_minor']),
    );
  }
}

class OrderEvent {
  const OrderEvent({
    this.status = '',
    this.title = '',
    this.description = '',
    this.location = '',
    this.createdAt,
  });

  final String status;
  final String title;
  final String description;
  final String location;
  final DateTime? createdAt;

  factory OrderEvent.fromJson(Map<String, dynamic> json) => OrderEvent(
        status: _str(json['status']).toLowerCase(),
        // Backend shipment events: {status, location, note, created_at}.
        title: _firstStr(
            json, <String>['note', 'title', 'message', 'status_label']),
        description: _firstStr(json, <String>['description', 'note']),
        location: _str(json['location']),
        createdAt: _date(json['created_at'] ?? json['timestamp']),
      );
}

class Order {
  const Order({
    this.id = '',
    this.number = '',
    this.status = '',
    this.totalMinor = 0,
    this.subtotalMinor = 0,
    this.shippingMinor = 0,
    this.discountMinor = 0,
    this.items = const <OrderItem>[],
    this.createdAt,
    this.deliveryMethod = '',
    this.paymentMethod = '',
    this.paymentStatus = '',
    this.trackingNumber = '',
    this.addressSummary = '',
    this.events = const <OrderEvent>[],
    this.sellerId = '',
    this.sellerSlug = '',
    this.sellerName = '',
  });

  final String id;
  final String number;
  final String status;
  final int totalMinor;
  final int subtotalMinor;
  final int shippingMinor;
  final int discountMinor;
  final List<OrderItem> items;
  final DateTime? createdAt;
  final String deliveryMethod;
  final String paymentMethod;
  final String paymentStatus;
  final String trackingNumber;
  final String addressSummary;
  final List<OrderEvent> events;
  final String sellerId;
  final String sellerSlug;
  final String sellerName;

  // Mirrors backend VALID_TRANSITIONS: cancel from pending_payment /
  // confirmed / processing; returns from shipped / delivered.
  bool get canCancel => <String>[
        'pending_payment',
        'pending',
        'confirmed',
        'processing',
      ].contains(status);

  bool get canReturn => status == 'shipped' || status == 'delivered';

  factory Order.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> totals =
        json['totals'] is Map ? _map(json['totals']) : json;
    String addressSummary = _str(json['delivery_address']);
    final Map<String, dynamic> shipmentMap =
        json['shipment'] is Map ? _map(json['shipment']) : <String, dynamic>{};
    if (addressSummary.isEmpty && json['address'] is Map) {
      addressSummary = Address.fromJson(_map(json['address'])).summary;
    } else if (addressSummary.isEmpty && json['address_snapshot'] is Map) {
      addressSummary = Address.fromJson(_map(json['address_snapshot'])).summary;
    } else if (addressSummary.isEmpty && json['shipping_address'] is Map) {
      addressSummary = Address.fromJson(_map(json['shipping_address'])).summary;
    }
    final String tracking = _firstStr(json, <String>[
      'tracking_number',
      'tracking_code',
    ]).isNotEmpty
        ? _firstStr(json, <String>['tracking_number', 'tracking_code'])
        : _str(shipmentMap['tracking_code']);
    final List<dynamic> eventList = _list(json['events'] ??
        json['tracking'] ??
        json['timeline'] ??
        shipmentMap['events']);
    return Order(
      id: _id(json['id']),
      number: _firstStr(
          json, <String>['order_number', 'number', 'reference', 'code']),
      status: _str(json['status']).toLowerCase(),
      totalMinor: _firstInt(totals, <String>['total_minor', 'total']),
      subtotalMinor: _firstInt(totals, <String>['subtotal_minor', 'subtotal']),
      shippingMinor: _firstInt(totals, <String>[
        'delivery_fee_minor',
        'shipping_minor',
        'delivery_minor',
      ]),
      discountMinor: _firstInt(totals, <String>['discount_minor', 'discount']),
      items: _list(json['items'])
          .map((dynamic e) => OrderItem.fromJson(_map(e)))
          .toList(),
      createdAt: _date(json['created_at']),
      deliveryMethod: _str(json['delivery_method']),
      paymentMethod: _str(json['payment_method']),
      paymentStatus: _str(json['payment_status']).toLowerCase(),
      trackingNumber: tracking,
      addressSummary: addressSummary,
      events:
          eventList.map((dynamic e) => OrderEvent.fromJson(_map(e))).toList(),
      sellerId: _id(json['seller_id'] ??
          (json['seller'] is Map ? _map(json['seller'])['id'] : null)),
      sellerSlug:
          json['seller'] is Map ? _str(_map(json['seller'])['slug']) : '',
      sellerName: json['seller'] is Map
          ? _firstStr(_map(json['seller']), <String>['store_name', 'name'])
          : '',
    );
  }
}

class Review {
  const Review({
    this.id = '',
    this.userName = '',
    this.rating = 0,
    this.comment = '',
    this.createdAt,
    this.verifiedPurchase = false,
  });

  final String id;
  final String userName;
  final double rating;
  final String comment;
  final DateTime? createdAt;
  final bool verifiedPurchase;

  factory Review.fromJson(Map<String, dynamic> json) {
    String userName = '';
    if (json['user'] is Map) {
      final Map<String, dynamic> u = _map(json['user']);
      userName = _firstStr(u, <String>['full_name', 'name']);
    }
    if (userName.isEmpty)
      userName = _firstStr(json, <String>['author_name', 'customer_name']);
    if (userName.isEmpty) userName = _str(json['user_name']);
    return Review(
      id: _id(json['id']),
      userName: userName,
      rating: _firstDouble(json, <String>['rating', 'stars']),
      comment: _firstStr(json, <String>['comment', 'body', 'text', 'content']),
      createdAt: _date(json['created_at']),
      verifiedPurchase: _bool(json['verified_purchase'] ?? json['is_verified']),
    );
  }
}

class AppNotification {
  const AppNotification({
    this.id = '',
    this.title = '',
    this.body = '',
    this.type = '',
    this.isRead = false,
    this.createdAt,
    this.productId = '',
    this.orderId = '',
    this.conversationId = '',
  });

  final String id;
  final String title;
  final String body;
  final String type;
  final bool isRead;
  final DateTime? createdAt;
  final String productId;
  final String orderId;
  final String conversationId;

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> data = json['payload'] is Map
        ? _map(json['payload'])
        : json['data'] is Map
            ? _map(json['data'])
            : <String, dynamic>{};
    final String title = _firstStr(json, <String>['title', 'subject']);
    final String body = _firstStr(json, <String>['body', 'message', 'content']);
    return AppNotification(
      id: _id(json['id']),
      title: title.isNotEmpty ? title : _str(data['title']),
      body: body.isNotEmpty ? body : _str(data['body'] ?? data['message']),
      type: _str(json['type']),
      isRead: _bool(json['is_read'] ?? json['read']),
      createdAt: _date(json['created_at']),
      productId: _firstStr(data, <String>['product_id']) != ''
          ? _firstStr(data, <String>['product_id'])
          : _id(json['product_id']),
      orderId: _firstStr(data, <String>['order_id']) != ''
          ? _firstStr(data, <String>['order_id'])
          : _id(json['order_id']),
      conversationId: _firstStr(data, <String>['conversation_id']),
    );
  }
}

class Conversation {
  const Conversation({
    this.id = '',
    this.buyerId = '',
    this.sellerId = '',
    this.storeName = '',
    this.storeSlug = '',
    this.sellerLogoUrl = '',
    this.buyerName = '',
    this.orderId = '',
    this.orderNumber = '',
    this.isSellerSide = false,
    this.unreadCount = 0,
    this.lastMessageBody = '',
    this.updatedAt,
  });

  final String id;
  final String buyerId;
  final String sellerId;
  final String storeName;
  final String storeSlug;
  final String sellerLogoUrl;
  final String buyerName;
  final String orderId;
  final String orderNumber;
  final bool isSellerSide;
  final int unreadCount;
  final String lastMessageBody;
  final DateTime? updatedAt;

  String get counterpartName => isSellerSide ? buyerName : storeName;

  factory Conversation.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> last = json['last_message'] is Map
        ? _map(json['last_message'])
        : <String, dynamic>{};
    return Conversation(
      id: _id(json['id']),
      buyerId: _id(json['buyer_id']),
      sellerId: _id(json['seller_id']),
      storeName: _firstStr(json, <String>['store_name']),
      storeSlug: _firstStr(json, <String>['store_slug']),
      sellerLogoUrl: _firstStr(json, <String>['seller_logo_url']),
      buyerName: _firstStr(json, <String>['buyer_name']),
      orderId: _id(json['order_id']),
      orderNumber: _str(json['order_number']),
      isSellerSide: _bool(json['is_seller_side']),
      unreadCount: _firstInt(json, <String>['unread_count']),
      lastMessageBody: _str(last['body']),
      updatedAt: _date(json['updated_at']),
    );
  }
}

class ChatMessage {
  const ChatMessage({
    this.id = '',
    this.conversationId = '',
    this.senderId = '',
    this.body = '',
    this.createdAt,
    this.readAt,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String body;
  final DateTime? createdAt;
  final DateTime? readAt;

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: _id(json['id']),
        conversationId: _id(json['conversation_id']),
        senderId: _id(json['sender_id']),
        body: _str(json['body']),
        createdAt: _date(json['created_at']),
        readAt: _date(json['read_at']),
      );
}

class ConversationDetail {
  const ConversationDetail(
      {required this.conversation, required this.messages});

  final Conversation conversation;
  final List<ChatMessage> messages;

  factory ConversationDetail.fromJson(Map<String, dynamic> json) =>
      ConversationDetail(
        conversation: Conversation.fromJson(
            json['conversation'] is Map ? _map(json['conversation']) : json),
        messages: json['messages'] is List
            ? (json['messages'] as List<dynamic>)
                .map((dynamic e) => e is Map
                    ? ChatMessage.fromJson(_map(e))
                    : const ChatMessage())
                .toList()
            : <ChatMessage>[],
      );
}

class FollowedStore {
  const FollowedStore({
    this.id = '',
    this.storeName = '',
    this.slug = '',
    this.logoUrl = '',
    this.wilaya = '',
    this.productCount = 0,
  });

  final String id;
  final String storeName;
  final String slug;
  final String logoUrl;
  final String wilaya;
  final int productCount;

  factory FollowedStore.fromJson(Map<String, dynamic> json) => FollowedStore(
        id: _id(json['id']),
        storeName: _firstStr(json, <String>['store_name', 'name']),
        slug: _str(json['slug']),
        logoUrl: _firstStr(json, <String>['logo_url', 'avatar_url']),
        wilaya: _str(json['wilaya']),
        productCount:
            _firstInt(json, <String>['product_count', 'products_count']),
      );
}

class AvailableCoupon {
  const AvailableCoupon({
    this.code = '',
    this.kind = '',
    this.discountType = '',
    this.percent,
    this.valueMinor = 0,
    this.minOrderMinor = 0,
    this.firstOrderOnly = false,
    this.expiresAt,
  });

  final String code;
  final String kind;
  final String discountType;
  final double? percent;
  final int valueMinor;
  final int minOrderMinor;
  final bool firstOrderOnly;
  final DateTime? expiresAt;

  factory AvailableCoupon.fromJson(Map<String, dynamic> json) =>
      AvailableCoupon(
        code: _str(json['code']),
        kind: _str(json['kind']),
        discountType: _str(json['discount_type']),
        percent:
            json['percent'] is num ? (json['percent'] as num).toDouble() : null,
        valueMinor:
            _firstInt(json, <String>['value_minor', 'discount_amount_minor']),
        minOrderMinor: _firstInt(json, <String>['min_order_minor']),
        firstOrderOnly: _bool(json['first_order_only']),
        expiresAt: _date(json['expires_at']),
      );
}

class ProductAlert {
  const ProductAlert({
    this.id = '',
    this.type = 'price',
    this.product,
    this.targetPriceMinor = 0,
    this.createdAt,
  });

  final String id;
  final String type;
  final Product? product;
  final int targetPriceMinor;
  final DateTime? createdAt;

  factory ProductAlert.fromJson(Map<String, dynamic> json) {
    String type = _str(json['type']).toLowerCase();
    if (!type.contains('price') && !type.contains('stock')) {
      type = json['target_price_minor'] != null ? 'price' : 'stock';
    }
    return ProductAlert(
      id: _id(json['id']),
      type: type.contains('stock') ? 'stock' : 'price',
      product: json['product'] is Map
          ? Product.fromJson(_map(json['product']))
          : null,
      targetPriceMinor: _firstInt(json, <String>['target_price_minor']),
      createdAt: _date(json['created_at']),
    );
  }
}

/// Query contract for GET /products.
class ProductQuery {
  const ProductQuery({
    this.search = '',
    this.categoryId = '',
    this.brandId = '',
    this.sellerId = '',
    this.minPriceMinor,
    this.maxPriceMinor,
    this.minRating,
    this.inStock = false,
    this.sort = '',
    this.page = 1,
    this.limit = 20,
  });

  final String search;
  final String categoryId;
  final String brandId;
  final String sellerId;
  final int? minPriceMinor;
  final int? maxPriceMinor;
  final double? minRating;
  final bool inStock;
  final String sort;
  final int page;
  final int limit;

  ProductQuery copyWith({
    String? search,
    String? categoryId,
    String? brandId,
    String? sellerId,
    int? minPriceMinor,
    int? maxPriceMinor,
    double? minRating,
    bool? inStock,
    String? sort,
    int? page,
    bool clearPrices = false,
  }) {
    return ProductQuery(
      search: search ?? this.search,
      categoryId: categoryId ?? this.categoryId,
      brandId: brandId ?? this.brandId,
      sellerId: sellerId ?? this.sellerId,
      minPriceMinor: clearPrices ? null : (minPriceMinor ?? this.minPriceMinor),
      maxPriceMinor: clearPrices ? null : (maxPriceMinor ?? this.maxPriceMinor),
      minRating: minRating ?? this.minRating,
      inStock: inStock ?? this.inStock,
      sort: sort ?? this.sort,
      page: page ?? this.page,
      limit: limit,
    );
  }

  Map<String, dynamic> toParams() {
    final Map<String, dynamic> params = <String, dynamic>{
      'page': page,
      'limit': limit,
    };
    if (search.isNotEmpty) params['search'] = search;
    if (categoryId.isNotEmpty) params['category_id'] = categoryId;
    if (brandId.isNotEmpty) params['brand_id'] = brandId;
    if (sellerId.isNotEmpty) params['seller_id'] = sellerId;
    if (minPriceMinor != null) params['min_price_minor'] = minPriceMinor;
    if (maxPriceMinor != null) params['max_price_minor'] = maxPriceMinor;
    if (minRating != null) params['min_rating'] = minRating;
    if (inStock) params['in_stock'] = true;
    if (sort.isNotEmpty) params['sort'] = sort;
    return params;
  }

  @override
  bool operator ==(Object other) =>
      other is ProductQuery &&
      other.search == search &&
      other.categoryId == categoryId &&
      other.brandId == brandId &&
      other.sellerId == sellerId &&
      other.minPriceMinor == minPriceMinor &&
      other.maxPriceMinor == maxPriceMinor &&
      other.minRating == minRating &&
      other.inStock == inStock &&
      other.sort == sort &&
      other.page == page &&
      other.limit == limit;

  @override
  int get hashCode => Object.hash(search, categoryId, brandId, sellerId,
      minPriceMinor, maxPriceMinor, minRating, inStock, sort, page, limit);
}
