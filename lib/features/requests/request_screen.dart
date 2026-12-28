import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/session.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/realtime/live_refresh.dart';
import '../../core/realtime/realtime.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../data/repositories/requests_repo.dart';
import '../../data/repositories/settings_repo.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import '../orders/order_widgets.dart';
import '../orders/orders_providers.dart';
import '../profile/profile_widgets.dart';
import 'address_request_widgets.dart';
import 'request_widgets.dart';

/// Экран заявки `/requests/:id` — такой же короткий, как заказ: шаги, срок ответа, мастер или адрес, что просили,
/// контакты, связь с нами. Обновляется сам по сокету (`request:changed`).
class RequestScreen extends ConsumerStatefulWidget {
  const RequestScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<RequestScreen> createState() => _RequestScreenState();
}

class _RequestScreenState extends ConsumerState<RequestScreen> with LiveRefresh {
  ServiceRequest? _req;
  Object? _error;
  bool _loading = true;
  bool _cancelling = false;
  int _seq = 0;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant RequestScreen old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      _req = null;
      _error = null;
      _load();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void liveRefresh() {
    if (!_cancelling) _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    if (!ref.read(hasSessionProvider)) {
      setState(() {
        _loading = false;
        _req = null;
        _error = null;
      });
      return;
    }
    final seq = ++_seq;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final d = await ref.read(requestsRepoProvider).get(widget.id);
      if (!mounted || seq != _seq) return;
      setState(() {
        _req = d;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _loading = false;
        if (_req == null) _error = e;
      });
      if (_req != null && !silent) {
        showToast(context, errorText(e), tone: ToastTone.error);
      }
    }
  }

  Future<void> _cancel(ServiceRequest r) async {
    if (_cancelling) return;
    final ok = await showConfirmDialog(
      context,
      icon: LucideIcons.circleX,
      title: context.t('request.cancelTitle', {'n': r.number}),
      text: context.t(r.isAddress ? 'addr.cancelText' : 'request.cancelText'),
      confirmLabel: context.t('request.cancelConfirm'),
      cancelLabel: context.t('request.keep'),
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _cancelling = true);
    try {
      final updated = await ref.read(requestsRepoProvider).cancel(r.id, reason: context.t('request.cancelByClient'));
      if (!mounted) return;
      setState(() => _req = updated);
      // «Вы отменили заявку» написано на самой странице — тост повторял бы то же самое.
      if (_scroll.hasClients) unawaited(_scroll.animateTo(0, duration: AppMotion.slow, curve: AppMotion.curve));
    } on ApiException catch (e) {
      if (!mounted) return;
      showToast(context, e.status == 409 && !r.isAddress ? context.t('request.cancelAfterAssign') : e.message, tone: ToastTone.error);
      await _load(silent: true);
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<RequestChangedEvent>>(requestChangedStreamProvider, (_, next) {
      final e = next.value;
      if (e != null && e.id == widget.id) _load(silent: true);
    });
    ref.listen<AsyncValue<ChatMessage>>(chatMessageStreamProvider, (_, next) {
      final m = next.value;
      if (m?.meta?.requestId == widget.id) _load(silent: true);
    });
    ref.listen<int>(reconnectProvider, (_, _) => liveRefresh());
    ref.listen<AppLang>(localeProvider, (_, _) => _load(silent: true));

    final title = _req != null ? context.t('request.title', {'n': _req!.number}) : context.t('request.pageTitle');
    return Scaffold(
      appBar: AppBar(title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    final hasSession = ref.watch(hasSessionProvider);
    if (!hasSession) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyState(
            icon: LucideIcons.wrench,
            title: context.t('request.notFoundTitle'),
            text: context.t('request.notFoundText'),
            actions: [
              AppButton(
                label: context.t('nav.login'),
                icon: LucideIcons.logIn,
                onPressed: () => context.push(AppRoutes.login(next: AppRoutes.request(widget.id))),
              ),
            ],
          ),
        ),
      );
    }
    if (_req == null && _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_req == null && _error != null) {
      // Уже вошёл по номеру — заявка чужая, повторный вход не поможет: зовём в чат.
      final profile = ref.watch(sessionProvider);
      final canLogin = profile == null || profile.isGuest;
      final isClientError = _error is ApiException && (_error! as ApiException).status >= 400 && (_error! as ApiException).status < 500;
      return Center(
        child: SingleChildScrollView(
          child: isClientError
              ? EmptyState(
                  icon: LucideIcons.searchX,
                  title: context.t('request.notFoundTitle'),
                  text: context.t(canLogin ? 'request.notFoundText' : 'request.notFoundHere'),
                  actions: [
                    AppButton(
                      label: context.t(canLogin ? 'nav.login' : 'order.writeChat'),
                      icon: canLogin ? LucideIcons.logIn : LucideIcons.messagesSquare,
                      onPressed: () => context.push(canLogin ? AppRoutes.login(next: AppRoutes.request(widget.id)) : AppRoutes.chat()),
                    ),
                  ],
                )
              : EmptyState(
                  icon: LucideIcons.wifiOff,
                  title: context.t('request.loadErrorTitle'),
                  text: context.t('request.loadErrorText'),
                  actions: [
                    AppButton(
                      label: context.t('request.retry'),
                      icon: LucideIcons.refreshCw,
                      onPressed: () => _load(),
                    ),
                  ],
                ),
        ),
      );
    }
    final r = _req!;
    final lang = context.lang.code;
    final storePhone = (ref.watch(publicSettingsProvider).value?.store.phone ?? '').trim();
    const gap = SizedBox(height: 12);
    return RefreshIndicator(
      color: AppColors.lapis,
      onRefresh: () => _load(),
      child: ListView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(AppSpacing.page, 16, AppSpacing.page, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          // Номер — в шапке, статус назван один раз: под шагами или в блоке отмены.
          if (r.createdAt != null) ...[
            Text(dateTime(r.createdAt, lang), style: tabular(AppText.text(size: 14, color: AppColors.ink3))),
            const SizedBox(height: 10),
          ],
          if (r.status == RequestStatus.cancelled)
            CancelledBox(
              title: context.t(r.cancelledByClient ? 'request.youCancelled' : 'request.cancelledTitle'),
              reason: r.cancelledByClient ? null : r.cancelReason,
              action: r.section.slug.isEmpty
                  ? null
                  : AppButton(
                      key: const ValueKey('req-new'),
                      label: context.t('request.newRequest'),
                      variant: AppButtonVariant.soft,
                      size: AppButtonSize.sm,
                      onPressed: () => context.push(AppRoutes.section(r.section.slug)),
                    ),
            )
          else
            AppCard(padding: const EdgeInsets.fromLTRB(8, 14, 8, 14), child: RequestTimeline(request: r)),
          if (r.status.isWaitingFor(r.form)) ...[
            gap,
            WaitingBanner(
              spinner: false,
              title: (r.answerText ?? '').trim(),
              titleKey: const ValueKey('request-answer-time'),
              text: context.t(
                r.isAddress ? 'addr.waitingText' : (r.status == RequestStatus.clarifying ? 'request.clarifyText' : 'request.waitingText'),
              ),
              onWriteChat: r.answerLate ? () => context.push(AppRoutes.chat()) : null,
            ),
          ],
          if (r.master != null) ...[
            gap,
            _MasterCard(request: r),
          ],
          if (r.status == RequestStatus.done && r.master == null && r.finalAmount != null) ...[
            gap,
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppColors.leafSoft, borderRadius: BorderRadius.circular(AppRadii.card)),
              child: Row(
                children: [
                  Expanded(
                    child: Text(context.t('request.total'), style: AppText.cardTitle.copyWith(color: AppColors.leaf)),
                  ),
                  Text(
                    money(r.finalAmount, lang),
                    style: tabular(AppText.display(size: 22, weight: FontWeight.w700, color: AppColors.leaf)),
                  ),
                ],
              ),
            ),
          ],
          if (r.isAddress && r.answer != null) ...[
            gap,
            AddressAnswerCard(
              answer: r.answer!,
              stale: r.status.isWaitingFor(r.form),
              footer: r.canReply ? AddressReplyBox(request: r, onUpdated: (u) => setState(() => _req = u)) : null,
            ),
          ] else if (r.isAddress && r.canReply) ...[
            gap,
            AddressReplyBox(request: r, onUpdated: (u) => setState(() => _req = u)),
          ],
          gap,
          if (r.isAddress)
            AddressAskCard(request: r)
          else
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SectionIconBadge(iconKey: r.section.icon, size: 32),
                      const SizedBox(width: 10),
                      Expanded(child: Text(r.category?.name ?? r.section.name, style: AppText.cardTitle)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(r.description, style: AppText.text(size: 15, height: 1.45)),
                  if (r.photos.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    PhotoStrip(urls: r.photos),
                  ],
                ],
              ),
            ),
          gap,
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _InfoLine(icon: LucideIcons.userRound, text: r.contactName),
                const SizedBox(height: 8),
                _InfoLine(icon: LucideIcons.phone, text: r.phone, isTabular: true),
                if (!r.isAddress && (r.address ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _InfoLine(icon: LucideIcons.mapPin, text: r.address!.trim()),
                ],
                if (!r.isAddress && (r.landmark ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _InfoLine(icon: LucideIcons.navigation, text: context.t('request.landmarkLine', {'v': r.landmark!.trim()}), muted: true),
                ],
                if ((r.preferredTime ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _InfoLine(icon: LucideIcons.calendarClock, text: context.t('request.preferred', {'v': r.preferredTime!.trim()}), muted: true),
                ],
                if (r.master == null && (r.priceNote ?? '').trim().isNotEmpty) ...[const SizedBox(height: 8), _PriceLine(note: r.priceNote!.trim())],
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (storePhone.isNotEmpty) ...[
            AppButton(
              key: const ValueKey('req-call-store'),
              label: context.t('order.call'),
              icon: LucideIcons.phone,
              variant: AppButtonVariant.soft,
              size: AppButtonSize.lg,
              expand: true,
              onPressed: () => StoreLinks.open(context, StoreLinks.phone(storePhone)),
            ),
            const SizedBox(height: 10),
          ],
          AppButton(
            key: const ValueKey('req-write-chat'),
            label: context.t('order.writeChat'),
            icon: LucideIcons.messagesSquare,
            variant: AppButtonVariant.soft,
            size: AppButtonSize.lg,
            expand: true,
            onPressed: () => context.push(AppRoutes.chat(draft: context.t('request.chatDraft', {'n': r.number}))),
          ),
          if (r.canCancel) ...[
            const SizedBox(height: 10),
            AppButton(
              key: const ValueKey('req-cancel-btn'),
              label: context.t('request.cancel'),
              icon: LucideIcons.circleX,
              variant: AppButtonVariant.danger,
              size: AppButtonSize.lg,
              expand: true,
              loading: _cancelling,
              onPressed: () => _cancel(r),
            ),
          ],
        ],
      ),
    );
  }
}

class _MasterCard extends StatelessWidget {
  const _MasterCard({required this.request});

  final ServiceRequest request;

  @override
  Widget build(BuildContext context) {
    final m = request.master!;
    final lang = context.lang.code;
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
          Text(context.t('request.master'), style: AppText.groupLabel.copyWith(color: AppColors.lapis)),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon3D(Art.user, size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.name, style: AppText.sectionTitle),
                    if (m.phone.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(m.phone, style: tabular(AppText.text(size: 15, color: AppColors.ink2))),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if ((request.visitText ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: BrandIcon(LucideIcons.calendarClock, size: 17, color: AppColors.lapis),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${context.t(request.status == RequestStatus.done ? 'request.visitWas' : 'request.visit')}: ${request.visitText!.trim()}',
                    style: AppText.text(size: 15, weight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
          if (request.status != RequestStatus.done && (request.priceNote ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            _PriceLine(note: request.priceNote!.trim()),
          ],
          if (request.status == RequestStatus.inProgress) ...[
            const SizedBox(height: 6),
            Text(context.t('request.inProgressText'), style: AppText.bodySm),
          ] else if (request.status == RequestStatus.assigned) ...[
            const SizedBox(height: 6),
            Text(context.t('request.payToMaster'), style: AppText.bodySm),
          ],
          if (request.status != RequestStatus.done && m.tel.isNotEmpty) ...[
            const SizedBox(height: 14),
            AppButton(
              key: const ValueKey('req-call-master'),
              label: context.t('request.call'),
              icon: LucideIcons.phone,
              size: AppButtonSize.lg,
              expand: true,
              onPressed: () => StoreLinks.open(context, StoreLinks.phone(m.tel)),
            ),
          ],
          if (request.status == RequestStatus.done && request.finalAmount != null) ...[
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(context.t('request.total'), style: AppText.text(size: 14.5, weight: FontWeight.w500, color: AppColors.ink2)),
                ),
                Text(
                  money(request.finalAmount, lang),
                  style: tabular(AppText.display(size: 22, weight: FontWeight.w700)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// «Стоимость: от 150 сом».
class _PriceLine extends StatelessWidget {
  const _PriceLine({required this.note});

  final String note;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: '${context.t('request.price')}: ', style: const TextStyle(color: AppColors.ink2)),
        TextSpan(text: note, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    ),
    style: AppText.text(size: 15, height: 1.35),
  );
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text, this.muted = false, this.isTabular = false});

  final IconData icon;
  final String text;
  final bool muted;
  final bool isTabular;

  @override
  Widget build(BuildContext context) {
    final style = AppText.text(size: 15, color: muted ? AppColors.ink2 : AppColors.ink, height: 1.35);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: BrandIcon(icon, size: 17, color: AppColors.ink3),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: isTabular ? tabular(style) : style)),
      ],
    );
  }
}
