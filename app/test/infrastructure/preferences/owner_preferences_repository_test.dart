import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/comic/domain/comic_smart_facet_preferences.dart';
import 'package:hentai_library/features/comic/infrastructure/repositories/comic_smart_facet_preferences_repository_impl.dart';
import 'package:hentai_library/features/home/domain/home_probe_preferences.dart';
import 'package:hentai_library/features/home/infrastructure/repositories/home_probe_preferences_repository_impl.dart';
import 'package:hentai_library/features/library_browse/domain/browse/age_browsing_preferences.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_shell_preferences.dart';
import 'package:hentai_library/features/library_browse/infrastructure/library_browse_preferences_repository_impl.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fakes/author_repository_test_fakes.dart';

void main() {
  const comic = ComicSmartFacetPreferencesRepositoryImpl();
  const home = HomeProbePreferencesRepositoryImpl();
  const browse = LibraryBrowsePreferencesRepositoryImpl(
    authors: EmptyAuthorRepository(),
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'missing storage uses domain defaults without writing them to disk',
    () async {
      expect(await comic.load(), ComicSmartFacetPreferences.defaults);
      expect(await home.load(), HomeProbePreferences.defaults);
      expect(
        await browse.loadShellPreferences(),
        LibraryBrowseShellPreferences.defaults,
      );
      expect(
        await browse.loadAgeBrowsingPreferences(),
        AgeBrowsingPreferences.defaults,
      );

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty);
    },
  );

  test(
    'owner writes preserve independent dimensions and remove default keys',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('unrelated_setting', true);
      await comic.saveEnabled(false);
      await home.saveHintsEnabled(true);
      await browse.savePreferLibraryRootSeries(false);
      await browse.saveDefaultLibraryDisplayTarget(LibraryDisplayTarget.series);
      await browse.saveHealthyMode(true);

      expect((await comic.load()).enabled, isFalse);
      expect((await home.load()).hintsEnabled, isTrue);
      expect(
        (await browse.loadShellPreferences()).defaultLibraryDisplayTarget,
        LibraryDisplayTarget.series,
      );
      expect((await browse.loadAgeBrowsingPreferences()).healthyMode, isTrue);
      await browse.savePreferLibraryRootSeries(true);
      expect(
        (await browse.loadShellPreferences()).defaultLibraryDisplayTarget,
        LibraryDisplayTarget.series,
      );
      expect((await browse.loadAgeBrowsingPreferences()).healthyMode, isTrue);

      await comic.saveEnabled(true);
      await home.saveHintsEnabled(HomeProbePreferences.defaultHintsEnabled);
      await browse.saveDefaultLibraryDisplayTarget(LibraryDisplayTarget.comics);
      await browse.saveHealthyMode(false);

      expect(prefs.getKeys(), {'unrelated_setting'});
      expect(prefs.getBool('unrelated_setting'), isTrue);
    },
  );

  test(
    'a default write before the first load overrides legacy values',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'app_setting_json': jsonEncode(<String, Object>{
          'smartFacetMatchEnabled': false,
          'libraryResourceProbeHintsEnabled': true,
          'preferLibraryRootSeries': false,
          'defaultLibraryDisplayTarget': 'series',
          'healthyMode': true,
        }),
      });

      await comic.saveEnabled(true);
      await home.saveHintsEnabled(HomeProbePreferences.defaultHintsEnabled);
      await browse.savePreferLibraryRootSeries(true);
      await browse.saveDefaultLibraryDisplayTarget(LibraryDisplayTarget.comics);
      await browse.saveHealthyMode(false);

      expect(await comic.load(), ComicSmartFacetPreferences.defaults);
      expect(await home.load(), HomeProbePreferences.defaults);
      expect(
        await browse.loadShellPreferences(),
        LibraryBrowseShellPreferences.defaults,
      );
      expect(
        await browse.loadAgeBrowsingPreferences(),
        AgeBrowsingPreferences.defaults,
      );
    },
  );

  for (final String raw in ['', 'unknown', 'comics', 'series']) {
    test(
      'display target decoding keeps the stored contract for "$raw"',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          'library_default_display_target': raw,
        });
        expect(
          (await browse.loadShellPreferences()).defaultLibraryDisplayTarget,
          raw == 'series'
              ? LibraryDisplayTarget.series
              : LibraryDisplayTarget.comics,
        );
      },
    );
  }
}
