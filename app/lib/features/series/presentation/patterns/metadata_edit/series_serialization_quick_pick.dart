import 'package:flutter/material.dart';
import 'package:hentai_library/features/series/domain/value_objects/serialization_status.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// 系列连载状态单选 chip；再点已选项清除为 [SerializationStatus.unknown]。
class SeriesSerializationQuickPick extends StatelessWidget {
  const SeriesSerializationQuickPick({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final SerializationStatus value;
  final ValueChanged<SerializationStatus> onChanged;
  final bool enabled;

  static const List<SerializationStatus> _selectable = <SerializationStatus>[
    SerializationStatus.ongoing,
    SerializationStatus.ended,
    SerializationStatus.hiatus,
  ];

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3ESpacing spacing = M3ETheme.of(context).spacing;

    return Wrap(
      spacing: spacing.sm,
      runSpacing: spacing.sm,
      children: _selectable.map((SerializationStatus status) {
        final bool isSelected = status == value;
        return M3EChip(
          label: _label(l10n, status),
          type: M3EChipType.filter,
          selected: isSelected,
          leading: isSelected ? const Icon(Symbols.check) : null,
          onPressed: enabled
              ? () => onChanged(
                  isSelected ? SerializationStatus.unknown : status,
                )
              : null,
        );
      }).toList(),
    );
  }

  static String _label(AppLocalizations l10n, SerializationStatus status) {
    return switch (status) {
      SerializationStatus.ongoing => l10n.serializationStatusOngoing,
      SerializationStatus.ended => l10n.serializationStatusEnded,
      SerializationStatus.hiatus => l10n.serializationStatusHiatus,
      SerializationStatus.unknown => l10n.serializationStatusUnknown,
    };
  }
}
