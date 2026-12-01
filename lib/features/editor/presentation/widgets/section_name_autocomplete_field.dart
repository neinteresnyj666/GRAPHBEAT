import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const List<String> sectionNameSuggestions = <String>[
  'Intro',
  'Verse',
  'Pre-Chorus',
  'Chorus',
  'Post-Chorus',
  'Bridge',
  'Breakdown',
  'Break',
  'Drop',
  'Dance Break',
  'Solo',
  'Outro',
  'Tag',
  'Ending',
];

/// A section-name field with inline completion and selectable suggestions.
///
/// The completion suffix remains selected so typing can replace it. Backspace
/// is deliberately allowed to remove that suffix without immediately
/// completing it again, which also lets the user erase the typed prefix.
class SectionNameAutocompleteField extends StatefulWidget {
  const SectionNameAutocompleteField({
    super.key,
    required this.controller,
    required this.decoration,
    this.autofocus = false,
    this.maxLength = 32,
    this.validator,
    this.onChanged,
    this.onFieldSubmitted,
  });

  final TextEditingController controller;
  final InputDecoration decoration;
  final bool autofocus;
  final int maxLength;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;

  @override
  State<SectionNameAutocompleteField> createState() =>
      _SectionNameAutocompleteFieldState();
}

class _SectionNameAutocompleteFieldState
    extends State<SectionNameAutocompleteField> {
  String? _completionPrefix;
  int _selectedSuggestionIndex = 0;
  bool _suppressCompletionForDeletion = false;

  List<String> get _suggestions {
    final String prefix = _completionPrefix?.trim().toLowerCase() ?? '';
    if (prefix.isEmpty) return const <String>[];
    return sectionNameSuggestions
        .where((name) => name.toLowerCase().startsWith(prefix))
        .toList(growable: false);
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.tab &&
        _suggestions.length > 1) {
      _suppressCompletionForDeletion = false;
      _cycleSuggestion();
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      _suppressCompletionForDeletion =
          event.logicalKey == LogicalKeyboardKey.backspace ||
          event.logicalKey == LogicalKeyboardKey.delete;
    }
    return KeyEventResult.ignored;
  }

  void _onChanged(String value) {
    final String prefix = value.trimLeft();
    final List<String> matches = sectionNameSuggestions
        .where((name) => name.toLowerCase().startsWith(prefix.toLowerCase()))
        .toList(growable: false);
    final bool suppressCompletion = _suppressCompletionForDeletion;
    _suppressCompletionForDeletion = false;

    setState(() {
      _completionPrefix = matches.isEmpty ? null : prefix;
      _selectedSuggestionIndex = 0;
    });
    widget.onChanged?.call(value);
    if (suppressCompletion || prefix.isEmpty || matches.isEmpty) return;

    final String completion = matches.first;
    if (prefix.length < completion.length) {
      widget.controller.value = TextEditingValue(
        text: completion,
        selection: TextSelection(
          baseOffset: prefix.length,
          extentOffset: completion.length,
        ),
      );
    }
  }

  void _selectSuggestion(String suggestion) {
    widget.controller.value = TextEditingValue(
      text: suggestion,
      selection: TextSelection.collapsed(offset: suggestion.length),
    );
    setState(() => _completionPrefix = null);
  }

  void _cycleSuggestion() {
    final List<String> suggestions = _suggestions;
    if (suggestions.length < 2) return;
    final int nextIndex = (_selectedSuggestionIndex + 1) % suggestions.length;
    final String suggestion = suggestions[nextIndex];
    final int prefixLength = _completionPrefix?.length ?? 0;
    final int selectionStart = prefixLength < suggestion.length
        ? prefixLength
        : suggestion.length;

    widget.controller.value = TextEditingValue(
      text: suggestion,
      selection: TextSelection(
        baseOffset: selectionStart,
        extentOffset: suggestion.length,
      ),
    );
    setState(() => _selectedSuggestionIndex = nextIndex);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Focus(
        onKeyEvent: _handleKeyEvent,
        child: TextFormField(
          controller: widget.controller,
          autofocus: widget.autofocus,
          maxLength: widget.maxLength,
          decoration: widget.decoration,
          validator: widget.validator,
          onChanged: _onChanged,
          onFieldSubmitted: widget.onFieldSubmitted,
        ),
      ),
      SizedBox(
        height: 40,
        child: _suggestions.isEmpty
            ? null
            : Transform.translate(
                offset: const Offset(0, -16),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final String suggestion in _suggestions) ...[
                          if (suggestion != _suggestions.first)
                            const SizedBox(width: 6),
                          ActionChip(
                            label: Text(suggestion),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _selectSuggestion(suggestion),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
      ),
    ],
  );
}
