import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_page_facade_notifier.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';

/// Shared by the panel and the no-results suggestions. Keep failures next to
/// the original action, including on a full-screen sheet.
class LibraryFilterResetActions extends ConsumerStatefulWidget {
  const LibraryFilterResetActions.panel({super.key, required this.canClear})
    : keyword = null;
  const LibraryFilterResetActions.suggestion({
    super.key,
    required String this.keyword,
  }) : canClear = true;

  final bool canClear;
  final String? keyword;

  @override
  ConsumerState<LibraryFilterResetActions> createState() =>
      _LibraryFilterResetActionsState();
}

class _LibraryFilterResetActionsState
    extends ConsumerState<LibraryFilterResetActions> {
  bool _saving = false;
  bool _failed = false;

  Future<void> _save({bool resetAll = false}) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    final facade = ref.read(libraryPageFacadeProvider.notifier);
    try {
      if (resetAll) {
        await facade.resetFilters();
      } else {
        await facade.clearFilters();
      }
    } catch (_) {
      _failed = true;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final keyword = widget.keyword;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: keyword == null
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        if (keyword != null)
          ActionChip(
            label: Text(
              keyword.isEmpty
                  ? l10n.libraryClearFilters
                  : l10n.libraryClearFiltersKeepKeyword,
            ),
            onPressed: _saving ? null : _save,
          )
        else
          Wrap(
            children: [
              if (widget.canClear)
                TextButton(
                  onPressed: _saving ? null : _save,
                  child: Text(l10n.libraryClearFilters),
                ),
              TextButton(
                onPressed: _saving ? null : () => _save(resetAll: true),
                child: Text(l10n.libraryResetAllFilters),
              ),
            ],
          ),
        if (_failed)
          Semantics(
            liveRegion: true,
            child: Text(
              l10n.libraryFilterSaveFailed,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }
}
