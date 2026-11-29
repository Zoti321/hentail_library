import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/application/image_set_ingest_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_ingest.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_library_gates.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_ingest_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/application/errors/error_message.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';

/// Archive → Image set ingest flow (ADR-0079 §16–20): start → run → report → complete → delete source.
class ImageSetIngestSheet extends ConsumerStatefulWidget {
  const ImageSetIngestSheet({super.key, required this.libraryId});

  final String libraryId;

  @override
  ConsumerState<ImageSetIngestSheet> createState() =>
      _ImageSetIngestSheetState();
}

class _ImageSetIngestSheetState extends ConsumerState<ImageSetIngestSheet> {
  List<String>? _archives;
  List<ImageSet> _sets = const <ImageSet>[];
  String? _archive;
  String? _targetId;
  ImageSetIngestSession? _session;
  ImageSetIngestReport? _report;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  ImageSetIngestUseCase get _useCase =>
      ImageSetIngestUseCase(ref.read(imageSetIngestPortProvider));

  Future<void> _load() async {
    try {
      final List<String> archives = await ref
          .read(imageSetIngestPortProvider)
          .listSourceArchives(libraryId: widget.libraryId);
      final List<ImageSet> sets = await ref.read(imageSetListQueryProvider)(
        widget.libraryId,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _archives = archives;
        _sets = sets;
      });
    } on Object catch (error) {
      if (mounted) {
        _showError(error);
      }
    }
  }

  void _showError(Object error) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(appErrorMessage(error))));
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      await action();
    } on Object catch (error) {
      if (mounted) {
        _showError(error);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _start() => _perform(() async {
    final ImageSetIngestSession session = await _useCase.start(
      libraryId: widget.libraryId,
      sourceRelativePath: _archive!,
      targetImageSetId: _targetId!,
    );
    if (mounted) {
      setState(() => _session = session);
    }
  });

  Future<void> _run() => _perform(() async {
    final ImageSetIngestReport report = await _useCase.run(_session!);
    if (mounted) {
      setState(() => _report = report);
    }
  });

  Future<void> _complete() => _perform(() async {
    final ImageSetIngestSession session = await _useCase.complete(_session!);
    if (mounted) {
      setState(() => _session = session);
    }
  });

  Future<void> _retire() => _perform(() async {
    final AppLocalizations l10n = context.l10n;
    final bool confirmed = await showConfirmDialog(
      context,
      title: l10n.ingestRetireConfirmTitle,
      content: Text(l10n.ingestRetireConfirmBody(_session!.sourceRelativePath)),
      confirmLabel: l10n.ingestRetireSource,
      destructive: true,
    );
    if (!confirmed || !mounted) {
      return;
    }
    final ImageSetIngestSession session = await _useCase.retireSource(
      _session!,
      confirmed: true,
    );
    if (mounted) {
      setState(() => _session = session);
    }
  });

  String _outcomeLabel(AppLocalizations l10n, String outcome) =>
      switch (outcome) {
        'extracted' => l10n.ingestOutcomeExtracted,
        'already_present' => l10n.ingestOutcomeAlreadyPresent,
        'skipped_collision' => l10n.ingestOutcomeSkippedCollision,
        'skipped_non_image' => l10n.ingestOutcomeSkippedNonImage,
        'blocked_by_trash' => l10n.ingestOutcomeBlockedByTrash,
        _ => outcome,
      };

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final List<String>? archives = _archives;
    final ImageSetIngestSession? session = _session;
    final ImageSetLibraryGates? gates = ref
        .watch(imageSetLibraryGatesProvider(widget.libraryId))
        .asData
        ?.value;
    final bool mutationOn = gates?.resourceMutation == true;
    final bool started = session != null;
    final bool completed = session?.isCompleted ?? false;
    final bool retired = session?.sourceRetired ?? false;

    return SizedBox(
      width: 480,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(l10n.ingestTitle, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          if (archives == null)
            const Center(child: CircularProgressIndicator())
          else if (archives.isEmpty)
            Text(l10n.ingestNoArchives)
          else ...<Widget>[
            DropdownButtonFormField<String>(
              initialValue: _archive,
              decoration: InputDecoration(labelText: l10n.ingestPickArchive),
              items: <DropdownMenuItem<String>>[
                for (final String path in archives)
                  DropdownMenuItem<String>(value: path, child: Text(path)),
              ],
              onChanged: started
                  ? null
                  : (String? value) => setState(() => _archive = value),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _targetId,
              decoration: InputDecoration(labelText: l10n.ingestPickTarget),
              items: <DropdownMenuItem<String>>[
                for (final ImageSet set in _sets)
                  DropdownMenuItem<String>(
                    value: set.imageSetId,
                    child: Text(set.name),
                  ),
              ],
              onChanged: started
                  ? null
                  : (String? value) => setState(() => _targetId = value),
            ),
            if (!mutationOn && !started) ...<Widget>[
              const SizedBox(height: 12),
              Text(l10n.ingestMutationRequired),
            ],
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton(
                onPressed:
                    mutationOn &&
                        !started &&
                        _archive != null &&
                        _targetId != null &&
                        !_busy
                    ? _start
                    : null,
                child: Text(l10n.ingestStart),
              ),
              OutlinedButton(
                onPressed: started && _report == null && !_busy ? _run : null,
                child: Text(l10n.ingestRun),
              ),
              OutlinedButton(
                onPressed: _report != null && !completed && !_busy
                    ? _complete
                    : null,
                child: Text(l10n.ingestComplete),
              ),
              OutlinedButton(
                onPressed: completed && !retired && !_busy ? _retire : null,
                child: Text(l10n.ingestRetireSource),
              ),
            ],
          ),
          if (completed) ...<Widget>[
            const SizedBox(height: 8),
            Text(retired ? l10n.ingestRetiredBadge : l10n.ingestCompletedBadge),
          ],
          const SizedBox(height: 16),
          if (_report == null)
            Text(l10n.ingestReportEmpty)
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (final ImageSetIngestReportLine line in _report!.lines)
                    ListTile(
                      dense: true,
                      title: Text(line.name),
                      trailing: Text(_outcomeLabel(l10n, line.outcome)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
