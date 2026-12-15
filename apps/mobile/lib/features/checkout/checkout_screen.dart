import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/design_system/tokens.dart';
import '../../core/config/app_config.dart';
import '../../core/errors/api_error.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/location_service.dart';
import '../../core/widgets/common_widgets.dart';

/// Reusable address editor (checkout inline creation + account CRUD).
class AddressEditorForm extends ConsumerStatefulWidget {
  const AddressEditorForm({
    super.key,
    this.initial,
    required this.onSave,
    this.saveLabel,
  });

  final Address? initial;
  final ValueChanged<Address> onSave;
  final String? saveLabel;

  @override
  ConsumerState<AddressEditorForm> createState() => _AddressEditorFormState();
}

class _AddressEditorFormState extends ConsumerState<AddressEditorForm> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _fullName;
  late final TextEditingController _phone;
  late final TextEditingController _commune;
  late final TextEditingController _line1;
  late final TextEditingController _line2;
  late final TextEditingController _postal;
  late final TextEditingController _label;
  late String _wilaya;
  double? _lat;
  double? _lng;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    final Address? a = widget.initial;
    _fullName = TextEditingController(text: a?.fullName ?? '');
    _phone = TextEditingController(text: a?.phone ?? '');
    _commune = TextEditingController(text: a?.commune ?? '');
    _line1 = TextEditingController(text: a?.line1 ?? '');
    _line2 = TextEditingController(text: a?.line2 ?? '');
    _postal = TextEditingController(text: a?.postalCode ?? '');
    _label = TextEditingController(text: a?.label ?? '');
    _wilaya =
        a != null && a.wilaya.isNotEmpty ? a.wilaya : ref.read(wilayaProvider);
    _lat = a?.lat;
    _lng = a?.lng;
  }

  @override
  void dispose() {
    _fullName.dispose();
    _phone.dispose();
    _commune.dispose();
    _line1.dispose();
    _line2.dispose();
    _postal.dispose();
    _label.dispose();
    super.dispose();
  }

  Address buildAddress() => Address(
        id: widget.initial?.id ?? '',
        label: _label.text.trim(),
        fullName: _fullName.text.trim(),
        phone: _phone.text.trim(),
        wilaya: _wilaya,
        commune: _commune.text.trim(),
        line1: _line1.text.trim(),
        line2: _line2.text.trim(),
        postalCode: _postal.text.trim(),
        isDefault: widget.initial?.isDefault ?? false,
        lat: _lat,
        lng: _lng,
      );

  Future<void> _useMyLocation() async {
    final AppLocalizations l10n = context.l10n;
    setState(() => _locating = true);

    void applyLoc(CurrentLocation loc) {
      setState(() {
        _lat = loc.lat;
        _lng = loc.lng;
        if (loc.wilayaEntry != null) _wilaya = loc.wilayaEntry!;
        if (_commune.text.trim().isEmpty &&
            loc.commune != null &&
            loc.commune!.isNotEmpty) {
          _commune.text = loc.commune!;
        }
        _locating = false;
      });
      showAppSnack(context, l10n.t('location_filled'));
    }

    Future<bool> confirmDialog(String bodyKey, String confirmKey) async {
      final bool? ok = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          title: Text(l10n.t('location_permission_denied')),
          content: Text(l10n.t(bodyKey)),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.t('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.t(confirmKey)),
            ),
          ],
        ),
      );
      return ok == true;
    }

    try {
      final CurrentLocation loc = await fetchCurrentLocation();
      if (!mounted) return;
      applyLoc(loc);
    } on LocationServiceException catch (e) {
      if (!mounted) return;
      setState(() => _locating = false);
      if (e.code == 'permission_denied') {
        final bool retry = await confirmDialog('location_rationale', 'confirm');
        if (!retry || !mounted) return;
        setState(() => _locating = true);
        try {
          final CurrentLocation loc = await fetchCurrentLocation();
          if (!mounted) return;
          applyLoc(loc);
        } catch (_) {
          if (!mounted) return;
          setState(() => _locating = false);
          showAppSnack(context, l10n.t('location_failed'));
        }
        return;
      }
      if (e.code == 'permission_denied_forever') {
        final bool open = await confirmDialog(
            'location_permission_denied_forever', 'location_open_settings');
        if (open) await Geolocator.openAppSettings();
        return;
      }
      if (e.code == 'service_disabled') {
        final bool open = await confirmDialog(
            'location_service_disabled', 'location_open_settings');
        if (open) await Geolocator.openLocationSettings();
        return;
      }
      showAppSnack(context, l10n.t('location_failed'));
    } catch (_) {
      if (!mounted) return;
      setState(() => _locating = false);
      showAppSnack(context, l10n.t('location_failed'));
    }
  }

  bool validate() => _formKey.currentState?.validate() ?? false;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    String? required(String? v) =>
        (v == null || v.trim().isEmpty) ? l10n.t('required_field') : null;

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          OutlinedButton.icon(
            onPressed: _locating ? null : _useMyLocation,
            icon: _locating
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(LucideIcons.locateFixed, size: 18),
            label: Text(l10n.t('use_my_location')),
          ),
          if (_lat != null && _lng != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: <Widget>[
                  const Icon(LucideIcons.mapPin,
                      size: 14, color: AppColors.primary),
                  const SizedBox(width: 4),
                  Text(
                    '${_lat!.toStringAsFixed(4)}, ${_lng!.toStringAsFixed(4)}',
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _label,
            decoration: InputDecoration(
              labelText: l10n.t('addresses'),
              prefixIcon: const Icon(Icons.label_outline),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _fullName,
            validator: required,
            decoration: InputDecoration(
              labelText: l10n.t('full_name'),
              prefixIcon: const Icon(LucideIcons.user),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phone,
            validator: (String? v) {
              if (v == null || v.trim().isEmpty) {
                return l10n.t('required_field');
              }
              return isValidAlgerianPhone(v) ? null : l10n.t('invalid_phone');
            },
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: l10n.t('phone_number'),
              prefixIcon: const Icon(LucideIcons.phone),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _wilaya.isEmpty ? null : _wilaya,
            validator: (String? v) =>
                (v == null || v.isEmpty) ? l10n.t('required_field') : null,
            decoration: InputDecoration(
              labelText: l10n.t('wilaya'),
              prefixIcon: const Icon(LucideIcons.mapPin),
            ),
            items: <DropdownMenuItem<String>>[
              if (_wilaya.isNotEmpty && !kWilayas.contains(_wilaya))
                DropdownMenuItem<String>(value: _wilaya, child: Text(_wilaya)),
              ...kWilayas.map(
                (String w) =>
                    DropdownMenuItem<String>(value: w, child: Text(w)),
              ),
            ],
            onChanged: (String? v) => setState(() => _wilaya = v ?? ''),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _commune,
            validator: required,
            decoration: InputDecoration(
              labelText: l10n.t('commune'),
              prefixIcon: const Icon(Icons.location_city_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _line1,
            validator: required,
            decoration: InputDecoration(
              labelText: l10n.t('address_line'),
              prefixIcon: const Icon(LucideIcons.house),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: TextFormField(
                  controller: _line2,
                  decoration: InputDecoration(
                    labelText: '${l10n.t('address_line')} 2',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _postal,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: l10n.t('postal_code'),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () {
              if (validate()) widget.onSave(buildAddress());
            },
            child: Text(widget.saveLabel ?? l10n.t('save_address')),
          ),
        ],
      ),
    );
  }
}

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final GlobalKey<AddressEditorFormState> _newAddressFormKey =
      GlobalKey<AddressEditorFormState>();
  // AddressEditorForm exposes its state through a public type alias below.
  String? _selectedAddressId;
  bool _addressBootstrapScheduled = false;
  bool _useNewAddress = false;
  Address? _newAddressDraft;
  String _deliveryMethod = 'standard';
  String _paymentMethod = 'cod';
  bool _placing = false;
  late Future<CheckoutPreview> _previewFuture;
  late final String _idempotencyKey;

  @override
  void initState() {
    super.initState();
    final Random random = Random();
    _idempotencyKey =
        '${DateTime.now().microsecondsSinceEpoch}-${random.nextInt(1 << 30)}';
    _previewFuture = _fetchPreview();
  }

  Future<CheckoutPreview> _fetchPreview() {
    final String coupon = ref.read(cartProvider).cart.totals.couponCode;
    return ref.read(checkoutRepositoryProvider).preview(
          addressId: _useNewAddress ? null : _selectedAddressId,
          address: _useNewAddress && _newAddressDraft != null
              ? _newAddressDraft!.toJson()
              : null,
          deliveryMethod: _deliveryMethod,
          paymentMethod: _paymentMethod,
          couponCode: coupon.isNotEmpty ? coupon : null,
        );
  }

  void _refreshPreview() {
    final Future<CheckoutPreview> future = _fetchPreview();
    if (!mounted) return;
    setState(() {
      _previewFuture = future;
    });
  }

  Future<void> _saveNewAddress(Address address) async {
    final AppLocalizations l10n = context.l10n;
    try {
      final Address saved =
          await ref.read(userRepositoryProvider).createAddress(address);
      ref.invalidate(addressesProvider);
      if (!mounted) return;
      setState(() {
        _useNewAddress = false;
        _selectedAddressId = saved.id;
        _newAddressDraft = null;
      });
      _refreshPreview();
      showAppSnack(context, l10n.t('done'));
    } catch (e) {
      if (mounted) {
        showAppSnack(
          context,
          e is ApiFailure
              ? e.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
        );
      }
    }
  }

  Future<void> _placeOrder() async {
    final AppLocalizations l10n = context.l10n;

    Address? inlineAddress;
    String? addressId;
    if (_useNewAddress) {
      final AddressEditorFormState? formState = _newAddressFormKey.currentState;
      if (formState == null || !formState.validate()) {
        showAppSnack(context, l10n.t('check_fields'));
        return;
      }
      inlineAddress = formState.buildAddress();
    } else {
      addressId = _selectedAddressId;
      if (addressId == null || addressId.isEmpty) {
        showAppSnack(context, l10n.t('no_address_body'));
        return;
      }
    }

    setState(() => _placing = true);
    try {
      final String coupon = ref.read(cartProvider).cart.totals.couponCode;
      final Order order = await ref.read(checkoutRepositoryProvider).placeOrder(
            idempotencyKey: _idempotencyKey,
            addressId: addressId,
            address: inlineAddress?.toJson(),
            deliveryMethod: _deliveryMethod,
            paymentMethod: _paymentMethod,
            couponCode: coupon.isNotEmpty ? coupon : null,
          );
      await ref.read(cartProvider.notifier).load();
      if (!mounted) return;
      setState(() => _placing = false);
      context.pushReplacement(
        '/order-confirmation',
        extra: <String, dynamic>{
          'id': order.id,
          'number': order.number,
          'total_minor': order.totalMinor,
          'payment_method': order.paymentMethod,
          'status': order.status,
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _placing = false);
      showAppSnack(
        context,
        e is ApiFailure
            ? e.friendlyMessage(l10n)
            : l10n.t('something_went_wrong'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<List<Address>> addressesAsync =
        ref.watch(addressesProvider);
    final CartState cartState = ref.watch(cartProvider);

    // Default-select the default address once loaded (one-shot, deferred
    // to a microtask so no setState happens during build).
    if (_selectedAddressId == null && !_addressBootstrapScheduled) {
      final List<Address>? list = addressesAsync.valueOrNull;
      if (list != null && list.isNotEmpty && !_useNewAddress) {
        _addressBootstrapScheduled = true;
        final Address chosen = list.firstWhere(
          (Address a) => a.isDefault,
          orElse: () => list.first,
        );
        Future<void>.microtask(() {
          if (!mounted || _selectedAddressId != null || _useNewAddress) {
            return;
          }
          setState(() => _selectedAddressId = chosen.id);
          _refreshPreview();
        });
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('checkout'))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            16, 8, 16, 32 + MediaQuery.of(context).viewInsets.bottom),
        children: <Widget>[
          _sectionTitle(l10n.t('delivery_address'), step: 1),
          addressesAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: LinearProgressIndicator(),
            ),
            error: (Object error, StackTrace _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  error is ApiFailure
                      ? error.friendlyMessage(l10n)
                      : l10n.t('something_went_wrong'),
                  style: const TextStyle(color: AppColors.error),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () {
                    ref.invalidate(addressesProvider);
                    setState(() => _useNewAddress = true);
                  },
                  child: Text(l10n.t('add_address')),
                ),
              ],
            ),
            data: (List<Address> addresses) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  ...addresses.map(
                    (Address a) => RadioListTile<String>(
                      value: a.id,
                      groupValue: _useNewAddress ? null : _selectedAddressId,
                      title: Text(
                        a.label.isNotEmpty ? a.label : a.fullName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                          '${a.fullName} · ${a.phone}\n${a.summary}${a.lat != null && a.lng != null ? '\n${a.lat!.toStringAsFixed(4)}, ${a.lng!.toStringAsFixed(4)}' : ''}'),
                      secondary: const Icon(LucideIcons.mapPin),
                      onChanged: (String? v) {
                        setState(() {
                          _useNewAddress = false;
                          _selectedAddressId = v;
                        });
                        _refreshPreview();
                      },
                    ),
                  ),
                  ListTile(
                    leading: const Icon(LucideIcons.mapPinPlus,
                        color: AppColors.primary),
                    title: Text(
                      l10n.t('add_address'),
                      style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary),
                    ),
                    trailing: _useNewAddress
                        ? const Icon(LucideIcons.check,
                            color: AppColors.primary)
                        : null,
                    onTap: () => setState(() => _useNewAddress = true),
                  ),
                  if (_useNewAddress)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: AddressEditorForm(
                        key: _newAddressFormKey,
                        onSave: _saveNewAddress,
                        saveLabel: l10n.t('save_address'),
                      ),
                    ),
                  if (addresses.isEmpty && !_useNewAddress)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        l10n.t('no_address_body'),
                        style: const TextStyle(color: AppColors.muted),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          FutureBuilder<CheckoutPreview>(
            future: _previewFuture,
            builder: (BuildContext context,
                AsyncSnapshot<CheckoutPreview> snapshot) {
              final CheckoutPreview? preview = snapshot.data;
              final List<DeliveryOption> options =
                  preview?.deliveryOptions ?? const <DeliveryOption>[];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _sectionTitle(l10n.t('delivery_method'), step: 2),
                  if (snapshot.connectionState == ConnectionState.waiting)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: LinearProgressIndicator(),
                    )
                  else if (options.isEmpty)
                    _deliveryFallback(l10n)
                  else
                    ...options.map(
                      (DeliveryOption option) => RadioListTile<String>(
                        value: option.code,
                        groupValue: _deliveryMethod,
                        title: Text(
                          option.name.isNotEmpty
                              ? option.name
                              : _deliveryLabel(l10n, option.code),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          <String>[
                            if (option.etaText.isNotEmpty) option.etaText,
                            formatMoneyMinor(
                                option.priceMinor, l10n.languageCode),
                          ].join(' · '),
                        ),
                        secondary: const Icon(LucideIcons.truck),
                        onChanged: (String? v) {
                          if (v == null) return;
                          setState(() => _deliveryMethod = v);
                          _refreshPreview();
                        },
                      ),
                    ),
                  const SizedBox(height: 20),
                  _sectionTitle(l10n.t('payment_method'), step: 3),
                  RadioListTile<String>(
                    value: 'cod',
                    groupValue: _paymentMethod,
                    title: Text(l10n.t('cash_on_delivery'),
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(l10n.t('cash_on_delivery_sub')),
                    secondary: const Icon(Icons.money_outlined),
                    onChanged: (String? v) =>
                        setState(() => _paymentMethod = v ?? 'cod'),
                  ),
                  RadioListTile<String>(
                    value: 'sandbox',
                    groupValue: _paymentMethod,
                    title: Text(l10n.t('sandbox_payment'),
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(l10n.t('sandbox_note')),
                    secondary: const Icon(LucideIcons.creditCard),
                    onChanged: (String? v) =>
                        setState(() => _paymentMethod = v ?? 'sandbox'),
                  ),
                  const SizedBox(height: 20),
                  _sectionTitle(l10n.t('order_summary'), step: 4),
                  if (snapshot.hasError)
                    Text(
                      snapshot.error is ApiFailure
                          ? (snapshot.error as ApiFailure).friendlyMessage(l10n)
                          : l10n.t('something_went_wrong'),
                      style: const TextStyle(color: AppColors.error),
                    )
                  else
                    _summaryCard(l10n, preview, cartState),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _placing ? null : _placeOrder,
            child: _placing
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      ),
                      const SizedBox(width: 10),
                      Text(l10n.t('placing_order')),
                    ],
                  )
                : Text(l10n.t('place_order')),
          ),
        ],
      ),
    );
  }

  Widget _deliveryFallback(AppLocalizations l10n) {
    return Column(
      children: <Widget>[
        RadioListTile<String>(
          value: 'standard',
          groupValue: _deliveryMethod,
          title: Text(l10n.t('standard_delivery'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          secondary: const Icon(LucideIcons.truck),
          onChanged: (String? v) {
            if (v == null) return;
            setState(() => _deliveryMethod = v);
            _refreshPreview();
          },
        ),
        RadioListTile<String>(
          value: 'express',
          groupValue: _deliveryMethod,
          title: Text(l10n.t('express_delivery'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          secondary: const Icon(Icons.bolt_outlined),
          onChanged: (String? v) {
            if (v == null) return;
            setState(() => _deliveryMethod = v);
            _refreshPreview();
          },
        ),
      ],
    );
  }

  String _deliveryLabel(AppLocalizations l10n, String code) {
    return code.toLowerCase().contains('express')
        ? l10n.t('express_delivery')
        : l10n.t('standard_delivery');
  }

  Widget _summaryCard(
      AppLocalizations l10n, CheckoutPreview? preview, CartState cartState) {
    // Server-recalculated preview totals win; cart totals are the fallback.
    final CartTotals totals = preview?.totals ?? cartState.cart.totals;
    final int subtotal = totals.subtotalMinor > 0
        ? totals.subtotalMinor
        : cartState.cart.computedSubtotalMinor;
    final int total = totals.totalMinor > 0
        ? totals.totalMinor
        : subtotal -
            totals.discountMinor +
            totals.shippingMinor +
            totals.taxMinor;
    final String lang = l10n.languageCode;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: <Widget>[
            _summaryRow(l10n.t('subtotal'), subtotal, lang),
            if (totals.discountMinor > 0)
              _summaryRow(l10n.t('discount'), -totals.discountMinor, lang,
                  color: AppColors.success),
            _summaryRow(l10n.t('delivery'), totals.shippingMinor, lang),
            if (totals.taxMinor > 0) _summaryRow('Tax', totals.taxMinor, lang),
            if (totals.couponCode.isNotEmpty)
              _summaryRow(l10n.t('promo_code'), 0, lang,
                  valueOverride: totals.couponCode),
            const Divider(height: 24),
            Row(
              children: <Widget>[
                Text(
                  l10n.t('total'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                Text(
                  formatMoneyMinor(total, lang),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryRow(String label, int minor, String lang,
      {Color? color, String? valueOverride}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Text(label, style: const TextStyle(color: AppColors.muted)),
          const Spacer(),
          Text(
            valueOverride ?? formatMoneyMinor(minor, lang),
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: color ?? AppColors.charcoal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, {int? step}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: <Widget>[
          if (step != null) ...<Widget>[
            CircleAvatar(
              radius: 12,
              backgroundColor: VColors.ink,
              child: Text(
                '$step',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Text(
            title,
            style:
                Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 17),
          ),
          const SizedBox(width: 12),
          const Expanded(child: Divider(height: 1)),
        ],
      ),
    );
  }
}

// The form state is referenced by checkout via a GlobalKey; expose a
// typedef alias so the key type reads naturally.
typedef AddressEditorFormState = _AddressEditorFormState;

class OrderConfirmationScreen extends StatelessWidget {
  const OrderConfirmationScreen({super.key, required this.orderData});

  final Map<String, dynamic> orderData;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final String number = (orderData['number'] ?? '').toString();
    final int totalMinor =
        orderData['total_minor'] is int ? orderData['total_minor'] as int : 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('order_placed_title')),
        automaticallyImplyLeading: false,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Icon(
              LucideIcons.circleCheck,
              size: 92,
              color: AppColors.success,
            ),
            const SizedBox(height: 24),
            Text(
              l10n.t('order_placed_title'),
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Text(
              l10n.t('order_placed_body'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, height: 1.45),
            ),
            if (number.isNotEmpty) ...<Widget>[
              const SizedBox(height: 16),
              Text(
                l10n.t('order_number', <String, String>{'number': number}),
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ],
            if (totalMinor > 0) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                formatMoneyMinor(totalMinor, l10n.languageCode),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
            ],
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () => context.go('/orders'),
              child: Text(l10n.t('view_orders')),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () => context.go('/home'),
              child: Text(l10n.t('continue_shopping')),
            ),
          ],
        ),
      ),
    );
  }
}
