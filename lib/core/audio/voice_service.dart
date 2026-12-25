import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../config.dart';

/// Максимальная длительность голосового (ТЗ v2: 2 минуты).
const int kMaxVoiceSeconds = 120;

enum VoiceStartStatus { started, denied, failed }

/// Запись голосовых сообщений (AAC/M4A — поддерживается Android, iOS и API `StorageService.saveAudio`).
/// Подменяется в тестах через [voiceRecorderProvider].
class VoiceRecorderService {
  AudioRecorder? _recorder;
  String? _currentPath;

  Future<VoiceStartStatus> start() async {
    try {
      _recorder ??= AudioRecorder();
      final allowed = await _recorder!.hasPermission();
      if (!allowed) return VoiceStartStatus.denied;

      final dir = await getTemporaryDirectory();
      final path = '${dir.path}${Platform.pathSeparator}voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      _currentPath = path;
      await _recorder!.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 44100,
          numChannels: 1,
        ),
        path: path,
      );
      return VoiceStartStatus.started;
    } catch (e) {
      debugPrint('VoiceRecorder start: $e');
      _currentPath = null;
      return VoiceStartStatus.failed;
    }
  }

  /// Остановить запись и вернуть путь к файлу (или null).
  Future<String?> stop() async {
    try {
      final path = await _recorder?.stop();
      _currentPath = null;
      return path;
    } catch (_) {
      _currentPath = null;
      return null;
    }
  }

  /// Отменить запись и удалить временный файл.
  Future<void> cancel() async {
    final p = _currentPath;
    _currentPath = null;
    try {
      await _recorder?.cancel();
    } catch (_) {}
    if (p != null) {
      unawaited(File(p).delete().then((_) {}, onError: (_) {}));
    }
  }

  /// Экран закрыт: незаконченная запись отменяется вместе с файлом, микрофон освобождается.
  void dispose() {
    final recorder = _recorder;
    if (recorder == null) return;
    unawaited(cancel().whenComplete(recorder.dispose).then((_) {}, onError: (_) {}));
    _recorder = null;
  }
}

/// Живёт, пока его слушает экран (`ref.listenManual` в `initState`); одного `ref.read` мало — сервис сразу удалится.
final voiceRecorderProvider = Provider.autoDispose<VoiceRecorderService>((ref) {
  final svc = VoiceRecorderService();
  ref.onDispose(svc.dispose);
  return svc;
});

/// Состояние воспроизведения голосового в чате (единое на всё приложение — одновременно играет только одно).
class VoicePlaybackState {
  const VoicePlaybackState({
    this.url,
    this.playing = false,
    this.loading = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
  });

  final String? url;
  final bool playing;
  final bool loading;
  final Duration position;
  final Duration duration;

  bool isActive(String target) => url == target;
  bool isPlayingUrl(String target) => url == target && playing;
  bool isLoadingUrl(String target) => url == target && loading;

  VoicePlaybackState copyWith({
    String? url,
    bool clearUrl = false,
    bool? playing,
    bool? loading,
    Duration? position,
    Duration? duration,
  }) => VoicePlaybackState(
    url: clearUrl ? null : (url ?? this.url),
    playing: playing ?? this.playing,
    loading: loading ?? this.loading,
    position: position ?? this.position,
    duration: duration ?? this.duration,
  );
}

/// Приставка к пути записи, которая ещё не отправлена: играет файл с телефона.
const String kLocalAudio = 'file:';

/// Абсолютный URL аудио (сервер может отдать `/uploads/voice/...`).
String resolveAudioUrl(String raw) {
  final t = raw.trim();
  if (t.startsWith('http://') || t.startsWith('https://')) return t;
  if (t.startsWith('/')) return '${Env.apiUrl}$t';
  return '${Env.apiUrl}/$t';
}

/// Формат длительности `M:SS` (табличными цифрами).
String formatDuration(int seconds) {
  final s = seconds < 0 ? 0 : seconds;
  final m = s ~/ 60;
  final rem = s % 60;
  return '$m:${rem.toString().padLeft(2, '0')}';
}

/// Контроллер воспроизведения голосовых сообщений.
class VoicePlayerController extends Notifier<VoicePlaybackState> {
  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;

  AudioPlayer _ensurePlayer() {
    if (_player != null) return _player!;
    final p = AudioPlayer();
    _stateSub = p.onPlayerStateChanged.listen((s) {
      if (!ref.mounted) return;
      if (s == PlayerState.completed) {
        state = state.copyWith(playing: false, loading: false, position: Duration.zero);
      } else {
        state = state.copyWith(playing: s == PlayerState.playing, loading: false);
      }
    });
    _posSub = p.onPositionChanged.listen((pos) {
      if (ref.mounted) state = state.copyWith(position: pos);
    });
    _durSub = p.onDurationChanged.listen((dur) {
      if (ref.mounted) state = state.copyWith(duration: dur);
    });
    _player = p;
    return p;
  }

  @override
  VoicePlaybackState build() {
    ref.onDispose(() {
      _stateSub?.cancel();
      _posSub?.cancel();
      _durSub?.cancel();
      unawaited(_player?.dispose().then((_) {}, onError: (_) {}));
      _player = null;
    });
    return const VoicePlaybackState();
  }

  /// Воспроизвести или поставить на паузу [rawUrl]. Возвращает false при ошибке воспроизведения.
  Future<bool> toggle(String rawUrl) async {
    final p = _ensurePlayer();
    try {
      if (state.url == rawUrl) {
        if (state.playing) {
          await p.pause();
          return true;
        }
        if (state.position > Duration.zero && state.duration > Duration.zero && state.position < state.duration) {
          await p.resume();
          return true;
        }
      }
      await p.stop();
      state = VoicePlaybackState(url: rawUrl, loading: true);
      await p.play(rawUrl.startsWith(kLocalAudio) ? DeviceFileSource(rawUrl.substring(kLocalAudio.length)) : UrlSource(resolveAudioUrl(rawUrl)));
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('VoicePlayer error: $e');
      if (ref.mounted) state = const VoicePlaybackState();
      return false;
    }
  }

  /// Перемотать запись, которая играет или стоит на паузе: [part] — доля от 0 до 1.
  Future<void> seek(double part) async {
    if (state.url == null || state.duration <= Duration.zero) return;
    final to = state.duration * part.clamp(0.0, 1.0);
    state = state.copyWith(position: to);
    try {
      await _player?.seek(to);
    } catch (_) {}
  }

  Future<void> stop() async {
    try {
      await _player?.stop();
    } catch (_) {}
    if (ref.mounted) state = const VoicePlaybackState();
  }
}

final voicePlayerProvider = NotifierProvider<VoicePlayerController, VoicePlaybackState>(VoicePlayerController.new);
