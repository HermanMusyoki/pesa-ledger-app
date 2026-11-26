import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/money.dart';
import '../domain/validation.dart';

/// A KSh amount input that validates without using floating point.
class MoneyField extends StatelessWidget {
  const MoneyField({
    super.key,
    required this.controller,
    required this.label,
    this.icon,
    this.allowZero = false,
    this.required = true,
    this.helperText,
    this.onChanged,
    this.autofocus = false,
    this.large = false,
  });

  final TextEditingController controller;
  final String label;
  final IconData? icon;
  final bool allowZero;
  final bool required;
  final String? helperText;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      textInputAction: TextInputAction.next,
      style: large ? Theme.of(context).textTheme.headlineSmall : null,
      decoration: InputDecoration(
        labelText: label,
        prefixText: 'KSh ',
        prefixIcon: icon == null ? null : Icon(icon),
        helperText: helperText,
      ),
      onChanged: onChanged,
      validator: (value) {
        final v = value?.trim() ?? '';
        if (v.isEmpty) return required ? 'Enter ${label.toLowerCase()}' : null;
        return validateAmount(
          parseKshToMinor(v),
          label: label,
          allowZero: allowZero,
        );
      },
    );
  }
}

/// A whole-number quantity input.
class QuantityField extends StatelessWidget {
  const QuantityField({
    super.key,
    required this.controller,
    this.label = 'Quantity',
    this.onChanged,
    this.helperText,
  });

  final TextEditingController controller;
  final String label;
  final ValueChanged<String>? onChanged;
  final String? helperText;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(labelText: label, helperText: helperText),
      onChanged: onChanged,
      validator: (v) => validateQuantity(int.tryParse(v?.trim() ?? '')),
    );
  }
}
