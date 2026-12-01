import 'dart:js_interop';
import 'dart:typed_data';

typedef VideoFile = ({Uint8List bytes, String mime, String extension});
@JS('OstinatoVideoExport.supported')
external JSBoolean _supported();
@JS('OstinatoVideoExport.activate')
external JSPromise<JSAny?> _activate(JSNumber width, JSNumber height);
@JS('OstinatoVideoExport.cancel')
external void _cancel();
@JS('OstinatoVideoExport.record')
external JSPromise<JSObject> _record(
  JSString config,
  JSUint8Array audio,
  JSArray<JSUint8Array> pages,
  JSFunction progress,
);

extension type _Result(JSObject _) implements JSObject {
  external JSUint8Array get bytes;
  external JSString get mime;
  external JSString get extension;
}

bool videoExportSupported() => _supported().toDart;
Future<void> activateVideoExport(int width, int height) async {
  await _activate(width.toJS, height.toJS).toDart;
}

void cancelVideoExport() => _cancel();
Future<VideoFile> recordScoreVideo({
  required String config,
  required Uint8List audio,
  required List<Uint8List> pages,
  required void Function(double) onProgress,
}) async {
  final result = _Result(
    await _record(
      config.toJS,
      audio.toJS,
      pages.map((p) => p.toJS).toList().toJS,
      ((JSNumber p) => onProgress(p.toDartDouble)).toJS,
    ).toDart,
  );
  return (
    bytes: result.bytes.toDart,
    mime: result.mime.toDart,
    extension: result.extension.toDart,
  );
}
