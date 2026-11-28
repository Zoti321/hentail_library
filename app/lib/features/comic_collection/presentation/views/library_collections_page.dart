import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic_collection/domain/comic_user_collection.dart';
import 'package:hentai_library/features/comic_collection/presentation/providers/comic_collection_providers.dart';
import 'package:hentai_library/features/comic_collection/presentation/views/comic_collection_async_body.dart';
import 'package:hentai_library/features/comic_collection/presentation/views/comic_collection_detail_page.dart';
import 'package:hentai_library/features/comic_collection/presentation/views/comic_collection_dialogs.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Per-library comic collection list + create.
class LibraryCollectionsPage extends ConsumerWidget {
  const LibraryCollectionsPage({super.key, required this.libraryId});

  final String libraryId;

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final AppLocalizations l10n = context.l10n;
    final String? name = await showComicCollectionNameDialog(
      context: context,
      title: l10n.comicCollectionCreateTitle,
      fieldLabel: l10n.comicCollectionNameLabel,
      requireNonEmptyName: true,
    );
    if (name == null || !context.mounted) {
      return;
    }
    await ref.read(comicCollectionCreateCommandProvider)(libraryId, name);
  }

  void _openDetail(BuildContext context, ComicUserCollection collection) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ComicCollectionDetailPage(
          libraryId: libraryId,
          initialCollection: collection,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final PageLayoutSpec layout = PageLayoutSpec.of(context);
    final double horizontal = layout.horizontalInset;
    final AsyncValue<List<ComicUserCollection>> collections = ref.watch(
      comicCollectionsForLibraryProvider(libraryId),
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
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: horizontal),
                  child: Row(
                    children: <Widget>[
                      DetailHeaderBackButton(
                        onBack: () => Navigator.of(context).maybePop(),
                      ),
                      Expanded(
                        child: Text(
                          l10n.comicCollectionLibraryTitle,
                          style: theme.typeScale.titleLarge,
                        ),
                      ),
                      M3EButton(
                        onPressed: () {
                          // ignore: discarded_futures
                          _create(context, ref);
                        },
                        style: M3EButtonStyle.text,
                        icon: const Icon(Symbols.add),
                        label: Text(l10n.comicCollectionCreateAction),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            collections.when(
              data: (List<ComicUserCollection> list) {
                if (list.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: horizontal),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              l10n.comicCollectionLibraryEmpty,
                              style: theme.typeScale.bodyLarge.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: theme.spacing.md),
                            M3EButton(
                              onPressed: () {
                                // ignore: discarded_futures
                                _create(context, ref);
                              },
                              style: M3EButtonStyle.filled,
                              size: M3EButtonSize.sm,
                              icon: const Icon(Symbols.add),
                              label: Text(l10n.comicCollectionCreateAction),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontal,
                    theme.spacing.md,
                    horizontal,
                    layout.bodyBottomInset,
                  ),
                  sliver: SliverList.separated(
                    itemCount: list.length,
                    separatorBuilder: (_, _) =>
                        SizedBox(height: theme.spacing.sm),
                    itemBuilder: (BuildContext context, int index) {
                      final ComicUserCollection collection = list[index];
                      return ListTile(
                        tileColor: scheme.surfaceContainerLow,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(theme.spacing.sm),
                        ),
                        title: Text(collection.name),
                        subtitle: Text(
                          l10n.comicCollectionMemberCount(
                            collection.memberCount,
                          ),
                        ),
                        trailing: const Icon(Symbols.chevron_right),
                        onTap: () => _openDetail(context, collection),
                      );
                    },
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
                  onRetry: () => ref.invalidate(
                    comicCollectionsForLibraryProvider(libraryId),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
