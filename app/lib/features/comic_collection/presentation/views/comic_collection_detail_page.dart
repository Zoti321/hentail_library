import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic/public.dart';
import 'package:hentai_library/features/comic_collection/domain/comic_user_collection.dart';
import 'package:hentai_library/features/comic_collection/presentation/providers/comic_collection_providers.dart';
import 'package:hentai_library/features/comic_collection/presentation/views/comic_collection_async_body.dart';
import 'package:hentai_library/features/comic_collection/presentation/views/comic_collection_dialogs.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Collection detail: members, rename/delete/remove (unless [readOnly]).
class ComicCollectionDetailPage extends ConsumerWidget {
  const ComicCollectionDetailPage({
    super.key,
    required this.libraryId,
    required this.initialCollection,
    this.readOnly = false,
  });

  final String libraryId;
  final ComicUserCollection initialCollection;
  final bool readOnly;

  ComicUserCollection _resolve(
    List<ComicUserCollection> all,
    ComicUserCollection fallback,
  ) {
    for (final ComicUserCollection c in all) {
      if (c.collectionId == fallback.collectionId) {
        return c;
      }
    }
    return fallback;
  }

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    ComicUserCollection collection,
  ) async {
    final AppLocalizations l10n = context.l10n;
    final String? name = await showComicCollectionNameDialog(
      context: context,
      title: l10n.comicCollectionRenameTitle,
      fieldLabel: l10n.comicCollectionNameLabel,
      initialName: collection.name,
      requireNonEmptyName: true,
    );
    if (name == null || !context.mounted) {
      return;
    }
    await ref.read(comicCollectionRenameCommandProvider)(
      libraryId,
      collection.collectionId,
      name,
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    ComicUserCollection collection,
  ) async {
    final bool confirmed = await showComicCollectionDeleteConfirmDialog(
      context: context,
      collectionName: collection.name,
    );
    if (!confirmed || !context.mounted) {
      return;
    }
    await ref.read(comicCollectionDeleteCommandProvider)(
      libraryId,
      collection.collectionId,
    );
    if (context.mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _removeMember(
    WidgetRef ref,
    ComicUserCollection collection,
    String comicId,
  ) async {
    await ref.read(comicCollectionRemoveMembersCommandProvider)(
      libraryId,
      collection.collectionId,
      <String>[comicId],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final PageLayoutSpec layout = PageLayoutSpec.of(context);
    final double horizontal = layout.horizontalInset;
    final AsyncValue<List<ComicUserCollection>> collectionsAsync = ref.watch(
      comicCollectionsForLibraryProvider(libraryId),
    );

    return Scaffold(
      backgroundColor: labBrowseCanvasColor(scheme),
      body: SafeArea(
        child: collectionsAsync.when(
          data: (List<ComicUserCollection> list) {
            final ComicUserCollection collection = _resolve(
              list,
              initialCollection,
            );
            final AsyncValue<Map<String, String>> titlesAsync = ref.watch(
              _memberTitlesProvider(collection.memberComicIds),
            );
            return CustomScrollView(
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
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  collection.name,
                                  style: theme.typeScale.titleLarge,
                                ),
                                Text(
                                  readOnly
                                      ? '${l10n.comicCollectionMemberCount(collection.memberCount)} · ${l10n.comicCollectionReadOnlyHint}'
                                      : l10n.comicCollectionMemberCount(
                                          collection.memberCount,
                                        ),
                                  style: theme.typeScale.bodyMedium.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          if (!readOnly) ...<Widget>[
                            IconButton(
                              icon: const Icon(Symbols.edit),
                              tooltip: l10n.comicCollectionRenameTitle,
                              onPressed: () {
                                // ignore: discarded_futures
                                _rename(context, ref, collection);
                              },
                            ),
                            IconButton(
                              icon: const Icon(Symbols.delete),
                              tooltip: l10n.comicCollectionDeleteTitle,
                              onPressed: () {
                                // ignore: discarded_futures
                                _delete(context, ref, collection);
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                titlesAsync.when(
                  data: (Map<String, String> titles) {
                    if (collection.memberComicIds.isEmpty) {
                      return SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Text(
                            l10n.comicCollectionMembersEmpty,
                            style: theme.typeScale.bodyLarge.copyWith(
                              color: scheme.onSurfaceVariant,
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
                        itemCount: collection.memberComicIds.length,
                        separatorBuilder: (_, _) =>
                            SizedBox(height: theme.spacing.xs),
                        itemBuilder: (BuildContext context, int index) {
                          final String comicId =
                              collection.memberComicIds[index];
                          final String title =
                              titles[comicId] ??
                              comicTitleFallbackForDisplay(comicId);
                          return ListTile(
                            tileColor: scheme.surfaceContainerLow,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                theme.spacing.sm,
                              ),
                            ),
                            title: Text(title),
                            trailing: readOnly
                                ? null
                                : IconButton(
                                    icon: const Icon(Symbols.close),
                                    tooltip: l10n.comicCollectionRemoveMember,
                                    onPressed: () {
                                      // ignore: discarded_futures
                                      _removeMember(ref, collection, comicId);
                                    },
                                  ),
                          );
                        },
                      ),
                    );
                  },
                  loading: () => const SliverFillRemaining(
                    child: Center(child: M3EProgressIndicator.circular()),
                  ),
                  error: (Object error, StackTrace stack) =>
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: comicCollectionLoadErrorBody(
                          l10n: l10n,
                          theme: theme,
                          scheme: scheme,
                          onRetry: () => ref.invalidate(
                            _memberTitlesProvider(collection.memberComicIds),
                          ),
                        ),
                      ),
                ),
              ],
            );
          },
          loading: () => const Center(child: M3EProgressIndicator.circular()),
          error: (Object error, StackTrace stack) =>
              comicCollectionLoadErrorBody(
                l10n: l10n,
                theme: theme,
                scheme: scheme,
                onRetry: () => ref.invalidate(
                  comicCollectionsForLibraryProvider(libraryId),
                ),
              ),
        ),
      ),
    );
  }
}

final _memberTitlesProvider = FutureProvider.autoDispose
    .family<Map<String, String>, List<String>>((Ref ref, List<String> ids) {
      if (ids.isEmpty) {
        return Future<Map<String, String>>.value(const <String, String>{});
      }
      return resolveComicTitlesForDisplay(
        ref.watch(comicLookupRepositoryProvider),
        ids,
      );
    });
