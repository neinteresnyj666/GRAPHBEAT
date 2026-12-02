import 'dart:js_interop';
import 'dart:typed_data';

@JS('GraphBeatGuitarPro.read')
external JSPromise<JSString> _read(JSUint8Array bytes);

Future<String> readGuitarPro(Uint8List bytes) async {
  try {
    return (await _read(bytes.toJS).toDart).toDart;
  } catch (error) {
    throw FormatException('Could not read the Guitar Pro file. $error');
  }
}
