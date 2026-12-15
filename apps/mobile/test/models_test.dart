import 'package:flutter_test/flutter_test.dart';
import 'package:vorio_marketplace/core/models/market_models.dart';

void main() {
  group('Product parsing', () {
    test('parses API product with variants, seller and images', () {
      final Product p = Product.fromJson(<String, dynamic>{
        'id': 42,
        'slug': 'studio-headphones',
        'name': 'Studio Wireless Headphones',
        'price_minor': 2490000,
        'old_price_minor': 3990000,
        'avg_rating': 4.7,
        'rating_count': 1245,
        'stock_quantity': 8,
        'images': <Map<String, String>>[
          <String, String>{'url': 'https://cdn.example.com/a.jpg'},
          <String, String>{'url': 'https://cdn.example.com/b.jpg'},
        ],
        'seller': <String, dynamic>{
          'id': 7,
          'name': 'Sony Official Store',
          'slug': 'sony',
          'verified': true,
        },
        'brand': <String, dynamic>{'id': 3, 'name': 'Sony'},
        'category': <String, dynamic>{
          'id': 5,
          'name': 'Audio',
          'slug': 'audio',
        },
        'variants': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 11,
            'price_minor': 2490000,
            'stock': 8,
            'attributes': <String, String>{'Color': 'Black'},
          },
        ],
        'attributes': <String, String>{'Battery': '40h', 'Bluetooth': '5.3'},
      });

      expect(p.id, '42');
      expect(p.routeId, 'studio-headphones');
      expect(p.priceMinor, 2490000);
      expect(p.discountPercent, 38);
      expect(p.rating, 4.7);
      expect(p.ratingCount, 1245);
      expect(p.inStock, isTrue);
      expect(p.stock, 8);
      expect(p.seller.name, 'Sony Official Store');
      expect(p.seller.verified, isTrue);
      expect(p.variants.single.attributes['Color'], 'Black');
      expect(p.attributes['Battery'], '40h');
      expect(p.imageUrl, contains('a.jpg'));
    });

    test('tolerates alternate key spellings and sold-out status', () {
      final Product p = Product.fromJson(<String, dynamic>{
        'id': 'x1',
        'title': 'Sneakers',
        'current_price_minor': 1690000,
        'compare_at_price_minor': 2190000,
        'rating': '4.6',
        'status': 'out_of_stock',
        'thumbnail_url': 'https://cdn.example.com/s.jpg',
      });
      expect(p.name, 'Sneakers');
      expect(p.priceMinor, 1690000);
      expect(p.rating, 4.6);
      expect(p.inStock, isFalse);
      expect(p.imageUrl, contains('s.jpg'));
    });

    test('toJson/fromJson round-trips for local persistence', () {
      const Product p = Product(
        id: '9',
        slug: 'lamp',
        name: 'Lamp',
        priceMinor: 450000,
        images: <String>['https://cdn.example.com/l.jpg'],
        rating: 4.5,
        ratingCount: 12,
      );
      final Product restored = Product.fromJson(p.toJson());
      expect(restored.id, '9');
      expect(restored.name, 'Lamp');
      expect(restored.priceMinor, 450000);
      expect(restored.imageUrl, contains('l.jpg'));
    });
  });

  group('ProductPage parsing', () {
    test('reads envelope pagination', () {
      final ProductPage page = ProductPage.fromJson(<String, dynamic>{
        'items': <Map<String, dynamic>>[
          <String, dynamic>{'id': 1, 'name': 'A', 'price_minor': 100},
          <String, dynamic>{'id': 2, 'name': 'B', 'price_minor': 200},
        ],
        'total': 25,
        'page': 1,
        'limit': 2,
      });
      expect(page.items.length, 2);
      expect(page.total, 25);
      expect(page.hasMore, isTrue);
    });

    test('reads raw arrays', () {
      final ProductPage page = ProductPage.fromJson(<dynamic>[
        <String, dynamic>{'id': 1, 'name': 'A'},
      ]);
      expect(page.items.single.name, 'A');
      expect(page.hasMore, isFalse);
    });
  });

  group('Cart parsing & display math', () {
    final Cart cart = Cart.fromJson(<String, dynamic>{
      'groups': <Map<String, dynamic>>[
        <String, dynamic>{
          'seller': <String, dynamic>{'id': 7, 'name': 'Sony Official Store'},
          'items': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'i1',
              'product_id': '42',
              'quantity': 1,
              'unit_price_minor': 2490000,
              'line_total_minor': 2490000,
              'product': <String, dynamic>{
                'id': 42,
                'name': 'Studio Wireless Headphones',
                'price_minor': 2490000,
              },
            },
          ],
        },
        <String, dynamic>{
          'seller': <String, dynamic>{'id': 9, 'name': 'Nike Store'},
          'items': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'i2',
              'product_id': '77',
              'quantity': 1,
              'unit_price_minor': 1690000,
              'line_total_minor': 1690000,
              'product': <String, dynamic>{
                'id': 77,
                'name': 'Classic Sneakers',
                'price_minor': 1690000,
              },
            },
          ],
        },
      ],
      'totals': <String, dynamic>{
        'subtotal_minor': 4180000,
        'discount_minor': 0,
        'shipping_minor': 40000,
        'total_minor': 4220000,
      },
    });

    test('groups items by seller', () {
      expect(cart.groupedItems.length, 2);
      expect(cart.groupedItems[0].sellerName, 'Sony Official Store');
      expect(cart.groupedItems[0].subtotalMinor, 2490000);
      expect(cart.groupedItems[1].sellerName, 'Nike Store');
      expect(cart.itemCount, 2);
    });

    test('uses backend-recalculated totals', () {
      expect(cart.totals.subtotalMinor, 4180000);
      expect(cart.totals.shippingMinor, 40000);
      expect(cart.totals.totalMinor, 4220000);
      // Display fallback math agrees with the server subtotal here.
      expect(cart.computedSubtotalMinor, 4180000);
    });

    test('derives groups from flat items when needed', () {
      final Cart flat = Cart.fromJson(<String, dynamic>{
        'items': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'a',
            'quantity': 2,
            'unit_price_minor': 10000,
            'seller_id': 's1',
            'seller_name': 'Store One',
          },
          <String, dynamic>{
            'id': 'b',
            'quantity': 1,
            'unit_price_minor': 5000,
            'seller_id': 's1',
            'seller_name': 'Store One',
          },
        ],
      });
      expect(flat.groupedItems.length, 1);
      expect(flat.groupedItems.single.itemCount, 3);
      expect(flat.groupedItems.single.subtotalMinor, 25000);
    });
  });

  group('Order parsing', () {
    test('parses order with items and cancellation rule', () {
      final Order order = Order.fromJson(<String, dynamic>{
        'id': 501,
        'order_number': 'VOR-501',
        'status': 'pending',
        'total_minor': 2530000,
        'subtotal_minor': 2490000,
        'shipping_minor': 40000,
        'created_at': '2026-12-15T10:30:00Z',
        'items': <Map<String, dynamic>>[
          <String, dynamic>{
            'product_id': 42,
            'name': 'Studio Wireless Headphones',
            'quantity': 1,
            'unit_price_minor': 2490000,
          },
        ],
      });
      expect(order.number, 'VOR-501');
      expect(order.status, 'pending');
      expect(order.canCancel, isTrue);
      expect(order.items.single.quantity, 1);
      expect(order.createdAt?.year, 2026);
    });
  });

  group('Home parsing', () {
    test('parses promotions and sections', () {
      final HomeData home = HomeData.fromJson(<String, dynamic>{
        'promotions': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 1,
            'title': 'Good finds. Better everyday.',
            'image_url': 'https://cdn.example.com/promo.jpg',
            'link_type': 'category',
            'link_value': 'audio',
          },
        ],
        'categories': <Map<String, dynamic>>[
          <String, dynamic>{'id': 5, 'name': 'Tech', 'slug': 'tech'},
        ],
        'picked_for_you': <Map<String, dynamic>>[
          <String, dynamic>{'id': 1, 'name': 'Headphones', 'price_minor': 2490000},
        ],
        'trending': <Map<String, dynamic>>[
          <String, dynamic>{'id': 2, 'name': 'Sneakers', 'price_minor': 1690000},
        ],
        'limited_offers': <Map<String, dynamic>>[
          <String, dynamic>{'id': 3, 'name': 'Speaker', 'price_minor': 990000},
        ],
        'collections': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 1,
            'title': 'Audio essentials',
            'category_id': 5,
          },
        ],
      });
      expect(home.promotions.single.title, contains('Good finds'));
      expect(home.categories.single.slug, 'tech');
      expect(home.pickedForYou.single.name, 'Headphones');
      expect(home.trending.single.name, 'Sneakers');
      expect(home.limitedOffers.single.name, 'Speaker');
      expect(home.collections.single.title, 'Audio essentials');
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
      expect(params['page'], 1);
      expect(q.copyWith(page: 2).page, 2);
      expect(q.copyWith(clearPrices: true).minPriceMinor, isNull);
    });

    test('equality for provider families', () {
      expect(const ProductQuery(search: 'a') ==
          const ProductQuery(search: 'a'), isTrue);
      expect(const ProductQuery(search: 'a') ==
          const ProductQuery(search: 'b'), isFalse);
    });
  });
}
