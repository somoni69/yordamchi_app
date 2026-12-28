import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/i18n/i18n.dart';
import '../../core/location/location_service.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/service_request.dart';
import '../../data/repositories/requests_repo.dart';
import '../../shared/widgets/widgets.dart';
import '../orders/order_widgets.dart';
import 'map_links.dart';

const int _replyMin = 2;
const int _replyMax = 1000;

/// Карточка ответа оператора по «Помощи с адресом»: адрес крупно, ориентир,
/// «как пройти», кнопки карт и «Скопировать адрес».
class AddressAnswerCard extends StatelessWidget {
  const AddressAnswerCard({super.key, required this.answer, this.footer, this.stale = false});

  final AddressAnswer answer;

  /// Клиент попросил поискать ещё раз: это прежний ответ, новый готовится.
  final bool stale;
  final Widget? footer;

  Future<void> _copy(BuildContext context) async {
    try {
      await Clipboard.setData(ClipboardData(text: answer.address));
      if (context.mounted) showToast(context, context.t('addr.copied'), tone: ToastTone.success);
    } catch (_) {
      if (context.mounted) showToast(context, context.t('addr.copyFailed'), tone: ToastTone.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = answer;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.lapisSoft,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: AppColors.lapis, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const BrandIcon(LucideIcons.mapPin, size: 16, color: AppColors.lapis),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.t('addr.answerTitle'),
                  style: AppText.groupLabel.copyWith(color: AppColors.lapis),
                ),
              ),
              if (stale) AppBadge(label: context.t('addr.oldAnswer')),
            ],
          ),
          const SizedBox(height: 8),
          SelectableText(a.address, style: AppText.pageTitle),
          if ((a.landmark ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: BrandIcon(LucideIcons.navigation, size: 17, color: AppColors.lapis),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '${context.t('addr.landmark')}: ', style: const TextStyle(color: AppColors.ink2)),
                        TextSpan(
                          text: a.landmark!.trim(),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    style: AppText.text(size: 15, height: 1.35),
                  ),
                ),
              ],
            ),
          ],
          if ((a.note ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: BrandIcon(LucideIcons.route, size: 17, color: AppColors.lapis),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '${context.t('addr.howTo')}: ', style: const TextStyle(color: AppColors.ink2)),
                        TextSpan(
                          text: a.note!.trim(),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    style: AppText.text(size: 15, height: 1.35),
                  ),
                ),
              ],
            ),
          ],
          if (a.links != null || safeMapUri(a.mapUrl) != null) ...[
            const SizedBox(height: 14),
            MapLinksBar(links: a.links, mapUrl: a.mapUrl, alwaysOwn: true),
          ],
          const SizedBox(height: 10),
          AppButton(
            key: const ValueKey('addr-copy-btn'),
            label: context.t('addr.copy'),
            icon: LucideIcons.copy,
            variant: AppButtonVariant.outline,
            size: AppButtonSize.md,
            expand: true,
            onPressed: () => _copy(context),
          ),
          if (footer != null) ...[
            const SizedBox(height: 12),
            footer!,
          ],
        ],
      ),
    );
  }
}

/// «Нужна ещё помощь»: текст и (по желанию) новая точка — заявка снова «В работе».
class AddressReplyBox extends ConsumerStatefulWidget {
  const AddressReplyBox({super.key, required this.request, required this.onUpdated});

  final ServiceRequest request;
  final ValueChanged<ServiceRequest> onUpdated;

  @override
  ConsumerState<AddressReplyBox> createState() => _AddressReplyBoxState();
}

class _AddressReplyBoxState extends ConsumerState<AddressReplyBox> {
  final _text = TextEditingController();
  bool _open = false;
  bool _busy = false;
  bool _locating = false;
  GeoPoint? _point;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _detectLocation() async {
    if (_locating || _busy) return;
    setState(() => _locating = true);
    try {
      final res = await ref.read(locationServiceProvider).getCurrentPosition();
      if (!mounted) return;
      if (res.isOk) {
        setState(() => _point = res.point);
        showToast(context, context.t('addr.geoDone'), tone: ToastTone.success);
      } else {
        final key = switch (res.error) {
          GeoError.denied => 'addr.geoDenied',
          GeoError.unsupported => 'addr.geoUnsupported',
          _ => 'addr.geoFailed',
        };
        showToast(context, context.t(key), tone: ToastTone.error);
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final trimmed = _text.text.trim();
    if (trimmed.length < _replyMin) {
      setState(() => _error = context.t('addr.replyErr'));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final hasPoint = _point != null && _point!.isValid;
      final updated = await ref.read(requestsRepoProvider).reply(
        widget.request.id,
        text: trimmed,
        lat: hasPoint ? _point!.lat : null,
        lng: hasPoint ? _point!.lng : null,
      );
      if (!mounted) return;
      setState(() {
        _open = false;
        _text.clear();
        _point = null;
      });
      widget.onUpdated(updated);
      showToast(context, context.t('addr.replySent'), tone: ToastTone.success);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = context.t('addr.replyError'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_open) {
      return AppButton(
        key: const ValueKey('addr-more-help-btn'),
        label: context.t('addr.moreHelp'),
        icon: LucideIcons.circleHelp,
        variant: AppButtonVariant.soft,
        size: AppButtonSize.lg,
        expand: true,
        onPressed: () => setState(() => _open = true),
      );
    }
    final hasPoint = _point != null && _point!.isValid;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            key: const ValueKey('addr-reply-input'),
            controller: _text,
            label: context.t('addr.replyLabel'),
            placeholder: context.t('addr.replyPlaceholder'),
            error: _error,
            multiline: true,
            minLines: 3,
            maxLines: 5,
            maxLength: _replyMax,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: 10),
          if (hasPoint)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
              decoration: BoxDecoration(color: AppColors.leafSoft, borderRadius: BorderRadius.circular(AppRadii.button)),
              child: Row(
                children: [
                  const BrandIcon(LucideIcons.mapPin, size: 16, color: AppColors.leaf),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.t('addr.geoDone'),
                      style: AppText.text(size: 13.5, weight: FontWeight.w500, color: AppColors.leaf),
                    ),
                  ),
                  IconButton(
                    tooltip: context.t('address.geoRemove'),
                    onPressed: _busy ? null : () => setState(() => _point = null),
                    icon: const Icon(LucideIcons.x, size: 18, color: AppColors.leaf),
                  ),
                ],
              ),
            )
          else
            AppButton(
              label: _locating ? context.t('address.geoLoading') : context.t('address.geo'),
              icon: LucideIcons.mapPin,
              variant: AppButtonVariant.outline,
              size: AppButtonSize.md,
              expand: true,
              loading: _locating,
              onPressed: _busy ? null : _detectLocation,
            ),
          const SizedBox(height: 12),
          AppButton(
            key: const ValueKey('addr-reply-send'),
            label: context.t('addr.replySend'),
            icon: LucideIcons.sendHorizontal,
            size: AppButtonSize.lg,
            expand: true,
            loading: _busy,
            onPressed: _submit,
          ),
          const SizedBox(height: 8),
          AppButton(
            label: context.t('addr.replyCancel'),
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.lg,
            expand: true,
            onPressed: _busy ? null : () => setState(() => _open = false),
          ),
        ],
      ),
    );
  }
}

/// «Что вы просили»: вид помощи, куда нужно попасть, описание, ориентир, своя точка и фото.
class AddressAskCard extends StatelessWidget {
  const AddressAskCard({super.key, required this.request});

  final ServiceRequest request;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final where = r.addressKind != AddressKind.findPlace;
    return SectionCard(
      title: context.t('addr.asked'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SectionIconBadge(iconKey: r.section.icon, size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.t(where ? 'addr.where' : 'addr.find'),
                  style: AppText.text(size: 15, weight: FontWeight.w600, color: AppColors.lapis),
                ),
              ),
            ],
          ),
          if ((r.destination ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              context.t('addr.toFind', {'v': r.destination!.trim()}),
              style: AppText.cardTitle,
            ),
          ],
          if (r.description.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${context.t(where ? 'addr.seenLine' : 'addr.knownLine')}: ',
                    style: const TextStyle(color: AppColors.ink3),
                  ),
                  TextSpan(text: r.description.trim()),
                ],
              ),
              style: AppText.text(size: 15, height: 1.45),
            ),
          ],
          if ((r.landmark ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: BrandIcon(LucideIcons.navigation, size: 16, color: AppColors.ink3),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.t('request.landmarkLine', {'v': r.landmark!.trim()}),
                    style: AppText.text(size: 14.5, color: AppColors.ink2, height: 1.35),
                  ),
                ),
              ],
            ),
          ],
          if (r.lat != null && r.lng != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.leafSoft,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BrandIcon(LucideIcons.check, size: 15, color: AppColors.leaf),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        context.t('addr.pointSent'),
                        style: AppText.text(size: 13, weight: FontWeight.w600, color: AppColors.leaf),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          // «Нужна ещё помощь»: что клиент дописал после ответа.
          for (final h in r.history)
            if ((h.note ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${context.t('addr.moreHelp')}: ', style: const TextStyle(color: AppColors.ink3)),
                    TextSpan(text: h.note!.trim()),
                  ],
                ),
                style: AppText.text(size: 15, height: 1.45),
              ),
            ],
          if (r.photos.isNotEmpty) ...[
            const SizedBox(height: 12),
            PhotoStrip(urls: r.photos),
          ],
        ],
      ),
    );
  }
}
