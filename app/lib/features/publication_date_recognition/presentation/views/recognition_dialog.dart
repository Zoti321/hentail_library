import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';

import '../../application/recognition_review.dart';
import '../../domain/recognition.dart';
import '../providers/recognition_gateway_provider.dart';

Future<T?> _showScopedDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final scope = OverlayRouteScopeSnapshot.capture(context);
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (_) => OverlayRouteScope(
      scope: scope,
      child: Builder(builder: builder),
    ),
  );
}

Future<void> openComicPublicationDateRecognition(
  BuildContext context,
  WidgetRef ref,
  String comicId,
) async {
  final scope = await ref
      .read(publicationRecognitionGatewayProvider)
      .scopeForComic(comicId);
  if (!context.mounted) return;
  await openPublicationDateRecognition(
    context: context,
    ref: ref,
    libraryId: scope.libraryId,
    comicIds: [comicId],
    supported: scope.supported,
  );
}

Future<void> openPublicationDateRecognition({
  required BuildContext context,
  required WidgetRef ref,
  required String libraryId,
  List<String>? comicIds,
  bool supported = true,
}) async {
  if (!supported) {
    await _showScopedDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.publicationRecognitionTitle),
        content: Text(context.l10n.publicationRecognitionUnsupported),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.commonClose),
          ),
        ],
      ),
    );
    return;
  }
  final gateway = ref.read(publicationRecognitionGatewayProvider);
  await _showScopedDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PublicationDateRecognitionDialog(
      gateway: gateway,
      libraryId: libraryId,
      comicIds: comicIds,
    ),
  );
}

class PublicationDateRecognitionDialog extends StatefulWidget {
  const PublicationDateRecognitionDialog({
    super.key,
    required this.gateway,
    required this.libraryId,
    this.comicIds,
  });
  final PublicationRecognitionGateway gateway;
  final String libraryId;
  final List<String>? comicIds;
  @override
  State<PublicationDateRecognitionDialog> createState() =>
      _RecognitionDialogState();
}

class _RecognitionDialogState extends State<PublicationDateRecognitionDialog> {
  final _pages = TextEditingController(text: '10');
  final _selected = <String>{};
  bool _confirm = true, _ready = false, _busy = false, _running = false;
  bool _preparing = false;
  String? _error;
  int? _downloaded, _downloadTotal;
  List<RecognitionReport> _reports = [];
  RecognitionReport? _report;
  @override
  void initState() {
    super.initState();
    unawaited(_perform(_load));
  }

  @override
  void dispose() {
    if (_preparing) _cancelPreparation();
    final report = _report;
    if (_running && report != null) {
      // Route removal must release the native OCR waiter even when it bypasses
      // the close button. Completed entries remain in the persistent report.
      unawaited(widget.gateway.cancel(report.id).catchError((Object _) {}));
    }
    _pages.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final reports = await widget.gateway.reports();
    bool ready = false;
    String? readinessError;
    try {
      ready = await widget.gateway.ready();
    } catch (error) {
      readinessError = error.toString();
    }
    if (mounted) {
      setState(() {
        _ready = ready;
        _error = readinessError;
        _reports = reports
            .where((r) => r.libraryId == widget.libraryId)
            .toList();
      });
    }
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _run(RecognitionReport report) async {
    setState(() {
      _running = true;
      _report = report;
      _selected.clear();
    });
    try {
      await for (final updated in widget.gateway.run(report)) {
        if (mounted) setState(() => _report = updated);
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
    await _load();
  }

  Future<void> _prepare() => _perform(() async {
    setState(() {
      _preparing = true;
      _downloaded = 0;
      _downloadTotal = null;
    });
    try {
      final Object gateway = widget.gateway;
      if (gateway is PublicationModelPreparation) {
        await gateway.prepareWithProgress((received, total) {
          if (mounted) {
            setState(() {
              _downloaded = received;
              _downloadTotal = total;
            });
          }
        });
      } else {
        await widget.gateway.prepare();
      }
      await _load();
    } finally {
      if (mounted) {
        setState(() {
          _preparing = false;
          _downloaded = null;
          _downloadTotal = null;
        });
      }
    }
  });

  bool get _canCancelPreparation {
    final Object gateway = widget.gateway;
    return gateway is PublicationModelPreparationCancellation;
  }

  void _cancelPreparation() {
    final Object gateway = widget.gateway;
    if (gateway is PublicationModelPreparationCancellation) {
      gateway.cancelPreparation();
    }
  }

  Future<void> _start() => _perform(() async {
    final report = await widget.gateway.start(
      libraryId: widget.libraryId,
      comicIds: widget.comicIds,
      trailingPages: int.parse(_pages.text),
      requireConfirmation: _confirm,
    );
    if (mounted) {
      setState(() => _confirm = true);
    }
    if (mounted) await _run(report);
  });
  Future<void> _cancel() async {
    final report = _report;
    if (report == null) return;
    try {
      await widget.gateway.cancel(report.id);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _review(List<RecognitionReview> decisions) => _perform(() async {
    final report = _report;
    if (report == null || decisions.isEmpty) return;
    try {
      final updated = await widget.gateway.review(report, decisions);
      if (mounted) {
        setState(() {
          _report = updated;
          _selected.clear();
        });
      }
    } finally {
      final updated = await widget.gateway.refresh(report.id);
      if (mounted) setState(() => _report = updated);
    }
  });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final report = _report;
    final entries = report?.latestEntries ?? <RecognitionEntry>[];
    final counts = <String, int>{};
    for (final entry in entries) {
      counts.update(entry.outcome, (count) => count + 1, ifAbsent: () => 1);
    }
    return PopScope(
      canPop: !_busy,
      child: Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960, maxHeight: 760),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.publicationRecognitionTitle,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    AppTooltip(
                      message: l.commonClose,
                      excludeFromSemantics: true,
                      child: Semantics(
                        label: l.commonClose,
                        child: IconButton(
                          onPressed: _busy
                              ? null
                              : () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_busy)
                  LinearProgressIndicator(
                    value:
                        _preparing &&
                            _downloadTotal != null &&
                            _downloadTotal! > 0
                        ? ((_downloaded ?? 0) / _downloadTotal!).clamp(0.0, 1.0)
                        : null,
                    semanticsLabel: _preparing
                        ? l.publicationRecognitionPrepare
                        : l.publicationRecognitionStart,
                  ),
                if (_error case final String error)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: SelectableText(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                Expanded(
                  child: ListView(
                    children: [
                      Text(
                        widget.comicIds == null
                            ? l.publicationRecognitionWholeLibrary
                            : l.publicationRecognitionSelected(
                                widget.comicIds!.toSet().length,
                              ),
                      ),
                      const SizedBox(height: 12),
                      if (!_ready) ...[
                        Text(l.publicationRecognitionModelNeeded),
                        if (_downloaded != null && _downloadTotal != null)
                          Text(
                            l.publicationRecognitionDownloading(
                              (_downloaded! / 1048576).toStringAsFixed(1),
                              (_downloadTotal! / 1048576).toStringAsFixed(1),
                            ),
                          ),
                        FilledButton(
                          onPressed: _busy ? null : _prepare,
                          child: Text(l.publicationRecognitionPrepare),
                        ),
                        if (_preparing && _canCancelPreparation)
                          TextButton(
                            onPressed: _cancelPreparation,
                            child: Text(l.commonCancel),
                          ),
                      ] else
                        Text(l.publicationRecognitionReady),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _pages,
                              enabled: !_busy,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: l.publicationRecognitionPages,
                                errorText:
                                    validRecognitionPageCount(_pages.text)
                                    ? null
                                    : l.publicationRecognitionPositive,
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          const SizedBox(width: 12),
                          FilledButton(
                            onPressed:
                                _busy ||
                                    !_ready ||
                                    !validRecognitionPageCount(_pages.text)
                                ? null
                                : _start,
                            child: Text(l.publicationRecognitionStart),
                          ),
                        ],
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _confirm,
                        onChanged: _busy
                            ? null
                            : (value) =>
                                  setState(() => _confirm = value ?? true),
                        title: Text(
                          l.publicationRecognitionRequireConfirmation,
                        ),
                        subtitle: Text(l.publicationRecognitionSkipExplanation),
                      ),
                      if (_reports.isNotEmpty)
                        DropdownButtonFormField<String>(
                          key: ValueKey(_reports.map((r) => r.id).join()),
                          decoration: InputDecoration(
                            labelText: l.publicationRecognitionReports,
                          ),
                          initialValue: _reports.any((r) => r.id == report?.id)
                              ? report?.id
                              : null,
                          items: [
                            for (var i = 0; i < _reports.length; i++)
                              DropdownMenuItem(
                                value: _reports[i].id,
                                child: Text(
                                  l.publicationRecognitionReportNumber(
                                    i + 1,
                                    _state(l, _reports[i].state),
                                  ),
                                ),
                              ),
                          ],
                          onChanged: _busy
                              ? null
                              : (id) => _perform(() async {
                                  final loaded = await widget.gateway.refresh(
                                    id!,
                                  );
                                  if (mounted) {
                                    setState(() {
                                      _report = loaded;
                                      _selected.clear();
                                    });
                                  }
                                }),
                        ),
                      if (report != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _state(l, report.state),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          l.publicationRecognitionProgress(
                            entries
                                .where((e) => e.execution != 'Pending')
                                .length,
                            entries.length,
                          ),
                        ),
                        if (report.processedPages case final int pages)
                          Text(l.publicationRecognitionProcessedPages(pages)),
                        Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            for (final count in counts.entries)
                              Text('${_outcome(l, count.key)}: ${count.value}'),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            if (_running)
                              TextButton(
                                onPressed: _cancel,
                                child: Text(l.commonCancel),
                              ),
                            if (!_running)
                              TextButton(
                                onPressed: _busy || !_ready
                                    ? null
                                    : () => _perform(() async {
                                        final ids = entries
                                            .where((e) => e.needsRetry)
                                            .map((e) => e.comicId)
                                            .toList();
                                        if (ids.isNotEmpty) {
                                          await _run(
                                            await widget.gateway.retry(
                                              report.id,
                                              ids,
                                            ),
                                          );
                                        }
                                      }),
                                child: Text(l.publicationRecognitionRetry),
                              ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => setState(
                                      () => _selected.addAll(
                                        entries
                                            .where((e) => e.safeToAccept)
                                            .map((e) => e.comicId),
                                      ),
                                    ),
                              child: Text(l.publicationRecognitionSelectSafe),
                            ),
                            FilledButton(
                              onPressed: _busy || _selected.isEmpty
                                  ? null
                                  : () => _review(
                                      safeRecognitionReviews(report, _selected),
                                    ),
                              child: Text(
                                l.publicationRecognitionAcceptSelected,
                              ),
                            ),
                          ],
                        ),
                        for (final entry in entries)
                          Builder(
                            builder: (context) => _entryTile(report, entry),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _entryTile(RecognitionReport report, RecognitionEntry entry) {
    final l = context.l10n;
    return ExpansionTile(
      key: ValueKey('${report.id}-${entry.comicId}-${entry.attempt}'),
      title: Text(entry.path.split(RegExp(r'[/\\]')).last),
      subtitle: Text(
        '${_outcome(l, entry.outcome)} · ${entry.oldDate ?? l.publicationRecognitionEmpty}${entry.locked ? ' · ${l.publicationRecognitionLocked}' : ''}',
      ),
      leading: entry.safeToAccept
          ? Checkbox(
              value: _selected.contains(entry.comicId),
              onChanged: _busy
                  ? null
                  : (value) => setState(() {
                      if (value ?? false) {
                        _selected.add(entry.comicId);
                      } else {
                        _selected.remove(entry.comicId);
                      }
                    }),
            )
          : null,
      children: [
        if (entry.extraction == 'CandidatesFound' &&
            entry.outcome != 'ReviewNeeded')
          ListTile(title: Text(l.publicationRecognitionDateFound)),
        if (![
          'Applied',
          'Consistent',
          'Rejected',
          'Unfinished',
        ].contains(entry.outcome))
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: _busy ? null : () => _showReview(entry),
                child: Text(l.publicationRecognitionReview),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _review([
                        RecognitionReview(entry: entry, reject: true),
                      ]),
                child: Text(l.publicationRecognitionReject),
              ),
            ],
          ),
        if (entry.unresolvedReason != null)
          ListTile(
            title: Text(switch (entry.unresolvedReason) {
              'No supported date evidence' => l.publicationRecognitionNotFound,
              'Conflicting first-publication dates' =>
                l.publicationRecognitionConflict,
              _ => l.publicationRecognitionUnresolvedExplanation,
            }),
          ),
        if (entry.reviewedDate case final String date)
          ListTile(
            title: Text(l.publicationRecognitionReviewedDate),
            subtitle: SelectableText(date),
          ),
        ListTile(
          title: Text(l.publicationRecognitionExecution),
          subtitle: Text(switch (entry.execution) {
            'Complete' => l.publicationRecognitionScanComplete,
            'Partial' => l.publicationRecognitionScanPartial,
            'Failed' => l.publicationRecognitionScanFailed,
            _ => l.publicationRecognitionUnfinished,
          }),
        ),
        if (entry.autoApplyBlockers.isNotEmpty &&
            !['Applied', 'Rejected'].contains(entry.outcome))
          ExpansionTile(
            title: Text(l.publicationRecognitionAutoBlocked),
            children: [
              for (final reason in entry.autoApplyBlockers)
                ListTile(title: Text(_blocker(l, reason))),
            ],
          ),
        for (final candidate in entry.distinctCandidates)
          ListTile(
            title: Text(candidate.date ?? l.publicationRecognitionIncomplete),
            subtitle: SelectableText(candidate.text),
          ),
        for (final error in entry.errors) SelectableText(error),
        if (entry.warnings.isNotEmpty)
          ExpansionTile(
            title: Text(l.publicationRecognitionWarnings),
            children: [
              for (final warning in entry.warnings)
                ListTile(
                  title: Text(l.publicationRecognitionPage(warning.page + 1)),
                  subtitle: SelectableText(warning.detail),
                ),
            ],
          ),
        for (final evidence in entry.evidence)
          ListTile(
            title: Text(l.publicationRecognitionPage(evidence.page + 1)),
            subtitle: SelectableText(evidence.text),
            trailing: AppTooltip(
              message: l.publicationRecognitionEvidence,
              excludeFromSemantics: true,
              child: Semantics(
                label: l.publicationRecognitionEvidence,
                child: IconButton(
                  onPressed: _busy
                      ? null
                      : () => _showEvidence(report, entry, evidence),
                  icon: const Icon(Icons.image_search),
                ),
              ),
            ),
          ),
        for (final old in report.entries.where(
          (e) => e.comicId == entry.comicId && e.attempt != entry.attempt,
        ))
          ExpansionTile(
            title: Text(
              l.publicationRecognitionAttempt(
                old.attempt,
                _outcome(l, old.outcome),
              ),
            ),
            children: [
              for (final evidence in old.evidence)
                ListTile(
                  subtitle: SelectableText(evidence.text),
                  trailing: AppTooltip(
                    message: l.publicationRecognitionEvidence,
                    excludeFromSemantics: true,
                    child: Semantics(
                      label: l.publicationRecognitionEvidence,
                      child: IconButton(
                        onPressed: _busy
                            ? null
                            : () => _showEvidence(report, old, evidence),
                        icon: const Icon(Icons.image_search),
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _showReview(RecognitionEntry entry) async {
    final l = context.l10n;
    String correction = '';
    int? candidate = entry.safeToAccept ? entry.safeCandidate : null;
    bool overwrite = false;
    final choice = await _showScopedDialog<RecognitionReview>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(l.publicationRecognitionReview),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${l.publicationRecognitionExisting}: ${entry.oldDate ?? l.publicationRecognitionEmpty}',
                ),
                DropdownButtonFormField<int>(
                  initialValue: candidate,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: l.publicationRecognitionCandidate,
                  ),
                  items: [
                    for (final value in entry.distinctCandidates)
                      if (value.date != null)
                        DropdownMenuItem(
                          value: value.index,
                          child: Text(value.date!),
                        ),
                  ],
                  onChanged: (value) => update(() => candidate = value),
                ),
                TextField(
                  decoration: InputDecoration(
                    labelText: l.publicationRecognitionCorrect,
                    hintText: 'yyyy-MM-dd',
                  ),
                  onChanged: (value) => update(() => correction = value),
                ),
                if (entry.needsOverwrite)
                  CheckboxListTile(
                    value: overwrite,
                    onChanged: (value) =>
                        update(() => overwrite = value ?? false),
                    title: Text(l.publicationRecognitionOverwrite),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l.commonCancel),
            ),
            FilledButton(
              onPressed:
                  (!entry.needsOverwrite || overwrite) &&
                      (correction.isNotEmpty
                          ? validRecognitionCorrection(correction)
                          : candidate != null)
                  ? () => Navigator.of(context).pop(
                      RecognitionReview(
                        entry: entry,
                        candidate: candidate,
                        correctedDate: correction.isEmpty ? null : correction,
                        overwrite: overwrite,
                      ),
                    )
                  : null,
              child: Text(l.commonConfirm),
            ),
          ],
        ),
      ),
    );
    if (choice != null && mounted) await _review([choice]);
  }

  Future<void> _showEvidence(
    RecognitionReport report,
    RecognitionEntry entry,
    RecognitionEvidence evidence,
  ) async {
    final future = widget.gateway.evidence(report.id, entry, evidence.page);
    await _showScopedDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.publicationRecognitionPage(evidence.page + 1)),
        content: SizedBox(
          width: 750,
          height: 550,
          child: FutureBuilder<Uint8List>(
            future: future,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return SelectableText(
                  '${context.l10n.publicationRecognitionSourceUnavailable}\n${snapshot.error}',
                );
              }
              final bytes = snapshot.data;
              if (bytes == null) {
                return const Center(child: CircularProgressIndicator());
              }
              return Column(
                children: [
                  Expanded(
                    child: _EvidenceImage(bytes: bytes, evidence: evidence),
                  ),
                  if (evidence.regions.isEmpty)
                    Text(context.l10n.publicationRecognitionNoRegions),
                  SelectableText(evidence.text, maxLines: 4),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.commonClose),
          ),
        ],
      ),
    );
  }
}

String _state(AppLocalizations l, String state) => switch (state) {
  'Running' => l.publicationRecognitionRunning,
  'Pending' => l.publicationRecognitionPending,
  'Cancelled' => l.publicationRecognitionCancelled,
  'Interrupted' => l.publicationRecognitionInterrupted,
  'Complete' => l.publicationRecognitionComplete,
  _ => l.publicationRecognitionFailed,
};
String _blocker(AppLocalizations l, String reason) => switch (reason) {
  'MissingCompleteFirstPublicationDate' => l.publicationRecognitionFirstUnclear,
  'QualityWarnings' => l.publicationRecognitionQualityBlock,
  'ExecutionErrors' => l.publicationRecognitionSourceBlock,
  'ExistingDate' => l.publicationRecognitionExistingBlock,
  'FieldLocked' => l.publicationRecognitionLockedBlock,
  _ => l.publicationRecognitionUnfinishedBlock,
};
String _outcome(AppLocalizations l, String outcome) => switch (outcome) {
  'Applied' => l.publicationRecognitionApplied,
  'Consistent' => l.publicationRecognitionConsistent,
  'Conflict' => l.publicationRecognitionConflict,
  'Unresolved' => l.publicationRecognitionUnresolved,
  'NotFound' => l.publicationRecognitionNotFound,
  'Failed' => l.publicationRecognitionFailed,
  'Stale' => l.publicationRecognitionStale,
  'Rejected' => l.publicationRecognitionRejected,
  'ReviewNeeded' => l.publicationRecognitionDateFound,
  _ => l.publicationRecognitionUnfinished,
};

class _EvidenceImage extends StatefulWidget {
  const _EvidenceImage({required this.bytes, required this.evidence});
  final Uint8List bytes;
  final RecognitionEvidence evidence;
  @override
  State<_EvidenceImage> createState() => _EvidenceImageState();
}

class _EvidenceImageState extends State<_EvidenceImage> {
  late final Future<ui.Image> _image = _decode();
  Future<ui.Image> _decode() async {
    final codec = await ui.instantiateImageCodec(widget.bytes);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  Future<void> _disposeImage() async {
    try {
      (await _image).dispose();
    } on Object {
      // A failed decode has no native image to release.
    }
  }

  @override
  void dispose() {
    unawaited(_disposeImage());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ui.Image>(
    future: _image,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Text(context.l10n.publicationRecognitionSourceUnavailable);
      }
      final image = snapshot.data;
      if (image == null) {
        return const Center(child: CircularProgressIndicator());
      }
      return InteractiveViewer(
        child: AspectRatio(
          aspectRatio: image.width / image.height,
          child: CustomPaint(
            foregroundPainter: _EvidenceRegions(
              widget.evidence,
              image.width,
              image.height,
              Theme.of(context).colorScheme.primary,
            ),
            child: Image.memory(widget.bytes, fit: BoxFit.fill),
          ),
        ),
      );
    },
  );
}

class _EvidenceRegions extends CustomPainter {
  const _EvidenceRegions(this.evidence, this.width, this.height, this.color);
  final RecognitionEvidence evidence;
  final int width, height;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final r in evidence.regions) {
      canvas.drawRect(
        Rect.fromLTRB(
          r.left / width * size.width,
          r.top / height * size.height,
          r.right / width * size.width,
          r.bottom / height * size.height,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _EvidenceRegions oldDelegate) =>
      oldDelegate.evidence != evidence ||
      oldDelegate.width != width ||
      oldDelegate.height != height ||
      oldDelegate.color != color;
}
