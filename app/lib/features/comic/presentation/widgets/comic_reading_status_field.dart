import 'package:eromi/features/comic/domain/comic_reading_status.dart';
import 'package:eromi/features/comic/presentation/providers/comic_reading_status_providers.dart';
import 'package:eromi/features/comic/presentation/widgets/comic_reading_status_selector.dart';
import 'package:eromi/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ComicReadingStatusField extends ConsumerStatefulWidget {
  const ComicReadingStatusField({super.key, required this.comicId});
  final String comicId;

  @override
  ConsumerState<ComicReadingStatusField> createState() =>
      _ComicReadingStatusFieldState();
}

class _ComicReadingStatusFieldState
    extends ConsumerState<ComicReadingStatusField> {
  bool _saving = false;

  Future<void> _save(ComicReadingStatus? status) async {
    if (_saving) return;
    setState(() => _saving = true);
    final comicId = widget.comicId;
    try {
      await ref
          .read(comicReadingStatusRepositoryProvider)
          .setStatus(comicId, status);
      if (!mounted) return;
      ref.invalidate(comicReadingStatusProvider(comicId));
    } catch (error) {
      if (mounted) showErrorSnackbar(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(comicReadingStatusProvider(widget.comicId));
    return value.when(
      data: (status) => ComicReadingStatusSelector(
        status: status,
        onChanged: _save,
        enabled: !_saving,
      ),
      loading: () => const LinearProgressIndicator(),
      error: (error, stack) => TextButton.icon(
        onPressed: () =>
            ref.invalidate(comicReadingStatusProvider(widget.comicId)),
        icon: const Icon(Icons.refresh),
        label: Text(
          '${context.l10n.comicReadingStatus}: ${context.l10n.commonRetry}',
        ),
      ),
    );
  }
}
