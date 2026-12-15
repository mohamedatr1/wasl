import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../design_system/tokens.dart';

/// Maps a category slug / English name / API `icon` slug to a Lucide
/// outline icon. Robust token matching on slug+name; never a letter.
class CategoryIcon extends StatelessWidget {
  const CategoryIcon({
    super.key,
    required this.slug,
    this.name = '',
    this.iconSlug = '',
    this.size = 26,
    this.color = VColors.primary,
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

  static IconData iconFor(
      {String slug = '', String name = '', String iconSlug = ''}) {
    final String probe = '$iconSlug $slug $name'.toLowerCase();
    final Set<String> tokens = probe
        .split(RegExp(r'[^a-z0-9]+'))
        .where((String t) => t.isNotEmpty)
        .toSet();

    if (_has(tokens, <String>['smartphone', 'phone', 'mobile', 'telephone'])) {
      return LucideIcons.smartphone;
    }
    if (_has(tokens, <String>['laptop', 'notebook', 'computer', 'pc'])) {
      return LucideIcons.laptop;
    }
    if (_has(tokens, <String>['tv', 'television'])) return LucideIcons.tv;
    if (_has(tokens, <String>['monitor', 'display', 'screen']))
      return LucideIcons.monitor;
    if (_has(tokens, <String>['baby', 'kids', 'kid', 'children', 'child'])) {
      return LucideIcons.baby;
    }
    if (_has(tokens, <String>['toy', 'toys', 'game', 'games', 'gaming'])) {
      return LucideIcons.gamepad2;
    }
    if (_has(tokens, <String>['book', 'books', 'reading', 'stationery'])) {
      return LucideIcons.bookOpen;
    }
    if (_has(tokens, <String>[
      'shoe',
      'shoes',
      'footwear',
      'sneaker',
      'sneakers',
      'boots'
    ])) {
      return LucideIcons.footprints;
    }
    if (_has(tokens, <String>[
      'fashion',
      'clothes',
      'clothing',
      'apparel',
      'wear',
      'bag',
      'bags'
    ])) {
      return LucideIcons.shirt;
    }
    if (_has(
        tokens, <String>['beauty', 'spa', 'cosmetic', 'cosmetics', 'makeup'])) {
      return LucideIcons.sparkles;
    }
    if (_has(tokens, <String>['bike', 'bicycle', 'cycling'])) {
      return LucideIcons.bike;
    }
    if (_has(
        tokens, <String>['sport', 'sports', 'fitness', 'gym', 'outdoor'])) {
      return LucideIcons.dumbbell;
    }
    if (_has(tokens, <String>['car', 'auto', 'vehicle', 'automotive'])) {
      return LucideIcons.car;
    }
    if (_has(tokens, <String>['kitchen', 'cooking', 'cookware']))
      return LucideIcons.chefHat;
    if (_has(tokens, <String>['pet', 'pets', 'animal']))
      return LucideIcons.pawPrint;
    if (_has(tokens, <String>['travel', 'flight', 'trip']))
      return LucideIcons.plane;
    if (_has(tokens, <String>['grocery', 'food', 'supermarket', 'market'])) {
      return LucideIcons.shoppingCart;
    }
    if (_has(tokens, <String>['headphone', 'headphones', 'audio', 'sound'])) {
      return LucideIcons.headphones;
    }
    if (_has(tokens, <String>['camera', 'photo'])) return LucideIcons.camera;
    if (_has(tokens, <String>['watch', 'wearable', 'smartwatch']))
      return LucideIcons.watch;
    if (_has(tokens,
        <String>['home', 'house', 'furniture', 'living', 'household'])) {
      return LucideIcons.house;
    }
    if (_has(tokens, <String>['tech', 'electronics', 'electronic', 'gadget'])) {
      return LucideIcons.cpu;
    }
    return LucideIcons.tag;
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
