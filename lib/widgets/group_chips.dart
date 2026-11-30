import 'package:flutter/material.dart';

import '../theme.dart';
import 'app_card.dart';

/// Grid of selectable chips. [labels] defaults to the values themselves.
class ChipGrid extends StatelessWidget {
  const ChipGrid({
    super.key,
    required this.values,
    this.labels,
    required this.selected,
    required this.onChanged,
    this.columns = 4,
    this.display = true,
  });

  final List<String> values;
  final List<String>? labels;
  final String? selected;
  final ValueChanged<String> onChanged;
  final int columns;

  /// true = display font 17 (blood groups), false = body font 14 (segments).
  final bool display;

  @override
  Widget build(BuildContext context) {
    return FlexGrid(
      columns: columns,
      children: [
        for (var i = 0; i < values.length; i++)
          _Chip(
            label: labels != null ? labels![i] : values[i],
            on: values[i] == selected,
            display: display,
            onTap: () => onChanged(values[i]),
          ),
      ],
    );
  }
}

/// The 8 blood group chips (4 columns).
class GroupChips extends StatelessWidget {
  const GroupChips({super.key, required this.groups, required this.value, required this.onChanged});

  final List<String> groups;
  final String? value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return ChipGrid(values: groups, selected: value, onChanged: onChanged);
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.display, required this.onTap});

  final String label;
  final bool on;
  final bool display;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: on ? BL.blood : BL.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(color: on ? BL.blood : BL.line, width: 1.5),
      ),
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: display
                ? displayText(size: 17, weight: FontWeight.w700, color: on ? Colors.white : BL.ink)
                : bodyText(size: 14, weight: FontWeight.w700, color: on ? Colors.white : BL.ink),
          ),
        ),
      ),
    );
  }
}
