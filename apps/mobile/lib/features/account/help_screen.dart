import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/design_system/tokens.dart';
import '../../core/localization/app_localizations.dart';

/// Help & support: delivery, returns, payments and contact (localized copy).
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('help_support'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: <Widget>[
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: VColors.primaryLight,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(LucideIcons.lifeBuoy,
                size: 30, color: VColors.primary),
          ),
          const SizedBox(height: 18),
          SelectableText(
            l10n.t('help_body'),
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: VColors.text,
                  height: 1.55,
                ),
          ),
        ],
      ),
    );
  }
}
