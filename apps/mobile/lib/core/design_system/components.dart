import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';

import '../models/market_models.dart';
import '../widgets/category_icon.dart';
import '../widgets/common_widgets.dart';
import 'tokens.dart';

enum VButtonKind { primary, secondary, ghost }

/// Editorial button: ink primary, outlined secondary, quiet ghost.
/// Radius 10 (never an endless pill), optional leading icon + loading.
class VButton extends StatelessWidget {
  const VButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = VButtonKind.primary,
    this.icon,
    this.loading = false,
    this.expand = true,
    this.small = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final VButtonKind kind;
  final IconData? icon;
  final bool loading;
  final bool expand;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null && !loading;
    final Widget child = loading
        ? const SizedBox(
            width: 18,
            height: 18,
            child:
                CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
        : (icon != null
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(icon, size: 18),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(label,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ],
              )
            : Text(label, maxLines: 1, overflow: TextOverflow.ellipsis));

    final ButtonStyle primaryStyle = ElevatedButton.styleFrom(
      backgroundColor: VColors.primary,
      foregroundColor: Colors.white,
      elevation: 0,
      minimumSize: Size(expand ? double.infinity : 0, small ? 42 : 50),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(VRadius.button)),
    );
    final ButtonStyle secondaryStyle = OutlinedButton.styleFrom(
      foregroundColor: VColors.ink,
      side: const BorderSide(color: VColors.border),
      elevation: 0,
      minimumSize: Size(expand ? double.infinity : 0, small ? 42 : 48),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(VRadius.button)),
    );
    final ButtonStyle ghostStyle = TextButton.styleFrom(
      foregroundColor: VColors.primary,
      minimumSize: Size(expand ? double.infinity : 0, small ? 40 : 48),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(VRadius.button)),
    );

    switch (kind) {
      case VButtonKind.primary:
        return ElevatedButton(
            onPressed: enabled ? onPressed : null,
            style: primaryStyle,
            child: child);
      case VButtonKind.secondary:
        return OutlinedButton(
            onPressed: enabled ? onPressed : null,
            style: secondaryStyle,
            child: child);
      case VButtonKind.ghost:
        return TextButton(
            onPressed: enabled ? onPressed : null,
            style: ghostStyle,
            child: child);
    }
  }
}

/// Quiet bordered square icon button (48dp target).
class VIconButton extends StatelessWidget {
  const VIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.color = VColors.ink,
    this.filled = false,
    this.size = 40,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color color;
  final bool filled;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: filled ? VColors.ink : VColors.surface,
        borderRadius: BorderRadius.circular(VRadius.button),
        border: Border.all(color: filled ? VColors.ink : VColors.border),
      ),
      child: IconButton(
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        constraints: BoxConstraints(minWidth: size, minHeight: size),
        icon: Icon(icon, size: 20, color: filled ? Colors.white : color),
        onPressed: onPressed,
      ),
    );
  }
}

/// Soft-box search field (consistent everywhere; not a giant pill).
class VSearchField extends StatefulWidget {
  const VSearchField({
    super.key,
    required this.hint,
    this.controller,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
  });

  final String hint;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  @override
  State<VSearchField> createState() => _VSearchFieldState();
}

class _VSearchFieldState extends State<VSearchField> {
  late final TextEditingController _controller =
      widget.controller ?? TextEditingController();

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      autofocus: widget.autofocus,
      textInputAction: TextInputAction.search,
      onChanged: (String v) {
        setState(() {});
        widget.onChanged?.call(v);
      },
      onSubmitted: widget.onSubmitted,
      decoration: InputDecoration(
        hintText: widget.hint,
        prefixIcon: const Icon(LucideIcons.search, size: 20),
        suffixIcon: _controller.text.isEmpty
            ? null
            : IconButton(
                icon: const Icon(LucideIcons.x, size: 18),
                onPressed: () {
                  _controller.clear();
                  setState(() {});
                  widget.onChanged?.call('');
                },
              ),
        filled: true,
        fillColor: VColors.surfaceAlt,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(VRadius.input),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(VRadius.input),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(VRadius.input),
          borderSide: const BorderSide(color: VColors.ink, width: 1.2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      ),
    );
  }
}

/// Restrained clay discount badge (tint bg + dark clay text, ≥4.5:1).
class VDiscountBadge extends StatelessWidget {
  const VDiscountBadge({super.key, required this.percent});

  final int percent;

  @override
  Widget build(BuildContext context) {
    if (percent <= 0) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: VColors.clayTint,
        borderRadius: BorderRadius.circular(VRadius.chip),
      ),
      child: Text(
        '-$percent%',
        style: const TextStyle(
          color: VColors.clayDark,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
    );
  }
}

/// Category rail item (chosen approach): quiet mineral-tinted rounded
/// square with icon/image + full label under it (2 lines max, never a
/// single-letter avatar, never 1-line truncation).
class CategoryRailItem extends StatelessWidget {
  const CategoryRailItem({
    super.key,
    required this.category,
    required this.onTap,
  });

  final Category category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(VRadius.card),
      child: SizedBox(
        width: 88,
        child: Column(
          children: <Widget>[
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: VColors.surface,
                borderRadius: BorderRadius.circular(VRadius.card),
                border: Border.all(color: VColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: category.imageUrl.isNotEmpty
                  ? AppNetworkImage(
                      url: category.imageUrl,
                      cacheWidth: 200,
                      fallbackLabel: category.name,
                    )
                  : Center(
                      child: CategoryIcon(
                        slug: category.slug,
                        name: category.name,
                        iconSlug: category.icon,
                        size: 28,
                        color: VColors.ink,
                      ),
                    ),
            ),
            const SizedBox(height: 7),
            Text(
              category.name,
              maxLines: 3,
              softWrap: true,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.25,
                color: VColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
