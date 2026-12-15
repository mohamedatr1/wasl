import 'package:flutter_test/flutter_test.dart';
import 'package:vorio_marketplace/core/models/market_models.dart';

Map<String, dynamic> backendProductJson() => <String, dynamic>{
      'id': 128,
      'seller_id': 9,
      'category_id': 58,
      'brand_id': null,
      'title': <String, String>{
        'en': 'Indoor Herb Garden Kit',
        'fr': "Kit jardin d'herbes intérieur",
        'ar': 'طقم حديقة الأعشاب الداخلية',
      },
      'description': <String, String>{
        'en': 'Grow basil, mint and parsley indoors.',
        'fr': 'Cultivez du basilic, de la menthe et du persil.',
        'ar': 'ازرع الريحان والنعناع والبقدونس في المنزل.',
      },
      'slug': 'indoor-herb-garden-kit',
      'sku': 'VOR-0128',
      'status': 'published',
      'condition': 'new',
      'attributes': <String, String>{'material': 'Terracotta'},
      'is_featured': true,
      'rating': 4.5,
      'rating_count': 12,
      'sales_count': 30,
      'price_minor': 260000,
      'variants': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 286,
          'product_id': 128,
          'sku': 'VOR-0128-V1',
          'name': 'Basil + Mint + Parsley',
          'attributes': <String, String>{'herbs': 'Basil + Mint + Parsley'},
          'price_minor': 260000,
          'compare_at_minor': 340000,
          'stock_quantity': 10,
          'in_stock': true,
          'is_default': true,
          'is_active': true,
        },
        <String, dynamic>{
          'id': 287,
          'product_id': 128,
          'sku': 'VOR-0128-V2',
          'name': 'Basil only',
          'attributes': <String, String>{'herbs': 'Basil'},
          'price_minor': 150000,
          'compare_at_minor': 190000,
          'stock_quantity': 4,
          'in_stock': true,
          'is_default': false,
          'is_active': true,
        },
      ],
      'media': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 128,
          'url': 'http://127.0.0.1:8000/assets/demo-images/detail/indoor-herb-garden-kit.jpg',
          'alt_text': 'Indoor Herb Garden Kit',
          'media_type': 'image',
          'sort_order': 0,
        },
      ],
      'seller': <String, dynamic>{
        'id': 9,
        'store_name': 'Lifestyle Hub DZ',
        'slug': 'lifestyle-hub',
        'status': 'approved',
        'logo_url': null,
        'cover_url': null,
      },
      'category': <String, dynamic>{
        'id': 58,
        'slug': 'home-lifestyle',
        'names': <String, String>{
          'en': 'Home Lifestyle',
          'fr': 'Maison & lifestyle',
          'ar': 'المنزل ونمط الحياة',
        },
        'image_url': null,
      },
      'brand': null,
      'created_at': '2026-01-01T00:00:00Z',
    };

void main() {
  setUp(() => ApiLocale.code = 'en');
  tearDown(() => ApiLocale.code = 'en');

  group('Product parsing (backend product_out shape)', () {
    test('localized title/description, media, seller, category names', () {
      final Product p = Product.fromJson(backendProductJson());
      expect(p.id, '128');
      expect(p.routeId, 'indoor-herb-garden-kit');
      expect(p.name, 'Indoor Herb Garden Kit');
      expect(p.description, contains('basil'));
      expect(p.imageUrl, contains('/assets/demo-images/detail/'));
      expect(p.seller.name, 'Lifestyle Hub DZ');
      expect(p.seller.slug, 'lifestyle-hub');
      expect(p.category.name, 'Home Lifestyle');
      expect(p.category.slug, 'home-lifestyle');
      expect(p.isFeatured, isTrue);
    });

    test('title resolves the current locale with en fallback', () {
      ApiLocale.code = 'fr';
      expect(
          Product.fromJson(backendProductJson()).name,
          contains('jardin'));
      ApiLocale.code = 'ar';
      expect(
          Product.fromJson(backendProductJson()).name,
          contains('حديقة'));
      ApiLocale.code = 'de'; // unsupported -> en fallback
      expect(Product.fromJson(backendProductJson()).name,
          'Indoor Herb Garden Kit');
    });

    test('price/stock/compare derived from active variants', () {
      final Product p = Product.fromJson(backendProductJson());
      // Top-level price_minor is the min active variant price.
      expect(p.priceMinor, 260000);
      // compare_at comes from the default variant.
      expect(p.oldPriceMinor, 340000);
      expect(p.discountPercent, 24);
      // stock = sum of active variant stock_quantity (10 + 4).
      expect(p.stock, 14);
      expect(p.stockDeclared, isTrue);
      expect(p.inStock, isTrue);
      expect(p.variants.firstWhere((v) => v.isDefault).id, '286');
    });

    test('out of stock when every active variant is empty', () {
      final Map<String, dynamic> json = backendProductJson();
      for (final Map<String, dynamic> v
          in json['variants']! as List<Map<String, dynamic>>) {
        v['stock_quantity'] = 0;
        v['in_stock'] = false;
      }
      final Product p = Product.fromJson(json);
      expect(p.stock, 0);
      expect(p.inStock, isFalse);
    });

    test('toJson/fromJson round-trips for local persistence', () {
      final Product p = Product.fromJson(backendProductJson());
      final Product restored = Product.fromJson(p.toJson());
      expect(restored.id, '128');
      expect(restored.name, p.name);
      expect(restored.stock, 14);
      expect(restored.variants.length, 2);
      expect(restored.imageUrl, p.imageUrl);
    });
  });

  group('ProductPage parsing', () {
    test('reads envelope pagination', () {
      final ProductPage page = ProductPage.fromJson(<String, dynamic>{
        'items': <dynamic>[backendProductJson()],
        'total': 25,
        'page': 1,
        'limit': 1,
      });
      expect(page.items.single.name, 'Indoor Herb Garden Kit');
      expect(page.total, 25);
      expect(page.hasMore, isTrue);
    });
  });

  group('Cart parsing (backend cart_out shape)', () {
    Map<String, dynamic> cartItem(
            int id, int productId, int variantId, int sellerId, String sellerName, int qty, int unit) =>
        <String, dynamic>{
          'id': id,
          'cart_id': 5,
          'product_id': productId,
          'variant_id': variantId,
          'quantity': qty,
          'unit_price_minor': unit,
          'line_total_minor': unit * qty,
          'compare_at_minor': unit + 50000,
          'sku': 'SKU-$variantId',
          'product': <String, dynamic>{
            ...backendProductJson(),
            'id': productId,
            'seller_id': sellerId,
            'seller': <String, dynamic>{
              'id': sellerId,
              'store_name': sellerName,
              'slug': 'store-$sellerId',
            },
          },
          'variant': <String, dynamic>{
            'id': variantId,
            'price_minor': unit,
            'stock_quantity': 9,
            'is_default': true,
            'is_active': true,
          },
          'in_stock': true,
        };

    final Cart cart = Cart.fromJson(<String, dynamic>{
      'id': 5,
      'user_id': 77,
      'guest_token': null,
      'coupon_code': null,
      'coupon_valid': null,
      'items': <Map<String, dynamic>>[
        cartItem(1, 128, 286, 9, 'Lifestyle Hub DZ', 1, 260000),
        cartItem(2, 200, 300, 4, 'Tech Store DZ', 2, 50000),
      ],
      'subtotal_minor': 360000,
      'discount_minor': 0,
      'total_minor': 360000,
      'currency': 'DZD',
      'item_count': 3,
    });

    test('groups flat items by seller (from product_out)', () {
      expect(cart.groupedItems.length, 2);
      expect(cart.groupedItems[0].sellerName, 'Lifestyle Hub DZ');
      expect(cart.groupedItems[0].subtotalMinor, 260000);
      expect(cart.groupedItems[1].sellerName, 'Tech Store DZ');
      expect(cart.groupedItems[1].subtotalMinor, 100000);
      expect(cart.itemCount, 3);
    });

    test('uses backend totals; computed subtotal agrees', () {
      expect(cart.totals.subtotalMinor, 360000);
      expect(cart.totals.totalMinor, 360000);
      expect(cart.computedSubtotalMinor, 360000);
    });
  });

  group('CheckoutPreview parsing (backend preview shape)', () {
    test('flat totals + per-seller groups with delivery fees', () {
      final CheckoutPreview preview =
          CheckoutPreview.fromJson(<String, dynamic>{
        'subtotal_minor': 260000,
        'discount_minor': 0,
        'delivery_fee_minor': 40000,
        'total_minor': 300000,
        'currency': 'DZD',
        'payment_method': 'cod',
        'is_sandbox_payment': false,
        'delivery_method': 'standard',
        'coupon_code': null,
        'groups': <Map<String, dynamic>>[
          <String, dynamic>{
            'seller_id': 9,
            'subtotal_minor': 260000,
            'discount_minor': 0,
            'delivery_fee_minor': 40000,
            'total_minor': 300000,
            'items': <Map<String, dynamic>>[
              <String, dynamic>{
                'product_id': 128,
                'variant_id': 286,
                'sku': 'VOR-0128-V1',
                'title': <String, String>{
                  'en': 'Indoor Herb Garden Kit',
                  'fr': "Kit jardin d'herbes intérieur",
                },
                'quantity': 1,
                'unit_price_minor': 260000,
                'line_total_minor': 260000,
              },
            ],
          },
        ],
        'seller_groups': <dynamic>[],
      });
      expect(preview.totals.subtotalMinor, 260000);
      expect(preview.totals.shippingMinor, 40000);
      expect(preview.totals.totalMinor, 300000);
      expect(preview.groups.single.deliveryFeeMinor, 40000);
      expect(preview.groups.single.totalMinor, 300000);
      expect(preview.items.single.name, 'Indoor Herb Garden Kit');
      expect(preview.paymentMethod, 'cod');
    });
  });

  group('Order parsing (backend serialize_order shape)', () {
    final Order order = Order.fromJson(<String, dynamic>{
      'id': 9001,
      'order_number': 'VOR-9001',
      'checkout_group_id': 'abc',
      'seller_id': 9,
      'status': 'pending_payment',
      'payment_status': 'cod_pending',
      'payment_method': 'cod',
      'delivery_method': 'standard',
      'subtotal_minor': 260000,
      'discount_minor': 0,
      'delivery_fee_minor': 40000,
      'total_minor': 300000,
      'address': <String, dynamic>{
        'full_name': 'Amine Benali',
        'phone': '0550123456',
        'wilaya': 'Alger',
        'wilaya_code': '16',
        'commune': 'Alger Centre',
        'address_line': '1 Rue Didouche Mourad',
      },
      'items': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 9101,
          'order_item_id': 9101,
          'product_id': 128,
          'variant_id': 286,
          'title': <String, String>{'en': 'Indoor Herb Garden Kit'},
          'variant': <String, dynamic>{
            'id': 286,
            'sku': 'VOR-0128-V1',
            'name': 'Basil + Mint + Parsley',
            'attributes': <String, String>{'herbs': 'Basil + Mint + Parsley'},
          },
          'sku': 'VOR-0128-V1',
          'quantity': 1,
          'unit_price_minor': 260000,
          'total_minor': 260000,
        },
      ],
      'shipment': <String, dynamic>{
        'id': 9201,
        'tracking_code': 'VOR-TRK-9001',
        'carrier': 'VORIO Delivery',
        'status': 'pending',
        'wilaya': 'Alger',
        'events': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 1,
            'status': 'pending',
            'location': 'Alger',
            'note': 'Shipment created',
            'created_at': '2026-12-15T10:30:00Z',
          },
        ],
      },
      'created_at': '2026-12-15T10:30:00Z',
    });

    test('delivery fee, tracking, localized item snapshot', () {
      expect(order.number, 'VOR-9001');
      expect(order.shippingMinor, 40000);
      expect(order.trackingNumber, 'VOR-TRK-9001');
      expect(order.addressSummary, contains('Rue Didouche'));
      expect(order.addressSummary, contains('Alger'));
      final OrderItem item = order.items.single;
      expect(item.id, '9101');
      expect(item.name, 'Indoor Herb Garden Kit');
      expect(item.variantName, 'Basil + Mint + Parsley');
      expect(item.sku, 'VOR-0128-V1');
    });

    test('status capabilities mirror backend transitions', () {
      expect(order.status, 'pending_payment');
      expect(order.canCancel, isTrue);
      expect(order.canReturn, isFalse);
      expect(
          Order.fromJson(<String, dynamic>{'id': 1, 'status': 'shipped'})
              .canReturn,
          isTrue);
      expect(
          Order.fromJson(<String, dynamic>{'id': 1, 'status': 'delivered'})
              .canReturn,
          isTrue);
      expect(
          Order.fromJson(
                  <String, dynamic>{'id': 1, 'status': 'delivered'})
              .canCancel,
          isFalse);
    });

    test('tracking events parse note/location', () {
      final OrderEvent e = order.events.single;
      expect(e.status, 'pending');
      expect(e.title, 'Shipment created');
      expect(e.location, 'Alger');
    });
  });

  group('Address contract', () {
    test('toJson sends address_line + clean wilaya + wilaya_code', () {
      const Address a = Address(
        fullName: 'Amine Benali',
        phone: '0550123456',
        wilaya: '16 – Alger',
        commune: 'Alger Centre',
        line1: '1 Rue Didouche Mourad',
        line2: 'Bâtiment B',
      );
      final Map<String, dynamic> json = a.toJson();
      expect(json['address_line'], '1 Rue Didouche Mourad, Bâtiment B');
      expect(json.containsKey('address_line1'), isFalse);
      expect(json['wilaya'], 'Alger');
      expect(json['wilaya_code'], '16');
      expect(json['full_name'], 'Amine Benali');
    });

    test('fromJson reads backend address_out (address_line first)', () {
      final Address a = Address.fromJson(<String, dynamic>{
        'id': 3,
        'label': 'Home',
        'full_name': 'Amine Benali',
        'phone': '0550123456',
        'wilaya': 'Alger',
        'wilaya_code': '16',
        'commune': 'Alger Centre',
        'address_line': '1 Rue Didouche Mourad',
        'is_default': true,
      });
      expect(a.line1, '1 Rue Didouche Mourad');
      expect(a.effectiveWilayaCode, '16');
      expect(a.wilayaName, 'Alger');
      expect(a.isDefault, isTrue);
    });
  });

  group('Home parsing (backend /home shape)', () {
    test('banners localized + link derivation, collections products', () {
      final HomeData home = HomeData.fromJson(<String, dynamic>{
        'banners': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 1,
            'title': <String, String>{
              'en': 'Everyday Tech from 6 900 DZD',
              'fr': 'La tech du quotidien dès 6 900 DA',
            },
            'image_url': 'http://127.0.0.1:8000/assets/banner.jpg',
            'link_url': '/collections/everyday-tech?placement=home_hero',
          },
        ],
        'categories': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 58,
            'slug': 'home-lifestyle',
            'names': <String, String>{'en': 'Home Lifestyle'},
            'name': 'Home Lifestyle',
            'image_url': null,
          },
        ],
        'picked_for_you': <dynamic>[backendProductJson()],
        'trending': <dynamic>[backendProductJson()],
        'limited_offers': <dynamic>[backendProductJson()],
        'collections': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 7,
            'slug': 'back-to-school',
            'title': <String, String>{'en': 'Back to School'},
            'description': <String, String>{'en': 'Essentials'},
            'image_url': null,
            'products': <dynamic>[backendProductJson()],
          },
        ],
      });
      expect(home.promotions.single.title, 'Everyday Tech from 6 900 DZD');
      expect(home.promotions.single.linkType, 'category');
      expect(home.promotions.single.linkValue, 'everyday-tech');
      expect(home.categories.single.name, 'Home Lifestyle');
      expect(home.pickedForYou.single.name, 'Indoor Herb Garden Kit');
      expect(home.collections.single.title, 'Back to School');
      expect(home.collections.single.products.single.id, '128');
    });
  });

  group('Review parsing', () {
    test('reviewer name from user.full_name, body comment', () {
      final Review r = Review.fromJson(<String, dynamic>{
        'id': 5,
        'user_id': 77,
        'order_item_id': 9101,
        'product_id': 128,
        'rating': 5,
        'body': 'Great kit',
        'comment': 'Great kit',
        'user': <String, dynamic>{
          'id': 77,
          'full_name': 'Amine Benali',
          'email': 'customer@vorio.dz',
        },
        'created_at': '2026-12-16T09:00:00Z',
      });
      expect(r.userName, 'Amine Benali');
      expect(r.comment, 'Great kit');
      expect(r.rating, 5);
    });
  });

  group('Category icon parsing', () {
    test('parses API icon slug with localized names', () {
      final Category c = Category.fromJson(<String, dynamic>{
        'id': 11,
        'slug': 'phones',
        'names': <String, String>{'en': 'Phones', 'fr': 'Téléphones'},
        'icon': 'smartphone',
        'image_url': null,
      });
      expect(c.icon, 'smartphone');
      expect(c.name, 'Phones');
    });
  });

  group('ProductQuery', () {
    test('builds API params and supports pagination copies', () {
      const ProductQuery q = ProductQuery(
        search: 'headphones',
        categoryId: '5',
        minPriceMinor: 100000,
        inStock: true,
        sort: 'price_asc',
        limit: 20,
      );
      final Map<String, dynamic> params = q.toParams();
      expect(params['search'], 'headphones');
      expect(params['category_id'], '5');
      expect(params['min_price_minor'], 100000);
      expect(params['in_stock'], isTrue);
      expect(params['sort'], 'price_asc');
      expect(q.copyWith(page: 2).page, 2);
      expect(q.copyWith(clearPrices: true).minPriceMinor, isNull);
    });
  });
}
