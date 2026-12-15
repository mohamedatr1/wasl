import 'package:flutter/material.dart';

import '../../core/design_system/tokens.dart';
import '../../core/localization/app_localizations.dart';

/// Legal information: privacy policy and terms of service, localized.
/// Content comes from localization keys (`privacy_body` / `terms_body`) so
/// EN/FR/AR stay first-class; no fabricated capabilities are described.
class LegalScreen extends StatefulWidget {
  const LegalScreen({super.key, this.initialTerms = false});

  final bool initialTerms;

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends State<LegalScreen> {
  late bool _terms;

  @override
  void initState() {
    super.initState();
    _terms = widget.initialTerms;
  }

  Widget _segment(String label, bool selected, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? VColors.ink : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : VColors.muted,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('legal_title'))),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: VColors.surfaceAlt,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: <Widget>[
                  _segment(l10n.t('privacy_policy'), !_terms,
                      () => setState(() => _terms = false)),
                  _segment(l10n.t('terms_of_service'), _terms,
                      () => setState(() => _terms = true)),
                ],
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              child: SelectableText(
                l10n.t(_terms ? 'terms_body' : 'privacy_body'),
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: VColors.text,
                    ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
