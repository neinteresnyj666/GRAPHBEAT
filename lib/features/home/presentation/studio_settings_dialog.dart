import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_spacing.dart';
import '../../playback/presentation/playback_controller.dart';
import '../../playback/presentation/standalone_metronome_controller.dart';
import '../../rhythm_dictation/presentation/rhythm_dictation_controller.dart';

Future<void> showStudioSettings(
  BuildContext context, {
  VoidCallback? onMixer,
}) => showDialog<void>(
  context: context,
  builder: (_) => StudioSettingsDialog(onMixer: onMixer),
);

class StudioSettingsDialog extends ConsumerWidget {
  const StudioSettingsDialog({super.key, this.onMixer});
  final VoidCallback? onMixer;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final midi = ref.watch(rhythmDictationProvider),
        mc = ref.read(rhythmDictationProvider.notifier);
    final met = ref.watch(standaloneMetronomeProvider),
        metc = ref.read(standaloneMetronomeProvider.notifier);
    final prefs = ref.watch(playbackPreferencesProvider);
    return AlertDialog(
      title: const Text('Studio Settings'),
      content: SizedBox(
        width: 600,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .67,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _heading('AUDIO & PLAYBACK'),
                ListenableBuilder(
                  listenable: prefs,
                  builder: (context, _) => Column(
                    children: [
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Editor metronome'),
                        value: prefs.click,
                        onChanged: (v) => prefs.update(click: v),
                      ),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Metronome only in editor'),
                        value: prefs.clickOnly,
                        onChanged: (v) => prefs.update(clickOnly: v),
                      ),
                    ],
                  ),
                ),
                if (onMixer != null)
                  OutlinedButton.icon(
                    onPressed: onMixer,
                    icon: const Icon(Icons.tune_rounded),
                    label: const Text('Open current project mixer'),
                  ),
                const SizedBox(height: 20),
                _heading('METRONOME'),
                DropdownButtonFormField<MetronomeSound>(
                  initialValue: met.sound,
                  decoration: const InputDecoration(labelText: 'Click sound'),
                  items: [
                    for (final sound in MetronomeSound.values)
                      DropdownMenuItem(value: sound, child: Text(sound.label)),
                  ],
                  onChanged: (s) {
                    if (s != null) metc.setSound(s);
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Text('Volume'),
                    Expanded(
                      child: Slider(
                        value: met.volume,
                        min: 0,
                        max: 1,
                        onChanged: metc.setVolume,
                      ),
                    ),
                    Text('${(met.volume * 100).round()}%'),
                  ],
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Accent sound'),
                  value: met.soundAccent,
                  onChanged: metc.setSoundAccent,
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Visual beat'),
                  value: met.visualBeat,
                  onChanged: metc.setVisualBeat,
                ),
                const SizedBox(height: 20),
                _heading('MIDI INPUT & LATENCY CALIBRATION'),
                const Text(
                  'Calibration is stored per MIDI input and used by Rhythm Trainer.',
                  style: TextStyle(fontSize: 12, height: 1.7),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        midi.midiDeviceName ?? 'Default MIDI profile',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    TextButton(
                      onPressed: () => mc.refreshMidiDevices(),
                      child: const Text('Find inputs'),
                    ),
                  ],
                ),
                if (midi.midiDevices.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue:
                        midi.midiDevices.any((d) => d.id == midi.midiDeviceId)
                        ? midi.midiDeviceId
                        : null,
                    decoration: const InputDecoration(labelText: 'MIDI device'),
                    items: [
                      for (final device in midi.midiDevices)
                        DropdownMenuItem(
                          value: device.id,
                          child: Text(
                            device.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: midi.isPlaying
                        ? null
                        : (id) {
                            if (id != null) mc.connectMidi(deviceId: id);
                          },
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        midi.midiConnected ? 'Connected' : 'Not connected',
                        style: TextStyle(color: context.studio.textSecondary),
                      ),
                    ),
                    OutlinedButton(
                      onPressed: midi.isPlaying ? null : () => mc.connectMidi(),
                      child: Text(
                        midi.midiConnected ? 'Disconnect' : 'Connect MIDI',
                      ),
                    ),
                  ],
                ),
                if (midi.error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      midi.error!,
                      style: TextStyle(
                        color: context.studio.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Expanded(child: Text('Input offset')),
                    IconButton(
                      tooltip: 'Decrease MIDI offset',
                      onPressed: midi.isPlaying
                          ? null
                          : () => mc.adjustMidiInputCompensation(-5),
                      icon: const Icon(Icons.remove),
                    ),
                    SizedBox(
                      width: 72,
                      child: Text(
                        '${midi.midiInputCompensationMs} ms',
                        textAlign: TextAlign.center,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Increase MIDI offset',
                      onPressed: midi.isPlaying
                          ? null
                          : () => mc.adjustMidiInputCompensation(5),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  children: [
                    TextButton(
                      onPressed:
                          midi.suggestedMidiOffset != null && !midi.isPlaying
                          ? () {
                              final applied = mc
                                  .calibrateMidiInputFromLastTake();
                              if (applied != null) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'MIDI offset adjusted by $applied ms.',
                                    ),
                                  ),
                                );
                              }
                            }
                          : null,
                      child: const Text('Align to last take'),
                    ),
                    TextButton(
                      onPressed: midi.isPlaying
                          ? null
                          : () => mc.adjustMidiInputCompensation(
                              -midi.midiInputCompensationMs,
                            ),
                      child: const Text('Reset offset'),
                    ),
                  ],
                ),
                const Text(
                  'Positive offset records MIDI hits earlier. Complete a MIDI take in Rhythm Trainer to enable automatic alignment.',
                  style: TextStyle(fontSize: 11, height: 1.7),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 10,
        letterSpacing: 1.5,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
