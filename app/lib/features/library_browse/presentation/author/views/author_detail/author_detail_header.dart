import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/features/library_browse/presentation/author/actions/author_edit_presenters.dart';
import 'package:hentai_library/features/library_browse/presentation/author/view_models/author_detail_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/author/views/author_detail/author_detail_links.dart';
import 'package:hentai_library/features/library_browse/presentation/author/views/author_detail/author_image_view.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

const double _bannerHeight = 152;
const double _avatarSize = 96;
const double _avatarRingWidth = 4;

/// 横幅裁切偏上（人物面部多在上半部）。
const Alignment _bannerAlignment = Alignment(0, -0.4);

const List<String> _kAuthorImageExtensions = <String>['jpg', 'jpeg', 'png', 'webp'];

/// 作者详情头部：横幅 + 重叠头像、名称与链接；slot 点按上传、长按清除。
class AuthorDetailHeader extends ConsumerWidget {
  const AuthorDetailHeader({super.key, required this.detail});

  final AuthorDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme cs = theme.colorScheme;
    final AuthorImageRef image = detail.image;
    final double avatarOverlap = _avatarSize / 2;

    return TonalSurface(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              SizedBox(
                height: _bannerHeight,
                width: double.infinity,
                child: _AuthorImageSlot(
                  authorId: detail.id,
                  slot: AuthorImageSlot.background,
                  hasImage: image.hasUserImage(AuthorImageSlot.background),
                  alignment: _bannerAlignment,
                  empty: ColoredBox(
                    color: cs.surfaceContainerHighest,
                    child: Icon(
                      Symbols.add_photo_alternate,
                      size: 32,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: theme.spacing.xl,
                bottom: -avatarOverlap,
                child: _AuthorAvatarRing(
                  ringColor: cs.surfaceContainerLow,
                  child: SizedBox(
                    width: _avatarSize,
                    height: _avatarSize,
                    child: _AuthorImageSlot(
                      authorId: detail.id,
                      slot: AuthorImageSlot.avatar,
                      hasImage: image.hasUserImage(AuthorImageSlot.avatar),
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
          ),
          SizedBox(height: avatarOverlap + theme.spacing.md),
          Padding(
            padding: EdgeInsets.fromLTRB(
              theme.spacing.xl,
              0,
              theme.spacing.xl,
              theme.spacing.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _AuthorNameRow(detail: detail),
                SizedBox(height: theme.spacing.sm),
                AuthorDetailLinks(detail: detail),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AuthorImageSlot extends ConsumerWidget {
  const _AuthorImageSlot({
    required this.authorId,
    required this.slot,
    required this.hasImage,
    required this.empty,
    this.alignment = Alignment.center,
  });

  final int authorId;
  final AuthorImageSlot slot;
  final bool hasImage;
  final Widget empty;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => unawaited(_pickAndSet(context, ref)),
      onLongPress: hasImage
          ? () => unawaited(_clear(context, ref))
          : null,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          empty,
          if (hasImage)
            AuthorImageView(
              authorId: authorId,
              slot: slot,
              alignment: alignment,
            ),
        ],
      ),
    );
  }

  Future<void> _pickAndSet(BuildContext context, WidgetRef ref) async {
    final FilePickerResult? picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: _kAuthorImageExtensions,
      withData: true,
    );
    if (picked == null || picked.files.isEmpty || !context.mounted) {
      return;
    }
    final PlatformFile file = picked.files.single;
    final Uint8List? bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      if (context.mounted) {
        showErrorSnackbar(context, '无法读取所选图片');
      }
      return;
    }
    try {
      await ref
          .read(authorDetailCommandsProvider)
          .setImage(authorId: authorId, slot: slot, bytes: bytes);
    } catch (error) {
      if (context.mounted) {
        showErrorSnackbar(context, error);
      }
    }
  }

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(authorDetailCommandsProvider)
          .clearImage(authorId: authorId, slot: slot);
    } catch (error) {
      if (context.mounted) {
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

/// 作者名 + 编辑按钮；打开自适应「编辑作者」对话框。
class _AuthorNameRow extends ConsumerWidget {
  const _AuthorNameRow({required this.detail});

  final AuthorDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme cs = theme.colorScheme;
    final TextStyle nameStyle = theme.typeScale.headlineSmall.copyWith(
      fontWeight: FontWeight.w700,
      color: cs.onSurface,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (detail.verified) ...<Widget>[
          Tooltip(
            message: l10n.authorDetailVerified,
            child: Icon(Symbols.verified, size: 22, color: cs.primary),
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
        M3EIconButton(
          icon: Icon(Symbols.edit, size: 18, color: cs.onSurfaceVariant),
          variant: M3EIconButtonVariant.standard,
          size: M3EIconButtonSize.sm,
          tooltip: l10n.authorDetailEditTitle,
          semanticLabel: l10n.authorDetailEditTitle,
          onPressed: () => unawaited(
            showAuthorEditDialog(context: context, detail: detail),
          ),
        ),
      ],
    );
  }
}
