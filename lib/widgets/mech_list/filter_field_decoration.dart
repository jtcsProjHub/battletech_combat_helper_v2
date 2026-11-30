// File: lib/widgets/mech_list/filter_field_decoration.dart
// The text field and dropdown look shared by the mech list's filters.

import 'package:flutter/material.dart';

import '../../app_theme.dart';

/// An orange outline when [isDefault]: the value matches the lance default.
InputDecoration filterFieldDecoration(String label, {bool isDefault = false}) =>
    InputDecoration(
      labelText: label,
      isDense: true,
      filled: true,
      fillColor: AppColors.panelRaised,
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(2)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(2)),
        borderSide: BorderSide(
          color: isDefault ? AppColors.accent : AppColors.borderStrong,
        ),
      ),
    );
