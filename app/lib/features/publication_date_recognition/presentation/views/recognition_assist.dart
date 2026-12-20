import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/design-system/design_system.dart';

import '../providers/recognition_assist_session.dart';

/// One action prepares recognition and returns date choices for the current draft.
class PublicationDateRecognitionAssist extends ConsumerStatefulWidget {
  const PublicationDateRecognitionAssist({
    super.key,
    required this.comicId,
    required this.draftDate,
    required this.onDateSelected,
  });
  final String comicId;
  final String draftDate;
  final ValueChanged<DateTime> onDateSelected;
  @override
  ConsumerState<PublicationDateRecognitionAssist> createState() =>
      _AssistState();
}

class _AssistState extends ConsumerState<PublicationDateRecognitionAssist> {
  String? _selectedDate;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(recognitionAssistSessionProvider(widget.comicId));
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final l = context.l10n;
        final message = switch (session.outcome) {
          'unsupported' => l.publicationRecognitionUnsupported,
          'failed' => l.comicDetailLoadFailedRetry,
          'empty' => l.publicationRecognitionNotFound,
          _ => null,
        };
        final spacing = M3ETheme.of(context).spacing;
        final selected =
            _selectedDate != null &&
            _selectedDate == widget.draftDate &&
            session.dates.contains(_selectedDate);
        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            M3EButton(
              onPressed: session.busy ? null : session.recognize,
              style: M3EButtonStyle.text,
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (session.busy) ...[
                    SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Theme.of(context).colorScheme.primary,
                        semanticsLabel: l.shellLoading,
                      ),
                    ),
                    SizedBox(width: spacing.sm),
                  ],
                  Flexible(
                    child: Text(
                      session.busy
                          ? l.shellLoading
                          : session.outcome != null
                          ? l.publicationRecognitionRecognizeAgain
                          : l.publicationRecognitionAssist,
                    ),
                  ),
                ],
              ),
            ),
            if (!session.busy && !selected)
              Wrap(
                spacing: spacing.sm,
                runSpacing: spacing.sm,
                children: [
                  for (final date in session.dates)
                    M3EButton(
                      onPressed: () {
                        widget.onDateSelected(DateTime.parse(date));
                        setState(() => _selectedDate = date);
                      },
                      style: M3EButtonStyle.tonal,
                      label: Text(date),
                    ),
                ],
              ),
            if (!session.busy && (selected || message != null))
              Semantics(
                liveRegion: true,
                child: Text(
                  selected
                      ? '${l.publicationRecognitionDraftAdded} · $_selectedDate'
                      : message!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        );
        if (LabMotion.reduceMotionOf(context)) return content;
        return AnimatedSize(
          duration: LabMotion.durationMedium,
          curve: LabMotion.curveEmphasized,
          alignment: Alignment.topLeft,
          child: content,
        );
      },
    );
  }
}
