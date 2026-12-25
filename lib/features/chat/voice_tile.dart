import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio/voice_service.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/widgets.dart';

/// Голосовое: «играть / пауза», длительность и полоса с перемоткой. Играет только одно на всё приложение.
class VoiceTile extends ConsumerWidget {
  const VoiceTile({super.key, required this.url, this.duration, this.onDark = false, this.maxWidth = 260});

  final String url;
  final int? duration;

  /// На синем пузыре клиента.
  final bool onDark;
  final double maxWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(voicePlayerProvider);
    final active = playback.isActive(url);
    final playing = playback.isPlayingUrl(url);
    final loading = playback.isLoadingUrl(url);

    final totalSec = active && playback.duration.inSeconds > 0 ? playback.duration.inSeconds : (duration ?? 0);
    final posSec = active ? playback.position.inSeconds : 0;
    final progress = (active && playback.duration.inMilliseconds > 0)
        ? (playback.position.inMilliseconds / playback.duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    final btnBg = onDark ? Colors.white.withValues(alpha: 0.2) : AppColors.lapisSoft;
    final btnFg = onDark ? Colors.white : AppColors.lapis;
    final textColor = onDark ? Colors.white : AppColors.ink;
    final subColor = onDark ? Colors.white.withValues(alpha: 0.78) : AppColors.ink3;
    final trackBg = onDark ? Colors.white.withValues(alpha: 0.24) : AppColors.line;
    final trackFg = onDark ? Colors.white : AppColors.lapis;

    final timeText = active && (playing || posSec > 0)
        ? (totalSec > 0 ? '${formatDuration(posSec)} / ${formatDuration(totalSec)}' : formatDuration(posSec))
        : (totalSec > 0 ? formatDuration(totalSec) : '');

    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: 190, maxWidth: maxWidth),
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
                  final ok = await ref.read(voicePlayerProvider.notifier).toggle(url);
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
                // Полоса тонкая, а нажимается с запасом: касание или ведение пальцем — перемотка.
                LayoutBuilder(
                  builder: (context, box) {
                    void seek(double x) => ref.read(voicePlayerProvider.notifier).seek(x / box.maxWidth);
                    final canSeek = active && playback.duration > Duration.zero;
                    return GestureDetector(
                      key: const ValueKey('voice-bar'),
                      behavior: HitTestBehavior.opaque,
                      onTapUp: canSeek ? (d) => seek(d.localPosition.dx) : null,
                      onHorizontalDragUpdate: canSeek ? (d) => seek(d.localPosition.dx) : null,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 8),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: loading ? null : progress,
                            minHeight: 4,
                            backgroundColor: trackBg,
                            color: trackFg,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
