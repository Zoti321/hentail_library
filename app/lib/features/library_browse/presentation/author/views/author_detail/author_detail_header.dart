import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/features/library_browse/presentation/author/view_models/author_detail_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/author/patterns/author_detail/author_detail_page_metrics.dart';
import 'package:hentai_library/features/library_browse/presentation/author/views/author_detail/author_detail_links.dart';
import 'package:hentai_library/features/library_browse/presentation/author/views/author_detail/author_image_view.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

const double _avatarSize = 96;
const double _avatarRingWidth = 8;

/// 横幅裁切偏上（人物面部多在上半部）。
const Alignment _bannerAlignment = Alignment(0, -0.4);

const List<String> _kAuthorImageExtensions = <String>[
  'jpg',
  'jpeg',
  'png',
  'webp',
];

enum _AuthorImageSlotPhase { idle, openingPicker, uploading }

/// 作者详情头部：全宽横幅 + 左对齐重叠头像、名称与链接；slot 点按上传、长按清除。
class AuthorDetailHeader extends ConsumerWidget {
  const AuthorDetailHeader({
    super.key,
    required this.detail,
    required this.contentMaxWidth,
    required this.horizontalInset,
    this.bannerTopInset = 0,
  });

  final AuthorDetail detail;
  final double contentMaxWidth;
  final double horizontalInset;
  final double bannerTopInset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme cs = theme.colorScheme;
    final Color canvas = labBrowseCanvasColor(cs);
    final AuthorImageRef image = detail.image;
    final double avatarOverlap = _avatarSize / 2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (bannerTopInset > 0) SizedBox(height: bannerTopInset),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final WindowSizeClass sizeClass = PageLayoutSpec.of(context).sizeClass;
            final double bannerHeight = authorDetailBannerHeight(
              width: constraints.maxWidth,
              sizeClass: sizeClass,
            );
            return Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                SizedBox(
                  height: bannerHeight,
                  width: double.infinity,
                  child: _AuthorImageSlot(
                    authorId: detail.id,
                    slot: AuthorImageSlot.background,
                    hasImage: image.hasUserImage(AuthorImageSlot.background),
                    alignment: _bannerAlignment,
                    empty: ColoredBox(color: cs.surfaceContainerHighest),
                  ),
                ),
                Positioned(
                  left: horizontalInset,
                  bottom: -avatarOverlap,
                  child: _AuthorAvatarRing(
                    ringColor: canvas,
                    child: SizedBox(
                      width: _avatarSize,
                      height: _avatarSize,
                      child: _AuthorImageSlot(
                        authorId: detail.id,
                        slot: AuthorImageSlot.avatar,
                        hasImage: image.hasUserImage(AuthorImageSlot.avatar),
                        clipOval: true,
                        empty: ColoredBox(
                          color: cs.surfaceContainerHighest,
                          child: Icon(
                            Symbols.person,
                            size: 40,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        SizedBox(height: avatarOverlap + theme.spacing.md),
        Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalInset,
            0,
            horizontalInset,
            theme.spacing.xl,
          ),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: contentMaxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _AuthorIdentityBlock(detail: detail),
                  SizedBox(height: theme.spacing.md),
                  AuthorDetailLinks(detail: detail),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AuthorImageSlot extends ConsumerStatefulWidget {
  const _AuthorImageSlot({
    required this.authorId,
    required this.slot,
    required this.hasImage,
    required this.empty,
    this.alignment = Alignment.center,
    this.clipOval = false,
  });

  final int authorId;
  final AuthorImageSlot slot;
  final bool hasImage;
  final Widget empty;
  final AlignmentGeometry alignment;
  final bool clipOval;

  @override
  ConsumerState<_AuthorImageSlot> createState() => _AuthorImageSlotState();
}

class _AuthorImageSlotState extends ConsumerState<_AuthorImageSlot> {
  _AuthorImageSlotPhase _phase = _AuthorImageSlotPhase.idle;

  @override
  Widget build(BuildContext context) {
    final M3EColorScheme cs = M3ETheme.of(context).colorScheme;
    final ShapeBorder? customBorder =
        widget.clipOval ? const CircleBorder() : null;
    final String? statusLabel = switch (_phase) {
      _AuthorImageSlotPhase.idle => null,
      _AuthorImageSlotPhase.openingPicker =>
        context.l10n.authorDetailOpeningFilePicker,
      _AuthorImageSlotPhase.uploading =>
        context.l10n.authorDetailUploadingImage,
    };

    Widget content = Stack(
      fit: StackFit.expand,
      children: <Widget>[
        widget.empty,
        if (widget.hasImage)
          AuthorImageView(
            authorId: widget.authorId,
            slot: widget.slot,
            alignment: widget.alignment,
          ),
        if (statusLabel != null)
          ColoredBox(
            color: cs.scrim.withValues(alpha: 0.45),
            child: Center(
              child: Semantics(
                liveRegion: true,
                label: statusLabel,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: cs.onInverseSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        statusLabel,
                        textAlign: TextAlign.center,
                        style: M3ETheme.of(context).typeScale.labelMedium
                            .copyWith(color: cs.onInverseSurface),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );

    if (widget.clipOval) {
      content = ClipOval(child: content);
    }

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: _phase == _AuthorImageSlotPhase.idle
            ? () => unawaited(_pickAndSet())
            : null,
        onLongPress: widget.hasImage && _phase == _AuthorImageSlotPhase.idle
            ? () => unawaited(_clear())
            : null,
        customBorder: customBorder,
        overlayColor: m3eStateLayerOverlay(cs.onSurface),
        child: content,
      ),
    );
  }

  Future<void> _pickAndSet() async {
    setState(() => _phase = _AuthorImageSlotPhase.openingPicker);
    await SchedulerBinding.instance.endOfFrame;
    if (!mounted) {
      return;
    }

    FilePickerResult? picked;
    try {
      picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: _kAuthorImageExtensions,
        withData: true,
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _phase = _AuthorImageSlotPhase.idle);
      showErrorSnackbar(context, error);
      return;
    }

    if (!mounted) {
      return;
    }
    if (picked == null || picked.files.isEmpty) {
      setState(() => _phase = _AuthorImageSlotPhase.idle);
      return;
    }

    final PlatformFile file = picked.files.single;
    final Uint8List? bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      setState(() => _phase = _AuthorImageSlotPhase.idle);
      showErrorSnackbar(context, context.l10n.authorDetailImageReadFailed);
      return;
    }

    setState(() => _phase = _AuthorImageSlotPhase.uploading);
    try {
      await ref
          .read(authorDetailCommandsProvider)
          .setImage(
            authorId: widget.authorId,
            slot: widget.slot,
            bytes: bytes,
          );
    } catch (error) {
      if (mounted) {
        showErrorSnackbar(context, error);
      }
    } finally {
      if (mounted) {
        setState(() => _phase = _AuthorImageSlotPhase.idle);
      }
    }
  }

  Future<void> _clear() async {
    try {
      await ref
          .read(authorDetailCommandsProvider)
          .clearImage(authorId: widget.authorId, slot: widget.slot);
    } catch (error) {
      if (mounted) {
        showErrorSnackbar(context, error);
      }
    }
  }
}

class _AuthorAvatarRing extends StatelessWidget {
  const _AuthorAvatarRing({required this.ringColor, required this.child});

  final Color ringColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: ringColor, width: _avatarRingWidth),
      ),
      child: ClipOval(child: child),
    );
  }
}

/// 显示名 + Verified badge；无 Author alias。编辑入口在页头。
class _AuthorIdentityBlock extends StatelessWidget {
  const _AuthorIdentityBlock({required this.detail});

  final AuthorDetail detail;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme cs = theme.colorScheme;
    final TextStyle nameStyle = theme.typeScale.headlineSmall.copyWith(
      fontWeight: FontWeight.w700,
      color: cs.onSurface,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        if (detail.verified) ...<Widget>[
          Tooltip(
            message: l10n.authorDetailVerified,
            child: Icon(
              Symbols.verified,
              size: 22,
              color: cs.primary,
              semanticLabel: l10n.authorDetailVerified,
            ),
          ),
          SizedBox(width: theme.spacing.xs),
        ],
        Expanded(
          child: Text(
            detail.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: nameStyle,
          ),
        ),
      ],
    );
  }
}
