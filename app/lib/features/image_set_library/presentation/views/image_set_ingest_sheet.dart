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
  const ImageSetIngestSheet({
    super.key,
    required this.libraryId,
    this.initialSession,
    this.initialReport,
    this.initialRunning = false,
  });

  final String libraryId;

  /// Lab / tests: 打开时即处于某会话（跳过选择步骤）。
  final ImageSetIngestSession? initialSession;
  final ImageSetIngestReport? initialReport;
  final bool initialRunning;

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
  List<ImageSetIngestSession> _open = const <ImageSetIngestSession>[];
  bool _busy = false;
  bool _running = false;
  bool _cancelling = false;

  @override
  void initState() {
    super.initState();
    _session = widget.initialSession;
    _report = widget.initialReport;
    _running = widget.initialRunning;
    _busy = widget.initialRunning;
    final ImageSetIngestSession? session = _session;
    if (session != null) {
      _archive = session.sourceRelativePath;
      _targetId = session.targetImageSetId;
    }
    unawaited(_load());
  }

  Future<void> _load() async {
    // Capture ports before awaits so we never touch WidgetRef after unmount.
    final ImageSetIngestPort port = ref.read(imageSetIngestPortProvider);
    final Future<List<ImageSet>> Function(String libraryId) listSets = ref.read(
      imageSetListQueryProvider,
    );
    try {
      final List<String> archives = await port.listSourceArchives(
        libraryId: widget.libraryId,
      );
      final List<ImageSet> sets = await listSets(widget.libraryId);
      final List<ImageSetIngestSession> open = await port.listOpenSessions(
        libraryId: widget.libraryId,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _archives = archives;
        _sets = sets;
        _open = open;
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

  Future<void> _perform(
    Future<void> Function(ImageSetIngestUseCase useCase) action,
  ) async {
    if (_busy) {
      return;
    }
    final ImageSetIngestUseCase useCase = ref.read(
      imageSetIngestUseCaseProvider,
    );
    setState(() => _busy = true);
    try {
      await action(useCase);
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

  Future<void> _start() => _perform((ImageSetIngestUseCase useCase) async {
    final ImageSetIngestSession session = await useCase.start(
      libraryId: widget.libraryId,
      sourceRelativePath: _archive!,
      targetImageSetId: _targetId!,
    );
    if (mounted) {
      setState(() => _session = session);
    }
  });

  void _resume(ImageSetIngestSession session) {
    setState(() {
      _archives = <String>{...?_archives, session.sourceRelativePath}.toList();
      _archive = session.sourceRelativePath;
      _targetId = session.targetImageSetId;
      _session = session;
      _report = null;
    });
  }

  String _setName(String imageSetId) {
    for (final ImageSet set in _sets) {
      if (set.imageSetId == imageSetId) {
        return set.name;
      }
    }
    return imageSetId;
  }

  bool _isTargetInCatalog(String? imageSetId) {
    if (imageSetId == null) {
      return false;
    }
    return _sets.any((ImageSet set) => set.imageSetId == imageSetId);
  }

  /// Visible catalog excludes set-trash (ADR-0072); missing target ⇒ trashed / unrestorable for ingest UI (ADR-0079 §12).
  bool get _targetTrashed {
    if (_archives == null) {
      return false;
    }
    final String? id = _targetId;
    return id != null && !_isTargetInCatalog(id);
  }

  /// ADR-0079 §18：图集目录内的压缩包默认该图集；库根压缩包必须手选目标。
  String? _defaultTargetFor(String? archivePath) {
    if (archivePath == null) {
      return null;
    }
    for (final ImageSet set in _sets) {
      if (set.isRoot || set.relativePath.isEmpty) {
        continue;
      }
      if (archivePath.startsWith('${set.relativePath}/')) {
        return set.imageSetId;
      }
    }
    return null;
  }

  void _selectArchive(String? value) {
    setState(() {
      _archive = value;
      _targetId = _defaultTargetFor(value);
    });
  }

  Future<void> _run() => _perform((ImageSetIngestUseCase useCase) async {
    setState(() => _running = true);
    try {
      final ImageSetIngestReport report = await useCase.run(_session!);
      if (mounted) {
        setState(() => _report = report);
      }
    } finally {
      if (mounted) {
        setState(() {
          _running = false;
          _cancelling = false;
        });
      }
    }
  });

  Future<void> _cancel() async {
    final ImageSetIngestUseCase useCase = ref.read(
      imageSetIngestUseCaseProvider,
    );
    setState(() => _cancelling = true);
    try {
      await useCase.cancel(_session!);
    } on Object catch (error) {
      if (mounted) {
        setState(() => _cancelling = false);
        _showError(error);
      }
    }
  }

  Future<void> _complete() =>
      _perform((ImageSetIngestUseCase useCase) async {
        final ImageSetIngestSession session = await useCase.complete(
          _session!,
        );
        if (mounted) {
          setState(() => _session = session);
        }
      });

  Future<void> _retire() => _perform((ImageSetIngestUseCase useCase) async {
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
    final ImageSetIngestSession session = await useCase.retireSource(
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
        'cancelled' => l10n.ingestOutcomeCancelled,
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
    final bool targetTrashed = _targetTrashed;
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
          if (!started && archives != null) ...<Widget>[
            Text(
              l10n.ingestOpenSessionsTitle,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (_open.isEmpty)
              Text(l10n.ingestOpenSessionsEmpty)
            else
              for (final ImageSetIngestSession pending in _open)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(pending.sourceRelativePath),
                  subtitle: Text(_setName(pending.targetImageSetId)),
                  trailing: TextButton(
                    onPressed: _busy ? null : () => _resume(pending),
                    child: Text(l10n.ingestResume),
                  ),
                ),
            const SizedBox(height: 16),
          ],
          if (archives == null)
            const Center(child: CircularProgressIndicator())
          else if (archives.isEmpty)
            Text(l10n.ingestNoArchives)
          else ...<Widget>[
            DropdownButtonFormField<String>(
              key: ValueKey<String>('archive-${_session?.sessionId}'),
              initialValue: archives.contains(_archive) ? _archive : null,
              decoration: InputDecoration(labelText: l10n.ingestPickArchive),
              items: <DropdownMenuItem<String>>[
                for (final String path in archives)
                  DropdownMenuItem<String>(value: path, child: Text(path)),
              ],
              onChanged: started ? null : _selectArchive,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey<String>('target-${_session?.sessionId}-$_targetId'),
              initialValue: _isTargetInCatalog(_targetId) ? _targetId : null,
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
            if (targetTrashed) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                l10n.ingestTargetTrashed,
                key: const Key('ingestTargetTrashed'),
              ),
            ] else if (!mutationOn && !started) ...<Widget>[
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
                        !targetTrashed &&
                        !started &&
                        _archive != null &&
                        _targetId != null &&
                        !_busy
                    ? _start
                    : null,
                child: Text(l10n.ingestStart),
              ),
              OutlinedButton(
                onPressed:
                    started && !targetTrashed && _report == null && !_busy
                    ? _run
                    : null,
                child: Text(l10n.ingestRun),
              ),
              if (_running)
                OutlinedButton(
                  onPressed: _cancelling ? null : _cancel,
                  child: Text(l10n.ingestCancel),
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
          if (_running) ...<Widget>[
            const SizedBox(height: 12),
            const LinearProgressIndicator(key: Key('ingestProgress')),
            const SizedBox(height: 8),
            Text(l10n.ingestRunning),
          ],
          if (_cancelling) ...<Widget>[
            const SizedBox(height: 8),
            Text(l10n.ingestCancelling),
          ],
          const SizedBox(height: 16),
          if (_report?.lines.any(
                (ImageSetIngestReportLine l) => l.outcome == 'cancelled',
              ) ??
              false) ...<Widget>[
            Text(
              l10n.ingestCancelledNotice(
                _report!.lines
                    .where(
                      (ImageSetIngestReportLine l) => l.outcome == 'extracted',
                    )
                    .length,
              ),
            ),
            const SizedBox(height: 8),
          ],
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
