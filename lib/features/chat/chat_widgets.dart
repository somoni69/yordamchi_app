import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio/voice_service.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/chat.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/net_image.dart';
import '../../shared/widgets/icon3d.dart';
import '../../shared/widgets/toast.dart';
import '../requests/map_links.dart';
import 'addition_buttons.dart';
import 'chat_selection_card.dart';
import 'extra_message.dart';
import 'notify_buttons.dart';

/// Пузырь сообщения: мои (IN) справа лапис, оператор/бот слева surface с подписью автора; время под пузырём.
class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.message,
    this.onOpenSelection,
    this.onOpenOrder,
    this.onOpenRequest,
    this.onEditSelection,
    this.inlineSelection = false,
    this.staleSelection = false,
    this.isLast = false,
    this.cancelled = false,
    this.note,
    this.cancelOrders = const [],
    this.onCancelOrder,
    this.deliveryFee,
    this.onOpenImage,
  });

  final ChatMessage message;

  /// Открыть подборку по токену (полный экран `/s/:token`).
  final ValueChanged<String>? onOpenSelection;

  /// Открыть подтверждённый заказ (`/orders/:id`).
  final ValueChanged<String>? onOpenOrder;

  /// Открыть заявку на услугу (`/requests/:id`).
  final ValueChanged<String>? onOpenRequest;

  /// Нажали «Изменить» в интерактивной карточке подборки — фокус на поле ввода.
  final VoidCallback? onEditSelection;

  /// Показывать подборку как полную интерактивную карточку прямо в пузыре.
  final bool inlineSelection;

  /// Более новая версия этой подборки уже пришла ниже — показываем короткую пометку вместо дубля.
  final bool staleSelection;

  /// Последнее сообщение ленты: под автоответом «Список принят» подсказываем, что ждать можно не здесь.
  final bool isLast;

  /// Заказ этого сообщения отменён: «Список принят» и «Подтверждён» бледные и ничего не обещают.
  final bool cancelled;

  /// Подпись под сообщением клиента: «Передали оператору, ответит здесь».
  final String? note;

  /// Клиент написал «отмените»: кнопка «Отменить заказ №…» на каждый заказ, который ещё можно отменить.
  final List<OrderRef> cancelOrders;
  final ValueChanged<OrderRef>? onCancelOrder;

  /// Цена ещё одной доставки — для вопроса «добавить или новый».
  final double? deliveryFee;

  /// Открыть вложения на весь экран (urls, индекс).
  final void Function(List<String> urls, int index)? onOpenImage;

  @override
  Widget build(BuildContext context) {
    final m = message;
    final mine = m.isMine;
    if (m.meta?.isCancelledByClient ?? false) return _CancelledLine(message: m, onOpenOrder: onOpenOrder);
    final faded = !mine && cancelled && m.meta?.status != 'CANCELLED';
    final selection = m.meta?.isSelection ?? false;
    final addressCard = m.meta?.isAddress ?? false;
    final requestId = m.meta?.isRequest == true ? m.meta!.requestId : null;
    final orderId = m.orderId ?? m.meta?.orderId;
    final showCloseHint = !faded && isLast && !mine && (orderId ?? '').isNotEmpty && m.meta?.kind == 'autoreply';
    final screenW = MediaQuery.sizeOf(context).width;
    final maxW = (selection && inlineSelection && !staleSelection)
        ? (screenW - 24).clamp(240.0, 520.0)
        : (addressCard ? (screenW - 24).clamp(240.0, 380.0) : screenW * 0.82);
    final audios = m.attachments.where((a) => a.isAudio && a.url.isNotEmpty).toList();
    final images = m.attachments.where((a) => a.isImage && a.url.isNotEmpty).map((a) => a.url).toList();
    final fg = mine ? Colors.white : AppColors.ink;
    final rawText = m.text?.trim();
    // Для уведомлений по заявке убираем хвост «Подробнее: https://…» — вместо него нативная кнопка.
    var text = requestId != null && rawText != null ? rawText.replaceFirst(RegExp(r'\s*\S+:\s*https?://\S+\s*$'), '').trim() : rawText;
    if (faded) {
      // «Ответим за 15 минут» и «привезём к 17:30» у отменённого заказа — уже неправда: остаётся только, что это было.
      final key = switch (m.meta?.event) {
        'accepted' => 'chat.listAccepted',
        'added' => 'addition.added',
        'confirmed' => 'order.confirmedLine',
        _ => null,
      };
      if (key != null) text = context.t(key, {'n': m.meta?.number ?? ''});
    }

    final content = <Widget>[
      if (!mine) _AuthorLabel(message: m),
      if (audios.isNotEmpty) ...[
        for (var i = 0; i < audios.length; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          _VoiceAttachmentTile(attachment: audios[i], mine: mine),
        ],
        if (images.isNotEmpty || selection || addressCard || showCloseHint || (text != null && text.isNotEmpty)) const SizedBox(height: 6),
      ],
      if (images.isNotEmpty) ...[
        _Attachments(urls: images, onOpen: onOpenImage),
        if (selection || addressCard || showCloseHint || (text != null && text.isNotEmpty)) const SizedBox(height: 6),
      ],
      if (selection)
        staleSelection
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BrandIcon(LucideIcons.shoppingBasket, size: 15, color: AppColors.ink3),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      context.t('app.account.chat.selUpdated'),
                      style: AppText.text(size: 13.5, color: AppColors.ink3, height: 1.35),
                    ),
                  ),
                ],
              )
            : (inlineSelection
                  ? InlineSelectionCard(meta: m.meta!, onEditInChat: onEditSelection, onOpenFull: onOpenSelection, onOpenOrder: onOpenOrder)
                  : SelectionCard(meta: m.meta!, onOpen: onOpenSelection))
      else if (addressCard)
        AddressChatCard(meta: m.meta!, onOpenRequest: onOpenRequest)
      else ...[
        if (text != null && text.isNotEmpty) Text(text, style: AppText.text(size: 15, color: fg, height: 1.45)),
        if (showCloseHint) ...[
          if (text != null && text.isNotEmpty) const SizedBox(height: 6),
          Text(
            context.t('chat.closeHint'),
            key: const ValueKey('chat-close-hint'),
            style: AppText.text(size: 13, color: AppColors.ink2, height: 1.35),
          ),
          const TelegramNotifyBlock(topSpacing: 8),
        ],
        if (requestId != null) ...[
          if (text != null && text.isNotEmpty) const SizedBox(height: 8),
          AppButton(
            label: context.t('request.openRequest'),
            size: AppButtonSize.sm,
            variant: AppButtonVariant.soft,
            trailingIcon: LucideIcons.arrowRight,
            onPressed: onOpenRequest == null ? null : () => onOpenRequest!(requestId),
          ),
        ],
      ],
    ];

    final radius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(mine ? 18 : 6),
      bottomRight: Radius.circular(mine ? 6 : 18),
    );

    final wide = BoxConstraints(maxWidth: (screenW * 0.9).clamp(240.0, 420.0));
    final bubble = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxW),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 9),
        decoration: BoxDecoration(
          color: mine ? AppColors.lapis : AppColors.surface,
          borderRadius: radius,
          border: mine ? null : Border.all(color: AppColors.line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: content),
      ),
    );
    final column = Column(
      crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        if (!faded && (m.meta?.isExtra ?? false))
          ConstrainedBox(
            constraints: wide,
            child: ExtraMessage(meta: m.meta!, fallback: bubble),
          )
        else
          bubble,
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 3, 6, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (m.error != null && m.error!.isNotEmpty) ...[
                const BrandIcon(LucideIcons.circleAlert, size: 12, color: AppColors.pomegranate),
                const SizedBox(width: 4),
                Text(context.t('app.account.chat.notDelivered'), style: AppText.text(size: 11.5, color: AppColors.pomegranate)),
                const SizedBox(width: 6),
              ],
              Text(timeOnly(m.createdAt), style: tabular(AppText.text(size: 11.5, color: AppColors.ink3))),
            ],
          ),
        ),
        if (mine && (m.meta?.isAddition ?? false))
          ConstrainedBox(
            constraints: wide,
            child: AdditionButtons(message: m, cancelled: cancelled, deliveryFee: deliveryFee, onOpenOrder: onOpenOrder),
          ),
        if ((note ?? '').isNotEmpty)
          Padding(
            key: const ValueKey('chat-handed'),
            padding: const EdgeInsets.fromLTRB(6, 3, 6, 0),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: screenW * 0.82),
              child: Text(
                note!,
                textAlign: TextAlign.end,
                style: AppText.text(size: 13, color: AppColors.ink2, height: 1.35),
              ),
            ),
          ),
        for (final o in cancelOrders)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ConstrainedBox(
              constraints: wide,
              child: AppButton(
                key: ValueKey('chat-cancel-${o.id}'),
                label: context.t('chat.cancelOrder', {'n': o.number}),
                icon: LucideIcons.circleX,
                variant: AppButtonVariant.danger,
                size: AppButtonSize.md,
                expand: true,
                onPressed: onCancelOrder == null ? null : () => onCancelOrder!(o),
              ),
            ),
          ),
      ],
    );
    return faded ? Opacity(opacity: 0.6, child: column) : column;
  }
}

/// «Вы отменили заказ №…» — строка по центру со ссылкой на заказ.
class _CancelledLine extends StatelessWidget {
  const _CancelledLine({required this.message, this.onOpenOrder});

  final ChatMessage message;
  final ValueChanged<String>? onOpenOrder;

  @override
  Widget build(BuildContext context) {
    final meta = message.meta!;
    return Center(
      heightFactor: 1,
      child: Material(
        key: const ValueKey('chat-cancelled'),
        color: AppColors.surface,
        shape: const StadiumBorder(side: BorderSide(color: AppColors.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpenOrder == null ? null : () => onOpenOrder!(meta.orderId!),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              // сообщение записано на языке заказа, а приложение может быть уже на другом
              child: Text(
                meta.number != null ? context.t('chat.youCancelled', {'n': meta.number}) : (message.text ?? ''),
                textAlign: TextAlign.center,
                style: AppText.text(size: 14, weight: FontWeight.w600, height: 1.3),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthorLabel extends StatelessWidget {
  const _AuthorLabel({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final staff = message.author == 'STAFF';
    final label = staff ? (message.staffName ?? context.t('chat.operator')) : context.t('chat.assistant');
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!staff) ...[const Icon(LucideIcons.bot, size: 13, color: AppColors.ink3), const SizedBox(width: 4)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.text(size: 12, weight: FontWeight.w500, color: AppColors.ink3),
            ),
          ),
        ],
      ),
    );
  }
}

class _VoiceAttachmentTile extends ConsumerWidget {
  const _VoiceAttachmentTile({required this.attachment, required this.mine});

  final ChatAttachment attachment;
  final bool mine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(voicePlayerProvider);
    final active = playback.isActive(attachment.url);
    final playing = playback.isPlayingUrl(attachment.url);
    final loading = playback.isLoadingUrl(attachment.url);

    final totalSec = active && playback.duration.inSeconds > 0 ? playback.duration.inSeconds : (attachment.duration ?? 0);
    final posSec = active ? playback.position.inSeconds : 0;
    final progress = (active && playback.duration.inMilliseconds > 0)
        ? (playback.position.inMilliseconds / playback.duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    final btnBg = mine ? Colors.white.withValues(alpha: 0.2) : AppColors.lapisSoft;
    final btnFg = mine ? Colors.white : AppColors.lapis;
    final textColor = mine ? Colors.white : AppColors.ink;
    final subColor = mine ? Colors.white.withValues(alpha: 0.78) : AppColors.ink3;
    final trackBg = mine ? Colors.white.withValues(alpha: 0.24) : AppColors.line;
    final trackFg = mine ? Colors.white : AppColors.lapis;

    final timeText = active && (playing || posSec > 0)
        ? (totalSec > 0 ? '${formatDuration(posSec)} / ${formatDuration(totalSec)}' : formatDuration(posSec))
        : (totalSec > 0 ? formatDuration(totalSec) : '');

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 190, maxWidth: 260),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            label: context.t(playing ? 'app.account.chat.voicePause' : 'app.account.chat.voicePlay'),
            child: Material(
              color: btnBg,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () async {
                  final ok = await ref.read(voicePlayerProvider.notifier).toggle(attachment.url);
                  if (!ok && context.mounted) {
                    showToast(context, context.t('app.account.chat.voicePlayError'), tone: ToastTone.error);
                  }
                },
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Center(
                    child: loading
                        ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: btnFg))
                        : Icon(playing ? LucideIcons.pause : LucideIcons.play, size: 18, color: btnFg),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.mic, size: 13, color: subColor),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        context.t('app.account.chat.voiceMessage'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.text(size: 13, weight: FontWeight.w500, color: textColor),
                      ),
                    ),
                    if (timeText.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Text(timeText, style: tabular(AppText.text(size: 12, color: subColor))),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(value: loading ? null : progress, minHeight: 4, backgroundColor: trackBg, color: trackFg),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Attachments extends StatelessWidget {
  const _Attachments({required this.urls, this.onOpen});

  final List<String> urls;
  final void Function(List<String> urls, int index)? onOpen;

  @override
  Widget build(BuildContext context) {
    final single = urls.length == 1;
    final size = single ? 200.0 : 104.0;
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (var i = 0; i < urls.length; i++)
          Semantics(
            image: true,
            button: onOpen != null,
            label: context.t('app.account.chat.photo'),
            child: GestureDetector(
              onTap: onOpen == null ? null : () => onOpen!(urls, i),
              child: Hero(
                tag: 'chat-img-${urls[i]}-$i',
                child: NetImage(url: urls[i], width: size, height: size, radius: BorderRadius.circular(10), background: AppColors.surface2),
              ),
            ),
          ),
      ],
    );
  }
}

/// Карточка «Адрес найден» (meta.kind == 'address'): ответ оператора по «Помощи с адресом» с кнопками карт.
class AddressChatCard extends StatelessWidget {
  const AddressChatCard({super.key, required this.meta, this.onOpenRequest});

  final ChatMeta meta;
  final ValueChanged<String>? onOpenRequest;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandIcon(LucideIcons.mapPin, size: 16, color: AppColors.lapis),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                context.t('addr.chatTitle', {'n': meta.number ?? ''}),
                style: AppText.text(size: 13, weight: FontWeight.w600, color: AppColors.lapis),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(meta.address ?? '', style: AppText.cardTitle),
        if ((meta.landmark ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${context.t('addr.landmark')}: ',
                  style: const TextStyle(color: AppColors.ink3),
                ),
                TextSpan(text: meta.landmark!.trim()),
              ],
            ),
            style: AppText.text(size: 14, height: 1.35),
          ),
        ],
        if ((meta.note ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${context.t('addr.howTo')}: ',
                  style: const TextStyle(color: AppColors.ink3),
                ),
                TextSpan(text: meta.note!.trim()),
              ],
            ),
            style: AppText.text(size: 14, height: 1.35),
          ),
        ],
        if (meta.links != null || safeMapUri(meta.mapUrl) != null) ...[
          const SizedBox(height: 10),
          MapLinksBar(links: meta.links, mapUrl: meta.mapUrl, alwaysOwn: true, compact: true),
        ],
        if ((meta.requestId ?? '').isNotEmpty) ...[
          const SizedBox(height: 8),
          AppButton(
            label: context.t('request.openRequest'),
            size: AppButtonSize.sm,
            variant: AppButtonVariant.soft,
            trailingIcon: LucideIcons.arrowRight,
            onPressed: onOpenRequest == null ? null : () => onOpenRequest!(meta.requestId!),
          ),
        ],
      ],
    );
  }
}

/// Карточка «Подборка готова» (meta.kind == 'selection'): количество/сумма и кнопка открыть.
class SelectionCard extends StatelessWidget {
  const SelectionCard({super.key, required this.meta, this.onOpen});

  final ChatMeta meta;
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    final lang = context.lang.code;
    final count = meta.count ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandIcon(LucideIcons.shoppingBasket, size: 18, color: AppColors.lapis),
            const SizedBox(width: 8),
            Flexible(
              child: Text(context.t('chat.selectionReady'), style: AppText.text(size: 15, weight: FontWeight.w600)),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          context.t('chat.selectionSummary', {'count': count, 'total': money(meta.total ?? 0, lang)}),
          style: tabular(AppText.text(size: 13.5, color: AppColors.ink2)),
        ),
        const SizedBox(height: 10),
        AppButton(
          label: context.t('chat.openSelection'),
          size: AppButtonSize.sm,
          trailingIcon: LucideIcons.arrowRight,
          onPressed: onOpen == null || meta.token == null ? null : () => onOpen!(meta.token!),
        ),
      ],
    );
  }
}

/// Просмотр фото на весь экран: листание, масштаб пальцами.
class ImageViewerScreen extends StatefulWidget {
  const ImageViewerScreen({super.key, required this.urls, this.initialIndex = 0});

  final List<String> urls;
  final int initialIndex;

  static Future<void> open(BuildContext context, List<String> urls, int index) {
    return Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black,
        transitionDuration: AppMotion.normal,
        reverseTransitionDuration: AppMotion.fast,
        pageBuilder: (_, _, _) => ImageViewerScreen(urls: urls, initialIndex: index),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ),
    );
  }

  @override
  State<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<ImageViewerScreen> {
  late final PageController _pc = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _pc,
            itemCount: widget.urls.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => InteractiveViewer(
              maxScale: 4,
              child: Center(
                child: Hero(
                  tag: 'chat-img-${widget.urls[i]}-$i',
                  child: NetImage(url: widget.urls[i], fit: BoxFit.contain, background: Colors.black, placeholderIconSize: 40),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: context.t('common.close'),
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(LucideIcons.x, color: Colors.white, size: 26),
                  ),
                  const Spacer(),
                  if (widget.urls.length > 1)
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Text(
                        '${_index + 1} / ${widget.urls.length}',
                        style: tabular(AppText.text(size: 15, weight: FontWeight.w600, color: Colors.white)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
