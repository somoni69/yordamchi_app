import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/realtime/realtime.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../data/repositories/requests_repo.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import '../orders/order_widgets.dart';
import '../orders/orders_providers.dart';
import '../profile/profile_widgets.dart';
import 'address_request_widgets.dart';
import 'request_widgets.dart';

/// Экран заявки `/requests/:id`: статус, шкала этапов, назначенный мастер с кнопкой звонка,
/// задача и фото, контакты, история, отмена и живые обновления по сокету (`request:changed`).
class RequestScreen extends ConsumerStatefulWidget {
  const RequestScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<RequestScreen> createState() => _RequestScreenState();
}

class _RequestScreenState extends ConsumerState<RequestScreen> {
  ServiceRequest? _req;
  Object? _error;
  bool _loading = true;
  bool _cancelling = false;
  int _seq = 0;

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
      showToast(context, context.t('request.cancelled'), tone: ToastTone.success);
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
      final isClientError = _error is ApiException && (_error! as ApiException).status >= 400 && (_error! as ApiException).status < 500;
      return Center(
        child: SingleChildScrollView(
          child: isClientError
              ? EmptyState(
                  icon: LucideIcons.searchX,
                  title: context.t('request.notFoundTitle'),
                  text: context.t('request.notFoundText'),
                  actions: [
                    AppButton(
                      label: context.t('nav.login'),
                      icon: LucideIcons.logIn,
                      onPressed: () => context.push(AppRoutes.login(next: AppRoutes.request(widget.id))),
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
    return RefreshIndicator(
      color: AppColors.lapis,
      onRefresh: () => _load(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(AppSpacing.page, 14, AppSpacing.page, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(context.t('request.title', {'n': r.number}), style: AppText.pageTitle),
              RequestStatusBadge(status: r.status, label: r.statusLabel),
            ],
          ),
          if (r.createdAt != null) ...[
            const SizedBox(height: 4),
            Text(dateTime(r.createdAt, lang), style: tabular(AppText.hint)),
          ],
          const SizedBox(height: 16),
          if (r.status == RequestStatus.cancelled)
            _CancelledBanner(reason: r.cancelReason)
          else
            SectionCard(child: RequestTimeline(request: r)),
          if (r.status.isWaitingFor(r.form)) ...[
            const SizedBox(height: 14),
            _WaitingBanner(address: r.isAddress),
          ],
          if (r.master != null) ...[
            const SizedBox(height: 14),
            _MasterCard(request: r),
          ],
          if (r.status == RequestStatus.done && r.master == null && r.finalAmount != null) ...[
            const SizedBox(height: 14),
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
            const SizedBox(height: 14),
            AddressAnswerCard(
              answer: r.answer!,
              footer: r.canReply ? AddressReplyBox(request: r, onUpdated: (u) => setState(() => _req = u)) : null,
            ),
          ] else if (r.isAddress && r.canReply) ...[
            const SizedBox(height: 14),
            AddressReplyBox(request: r, onUpdated: (u) => setState(() => _req = u)),
          ],
          const SizedBox(height: 14),
          if (r.isAddress)
            AddressAskCard(request: r)
          else
            SectionCard(
              title: context.t('request.task'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SectionIconBadge(iconKey: r.section.icon, size: 32),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          r.category?.name ?? r.section.name,
                          style: AppText.text(size: 15, weight: FontWeight.w600, color: AppColors.lapis),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(r.description, style: AppText.text(size: 15, height: 1.45)),
                  if (r.photos.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    PhotoStrip(urls: r.photos),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 14),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _InfoLine(icon: LucideIcons.userRound, text: r.contactName),
                if (!r.isAddress && (r.address ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _InfoLine(icon: LucideIcons.mapPin, text: r.address!.trim()),
                ],
                if (!r.isAddress && (r.landmark ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _InfoLine(icon: LucideIcons.navigation, text: context.t('request.landmarkLine', {'v': r.landmark!.trim()}), muted: true),
                ],
                const SizedBox(height: 8),
                _InfoLine(icon: LucideIcons.phone, text: r.phone, isTabular: true),
                if ((r.preferredTime ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _InfoLine(icon: LucideIcons.calendarClock, text: context.t('request.preferred', {'v': r.preferredTime!.trim()}), muted: true),
                ],
              ],
            ),
          ),
          if ((r.priceNote ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.t('request.price'), style: AppText.hint),
                  const SizedBox(height: 4),
                  Text(r.priceNote!.trim(), style: AppText.cardTitle),
                  if (r.status.isOpen) ...[
                    const SizedBox(height: 4),
                    Text(context.t('request.priceNote'), style: AppText.hint),
                  ],
                ],
              ),
            ),
          ],
          if (r.history.isNotEmpty) ...[
            const SizedBox(height: 14),
            SectionCard(
              title: context.t('request.history'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = r.history.length - 1; i >= 0; i--) ...[
                    if (i < r.history.length - 1) const Divider(height: 16),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 8,
                      runSpacing: 2,
                      children: [
                        Text(r.history[i].label, style: AppText.text(size: 14.5, weight: FontWeight.w500)),
                        Text(dateTime(r.history[i].at, lang), style: tabular(AppText.hint)),
                      ],
                    ),
                    if ((r.history[i].note ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${context.t('addr.moreHelp')}: ',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            TextSpan(text: r.history[i].note!.trim()),
                          ],
                        ),
                        style: AppText.text(size: 14, color: AppColors.ink2, height: 1.35),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          AppButton(
            label: context.t('request.contactOperator'),
            icon: LucideIcons.messagesSquare,
            variant: AppButtonVariant.soft,
            size: AppButtonSize.lg,
            expand: true,
            onPressed: () => context.push(AppRoutes.chat()),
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

class _CancelledBanner extends StatelessWidget {
  const _CancelledBanner({this.reason});

  final String? reason;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.pomegranateSoft, borderRadius: BorderRadius.circular(AppRadii.card)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BrandIcon(LucideIcons.circleX, size: 20, color: AppColors.pomegranate),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.t('request.cancelledTitle'), style: AppText.cardTitle.copyWith(color: AppColors.pomegranate)),
                if ((reason ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(reason!.trim(), style: AppText.text(size: 14, color: AppColors.pomegranate, height: 1.4)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WaitingBanner extends StatelessWidget {
  const _WaitingBanner({this.address = false});

  final bool address;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.lapis, borderRadius: BorderRadius.circular(AppRadii.card)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: BrandIcon(LucideIcons.clock, size: 22, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.t(address ? 'addr.waitingTitle' : 'request.waitingTitle'),
                  style: AppText.cardTitle.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(
                  context.t(address ? 'addr.waitingText' : 'request.waitingText'),
                  style: AppText.text(size: 14, color: Colors.white.withValues(alpha: 0.88), height: 1.4),
                ),
              ],
            ),
          ),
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
          Text(
            context.t('request.master').toUpperCase(),
            style: AppText.text(size: 12, weight: FontWeight.w700, color: AppColors.lapis),
          ),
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
