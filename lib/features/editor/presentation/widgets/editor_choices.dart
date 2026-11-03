import '../../../../core/widgets/app_dropdown.dart';
import '../../domain/entities/grid_subdivision.dart';
import '../../domain/entities/time_signature.dart';

/// Centralized selectable musical values. Keeping the option metadata here
/// prevents duplicate label logic across toolbar, dialogs, and tests.
abstract final class EditorChoices {
  static List<AppDropdownItem<TimeSignature>> get timeSignatures =>
      <AppDropdownItem<TimeSignature>>[
        for (final TimeSignature signature in TimeSignature.presets)
          AppDropdownItem<TimeSignature>(
            value: signature,
            label: signature.label,
            detail: _describeTimeSignature(signature),
          ),
      ];

  static List<AppDropdownItem<GridSubdivision>> get grids =>
      <AppDropdownItem<GridSubdivision>>[
        for (final GridSubdivision subdivision in GridSubdivision.values)
          AppDropdownItem<GridSubdivision>(
            value: subdivision,
            label: subdivision.label,
            detail: subdivision.isTriplet ? 'Triplet' : null,
          ),
      ];

  static String? _describeTimeSignature(TimeSignature signature) {
    if (signature == TimeSignature.fourFour) return 'Common';
    if (signature == TimeSignature.threeFour) return 'Waltz';
    if (signature.isCompound) return 'Compound';
    return null;
  }
}
