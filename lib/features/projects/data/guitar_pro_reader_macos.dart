import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

const _channel = MethodChannel('ostinato/guitar-pro');

Future<String> readGuitarPro(Uint8List bytes) async {
  if (!Platform.isMacOS) {
    throw const FormatException(
      'Guitar Pro opening requires the web or Mac app.',
    );
  }
  try {
    final score = await _channel
        .invokeMethod<String>('read', bytes)
        .timeout(const Duration(seconds: 45));
    if (score == null) throw const FormatException('Empty Guitar Pro score.');
    return score;
  } on TimeoutException {
    throw const FormatException(
      'Guitar Pro import took too long. Try another file.',
    );
  } on PlatformException catch (error) {
    throw FormatException(
      error.message ?? 'Could not read the Guitar Pro file.',
    );
  }
}
