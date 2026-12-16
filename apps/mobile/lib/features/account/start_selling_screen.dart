import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../core/design_system/components.dart';
import '../../core/design_system/tokens.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/widgets/common_widgets.dart';

/// Self-service seller onboarding (mobile): creates a PENDING store via
/// PUT /seller/store (the API upgrades the account to role=seller).
/// An admin approves it in Admin → Sellers before publishing unlocks.
class StartSellingScreen extends ConsumerStatefulWidget {
  const StartSellingScreen({super.key});

  @override
  ConsumerState<StartSellingScreen> createState() => _StartSellingScreenState();
}

class _StartSellingScreenState extends ConsumerState<StartSellingScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _description = TextEditingController();
  String _wilaya = '16 – Alger';
  bool _saving = false;

  static const List<String> _wilayas = <String>[
    '01 – Adrar',
    '02 – Chlef',
    '03 – Laghouat',
    '04 – Oum El Bouaghi',
    '05 – Batna',
    '06 – Béjaïa',
    '07 – Biskra',
    '08 – Béchar',
    '09 – Blida',
    '10 – Bouira',
    '11 – Tamanrasset',
    '12 – Tébessa',
    '13 – Tlemcen',
    '14 – Tiaret',
    '15 – Tizi Ouzou',
    '16 – Alger',
    '17 – Djelfa',
    '18 – Jijel',
    '19 – Sétif',
    '20 – Saïda',
    '21 – Skikda',
    '22 – Sidi Bel Abbès',
    '23 – Annaba',
    '24 – Guelma',
    '25 – Constantine',
    '26 – Médéa',
    '27 – Mostaganem',
    "28 – M'Sila",
    '29 – Mascara',
    '30 – Ouargla',
    '31 – Oran',
    '32 – El Bayadh',
    '33 – Illizi',
    '34 – Bordj Bou Arréridj',
    '35 – Boumerdès',
    '36 – El Tarf',
    '37 – Tindouf',
    '38 – Tissemsilt',
    '39 – El Oued',
    '40 – Khenchela',
    '41 – Souk Ahras',
    '42 – Tipaza',
    '43 – Mila',
    '44 – Aïn Defla',
    '45 – Naâma',
    '46 – Aïn Témouchent',
    '47 – Ghardaïa',
    '48 – Relizane',
    '49 – Timimoun',
    '50 – Bordj Badji Mokhtar',
    '51 – Ouled Djellal',
    '52 – Béni Abbès',
    '53 – In Salah',
    '54 – In Guezzam',
    '55 – Touggourt',
    '56 – Djanet',
    "57 – El M'Ghair",
    '58 – El Meniaa',
  ];

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final AppLocalizations l10n = context.l10n;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(apiClientProvider)
          .put('/seller/store', data: <String, dynamic>{
        'store_name': _name.text.trim(),
        'wilaya': _wilaya,
        'description': <String, dynamic>{
          'en': _description.text.trim(),
          'fr': _description.text.trim(),
          'ar': _description.text.trim(),
        },
      });
      await ref.read(authProvider.notifier).refreshProfile();
      if (!mounted) return;
      showAppSnack(context, l10n.t('store_created_pending'));
      Navigator.of(context).maybePop();
    } catch (_) {
      if (!mounted) return;
      showAppSnack(context, l10n.t('something_went_wrong'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('start_selling'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: VColors.primaryLight,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(LucideIcons.store,
                    size: 30, color: VColors.primary),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.t('start_selling'),
                style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: VColors.ink),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.t('start_selling_body'),
                style: const TextStyle(color: VColors.muted, height: 1.45),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _name,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: l10n.t('store_name'),
                  prefixIcon: const Icon(LucideIcons.store),
                ),
                validator: (String? v) => (v == null || v.trim().isEmpty)
                    ? l10n.t('required_field')
                    : null,
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                value: _wilaya,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l10n.t('wilaya'),
                  prefixIcon: const Icon(LucideIcons.mapPin),
                ),
                items: _wilayas
                    .map((String w) => DropdownMenuItem<String>(
                          value: w,
                          child: Text(w,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                        ))
                    .toList(),
                onChanged: (String? v) {
                  if (v != null) setState(() => _wilaya = v);
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _description,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: l10n.t('description'),
                  prefixIcon: const Icon(LucideIcons.pencil),
                ),
              ),
              const SizedBox(height: 24),
              VButton(
                label: l10n.t('create_store'),
                icon: LucideIcons.store,
                loading: _saving,
                onPressed: _saving ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
