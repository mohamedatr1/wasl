import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final bool seen = await onboardingSeen();
      if (!mounted) return;
      context.go(seen ? '/home' : '/onboarding');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const WaslLogo(),
            const SizedBox(height: 16),
            Text(
              context.l10n.t('tagline'),
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 28),
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingPage {
  const _OnboardingPage(this.icon, this.titleKey, this.bodyKey, this.color);
  final IconData icon;
  final String titleKey;
  final String bodyKey;
  final Color color;
}

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _controller = PageController();
  int _page = 0;

  static const List<_OnboardingPage> _pages = <_OnboardingPage>[
    _OnboardingPage(LucideIcons.shoppingBag, 'onboarding_title_1',
        'onboarding_body_1', AppColors.primary),
    _OnboardingPage(LucideIcons.percent, 'onboarding_title_2',
        'onboarding_body_2', AppColors.accent),
    _OnboardingPage(LucideIcons.truck, 'onboarding_title_3',
        'onboarding_body_3', AppColors.primary),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish({bool goToAuth = false}) async {
    await markOnboardingSeen();
    if (!mounted) return;
    if (goToAuth) {
      context.go('/auth');
    } else {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final Locale locale = ref.watch(localeProvider);
    final bool isLast = _page == _pages.length - 1;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: <Widget>[
                  const WaslLogo(compact: true),
                  const Spacer(),
                  _LanguagePills(
                    current: locale,
                    onChanged: (Locale l) =>
                        ref.read(localeProvider.notifier).setLocale(l),
                  ),
                  TextButton(
                    onPressed: () => _finish(),
                    child: Text(l10n.t('skip')),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (int i) => setState(() => _page = i),
                itemBuilder: (BuildContext context, int index) {
                  final _OnboardingPage page = _pages[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Container(
                          width: 76,
                          height: 76,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: page.color.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: index == 0
                              ? const WaslLogo(iconOnly: true)
                              : Icon(page.icon, size: 38, color: page.color),
                        ),
                        const SizedBox(height: 28),
                        Text(
                          l10n.t(page.titleKey),
                          textAlign: TextAlign.start,
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(
                                fontSize: 30,
                                height: 1.2,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          l10n.t(page.bodyKey),
                          textAlign: TextAlign.start,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 15,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            // Dots
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List<Widget>.generate(_pages.length, (int i) {
                final bool active = i == _page;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: active ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: active ? AppColors.primary : AppColors.border,
                    borderRadius: BorderRadius.circular(8),
                  ),
                );
              }),
            ),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    l10n.t('choose_language'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: <Widget>[
                      _langChip(context, ref, const Locale('ar'), 'العربية'),
                      _langChip(context, ref, const Locale('fr'), 'Français'),
                      _langChip(context, ref, const Locale('en'), 'English'),
                    ],
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () {
                      if (isLast) {
                        _finish(goToAuth: true);
                      } else {
                        _controller.nextPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                        );
                      }
                    },
                    child:
                        Text(isLast ? l10n.t('get_started') : l10n.t('next')),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => _finish(),
                    child: Text(l10n.t('continue_as_guest')),
                  ),
                  Text(
                    l10n.t('guest_browse_note'),
                    textAlign: TextAlign.center,
                    style:
                        const TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _langChip(
      BuildContext context, WidgetRef ref, Locale locale, String label) {
    final Locale current = ref.watch(localeProvider);
    final bool selected = current.languageCode == locale.languageCode;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => ref.read(localeProvider.notifier).setLocale(locale),
    );
  }
}

class _LanguagePills extends StatelessWidget {
  const _LanguagePills({required this.current, required this.onChanged});

  final Locale current;
  final ValueChanged<Locale> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget pill(Locale locale, String label) {
      final bool selected = current.languageCode == locale.languageCode;
      return GestureDetector(
        onTap: () => onChanged(locale),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : AppColors.muted,
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        pill(const Locale('ar'), 'العربية'),
        const SizedBox(width: 4),
        pill(const Locale('fr'), 'Français'),
        const SizedBox(width: 4),
        pill(const Locale('en'), 'English'),
      ],
    );
  }
}
