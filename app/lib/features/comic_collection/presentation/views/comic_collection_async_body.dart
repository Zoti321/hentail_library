import 'package:flutter/material.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Shared load-failure body: user-facing copy + retry (error recovery heuristic).
Widget comicCollectionLoadErrorBody({
  required AppLocalizations l10n,
  required M3EThemeData theme,
  required M3EColorScheme scheme,
  required VoidCallback onRetry,
  EdgeInsetsGeometry padding = EdgeInsets.zero,
}) {
  return Padding(
    padding: padding,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              l10n.shellLoadFailed,
              textAlign: TextAlign.center,
              style: theme.typeScale.titleMedium.copyWith(
                color: scheme.onSurface,
              ),
            ),
            SizedBox(height: theme.spacing.md),
            M3EButton(
              onPressed: onRetry,
              style: M3EButtonStyle.filled,
              size: M3EButtonSize.sm,
              label: Text(l10n.commonRetry),
            ),
          ],
        ),
      ),
    ),
  );
}
