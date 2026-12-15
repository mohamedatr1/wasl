// Hand-written immutable models with tolerant parsing.
// The API contract tolerates several key spellings (price_minor /
// current_price_minor / sale_price_minor, rating / avg_rating, ...) so the
// client keeps working even if the backend adds fields. Money is always
// integer minor units (centimes) and is only ever *displayed* here —
// authoritative totals always come from the backend.

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? v.map((dynamic k, dynamic val) => MapEntry('$k', val)) : <String, dynamic>{};

List<dynamic> _list(dynamic v) => v is List ? v : <dynamic>[];

int _int(dynamic v, [int fallback = 0]) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? (double.tryParse(v)?.toInt() ?? fallback);
  return fallback;
}

double _double(dynamic v, [double fallback = 0]) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? fallback;
  return fallback;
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
      final String url =
          _firstStr(m, <String>['url', 'image_url', 'src', 'thumbnail', 'path']);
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
    for (final String k in <String>['items', 'results', 'products', 'data', 'orders', 'categories', 'stores']) {
      if (m[k] is List) return m[k] as List<dynamic>;
    }
  }
  return <dynamic>[];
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
      avatarUrl: _firstStr(json, <String>['avatar_url', 'logo_url', 'image_url']),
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
    this.productCount = 0,
    this.children = const <Category>[],
  });

  final String id;
  final String name;
  final String slug;
  final String imageUrl;
  final int productCount;
  final List<Category> children;

  factory Category.fromJson(Map<String, dynamic> json) => Category(
        id: _id(json['id']),
        name: _firstStr(json, <String>['name', 'title']),
        slug: _str(json['slug']),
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
  });

  final String id;
  final String name;
  final String sku;
  final int priceMinor;
  final int oldPriceMinor;
  final int stock;
  final String imageUrl;
  final Map<String, String> attributes;

  bool get inStock => stock > 0;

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
          'old_price_minor',
          'compare_at_price_minor',
          'original_price_minor',
          'mrp_minor',
        ]),
        stock: _firstInt(json, <String>['stock', 'stock_quantity', 'quantity']),
        imageUrl: _firstStr(json, <String>['image_url', 'image']),
        attributes: _strMap(json['attributes']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'sku': sku,
        'price_minor': priceMinor,
        'old_price_minor': oldPriceMinor,
        'stock': stock,
        'image_url': imageUrl,
        'attributes': attributes,
      };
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
    this.createdAt,
  });

  final String id;
  final String slug;
  final String name;
  final String description;
  final int priceMinor;
  final int oldPriceMinor;
  final List<String> images;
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
  final DateTime? createdAt;

  String get imageUrl {
    if (images.isNotEmpty) return images.first;
    return thumbnail;
  }

  bool get inStock => !stockDeclared || stock > 0;

  int get discountPercent {
    if (oldPriceMinor <= priceMinor || oldPriceMinor <= 0) return 0;
    return ((oldPriceMinor - priceMinor) * 100 / oldPriceMinor).round();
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

    final List<String> images = _imageUrls(json['images']);
    if (images.isEmpty && json['image_url'] is String) {
      images.add(json['image_url'] as String);
    }
    if (images.isEmpty && json['image'] is String) {
      images.add(json['image'] as String);
    }

    final bool hasStock = json['stock'] != null ||
        json['stock_quantity'] != null ||
        json['quantity_available'] != null;
    final int stock = _firstInt(
        json, <String>['stock', 'stock_quantity', 'quantity_available']);
    final String status = _str(json['status']).toLowerCase();
    final bool declaredOut =
        status == 'out_of_stock' || status == 'sold_out';

    return Product(
      id: _id(json['id']),
      slug: _str(json['slug']),
      name: _firstStr(json, <String>['name', 'title']),
      description: _str(json['description']),
      priceMinor: _firstInt(json, <String>[
        'price_minor',
        'current_price_minor',
        'sale_price_minor',
        'discounted_price_minor',
        'price',
      ]),
      oldPriceMinor: _firstInt(json, <String>[
        'old_price_minor',
        'compare_at_price_minor',
        'original_price_minor',
        'mrp_minor',
        'regular_price_minor',
      ]),
      images: images,
      thumbnail: _firstStr(
          json, <String>['thumbnail', 'thumbnail_url', 'image_url']),
      rating: _firstDouble(
          json, <String>['avg_rating', 'rating', 'average_rating']),
      ratingCount: _firstInt(json,
          <String>['rating_count', 'reviews_count', 'ratings_count', 'review_count']),
      stock: declaredOut ? 0 : stock,
      stockDeclared: hasStock || declaredOut,
      seller: seller,
      brand: brand,
      category: category,
      variants: _list(json['variants'])
          .map((dynamic e) => ProductVariant.fromJson(_map(e)))
          .toList(),
      attributes: _strMap(json['attributes']),
      badges: _list(json['badges'])
          .map((dynamic e) => e.toString())
          .toList(),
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
      createdAt: _date(json['created_at']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'slug': slug,
        'name': name,
        'description': description,
        'price_minor': priceMinor,
        'old_price_minor': oldPriceMinor,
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
      final Map<String, dynamic> m = _map(unwrapData(body) is Map
          ? _map(unwrapData(body))
          : body);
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

  factory Promotion.fromJson(Map<String, dynamic> json) => Promotion(
        id: _id(json['id']),
        title: _firstStr(json, <String>['title', 'name', 'heading']),
        subtitle: _firstStr(json, <String>['subtitle', 'description', 'cta_text']),
        imageUrl: _firstStr(
            json, <String>['image_url', 'image', 'banner_url', 'thumbnail_url']),
        linkType: _firstStr(json, <String>['link_type', 'action_type']),
        linkValue: _firstStr(json,
            <String>['link_value', 'link_url', 'url', 'category_slug', 'product_id', 'slug']),
      );
}

class HomeCollection {
  const HomeCollection({
    this.id = '',
    this.title = '',
    this.imageUrl = '',
    this.categoryId = '',
    this.categorySlug = '',
    this.query = '',
  });

  final String id;
  final String title;
  final String imageUrl;
  final String categoryId;
  final String categorySlug;
  final String query;

  factory HomeCollection.fromJson(Map<String, dynamic> json) => HomeCollection(
        id: _id(json['id']),
        title: _firstStr(json, <String>['title', 'name']),
        imageUrl: _firstStr(json, <String>['image_url', 'image', 'thumbnail_url']),
        categoryId: _id(json['category_id']),
        categorySlug: _str(json['category_slug']),
        query: _str(json['search_query']),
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

  factory Store.fromJson(Map<String, dynamic> json) => Store(
        id: _id(json['id']),
        name: _firstStr(json, <String>['name', 'store_name']),
        slug: _str(json['slug']),
        logoUrl: _firstStr(json, <String>['logo_url', 'avatar_url', 'image_url']),
        bannerUrl: _firstStr(json, <String>['banner_url', 'cover_url', 'banner']),
        description: _str(json['description']),
        rating: _firstDouble(json, <String>['avg_rating', 'rating']),
        ratingCount: _firstInt(json, <String>['rating_count', 'reviews_count']),
        productsCount:
            _firstInt(json, <String>['product_count', 'products_count']),
        followersCount: _firstInt(json, <String>['followers_count', 'followers']),
        city: _firstStr(json, <String>['city', 'wilaya', 'location']),
        verified: _bool(json['verified'] ?? json['is_verified']),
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
      _list(m[key])
          .map((dynamic e) => Product.fromJson(_map(e)))
          .toList();

  factory HomeData.fromJson(dynamic body) {
    final Map<String, dynamic> m = _map(unwrapData(body));
    List<Product> section(List<String> keys) {
      for (final String k in keys) {
        if (m[k] is List) return _products(m, k);
      }
      return <Product>[];
    }

    final List<Promotion> promotions = _list(
            m['promotions'] ?? m['hero'] ?? m['banners'] ?? m['carousel'])
        .map((dynamic e) => Promotion.fromJson(_map(e)))
        .toList();

    return HomeData(
      promotions: promotions,
      categories: _list(m['categories'])
          .map((dynamic e) => Category.fromJson(_map(e)))
          .toList(),
      pickedForYou: section(
          <String>['picked_for_you', 'picked_for_day', 'featured_products', 'featured']),
      trending: section(<String>['trending', 'trending_products', 'popular_products']),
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

  String get name => product?.name ?? '';
  String get imageUrl => product?.imageUrl ?? '';

  int get computedLineTotal => unitPriceMinor * quantity;

  factory CartItem.fromJson(Map<String, dynamic> json) {
    final Product? product =
        json['product'] is Map ? Product.fromJson(_map(json['product'])) : null;
    final Map<String, dynamic> sellerMap =
        json['seller'] is Map ? _map(json['seller']) : <String, dynamic>{};
    final String productId = _firstStr(json, <String>['product_id', 'productId']);
    return CartItem(
      id: _id(json['id'] ?? json['cart_item_id']),
      productId: productId.isNotEmpty ? productId : (product?.id ?? ''),
      variantId: _str(json['variant_id']),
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
          : _id(json['seller_id']),
      sellerName: _firstStr(sellerMap, <String>['name']) != ''
          ? _firstStr(sellerMap, <String>['name'])
          : _str(json['seller_name']),
    );
  }
}

class CartGroup {
  const CartGroup({
    this.sellerId = '',
    this.sellerName = '',
    this.sellerSlug = '',
    required this.items,
  });

  final String sellerId;
  final String sellerName;
  final String sellerSlug;
  final List<CartItem> items;

  int get subtotalMinor => items.fold<int>(
      0,
      (int sum, CartItem i) =>
          sum + (i.lineTotalMinor > 0 ? i.lineTotalMinor : i.computedLineTotal));

  int get itemCount => items.fold<int>(0, (int s, CartItem i) => s + i.quantity);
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
        discountMinor:
            _firstInt(json, <String>['discount_minor', 'discount']),
        shippingMinor:
            _firstInt(json, <String>['shipping_minor', 'delivery_minor', 'shipping']),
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

  int get itemCount => items.fold<int>(0, (int s, CartItem i) => s + i.quantity);

  /// Fallback local math used only when the backend omitted totals.
  int get computedSubtotalMinor => items.fold<int>(
      0,
      (int sum, CartItem i) =>
          sum + (i.lineTotalMinor > 0 ? i.lineTotalMinor : i.computedLineTotal));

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
        priceMinor: _firstInt(
            json, <String>['price_minor', 'cost_minor', 'price']),
        etaText: _firstStr(json, <String>['eta', 'eta_text', 'delivery_estimate']),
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
  });

  final CartTotals totals;
  final List<DeliveryOption> deliveryOptions;
  final List<String> paymentMethods;
  final List<CartItem> items;

  factory CheckoutPreview.fromJson(dynamic body) {
    final Map<String, dynamic> m = _map(unwrapData(body));
    final CartTotals totals = m['totals'] is Map
        ? CartTotals.fromJson(_map(m['totals']))
        : CartTotals.fromJson(m);
    return CheckoutPreview(
      totals: totals,
      deliveryOptions: _list(m['delivery_options'] ?? m['delivery_methods'])
          .map((dynamic e) => DeliveryOption.fromJson(_map(e)))
          .toList(),
      paymentMethods: _list(m['payment_methods'])
          .map((dynamic e) => e is Map ? _str(_map(e)['code'] ?? _map(e)['method']) : e.toString())
          .where((String s) => s.isNotEmpty)
          .toList(),
      items: _list(m['items'])
          .map((dynamic e) => CartItem.fromJson(_map(e)))
          .toList(),
    );
  }
}

class Address {
  const Address({
    this.id = '',
    this.label = '',
    this.fullName = '',
    this.phone = '',
    this.wilaya = '',
    this.commune = '',
    this.line1 = '',
    this.line2 = '',
    this.postalCode = '',
    this.isDefault = false,
  });

  final String id;
  final String label;
  final String fullName;
  final String phone;
  final String wilaya;
  final String commune;
  final String line1;
  final String line2;
  final String postalCode;
  final bool isDefault;

  String get summary => <String>[
        line1,
        commune,
        wilaya,
      ].where((String s) => s.isNotEmpty).join(', ');

  factory Address.fromJson(Map<String, dynamic> json) => Address(
        id: _id(json['id']),
        label: _firstStr(json, <String>['label', 'name']),
        fullName: _firstStr(json, <String>['full_name', 'recipient_name']),
        phone: _str(json['phone']),
        wilaya: _firstStr(json, <String>['wilaya', 'state', 'province']),
        commune: _firstStr(json, <String>['commune', 'city', 'town']),
        line1: _firstStr(json, <String>['line1', 'address_line1', 'address']),
        line2: _str(json['line2'] ?? json['address_line2']),
        postalCode: _str(json['postal_code']),
        isDefault: _bool(json['is_default']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'label': label,
        'full_name': fullName,
        'phone': phone,
        'wilaya': wilaya,
        'commune': commune,
        'address_line1': line1,
        'address_line2': line2,
        'postal_code': postalCode,
        'is_default': isDefault,
      };
}

class AppUser {
  const AppUser({
    this.id = '',
    this.name = '',
    this.email = '',
    this.phone = '',
    this.avatarUrl = '',
    this.language = '',
    this.createdAt,
  });

  final String id;
  final String name;
  final String email;
  final String phone;
  final String avatarUrl;
  final String language;
  final DateTime? createdAt;

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: _id(json['id']),
        name: _firstStr(json, <String>['name', 'full_name']),
        email: _str(json['email']),
        phone: _str(json['phone']),
        avatarUrl: _firstStr(json, <String>['avatar_url', 'avatar']),
        language: _str(json['language'] ?? json['locale']),
        createdAt: _date(json['created_at']),
      );
}

class OrderItem {
  const OrderItem({
    this.productId = '',
    this.name = '',
    this.imageUrl = '',
    this.variantName = '',
    this.quantity = 1,
    this.unitPriceMinor = 0,
  });

  final String productId;
  final String name;
  final String imageUrl;
  final String variantName;
  final int quantity;
  final int unitPriceMinor;

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    final Product? product =
        json['product'] is Map ? Product.fromJson(_map(json['product'])) : null;
    final String pid = _firstStr(json, <String>['product_id']);
    final String nm = _firstStr(json, <String>['name', 'product_name']);
    final String img = _firstStr(json, <String>['image_url', 'image']);
    return OrderItem(
      productId: pid.isNotEmpty ? pid : (product?.id ?? ''),
      name: nm.isNotEmpty ? nm : (product?.name ?? ''),
      imageUrl: img.isNotEmpty ? img : (product?.imageUrl ?? ''),
      variantName: _str(json['variant_name']),
      quantity: _firstInt(json, <String>['quantity', 'qty']),
      unitPriceMinor: _firstInt(
          json, <String>['unit_price_minor', 'price_minor']),
    );
  }
}

class OrderEvent {
  const OrderEvent({
    this.status = '',
    this.title = '',
    this.description = '',
    this.createdAt,
  });

  final String status;
  final String title;
  final String description;
  final DateTime? createdAt;

  factory OrderEvent.fromJson(Map<String, dynamic> json) => OrderEvent(
        status: _str(json['status']).toLowerCase(),
        title: _firstStr(json, <String>['title', 'message', 'status_label']),
        description: _str(json['description']),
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
    this.trackingNumber = '',
    this.addressSummary = '',
    this.events = const <OrderEvent>[],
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
  final String trackingNumber;
  final String addressSummary;
  final List<OrderEvent> events;

  bool get canCancel => <String>[
        'pending',
        'confirmed',
        'processing',
      ].contains(status);

  bool get canReturn => status == 'delivered' || status == 'returned';

  factory Order.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> totals =
        json['totals'] is Map ? _map(json['totals']) : json;
    String addressSummary = '';
    if (json['address'] is Map) {
      addressSummary = Address.fromJson(_map(json['address'])).summary;
    } else if (json['shipping_address'] is Map) {
      addressSummary = Address.fromJson(_map(json['shipping_address'])).summary;
    }
    return Order(
      id: _id(json['id']),
      number: _firstStr(
          json, <String>['order_number', 'number', 'reference', 'code']),
      status: _str(json['status']).toLowerCase(),
      totalMinor: _firstInt(totals, <String>['total_minor', 'total']),
      subtotalMinor: _firstInt(totals, <String>['subtotal_minor', 'subtotal']),
      shippingMinor:
          _firstInt(totals, <String>['shipping_minor', 'delivery_minor']),
      discountMinor: _firstInt(totals, <String>['discount_minor', 'discount']),
      items: _list(json['items'])
          .map((dynamic e) => OrderItem.fromJson(_map(e)))
          .toList(),
      createdAt: _date(json['created_at']),
      deliveryMethod: _str(json['delivery_method']),
      paymentMethod: _str(json['payment_method']),
      trackingNumber: _firstStr(
          json, <String>['tracking_number', 'tracking_code']),
      addressSummary: addressSummary,
      events: _list(json['events'] ?? json['tracking'] ?? json['timeline'])
          .map((dynamic e) => OrderEvent.fromJson(_map(e)))
          .toList(),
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
      userName = _str(_map(json['user'])['name']);
    }
    userName = userName.isNotEmpty ? userName : _str(json['user_name']);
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
  });

  final String id;
  final String title;
  final String body;
  final String type;
  final bool isRead;
  final DateTime? createdAt;
  final String productId;
  final String orderId;

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> data =
        json['data'] is Map ? _map(json['data']) : <String, dynamic>{};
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
    );
  }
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
      product:
          json['product'] is Map ? Product.fromJson(_map(json['product'])) : null,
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
