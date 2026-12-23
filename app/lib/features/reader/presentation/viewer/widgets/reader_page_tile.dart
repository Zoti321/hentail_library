import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/features/reader/domain/reader_comic_ref.dart';
import 'package:hentai_library/features/reader/domain/reader_page_payload.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:hentai_library/shared/ui/widgets/element/image/app_comic_image.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/reader/presentation/providers/page_image_copy_providers.dart';
import 'package:hentai_library/features/reader/presentation/image/reader_image_cache.dart';
import 'package:hentai_library/features/reader/presentation/viewer/widgets/reader_image_filter_quality.dart';
import 'package:hentai_library/features/reader/presentation/viewer/widgets/reader_page_fade_in.dart';
import 'package:hentai_library/features/reader/presentation/view_models/reader_page_aspect_ratios.dart';
import 'package:hentai_library/features/reader/presentation/view_models/reader_prefetch_notifier.dart';
import 'package:hentai_library/features/reader/presentation/view_models/read_session_page_data.dart';
import 'package:hentai_library/features/reader/presentation/view_models/read_session_providers.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// 磁盘缓存被预取窗口驱逐后，同路径 ExtendedImage 失败态不会自动重挂载；限制重试次数。
const int _kReaderPageReloadMaxAttempts = 8;

class ReaderPageTile extends ConsumerStatefulWidget {
  const ReaderPageTile({
    super.key,
    required this.sessionKey,
    required this.imageData,
    required this.slotLogicalWidth,
    this.comic,
    this.enableCrossfade = false,
    this.alignment = Alignment.center,
    this.fit = BoxFit.contain,
  });

  final String sessionKey;
  final ReaderComicRef? comic;
  final ReaderPageImageData imageData;
  final double slotLogicalWidth;
  final bool enableCrossfade;
  final Alignment alignment;
  final BoxFit fit;

  @override
  ConsumerState<ReaderPageTile> createState() => _ReaderPageTileState();
}

class _ReaderPageTileState extends ConsumerState<ReaderPageTile> {
  bool _reloadScheduled = false;
  int _reloadNonce = 0;
  int _reloadAttempts = 0;

  int get _pageIndex => widget.imageData.archivePageIndex;

  @override
  void didUpdateWidget(ReaderPageTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.imageData;
    final current = widget.imageData;
    if (oldWidget.sessionKey != widget.sessionKey ||
        old.archivePageIndex != _pageIndex ||
        old.runtimeType != current.runtimeType ||
        (old is ReaderDirPageImageData &&
            current is ReaderDirPageImageData &&
            old.file.path != current.file.path)) {
      _reloadNonce++;
      _reloadScheduled = false;
      _reloadAttempts = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.imageData;
    return _ReaderContextMenuRegion(
      sessionKey: widget.sessionKey,
      archivePageIndex: _pageIndex,
      child: Builder(
        builder: (BuildContext context) => data is ReaderDirPageImageData
            ? _image(path: data.file.path)
            : _sessionImage(),
      ),
    );
  }

  Widget _sessionImage() {
    ref
        .read(readerPrefetchNotifierProvider.notifier)
        .notePageTouched(
          comicId: widget.sessionKey,
          pageOneBased: _pageIndex + 1,
        );
    final page = ref.watch(
      sessionReaderPageProvider(
        sessionKey: widget.sessionKey,
        pageIndex: _pageIndex,
      ),
    );
    // Unmount a failed ExtendedImage even when re-extraction returns the same path.
    return page.when(
      skipLoadingOnReload: false,
      skipLoadingOnRefresh: false,
      loading: () => _ReaderPageLoading(pageIndex: _pageIndex),
      error: (_, _) => _failure(autoRetry: true),
      data: (payload) => switch (payload) {
        ReaderPageFilePath(:final path)
            when widget.imageData is ReaderArchivePageImageData =>
          isUsableReaderCacheFile(path)
              ? _image(path: path)
              : _failure(path: path, autoRetry: true),
        ReaderPageFilePath() => _failure(),
        ReaderPageBytes(:final data) => _image(bytes: data),
      },
    );
  }

  Widget _image({String? path, Uint8List? bytes}) {
    final nonce = _reloadNonce;
    return ReaderPageFadeIn(
      enabled: widget.enableCrossfade,
      child: Align(
        alignment: widget.alignment,
        child: AppComicImage(
          key: ValueKey<int>(nonce),
          filePath: path,
          memoryBytes: bytes,
          fit: widget.fit,
          filterQuality: kReaderPageFilterQuality,
          useReaderImageCache: true,
          readerImageProviderBuilder: buildReaderImageProvider,
          loadingPlaceholder: _ReaderPageLoading(pageIndex: _pageIndex),
          errorPlaceholder: Builder(
            builder: (BuildContext context) =>
                _failure(path: path, autoRetry: path != null),
          ),
          onImageSize: (size) => _rememberImageSize(size, nonce),
        ),
      ),
    );
  }

  Widget _failure({String? path, bool autoRetry = false}) {
    if (_reloadScheduled) return _ReaderPageLoading(pageIndex: _pageIndex);
    final nonce = _reloadNonce;
    if (autoRetry &&
        widget.imageData is ReaderArchivePageImageData &&
        _reloadAttempts < _kReaderPageReloadMaxAttempts) {
      _reloadScheduled = true;
      _reloadAttempts++;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && nonce == _reloadNonce) unawaited(_reload(path));
      });
      return _ReaderPageLoading(pageIndex: _pageIndex);
    }
    return ColoredBox(
      color: context.reader.readerPlaceholderSurface,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Symbols.broken_image, color: context.reader.readerTextMuted),
              SizedBox(height: context.tokens.spacing.sm),
              Semantics(
                liveRegion: true,
                child: Text(
                  context.l10n.readerPageLoadFailed(_pageIndex + 1),
                  style: TextStyle(color: context.reader.readerTextMuted),
                ),
              ),
              SizedBox(height: context.tokens.spacing.md),
              M3EButton(
                style: M3EButtonStyle.filled,
                onPressed: () => _retryPage(path, nonce),
                label: Text(context.l10n.readerRetryPage),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _rememberImageSize(Size size, int nonce) {
    if (!mounted || nonce != _reloadNonce) return;
    ref
        .read(readerPageAspectRatiosProvider.notifier)
        .remember(
          comicId: widget.sessionKey,
          pageIndexZeroBased: _pageIndex,
          width: size.width,
          height: size.height,
        );
  }

  void _retryPage(String? path, int nonce) {
    if (nonce != _reloadNonce || _reloadScheduled) return;
    // A manual retry makes one attempt, even after a decode failure.
    _reloadAttempts = _kReaderPageReloadMaxAttempts;
    _reloadScheduled = true;
    unawaited(_reload(path));
  }

  Future<void> _reload(String? path) async {
    final nonce = _reloadNonce;
    if (path != null) await forgetReaderCachedFile(path);
    if (!mounted || nonce != _reloadNonce) return;
    setState(() {
      _reloadNonce++;
      _reloadScheduled = false;
    });
    if (widget.imageData is! ReaderDirPageImageData) {
      ref.invalidate(
        sessionReaderPageProvider(
          sessionKey: widget.sessionKey,
          pageIndex: _pageIndex,
        ),
      );
    }
  }
}

/// 页图右键 / 长按菜单（复制图片）。
class _ReaderContextMenuRegion extends ConsumerWidget {
  const _ReaderContextMenuRegion({
    required this.sessionKey,
    required this.archivePageIndex,
    required this.child,
  });

  final String sessionKey;
  final int archivePageIndex;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: (TapUpDetails details) =>
          _showContextMenu(context, ref, details.globalPosition),
      onLongPressStart: (LongPressStartDetails details) =>
          _showContextMenu(context, ref, details.globalPosition),
      child: child,
    );
  }

  void _showContextMenu(BuildContext context, WidgetRef ref, Offset position) {
    unawaited(
      showPointerContextMenu<void>(
        context: context,
        globalPosition: position,
        children: <M3EMenuNode>[
          M3EMenuEntry(
            label: context.l10n.readerCopyPageImage,
            leading: const Icon(Symbols.content_copy),
            onPressed: () => unawaited(_copyPageImage(context, ref)),
          ),
        ],
      ),
    );
  }

  Future<void> _copyPageImage(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(copyPageImageUseCaseProvider)
          .execute(sessionKey: sessionKey, archivePageIndex: archivePageIndex);
      if (context.mounted) {
        showSuccessSnackbar(context, context.l10n.readerCopyPageImageSuccess);
      }
    } on Object catch (error) {
      if (context.mounted) {
        showErrorSnackbar(context, error);
      }
    }
  }
}

class _ReaderPageLoading extends StatelessWidget {
  const _ReaderPageLoading({required this.pageIndex});
  final int pageIndex;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.reader.readerPlaceholderSurface,
    child: Center(
      child: CircularProgressIndicator(
        semanticsLabel: context.l10n.readerPageLoading(pageIndex + 1),
        color: context.reader.readerTextMuted,
      ),
    ),
  );
}
