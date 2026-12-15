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
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                l10n.t('reviews'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            TextButton.icon(
              onPressed: () => _writeReview(context, ref, l10n),
              icon: const Icon(Icons.rate_review_outlined, size: 18),
              label: Text(l10n.t('write_review')),
            ),
          ],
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

  Future<void> _writeReview(
      BuildContext context, WidgetRef ref, AppLocalizations l10n) async {
    final bool loggedIn = ref.read(authProvider).isLoggedIn;
    if (!loggedIn) {
      await showLoginRequired(context);
      return;
    }
    int rating = 5;
    final TextEditingController commentCtrl = TextEditingController();
    final bool? submitted = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return AlertDialog(
              title: Text(l10n.t('write_review')),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    l10n.t('your_rating'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: List<Widget>.generate(5, (int i) {
                      return IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: Icon(
                          i < rating ? Icons.star : Icons.star_border,
                          color: AppColors.amber,
                          size: 34,
                        ),
                        onPressed: () => setState(() => rating = i + 1),
                      );
                    }),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: commentCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: l10n.t('comment'),
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(l10n.t('cancel')),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(l10n.t('submit_review')),
                ),
              ],
            );
          },
        );
      },
    );
    if (submitted != true) {
      commentCtrl.dispose();
      return;
    }
    try {
      await ref
          .read(reviewRepositoryProvider)
          .addReview(product.id, rating, commentCtrl.text);
      ref.invalidate(reviewsProvider(product.id));
      if (context.mounted) showAppSnack(context, l10n.t('thanks_review'));
    } catch (e) {
      if (context.mounted) {
        showAppSnack(
          context,
          e is ApiFailure
              ? e.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
        );
      }
    } finally {
      commentCtrl.dispose();
    }
  }
}
