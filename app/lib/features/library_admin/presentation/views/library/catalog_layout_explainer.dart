import 'package:flutter/material.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/application/product_ui_flags.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Which Catalog kind the create flow is about to create (immutable after save).
enum CatalogLayoutFocus { comic, imageSet }

/// Dual Catalog kind on-disk layout explainer (GLOSSARY + ADR-0071).
///
/// Presentation-only: hosts supply [focus]; no repositories or FRB.
class CatalogLayoutExplainer extends StatelessWidget {
  const CatalogLayoutExplainer({super.key, required this.focus});

  final CatalogLayoutFocus focus;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final M3EColorScheme scheme = M3ETheme.of(context).colorScheme;
    final bool comicFocused = focus == CatalogLayoutFocus.comic;

    final Widget comicSection = _KindSection(
      title: l10n.libraryCreateLayoutWizardComicTitle,
      emphasized: comicFocused,
      bullets: <String>[
        l10n.libraryCreateLayoutWizardComicBulletCatalog,
        l10n.libraryCreateLayoutWizardComicBulletFormats,
        l10n.libraryCreateLayoutWizardComicBulletSeries,
      ],
      exampleLabel: l10n.libraryCreateLayoutWizardExampleLabel,
      exampleBody: l10n.libraryCreateLayoutWizardComicExample,
    );
    final Widget imageSetSection = _KindSection(
      title: l10n.libraryCreateLayoutWizardImageSetTitle,
      emphasized: !comicFocused,
      bullets: <String>[
        l10n.libraryCreateLayoutWizardImageSetBulletSets,
        l10n.libraryCreateLayoutWizardImageSetBulletImages,
        l10n.libraryCreateLayoutWizardImageSetBulletUnclassified,
        l10n.libraryCreateLayoutWizardImageSetBulletNested,
      ],
      exampleLabel: l10n.libraryCreateLayoutWizardExampleLabel,
      exampleBody: l10n.libraryCreateLayoutWizardImageSetExample,
    );

    final bool showImageSet = kImageSetLibraryUiEnabled || !comicFocused;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(l10n.libraryCreateLayoutWizardIntro, style: textTheme.bodyMedium),
        const SizedBox(height: 16),
        // Focused kind first so the create target is above the fold.
        if (comicFocused) ...<Widget>[
          comicSection,
          if (showImageSet) ...<Widget>[
            const SizedBox(height: 16),
            imageSetSection,
          ],
        ] else ...<Widget>[
          imageSetSection,
          const SizedBox(height: 16),
          comicSection,
        ],
        const SizedBox(height: 16),
        Text(
          l10n.libraryCreateLayoutWizardImmutableHint,
          style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _KindSection extends StatelessWidget {
  const _KindSection({
    required this.title,
    required this.emphasized,
    required this.bullets,
    required this.exampleLabel,
    required this.exampleBody,
  });

  final String title;
  final bool emphasized;
  final List<String> bullets;
  final String exampleLabel;
  final String exampleBody;

  @override
  Widget build(BuildContext context) {
    final M3EColorScheme scheme = M3ETheme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: emphasized
            ? scheme.secondaryContainer.withValues(alpha: 0.55)
            : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: emphasized
            ? Border.all(color: scheme.secondary.withValues(alpha: 0.45))
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (emphasized)
                  Text(
                    context.l10n.libraryCreateLayoutWizardSelectedBadge,
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            for (final String bullet in bullets)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('• ', style: textTheme.bodyMedium),
                    Expanded(child: Text(bullet, style: textTheme.bodyMedium)),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            Text(
              exampleLabel,
              style: textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            SelectableText(
              exampleBody,
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurface,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
