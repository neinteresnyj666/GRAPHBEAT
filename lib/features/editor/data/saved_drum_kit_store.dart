import 'dart:convert';

import '../domain/entities/instrument.dart';
import 'saved_drum_kit_storage_stub.dart'
    if (dart.library.js_interop) 'saved_drum_kit_storage_web.dart';

final class SavedDrumKit {
  const SavedDrumKit({required this.name, required this.instrumentIds});

  final String name;
  final List<String> instrumentIds;

  Map<String, Object> toJson() => <String, Object>{
    'name': name,
    'instruments': instrumentIds,
  };

  static SavedDrumKit? fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final Object? rawName = value['name'];
    final Object? rawIds = value['instruments'];
    if (rawName is! String || rawIds is! List) return null;
    final String name = rawName.trim();
    final List<String> ids = <String>[
      ...<String>{
        for (final Object? id in rawIds)
          if (id is String && DrumKit.byId(id) != null) id,
      },
    ];
    if (name.isEmpty || ids.isEmpty) return null;
    return SavedDrumKit(name: name, instrumentIds: ids);
  }
}

/// Browser-local presets for the ordered instrument rows shown in a project.
/// The musical notes and project data are not stored in this preference store.
final class SavedDrumKitStore {
  static const String _key = 'ostinato.editor.savedDrumKits.v1';

  List<SavedDrumKit> load() {
    try {
      final String? encoded = readKitStorage(_key);
      if (encoded == null || encoded.isEmpty) return const <SavedDrumKit>[];
      final Object? decoded = jsonDecode(encoded);
      if (decoded is! List) return const <SavedDrumKit>[];
      return <SavedDrumKit>[
        for (final Object? item in decoded)
          if (SavedDrumKit.fromJson(item) case final SavedDrumKit kit) kit,
      ];
    } catch (_) {
      return const <SavedDrumKit>[];
    }
  }

  List<SavedDrumKit> save(SavedDrumKit kit) {
    final List<SavedDrumKit> kits = load()
        .where(
          (SavedDrumKit item) =>
              item.name.toLowerCase() != kit.name.toLowerCase(),
        )
        .toList();
    kits.add(kit);
    _write(kits);
    return kits;
  }

  List<SavedDrumKit> delete(String name) {
    final List<SavedDrumKit> kits = load()
        .where((SavedDrumKit kit) => kit.name != name)
        .toList();
    _write(kits);
    return kits;
  }

  void _write(List<SavedDrumKit> kits) {
    try {
      writeKitStorage(
        _key,
        jsonEncode(<Map<String, Object>>[
          for (final SavedDrumKit kit in kits) kit.toJson(),
        ]),
      );
    } catch (_) {
      // Local storage can be unavailable in private or restricted contexts.
    }
  }
}
