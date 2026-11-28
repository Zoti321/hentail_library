import 'package:flutter/material.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/page_edge_state_body.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Shared load-failure body: user-facing copy + retry (error recovery heuristic).
Widget comicCollectionLoadErrorBody({
  required AppLocalizations l10n,
  required VoidCallback onRetry,
  EdgeInsetsGeometry padding = EdgeInsets.zero,
}) {
  return PageEdgeStateBody(
    icon: Symbols.cloud_off,
    title: l10n.shellLoadFailed,
    applyStateTopInset: false,
    padding: padding,
    action: M3EButton(
      onPressed: onRetry,
      style: M3EButtonStyle.filled,
      size: M3EButtonSize.sm,
      label: Text(l10n.commonRetry),
    ),
  );
}
