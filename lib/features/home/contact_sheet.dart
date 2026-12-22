import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/delivery_prefs.dart';
import '../../core/api/session.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/customer.dart';
import '../../shared/widgets/widgets.dart';

/// Данные контактов и адреса, собранные в шторке после «Отправить».
class ContactSheetResult {
  const ContactSheetResult({
    required this.name,
    required this.phone,
    this.addressId,
    this.newAddress,
  });

  final String name;
  final String phone;
  final String? addressId;
  final AddressDraft? newAddress;

  AddressInput? toAddressInput(BuildContext context, {bool isDefault = true}) {
    if (addressId != null || newAddress == null) return null;
    return newAddress!.toInput(context, isDefault: isDefault);
  }
}

/// Есть ли уже имя, телефон (подтверждённый или контактный) и, если нужно, сохранённый адрес.
bool isContactKnown(
  CustomerProfile? profile, {
  String? fallbackName,
  String? fallbackPhone,
  List<Address> fallbackAddresses = const [],
  bool needAddress = true,
}) {
  final hasName = (profile?.name ?? fallbackName ?? '').trim().length >= 2;
  final hasPhone = (profile?.hasOrderPhone ?? false) || (profile?.hasPhone ?? false) || ((fallbackPhone ?? '').trim().isNotEmpty);
  if (!hasName || !hasPhone) return false;
  if (!needAddress) return true;
  return (profile?.addresses.isNotEmpty ?? false) || fallbackAddresses.isNotEmpty;
}

/// Шторка «Куда привезти?» / «Кому ответить?» после нажатия «Отправить» (ТЗ от 22.12.2026).
/// Если закрыть шторку — черновик списка остаётся на месте.
Future<ContactSheetResult?> showContactSheet(
  BuildContext context, {
  bool needAddress = true,
  String? initialName,
  String? initialPhone,
  List<Address> savedAddresses = const [],
  String? submitLabel,
}) {
  return showAppBottomSheet<ContactSheetResult>(
    context,
    title: context.t(needAddress ? 'contact.title' : 'contact.titleQuestion'),
    builder: (ctx) => _ContactSheetBody(
      needAddress: needAddress,
      initialName: initialName,
      initialPhone: initialPhone,
      savedAddresses: savedAddresses,
      submitLabel: submitLabel ?? ctx.t(needAddress ? 'note.submit' : 'contact.submitQuestion'),
    ),
  );
}

class _ContactSheetBody extends ConsumerStatefulWidget {
  const _ContactSheetBody({
    required this.needAddress,
    this.initialName,
    this.initialPhone,
    this.savedAddresses = const [],
    required this.submitLabel,
  });

  final bool needAddress;
  final String? initialName;
  final String? initialPhone;
  final List<Address> savedAddresses;
  final String submitLabel;

  @override
  ConsumerState<_ContactSheetBody> createState() => _ContactSheetBodyState();
}

class _ContactSheetBodyState extends ConsumerState<_ContactSheetBody> {
  final _phoneKey = GlobalKey();
  final _addressKey = GlobalKey();
  final _nameKey = GlobalKey();

  late final TextEditingController _phone;
  late final TextEditingController _name;
  String? _selectedAddressId;
  late AddressDraft _draft;
  String? _phoneErr;
  String? _addrErr;
  String? _nameErr;

  List<Address> _savedList(CustomerProfile? profile) {
    if (profile != null && profile.addresses.isNotEmpty) return profile.addresses;
    return widget.savedAddresses;
  }

  @override
  void initState() {
    super.initState();
    final p = ref.read(sessionProvider);
    final prefs = ref.read(deliveryPrefsProvider);
    final knownName = (widget.initialName ?? p?.name ?? prefs.name ?? '').trim();
    _name = TextEditingController(text: knownName);

    final rawPhone = (p?.effectivePhoneFormatted ?? '').isNotEmpty
        ? p!.effectivePhoneFormatted
        : (widget.initialPhone ?? prefs.phone ?? '');
    _phone = TextEditingController(text: rawPhone.trim().isNotEmpty ? phoneMask(rawPhone) : '+992 ');

    final saved = _savedList(p);
    final def = saved.where((a) => a.isDefault).firstOrNull ?? saved.firstOrNull;
    _selectedAddressId = def?.id;
    _draft = AddressDraft(
      text: def == null ? (prefs.address ?? '') : '',
      landmark: def == null ? (prefs.landmark ?? '') : '',
    );
  }

  @override
  void dispose() {
    _phone.dispose();
    _name.dispose();
    super.dispose();
  }

  void _reveal(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: AppMotion.normal, curve: AppMotion.curve, alignment: 0.25);
    }
  }

  void _submit() {
    final profile = ref.read(sessionProvider);
    final hasVerifiedPhone = profile?.hasPhone ?? false;
    final phone = _phone.text.trim();
    final name = _name.text.trim();
    final saved = _savedList(profile);
    final chosenId = saved.any((a) => a.id == _selectedAddressId) ? _selectedAddressId : null;

    String? pe;
    String? ae;
    String? ne;

    if (!hasVerifiedPhone && !phoneValid(phone)) {
      pe = context.t('contact.errPhone');
    }
    if (widget.needAddress && chosenId == null) {
      ae = _draft.validate(context);
    }
    if (name.length < 2) {
      ne = context.t('contact.errName');
    }

    setState(() {
      _phoneErr = pe;
      _addrErr = ae;
      _nameErr = ne;
    });

    if (pe != null) {
      _reveal(_phoneKey);
      return;
    }
    if (ae != null) {
      _reveal(_addressKey);
      return;
    }
    if (ne != null) {
      _reveal(_nameKey);
      return;
    }

    Navigator.of(context).pop(
      ContactSheetResult(
        name: name,
        phone: hasVerifiedPhone && !phoneValid(phone) ? (profile?.effectivePhone ?? phone) : phone,
        addressId: widget.needAddress ? chosenId : null,
        newAddress: widget.needAddress && chosenId == null ? _draft : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(sessionProvider);
    final hasVerifiedPhone = profile?.hasPhone ?? false;
    final saved = _savedList(profile);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.t('contact.lead'), style: AppText.bodySm),
        const SizedBox(height: 16),
        KeyedSubtree(
          key: _phoneKey,
          child: AppTextField(
            key: const ValueKey('contact-phone'),
            controller: _phone,
            label: context.t('contact.phone'),
            error: _phoneErr,
            enabled: !hasVerifiedPhone,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            inputFormatters: [PhoneInputFormatter()],
            style: tabular(AppText.input),
            textInputAction: TextInputAction.next,
            onChanged: (_) {
              if (_phoneErr != null) setState(() => _phoneErr = null);
            },
          ),
        ),
        if (widget.needAddress) ...[
          const SizedBox(height: 14),
          KeyedSubtree(
            key: _addressKey,
            child: saved.isEmpty
                ? AddressFields(
                    value: _draft,
                    error: _addrErr,
                    showLabels: true,
                    onChanged: (d) => setState(() {
                      _draft = d;
                      if (_addrErr != null) _addrErr = null;
                    }),
                    onSubmitted: _submit,
                  )
                : AddressChoice(
                    saved: saved,
                    selectedId: _selectedAddressId,
                    onSelect: (id) => setState(() {
                      _selectedAddressId = id;
                      if (_addrErr != null) _addrErr = null;
                    }),
                    draft: _draft,
                    onDraftChanged: (d) => setState(() {
                      _draft = d;
                      if (_addrErr != null) _addrErr = null;
                    }),
                    error: _addrErr,
                  ),
          ),
        ],
        const SizedBox(height: 14),
        KeyedSubtree(
          key: _nameKey,
          child: AppTextField(
            key: const ValueKey('contact-name'),
            controller: _name,
            label: context.t('contact.name'),
            error: _nameErr,
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            textInputAction: TextInputAction.done,
            onChanged: (_) {
              if (_nameErr != null) setState(() => _nameErr = null);
            },
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(height: 20),
        AppButton(
          key: const ValueKey('contact-submit'),
          label: widget.submitLabel,
          icon: LucideIcons.sendHorizontal,
          size: AppButtonSize.lg,
          expand: true,
          onPressed: _submit,
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
