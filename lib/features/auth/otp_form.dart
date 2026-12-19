import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/realtime/realtime.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/customer.dart';
import '../../data/repositories/auth_repo.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_text_field.dart';

/// Вход по номеру и SMS-коду (зеркало web features/otp/otp-form.tsx).
/// Гостевой профиль объединяется с профилем по номеру (verify идёт с гостевым Bearer).
///
/// Шаг 1: телефон по маске → «Получить код». Шаг 2: код (+ имя при [askName]), демо-код, повтор через N с.
/// При `askName == false` (внутри оформления) отправляется автоматически на 4-й цифре.
class OtpForm extends ConsumerStatefulWidget {
  const OtpForm({super.key, this.initialPhone, this.askName = true, this.compact = false, required this.onSuccess});

  /// Номер для предзаполнения (любой формат).
  final String? initialPhone;
  final bool askName;

  /// Компактный вид (встроенный блок): без подписи над полем и подсказки под ним, кнопка обычного размера.
  final bool compact;

  /// Вызывается после успешного входа (сессия уже сохранена).
  final ValueChanged<CustomerProfile> onSuccess;

  @override
  ConsumerState<OtpForm> createState() => _OtpFormState();
}

enum _Step { phone, code }

class _OtpFormState extends ConsumerState<OtpForm> {
  _Step _step = _Step.phone;
  late final TextEditingController _phone;
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _codeFocus = FocusNode();
  String? _devCode;
  int _wait = 0;
  bool _busy = false;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialPhone;
    _phone = TextEditingController(text: initial != null && initial.isNotEmpty ? phoneMask(initial) : '+992 ');
  }

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _code.dispose();
    _name.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _startCountdown(int seconds) {
    _timer?.cancel();
    setState(() => _wait = seconds);
    if (seconds <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _wait = _wait > 0 ? _wait - 1 : 0);
      if (_wait <= 0) t.cancel();
    });
  }

  Future<void> _request() async {
    if (!phoneValid(_phone.text)) {
      setState(() => _error = context.t('otp.badPhone'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await ref.read(authRepoProvider).requestOtp(_phone.text);
      if (!mounted) return;
      setState(() {
        _devCode = r.devCode;
        _step = _Step.code;
        _code.clear();
      });
      _startCountdown(r.retryAfter);
      Future.delayed(const Duration(milliseconds: 80), () {
        if (mounted) _codeFocus.requestFocus();
      });
    } catch (e) {
      if (!mounted) return;
      final retry = e is ApiException ? e.retryAfter : null;
      setState(() {
        if (retry != null && retry > 0) _step = _Step.code;
        _error = errorText(e);
      });
      if (retry != null && retry > 0) _startCountdown(retry);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify([String? value]) async {
    final code = value ?? _code.text;
    if (code.length < 4 || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final profile = await ref.read(authRepoProvider).verifyOtp(_phone.text, code, name: widget.askName ? _name.text : null);
      ref.read(realtimeProvider).reconnect();
      if (!mounted) return;
      widget.onSuccess(profile);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _code.clear();
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(duration: AppMotion.normal, child: _step == _Step.phone ? _buildPhone(context) : _buildCode(context));
  }

  Widget _buildPhone(BuildContext context) {
    return Column(
      key: const ValueKey('phone'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppTextField(
          controller: _phone,
          label: widget.compact ? null : context.t('otp.phone'),
          hint: widget.compact ? null : context.t('otp.phoneHint'),
          error: _error,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          inputFormatters: [PhoneInputFormatter()],
          textInputAction: TextInputAction.done,
          style: tabular(AppText.text(size: 17)),
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _request(),
        ),
        SizedBox(height: widget.compact ? 10 : 16),
        AppButton(
          label: context.t('otp.getCode'),
          size: AppButtonSize.lg,
          expand: true,
          loading: _busy,
          onPressed: phoneValid(_phone.text) ? _request : null,
        ),
      ],
    );
  }

  Widget _buildCode(BuildContext context) {
    return Column(
      key: const ValueKey('code'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: _busy
                ? null
                : () => setState(() {
                    _step = _Step.phone;
                    _error = null;
                  }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.chevronLeft, size: 16, color: AppColors.lapis),
                  const SizedBox(width: 6),
                  Text(
                    _phone.text,
                    style: tabular(AppText.text(size: 14, weight: FontWeight.w500, color: AppColors.lapis)),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_devCode != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: AppColors.amberSoft, borderRadius: BorderRadius.circular(AppRadii.button)),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '${context.t('otp.demo')} '),
                  TextSpan(
                    text: _devCode,
                    style: tabular(AppText.text(size: 15, weight: FontWeight.w700, color: AppColors.amber)).copyWith(letterSpacing: 3),
                  ),
                ],
              ),
              style: AppText.text(size: 14, color: AppColors.amber),
            ),
          ),
          const SizedBox(height: 16),
        ],
        AppTextField(
          controller: _code,
          focusNode: _codeFocus,
          label: context.t('otp.code'),
          hint: context.t('otp.codeHint'),
          error: _error,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          textAlign: TextAlign.center,
          textInputAction: widget.askName ? TextInputAction.next : TextInputAction.done,
          style: tabular(AppText.text(size: 24, weight: FontWeight.w600)).copyWith(letterSpacing: 12),
          onChanged: (v) {
            setState(() => _error = null);
            if (v.length == 4 && !widget.askName) _verify(v);
          },
          onSubmitted: (_) => widget.askName ? null : _verify(),
        ),
        if (widget.askName) ...[
          const SizedBox(height: 16),
          AppTextField(
            controller: _name,
            label: context.t('otp.name'),
            hint: context.t('otp.nameHint'),
            autofillHints: const [AutofillHints.givenName],
            textCapitalization: TextCapitalization.words,
            onSubmitted: (_) => _verify(),
          ),
        ],
        const SizedBox(height: 16),
        AppButton(
          label: context.t('otp.confirm'),
          size: AppButtonSize.lg,
          expand: true,
          loading: _busy,
          onPressed: _code.text.length >= 4 ? _verify : null,
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: _wait > 0 || _busy ? null : _request,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.lapis,
              disabledForegroundColor: AppColors.ink3,
              textStyle: tabular(AppText.text(size: 14, weight: FontWeight.w500)),
            ),
            child: Text(_wait > 0 ? context.t('otp.resendIn', {'s': _wait}) : context.t('otp.resend')),
          ),
        ),
      ],
    );
  }
}
