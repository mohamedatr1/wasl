import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Maps a category slug / English name / API `icon` slug to a Material
/// icon. Robust token matching on slug+name; never falls back to a letter.
class CategoryIcon extends StatelessWidget {
  const CategoryIcon({
    super.key,
    required this.slug,
    this.name = '',
    this.iconSlug = '',
    this.size = 26,
    this.color = AppColors.primary,
  });

  final String slug;
  final String name;
  final String iconSlug;
  final double size;
  final Color color;

  static bool _has(Set<String> tokens, List<String> keywords) {
    for (final String k in keywords) {
      if (tokens.contains(k) || tokens.contains('${k}s')) return true;
    }
    return false;
  }

  static IconData iconFor({String slug = '', String name = '', String iconSlug = ''}) {
    final String probe = '$iconSlug $slug $name'.toLowerCase();
    final Set<String> tokens =
        probe.split(RegExp(r'[^a-z0-9]+')).where((String t) => t.isNotEmpty).toSet();

    if (_has(tokens, <String>['smartphone', 'phone', 'mobile', 'telephone'])) {
      return Icons.smartphone;
    }
    if (_has(tokens, <String>['laptop', 'notebook', 'computer', 'pc'])) {
      return Icons.laptop;
    }
    if (_has(tokens, <String>['tv', 'television', 'monitor'])) return Icons.tv;
    if (_has(tokens, <String>['baby', 'kids', 'kid', 'children', 'child'])) {
      return Icons.child_care;
    }
    if (_has(tokens, <String>['toy', 'toys', 'game', 'games', 'gaming'])) {
      return Icons.sports_esports;
    }
    if (_has(tokens, <String>['book', 'books', 'reading', 'stationery'])) {
      return Icons.menu_book;
    }
    if (_has(tokens, <String>['shoes', 'shoe', 'footwear', 'sneaker', 'sneakers', 'boots'])) {
      return Icons.shopping_bag;
    }
    if (_has(tokens, <String>['fashion', 'clothes', 'clothing', 'apparel', 'wear'])) {
      return Icons.checkroom;
    }
    if (_has(tokens, <String>['beauty', 'spa', 'cosmetic', 'cosmetics', 'makeup'])) {
      return Icons.spa;
    }
    if (_has(tokens, <String>['bike', 'bicycle', 'cycling'])) {
      return Icons.directions_bike;
    }
    if (_has(tokens, <String>['sport', 'sports', 'fitness', 'gym', 'outdoor'])) {
      return Icons.fitness_center;
    }
    if (_has(tokens, <String>['car', 'auto', 'vehicle', 'automotive'])) {
      return Icons.directions_car;
    }
    if (_has(tokens, <String>['kitchen', 'cooking'])) return Icons.kitchen;
    if (_has(tokens, <String>['pet', 'pets', 'animal'])) return Icons.pets;
    if (_has(tokens, <String>['travel', 'flight', 'trip'])) return Icons.flight;
    if (_has(tokens, <String>['grocery', 'food', 'supermarket', 'market'])) {
      return Icons.shopping_cart;
    }
    if (_has(tokens, <String>['home', 'house', 'furniture', 'living', 'household'])) {
      return Icons.home;
    }
    if (_has(tokens, <String>['tech', 'electronics', 'electronic', 'gadget'])) {
      return Icons.devices;
    }
    return Icons.category;
  }

  @override
  Widget build(BuildContext context) {
    return Icon(
      iconFor(slug: slug, name: name, iconSlug: iconSlug),
      size: size,
      color: color,
    );
  }
}
