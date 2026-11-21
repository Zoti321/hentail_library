import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/series/presentation/view_models/series_reorder_mode_notifier.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// 系列详情重排模式页头：退出 + 模式指示。
class SeriesReorderHeader extends ConsumerWidget {
  const SeriesReorderHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return PinnedToolbarChrome(
      child: Row(
        children: <Widget>[
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: l10n.seriesReorderExit,
            onPressed: () => ref.read(seriesReorderModeProvider.notifier).exit(),
          ),
          Icon(LucideIcons.gripVertical, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.seriesReorderModeLabel,
              style: textTheme.titleSmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: () =>
                ref.read(seriesReorderModeProvider.notifier).exit(),
            child: Text(l10n.seriesReorderDone),
          ),
        ],
      ),
    );
  }
}
