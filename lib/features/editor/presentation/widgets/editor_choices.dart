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
        for (final GridSubdivision subdivision in const <GridSubdivision>[
          GridSubdivision.quarter,
          GridSubdivision.eighth,
          GridSubdivision.sixteenth,
          GridSubdivision.thirtySecond,
          GridSubdivision.sixtyFourth,
        ])
          AppDropdownItem<GridSubdivision>(
            value: subdivision,
            label: subdivision.label,
          ),
      ];

  static List<AppDropdownItem<GridMode>> get gridModes =>
      const <AppDropdownItem<GridMode>>[
        AppDropdownItem<GridMode>(value: GridMode.straight, label: 'Straight'),
        AppDropdownItem<GridMode>(value: GridMode.triplet, label: 'Triplet'),
        AppDropdownItem<GridMode>(value: GridMode.dotted, label: 'Dotted'),
      ];

  static String? _describeTimeSignature(TimeSignature signature) {
    if (signature == TimeSignature.fourFour) return 'Common';
    if (signature == TimeSignature.threeFour) return 'Waltz';
    if (signature.isCompound) return 'Compound';
    return null;
  }
}
