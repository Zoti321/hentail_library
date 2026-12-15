import 'dart:async';

import 'package:animations/animations.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/bootstrap/presentation/views/routing/route_transition_pages.dart';
import 'package:hentai_library/features/image_set_library/presentation/routing/image_set_reader_route_args.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_artwork_detail_route_page.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_detail_route_page.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_reader_route_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hentai_library/features/comic/public/ui/comic_smart_facet_settings_sections.dart';
import 'package:hentai_library/features/library_browse/public.dart';
import 'package:hentai_library/features/library_browse/public/ui/library_browse_shell_settings_sections.dart';
import 'package:hentai_library/features/app_settings/public.dart';
import 'package:hentai_library/features/home/public.dart';
import 'package:hentai_library/features/home/public/ui/home_probe_settings_sections.dart';
import 'package:hentai_library/features/image_set_library/public.dart';
import 'package:hentai_library/features/metadata_backup/public.dart';
import 'package:hentai_library/features/reader/public.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/features/reading_history/public.dart';
import 'package:hentai_library/shared/application/navigation/app_routes.dart';
import 'package:hentai_library/shared/application/product_ui_flags.dart';
import 'package:hentai_library/features/bootstrap/presentation/views/application_shell.dart';
import 'package:hentai_library/features/bootstrap/presentation/views/routing/shared_content_routes.dart';
import 'package:hentai_library/features/comic_trash/public.dart';
import 'package:hentai_library/features/comic_collection/public.dart';
import 'package:hentai_library/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:hentai_library/shared/ui/navigation/app_navigator_context.dart';
import 'package:hentai_library/shared/ui/navigation/app_root_navigator_key.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hentai_library/features/resource_analysis/public/widgets.dart';

/// 设置页分区组合根（ADR-0046 §6 / ADR-0081 / ADR-0082）：`app_settings` 自有分类 + owner 分区。
///
/// 「阅读」由 `reader`、「元数据备份」由 `metadata_backup`、
/// browse shell 由 `library_browse`、Smart facet 由 `comic`、
/// probe hints 由 `home` 提供；未注入的 owner 分类渲染为空列表。
List<Widget> _settingsSections(
  BuildContext context,
  SettingsCategory category,
) {
  return switch (category) {
    SettingsCategory.reading => readerSettingsSections(context),
    SettingsCategory.metadataBackup => const <Widget>[
      MetadataBackupSettingsSections(),
    ],
    SettingsCategory.interface => libraryBrowseInterfaceSettingsSections(
      context,
    ),
    SettingsCategory.libraryBrowse => <Widget>[
      ...settingsSectionsFor(SettingsCategory.libraryBrowse, context),
      SettingsSection(
        tiles: <Widget>[
          ...comicSmartFacetSettingsTiles(context),
          ...libraryBrowsePreferRootSeriesTiles(context),
          ...homeProbeHintsSettingsTiles(context),
        ],
      ),
    ],
    _ => settingsSectionsFor(category, context),
  };
}

String? _librariesRedirect(BuildContext context, GoRouterState state) {
  return AppRoutes.legacyRedirectPath(state.uri.path);
}

String? _imageSetUiRedirect(BuildContext context, GoRouterState state) {
  return kImageSetLibraryUiEnabled ? null : AppRoutes.home;
}

final GoRouter appRouter = GoRouter(
  navigatorKey: appRootNavigatorKey,
  initialLocation: AppRoutes.home,
  routes: <RouteBase>[
    ShellRoute(
      builder: (BuildContext context, GoRouterState state, Widget child) {
        return ApplicationShell(routeChild: child);
      },
      routes: <RouteBase>[
        GoRoute(
          path: AppRoutes.media,
          name: AppRoutes.mediaName,
          pageBuilder: (context, state) =>
              buildShellNavPage(state: state, child: const MediaPage()),
        ),
        GoRoute(
          path: AppRoutes.home,
          name: AppRoutes.homeName,
          pageBuilder: (BuildContext context, GoRouterState state) =>
              buildShellNavPage(
                state: state,
                child: HomePage(
                  libraryManagementSection: const HomeLibraryManagementPanel(),
                ),
              ),
        ),
        GoRoute(
          path: AppRoutes.libraries,
          redirect: _librariesRedirect,
          routes: <RouteBase>[
            // Legacy bookmark: never treat `all` as a library id.
            GoRoute(
              path: AppRoutes.legacyAllSegment,
              redirect: (BuildContext context, GoRouterState state) =>
                  AppRoutes.home,
            ),
            GoRoute(
              path: ':libraryId',
              name: AppRoutes.libraryName,
              pageBuilder: (BuildContext context, GoRouterState state) {
                final String libraryId =
                    state.pathParameters['libraryId'] ?? '';
                return buildShellNavPage(
                  state: state,
                  child: LibraryBrowsePage(libraryId: libraryId),
                );
              },
              routes: <RouteBase>[
                GoRoute(
                  path: '${AppRoutes.imageSetSegment}/:imageSetId',
                  name: AppRoutes.imageSetDetailName,
                  redirect: _imageSetUiRedirect,
                  pageBuilder: (BuildContext context, GoRouterState state) {
                    final String libraryId =
                        state.pathParameters['libraryId'] ?? '';
                    final String imageSetId = Uri.decodeComponent(
                      state.pathParameters['imageSetId'] ?? '',
                    );
                    return buildCatalogDetailPage(
                      state: state,
                      child: ImageSetDetailRoutePage(
                        libraryId: libraryId,
                        imageSetId: imageSetId,
                      ),
                    );
                  },
                  routes: <RouteBase>[
                    GoRoute(
                      path: '${AppRoutes.imageSetArtworkSegment}/:artworkId',
                      name: AppRoutes.imageSetArtworkDetailName,
                      redirect: _imageSetUiRedirect,
                      pageBuilder: (BuildContext context, GoRouterState state) {
                        final String libraryId =
                            state.pathParameters['libraryId'] ?? '';
                        final String imageSetId = Uri.decodeComponent(
                          state.pathParameters['imageSetId'] ?? '',
                        );
                        final String artworkId = Uri.decodeComponent(
                          state.pathParameters['artworkId'] ?? '',
                        );
                        return buildCatalogDetailPage(
                          state: state,
                          child: ImageSetArtworkDetailRoutePage(
                            libraryId: libraryId,
                            imageSetId: imageSetId,
                            artworkId: artworkId,
                          ),
                        );
                      },
                    ),
                    GoRoute(
                      path: AppRoutes.imageSetReaderSegment,
                      name: AppRoutes.imageSetReaderName,
                      redirect: _imageSetUiRedirect,
                      pageBuilder: (BuildContext context, GoRouterState state) {
                        final String libraryId =
                            state.pathParameters['libraryId'] ?? '';
                        final String imageSetId = Uri.decodeComponent(
                          state.pathParameters['imageSetId'] ?? '',
                        );
                        final ImageSetReaderRouteArgs args =
                            ImageSetReaderRouteArgs.resolve(
                              libraryId: libraryId,
                              imageSetId: imageSetId,
                              queryParameters: state.uri.queryParameters,
                            );
                        return buildSharedAxisPage(
                          state: state,
                          transitionType: SharedAxisTransitionType.scaled,
                          fillColor: context.reader.readerBackground,
                          transitionDuration: LabMotion.motionDurationOf(
                            context,
                            kSharedAxisRouteDuration,
                          ),
                          child: ImageSetReaderRoutePage(args: args),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        GoRoute(
          path: AppRoutes.local,
          name: AppRoutes.localName,
          redirect: (BuildContext context, GoRouterState state) =>
              AppRoutes.home,
        ),
        GoRoute(
          path: AppRoutes.history,
          name: AppRoutes.historyName,
          pageBuilder: (BuildContext context, GoRouterState state) =>
              buildShellNavPage(state: state, child: const HistoryPage()),
        ),
        GoRoute(
          path: AppRoutes.trash,
          name: AppRoutes.trashName,
          pageBuilder: (BuildContext context, GoRouterState state) =>
              buildShellNavPage(state: state, child: const TrashPage()),
        ),
        GoRoute(
          path: AppRoutes.collections,
          name: AppRoutes.collectionsName,
          redirect: (BuildContext context, GoRouterState state) =>
              kComicCollectionUiEnabled ? null : AppRoutes.home,
          pageBuilder: (BuildContext context, GoRouterState state) =>
              buildShellNavPage(
                state: state,
                child: const CollectionsVirtualShelfPage(),
              ),
        ),
        GoRoute(
          path: AppRoutes.settings,
          name: AppRoutes.settingsName,
          pageBuilder: (BuildContext context, GoRouterState state) =>
              buildShellNavPage(
                state: state,
                child: const SettingsPage(sectionsBuilder: _settingsSections),
              ),
        ),
        ...buildSharedContentRoutes(),
      ],
    ),
  ],
);

/// 单库浏览页：Comic 库注入 [browseLibraryIdProvider] 作用域后展示目录；Image set 库走专用占位。
class LibraryBrowsePage extends HookConsumerWidget {
  const LibraryBrowsePage({super.key, required this.libraryId});

  final String libraryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final libraries = ref.watch(librariesStateProvider);
    final LocalLibrary? library = libraries.value?.findById(libraryId);
    final waitingForLibraries = libraries.isLoading && !libraries.hasValue;
    final bool imageSet = library != null && isImageSetLibrary(library);

    final bool imageSetUiBlocked = imageSet && !kImageSetLibraryUiEnabled;

    useEffect(() {
      if (waitingForLibraries || imageSetUiBlocked) {
        return null;
      }
      final String? scopedId = libraryId.isEmpty || imageSet ? null : libraryId;
      // 先抓住 notifier：dispose 后不能再用 ref。
      final BrowseLibraryId scope = ref.read(browseLibraryIdProvider.notifier);
      // claim/release 必须离开 build；epoch 防止旧页 dispose 清掉新页已 claim 的 id。
      final _LibraryScopeClaim claim = _LibraryScopeClaim();
      unawaited(Future<void>.microtask(() => claim.claim(scope, scopedId)));
      return () => Future<void>.microtask(() => claim.release(scope));
    }, <Object?>[libraryId, imageSet, imageSetUiBlocked, waitingForLibraries]);

    useEffect(() {
      if (!imageSetUiBlocked) {
        return null;
      }
      _goHomeIfMounted(context);
      return null;
    }, <Object?>[imageSetUiBlocked]);

    if (waitingForLibraries || imageSetUiBlocked) {
      return const SizedBox.shrink();
    }
    if (library != null && imageSet) {
      return ImageSetLibraryPage(
        libraryId: library.libraryId,
        displayName: localLibraryDisplayName(library),
      );
    }
    return const LibraryPage();
  }
}

void _goHomeIfMounted(BuildContext context) {
  if (context.mounted) appNavigatorOf(context).goHome();
}

/// 单库浏览页的 claim/release 生命周期；claim/release 都离开 build 执行。
class _LibraryScopeClaim {
  bool _cancelled = false;
  int? _epoch;

  void claim(BrowseLibraryId scope, String? libraryId) {
    if (_cancelled) {
      return;
    }
    _epoch = scope.claim(libraryId);
  }

  void release(BrowseLibraryId scope) {
    _cancelled = true;
    final int? claimed = _epoch;
    if (claimed == null) {
      return;
    }
    scope.release(claimed);
  }
}
