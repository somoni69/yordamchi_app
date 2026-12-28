import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';

/// Поле ввода: подпись сверху (14/500 ink2, отступ 6), подсказка/ошибка снизу (13).
/// h48, радиус 14, рамка lineStrong; фокус — лапис; ошибка — гранат. [multiline] — textarea от 96px.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    this.controller,
    this.label,
    this.labelNote,
    this.placeholder,
    this.hint,
    this.error,
    this.multiline = false,
    this.minLines,
    this.maxLines,
    this.maxLength,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.autofocus = false,
    this.enabled = true,
    this.readOnly = false,
    this.obscureText = false,
    this.autofillHints,
    this.textCapitalization = TextCapitalization.none,
    this.textAlign = TextAlign.start,
    this.style,
    this.prefix,
    this.suffix,
    this.initialValue,
  });

  final TextEditingController? controller;
  final String? label;

  /// Приглушённая пометка после подписи: «· необязательно».
  final String? labelNote;

  /// Плейсхолдер внутри поля.
  final String? placeholder;

  /// Подсказка под полем (скрывается при ошибке).
  final String? hint;
  final String? error;
  final bool multiline;
  final int? minLines;
  final int? maxLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool enabled;
  final bool readOnly;
  final bool obscureText;
  final Iterable<String>? autofillHints;
  final TextCapitalization textCapitalization;
  final TextAlign textAlign;
  final TextStyle? style;
  final Widget? prefix;
  final Widget? suffix;

  /// Начальное значение, если нет [controller].
  final String? initialValue;

  @override
  Widget build(BuildContext context) {
    final hasError = error != null && error!.isNotEmpty;
    final field = TextFormField(
      controller: controller,
      initialValue: controller == null ? initialValue : null,
      focusNode: focusNode,
      autofocus: autofocus,
      enabled: enabled,
      readOnly: readOnly,
      obscureText: obscureText,
      autofillHints: autofillHints,
      textCapitalization: multiline && textCapitalization == TextCapitalization.none ? TextCapitalization.sentences : textCapitalization,
      textAlign: textAlign,
      keyboardType: keyboardType ?? (multiline ? TextInputType.multiline : TextInputType.text),
      textInputAction: textInputAction ?? (multiline ? TextInputAction.newline : TextInputAction.done),
      inputFormatters: inputFormatters,
      maxLength: maxLength,
      minLines: multiline ? (minLines ?? 4) : 1,
      maxLines: multiline ? (maxLines ?? 10) : 1,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      style: style ?? AppText.input,
      cursorColor: AppColors.lapis,
      decoration: InputDecoration(
        hintText: placeholder,
        counterText: '',
        prefixIcon: prefix,
        suffixIcon: suffix,
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: multiline ? 12 : 14),
        constraints: BoxConstraints(minHeight: multiline ? 96 : 48),
        enabledBorder: hasError
            ? OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadii.input),
                borderSide: const BorderSide(color: AppColors.pomegranate),
              )
            : null,
        focusedBorder: hasError
            ? OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadii.input),
                borderSide: const BorderSide(color: AppColors.pomegranate, width: 1.5),
              )
            : null,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: label),
                if (labelNote != null) TextSpan(text: ' · $labelNote', style: const TextStyle(color: AppColors.ink3, fontWeight: FontWeight.w400)),
              ],
            ),
            style: AppText.label,
          ),
          const SizedBox(height: AppSpacing.labelGap),
        ],
        field,
        if (hasError) ...[
          const SizedBox(height: 6),
          Text(error!, style: AppText.error),
        ] else if (hint != null && hint!.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(hint!, style: AppText.hint),
        ],
      ],
    );
  }
}

/// Что не так с номером: «Не хватает 4 цифр…» или «Лишние цифры…»; верный номер — null.
String? phoneError(BuildContext context, String masked) {
  final missing = phoneMissing(masked);
  if (missing == 0) return null;
  return missing > 0 ? context.t('common.phoneShort', {'count': missing}) : context.t('common.phoneLong');
}

/// Маска телефона «+992 XX XXX XX XX» для TextField (код страны не стирается).
class PhoneInputFormatter extends TextInputFormatter {
  /// Каретка стояла в коде страны (коснулись начала поля): набранное относится к номеру, иначе первая цифра теряется.
  String? _typedBeforeNumber(TextEditingValue oldValue, TextEditingValue newValue) {
    const code = '+992 ';
    final at = oldValue.selection;
    final old = oldValue.text;
    final added = newValue.text.length - old.length;
    if (!old.startsWith(code) || !at.isValid || !at.isCollapsed || at.baseOffset >= code.length || added <= 0) return null;
    final typed = newValue.text.substring(at.baseOffset, at.baseOffset + added);
    if (newValue.text != old.replaceRange(at.baseOffset, at.baseOffset, typed) || !typed.contains(RegExp(r'\d'))) return null;
    return phoneLocalDigits(old).isEmpty ? typed : '$old$typed';
  }

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final before = _typedBeforeNumber(oldValue, newValue);
    if (before != null) {
      final text = phoneMask(before);
      return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
    }
    // стирают дальше кода страны: сам код остаётся, а не превращается в первые цифры номера
    final erasing = newValue.text.length < oldValue.text.length;
    final masked = newValue.text.trim().isEmpty || (erasing && '+992 '.startsWith(newValue.text)) ? '+992 ' : phoneMask(newValue.text);
    final text = masked == '+992' ? '+992 ' : masked;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
