import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

export 'package:web/web.dart'
    show AudioContext, AudioBuffer, AudioBufferSourceNode, GainNode;

const playbackLeadSeconds = .012;

web.AudioContext createContext() =>
    web.AudioContext(web.AudioContextOptions(latencyHint: 'interactive'.toJS));

double performanceNow() => web.window.performance.now();
double visualTime(web.AudioContext context) => context.currentTime;
bool isRunning(web.AudioContext context) => context.state == 'running';

Future<void> resume(web.AudioContext context) async {
  if (context.state != 'running') await context.resume().toDart;
}

void ensurePlaybackSupported() {}

void writeBuffer(web.AudioBuffer buffer, Float32List pcm) =>
    buffer.copyToChannel(pcm.toJS, 0);

void releaseBuffer(web.AudioBuffer buffer) {}

void startSource(
  web.AudioBufferSourceNode source,
  double when, {
  double? stopAt,
}) {
  source.start(when);
  if (stopAt != null) source.stop(stopAt);
}
