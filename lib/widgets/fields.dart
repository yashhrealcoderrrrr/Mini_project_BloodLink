import 'package:flutter/material.dart';

import '../theme.dart';

InputDecoration blInput({String? hint, String? prefixText, bool counter = false}) {
  OutlineInputBorder b(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: 1.5),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: bodyText(size: 15, color: const Color(0xFFB5A8AB)),
    prefixText: prefixText,
    prefixStyle: bodyText(size: 16, weight: FontWeight.w700),
    counterText: counter ? null : '',
    filled: true,
    fillColor: BL.surface,
    isDense: false,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    enabledBorder: b(BL.line),
    focusedBorder: b(BL.blood),
    border: b(BL.line),
  );
}

/// Label above a control, optional hint below.
class Field extends StatelessWidget {
  const Field({super.key, this.label, required this.child, this.hint});

  final String? label;
  final Widget child;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) ...[
          Text(label!, style: bodyText(size: 13, weight: FontWeight.w700)),
          const SizedBox(height: 6),
        ],
        child,
        if (hint != null) ...[
          const SizedBox(height: 6),
          Text(hint!, style: bodyText(size: 12.5, color: BL.muted)),
        ],
      ],
    );
  }
}

class ErrText extends StatelessWidget {
  const ErrText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    if (text.isEmpty) return const SizedBox.shrink();
    return Text(text, style: bodyText(size: 13, weight: FontWeight.w600, color: BL.blood));
  }
}

/// A DropdownButton inside a rounded bordered container (stable across Flutter versions).
class BlDropdown<T> extends StatelessWidget {
  const BlDropdown({
    super.key,
    required this.value,
    required this.hint,
    required this.items,
    required this.onChanged,
  });

  final T? value;
  final String hint;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 50),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: BL.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: BL.line, width: 1.5),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          hint: Text(hint, style: bodyText(size: 15, color: const Color(0xFFB5A8AB))),
          items: items,
          onChanged: onChanged,
          dropdownColor: BL.surface,
          borderRadius: BorderRadius.circular(12),
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: BL.muted),
          style: bodyText(size: 15),
        ),
      ),
    );
  }
}
