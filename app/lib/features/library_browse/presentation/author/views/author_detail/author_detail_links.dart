import 'package:flutter/material.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/features/library_browse/presentation/author/widgets/author_link_platform_icon.dart';
import 'package:hentai_library/features/library_browse/presentation/providers/author_link_providers.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Author link chip 列表：打开链接；增删改走「编辑作者」对话框。
class AuthorDetailLinks extends ConsumerWidget {
  const AuthorDetailLinks({super.key, required this.detail});

  final AuthorDetail detail;

  Future<void> _openLink(
    BuildContext context,
    WidgetRef ref,
    String url,
  ) async {
    try {
      await ref.read(openAuthorLinkCommandProvider)(url);
    } catch (_) {
      if (!context.mounted) {
        return;
      }
      showErrorSnackbar(context, context.l10n.authorDetailOpenLinkFailed);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        for (final AuthorLink link in detail.links)
          DesktopHoverLabel(
            message: link.url,
            child: M3EChip(
              label: _linkChipLabel(l10n, link),
              type: M3EChipType.suggestion,
              leading: AuthorLinkPlatformIcon(platform: link.platform),
              onPressed: () => _openLink(context, ref, link.url),
            ),
          ),
      ],
    );
  }
}

String _platformLabel(AppLocalizations l10n, AuthorLinkPlatform platform) {
  return switch (platform) {
    AuthorLinkPlatform.pixiv => l10n.authorDetailPlatformPixiv,
    AuthorLinkPlatform.x => l10n.authorDetailPlatformX,
    AuthorLinkPlatform.patreon => l10n.authorDetailPlatformPatreon,
    AuthorLinkPlatform.fanbox => l10n.authorDetailPlatformFanbox,
    AuthorLinkPlatform.discord => l10n.authorDetailPlatformDiscord,
    AuthorLinkPlatform.other => l10n.authorDetailPlatformOther,
  };
}

String _linkChipLabel(AppLocalizations l10n, AuthorLink link) {
  if (link.platform == AuthorLinkPlatform.other) {
    final String host = Uri.tryParse(link.url)?.host ?? '';
    if (host.isNotEmpty) {
      return host.startsWith('www.') ? host.substring(4) : host;
    }
  }
  return _platformLabel(l10n, link.platform);
}
