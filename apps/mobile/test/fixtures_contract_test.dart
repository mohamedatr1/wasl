import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vorio_marketplace/core/models/market_models.dart';

/// Parsing tests against REAL captured API responses (sanitized, no
/// tokens) saved under test/fixtures/. Captured from the live backend at
/// 127.0.0.1:8000 (products/home/guest cart/checkout preview as
/// customer@vorio.dz, cart restored after capture); the checkout
/// response fixture mirrors backend serialize_order/response_body shape
/// from routers/cart_checkout.py.
Map<String, dynamic> loadFixture(String name) {
  final String raw = File('test/fixtures/$name').readAsStringSync();
  return jsonDecode(raw) as Map<String, dynamic>;
}

void main() {
  setUp(() => ApiLocale.code = 'en');
  tearDown(() => ApiLocale.code = 'en');

  test('products_limit2: localized titles, media, variant pricing', () {
    final Map<String, dynamic> body = loadFixture('products_limit2.json');
    final ProductPage page = ProductPage.fromJson(body);
    expect(page.items.length, 2);

    final Product first = page.items.first;
    expect(first.name, isNotEmpty);
    expect(first.imageUrl, startsWith('http'));
    expect(first.variants, isNotEmpty);
    // Stock is derived from variants (backend has no top-level stock).
    final int variantStock = first.variants
        .where((ProductVariant v) => v.isActive)
        .fold<int>(0, (int s, ProductVariant v) => s + v.stock);
    expect(first.stock, variantStock);
    // Old price derives from the default variant's compare_at_minor.
    final ProductVariant? def = first.variants
        .where((ProductVariant v) => v.isDefault)
        .firstOrNull;
    if (def != null && def.oldPriceMinor > 0) {
      expect(first.oldPriceMinor, def.oldPriceMinor);
    }
  });

  test('products_limit2: fr locale resolves French titles', () {
    ApiLocale.code = 'fr';
    final ProductPage page =
        ProductPage.fromJson(loadFixture('products_limit2.json'));
    expect(page.items.first.name, isNotEmpty);
    // At least one product should have a distinct French title vs English.
    ApiLocale.code = 'en';
    final ProductPage enPage =
        ProductPage.fromJson(loadFixture('products_limit2.json'));
    final bool differs = page.items
        .asMap()
        .entries
        .any((MapEntry<int, Product> e) =>
            e.value.name != enPage.items[e.key].name);
    expect(differs, isTrue);
  });

  test('product_detail: seller store_name + category names map', () {
    final Product p =
        Product.fromJson(loadFixture('product_detail.json'));
    expect(p.seller.name, isNotEmpty);
    expect(p.seller.slug, isNotEmpty);
    expect(p.category.name, isNotEmpty);
    expect(p.category.slug, isNotEmpty);
    expect(p.images, isNotEmpty);
    expect(p.inStock, p.stock > 0);
  });

  test('home: localized banners + collections carry products', () {
    final HomeData home = HomeData.fromJson(loadFixture('home.json'));
    expect(home.promotions, isNotEmpty);
    expect(home.promotions.first.title, isNotEmpty);
    expect(home.categories, isNotEmpty);
    expect(home.categories.first.name, isNotEmpty);
    expect(home.collections, isNotEmpty);
    expect(home.collections.first.products, isNotEmpty);
    expect(home.pickedForYou.length + home.trending.length, greaterThan(0));
  });

  test('cart_guest: sanitized empty guest cart parses', () {
    final Cart cart = Cart.fromJson(loadFixture('cart_guest.json'));
    expect(cart.items, isEmpty);
    expect(cart.totals.totalMinor, 0);
    expect(cart.itemCount, 0);
  });

  test('checkout_preview: delivery_fee_minor + seller groups', () {
    final CheckoutPreview preview =
        CheckoutPreview.fromJson(loadFixture('checkout_preview.json'));
    expect(preview.totals.subtotalMinor, greaterThan(0));
    expect(preview.totals.shippingMinor, greaterThan(0)); // delivery_fee_minor
    expect(preview.totals.totalMinor,
        preview.totals.subtotalMinor + preview.totals.shippingMinor);
    expect(preview.groups, isNotEmpty);
    expect(preview.groups.first.deliveryFeeMinor,
        preview.totals.shippingMinor);
    expect(preview.items, isNotEmpty);
    expect(preview.items.first.name, isNotEmpty);
  });

  test('checkout_response (synthetic from backend shape): orders[0]', () {
    final Map<String, dynamic> body =
        loadFixture('checkout_response.json');
    final List<dynamic> orders = body['orders'] as List<dynamic>;
    final Order order =
        Order.fromJson(orders.first as Map<String, dynamic>);
    expect(order.id, '9001');
    expect(order.number, 'VOR-9001');
    expect(order.status, 'pending_payment');
    expect(order.canCancel, isTrue);
    expect(order.shippingMinor, 40000);
    expect(order.trackingNumber, 'VOR-TRK-9001');
    expect(order.items.single.id, '9101');
    expect(order.items.single.name, 'Indoor Herb Garden Kit');
  });
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final Iterable<T> self = this;
    return self.isEmpty ? null : self.first;
  }
}
