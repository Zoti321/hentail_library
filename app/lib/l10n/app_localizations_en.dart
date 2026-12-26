// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get chipSourceSettings => 'Source field mapping';

  @override
  String get chipSourceName => 'Source identifier';

  @override
  String get chipSourceField => 'Source field';

  @override
  String get chipSourceIgnore => 'Ignore';

  @override
  String get chipSourceTarget => 'Destination';

  @override
  String get chipSourcePolicy => 'Import policy';

  @override
  String get chipSourceDeny => 'Block updates';

  @override
  String get chipSourceFill => 'Fill empty fields only';

  @override
  String get chipSourceAppend => 'Append missing items';

  @override
  String get chipSourceReplace => 'Reconcile this source after review';

  @override
  String get chipSourceCreate => 'Allow new names on approval';

  @override
  String get chipSourceHint =>
      'Unmapped custom categories are ignored. A locked field is never changed.';

  @override
  String get chipFilterAny => 'Any';

  @override
  String get chipFilterAll => 'All';

  @override
  String get chipFilterExclude => 'Exclude';

  @override
  String get chipFilterUnassigned => 'Unassigned';

  @override
  String get chipFilterSearch => 'Search labels and aliases';

  @override
  String get chipFilterGroup => 'Group by this category';

  @override
  String get chipFilterClear => 'Clear this category';

  @override
  String get chipEditUndo => 'Undo';

  @override
  String get chipEditRedo => 'Redo';

  @override
  String get chipEditPreview => 'Preview changes';

  @override
  String get chipEditAddAll => 'Add to all';

  @override
  String get chipEditAlready => 'All selected';

  @override
  String chipEditFill(int count) {
    return 'Add to $count more';
  }

  @override
  String chipEditTotal(int changed, int same) {
    return '$changed changed · $same unchanged';
  }

  @override
  String get chipEditRevert => 'Restore original';

  @override
  String get chipEditReplace => 'Replace all';

  @override
  String get chipEditClear => 'Clear all';

  @override
  String get chipEditLockNotice =>
      'Changed fields will be locked automatically.';

  @override
  String get chipEditUnset => 'Unset';

  @override
  String get chipEditSearch => 'Find a name or alias';

  @override
  String get chipEditPaste =>
      'Enter or paste names, separated by commas or lines';

  @override
  String get chipEditNew => 'New category';

  @override
  String get chipEditManage => 'Manage categories';

  @override
  String get chipEditOne => 'Select only one label in this category.';

  @override
  String get chipEditLock => 'Lock category';

  @override
  String get chipEditUnlock => 'Unlock category';

  @override
  String get chipEditUnavailable =>
      'Could not load the selection. Check that all comics are in one library.';

  @override
  String get chipEditSet => 'Set for all';

  @override
  String get chipEditAlias => 'Use existing label';

  @override
  String get chipEditCreate => 'Create a separate label';

  @override
  String get chipUnused => 'Unused only';

  @override
  String get chipUsage => 'Usage';

  @override
  String get chipCatalogs => 'Categories';

  @override
  String get chipNewCatalog => 'Add category';

  @override
  String get chipAllCatalogs => 'All categories';

  @override
  String get chipSingle => 'Single selection';

  @override
  String get chipVisible => 'Show in editor';

  @override
  String get chipIcon => 'Icon (emoji)';

  @override
  String get chipColor => 'Color (#RRGGBB)';

  @override
  String get chipMove => 'Move';

  @override
  String get chipMoveUp => 'Move up';

  @override
  String get chipMoveDown => 'Move down';

  @override
  String get chipPickTarget => 'Choose destination';

  @override
  String get chipPreview => 'Review changes';

  @override
  String get chipKeep => 'Choose one label to keep';

  @override
  String get chipPickDescription => 'Choose a description';

  @override
  String get chipComics => 'Comics';

  @override
  String get chipArtworks => 'Artworks';

  @override
  String get chipDeleteNotice =>
      'All selected labels and their links will be removed. Files and resources will be kept.';

  @override
  String get chipNoResults => 'No matching labels';

  @override
  String get chipSearch => 'Search labels or aliases';

  @override
  String get chipSelect => 'Select labels';

  @override
  String get chipEditCategory => 'Edit category';

  @override
  String get chipMergeCatalog => 'Merge category';

  @override
  String get chipDeleteCatalog => 'Delete category and all labels';

  @override
  String get chipTarget => 'Keep this label';

  @override
  String get chipChooseCategory => 'Choose a category';

  @override
  String get chipEdit => 'Edit label';

  @override
  String get chipAppearance => 'Appearance';

  @override
  String get chipAllTags => 'All labels';

  @override
  String get catalogProfile => 'Local profile';

  @override
  String get catalogOriginal => 'Original title';

  @override
  String get catalogChinese => 'Chinese title';

  @override
  String get catalogVolume => 'Volume (e.g. Vol. 2)';

  @override
  String get catalogAliases => 'Aliases (one per line)';

  @override
  String get catalogAuthors => 'Credits (one name | role per line)';

  @override
  String get catalogTags => 'Tags (one per line)';

  @override
  String get catalogCreateTags => 'Allow new tags';

  @override
  String get catalogDescription => 'Description';

  @override
  String get catalogPublished => 'Publication date (YYYY-MM-DD)';

  @override
  String get catalogCover => 'Choose cover';

  @override
  String get catalogRestore => 'Restore cover';

  @override
  String get catalogPreference => 'Preferred title';

  @override
  String get catalogDisplay => 'Display name';

  @override
  String get catalogError =>
      'Check the fields or reopen the profile to reload changes.';

  @override
  String get catalogInvalid => 'Unable to read image';

  @override
  String get catalogLoad => 'Unable to load profile';

  @override
  String get catalogLock => 'Lock';

  @override
  String get libraryTitle => 'Library';

  @override
  String get sidebarAddLibraryTooltip => 'Add library';

  @override
  String get sidebarAddLocalLibrary => 'Add local library';

  @override
  String get sidebarAddImageSetLibrary => 'Add image set library';

  @override
  String get dialogCreateImageSetLibraryTitle => 'Add image set library';

  @override
  String get libraryImageSetAddedToast => 'Image set library added';

  @override
  String get imageSetLibraryKindLabel => 'Image set library';

  @override
  String get imageSetLibrarySync => 'Sync image sets';

  @override
  String get imageSetLibrarySyncing => 'Syncing image sets…';

  @override
  String imageSetLibrarySyncSuccess(int added, int removed) {
    return 'Sync complete: $added added, $removed removed';
  }

  @override
  String imageSetLibrarySyncWarning(String message) {
    return 'Sync complete, but some content needs attention: $message';
  }

  @override
  String imageSetLibrarySyncFailed(String message) {
    return 'Image set sync failed: $message';
  }

  @override
  String get imageSetLibrarySyncCancelled => 'Image set sync cancelled';

  @override
  String get imageSetListEmpty =>
      'No image sets yet. Sync to discover them in this library.';

  @override
  String imageSetListLoadFailed(String message) {
    return 'Failed to load image sets: $message';
  }

  @override
  String get imageSetRootName => 'Unclassified';

  @override
  String get imageSetDetailEmpty => 'This image set has no images';

  @override
  String get imageSetDetailMetaEmpty => 'None';

  @override
  String imageSetDetailImageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count images',
      one: '1 image',
    );
    return '$_temp0';
  }

  @override
  String get imageSetDetailManageEnter => 'Manage workspace';

  @override
  String get imageSetDetailManageExit => 'Done';

  @override
  String get imageSetDetailManageSelectAll => 'Select all';

  @override
  String get imageSetDetailManageClearSelection => 'Clear';

  @override
  String imageSetDetailManageSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String get imageSetDetailContextSelect => 'Select';

  @override
  String get imageSetMetadataEditEnter => 'Edit metadata';

  @override
  String get imageSetMetadataEditTitle => 'Edit image set metadata';

  @override
  String get imageSetMetadataEditNameLabel => 'Display name';

  @override
  String get imageSetMetadataEditNameLockLabel => 'Lock display name';

  @override
  String get imageSetMetadataEditNameLockHint =>
      'When locked, sync keeps this name instead of the folder or archive filename.';

  @override
  String get comicCollectionLibraryTitle => 'Collections';

  @override
  String get comicCollectionVirtualShelfTitle => 'Collections shelf';

  @override
  String get comicCollectionVirtualShelfReadOnlyBanner =>
      'Read-only view across all comic libraries. Open a collection from the library menu to edit.';

  @override
  String get comicCollectionVirtualShelfEmpty =>
      'No collections yet. Create collections in a comic library overflow menu.';

  @override
  String get comicCollectionCreateTitle => 'New collection';

  @override
  String get comicCollectionCreateAction => 'Create';

  @override
  String get comicCollectionRenameTitle => 'Rename collection';

  @override
  String get comicCollectionNameLabel => 'Name';

  @override
  String get comicCollectionDeleteTitle => 'Delete collection';

  @override
  String comicCollectionDeleteBody(String name) {
    return 'Delete collection \"$name\"? Member links are removed from the catalog only.';
  }

  @override
  String get comicCollectionLibraryEmpty =>
      'No collections in this library yet.';

  @override
  String get comicCollectionMembersEmpty =>
      'This collection has no comics yet.';

  @override
  String comicCollectionMemberCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count comics',
      one: '1 comic',
      zero: 'No comics',
    );
    return '$_temp0';
  }

  @override
  String get comicCollectionPickTitle => 'Add to collection';

  @override
  String get comicCollectionRemoveMember => 'Remove from collection';

  @override
  String get comicCollectionAddToCollection => 'Add to collection';

  @override
  String get comicCollectionOverflowEntry => 'Collections';

  @override
  String get comicCollectionHomeEntryTitle => 'Collections shelf';

  @override
  String get comicCollectionHomeEntryCaption =>
      'Read-only browse across libraries';

  @override
  String get comicCollectionReadOnlyHint => 'Read-only';

  @override
  String get imageSetFilterSortTitle => 'Image set filter & sort';

  @override
  String get imageSetFilterApply => 'Apply';

  @override
  String get imageSetFilterReset => 'Reset';

  @override
  String get imageSetFilterRequireImages => 'Only image sets with images';

  @override
  String get imageSetFilterCarrierShape => 'Carrier shape';

  @override
  String get imageSetFilterCarrierAny => 'Any';

  @override
  String get imageSetFilterCarrierDirectory => 'Directory sets';

  @override
  String get imageSetFilterCarrierArchive => 'Root archives';

  @override
  String get imageSetLibraryGateResourceMutationTitle =>
      'Allow resource changes';

  @override
  String get imageSetLibraryGateResourceMutationHint =>
      'When enabled, you can copy images into image sets and delete files on disk from image set details.';

  @override
  String get imageSetLibraryGateManagedLayoutTitle => 'Managed layout';

  @override
  String get imageSetLibraryGateManagedLayoutHint =>
      'When enabled together with resource changes, you can run a one-way takeover that flattens nested carriers into the set folder.';

  @override
  String get imageSetLibraryGatesLoadFailed =>
      'Could not load image set library options.';

  @override
  String get imageSetLibraryGatesSaveFailed =>
      'Could not save image set library options.';

  @override
  String get imageSetMutationRootArchiveUnsupported =>
      'Resource changes are not supported for root-archive image sets.';

  @override
  String get imageSetMutationCopyImages => 'Copy in images';

  @override
  String get imageSetMutationCopyPickTitle =>
      'Pick images to copy into this image set';

  @override
  String get imageSetMutationDeleteOnDiskAction => 'Delete on disk';

  @override
  String get imageSetMutationDeleteOnDiskTitle => 'Delete images on disk?';

  @override
  String imageSetMutationDeleteOnDiskBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count images',
      one: '1 image',
    );
    return 'Delete $_temp0 from disk? This removes files permanently and updates the catalog.';
  }

  @override
  String get imageSetMutationDeleteOnDiskConfirm => 'Delete';

  @override
  String get imageSetMutationTakeoverAction => 'Take over managed layout';

  @override
  String get imageSetMutationTakeoverTitle => 'Take over managed layout?';

  @override
  String get imageSetMutationTakeoverBody =>
      'Flatten nested carriers into this folder in workspace order. This cannot be undone and may rename files on disk.';

  @override
  String get imageSetMutationTakeoverConfirm => 'Take over';

  @override
  String get imageSetFilterSortField => 'Sort by';

  @override
  String get imageSetFilterSortName => 'Display name';

  @override
  String get imageSetFilterSortImageCount => 'Image count';

  @override
  String get imageSetFilterSortCreatedAt => 'Catalogued time';

  @override
  String get imageSetFilterSortRelativePath => 'Relative path';

  @override
  String get imageSetFilterSortDescending => 'Descending';

  @override
  String get imageSetFilterGroupByAuthor => 'Group by Author';

  @override
  String get imageSetFilterAuthors => 'Authors (comma-separated)';

  @override
  String get imageSetFilterTags => 'Tags (comma-separated)';

  @override
  String get imageSetFilterParodies => 'Parodies (comma-separated)';

  @override
  String get imageSetFilterCharacters => 'Characters (comma-separated)';

  @override
  String get imageSetFilterUnassigned => 'Unassigned';

  @override
  String get imageSetFilterAuthorsUnassigned => 'Unassigned Author';

  @override
  String get imageSetFilterTagsUnassigned => 'Unassigned Tag';

  @override
  String get imageSetFilterParodiesUnassigned => 'Unassigned Parody';

  @override
  String get imageSetFilterCharactersUnassigned => 'Unassigned Character';

  @override
  String imageSetGroupAuthorLabel(String name) {
    return 'Author: $name';
  }

  @override
  String get imageSetGroupUnassignedAuthor => 'Unassigned Author';

  @override
  String get sidebarAddRemoteLibrary => 'Add remote library';

  @override
  String get sidebarReorderLibraries => 'Reorder';

  @override
  String get sidebarExitReorder => 'Done reordering';

  @override
  String get sidebarPinnedSection => 'Pinned';

  @override
  String get sidebarUnpinnedSection => 'Unpinned';

  @override
  String get sidebarMoreLibraries => 'More';

  @override
  String get sidebarScanAllLibraries => 'Scan all libraries';

  @override
  String get sidebarDeepScanAllLibraries => 'Deep scan all libraries';

  @override
  String get sidebarScanLibrary => 'Scan library';

  @override
  String get sidebarDeepScanLibrary => 'Deep scan library';

  @override
  String get cancelRefreshMetadata => 'Cancel metadata refresh';

  @override
  String refreshMetadataBatchDone(int succeeded, int failed) {
    return 'Metadata refresh done: $succeeded succeeded, $failed failed';
  }

  @override
  String refreshMetadataBatchCancelled(int succeeded, int failed) {
    return 'Metadata refresh cancelled ($succeeded refreshed, $failed failed)';
  }

  @override
  String get sidebarEditLibrary => 'Edit';

  @override
  String get sidebarEditLibraryConnection => 'Edit connection';

  @override
  String get sidebarDeleteLibrary => 'Delete';

  @override
  String get dialogCreateLocalLibraryTitle => 'Add local library';

  @override
  String get libraryCreateLayoutWizardTitle => 'Library layout guide';

  @override
  String get libraryCreateLayoutWizardIntro =>
      'Catalog kind is chosen at creation and cannot change later. Confirm the on-disk layout rules before entering the library name and Library root.';

  @override
  String get libraryCreateLayoutWizardContinue => 'Continue';

  @override
  String get libraryCreateLayoutWizardSelectedBadge => 'Creating this';

  @override
  String get libraryCreateLayoutWizardComicTitle => 'Comic library';

  @override
  String get libraryCreateLayoutWizardComicBulletCatalog =>
      'Catalog entries are Comics and Folder series.';

  @override
  String get libraryCreateLayoutWizardComicBulletFormats =>
      'Resources are discovered from enabled Resource format categories (folders, archives, PDF, EPUB, and so on).';

  @override
  String get libraryCreateLayoutWizardComicBulletSeries =>
      'Folder series come from each Comic’s immediate parent directory, including the Library root.';

  @override
  String get libraryCreateLayoutWizardComicExample =>
      'Library root/\n  SeriesA/\n    vol01.cbz\n  standalone.pdf';

  @override
  String get libraryCreateLayoutWizardImageSetTitle => 'Image set library';

  @override
  String get libraryCreateLayoutWizardImageSetBulletSets =>
      'Every first-level subdirectory under the Library root is an Image set, including empty ones.';

  @override
  String get libraryCreateLayoutWizardImageSetBulletImages =>
      'Only loose images at that directory’s root count as Image set images.';

  @override
  String get libraryCreateLayoutWizardImageSetBulletUnclassified =>
      'Loose images and image archives at the Library root become Unclassified resources—not catalog entries.';

  @override
  String get libraryCreateLayoutWizardImageSetBulletNested =>
      'Images in nested folders, and members inside archives, are not Image set images.';

  @override
  String get libraryCreateLayoutWizardImageSetExample =>
      'Library root/\n  SetA/\n    a.jpg\n    nested/b.jpg   ← Unclassified\n  loose.jpg         ← Unclassified\n  pack.zip          ← Unclassified';

  @override
  String get libraryCreateLayoutWizardExampleLabel => 'Example';

  @override
  String get libraryCreateLayoutWizardImmutableHint =>
      'Unclassified resource is not a second Catalog kind (management UI comes later). Comic library and Image set library Library roots must not nest under each other.';

  @override
  String get dialogCreateRemoteLibraryTitle => 'Add remote library';

  @override
  String get dialogEditLibraryTitle => 'Edit library';

  @override
  String get dialogEditLibraryTabGeneral => 'General';

  @override
  String get dialogEditLibraryTabWebDav => 'WebDAV';

  @override
  String get dialogEditLibraryTabScanner => 'Scanner';

  @override
  String get formLibraryNameLabel => 'Name';

  @override
  String get formLibraryRootLabel => 'Root';

  @override
  String get formLibraryRootBrowse => 'Browse';

  @override
  String get formLibraryRootUnreadable =>
      'Cannot read this folder. Grant storage access and try again, or pick a folder the app can read.';

  @override
  String get formLibraryRootChangeConfirmTitle => 'Change library root?';

  @override
  String get formLibraryRootChangeConfirmBody =>
      'After saving, if the new root is readable now, Path migration runs immediately by relative path so comic and series user metadata, locks, and reading progress can be kept. If the new root is not readable now, only the new root is saved. Items whose relative paths do not exist under the new root keep their old identity until the next library sync. Sync is not started automatically.';

  @override
  String get formLibraryScanOnStartupLabel => 'Scan on startup';

  @override
  String get formLibraryScanOnStartupOn => 'On';

  @override
  String get formLibraryScanOnStartupOff => 'Off';

  @override
  String get formLibraryScanIntervalLabel => 'Scan interval';

  @override
  String get scanIntervalDisabled => 'Disabled';

  @override
  String get scanIntervalHourly => 'Hourly';

  @override
  String get scanIntervalEvery6Hours => 'Every 6 hours';

  @override
  String get scanIntervalEvery12Hours => 'Every 12 hours';

  @override
  String get scanIntervalDaily => 'Daily';

  @override
  String get scanIntervalWeekly => 'Weekly';

  @override
  String get libraryEmptyTitle => 'No comics yet';

  @override
  String get libraryEmptyHint => 'Add a path under Selected Paths and scan';

  @override
  String get librarySeriesEmptyTitle => 'No series yet';

  @override
  String get librarySeriesEmptyHint =>
      'Series are created from scan results. Add a path and scan to see them here.';

  @override
  String get libraryComicsLoadFailed => 'Couldn’t load comics';

  @override
  String get librarySeriesLoadFailed => 'Couldn’t load series';

  @override
  String get librarySearchFailed =>
      'Search failed. Your search settings are unchanged.';

  @override
  String get libraryShowingPrevious =>
      'Update failed. Showing previous results.';

  @override
  String get librarySyncThisLibrary => 'Sync this library';

  @override
  String get libraryViewComics => 'View comics';

  @override
  String get libraryClearSearchTerm => 'Clear search term';

  @override
  String librarySearchInstead(String query) {
    return 'Search for “$query”';
  }

  @override
  String get libraryNoVisibleComics => 'No comics to display right now';

  @override
  String get libraryNoVisibleSeries => 'No series to display right now';

  @override
  String get librarySyncInProgress => 'Syncing this library';

  @override
  String get libraryNoMatchTitle => 'No matches';

  @override
  String get libraryNoMatchFilterHintComics =>
      'No comics match the current filters';

  @override
  String get libraryNoMatchFilterHintSeries =>
      'No series match the current filters';

  @override
  String get libraryClearFilters => 'Clear filters';

  @override
  String comicCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count comics',
      one: '1 comic',
      zero: '0 comics',
    );
    return '$_temp0';
  }

  @override
  String get settingsLanguageLabel => 'Language';

  @override
  String get localePreferenceSystem => 'System';

  @override
  String get localePreferenceZhCn => 'Chinese';

  @override
  String get localePreferenceEn => 'English';

  @override
  String get settingsFontLabel => 'Font';

  @override
  String get fontPreferenceMiSans => 'MI_Sans_Regular';

  @override
  String get fontPreferenceNotoSans => 'Noto Sans';

  @override
  String get settingsThemeLabel => 'Theme';

  @override
  String get themePreferenceSystem => 'System';

  @override
  String get themePreferenceLight => 'Light';

  @override
  String get themePreferenceDark => 'Dark';

  @override
  String get settingsDynamicColorLabel => 'Dynamic color';

  @override
  String get settingsDynamicColorDescription =>
      'Use wallpaper colors; manual schemes are unavailable while on';

  @override
  String get settingsColorSchemeLabel => 'Color';

  @override
  String get settingsDefaultLibraryDisplayTargetLabel =>
      'Default library browse';

  @override
  String get settingsDefaultLibraryDisplayTargetDescription =>
      'Open Comics or Series when entering the library';

  @override
  String get colorSchemePreferenceBrand => 'Violet';

  @override
  String get colorSchemePreferenceTeal => 'Celadon';

  @override
  String get colorSchemePreferenceCyan => 'Sky';

  @override
  String get colorSchemePreferenceBlue => 'Cornflower';

  @override
  String get colorSchemePreferenceIndigo => 'Indigo';

  @override
  String get colorSchemePreferenceDeepPurple => 'Grape';

  @override
  String get colorSchemePreferenceViolet => 'Violet';

  @override
  String get colorSchemePreferencePink => 'Rose';

  @override
  String get colorSchemePreferenceSakura => 'Sakura';

  @override
  String get colorSchemePreferenceYellow => 'Amber';

  @override
  String get colorSchemePreferenceOrange => 'Marigold';

  @override
  String get colorSchemePreferenceDeepOrange => 'Cinnabar';

  @override
  String get colorSchemePreferenceGreen => 'Moss';

  @override
  String get navHome => 'Home';

  @override
  String get navMetadata => 'Manage';

  @override
  String get navHistory => 'History';

  @override
  String get navSettings => 'Settings';

  @override
  String get pageTitleReader => 'Reading';

  @override
  String get pageTitleComicDetail => 'Comic details';

  @override
  String get pageTitleSeriesDetail => 'Series details';

  @override
  String get pageTitleNotFound => 'Page not found';

  @override
  String get shellOpenNavMenu => 'Open navigation menu';

  @override
  String get shellLoadFailed => 'Failed to load';

  @override
  String get shellLoading => 'Loading…';

  @override
  String get shellBack => 'Back';

  @override
  String get shellBackToSettings => 'Back to settings';

  @override
  String get shellRetry => 'Retry';

  @override
  String get shellRetrying => 'Retrying…';

  @override
  String get shellProcessing => 'Processing…';

  @override
  String get homeTitle => 'Home';

  @override
  String get homeShortcutsSectionTitle => 'Shortcuts';

  @override
  String get homeHistoryCardCaption => 'View reading log';

  @override
  String get homeTrashCardCaption => 'Restore or delete';

  @override
  String get homeScanLibrary => 'Scan library';

  @override
  String get homeGreetingLateNight => 'Good evening';

  @override
  String get homeGreetingEarlyMorning => 'Good morning';

  @override
  String get homeGreetingMorning => 'Good morning';

  @override
  String get homeGreetingNoon => 'Good afternoon';

  @override
  String get homeGreetingAfternoon => 'Good afternoon';

  @override
  String get homeGreetingEvening => 'Good evening';

  @override
  String get homeGreetingLate => 'Good night';

  @override
  String homeGreetingReader(String greeting) {
    return '$greeting, reader';
  }

  @override
  String get homeEmptyTitle => 'Start building your library';

  @override
  String get homeEmptyHint =>
      'Add a local or remote Library, then run Library sync from the sidebar.';

  @override
  String get homeRecentlyAdded => 'Recently added';

  @override
  String get homeViewAllHistory => 'View all';

  @override
  String get homeStatsUnavailable => 'Statistics temporarily unavailable';

  @override
  String get homeStatsPrevious => 'Last known statistics';

  @override
  String get homeAlertsUnavailable => 'Library alerts temporarily unavailable';

  @override
  String get homeAlertsLoading => 'Loading library alerts…';

  @override
  String get homeAlertHide => 'Hide this alert';

  @override
  String get homeAlertHideHint =>
      'This alert will return when the content changes.';

  @override
  String homeAlertHideFailed(String libraryName) {
    return 'Could not hide the alert for “$libraryName”';
  }

  @override
  String get homeAlertDetails => 'View details';

  @override
  String get homeAlertCollapse => 'Hide details';

  @override
  String get homeAlertTimeout =>
      'The connection timed out. Check your network and try again.';

  @override
  String get homeAlertAccess => 'Access denied. Check the library permissions.';

  @override
  String get homeAlertUnknown =>
      'Sync did not finish. Check the library path and connection settings.';

  @override
  String homeAlertRemoteUnreachable(String libraryName) {
    return '$libraryName is unreachable — check network or credentials';
  }

  @override
  String homeAlertSyncFailed(String libraryName) {
    return '$libraryName sync failed — retry when ready';
  }

  @override
  String homeAlertStaleSync(String libraryName, int days) {
    return '$libraryName last synced $days days ago — sync recommended';
  }

  @override
  String homeAlertPendingResources(
    String libraryName,
    int count,
    int added,
    int changed,
  ) {
    return '$libraryName: $count resources need scanning ($added added, $changed changed). Scan this library to update its catalog.';
  }

  @override
  String get homeStatSeries => 'Series';

  @override
  String get homeStatTags => 'Tags';

  @override
  String get homeStatAuthors => 'Authors';

  @override
  String get homeActivityStatsTitle => 'Reading stats';

  @override
  String get homeReadingDurationZero => '0 minutes';

  @override
  String homeReadingDurationMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String homeReadingDurationHoursMinutes(int hours, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours',
      one: '1 hour',
    );
    String _temp1 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes min',
      one: '1 min',
    );
    return '$_temp0 $_temp1';
  }

  @override
  String homeReadingDurationHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String homeComicTotal(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count comics total',
      one: '1 comic total',
    );
    return '$_temp0';
  }

  @override
  String homeSeriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count series',
      one: '1 series',
    );
    return '$_temp0';
  }

  @override
  String homeTagCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tags',
      one: '1 tag',
    );
    return '$_temp0';
  }

  @override
  String homeAuthorCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count authors',
      one: '1 author',
    );
    return '$_temp0';
  }

  @override
  String get homeNoAuthors => 'No authors yet';

  @override
  String get homeContinueReading => 'Continue reading';

  @override
  String get homeNoReadingHistory => 'No reading history yet';

  @override
  String get homeGoToLibrary => 'Go to library';

  @override
  String get historyTitle => 'Reading history';

  @override
  String get historyClearAction => 'Clear reading history';

  @override
  String get historyClearedToast => 'Reading history cleared';

  @override
  String historyRecordSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries · kept for up to 1 year',
      one: '1 entry · kept for up to 1 year',
    );
    return '$_temp0';
  }

  @override
  String get historySectionToday => 'Today';

  @override
  String get historySectionYesterday => 'Yesterday';

  @override
  String get historySectionThisWeek => 'This week';

  @override
  String get historySectionThisMonth => 'This month';

  @override
  String get historySectionEarlier => 'Earlier';

  @override
  String historySectionItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries',
      one: '1 entry',
    );
    return '$_temp0';
  }

  @override
  String get historySearchHint => 'Search history...';

  @override
  String get historyEmpty => 'No reading history yet';

  @override
  String get historyNoMatch => 'No matching entries';

  @override
  String get historyDeletedToast => 'Entry removed';

  @override
  String get libraryLocalAddedToast => 'Local library added';

  @override
  String get libraryRemovedToast => 'Library removed';

  @override
  String get remoteLibraryAddButton => 'Add remote library';

  @override
  String get remoteLibraryAddedToast => 'Remote library added';

  @override
  String get remoteLibraryUpdatedToast => 'Remote library updated';

  @override
  String get remoteLibraryAddTitle => 'Add Remote library';

  @override
  String get remoteLibraryEditTitle => 'Edit Remote library';

  @override
  String get remoteLibraryFormHint =>
      'Enter the WebDAV root URL and Basic credentials. The password is stored in platform secure storage and never written to the local database.';

  @override
  String get remoteLibraryUrlLabel => 'WebDAV root URL';

  @override
  String get remoteLibraryUrlHint => 'e.g. nas.local/webdav or https://…';

  @override
  String get remoteLibraryUrlRequired => 'WebDAV root URL is required';

  @override
  String get remoteLibraryHttpRequiresAllow =>
      'Turn on “Allow HTTP” before using an http:// URL';

  @override
  String get remoteLibraryUsernameLabel => 'Username';

  @override
  String get remoteLibraryPasswordLabel => 'Password';

  @override
  String get remoteLibraryPasswordEditLabel => 'Password (leave blank to keep)';

  @override
  String get remoteLibraryPasswordKeepHint =>
      'Leave blank to keep the current password';

  @override
  String get remoteLibraryPasswordRequired => 'Password is required';

  @override
  String get remoteLibraryAllowHttpLabel => 'Allow HTTP';

  @override
  String get remoteLibraryAllowHttpOn => 'HTTP allowed (LAN only recommended)';

  @override
  String get remoteLibraryAllowHttpOff => 'HTTPS only (default)';

  @override
  String get remoteLibraryEditAction => 'Edit remote library';

  @override
  String get commonAdd => 'Add';

  @override
  String get notFoundTitle => 'Page not found';

  @override
  String get notFoundHint =>
      'This link may be outdated or the page was removed.';

  @override
  String get notFoundGoHome => 'Back to home';

  @override
  String get notFoundGoLibrary => 'Go to library';

  @override
  String get settingsMasterGroupApp => 'App';

  @override
  String get settingsMasterGroupOther => 'Other';

  @override
  String get settingsMasterGroupLibraryAdmin => 'Library management';

  @override
  String get settingsGroupAppearance => 'Appearance';

  @override
  String get settingsGroupInterface => 'Interface';

  @override
  String get settingsGroupReading => 'Reading';

  @override
  String get settingsGroupLibraryBrowse => 'Library browsing';

  @override
  String get settingsGroupAbout => 'About';

  @override
  String get settingsGroupUpdates => 'Updates';

  @override
  String get settingsGroupStorageAndLogs => 'Storage & logs';

  @override
  String get settingsGroupMetadataBackup => 'Metadata backup';

  @override
  String get settingsSectionReading => 'Reading';

  @override
  String get settingsSectionLibraryBrowse => 'Library & browsing';

  @override
  String get settingsSectionDiagnostics => 'Diagnostics';

  @override
  String get settingsSectionUpdates => 'Updates';

  @override
  String get settingsMetadataBackupAutoGroupTitle => 'Automatic backup';

  @override
  String get settingsMetadataBackupManualGroupTitle => 'Manual backup';

  @override
  String get settingsMetadataBackupAutoToggleLabel =>
      'Back up metadata automatically';

  @override
  String get settingsMetadataBackupAutoToggleDescription =>
      'Keep rotating gzip backups in app data (on by default)';

  @override
  String get settingsMetadataBackupStoragePathLabel => 'Backup folder';

  @override
  String get settingsMetadataBackupStoragePathLoading => 'Loading path…';

  @override
  String get settingsMetadataBackupLastBackupLabel => 'Last backup';

  @override
  String get settingsMetadataBackupLastBackupEmpty => 'No automatic backup yet';

  @override
  String get settingsMetadataBackupNowLabel => 'Back up now';

  @override
  String get settingsMetadataBackupNowDescription =>
      'Write a gzip backup to the app rotation folder';

  @override
  String get settingsMetadataBackupNowSuccess =>
      'Automatic backup folder updated';

  @override
  String settingsMetadataBackupLastBackupAt(String timestamp) {
    return 'Last backup: $timestamp';
  }

  @override
  String get settingsMetadataBackupOpenFolderLabel => 'Open backup folder';

  @override
  String get settingsMetadataBackupOpenFolderDescription =>
      'Reveal the automatic backup directory in your file manager';

  @override
  String get settingsMetadataBackupImportLabel => 'Import metadata';

  @override
  String get settingsMetadataBackupImportDescription =>
      'Restore Comic user metadata from a backup file';

  @override
  String get settingsMetadataBackupImportPickDialogTitle =>
      'Select metadata backup';

  @override
  String get settingsMetadataBackupImportInvalidFile =>
      'Please choose a .hlmeta.json or .hlmeta.json.gz file';

  @override
  String get settingsMetadataBackupImportConfirmTitle =>
      'Import metadata backup?';

  @override
  String get settingsMetadataBackupImportConfirmWarning =>
      'Matching Comics will be overwritten and all metadata fields will be locked. Unmatched entries are skipped.';

  @override
  String get settingsMetadataBackupImportConfirmAction => 'Import';

  @override
  String get settingsMetadataBackupImportManifestSchema => 'Schema version';

  @override
  String get settingsMetadataBackupImportManifestExportedAt => 'Exported at';

  @override
  String get settingsMetadataBackupImportManifestComicCount => 'Comics';

  @override
  String get settingsMetadataBackupImportManifestAppVersion => 'App version';

  @override
  String get settingsMetadataBackupImportRunningTitle => 'Importing metadata';

  @override
  String get settingsMetadataBackupImportRunningBody =>
      'Applying backup to matching Comics…';

  @override
  String get settingsMetadataBackupImportResultTitle => 'Import complete';

  @override
  String get settingsMetadataBackupImportResultApplied => 'Restored';

  @override
  String get settingsMetadataBackupImportResultSkippedNotFound =>
      'Skipped (not found)';

  @override
  String get settingsMetadataBackupImportResultSkippedAmbiguous =>
      'Skipped (ambiguous)';

  @override
  String get settingsMetadataBackupImportResultErrors => 'Errors';

  @override
  String get settingsMetadataBackupImportPreviewRunningTitle =>
      'Previewing matches';

  @override
  String get settingsMetadataBackupImportPreviewRunningBody =>
      'Analyzing how backup entries match Comics in your library…';

  @override
  String get settingsMetadataBackupImportConfirmManifestSection =>
      'Backup file';

  @override
  String get settingsMetadataBackupImportConfirmPreviewSection =>
      'Match preview';

  @override
  String get settingsMetadataBackupImportPreviewWouldApply => 'Will restore';

  @override
  String get settingsMetadataBackupImportPreviewSkippedNotFound => 'Not found';

  @override
  String get settingsMetadataBackupImportPreviewSkippedAmbiguous => 'Ambiguous';

  @override
  String get settingsMetadataBackupImportPreviewOrphanFacets =>
      'New dictionary entries';

  @override
  String get settingsMetadataBackupImportConfirmDetailsTitle => 'Details';

  @override
  String settingsMetadataBackupImportConfirmActionWithCount(int count) {
    return 'Import $count';
  }

  @override
  String get settingsMetadataBackupImportConfirmActionDisabled =>
      'Cannot import';

  @override
  String get settingsMetadataBackupImportPreviewMatchTierPath =>
      'Matched by path';

  @override
  String get settingsMetadataBackupImportPreviewMatchTierLibraryRelative =>
      'Matched by library-relative path';

  @override
  String get settingsMetadataBackupExportLabel => 'Export metadata';

  @override
  String get settingsMetadataBackupExportDescription =>
      'Save Comic user metadata as JSON for off-device safekeeping';

  @override
  String get settingsMetadataBackupExportDialogTitle => 'Export metadata';

  @override
  String get settingsMetadataBackupExportGzipLabel => 'Compress with gzip';

  @override
  String get settingsMetadataBackupExportOrphanFacetsLabel =>
      'Include orphan tags and facets';

  @override
  String get settingsMetadataBackupExportCurrentLibraryLabel =>
      'Current library only';

  @override
  String get settingsMetadataBackupExportConfirm => 'Continue';

  @override
  String get settingsMetadataBackupExportSaveDialogTitle =>
      'Save metadata backup';

  @override
  String settingsMetadataBackupExportSuccess(String fileName) {
    return 'Metadata exported to $fileName';
  }

  @override
  String get settingsDiagnosticModeLabel => 'Verbose diagnostics';

  @override
  String get settingsDiagnosticModeDescriptionEnabled =>
      'On: Dart and Rust write more detailed logs';

  @override
  String get settingsDiagnosticModeDescriptionDisabled =>
      'Temporarily increase log detail to help diagnose issues';

  @override
  String get settingsDiagnosticModeEnabledBadge => 'On';

  @override
  String get settingsExportLogsLabel => 'Export logs';

  @override
  String get settingsExportLogsDescription =>
      'Bundle app and core logs for troubleshooting';

  @override
  String get settingsAutoScanLabel => 'Auto scan';

  @override
  String get settingsSupportedFormatsDescription =>
      'Unchecked formats are removed from the current local library on the next library sync. Comics already in the library remain readable until then.';

  @override
  String get settingsSupportedFormatsGroupTitle => 'Format groups';

  @override
  String get settingsFormatGroupFolder => 'Image folders';

  @override
  String get settingsFormatGroupPdf => 'PDF';

  @override
  String get settingsFormatGroupEpub => 'EPUB';

  @override
  String get settingsFormatGroupArchive => 'Comic archives';

  @override
  String get settingsDisableAllFormatsConfirmTitle => 'Disable all formats?';

  @override
  String get settingsDisableAllFormatsConfirmContent =>
      'After saving, the next library sync will remove every Comic from the current local library. Continue?';

  @override
  String get currentLibraryLabel => 'Current library';

  @override
  String get setCurrentLibrary => 'Set as current library';

  @override
  String get settingsAutoUpdateLabel => 'Automatic updates';

  @override
  String settingsCurrentVersion(String version) {
    return 'Current version v$version';
  }

  @override
  String get settingsCurrentVersionLoading => 'Current version …';

  @override
  String get settingsCheckForUpdatesLabel => 'Check for updates';

  @override
  String get settingsUpdateCheckFailed =>
      'Update check failed. Please try again later.';

  @override
  String get settingsUpdateUpToDate => 'You\'re on the latest version';

  @override
  String get libraryTabComics => 'Comics';

  @override
  String get libraryTabSeries => 'Series';

  @override
  String librarySeriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count series',
      one: '1 series',
    );
    return '$_temp0';
  }

  @override
  String get librarySearchHint => 'Search…';

  @override
  String get librarySearchKeywordEmpty => 'Keyword cannot be empty';

  @override
  String get libraryFilterSortTooltip => 'Filter, group & sort';

  @override
  String libraryFilterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count filters',
      one: '1 filter',
    );
    return '$_temp0';
  }

  @override
  String libraryMoreConditions(int count) {
    return '$count more';
  }

  @override
  String get libraryClearFiltersKeepKeyword =>
      'Clear filters and keep search term';

  @override
  String get libraryFilterSaveFailed =>
      'Could not save filter settings. Try again.';

  @override
  String get libraryRandomSeriesExpired =>
      'The library has changed. Refresh to reshuffle the series.';

  @override
  String get libraryClearAgeWarning => 'Also removes the age restriction';

  @override
  String libraryIncludeSelection(String value) {
    return 'Include $value';
  }

  @override
  String libraryExcludeSelection(String value) {
    return 'Exclude $value';
  }

  @override
  String libraryRemoveSelection(String value) {
    return 'Remove $value';
  }

  @override
  String libraryFilterDictionaryEmpty(String group) {
    return 'No $group available';
  }

  @override
  String libraryFilterDictionaryFailed(String group) {
    return 'Could not load $group';
  }

  @override
  String libraryReloadDictionary(String group) {
    return 'Reload $group';
  }

  @override
  String get librarySortAscending => 'Ascending';

  @override
  String get librarySortDescending => 'Descending';

  @override
  String get libraryFilterSortSemantic => 'Open filter, group & sort';

  @override
  String get libraryPageSizeTooltip => 'Items per page';

  @override
  String get libraryPageSizeSemantic => 'Set items per page';

  @override
  String get libraryScanCancelledToast => 'Scan cancelled';

  @override
  String get libraryScanningDeep => 'Deep scanning…';

  @override
  String get libraryScanning => 'Scanning…';

  @override
  String get librarySyncQueued => 'Queued for sync';

  @override
  String get librarySyncBlocked =>
      'Another library is syncing. Try again later.';

  @override
  String get libraryCancelSyncRun => 'Cancel all syncs';

  @override
  String get libraryCancelScan => 'Cancel scan';

  @override
  String get libraryMoreActions => 'More actions';

  @override
  String get libraryMoreActionsSemantic => 'Open more actions';

  @override
  String get libraryRefresh => 'Refresh';

  @override
  String get libraryScan => 'Scan';

  @override
  String get libraryDeepScan => 'Deep scan';

  @override
  String get syncPlanReviewTitle => 'Review sync changes';

  @override
  String get syncPlanReviewIntro =>
      'Sync updates your library. Matched location changes keep reading history and metadata. Removing a comic from the library does not delete its source files.';

  @override
  String get syncPlanReviewLoading => 'Building sync plan…';

  @override
  String get syncPlanBackground => 'Continue in background';

  @override
  String get syncPlanCancel => 'Cancel generation';

  @override
  String get syncPlanReady => 'Sync plan ready. Tap to review';

  @override
  String get syncPlanDiscard => 'Discard sync plan';

  @override
  String get syncPlanEmpty => 'No changes to sync';

  @override
  String get syncPlanStale =>
      'This sync plan is out of date. Scan again to regenerate it.';

  @override
  String get syncPlanReopen =>
      'You can reopen this plan from the library list on Home.';

  @override
  String get syncPlanReviewAdds => 'To add';

  @override
  String get syncPlanReviewRemoves => 'To remove';

  @override
  String get syncPlanReviewEligibleMigrations => 'Matched location changes';

  @override
  String get syncPlanReviewConfirmedMigrations => 'Confirmed location changes';

  @override
  String get syncPlanReviewPendingAmbiguous => 'Pairs to confirm';

  @override
  String get syncPlanReviewAmbiguousGateHint =>
      'Confirm each pending comic pair before syncing.';

  @override
  String get syncPlanReviewAmbiguousSection => 'Are these the same comic?';

  @override
  String syncPlanReviewAmbiguousDigest(String digest) {
    return 'Matching content ($digest)';
  }

  @override
  String get syncPlanReviewFromPath => 'Current location';

  @override
  String get syncPlanReviewToPath => 'New location';

  @override
  String get syncPlanReviewStatusPending => 'Pending';

  @override
  String get syncPlanReviewStatusConfirmed => 'Confirmed';

  @override
  String get syncPlanReviewStatusRejected => 'Rejected';

  @override
  String get syncPlanReviewConfirmAction => 'Same comic, keep its record';

  @override
  String get syncPlanReviewRejectAction => 'Different comics';

  @override
  String get syncPlanReviewRejectTitle => 'Treat these as different comics?';

  @override
  String get syncPlanReviewRejectBody =>
      'Sync will remove the comic at the current location and add the one at the new location. Reading history and metadata will not carry over.';

  @override
  String get syncPlanReviewRejectConfirm => 'Treat as different';

  @override
  String get syncPlanReviewDetailsTitle => 'View change details';

  @override
  String get syncPlanReviewConfirmSync => 'Confirm sync';

  @override
  String get syncPlanReviewConfirmSyncDisabled => 'Confirm pending pairs first';

  @override
  String get libraryScrollToTop => 'Back to top';

  @override
  String get libraryFilterSection => 'Filter';

  @override
  String get libraryGroupSection => 'Group';

  @override
  String get librarySortSection => 'Sort';

  @override
  String get libraryAgeRestrictionFilter => 'Age restriction';

  @override
  String get libraryMediaTypeFilter => 'Media type';

  @override
  String get librarySerializationStatusFilter => 'Serialization status';

  @override
  String get libraryLanguageFilter => 'Language';

  @override
  String get libraryParodyFilter => 'Parody';

  @override
  String get libraryCharacterFilter => 'Characters';

  @override
  String get libraryTagFilter => 'Tags';

  @override
  String get libraryAuthorFilter => 'Authors';

  @override
  String get libraryOrganizeFilter => 'Organize';

  @override
  String get libraryNeedsMetadataOnlyFilter => 'Needs metadata only';

  @override
  String get libraryMetadataFilterClear => 'Clear';

  @override
  String get libraryMetadataFilterSearchHint => 'Search…';

  @override
  String get libraryMetadataFilterEmpty => 'No matches';

  @override
  String get libraryMetadataFilterIncludeAny => 'Match any';

  @override
  String get libraryMetadataFilterIncludeAll => 'Match all';

  @override
  String get libraryResetAllFilters => 'Reset filters, grouping and sort';

  @override
  String get libraryComingSoon => 'Coming soon';

  @override
  String get libraryComicSortTitle => 'Title';

  @override
  String get libraryComicSortCreatedAt => 'Date added';

  @override
  String get libraryComicSortLastUpdatedAt => 'Last updated';

  @override
  String get libraryComicSortPublishedAt => 'Published date';

  @override
  String get libraryComicSortReadAt => 'Read time';

  @override
  String get libraryComicSortFileSize => 'File size';

  @override
  String get libraryComicSortPageCount => 'Page count';

  @override
  String get libraryExpandBySeries => 'Expand by series';

  @override
  String get libraryGroupBySeries => 'Group by series';

  @override
  String get libraryGroupNone => 'No grouping';

  @override
  String get libraryGroupBySerializationStatus =>
      'Group by serialization status';

  @override
  String get settingsPreferLibraryRootSeriesLabel => 'Pin library root series';

  @override
  String get settingsPreferLibraryRootSeriesDescription =>
      'Keep the library root series at the top of the series list';

  @override
  String get settingsLibraryResourceProbeHintsLabel =>
      'Library resource probe hints';

  @override
  String get settingsLibraryResourceProbeHintsDescription =>
      'When enabled, checks library folders while Home is idle and shows the number of new or changed resources. It never scans resources into the catalog automatically.';

  @override
  String get librarySeriesSortName => 'Name';

  @override
  String get librarySeriesSortComicCount => 'Comic count';

  @override
  String get librarySeriesSortRandom => 'Random';

  @override
  String get libraryPreferLibraryRootSeries => 'Prefer library root series';

  @override
  String get filterAgeUnrestricted => 'All';

  @override
  String get filterAgeAllAges => 'All ages';

  @override
  String get filterAgeR18Only => 'R18 only';

  @override
  String get filterMediaTypePdf => 'PDF';

  @override
  String get filterMediaTypeEpub => 'EPUB';

  @override
  String get filterMediaTypeArchive => 'Archive';

  @override
  String get libraryScanComplete => 'Scan complete';

  @override
  String get libraryDeepScanComplete => 'Deep scan complete';

  @override
  String get libraryScanCompleteNoRoots =>
      'Scan complete: no scan paths configured';

  @override
  String get libraryDeepScanCompleteNoRoots =>
      'Deep scan complete: no scan paths configured';

  @override
  String libraryScanCompleteCleared(int count) {
    return 'Scan complete: removed $count items';
  }

  @override
  String libraryDeepScanCompleteCleared(int count) {
    return 'Deep scan complete: removed $count items';
  }

  @override
  String libraryScanCompleteStats(int added, int removed, int migrated) {
    return 'Scan complete: added $added, removed $removed, migrated $migrated';
  }

  @override
  String libraryDeepScanCompleteStats(int added, int removed, int migrated) {
    return 'Deep scan complete: added $added, removed $removed, migrated $migrated';
  }

  @override
  String libraryStartupScanCompleteStats(int added, int removed, int migrated) {
    return 'Startup scan complete: added $added, removed $removed, migrated $migrated';
  }

  @override
  String get searchEnterKeyword => 'Enter a keyword and press Enter to search';

  @override
  String searchLoadFailed(String error) {
    return 'Failed to load: $error';
  }

  @override
  String get searchBackToLibrary => 'Back to library';

  @override
  String get searchScrollLeft => 'Scroll left';

  @override
  String get searchScrollRight => 'Scroll right';

  @override
  String comicDetailPageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pages',
      one: '1 page',
    );
    return '$_temp0';
  }

  @override
  String get comicDetailAuthors => 'Authors';

  @override
  String get comicDetailTags => 'Tags';

  @override
  String get comicDetailParodies => 'Parody';

  @override
  String get comicDetailCharacters => 'Characters';

  @override
  String get comicDetailResourceInfo => 'Resource info';

  @override
  String get comicDetailResourceFormat => 'Format';

  @override
  String get comicDetailResourceSize => 'Size';

  @override
  String get comicDetailResourcePath => 'Path';

  @override
  String get comicDetailAddedAt => 'Added';

  @override
  String get comicDetailUpdatedAt => 'Updated';

  @override
  String get comicDetailRead => 'Read';

  @override
  String get comicDetailReadIncognito => 'Read incognito';

  @override
  String get comicDetailEditMetadata => 'Edit';

  @override
  String get refreshMetadata => 'Refresh metadata';

  @override
  String get refreshMetadataComicSuccess => 'Metadata refreshed';

  @override
  String get refreshMetadataComicFailed => 'Failed to refresh metadata';

  @override
  String get refreshMetadataBusy =>
      'Library sync or metadata refresh is in progress';

  @override
  String get comicDetailShowInExplorer => 'Open in file explorer';

  @override
  String get comicDetailShowInExplorerFailed =>
      'Could not open this item in File Explorer';

  @override
  String get comicDetailDelete => 'Delete';

  @override
  String get comicDetailDeleteTitle => 'Delete comic?';

  @override
  String comicDetailDeleteLocalConfirm(String title) {
    return '\"$title\" will be removed from the library and its disk resource (file or image folder) will be permanently deleted. This cannot be undone.';
  }

  @override
  String comicDetailDeleteRemoteConfirm(String title) {
    return '\"$title\" will be removed from the library only. Remote resources will not be deleted.';
  }

  @override
  String get comicDetailDeleteLocalAcknowledge =>
      'I understand the disk resource will be permanently deleted';

  @override
  String get comicDetailCancel => 'Cancel';

  @override
  String get comicDetailNotFound => 'Comic not found or removed';

  @override
  String get comicDetailLoadFailedRetry => 'Failed to load. Please retry.';

  @override
  String get comicDetailGoToLibrary => 'Go to library';

  @override
  String get comicDetailSeriesPrev => 'Previous in series';

  @override
  String get comicDetailSeriesPrevSemantic => 'Previous in series';

  @override
  String get comicDetailSeriesCatalog => 'Series catalog';

  @override
  String get comicDetailSeriesNext => 'Next in series';

  @override
  String get comicDetailSeriesNextSemantic => 'Next in series';

  @override
  String get seriesDetailEdit => 'Edit series';

  @override
  String get formSeriesItemSortOrderLabel => 'Sort number';

  @override
  String get formSeriesItemSortOrderHint => 'e.g. 1 or 1.5';

  @override
  String get formSeriesItemSortOrderInvalid => 'Enter a valid number';

  @override
  String get seriesDetailNoComics => 'No comics in this series';

  @override
  String get seriesReorderEnter => 'Reorder this page';

  @override
  String get seriesReorderExit => 'Exit reorder mode';

  @override
  String get seriesReorderSaving => 'Saving order…';

  @override
  String get seriesReorderConflict =>
      'Series changed. Review the latest order and try again.';

  @override
  String get seriesReorderRefreshFailed => 'Order saved. Could not refresh.';

  @override
  String get seriesReorderEarlier => 'Move earlier';

  @override
  String get seriesReorderLater => 'Move later';

  @override
  String seriesReorderSaved(Object position) {
    return 'Order saved at position $position on this page';
  }

  @override
  String get seriesReorderLoadFailed => 'Could not load comics';

  @override
  String get seriesReorderActive => 'Reordering';

  @override
  String get seriesReorderPersistFailed => 'Failed to save comic order';

  @override
  String get seriesDetailComicsLoadFailed => 'Failed to load comic list';

  @override
  String seriesDetailLoadFailed(String error) {
    return 'Failed to load: $error';
  }

  @override
  String get seriesDetailUnknown => 'Unknown series';

  @override
  String seriesDetailNotFound(String name) {
    return 'Series not found: \"$name\"';
  }

  @override
  String seriesDetailVolumeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count volumes',
      one: '1 volume',
    );
    return '$_temp0';
  }

  @override
  String seriesDetailVolumeProgress(int current, int total) {
    return '$current / $total volumes';
  }

  @override
  String seriesDetailPaginationPage(int page, int totalPages) {
    return 'Page $page of $totalPages';
  }

  @override
  String get seriesDetailPaginationFirst => 'First page';

  @override
  String get seriesDetailPaginationPrevious => 'Previous page';

  @override
  String get seriesDetailPaginationNext => 'Next page';

  @override
  String get seriesDetailPaginationLast => 'Last page';

  @override
  String get serializationStatusOngoing => 'Ongoing';

  @override
  String get serializationStatusEnded => 'Completed';

  @override
  String get serializationStatusHiatus => 'Hiatus';

  @override
  String get serializationStatusUnknown => 'Unknown';

  @override
  String get readerSettingsTitle => 'Reading settings';

  @override
  String get readerSettingsGeneral => 'General';

  @override
  String get readerSettingsReadingMode => 'Reading mode';

  @override
  String get readerAutoScroll => 'Auto-scroll';

  @override
  String get readerSecondsPerScreen => 'sec/screen';

  @override
  String get readerStartAutoScroll => 'Start auto-scroll';

  @override
  String get readerPauseAutoScroll => 'Pause auto-scroll';

  @override
  String get readerSettingsAutoPlay => 'Auto-advance';

  @override
  String get readerSettingsAutoPlayMode => 'Advance scope';

  @override
  String get readerSettingsPlayInterval => 'Advance interval';

  @override
  String get readerSettingsSecondsSuffix => 'sec';

  @override
  String get autoPlayModeComicOnce => 'Comic once';

  @override
  String get autoPlayModeComicLoop => 'Comic loop';

  @override
  String get autoPlayModeSeriesOnce => 'Series once';

  @override
  String get autoPlayModeSeriesLoop => 'Series loop';

  @override
  String get readerSettingsPagedOptions => 'Paged mode';

  @override
  String get readerSettingsWebtoonOptions => 'Vertical mode';

  @override
  String get readerSettingsZoomMode => 'Zoom mode';

  @override
  String get readerSettingsPageLayout => 'Page layout';

  @override
  String get readerSettingsPageDirection => 'Reading direction';

  @override
  String get readerSettingsSideMargin => 'Side margins';

  @override
  String get readerSettingsPageGap => 'Page gap';

  @override
  String readerSettingsMarginPercent(int percent) {
    return '$percent%';
  }

  @override
  String get readingModeCategoryPaged => 'Paged';

  @override
  String get readingModeCategoryWebtoon => 'Vertical';

  @override
  String get readingModePaged => 'Paged';

  @override
  String get readingModeWebtoon => 'Vertical';

  @override
  String get readingModeDualPage => 'Dual page';

  @override
  String get readingModePagedSingle => 'Single page';

  @override
  String get readingModePagedDual => 'Dual page';

  @override
  String get readerZoomFitScreen => 'Fit screen';

  @override
  String get readerZoomFitWidth => 'Fit width';

  @override
  String get readerZoomFitHeight => 'Fit height';

  @override
  String get readerZoomSmartFill => 'Smart fill';

  @override
  String get readerZoomOriginalSize => 'Original size';

  @override
  String get pageReadingDirectionLtr => 'Left to right';

  @override
  String get pageReadingDirectionRtl => 'Right to left';

  @override
  String get readerSetComicCover => 'Set current page as comic cover';

  @override
  String get readerSetSeriesCover => 'Set current page as series cover';

  @override
  String get readerCopyPageImage => 'Copy image';

  @override
  String get readerMore => 'More';

  @override
  String get readerMoreSemantic => 'More reading options';

  @override
  String get readerStateNotReady => 'Reader not ready';

  @override
  String get readerCopyPageImageSuccess => 'Image copied';

  @override
  String get readerComicCoverSet => 'Set as comic cover';

  @override
  String readerComicCoverSetFailed(String error) {
    return 'Failed to set comic cover: $error';
  }

  @override
  String get readerSeriesCoverSet => 'Set as series cover';

  @override
  String readerSeriesCoverSetFailed(String error) {
    return 'Failed to set series cover: $error';
  }

  @override
  String get readerBackSemantic => 'Go back';

  @override
  String get readerExitFullscreen => 'Exit fullscreen';

  @override
  String get readerEnterFullscreen => 'Fullscreen';

  @override
  String get readerExitFullscreenSemantic => 'Exit fullscreen';

  @override
  String get readerEnterFullscreenSemantic => 'Enter fullscreen';

  @override
  String get readerOpenSettingsSemantic => 'Open reading settings';

  @override
  String get readerSeriesCatalog => 'Series catalog';

  @override
  String get readerPrevPage => 'Previous page';

  @override
  String get readerNextPage => 'Next page';

  @override
  String get readerDisableAutoPlay => 'Disable auto-advance';

  @override
  String get readerEnableAutoPlay => 'Enable auto-advance';

  @override
  String get readerInvalidParams => 'Invalid reader params: missing comic_id';

  @override
  String get readerSeriesAdvancePrompt =>
      'Turn the page again to go to the next volume';

  @override
  String get readerSeriesRetreatPrompt =>
      'Turn the page again to go to the previous volume';

  @override
  String get readerNoImages => 'No images';

  @override
  String get readerOpenResourceNotFound =>
      'Comic resource not found. It may have been moved or deleted, or its path is stale.';

  @override
  String get readerOpenRemoteUnreachable =>
      'Could not reach the remote library. Check the network and server URL.';

  @override
  String get readerOpenRemoteAuthFailed =>
      'Remote library authentication failed. Check the username and password.';

  @override
  String get readerOpenTimedOut =>
      'Opening timed out. The resource may be unreachable or too slow to respond.';

  @override
  String get readerOpenInvalidContent =>
      'This comic has invalid or empty content.';

  @override
  String get readerOpenLoadFailed => 'Failed to open the reader.';

  @override
  String get readerOpenBackToDetail => 'Back to detail';

  @override
  String get readerViewportPagesFailed => 'Could not load the page list.';

  @override
  String readerPageLoading(int page) {
    return 'Loading page $page';
  }

  @override
  String readerPageLoadFailed(int page) {
    return 'Page $page failed to load';
  }

  @override
  String get readerRetryPage => 'Retry this page';

  @override
  String get metadataTabAuthors => 'Authors';

  @override
  String get metadataTabTags => 'Tags';

  @override
  String get metadataTabParodies => 'Parodies';

  @override
  String get metadataTabCharacters => 'Characters';

  @override
  String get metadataAddAuthor => 'Add author';

  @override
  String get metadataAddTag => 'Add tag';

  @override
  String get metadataAddParody => 'Add parody';

  @override
  String get metadataAddCharacter => 'Add character';

  @override
  String get metadataAdd => 'Add';

  @override
  String get metadataRename => 'Rename';

  @override
  String get metadataMerge => 'Merge';

  @override
  String get metadataMergeConfirmTitle => 'Confirm merge';

  @override
  String metadataMergeConfirmBody(int sourceCount, String target) {
    return 'Merge $sourceCount tags into \"$target\"? Comic attachments from the source tags move to the target, and the source tags are deleted.';
  }

  @override
  String get metadataMergeConfirmDontAskAgain => 'Don\'t ask again';

  @override
  String get metadataMergeCompletedToast => 'Merge complete';

  @override
  String metadataMergeSelectionLabel(int count) {
    return 'Merge $count';
  }

  @override
  String get metadataDelete => 'Delete';

  @override
  String get metadataMoreActions => 'More actions';

  @override
  String get metadataAllAuthors => 'All authors';

  @override
  String get metadataAllTags => 'All tags';

  @override
  String get metadataAllParodies => 'All parodies';

  @override
  String get metadataAllCharacters => 'All characters';

  @override
  String metadataTotalCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String metadataAuthorCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count authors',
      one: '1 author',
    );
    return '$_temp0';
  }

  @override
  String metadataTagCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tags',
      one: '1 tag',
    );
    return '$_temp0';
  }

  @override
  String metadataParodyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count parodies',
      one: '1 parody',
    );
    return '$_temp0';
  }

  @override
  String metadataCharacterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count characters',
      one: '1 character',
    );
    return '$_temp0';
  }

  @override
  String get navRailExpand => 'Expand navigation';

  @override
  String get navRailCollapse => 'Collapse navigation';

  @override
  String paginationPageSemantic(int page) {
    return 'Page $page';
  }

  @override
  String get metadataRenameAuthor => 'Rename author';

  @override
  String get metadataRenameTag => 'Rename tag';

  @override
  String get metadataRenameParody => 'Rename parody';

  @override
  String get metadataRenameCharacter => 'Rename character';

  @override
  String get metadataNewName => 'New name';

  @override
  String get metadataRenameAuthorHint => 'Enter a new author name…';

  @override
  String get metadataRenameTagHint => 'Enter a new tag name…';

  @override
  String get metadataRenameParodyHint => 'Enter a new parody name…';

  @override
  String get metadataRenameCharacterHint => 'Enter a new character name…';

  @override
  String get metadataNameLabel => 'Name';

  @override
  String get metadataAddAuthorHint => 'Enter author name…';

  @override
  String get metadataAddTagHint => 'Enter tag name…';

  @override
  String get metadataAddParodyHint => 'Enter parody name…';

  @override
  String get metadataAddCharacterHint => 'Enter character name…';

  @override
  String get metadataAuthorDeletedToast => 'Author deleted';

  @override
  String get metadataTagDeletedToast => 'Tag deleted';

  @override
  String get metadataParodyDeletedToast => 'Parody deleted';

  @override
  String get metadataCharacterDeletedToast => 'Character deleted';

  @override
  String get metadataAuthorsEmptyTitle => 'No authors yet';

  @override
  String get metadataAuthorsEmptyHint => 'Add, rename, or delete authors here.';

  @override
  String get metadataTagsEmptyTitle => 'No tags yet';

  @override
  String get metadataTagsEmptyHint => 'Add, rename, or delete tags here.';

  @override
  String get metadataParodiesEmptyTitle => 'No parodies yet';

  @override
  String get metadataParodiesEmptyHint =>
      'Add, rename, or delete parodies here.';

  @override
  String get metadataCharactersEmptyTitle => 'No characters yet';

  @override
  String get metadataCharactersEmptyHint =>
      'Add, rename, or delete characters here.';

  @override
  String get metadataAuthorsNoMatchTitle => 'No matching authors';

  @override
  String get metadataTagsNoMatchTitle => 'No matching tags';

  @override
  String get metadataParodiesNoMatchTitle => 'No matching parodies';

  @override
  String get metadataCharactersNoMatchTitle => 'No matching characters';

  @override
  String get metadataSearchNoMatchHint =>
      'Try another keyword, or clear the search';

  @override
  String get metadataAttachedComicsCaption => 'Attached comics';

  @override
  String get metadataLoadingMore => 'Loading more…';

  @override
  String get metadataLoadMore => 'Load more';

  @override
  String get metadataListEnd => 'All items loaded';

  @override
  String get metadataDeleteAllTags => 'Delete all';

  @override
  String get metadataTagsDeletedAllToast => 'All tags deleted';

  @override
  String get metadataImportTagDictionaryMenuLabel => 'Import tag dictionary';

  @override
  String get metadataImportTagDictionaryPickDialogTitle =>
      'Choose tag dictionary JSON';

  @override
  String get metadataImportTagDictionaryInvalidFile =>
      'Please choose a valid JSON tag dictionary file';

  @override
  String get metadataImportTagDictionaryDialogTitle => 'Import tag dictionary';

  @override
  String get metadataImportTagDictionaryDialogBody =>
      'Downloading the tag dictionary and updating global tags…';

  @override
  String get metadataImportTagDictionaryDialogBodyLocal =>
      'Updating global tags…';

  @override
  String metadataImportTagDictionarySummary(
    int added,
    int skippedExisting,
    int skippedFiltered,
  ) {
    return 'Added $added, skipped existing $skippedExisting, skipped filtered/empty/deduped $skippedFiltered';
  }

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonToggleOn => 'On';

  @override
  String get commonToggleOff => 'Off';

  @override
  String get commonSave => 'Save';

  @override
  String get commonSaveChanges => 'Save changes';

  @override
  String get commonClose => 'Close';

  @override
  String get commonRefresh => 'Refresh';

  @override
  String get commonConfirm => 'Confirm';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonRemove => 'Remove';

  @override
  String get commonClear => 'Clear';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonOk => 'OK';

  @override
  String get commonLoadFailed => 'Failed to load';

  @override
  String get commonBack => 'Back';

  @override
  String get commonSavedToast => 'Saved';

  @override
  String get commonSaveFailedToast => 'Save failed';

  @override
  String get dialogEditSeriesTitle => 'Edit series';

  @override
  String get dialogEditMetadataTitle => 'Edit metadata';

  @override
  String get dialogEditMetadataTabGeneral => 'General';

  @override
  String get dialogEditMetadataTabAuthorsTags => 'Authors & tags';

  @override
  String get dialogEditMetadataTabFieldLocks => 'Field locks';

  @override
  String get dialogEditMetadataTabContent => 'Content';

  @override
  String get smartFacetMatchToggleLabel => 'Smart match';

  @override
  String get smartFacetMatchHintTooltip => 'Suggested by smart match';

  @override
  String get formSeriesNameLabel => 'Series name';

  @override
  String get formSeriesSerializationStatusLabel => 'Serialization status';

  @override
  String get formSeriesTotalCountLabel => 'Total volumes';

  @override
  String get formSeriesTotalCountHint => 'Leave blank to unset';

  @override
  String get formComicTitleLabel => 'Title';

  @override
  String get formComicTitleHint => 'Edit comic title';

  @override
  String get formComicDescriptionLabel => 'Description';

  @override
  String get formComicDescriptionHint => 'Add a description…';

  @override
  String get formPublishedDateLabel => 'Published date';

  @override
  String get formLanguagesLabel => 'Language';

  @override
  String get comicLanguageChinese => 'Chinese';

  @override
  String get comicLanguageJapanese => 'Japanese';

  @override
  String get comicLanguageEnglish => 'English';

  @override
  String get comicLanguageKorean => 'Korean';

  @override
  String get comicLanguageSpanish => 'Spanish';

  @override
  String get comicLanguageOther => 'Other';

  @override
  String get formAgeRestrictionLabel => 'Age restriction';

  @override
  String get formDatePickerHint => 'Select published date';

  @override
  String get formDatePickerHelp => 'Select published date';

  @override
  String get formDateFieldLabel => 'Date';

  @override
  String get formDateFieldHint => 'Year / month / day';

  @override
  String get formDateInvalidFormat => 'Invalid date format';

  @override
  String get formDateOutOfRange => 'Date out of range';

  @override
  String get formDateClearTooltip => 'Clear date';

  @override
  String get formAuthorSelectPlaceholder => 'Select or enter author…';

  @override
  String get formAuthorListLoadFailed => 'Failed to load authors';

  @override
  String get formAuthorEmptyCatalog => 'No authors yet';

  @override
  String get formAuthorEmptyRemaining => 'No more options';

  @override
  String get formParodySelectPlaceholder => 'Select or enter parody…';

  @override
  String get formParodyListLoadFailed => 'Failed to load parodies';

  @override
  String get formParodyEmptyCatalog => 'No parodies yet';

  @override
  String get formParodyEmptyRemaining => 'No more options';

  @override
  String get formCharacterSelectPlaceholder => 'Select or enter character…';

  @override
  String get formCharacterListLoadFailed => 'Failed to load characters';

  @override
  String get formCharacterEmptyCatalog => 'No characters yet';

  @override
  String get formCharacterEmptyRemaining => 'No more options';

  @override
  String get formTagSelectPlaceholder => 'Select or enter tag…';

  @override
  String get formTagListLoadFailed => 'Failed to load tags';

  @override
  String get formTagEmptyCatalog => 'No tags yet';

  @override
  String get formTagEmptyRemaining => 'No more options';

  @override
  String get scanDialogTitle => 'Scan library';

  @override
  String get scanBackgroundAction => 'Scan in background';

  @override
  String get scanPreparing => 'Preparing…';

  @override
  String get scanGeneratingThumbnails => 'Generating thumbnails…';

  @override
  String scanProgressSimple(int done, int total) {
    return '$done / $total';
  }

  @override
  String scanProgressWithFailed(int done, int total, int failed) {
    return '$done / $total · $failed failed';
  }

  @override
  String get scanSyncing => 'Syncing…';

  @override
  String get scanWritingDb => 'Writing to database…';

  @override
  String get scanClearingLibrary => 'Clearing library…';

  @override
  String get scanScanningFiles => 'Scanning files…';

  @override
  String scanAcceptedFilesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files accepted',
      one: '1 file accepted',
    );
    return '$_temp0';
  }

  @override
  String get scanComplete => 'Sync complete';

  @override
  String get scanFailed => 'Sync failed';

  @override
  String get scanCancelled => 'Scan cancelled';

  @override
  String scanBackgroundThumbnails(int done, int total, String failedSuffix) {
    return 'Generating thumbnails in background $done / $total$failedSuffix';
  }

  @override
  String scanThumbnailFailedSuffix(int count) {
    return ' · $count thumbnails failed';
  }

  @override
  String get scanDoneNoRoots =>
      'No valid paths configured; library is empty. Sync finished.';

  @override
  String get scanDoneCleared => 'Existing comic data cleared.';

  @override
  String scanDoneStats(int removed, int added, int kept, String thumbSuffix) {
    return 'Sync complete · removed $removed · added $added · kept $kept$thumbSuffix';
  }

  @override
  String updateNewVersionTitle(String version) {
    return 'New version v$version';
  }

  @override
  String updatePublishedOn(String date) {
    return 'Released $date';
  }

  @override
  String get updateRemindLater => 'Later';

  @override
  String get updateViewDetails => 'View details';

  @override
  String get updateNow => 'Update';

  @override
  String get updateManualDownloadToast =>
      'Download the installer for your system manually';

  @override
  String get updateDownloadingTitle => 'Downloading update';

  @override
  String get updateDownloadFailed => 'Download failed. Please retry.';

  @override
  String get confirmDeleteTagsTitle => 'Confirm deletion';

  @override
  String confirmDeleteTagsContent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Delete $count tags and remove them from all comics. This cannot be undone.',
      one: 'Delete 1 tag and remove it from all comics. This cannot be undone.',
    );
    return '$_temp0';
  }

  @override
  String get confirmDeleteNamedFacetTitle => 'Confirm deletion';

  @override
  String confirmDeleteNamedFacetContent(String name, int count) {
    return 'This will delete \"$name\" and detach it from $count comics. This cannot be undone.';
  }

  @override
  String homeLibraryDeleteConfirmTitle(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String get homeLibraryDeleteConfirmBody =>
      'This will remove the library from the app. Comic files stay in place.';

  @override
  String get homeLibraryDeleteConfirmAcknowledge =>
      'I understand comic files will not be deleted';

  @override
  String get homeLibraryManagementSectionTitle => 'My libraries';

  @override
  String homeLibraryManagementCountSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count libraries',
      one: '1 library',
      zero: 'No libraries',
    );
    return '$_temp0';
  }

  @override
  String get homeLibraryLastSyncLabel => 'Last sync';

  @override
  String get homeLibraryScanInProgressHint => 'Scanning…';

  @override
  String get homeLibraryMetadataRefreshInProgressHint => 'Refreshing metadata…';

  @override
  String homeLibrarySyncWarningHint(int staleDays) {
    return 'Not synced for $staleDays days';
  }

  @override
  String get homeLibrarySyncRecommendedHint => 'Sync recommended';

  @override
  String get homeLibraryUnreachableHint => 'Remote library unreachable';

  @override
  String get confirmClearHistoryTitle => 'Confirm clear';

  @override
  String get confirmClearHistoryContent =>
      'All reading history will be cleared. This cannot be undone.';

  @override
  String get breadcrumbReturnLibrary => 'Back to library';

  @override
  String breadcrumbReturnLibraryWithTrail(String trail) {
    return 'Back to library, current: $trail';
  }

  @override
  String get diagnosticModeBannerMessage =>
      'Diagnostic mode on · logging extra detail';

  @override
  String get diagnosticModeDisable => 'Turn off';

  @override
  String get sidebarCollapse => 'Collapse sidebar';

  @override
  String get sidebarExpand => 'Expand sidebar';

  @override
  String get filterAdvancedTitle => 'Advanced filters';

  @override
  String filterResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results',
      one: '1 result',
    );
    return '$_temp0';
  }

  @override
  String get sortAndViewTitle => 'Sort & view';

  @override
  String get contentRatingUnknown => 'Unknown';

  @override
  String get contentRatingSafe => 'All ages';

  @override
  String get contentRatingR18 => 'NSFW';

  @override
  String get relativeTimeJustNow => 'Just now';

  @override
  String relativeTimeMinutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes ago',
      one: '1 minute ago',
    );
    return '$_temp0';
  }

  @override
  String relativeTimeHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours ago',
      one: '1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String relativeTimeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days ago',
      one: '1 day ago',
    );
    return '$_temp0';
  }

  @override
  String readingProgressPage(int page) {
    return 'Page $page';
  }

  @override
  String readingProgressPageOfTotal(int current, int total) {
    return '$current/$total';
  }

  @override
  String get historyGoToComicDetail => 'Go to comic details';

  @override
  String get historyDeleteRecord => 'Delete';

  @override
  String bootstrapStartupFailed(String error) {
    return 'Startup failed: $error';
  }

  @override
  String get catalogSelectionEnter => 'Select comics';

  @override
  String get catalogSelectionExit => 'Cancel';

  @override
  String get catalogSelectionSelectPage => 'Select page';

  @override
  String get catalogSelectionClear => 'Clear selection';

  @override
  String get catalogSelectionEditMetadata => 'Edit metadata';

  @override
  String catalogSelectionSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String bulkEditMetadataTitle(int count) {
    return 'Bulk edit · $count comics';
  }

  @override
  String get bulkEditMetadataConfirmTitle => 'Save bulk changes?';

  @override
  String bulkEditMetadataConfirmBody(int comicCount, int fieldCount) {
    return 'Apply $fieldCount enabled field(s) to $comicCount comics.';
  }

  @override
  String get bulkEditMetadataFieldTags => 'Tags';

  @override
  String get bulkEditMetadataFieldAuthors => 'Authors';

  @override
  String get bulkEditMetadataFieldLanguages => 'Languages';

  @override
  String get bulkEditMetadataFieldParodies => 'Parodies';

  @override
  String get bulkEditMetadataFieldCharacters => 'Characters';

  @override
  String get bulkEditMetadataFieldContentRating => 'Content rating';

  @override
  String get bulkEditMetadataFieldDescription => 'Description';

  @override
  String get bulkEditMetadataFieldPublishedAt => 'Published date';

  @override
  String get bulkEditMetadataOpClear => 'Clear';

  @override
  String get seriesDetailEditMembersMetadata => 'Bulk edit metadata';

  @override
  String get bulkEditMetadataOpAdd => 'Add';

  @override
  String get bulkEditMetadataOpRemove => 'Remove';

  @override
  String get bulkEditMetadataOpReplace => 'Replace';

  @override
  String get bulkEditMetadataMixedValues => 'Mixed values';

  @override
  String get bulkEditMetadataOperationLabel => 'Operation';

  @override
  String get bulkEditMetadataCancelBatch => 'Cancel bulk edit';

  @override
  String bulkEditMetadataBusy(int count) {
    return 'Bulk editing $count comics…';
  }

  @override
  String bulkEditMetadataBatchDone(int succeeded, int failed, int unchanged) {
    return 'Bulk edit done: $succeeded updated, $failed failed, $unchanged unchanged';
  }

  @override
  String bulkEditMetadataBatchCancelled(
    int succeeded,
    int failed,
    int unchanged,
  ) {
    return 'Bulk edit cancelled ($succeeded updated, $failed failed, $unchanged unchanged)';
  }

  @override
  String get bulkEditMetadataSelectFieldHint =>
      'Select a field on the left to edit';

  @override
  String bulkEditMetadataFieldSummaryCount(String opLabel, int count) {
    return '$opLabel · $count item(s)';
  }

  @override
  String get bulkEditMetadataFieldSummaryReplace => 'Replace';

  @override
  String get bulkEditMetadataFieldSummaryClear => 'Clear';

  @override
  String get navTrash => 'Trash';

  @override
  String get readerOpenComicTrashed =>
      'This comic has been deleted. Restore it to read.';

  @override
  String comicTrashConfirmContent(String title) {
    return '\"$title\" will be moved to Trash. You can restore it from there at any time.';
  }

  @override
  String get comicTrashedToast => 'Moved to Trash';

  @override
  String trashPageSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count comics · restore or delete permanently',
      one: '1 comic · restore or delete permanently',
    );
    return '$_temp0';
  }

  @override
  String get trashEmptyTitle => 'Trash is empty';

  @override
  String get trashEmptyDescription =>
      'Deleted comics are kept in Trash first. You can restore them or delete them permanently.';

  @override
  String get trashRestore => 'Restore';

  @override
  String get trashPurge => 'Delete permanently';

  @override
  String get trashPurgeAll => 'Delete all';

  @override
  String get trashRestoreAll => 'Restore all';

  @override
  String get trashRestoreSelected => 'Restore selected';

  @override
  String get trashPurgeSelected => 'Delete selected';

  @override
  String trashSelectedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selected',
    );
    return '$_temp0';
  }

  @override
  String trashDeletedAt(String time) {
    return 'Deleted $time';
  }

  @override
  String get trashBadgeLocal => 'Local';

  @override
  String get trashBadgeRemote => 'Remote';

  @override
  String trashRestoredToast(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Restored $count comics',
      one: 'Restored 1 comic',
    );
    return '$_temp0';
  }

  @override
  String trashPurgeSucceededToast(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Permanently deleted $count comics',
      one: 'Permanently deleted 1 comic',
    );
    return '$_temp0';
  }

  @override
  String trashPurgePartialToast(int succeeded, int failed) {
    return 'Permanently deleted $succeeded; $failed failed and remain in Trash';
  }

  @override
  String trashPurgeFailedToast(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count comics could not be deleted and remain in Trash',
      one: '1 comic could not be deleted and remains in Trash',
    );
    return '$_temp0';
  }

  @override
  String get comicPurgeTitle => 'Delete comics permanently?';

  @override
  String comicPurgeLocalBatchConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count comics will be removed from the library and their resources on disk (files or image folders) permanently deleted. This cannot be undone.',
      one: '1 comic will be removed from the library and its resource on disk (file or image folder) permanently deleted. This cannot be undone.',
    );
    return '$_temp0';
  }

  @override
  String comicPurgeRemoteBatchConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count remote comics will be removed from the library only. Remote resources are not deleted.',
      one: '1 remote comic will be removed from the library only. Remote resources are not deleted.',
    );
    return '$_temp0';
  }

  @override
  String comicPurgeMixedConfirm(int localCount, int remoteCount) {
    return '$localCount local comics will have their files on disk permanently deleted; $remoteCount remote comics will be removed from the library only (remote resources are not deleted). This cannot be undone.';
  }

  @override
  String get comicPurgeRemoteAcknowledge =>
      'I understand this will permanently remove them from the library and cannot be undone';

  @override
  String get comicPurgeImpactSection => 'Impact preview';

  @override
  String get comicPurgeImpactLocalCount => 'Local comics';

  @override
  String get comicPurgeImpactRemoteCount => 'Remote comics';

  @override
  String get comicPurgeImpactDiskSize => 'Disk resource total size';

  @override
  String comicPurgeImpactDiskSizeWithUnknown(String size, int unknownCount) {
    return '$size ($unknownCount with unknown size)';
  }

  @override
  String comicPurgeImpactDiskSizePartial(String size) {
    return '$size (from loaded items only)';
  }

  @override
  String comicPurgeImpactDiskSizePartialWithUnknown(
    String size,
    int unknownCount,
  ) {
    return '$size (from loaded items only; $unknownCount with unknown size)';
  }

  @override
  String get comicPurgeImpactPaths => 'Affected paths';

  @override
  String comicPurgeImpactPathsMore(int count) {
    return '$count more not listed';
  }

  @override
  String get authorDetailTitle => 'Author';

  @override
  String get authorDetailVerified => 'Verified author';

  @override
  String get authorDetailAddLink => 'Add link';

  @override
  String get authorDetailLinkPasteHint => 'Link';

  @override
  String get authorDetailOpeningFilePicker => 'Opening file picker…';

  @override
  String get authorDetailUploadingImage => 'Uploading image…';

  @override
  String get authorDetailPlatformPixiv => 'Pixiv';

  @override
  String get authorDetailPlatformX => 'X';

  @override
  String get authorDetailPlatformPatreon => 'Patreon';

  @override
  String get authorDetailPlatformFanbox => 'FANBOX';

  @override
  String get authorDetailPlatformDiscord => 'Discord';

  @override
  String get authorDetailPlatformOther => 'Other';

  @override
  String get authorDetailDeleteLink => 'Delete link';

  @override
  String authorDetailDeleteLinkConfirm(String label) {
    return 'Delete link \"$label\"?';
  }

  @override
  String authorDetailLinkTooltip(String url) {
    return '$url';
  }

  @override
  String authorDetailComicsSection(int count) {
    return 'Comics · $count';
  }

  @override
  String get authorDetailComicsEmpty => 'No comics yet';

  @override
  String get authorDetailViewInSearch => 'View in search';

  @override
  String get authorDetailRename => 'Rename';

  @override
  String get authorDetailEditTitle => 'Edit author';

  @override
  String get authorDetailDisplayNameLabel => 'Name';

  @override
  String get authorDetailNameEmpty => 'Display name cannot be empty';

  @override
  String get authorDetailNameDuplicate =>
      'Another author already uses this display name';

  @override
  String get authorDetailLinksSection => 'Links';

  @override
  String get authorDetailImageReadFailed => 'Could not read the selected image';

  @override
  String get authorDetailInvalidUrl =>
      'Enter an absolute http:// or https:// URL with a host';

  @override
  String get authorDetailInvalidProfileUrl =>
      'Creative platform links must be a profile page URL';

  @override
  String get authorDetailOpenLinkFailed => 'Could not open the link';

  @override
  String get mediaTitle => 'Media';

  @override
  String get mediaSubtitle => 'View storage space and maintenance status.';

  @override
  String get mediaCountHelp => 'How counts are calculated';

  @override
  String get mediaCountExplainer =>
      'Catalog entries are visible Comics or Image sets. Resources are deduplicated by identity. File counts exclude archive contents; image pages include pages within resources. Counts exclude Comic trash. Resource size sums known values only: unknown sizes are not zero, and this is not exact disk usage.';

  @override
  String get mediaCheckHelp => 'About resource checks';

  @override
  String get mediaAnalysisRefreshFailed =>
      'Resource overview could not be refreshed. Previously loaded statistics are shown.';

  @override
  String get mediaAnalysisSection => 'Resource overview';

  @override
  String get mediaCatalogEntryCount => 'Catalog entry count';

  @override
  String get mediaObservationExplainer =>
      'Only Check updates resource observations. Library sync does not refresh these results. Checking records resource status without changing the catalog or deleting files.';

  @override
  String get mediaUnclassifiedSection => 'Unclassified resource';

  @override
  String get mediaUnclassifiedTitle => 'Unclassified resources';

  @override
  String mediaUnclassifiedCaption(String rootCount, String underSetCount) {
    return 'Library root $rootCount · under Image sets $underSetCount (not counted in Catalog entry count)';
  }

  @override
  String get mediaUnclassifiedNoImageSetLibraries =>
      'No Local Image set library yet.';

  @override
  String get mediaImageSetTrashSection => 'Image set trash';

  @override
  String get mediaImageSetTrashTitle => 'Image set trash';

  @override
  String get mediaImageSetTrashCaption =>
      'Count of trashed Image sets; Media does not run cleanup or purge.';

  @override
  String get mediaResourceCount => 'Resources';

  @override
  String get mediaFileCount => 'Files';

  @override
  String get mediaImagePageCount => 'Image pages';

  @override
  String get mediaResourceTotalSize => 'Known resource total size';

  @override
  String get mediaStorageUnavailable => 'Volume capacity unavailable';

  @override
  String get mediaStorageUnavailableCaption =>
      'Capacity could not be read for these libraries. Their existing resource statistics are still shown.';

  @override
  String get mediaStorageCapacityUnavailable =>
      'Volume capacity is unavailable. Existing resource statistics are still shown.';

  @override
  String get mediaStorageRetry => 'Retry volume capacity';

  @override
  String get mediaStorageRemoteLibraries => 'Remote libraries';

  @override
  String get mediaStorageRemoteCaption =>
      'Resource statistics only; remote disk capacity is not included.';

  @override
  String get mediaStorageLibrarySizes => 'Known resource sizes by library';

  @override
  String mediaStorageTotal(String size) {
    return 'Total $size';
  }

  @override
  String mediaStorageUsed(String size) {
    return 'Used $size';
  }

  @override
  String mediaStorageAvailable(String size) {
    return 'Available $size';
  }

  @override
  String mediaStorageKnownSize(String size) {
    return 'Known $size';
  }

  @override
  String get mediaStorageSection => 'Storage';

  @override
  String get mediaStorageCaption =>
      'Resource sizes include known values, not exact disk usage. Volume space comes from system capacity queries.';

  @override
  String get mediaStorageEmpty =>
      'No media libraries to show storage information for.';

  @override
  String mediaStorageVolumeSummary(String used, String total) {
    return '$used / $total';
  }

  @override
  String mediaStorageLibraryTooltip(String name, String size, String percent) {
    return '$name: $size ($percent%)';
  }

  @override
  String mediaStorageOtherTooltip(String size, String percent) {
    return 'Other volume use: $size ($percent%)';
  }

  @override
  String mediaStorageFreeTooltip(String size, String percent) {
    return 'Available: $size ($percent%)';
  }

  @override
  String mediaRemoteResourceSize(String size) {
    return 'Remote library resource size: $size';
  }

  @override
  String mediaResourceSizeUnknown(int count) {
    return '$count with unknown size';
  }

  @override
  String mediaLastChecked(String time) {
    return 'Last checked: $time';
  }

  @override
  String get mediaLastCheckedNever => 'Not checked yet';

  @override
  String get mediaObservationCached =>
      'Results from the last check, not a live scan.';

  @override
  String get mediaCheckAction => 'Check';

  @override
  String get mediaReconciliationSection => 'Resource check';

  @override
  String get mediaFindingUnchecked => 'Unchecked';

  @override
  String get mediaFindingMissing => 'Missing resource';

  @override
  String get mediaFindingChanged => 'Resource changed';

  @override
  String get mediaFindingInaccessible => 'Inaccessible';

  @override
  String get mediaChecking => 'Checking…';

  @override
  String get mediaCheckFailed => 'Check failed. Try again.';

  @override
  String get writebackTitle => 'Automatically write metadata to original files';

  @override
  String get writebackDescription =>
      'Write in-app metadata into original Comic resources. Enabling also processes existing Comics. Archives may be rewritten and other software can read this information. Failures retry automatically.';

  @override
  String get writebackConfirmTitle => 'Allow changes to original resources?';

  @override
  String get writebackEnable => 'Enable automatic writing';

  @override
  String get writebackDisabled => 'Disabled';

  @override
  String get writebackPending => 'Pending';

  @override
  String get writebackProcessing => 'Processing';

  @override
  String get writebackCompleted => 'Completed';

  @override
  String get writebackFailed => 'Failed';

  @override
  String get writebackUnsupported => 'Unsupported on this build';

  @override
  String get writebackFailure => 'Could not save file metadata writing setting';

  @override
  String get mediaResourceTotal => 'Comic resources';

  @override
  String mediaLocalScope(int count) {
    return 'Across $count local libraries';
  }

  @override
  String get mediaWritten => 'Written to files';

  @override
  String get mediaWrittenCaption =>
      'Current metadata saved to original resources';

  @override
  String get mediaNotEnabled => 'Automatic writing off';

  @override
  String get mediaNotEnabledCaption =>
      'Resources in libraries with automatic writing disabled';

  @override
  String get mediaWritingOverview => 'Write metadata to Comic files';

  @override
  String get mediaWritingIntro =>
      'This summarizes automatic writes; it does not compare each field in the source file live.';

  @override
  String get mediaWritingScopeDescription =>
      'Choose which local libraries participate below.';

  @override
  String get mediaWritingCompletedPercentLabel =>
      'Writable resources completed';

  @override
  String mediaWritingCompletedOf(String completed, String writable) {
    return '$completed / $writable';
  }

  @override
  String mediaWritingRemaining(String count) {
    return '$count resources still need completion';
  }

  @override
  String get mediaWritingNoWritableResources =>
      'There are no writable resources right now.';

  @override
  String get mediaWritingNoLocalLibraries =>
      'There are no local libraries with writeback activity to summarize.';

  @override
  String get mediaWritingNoResources =>
      'There are no resources to write in the local libraries.';

  @override
  String get mediaWritingAllDisabled =>
      'Automatic writing is disabled for every local library.';

  @override
  String get mediaWritingAllUnsupported =>
      'Resources in enabled libraries do not support automatic writing.';

  @override
  String get mediaWritingProcessing => 'Processing';

  @override
  String get mediaWritingProcessingCaption => 'Waiting or currently writing';

  @override
  String get mediaWritingNeedsAttention => 'Needs attention';

  @override
  String get mediaWritingCompletedCaption =>
      'Latest automatic writeback succeeded';

  @override
  String mediaEnabledScope(int enabled, int total) {
    return 'Enabled for $enabled of $total local libraries';
  }

  @override
  String get mediaPendingCaption => 'Waiting for automatic writing';

  @override
  String get mediaProcessingCaption => 'Writing metadata to original resources';

  @override
  String get mediaFailedCaption =>
      'Will retry automatically while the app is active';

  @override
  String get mediaUnsupportedCaption =>
      'Resources the current version cannot write to';

  @override
  String get mediaLibrarySettings => 'Choose local libraries';

  @override
  String get mediaAutomaticInfo =>
      'Automatic writing is off by default. When enabled, in-app metadata is written to local Comic files. Jobs and retries run while the app is active.';

  @override
  String get mediaNoLocalLibraries =>
      'Add a local library to enable automatic writing here.';

  @override
  String get mediaRefreshFailed =>
      'Could not update the overview. Showing the last available counts.';

  @override
  String get ingestTitle => 'Import archive';

  @override
  String get ingestPickArchive => 'Archive';

  @override
  String get ingestPickTarget => 'Target image set';

  @override
  String get ingestNoArchives => 'No archives to import';

  @override
  String artworkPageCount(int count) {
    return '$count pages';
  }

  @override
  String get artworkEmptyAllTrashed =>
      'All artworks in this image set are in the trash';

  @override
  String get artworkEmptyAllTrashedHint =>
      'Restore them from the trash area of this image set';

  @override
  String get artworkEmptyNoArtworks =>
      'Images are not organized into artworks yet';

  @override
  String get artworkEmptyNoArtworksHint =>
      'Run a library sync to organize artworks';

  @override
  String imageSetFacetMore(int count) {
    return 'More ($count)';
  }

  @override
  String get imageSetFacetLess => 'Less';

  @override
  String get imageSetReadAll => 'Read all';

  @override
  String get artworkReadThis => 'Read this artwork';

  @override
  String get artworkTrash => 'Move to trash';

  @override
  String artworkTrashConfirmContent(String title) {
    return '\"$title\" will be moved to the trash and can be restored from this image set\'s trash area.';
  }

  @override
  String get artworkTrashedToast => 'Artwork moved to trash';

  @override
  String get artworkEdit => 'Edit artwork';

  @override
  String get artworkSelectEnter => 'Select';

  @override
  String get artworkSelectExit => 'Exit selection';

  @override
  String artworkSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String artworkSelectTrashConfirmContent(int count) {
    return 'Move $count artworks to the trash? They can be restored from this image set\'s trash area.';
  }

  @override
  String artworkSelectTrashedToast(int count) {
    return 'Moved $count artworks to trash';
  }

  @override
  String get artworkMerge => 'Merge';

  @override
  String get artworkMergeNeedTwo => 'Select at least 2 artworks to merge';

  @override
  String get artworkMergeConfirmTitle => 'Merge artworks?';

  @override
  String artworkMergeConfirmContent(int count) {
    return 'Merge $count artworks into the first selected one: the other artworks\' pages and tags move into it, and the other artworks are removed.';
  }

  @override
  String get artworkMergedToast => 'Artworks merged';

  @override
  String get imageSetTrashSectionTitle => 'Trash';

  @override
  String get imageSetTrashArtworkTrashed => 'Artwork in trash';

  @override
  String imageSetTrashPagesCount(int count) {
    return '$count pages in trash';
  }

  @override
  String get imageSetTrashRestore => 'Restore';

  @override
  String get imageSetTrashPurge => 'Delete permanently';

  @override
  String get imageSetTrashPurgeConfirmTitle => 'Delete permanently?';

  @override
  String imageSetTrashPurgeConfirmContent(int count) {
    return 'Permanently delete $count pages and their files on disk. This cannot be undone.';
  }

  @override
  String get imageSetTrashPurgeDisabled =>
      'Resource mutation is off, so permanent deletion (which removes files on disk) is unavailable. Enable \"Allow resource mutation\" in library settings.';

  @override
  String get imageSetTrashRestoredToast => 'Restored';

  @override
  String get imageSetTrashPurgedToast => 'Permanently deleted';

  @override
  String get imageSetTrashEmpty => 'Trash is empty';

  @override
  String get artworkSplitToNew => 'Split to new artwork';

  @override
  String get artworkMoveToArtwork => 'Move to artwork';

  @override
  String get artworkSplitNeedKeepPage =>
      'Keep at least one page in this artwork';

  @override
  String get artworkSplitTitle => 'Split into a new artwork?';

  @override
  String artworkSplitHint(int count) {
    return 'Split $count pages into a new artwork. The new artwork copies this artwork\'s Tag / Parody / Character; the two can be edited independently afterwards.';
  }

  @override
  String get artworkSplitConfirm => 'Split';

  @override
  String get artworkSplitDone => 'Split into new artwork';

  @override
  String get artworkMoveTitle => 'Move to another artwork';

  @override
  String get artworkMoveNoTargets => 'No other artworks in this image set';

  @override
  String get artworkMoveConfirmTitle => 'Move pages?';

  @override
  String artworkMoveConfirmContent(int count, String title) {
    return 'Move $count pages to \"$title\".';
  }

  @override
  String get artworkMoveEmptiesSource =>
      'This artwork will have no pages and will be removed; its Tag / Parody / Character merge into the target.';

  @override
  String get artworkMoveConfirm => 'Move';

  @override
  String get artworkMoveDone => 'Pages moved';

  @override
  String get artworkDetailTitleLabel => 'Artwork title';

  @override
  String get artworkDetailTitleEmpty => 'Title cannot be empty';

  @override
  String get artworkDetailLinksTitle => 'Links';

  @override
  String get artworkDetailLinksEmpty => 'No links yet';

  @override
  String get artworkDetailLinkHint => 'https://…';

  @override
  String get artworkDetailLinkInvalid =>
      'Invalid URL; it must start with http:// or https://';

  @override
  String get artworkDetailLinkLimit => 'At most 50 links';

  @override
  String get artworkDetailMoveUp => 'Move up';

  @override
  String get artworkDetailMoveDown => 'Move down';

  @override
  String get artworkDetailRemoveLink => 'Remove';

  @override
  String get artworkDetailPagesTitle => 'Pages';

  @override
  String get artworkDetailImageSet => 'Image set';

  @override
  String get artworkDetailFacetsTitle => 'Tags & categories';

  @override
  String get artworkDetailNotFound => 'Artwork not found or in trash';

  @override
  String get artworkDetailSaved => 'Saved';

  @override
  String get artworkDetailSave => 'Save';

  @override
  String get artworkDetailEditMetadata => 'Edit metadata';

  @override
  String get artworkMetadataEditTitle => 'Edit artwork metadata';

  @override
  String get artworkDetailManagePages => 'Manage pages';

  @override
  String get artworkManagePagesTitle => 'Manage pages';

  @override
  String get ingestOpenSessionsTitle => 'Unfinished imports';

  @override
  String get ingestOpenSessionsEmpty => 'No unfinished imports';

  @override
  String get ingestResume => 'Resume';

  @override
  String get ingestCancel => 'Cancel import';

  @override
  String get ingestCancelling => 'Cancelling… stops after the current file';

  @override
  String ingestCancelledNotice(int count) {
    return 'Cancelled after importing $count. The session is still in progress.';
  }

  @override
  String get ingestOutcomeCancelled => 'Not imported, cancelled';

  @override
  String get ingestMutationRequired =>
      'Enable \"Allow resource changes\" in library settings before importing archives';

  @override
  String get ingestTargetTrashed =>
      'The target image set is in the trash. Restore it before importing (in-progress sessions stay paused)';

  @override
  String get ingestStart => 'Start import';

  @override
  String get ingestRun => 'Run';

  @override
  String get ingestRunning => 'Importing…';

  @override
  String get ingestComplete => 'Mark complete';

  @override
  String get ingestRetireSource => 'Delete source archive';

  @override
  String get ingestRetireConfirmTitle => 'Delete source archive?';

  @override
  String ingestRetireConfirmBody(String path) {
    return 'Delete $path from disk? This cannot be undone.';
  }

  @override
  String get ingestCompletedBadge => 'Marked complete';

  @override
  String get ingestRetiredBadge => 'Source archive deleted';

  @override
  String get ingestReportEmpty => 'Run results appear here';

  @override
  String get ingestOutcomeExtracted => 'Imported';

  @override
  String get ingestOutcomeAlreadyPresent => 'Already present';

  @override
  String get ingestOutcomeSkippedCollision => 'Name collision, skipped';

  @override
  String get ingestOutcomeSkippedNonImage => 'Not an image, skipped';

  @override
  String get ingestOutcomeBlockedByTrash => 'Blocked by trashed page';

  @override
  String get publicationRecognitionUnresolvedExplanation =>
      'The date evidence is incomplete, ambiguous, invalid or cannot be saved as a complete date.';

  @override
  String get publicationRecognitionReviewedDate => 'Reviewed date';

  @override
  String get publicationRecognitionTitle => 'Publication date recognition';

  @override
  String get publicationRecognitionUnsupported =>
      'Available for Comics in Local libraries only. Remote resources will not be read.';

  @override
  String get publicationRecognitionWholeLibrary =>
      'Scope: all current Comics in this Library';

  @override
  String publicationRecognitionSelected(int count) {
    return 'Scope: $count selected Comics';
  }

  @override
  String get publicationRecognitionModelNeeded =>
      'Offline models need preparation. Images stay on this device.';

  @override
  String get publicationRecognitionPrepare => 'Prepare models / retry';

  @override
  String get publicationRecognitionReady => 'Offline models ready';

  @override
  String get publicationRecognitionPages => 'Trailing pages per Comic';

  @override
  String get publicationRecognitionPositive => 'Enter a positive whole number';

  @override
  String get publicationRecognitionStart => 'Start recognition';

  @override
  String get publicationRecognitionRequireConfirmation =>
      'Review before saving dates';

  @override
  String get publicationRecognitionSkipExplanation =>
      'Turning this off applies only clear missing unlocked dates for this task. Existing or locked dates still need individual confirmation.';

  @override
  String get publicationRecognitionReports => 'Saved reports';

  @override
  String publicationRecognitionReportNumber(int number, String state) {
    return 'Report $number · $state';
  }

  @override
  String get publicationRecognitionRetry =>
      'Retry failed / unfinished / changed';

  @override
  String get publicationRecognitionSelectSafe => 'Select safe empty dates';

  @override
  String get publicationRecognitionAcceptSelected => 'Save selected dates';

  @override
  String get publicationRecognitionEmpty => 'No date';

  @override
  String get publicationRecognitionLocked => 'Locked';

  @override
  String get publicationRecognitionIncomplete => 'Incomplete or invalid date';

  @override
  String publicationRecognitionPage(int number) {
    return 'Page $number';
  }

  @override
  String get publicationRecognitionEvidence => 'View source evidence';

  @override
  String get publicationRecognitionReview => 'Review';

  @override
  String get publicationRecognitionReject => 'Reject suggestion';

  @override
  String publicationRecognitionAttempt(int number, String outcome) {
    return 'Attempt $number · $outcome';
  }

  @override
  String get publicationRecognitionExisting => 'Existing date';

  @override
  String get publicationRecognitionCandidate => 'Choose a complete candidate';

  @override
  String get publicationRecognitionCorrect => 'Or correct the complete date';

  @override
  String get publicationRecognitionOverwrite =>
      'Replace this existing or locked date';

  @override
  String get publicationRecognitionSourceUnavailable =>
      'Source unavailable or changed; the evidence cannot be safely reopened.';

  @override
  String get publicationRecognitionNoRegions =>
      'The recognizer did not provide text regions.';

  @override
  String get publicationRecognitionRunning => 'Recognizing';

  @override
  String get publicationRecognitionPending => 'Not started';

  @override
  String get publicationRecognitionCancelled =>
      'Cancelled; completed results retained';

  @override
  String get publicationRecognitionInterrupted =>
      'Interrupted; retry explicitly to continue';

  @override
  String get publicationRecognitionComplete => 'Complete';

  @override
  String get publicationRecognitionApplied => 'Saved';

  @override
  String get publicationRecognitionConsistent => 'Consistent';

  @override
  String get publicationRecognitionConflict => 'Conflicting date';

  @override
  String get publicationRecognitionUnresolved => 'Unresolved';

  @override
  String get publicationRecognitionNotFound => 'No date found';

  @override
  String get publicationRecognitionFailed => 'Failed';

  @override
  String get publicationRecognitionStale =>
      'Changed since recognition; review again';

  @override
  String get publicationRecognitionRejected => 'Rejected';

  @override
  String get publicationRecognitionUnfinished => 'Unfinished';

  @override
  String get publicationRecognitionDateFound =>
      'Date recognized; confirmation required';

  @override
  String get publicationRecognitionWarnings => 'Evidence warnings';

  @override
  String get publicationRecognitionAutoBlocked =>
      'Automatic filling is unavailable';

  @override
  String get publicationRecognitionScanComplete => 'Requested pages inspected';

  @override
  String get publicationRecognitionScanPartial =>
      'Some pages could not be inspected';

  @override
  String get publicationRecognitionScanFailed =>
      'Page recognition could not complete';

  @override
  String get publicationRecognitionFirstUnclear =>
      'First-publication context needs confirmation';

  @override
  String get publicationRecognitionQualityBlock =>
      'Evidence contains uncertain text';

  @override
  String get publicationRecognitionSourceBlock =>
      'Some source pages are unavailable or failed';

  @override
  String get publicationRecognitionExistingBlock =>
      'An existing date requires individual permission';

  @override
  String get publicationRecognitionLockedBlock => 'The date field is locked';

  @override
  String get publicationRecognitionUnfinishedBlock =>
      'The requested scan is unfinished';

  @override
  String get publicationRecognitionExecution => 'Page inspection';

  @override
  String publicationRecognitionProgress(int done, int total) {
    return 'Completed Comics: $done / $total';
  }

  @override
  String publicationRecognitionDownloading(String received, String total) {
    return 'Downloading models: $received / $total MiB';
  }

  @override
  String publicationRecognitionProcessedPages(int count) {
    return 'Pages processed in this run: $count';
  }

  @override
  String get publicationRecognitionAssist => 'Recognize from copyright pages';

  @override
  String get publicationRecognitionDraftOnly =>
      'Choose a date to fill this draft. Save the metadata to apply it.';

  @override
  String get publicationRecognitionUseDate => 'Use this date';

  @override
  String get publicationRecognitionFirstCandidate =>
      'First-publication evidence';

  @override
  String get publicationRecognitionExcludedCandidate =>
      'Secondary date — not first-publication evidence';

  @override
  String get publicationRecognitionUncertainCandidate =>
      'Uncertain date — inspect the source';

  @override
  String get publicationRecognitionOptions => 'Scan options';

  @override
  String get publicationRecognitionDraftAdded => 'Date added to draft';

  @override
  String publicationRecognitionInlineSummary(String count) {
    return 'Last $count pages · saved when you save metadata';
  }

  @override
  String get publicationRecognitionRecognizeAgain => 'Recognize again';

  @override
  String get comicReadingStatus => 'Reading status';

  @override
  String get comicReadingStatusWantToRead => 'Want to read';

  @override
  String get comicReadingStatusReading => 'Reading';

  @override
  String get comicReadingStatusRead => 'Read';

  @override
  String get comicReadingStatusOnHold => 'On hold';

  @override
  String get comicReadingStatusDropped => 'Dropped';

  @override
  String get comicReadingStatusClear => 'Clear status';

  @override
  String get homeReadingToday => 'Today’s reading';

  @override
  String get homeReadingLifetime => 'Lifetime reading';

  @override
  String get homeReadingDurationUnderMinute => 'Less than 1 minute';

  @override
  String get homeReadingUpgradeNotice =>
      'Today’s reading is counted from this upgrade.';

  @override
  String get imageCopy => 'Copy image';

  @override
  String get imageCopySuccess => 'Image copied';

  @override
  String get imageCopyFailed => 'Could not copy image. Please try again.';

  @override
  String get imageClipboardUnsupported =>
      'Image clipboard is not supported on this platform';

  @override
  String get readerSetThisPageComicCover => 'Set this page as comic cover';

  @override
  String get readerSetThisPageSeriesCover => 'Set this page as series cover';

  @override
  String get homeOverviewTitle => 'Your library';

  @override
  String get homeStatComics => 'Comics';
}
