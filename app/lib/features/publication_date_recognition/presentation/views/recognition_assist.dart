import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';

import '../../domain/recognition.dart';
import '../../application/recognition_review.dart';

import 'package:hentai_library/design-system/design_system.dart';

import '../providers/recognition_gateway_provider.dart';

/// Contextual assistance for a metadata draft. Selection never writes metadata.
class PublicationDateRecognitionAssist extends ConsumerStatefulWidget {
  const PublicationDateRecognitionAssist({
    super.key,
    required this.comicId,
    required this.onDateSelected,
  });
  final String comicId;
  final ValueChanged<DateTime> onDateSelected;
  @override
  ConsumerState<PublicationDateRecognitionAssist> createState() =>
      _AssistState();
}

class _AssistState extends ConsumerState<PublicationDateRecognitionAssist> {
  final _pages = TextEditingController(text: '10');
  PublicationRecognitionGateway? _gateway;
  RecognitionReport? _report;
  bool _expanded = false,
      _busy = false,
      _ready = false,
      _preparing = false,
      _cancelled = false;
  String? _error;
  int? _downloaded, _downloadTotal;
  bool _supported = true;
  Future<Uint8List>? _evidence;

  @override
  void dispose() {
    _cancel();
    _pages.dispose();
    super.dispose();
  }

  void _cancel() {
    _cancelled = true;
    final gateway = _gateway;
    if (_preparing && gateway is PublicationModelPreparationCancellation) {
      (gateway as PublicationModelPreparationCancellation).cancelPreparation();
    }
    final report = _report;
    if (_busy && !_preparing && gateway != null && report != null) {
      unawaited(
        gateway.cancel(report.id).catchError((Object error) {
          if (mounted) setState(() => _error = error.toString());
        }),
      );
    }
  }

  Future<void> _perform(
    Future<void> Function(PublicationRecognitionGateway) action,
  ) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _cancelled = false;
    });
    try {
      final PublicationRecognitionGateway gateway =
          _gateway ??
          ref.read<PublicationRecognitionGateway>(
            publicationRecognitionGatewayProvider,
          );
      _gateway = gateway;
      await action(gateway);
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _preparing = false;
        });
      }
    }
  }

  Future<void> _open() async {
    setState(() => _expanded = !_expanded);
    if (!_expanded) return;
    await _perform((gateway) async {
      final scope = await gateway.scopeForComic(widget.comicId);
      if (!mounted || _cancelled) return;
      setState(() {
        _supported = scope.supported;
        if (!_supported) _ready = false;
      });
      if (!scope.supported) {
        throw StateError(context.l10n.publicationRecognitionUnsupported);
      }
      final ready = await gateway.ready();
      if (mounted) setState(() => _ready = ready);
    });
  }

  Future<void> _start() => _perform((gateway) async {
    _report = null;
    _evidence = null;
    final scope = await gateway.scopeForComic(widget.comicId);
    if (!mounted || _cancelled) return;
    if (!scope.supported) {
      throw StateError(context.l10n.publicationRecognitionUnsupported);
    }
    final task = await gateway.start(
      libraryId: scope.libraryId,
      comicIds: [widget.comicId],
      trailingPages: int.parse(_pages.text),
      requireConfirmation: true,
    );
    _report = task;
    _evidence = null;
    if (!mounted || _cancelled) {
      await gateway.cancel(task.id);
      return;
    }
    await for (final report in gateway.run(task)) {
      if (mounted) setState(() => _report = report);
    }
  });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final validPages = validRecognitionPageCount(_pages.text);
    final spacing = M3ETheme.of(context).spacing;
    final entry = _report?.latestEntries.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        M3EButton(
          onPressed: _busy ? null : _open,
          style: M3EButtonStyle.tonal,
          label: Text(l.publicationRecognitionAssist),
        ),
        if (_expanded)
          ContentSection(
            title: l.publicationRecognitionAssist,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l.publicationRecognitionDraftOnly),
                SizedBox(height: spacing.sm),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (_busy) const LinearProgressIndicator(),
                if (_preparing && _downloaded != null && _downloadTotal != null)
                  Text(
                    l.publicationRecognitionDownloading(
                      (_downloaded! / 1048576).toStringAsFixed(1),
                      (_downloadTotal! / 1048576).toStringAsFixed(1),
                    ),
                  ),
                if (!_ready && _supported)
                  M3EButton(
                    onPressed: _busy
                        ? null
                        : () => _perform((gateway) async {
                            _preparing = true;
                            _downloaded = null;
                            _downloadTotal = null;
                            if (gateway is PublicationModelPreparation) {
                              await (gateway as PublicationModelPreparation)
                                  .prepareWithProgress((received, total) {
                                    if (mounted) {
                                      setState(() {
                                        _downloaded = received;
                                        _downloadTotal = total;
                                      });
                                    }
                                  });
                            } else {
                              await gateway.prepare();
                            }
                            if (!mounted || _cancelled) return;
                            final ready = await gateway.ready();
                            if (mounted) setState(() => _ready = ready);
                          }),
                    style: M3EButtonStyle.tonal,
                    label: Text(l.publicationRecognitionPrepare),
                  ),
                OutlinedTextField(
                  label: l.publicationRecognitionPages,
                  controller: _pages,
                  enabled: !_busy,
                  keyboardType: TextInputType.number,
                  errorText: validPages
                      ? null
                      : l.publicationRecognitionPositive,
                  onChanged: (_) => setState(() {}),
                ),
                Wrap(
                  spacing: spacing.sm,
                  runSpacing: spacing.sm,
                  children: [
                    M3EButton(
                      onPressed: !_supported || !_ready || _busy || !validPages
                          ? null
                          : _start,
                      style: M3EButtonStyle.tonal,
                      label: Text(l.publicationRecognitionStart),
                    ),
                    if (_busy)
                      M3EButton(
                        onPressed: _cancel,
                        style: M3EButtonStyle.text,
                        label: Text(l.commonCancel),
                      ),
                  ],
                ),
                if (entry != null && !_busy) ...[
                  if (entry.candidates.isEmpty)
                    Text(
                      entry.needsRetry
                          ? l.publicationRecognitionFailed
                          : l.publicationRecognitionNotFound,
                    ),
                  if (entry.candidates.isNotEmpty &&
                      entry.autoApplyBlockers.contains(
                        'MissingCompleteFirstPublicationDate',
                      ))
                    Text(l.publicationRecognitionFirstUnclear),
                  for (final warning in entry.warnings) Text(warning.detail),
                  for (final error in entry.errors) Text(error),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final candidate in entry.distinctCandidates)
                            if (candidate.date case final String date)
                              Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: spacing.sm,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(switch (candidate.status) {
                                      'FirstPublication' =>
                                        l.publicationRecognitionFirstCandidate,
                                      'Excluded' =>
                                        l.publicationRecognitionExcludedCandidate,
                                      _ =>
                                        l.publicationRecognitionUncertainCandidate,
                                    }),
                                    Text(
                                      date,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                    Text(
                                      candidate.text,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    M3EButton(
                                      onPressed:
                                          validRecognitionCorrection(date)
                                          ? () => widget.onDateSelected(
                                              DateTime.parse(date),
                                            )
                                          : null,
                                      style: M3EButtonStyle.text,
                                      label: Text(
                                        l.publicationRecognitionUseDate,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
                  for (final candidate in entry.distinctCandidates)
                    if (candidate.date == null)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: spacing.sm),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l.publicationRecognitionIncomplete),
                            Text(candidate.text),
                          ],
                        ),
                      ),
                  ExpansionTile(
                    title: Text(l.publicationRecognitionEvidence),
                    children: [
                      Wrap(
                        children: [
                          for (final evidence in entry.evidence)
                            M3EButton(
                              onPressed: () => setState(
                                () => _evidence = _gateway!.evidence(
                                  _report!.id,
                                  entry,
                                  evidence.page,
                                ),
                              ),
                              style: M3EButtonStyle.text,
                              label: Text(
                                l.publicationRecognitionPage(evidence.page + 1),
                              ),
                            ),
                        ],
                      ),
                      if (_evidence case final future?)
                        FutureBuilder<Uint8List>(
                          key: ObjectKey(future),
                          future: future,
                          builder: (context, snapshot) {
                            if (snapshot.hasError) {
                              return Text(
                                l.publicationRecognitionSourceUnavailable,
                              );
                            }
                            if (snapshot.data case final bytes?) {
                              return SizedBox(
                                height: 180,
                                child: InteractiveViewer(
                                  maxScale: 8,
                                  child: Image.memory(
                                    bytes,
                                    height: 180,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) => Text(
                                      l.publicationRecognitionSourceUnavailable,
                                    ),
                                  ),
                                ),
                              );
                            }
                            return const LinearProgressIndicator();
                          },
                        ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 180),
                        child: SingleChildScrollView(
                          child: SelectableText(
                            entry.evidence
                                .map(
                                  (e) =>
                                      '${l.publicationRecognitionPage(e.page + 1)}\n${e.text}',
                                )
                                .join('\n\n'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
