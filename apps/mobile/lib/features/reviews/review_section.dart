import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/errors/api_error.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';

class ReviewSection extends ConsumerWidget {
  const ReviewSection({super.key, required this.product});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<List<Review>> reviewsAsync =
        ref.watch(reviewsProvider(product.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Read-only here: writing a review happens from a delivered
        // order's items (backend ReviewIn requires order_item_id).
        Text(
          l10n.t('reviews'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        Row(
          children: <Widget>[
            RatingStars(rating: product.rating, size: 18),
            const SizedBox(width: 8),
            Text(
              '${formatRating(product.rating)} · ${l10n.t('reviews_count', <String, String>{'count': '${product.ratingCount}'})}',
              style: const TextStyle(color: AppColors.muted, fontSize: 13),
            ),
          ],
        ),
        const SizedBox(height: 12),
        reviewsAsync.when(
          loading: () => const Column(
            children: <Widget>[
              SkeletonBox(height: 64, radius: 12),
              SizedBox(height: 10),
              SkeletonBox(height: 64, radius: 12),
            ],
          ),
          error: (Object error, StackTrace _) => ErrorState(
            message: error is ApiFailure
                ? error.friendlyMessage(l10n)
                : l10n.t('something_went_wrong'),
            onRetry: () => ref.invalidate(reviewsProvider(product.id)),
          ),
          data: (List<Review> reviews) {
            if (reviews.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  l10n.t('no_reviews_yet'),
                  style: const TextStyle(color: AppColors.muted),
                ),
              );
            }
            return Column(
              children: reviews.map((Review r) => _reviewTile(r, l10n)).toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _reviewTile(Review r, AppLocalizations l10n) {
    final String initials = r.userName.trim().isEmpty
        ? '?'
        : r.userName.trim().characters.first;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 18,
                  backgroundColor: AppColors.softGreen,
                  child: Text(
                    initials,
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        r.userName.isEmpty ? '—' : r.userName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        formatDate(r.createdAt, l10n.languageCode),
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                RatingStars(rating: r.rating, size: 15),
              ],
            ),
            if (r.comment.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Text(r.comment, style: const TextStyle(height: 1.45)),
            ],
            if (r.verifiedPurchase) ...<Widget>[
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  const Icon(Icons.verified,
                      size: 14, color: AppColors.success),
                  const SizedBox(width: 4),
                  Text(
                    l10n.t('verified'),
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.success),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

}
