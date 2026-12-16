import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../core/design_system/tokens.dart';
import '../../core/errors/api_error.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';

/// Active offers/coupons for the signed-in user (GET /coupons/available).
class CouponsScreen extends ConsumerWidget {
  const CouponsScreen({super.key});

  String _describe(AppLocalizations l10n, AvailableCoupon c) {
    if (c.kind == 'free_shipping') return l10n.t('free_shipping');
    if (c.discountType == 'percent' && c.percent != null) {
      return '-${c.percent!.toStringAsFixed(c.percent! % 1 == 0 ? 0 : 1)}%';
    }
    if (c.valueMinor > 0) {
      return formatMoneyMinor(c.valueMinor, l10n.languageCode);
    }
    return c.kind;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<List<AvailableCoupon>> async = ref.watch(couponsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('offers_coupons'))),
      body: async.when(
        loading: () => ListView(
          padding: const EdgeInsets.all(16),
          children: const <Widget>[
            SkeletonBox(height: 96, radius: 14),
            SizedBox(height: 10),
            SkeletonBox(height: 96, radius: 14),
          ],
        ),
        error: (Object e, StackTrace _) => ErrorState(
          message: e is ApiFailure
              ? e.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
          onRetry: () => ref.invalidate(couponsProvider),
        ),
        data: (List<AvailableCoupon> coupons) {
          if (coupons.isEmpty) {
            return EmptyState(
              icon: LucideIcons.ticketPercent,
              title: l10n.t('offers_coupons'),
              body: l10n.t('coupons_empty'),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(couponsProvider),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: coupons.length,
              separatorBuilder: (BuildContext context, int index) =>
                  const SizedBox(height: 10),
              itemBuilder: (BuildContext context, int index) {
                final AvailableCoupon c = coupons[index];
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: VColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: VColors.border),
                  ),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: VColors.clayTint,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(LucideIcons.ticketPercent,
                            color: VColors.clayDark, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              _describe(l10n, c),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                  color: VColors.ink),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              c.code,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.1,
                                  color: VColors.clayDark,
                                  fontSize: 13),
                            ),
                            const SizedBox(height: 3),
                            Wrap(
                              spacing: 10,
                              children: <Widget>[
                                if (c.minOrderMinor > 0)
                                  Text(
                                    '${l10n.t('min_order')}: ${formatMoneyMinor(c.minOrderMinor, l10n.languageCode)}',
                                    style: const TextStyle(
                                        color: VColors.muted, fontSize: 12),
                                  ),
                                if (c.firstOrderOnly)
                                  Text(
                                    l10n.t('first_order_only_badge'),
                                    style: const TextStyle(
                                        color: VColors.primary,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12),
                                  ),
                                if (c.expiresAt != null)
                                  Text(
                                    formatDate(c.expiresAt, l10n.languageCode),
                                    style: const TextStyle(
                                        color: VColors.muted, fontSize: 12),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: c.code));
                          if (context.mounted) {
                            showAppSnack(context, l10n.t('code_copied'));
                          }
                        },
                        icon: const Icon(LucideIcons.copy, size: 16),
                        label: Text(l10n.t('copy_code')),
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
