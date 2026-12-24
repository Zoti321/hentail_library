import 'package:eromi/features/comic/domain/comic_reading_status.dart';
import 'package:eromi/features/comic/presentation/l10n/comic_reading_status_l10n.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:flutter/material.dart';

/// A controlled field: selecting a choice is always an explicit reader action.
class ComicReadingStatusSelector extends StatelessWidget {
  const ComicReadingStatusSelector({
    super.key,
    required this.status,
    required this.onChanged,
    this.enabled = true,
  });

  final ComicReadingStatus? status;
  final ValueChanged<ComicReadingStatus?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.comicReadingStatus,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final choice in ComicReadingStatus.values)
              ChoiceChip(
                label: Text(l10n.comicReadingStatusLabel(choice)),
                selected: status == choice,
                onSelected: enabled
                    ? (_) => onChanged(status == choice ? null : choice)
                    : null,
              ),
            if (status != null)
              TextButton(
                onPressed: enabled ? () => onChanged(null) : null,
                child: Text(l10n.comicReadingStatusClear),
              ),
          ],
        ),
      ],
    );
  }
}
