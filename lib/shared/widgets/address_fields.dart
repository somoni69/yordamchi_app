import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/location/location_service.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/customer.dart';
import 'app_button.dart';
import 'app_text_field.dart';
import 'icon3d.dart';
import 'section_title.dart';
import 'toast.dart';

/// Слова, которые есть в любом адресе Душанбе и не говорят курьеру, куда ехать.
/// Зеркало `apps/api/src/modules/customers/address-text.ts`.
const Set<String> _tooGeneralAddressWords = {
  'таджикистан', 'таджикистон', 'тажикистан', 'тоҷикистон', 'точикистон', 'тожикистон',
  'tajikistan', 'tadjikistan', 'tadzhikistan', 'tojikiston',
  'душанбе', 'душанбеи', 'dushanbe',
  'республика', 'респ', 'ҷумҳурии', 'чумхурии', 'ҷумҳурӣ', 'рт', 'rt', 'tj',
  'город', 'г', 'гор', 'шаҳр', 'шахр', 'шаҳри', 'шахри', 'ш', 'city',
  'центр', 'центре', 'марказ', 'маркази',
};

/// В адресе только страна или город («Tajikistan», «г. Душанбе») — курьер по такому не приедет.
bool isVagueAddress(String text) {
  final words = text.toLowerCase().split(RegExp(r'[^\p{L}\p{N}]+', unicode: true)).where((w) => w.isNotEmpty && !_tooGeneralAddressWords.contains(w));
  final rest = words.join();
  return rest.length < 3 || !RegExp(r'\p{L}', unicode: true).hasMatch(rest);
}

/// По адресу курьер приедет: есть улица, ориентир или точка на карте (зеркало `isUsableAddress` на сервере).
bool isUsablePlace({required String text, String? landmark, bool hasPoint = false}) =>
    hasPoint || (landmark ?? '').trim().isNotEmpty || !isVagueAddress(text);

bool isUsableAddress(Address a) => isUsablePlace(text: a.text, landmark: a.landmark, hasPoint: a.hasPoint);

/// Сохранённые адреса, которые можно предложить для доставки («Tajikistan» сервер не примет).
List<Address> usableAddresses(List<Address>? list) => (list ?? const <Address>[]).where(isUsableAddress).toList();

/// Адрес по умолчанию из списка, иначе первый.
Address? preferredAddress(List<Address> list) => list.where((a) => a.isDefault).firstOrNull ?? list.firstOrNull;

/// Черновик, когда годных сохранённых адресов нет: негодный адрес профиля подставляется в поле —
/// клиент допишет улицу или ориентир; иначе — последний введённый на этом устройстве.
AddressDraft draftForUnsaved(List<Address>? saved, {String? prefsAddress, String? prefsLandmark}) {
  final local = (prefsAddress ?? '').trim();
  final toFix = usableAddresses(saved).isEmpty ? preferredAddress(saved ?? const <Address>[]) : null;
  if (toFix != null && !isUsablePlace(text: local, landmark: prefsLandmark)) return AddressDraft(text: toFix.text);
  return AddressDraft(text: local, landmark: (prefsLandmark ?? '').trim());
}

/// Вариант метки адреса: «Дом», «Работа», своя подпись или без метки.
enum AddressLabelPreset { none, home, work, other }

/// Черновик формы адреса (метка, текст, ориентир, точка на карте).
class AddressDraft {
  const AddressDraft({
    this.preset = AddressLabelPreset.none,
    this.customLabel = '',
    this.text = '',
    this.landmark = '',
    this.point,
  });

  final AddressLabelPreset preset;
  final String customLabel;
  final String text;
  final String landmark;
  final GeoPoint? point;

  bool get hasPoint => point != null && point!.isValid;

  /// Значения «Моё местоположение» на обоих языках (как `POINT_ONLY` на сервере).
  static bool isPointOnlyText(String raw) {
    final t = raw.trim().toLowerCase();
    return t == 'моё местоположение' || t == 'мое местоположение' || t == 'ҷойгиршавии ман';
  }

  /// Создать черновик из существующего сохранённого адреса.
  factory AddressDraft.fromAddress(Address a, BuildContext context) {
    final rawLabel = (a.label ?? '').trim();
    final homeRu = 'дом';
    final workRu = 'работа';
    final homeTg = 'хона';
    final workTg = 'кор';
    final lower = rawLabel.toLowerCase();
    AddressLabelPreset preset;
    var custom = '';
    if (rawLabel.isEmpty) {
      preset = AddressLabelPreset.none;
    } else if (lower == homeRu || lower == homeTg) {
      preset = AddressLabelPreset.home;
    } else if (lower == workRu || lower == workTg) {
      preset = AddressLabelPreset.work;
    } else {
      preset = AddressLabelPreset.other;
      custom = rawLabel;
    }
    final pt = a.hasPoint ? GeoPoint(lat: a.lat!, lng: a.lng!) : null;
    final txt = (pt != null && isPointOnlyText(a.text)) ? '' : a.text;
    return AddressDraft(
      preset: preset,
      customLabel: custom,
      text: txt,
      landmark: a.landmark ?? '',
      point: pt,
    );
  }

  AddressDraft copyWith({
    AddressLabelPreset? preset,
    String? customLabel,
    String? text,
    String? landmark,
    GeoPoint? point,
    bool clearPoint = false,
  }) => AddressDraft(
    preset: preset ?? this.preset,
    customLabel: customLabel ?? this.customLabel,
    text: text ?? this.text,
    landmark: landmark ?? this.landmark,
    point: clearPoint ? null : (point ?? this.point),
  );

  /// Итоговая строка метки для API (или null).
  String? resolvedLabel(BuildContext context) => switch (preset) {
    AddressLabelPreset.none => null,
    AddressLabelPreset.home => context.t('address.labels.home'),
    AddressLabelPreset.work => context.t('address.labels.work'),
    AddressLabelPreset.other => customLabel.trim().isEmpty ? null : customLabel.trim(),
  };

  /// Итоговый текст адреса: введённый текст, «Моё местоположение» (только точка) или ориентир.
  String resolvedText(BuildContext context) {
    final t = text.trim();
    if (t.isNotEmpty) return t;
    if (hasPoint) return context.t('address.myLocation');
    return landmark.trim();
  }

  /// Проверка по правилам сервера (`cleanAddress` + `isVagueAddress`):
  /// нужна улица, ориентир или точка — одного города мало.
  String? validate(BuildContext context, {bool requireCustomLabel = true}) {
    if (requireCustomLabel && preset == AddressLabelPreset.other && customLabel.trim().isEmpty) {
      return context.t('address.errLabel');
    }
    if (hasPoint || !isVagueAddress(landmark)) return null;
    final t = text.trim();
    if (t.isEmpty) return context.t('address.errNeed');
    if (isPointOnlyText(t)) return context.t('address.errNeed');
    return isVagueAddress(t) ? context.t('address.errVague') : null;
  }

  AddressInput toInput(BuildContext context, {bool? isDefault}) => AddressInput(
    label: resolvedLabel(context),
    text: resolvedText(context),
    landmark: landmark.trim().isEmpty ? null : landmark.trim(),
    lat: hasPoint ? point!.lat : null,
    lng: hasPoint ? point!.lng : null,
    isDefault: isDefault,
  );
}

/// Поля ввода адреса: метка (Дом/Работа/Другое), текст адреса, ориентир, «Отправить моё местоположение».
class AddressFields extends ConsumerStatefulWidget {
  const AddressFields({
    super.key,
    required this.value,
    required this.onChanged,
    this.showLabels = true,
    this.error,
    this.enabled = true,
    this.textFocusNode,
    this.onSubmitted,
  });

  final AddressDraft value;
  final ValueChanged<AddressDraft> onChanged;
  final bool showLabels;
  final String? error;
  final bool enabled;
  final FocusNode? textFocusNode;
  final VoidCallback? onSubmitted;

  @override
  ConsumerState<AddressFields> createState() => _AddressFieldsState();
}

class _AddressFieldsState extends ConsumerState<AddressFields> {
  late final TextEditingController _customLabel = TextEditingController(text: widget.value.customLabel);
  late final TextEditingController _text = TextEditingController(text: widget.value.text);
  late final TextEditingController _landmark = TextEditingController(text: widget.value.landmark);
  bool _locating = false;

  /// Адрес, подставленный не самим клиентом (из профиля). Пока он не уточнён — просим дописать.
  late String _prefilled = widget.value.text;

  bool get _needsFix {
    final v = widget.value;
    final t = v.text.trim();
    return widget.error == null && t.isNotEmpty && t == _prefilled.trim() && !isUsablePlace(text: t, landmark: v.landmark, hasPoint: v.hasPoint);
  }

  @override
  void didUpdateWidget(covariant AddressFields old) {
    super.didUpdateWidget(old);
    if (widget.value.customLabel != _customLabel.text) {
      _customLabel.value = TextEditingValue(
        text: widget.value.customLabel,
        selection: TextSelection.collapsed(offset: widget.value.customLabel.length),
      );
    }
    if (widget.value.text != _text.text) {
      _prefilled = widget.value.text;
      _text.value = TextEditingValue(
        text: widget.value.text,
        selection: TextSelection.collapsed(offset: widget.value.text.length),
      );
    }
    if (widget.value.landmark != _landmark.text) {
      _landmark.value = TextEditingValue(
        text: widget.value.landmark,
        selection: TextSelection.collapsed(offset: widget.value.landmark.length),
      );
    }
  }

  @override
  void dispose() {
    _customLabel.dispose();
    _text.dispose();
    _landmark.dispose();
    super.dispose();
  }

  Future<void> _detectLocation() async {
    if (_locating || !widget.enabled) return;
    setState(() => _locating = true);
    try {
      final res = await ref.read(locationServiceProvider).getCurrentPosition();
      if (!mounted) return;
      if (res.isOk) {
        widget.onChanged(widget.value.copyWith(point: res.point));
        showToast(context, context.t('address.geoDone'), tone: ToastTone.success);
      } else {
        final key = switch (res.error) {
          GeoError.denied => 'address.geoDenied',
          GeoError.unsupported => 'address.geoUnsupported',
          _ => 'address.geoFailed',
        };
        showToast(context, context.t(key), tone: ToastTone.error);
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    final en = widget.enabled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.showLabels) ...[
          Text(context.t('address.labelGroup'), style: AppText.text(size: 13.5, weight: FontWeight.w500, color: AppColors.ink2)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _LabelChip(
                label: context.t('address.labels.home'),
                selected: v.preset == AddressLabelPreset.home,
                onTap: !en
                    ? null
                    : () => widget.onChanged(
                        v.copyWith(preset: v.preset == AddressLabelPreset.home ? AddressLabelPreset.none : AddressLabelPreset.home),
                      ),
              ),
              _LabelChip(
                label: context.t('address.labels.work'),
                selected: v.preset == AddressLabelPreset.work,
                onTap: !en
                    ? null
                    : () => widget.onChanged(
                        v.copyWith(preset: v.preset == AddressLabelPreset.work ? AddressLabelPreset.none : AddressLabelPreset.work),
                      ),
              ),
              _LabelChip(
                label: context.t('address.labels.other'),
                selected: v.preset == AddressLabelPreset.other,
                onTap: !en
                    ? null
                    : () => widget.onChanged(
                        v.copyWith(preset: v.preset == AddressLabelPreset.other ? AddressLabelPreset.none : AddressLabelPreset.other),
                      ),
              ),
            ],
          ),
          if (v.preset == AddressLabelPreset.other) ...[
            const SizedBox(height: 10),
            AppTextField(
              key: const ValueKey('addr-custom-label'),
              controller: _customLabel,
              label: context.t('address.customLabel'),
              placeholder: context.t('address.customLabelPlaceholder'),
              maxLength: 30,
              enabled: en,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              onChanged: (s) => widget.onChanged(v.copyWith(customLabel: s)),
            ),
          ],
          const SizedBox(height: 12),
        ],
        if (_needsFix) ...[
          InfoBox.amber(key: const ValueKey('address-note'), icon: LucideIcons.mapPin, text: context.t('address.fixVague')),
          const SizedBox(height: 10),
        ],
        AppTextField(
          key: const ValueKey('addr-text'),
          controller: _text,
          focusNode: widget.textFocusNode,
          label: context.t('address.text'),
          placeholder: context.t('address.textPlaceholder'),
          hint: context.t('address.textHint'),
          error: widget.error,
          enabled: en,
          maxLength: 300,
          textCapitalization: TextCapitalization.sentences,
          autofillHints: const [AutofillHints.fullStreetAddress],
          textInputAction: TextInputAction.next,
          onChanged: (s) => widget.onChanged(v.copyWith(text: s)),
        ),
        const SizedBox(height: 10),
        if (v.hasPoint)
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
            decoration: BoxDecoration(
              color: AppColors.leafSoft,
              borderRadius: BorderRadius.circular(AppRadii.button),
            ),
            child: Row(
              children: [
                const BrandIcon(LucideIcons.mapPin, size: 16, color: AppColors.leaf),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.t('address.geoDone'),
                    style: AppText.text(size: 13.5, weight: FontWeight.w500, color: AppColors.leaf),
                  ),
                ),
                IconButton(
                  tooltip: context.t('address.geoRemove'),
                  onPressed: en ? () => widget.onChanged(v.copyWith(clearPoint: true)) : null,
                  icon: const Icon(LucideIcons.x, size: 18, color: AppColors.leaf),
                ),
              ],
            ),
          )
        else
          AppButton(
            key: const ValueKey('addr-geo-btn'),
            label: _locating ? context.t('address.geoLoading') : context.t('address.geo'),
            icon: LucideIcons.mapPin,
            variant: AppButtonVariant.outline,
            size: AppButtonSize.md,
            expand: true,
            loading: _locating,
            onPressed: en ? _detectLocation : null,
          ),
        const SizedBox(height: 12),
        AppTextField(
          key: const ValueKey('addr-landmark'),
          controller: _landmark,
          label: context.t('address.landmark'),
          labelNote: context.t('request.optional'),
          placeholder: context.t('address.landmarkPlaceholder'),
          enabled: en,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: widget.onSubmitted != null ? TextInputAction.done : TextInputAction.next,
          onChanged: (s) => widget.onChanged(v.copyWith(landmark: s)),
          onSubmitted: widget.onSubmitted == null ? null : (_) => widget.onSubmitted!(),
        ),
      ],
    );
  }
}

/// Выбор сохранённого адреса или ввод нового (для Корзины и Бланка).
class AddressChoice extends StatelessWidget {
  const AddressChoice({
    super.key,
    required this.saved,
    required this.selectedId,
    required this.onSelect,
    required this.draft,
    required this.onDraftChanged,
    this.error,
    this.enabled = true,
  });

  final List<Address> saved;

  /// ID выбранного сохранённого адреса или null, если вводится новый адрес.
  final String? selectedId;
  final ValueChanged<String?> onSelect;
  final AddressDraft draft;
  final ValueChanged<AddressDraft> onDraftChanged;
  final String? error;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (saved.isEmpty) {
      return AddressFields(
        value: draft,
        onChanged: onDraftChanged,
        showLabels: false,
        error: error,
        enabled: enabled,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(context.t('address.choose'), style: AppText.text(size: 14, weight: FontWeight.w500, color: AppColors.ink2)),
        const SizedBox(height: 8),
        AddressOptions(
          options: saved,
          selectedId: selectedId,
          enabled: enabled,
          onSelect: (a) => onSelect(a.id),
          otherLabel: context.t('address.newAddress'),
          onOther: () => onSelect(null),
        ),
        if (selectedId == null) ...[
          const SizedBox(height: 12),
          AddressFields(
            value: draft,
            onChanged: onDraftChanged,
            showLabels: false,
            error: error,
            enabled: enabled,
          ),
        ] else if (error != null) ...[
          const SizedBox(height: 6),
          Text(error!, style: AppText.text(size: 13, color: AppColors.pomegranate)),
        ],
      ],
    );
  }
}

/// Адреса строками с кружком: каждый виден целиком и один раз — с меткой, ориентиром и точкой.
class AddressOptions extends StatelessWidget {
  const AddressOptions({
    super.key,
    required this.options,
    required this.selectedId,
    required this.onSelect,
    this.otherLabel,
    this.onOther,
    this.enabled = true,
  });

  final List<Address> options;

  /// null — клиент вводит другой адрес.
  final String? selectedId;
  final ValueChanged<Address> onSelect;

  /// Последняя строка «Новый адрес» / «Другой адрес»; без неё — только выбор из списка.
  final String? otherLabel;
  final VoidCallback? onOther;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, a) in options.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          _SavedAddressOption(address: a, selected: selectedId == a.id, enabled: enabled, onTap: () => onSelect(a)),
        ],
        if (otherLabel != null && onOther != null) ...[
          const SizedBox(height: 8),
          _NewAddressToggle(label: otherLabel!, selected: selectedId == null, enabled: enabled, onTap: onOther!),
        ],
      ],
    );
  }
}

class _SavedAddressOption extends StatelessWidget {
  const _SavedAddressOption({required this.address, required this.selected, required this.enabled, required this.onTap});

  final Address address;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = (address.label ?? '').trim();
    final landmark = (address.landmark ?? '').trim();
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.lapisSoft : AppColors.paper,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.button),
          side: BorderSide(color: selected ? AppColors.lapis : AppColors.line, width: selected ? 1.5 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    selected ? LucideIcons.circleCheck : LucideIcons.circle,
                    size: 18,
                    color: selected ? AppColors.lapis : AppColors.ink3,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (label.isNotEmpty) ...[
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.text(size: 13.5, weight: FontWeight.w600, color: selected ? AppColors.lapis : AppColors.ink),
                        ),
                        const SizedBox(height: 2),
                      ],
                      Text(
                        address.text,
                        style: AppText.text(size: 14.5, color: AppColors.ink, height: 1.35),
                      ),
                      if (landmark.isNotEmpty && landmark != address.text.trim()) ...[
                        const SizedBox(height: 2),
                        Text(
                          context.t('address.landmarkLine', {'v': landmark}),
                          style: AppText.text(size: 12.5, color: AppColors.ink3, height: 1.3),
                        ),
                      ],
                      if (address.hasPoint) ...[
                        const SizedBox(height: 2),
                        Text(
                          context.t('address.pointMarked'),
                          style: AppText.text(size: 12, weight: FontWeight.w500, color: AppColors.leaf),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NewAddressToggle extends StatelessWidget {
  const _NewAddressToggle({required this.label, required this.selected, required this.enabled, required this.onTap});

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.lapisSoft : AppColors.surface2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.button),
          side: BorderSide(color: selected ? AppColors.lapis : AppColors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(LucideIcons.plus, size: 17, color: selected ? AppColors.lapis : AppColors.ink2),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: AppText.text(size: 14, weight: FontWeight.w600, color: selected ? AppColors.lapis : AppColors.ink2),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LabelChip extends StatelessWidget {
  const _LabelChip({required this.label, required this.selected, this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.lapis : AppColors.surface2,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Text(
                label,
                style: AppText.text(size: 13.5, weight: FontWeight.w600, color: selected ? Colors.white : AppColors.ink2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
