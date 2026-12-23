import 'package:flutter/material.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

class HomeRetryNotice extends StatelessWidget {
  const HomeRetryNotice({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: M3ETheme.of(context).spacing.sm,
    children: [
      Semantics(liveRegion: true, child: Text(message)),
      M3EButton(
        onPressed: onRetry,
        style: M3EButtonStyle.text,
        size: M3EButtonSize.sm,
        label: Text(context.l10n.commonRetry),
      ),
    ],
  );
}
