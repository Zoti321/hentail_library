import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/shared/domain/clipboard_image_port.dart';
import 'package:eromi/shared/presentation/providers/image_clipboard_providers.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/shared/ui/models/comic_cover_source.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Copies the decoded cover supplied by its owner, without opening a Reader.
/// A null source leaves placeholder, loading and retry gestures untouched.
class CoverImageCopyMenu extends ConsumerStatefulWidget {
  const CoverImageCopyMenu({
    super.key,
    required this.source,
    required this.child,
  });

  final ComicCoverSource? source;
  final Widget child;

  @override
  ConsumerState<CoverImageCopyMenu> createState() => _CoverImageCopyMenuState();
}

class _CoverImageCopyMenuState extends ConsumerState<CoverImageCopyMenu> {
  int _revision = 0;
  bool _menuOpen = false;

  @override
  void didUpdateWidget(CoverImageCopyMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!(oldWidget.source?.hasSameImageAs(widget.source) ??
        widget.source == null)) {
      _revision++;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.source == null) return widget.child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: _onSecondaryTapUp,
      onLongPressStart: _onLongPressStart,
      child: widget.child,
    );
  }

  void _onSecondaryTapUp(TapUpDetails details) {
    unawaited(_showMenu(details.globalPosition));
  }

  void _onLongPressStart(LongPressStartDetails details) {
    unawaited(_showMenu(details.globalPosition));
  }

  Future<void> _showMenu(Offset position) async {
    final source = widget.source;
    if (_menuOpen || source == null) return;
    _menuOpen = true;
    final int revision = _revision;
    final Uint8List? memory = source.memoryBytes;
    final ComicCoverSource snapshot = memory == null
        ? source
        : ComicCoverSource.bytes(Uint8List.fromList(memory));
    try {
      await showPointerContextMenu<void>(
        context: context,
        globalPosition: position,
        children: <M3EMenuNode>[
          M3EMenuEntry(
            label: context.l10n.imageCopy,
            leading: const Icon(Symbols.content_copy),
            onPressed: _copyAction(snapshot, revision),
          ),
        ],
      );
    } finally {
      _menuOpen = false;
    }
  }

  VoidCallback _copyAction(ComicCoverSource source, int revision) {
    bool selected = false;
    return () {
      if (selected) return;
      selected = true;
      unawaited(_copy(source, revision));
    };
  }

  bool _isCurrent(int revision) =>
      mounted &&
      revision == _revision &&
      widget.source != null &&
      (ModalRoute.of(context)?.isCurrent ?? true);

  Future<void> _copy(ComicCoverSource source, int revision) async {
    if (!_isCurrent(revision)) return;
    final encoder = ref.read(imagePngEncoderProvider);
    final clipboard = ref.read(clipboardImagePortProvider);
    try {
      final Uint8List? memory = source.memoryBytes;
      final Uint8List bytes = memory == null
          ? await File(source.filePath!).readAsBytes()
          : Uint8List.fromList(memory);
      if (!_isCurrent(revision)) return;
      final Uint8List png = await encoder(bytes);
      if (!_isCurrent(revision)) return;
      await clipboard.writePng(png);
      if (mounted && _isCurrent(revision)) {
        showSuccessSnackbar(context, context.l10n.imageCopySuccess);
      }
    } on ImageClipboardUnsupported {
      if (mounted && _isCurrent(revision)) {
        showAppSnackbar(
          context,
          message: context.l10n.imageClipboardUnsupported,
        );
      }
    } on Object {
      if (mounted && _isCurrent(revision)) {
        showAppSnackbar(context, message: context.l10n.imageCopyFailed);
      }
    }
  }
}
