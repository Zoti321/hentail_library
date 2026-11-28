import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic_collection/domain/comic_collection_virtual_shelf.dart';
import 'package:hentai_library/features/comic_collection/presentation/providers/comic_collection_providers.dart';
import 'package:hentai_library/features/comic_collection/presentation/views/comic_collection_async_body.dart';
import 'package:hentai_library/features/comic_collection/presentation/views/comic_collection_detail_page.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/layout/app_shell_navigation.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/navigation/pop_or_go_home.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Cross-library read-only aggregation of comic collections.
class CollectionsVirtualShelfPage extends ConsumerWidget {
  const CollectionsVirtualShelfPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final PageLayoutSpec layout = PageLayoutSpec.of(context);
    final double horizontal = layout.horizontalInset;
    final AsyncValue<List<ComicCollectionVirtualShelfEntry>> shelf = ref.watch(
      comicCollectionsVirtualShelfProvider,
    );

    return Scaffold(
      backgroundColor: labBrowseCanvasColor(scheme),
      body: SafeArea(
        child: CustomScrollView(
          slivers: <Widget>[
            SliverPersistentHeader(
              pinned: true,
              delegate: PageHeaderDelegate(
                layout: layout,
                child: LibraryToolbarRow(
                  title: PageTitle(l10n.comicCollectionVirtualShelfTitle),
                  onBack: () => popOrGoHome(context),
                  onOpenNavigation: appShellPageNavigationOpener(context),
                  menuTooltip: l10n.shellOpenNavMenu,
                  menuSemanticLabel: l10n.shellOpenNavMenu,
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                horizontal,
                theme.spacing.md,
                horizontal,
                theme.spacing.sm,
              ),
              sliver: SliverToBoxAdapter(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(theme.spacing.sm),
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(theme.spacing.md),
                    child: Text(
                      l10n.comicCollectionVirtualShelfReadOnlyBanner,
                      style: theme.typeScale.bodyMedium.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            shelf.when(
              data: (List<ComicCollectionVirtualShelfEntry> entries) {
                if (entries.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: horizontal),
                        child: Text(
                          l10n.comicCollectionVirtualShelfEmpty,
                          style: theme.typeScale.bodyLarge.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  );
                }
                String? currentLibrary;
                final List<Widget> children = <Widget>[];
                for (final ComicCollectionVirtualShelfEntry entry in entries) {
                  if (entry.libraryId != currentLibrary) {
                    currentLibrary = entry.libraryId;
                    children.add(
                      Padding(
                        padding: EdgeInsets.only(
                          top: children.isEmpty ? 0 : theme.spacing.lg,
                          bottom: theme.spacing.sm,
                        ),
                        child: Text(
                          entry.libraryName,
                          style: theme.typeScale.titleMedium,
                        ),
                      ),
                    );
                  }
                  children.add(
                    ListTile(
                      tileColor: scheme.surfaceContainerLow,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(theme.spacing.sm),
                      ),
                      title: Text(entry.collection.name),
                      subtitle: Text(
                        l10n.comicCollectionMemberCount(
                          entry.collection.memberCount,
                        ),
                      ),
                      trailing: const Icon(Symbols.chevron_right),
                      onTap: () {
                        Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (BuildContext context) =>
                                ComicCollectionDetailPage(
                                  libraryId: entry.libraryId,
                                  initialCollection: entry.collection,
                                  readOnly: true,
                                ),
                          ),
                        );
                      },
                    ),
                  );
                  children.add(SizedBox(height: theme.spacing.sm));
                }
                return SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontal,
                    0,
                    horizontal,
                    layout.bodyBottomInset,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate(children),
                  ),
                );
              },
              loading: () => const SliverFillRemaining(
                child: Center(child: M3EProgressIndicator.circular()),
              ),
              error: (Object error, StackTrace stack) => SliverFillRemaining(
                hasScrollBody: false,
                child: comicCollectionLoadErrorBody(
                  l10n: l10n,
                  theme: theme,
                  scheme: scheme,
                  onRetry: () =>
                      ref.invalidate(comicCollectionsVirtualShelfProvider),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
