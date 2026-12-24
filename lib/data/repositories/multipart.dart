import 'package:dio/dio.dart';

/// MultipartFile для фото по пути файла (XFile.path). Тип по расширению.
Future<MultipartFile> photoPart(String path) {
  final name = path.split(RegExp(r'[\\/]')).last;
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : 'jpg';
  final subtype = switch (ext) {
    'png' => 'png',
    'webp' => 'webp',
    'heic' => 'heic',
    'heif' => 'heif',
    _ => 'jpeg',
  };
  return MultipartFile.fromFile(path, filename: name, contentType: DioMediaType('image', subtype));
}

/// MultipartFile для голосового сообщения (`POST /chat/messages` и `POST /lists`, поле `voice`).
Future<MultipartFile> audioPart(String path) {
  final name = path.split(RegExp(r'[\\/]')).last;
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : 'm4a';
  final subtype = switch (ext) {
    'webm' => 'webm',
    'ogg' || 'oga' || 'opus' => 'ogg',
    'mp3' => 'mpeg',
    'wav' => 'wav',
    'aac' => 'aac',
    'amr' => 'amr',
    'flac' => 'flac',
    _ => 'mp4',
  };
  return MultipartFile.fromFile(path, filename: name, contentType: DioMediaType('audio', subtype));
}

/// Добавить фото в FormData повторяющимся полем [field] (по умолчанию `photos`).
Future<void> addPhotos(FormData form, List<String> paths, {String field = 'photos'}) async {
  for (final p in paths) {
    form.files.add(MapEntry(field, await photoPart(p)));
  }
}
