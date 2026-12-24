import 'dart:async';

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
import 'contact_draft.dart';

/// Данные контактов и адреса, собранные в шторке после «Отправить».
class ContactSheetResult {
  const ContactSheetResult({required this.name, required this.phone, this.addressId, this.newAddress});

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
  return usableAddresses(profile?.addresses).isNotEmpty || usableAddresses(fallbackAddresses).isNotEmpty;
}

/// Шторка «Куда привезти?» / «Кому ответить?» после нажатия «Отправить» (ТЗ от 22.12.2026).
/// Телефон, имя, адрес, местоположение, ориентир; курсор сразу в первом пустом поле.
/// Если закрыть шторку — и список, и введённое здесь остаются на месте.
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
    scrollable: false,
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

class _ContactSheetBodyState extends ConsumerState<_ContactSheetBody> with WidgetsBindingObserver {
  final _phoneKey = GlobalKey();
  final _addressKey = GlobalKey();
  final _nameKey = GlobalKey();
  final _phoneFocus = FocusNode();
  final _nameFocus = FocusNode();
  final _addressFocus = FocusNode();
  late final ContactDraft _kept = ref.read(contactDraftProvider);

  /// «Отправить» нажали дважды: второе нажатие приходится по открывшейся шторке мимо неё и закрыло бы её. Его не замечаем.
  bool _dismissible = false;
  Timer? _guard;

  /// Поле с ошибкой: клавиатура откроется чуть позже и уменьшит экран — покажем его ещё раз.
  GlobalKey? _revealed;

  late final TextEditingController _phone;
  late final TextEditingController _name;
  String? _selectedAddressId;
  late AddressDraft _draft;
  String? _phoneErr;
  String? _addrErr;
  String? _nameErr;

  List<Address> _savedList(CustomerProfile? profile) {
    final own = usableAddresses(profile?.addresses);
    return own.isNotEmpty ? own : usableAddresses(widget.savedAddresses);
  }

  @override
  void initState() {
    super.initState();
    final p = ref.read(sessionProvider);
    _kept.openFor(p?.id);
    final prefs = ref.read(deliveryPrefsProvider);
    final knownName = (widget.initialName ?? p?.name ?? prefs.name ?? '').trim();
    _name = TextEditingController(text: _kept.name ?? knownName);

    final rawPhone = (p?.effectivePhoneFormatted ?? '').isNotEmpty
        ? p!.effectivePhoneFormatted
        : (widget.initialPhone ?? prefs.phone ?? '');
    final keptPhone = (p?.hasPhone ?? false) ? null : _kept.phone;
    _phone = TextEditingController(text: keptPhone ?? (rawPhone.trim().isNotEmpty ? phoneMask(rawPhone) : '+992 '));

    final saved = _savedList(p);
    final def = preferredAddress(saved);
    _selectedAddressId = def?.id;
    _draft = def == null
        ? _kept.address ??
              draftForUnsaved(
                (p?.addresses.isNotEmpty ?? false) ? p!.addresses : widget.savedAddresses,
                prefsAddress: prefs.address,
                prefsLandmark: prefs.landmark,
              )
        : const AddressDraft();
    WidgetsBinding.instance.addObserver(this);
    _guard = Timer(const Duration(milliseconds: 700), () => setState(() => _dismissible = true));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusFirst(verified: p?.hasPhone ?? false, hasSaved: saved.isNotEmpty);
    });
  }

  /// Курсор сразу в телефоне, после «+992 »; телефон уже известен — в первом пустом поле.
  void _focusFirst({required bool verified, required bool hasSaved}) {
    if (!verified && !phoneValid(_phone.text)) {
      _phoneFocus.requestFocus();
    } else if (_name.text.trim().isEmpty) {
      _nameFocus.requestFocus();
    } else if (widget.needAddress && !hasSaved && _draft.text.trim().isEmpty && !_draft.hasPoint) {
      _addressFocus.requestFocus();
    }
  }

  void _setDraft(AddressDraft d) {
    setState(() {
      _draft = d;
      _addrErr = null;
    });
    _keep();
  }

  @override
  void didChangeMetrics() {
    final key = _revealed;
    if (key != null) _show(key);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _guard?.cancel();
    _phoneFocus.dispose();
    _nameFocus.dispose();
    _addressFocus.dispose();
    _phone.dispose();
    _name.dispose();
    super.dispose();
  }

  /// Показать незаполненное поле целиком: подпись, поле с курсором и текст ошибки под ним.
  void _reveal(GlobalKey key, FocusNode focus) {
    focus.requestFocus();
    _revealed = key;
    _show(key);
  }

  void _show(GlobalKey key) {
    // текст ошибки появляется после перерисовки
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = key.currentContext;
      if (!mounted || ctx == null) return;
      Scrollable.ensureVisible(ctx, duration: AppMotion.normal, curve: AppMotion.curve, alignment: 0.1);
    });
  }

  void _keep() => _kept
    ..phone = _phone.text
    ..name = _name.text
    ..address = _draft;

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

    if (!hasVerifiedPhone) pe = phoneError(context, phone);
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

    if (pe != null) return _reveal(_phoneKey, _phoneFocus);
    if (ne != null) return _reveal(_nameKey, _nameFocus);
    if (ae != null) return _reveal(_addressKey, _addressFocus);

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

    final fields = Column(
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
            focusNode: _phoneFocus,
            label: context.t('contact.phone'),
            error: _phoneErr,
            enabled: !hasVerifiedPhone,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            inputFormatters: [PhoneInputFormatter()],
            style: tabular(AppText.input),
            textInputAction: TextInputAction.next,
            onChanged: (_) {
              _keep();
              if (_phoneErr != null) setState(() => _phoneErr = null);
            },
          ),
        ),
        const SizedBox(height: 14),
        KeyedSubtree(
          key: _nameKey,
          child: AppTextField(
            key: const ValueKey('contact-name'),
            controller: _name,
            focusNode: _nameFocus,
            label: context.t('contact.name'),
            error: _nameErr,
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            textInputAction: widget.needAddress ? TextInputAction.next : TextInputAction.done,
            onChanged: (_) {
              _keep();
              if (_nameErr != null) setState(() => _nameErr = null);
            },
            onSubmitted: widget.needAddress ? null : (_) => _submit(),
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
                    showLabels: false,
                    textFocusNode: _addressFocus,
                    onChanged: _setDraft,
                    onSubmitted: _submit,
                  )
                : AddressChoice(
                    saved: saved,
                    selectedId: _selectedAddressId,
                    onSelect: (id) => setState(() {
                      _selectedAddressId = id;
                      _addrErr = null;
                    }),
                    draft: _draft,
                    onDraftChanged: _setDraft,
                    error: _addrErr,
                  ),
          ),
        ],
      ],
    );

    // Кнопка под прокруткой: всегда на виду и не закрывает собой поля и тексты ошибок.
    return PopScope(
      canPop: _dismissible,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(child: SingleChildScrollView(child: fields)),
          const SizedBox(height: 12),
          AppButton(
            key: const ValueKey('contact-submit'),
            label: widget.submitLabel,
            icon: LucideIcons.sendHorizontal,
            size: AppButtonSize.lg,
            expand: true,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
