import 'package:flutter/material.dart';
import 'package:eromi/features/comic_metadata/public.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:eromi/features/bootstrap/presentation/views/routing/go_router_app_navigator.dart';
import 'package:eromi/features/bootstrap/presentation/views/routing/shared_content_routes.dart';

import 'package:eromi/features/comic_metadata/presentation/view_models/named_facet_management_view_model.dart';
import 'package:eromi/features/comic_metadata/presentation/views/metadata/patterns/management_catalog_toolbar.dart';
import 'package:eromi/l10n/app_localizations_zh.dart';
import 'package:eromi/shared/application/navigation/app_routes.dart';
import 'package:eromi/shared/presentation/providers/app_navigator_provider.dart';

import '../../../../../support/pump_app.dart';

void main() {
  for (final tab in ['authors', 'parodies', 'characters']) {
    testWidgets('Home push opens the requested metadata facet: $tab', (
      tester,
    ) async {
      final router = await _pumpRouter(tester);
      final navigator = GoRouterAppNavigator(router);
      navigator.pushMetadata(tab: tab);
      await tester.pumpAndSettle();
      expect(navigator.queryParameter('tab'), tab);
      expect(navigator.currentPath(), AppRoutes.metadata);
      expect(navigator.currentLocation(), AppRoutes.metadataTab(tab));
      if (tab == 'authors') {
        expect(
          tester
              .widget<ManagementCatalogToolbar>(
                find.byType(ManagementCatalogToolbar),
              )
              .facet,
          ManagedNamedFacetKind.author,
        );
      } else {
        expect(find.text('label-$tab'), findsOneWidget);
        expect(find.text('label-tags'), findsNothing);
      }
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect(navigator.currentLocation(), AppRoutes.home);
    });
  }

  testWidgets('metadata tabs switch content and keep the Home back stack', (
    tester,
  ) async {
    final router = await _pumpRouter(tester);
    final navigator = GoRouterAppNavigator(router);
    navigator.pushMetadata(tab: 'tags');
    await tester.pumpAndSettle();
    final l10n = AppLocalizationsZh();
    for (final (label, kind) in [
      (l10n.metadataTabAuthors, ManagedNamedFacetKind.author),
      (l10n.metadataTabTags, ManagedNamedFacetKind.tag),
    ]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ManagementCatalogToolbar>(
              find.byType(ManagementCatalogToolbar),
            )
            .facet,
        kind,
      );
      expect(navigator.queryParameter('tab'), switch (kind) {
        ManagedNamedFacetKind.author => 'authors',
        ManagedNamedFacetKind.tag => 'tags',
        ManagedNamedFacetKind.parody => 'parodies',
        ManagedNamedFacetKind.character => 'characters',
      });
    }
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('direct metadata navigation and query replacement stay in sync', (
    tester,
  ) async {
    final router = await _pumpRouter(tester);
    final navigator = GoRouterAppNavigator(router);
    navigator.goMetadata(tab: 'characters');
    await tester.pumpAndSettle();
    expect(find.text('label-characters'), findsOneWidget);
    expect(find.text('label-tags'), findsNothing);
    navigator.replaceMetadataTab('authors');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ManagementCatalogToolbar>(
            find.byType(ManagementCatalogToolbar),
          )
          .facet,
      ManagedNamedFacetKind.author,
    );
    expect(navigator.currentLocation(), AppRoutes.metadataTab('authors'));
  });
}

Future<GoRouter> _pumpRouter(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(1000, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final router = GoRouter(
    initialLocation: AppRoutes.home,
    routes: [
      ShellRoute(
        builder: (_, _, child) => Scaffold(body: child),
        routes: [
          GoRoute(
            path: AppRoutes.home,
            builder: (_, _) => const Scaffold(body: Text('home')),
          ),
          ...buildSharedContentRoutes(),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    overrides: [
      chipCatalogRepoProvider.overrideWithValue(_Chips()),
      appNavigatorProvider.overrideWithValue(GoRouterAppNavigator(router)),
      for (final kind in ManagedNamedFacetKind.values)
        namedFacetManagementViewModelProvider(kind)
            .overrideWith(_EmptyFacets.new),
    ],
    home: Router.withConfig(config: router),
  );
  await tester.pumpAndSettle();
  return router;
}

class _EmptyFacets extends NamedFacetManagementViewModel {
  @override
  NamedFacetManagementState build(ManagedNamedFacetKind kind) =>
      const NamedFacetManagementState(
        query: '',
        items: [],
        totalCount: 0,
        isLoading: false,
        isLoadingMore: false,
        hasMore: false,
      );
}

class _Chips implements ChipCatalogRepository {
  @override
  Future<List<ChipCatalog>> listCatalogs() async => const [
    ChipCatalog(id: 1, name: 'characters', semantic: 'Character'),
    ChipCatalog(id: 2, name: 'parodies', semantic: 'Parody'),
    ChipCatalog(id: 3, name: 'tags', semantic: 'Tag'),
  ];
  @override
  Future<List<MetadataChip>> listChips({int? catalogId}) async => [
    for (final c in await listCatalogs())
      MetadataChip.fromJson({
        'id': c.id,
        'catalog_id': c.id,
        'name': 'label-${c.name}',
        'description': '',
        'aliases': <Object?>[],
        'comic_ids': <Object?>[],
        'artwork_ids': <Object?>[],
      }),
  ];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
