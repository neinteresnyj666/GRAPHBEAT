import 'dart:convert';

import '../../editor/domain/entities/pattern.dart';
import 'pattern_codec.dart';
import 'session_storage_stub.dart'
    if (dart.library.js_interop) 'session_storage_web.dart';

typedef SessionDraft = ({DrumPattern pattern, int? revision});

/// Browser-tab-local recovery. The library still changes only on explicit Save.
final class SessionDrafts {
  static const _prefix = 'ostinato:draft:';

  List<SessionDraft> read() {
    final drafts = <SessionDraft>[];
    for (final key in sessionKeys().where((key) => key.startsWith(_prefix))) {
      try {
        final json = jsonDecode(readSessionValue(key)!) as Map<String, dynamic>;
        drafts.add((
          pattern: PatternCodec.decodeDraft(
            json['music'] as String,
            id: key.substring(_prefix.length),
            createdAt: DateTime.parse(json['created'] as String),
            modifiedAt: DateTime.parse(json['modified'] as String),
          ),
          revision: json['revision'] as int?,
        ));
      } on Object {
        // A corrupt draft must not block the library or other drafts.
      }
    }
    return drafts;
  }

  void write(SessionDraft draft) {
    final pattern = draft.pattern;
    writeSessionValue(
      '$_prefix${pattern.id}',
      jsonEncode({
        'created': pattern.createdAt.toIso8601String(),
        'modified': pattern.modifiedAt.toIso8601String(),
        'revision': draft.revision,
        'music': PatternCodec.encode(pattern, pretty: false),
      }),
    );
  }

  void remove(String projectId) => removeSessionValue('$_prefix$projectId');

  ({void Function(bool) guard, void Function() dispose}) onPageExit(
    void Function() flush,
  ) => listenForSessionExit(flush);
}
