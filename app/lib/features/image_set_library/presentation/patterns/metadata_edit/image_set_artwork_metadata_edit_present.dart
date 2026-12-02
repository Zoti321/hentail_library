import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_artwork_metadata_edit_form.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/patterns/metadata_edit/metadata_edit_actions.dart';

/// Opens Artwork metadata edit: [showAdaptiveFormDialog] (narrow full-screen, wide basic).
Future<void> showImageSetArtworkMetadataEdit({
  required BuildContext context,
  required String libraryId,
  required ImageSetArtwork artwork,
  required ImageSetArtworkFacets initialFacets,
}) {
  final GlobalKey pageKey = GlobalKey();
  final AppLocalizations l10n = context.l10n;

  return showAdaptiveFormDialog<void>(
    context,
    title: l10n.artworkMetadataEditTitle,
    form: ImageSetArtworkMetadataEditForm(
      key: pageKey,
      libraryId: libraryId,
      artwork: artwork,
      initialFacets: initialFacets,
      presentation: MetadataEditPresentation.labFormBody,
    ),
    confirmLabel: l10n.commonSave,
    dismissLabel: l10n.commonCancel,
    onConfirm: () {
      final MetadataEditSaveActions? state =
          pageKey.currentState as MetadataEditSaveActions?;
      if (state != null) {
        unawaited(state.saveAndPop());
      }
    },
    basicMaxWidth: MetadataEditFormMetrics.comicMaxWidth,
  );
}
