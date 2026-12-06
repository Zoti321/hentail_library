import 'package:flutter/material.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/navigation/app_navigator_context.dart';
import 'package:hentai_library/shared/ui/navigation/library_browse_navigation.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// 无法 pop 时的额外落地页解析器（由详情 owner 注入，如漫画→来源系列）。
typedef DetailBackLocationResolver = String? Function(BuildContext context);

/// 漫画与系列详情共用的返回顶栏（含边缘状态页）。
///
/// 只下达导航意图 + [DetailBackLocationResolver]；owner 私有导航语义不经 shared。
class DetailBackHeader extends StatelessWidget {
  const DetailBackHeader({super.key, this.locationResolver});

  final DetailBackLocationResolver? locationResolver;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final AppLocalizations l10n = context.l10n;
    final M3EColorScheme scheme = M3ETheme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: cs.surface,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: context.shadows.catalogCardRest,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 48,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: M3EIconButton(
                icon: Icon(
                  LucideIcons.arrowLeft,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                variant: M3EIconButtonVariant.standard,
                size: M3EIconButtonSize.sm,
                shape: M3EIconButtonShapeVariant.square,
                tooltip: l10n.shellBack,
                semanticLabel: l10n.shellBack,
                onPressed: () =>
                    popOrGoLibrary(context, locationResolver: locationResolver),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 详情返回：能 pop 则 pop；否则交给 owner 解析器，最后回 Current library browse。
  static void popOrGoLibrary(
    BuildContext context, {
    DetailBackLocationResolver? locationResolver,
  }) {
    final navigator = appNavigatorOf(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    final String? resolved = locationResolver?.call(context);
    if (resolved != null && resolved.isNotEmpty) {
      navigator.goLocation(resolved);
      return;
    }
    goDefaultLibraryBrowseFromContext(context);
  }
}
