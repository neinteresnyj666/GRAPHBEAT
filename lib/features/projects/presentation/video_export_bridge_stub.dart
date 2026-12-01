import 'dart:typed_data';

typedef VideoFile = ({Uint8List bytes, String mime, String extension});
bool videoExportSupported() => false;
Future<void> activateVideoExport(int width, int height) async =>
    throw UnsupportedError('Video export requires a supported web browser.');
void cancelVideoExport() {}
Future<VideoFile> recordScoreVideo({
  required String config,
  required Uint8List audio,
  required List<Uint8List> pages,
  required void Function(double) onProgress,
}) async =>
    throw UnsupportedError('Video export requires a supported web browser.');
