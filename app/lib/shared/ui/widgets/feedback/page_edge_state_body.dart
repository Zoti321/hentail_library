import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Page-level empty / load-failure body shared across browse shells.
///
/// Geometry matches trash / history / media overview edge states:
/// [PageLayoutSpec.stateTopInset], max width 360, 48 outline icon, titleMedium.
class PageEdgeStateBody extends StatelessWidget {
  const PageEdgeStateBody({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.action,
    this.padding,
    this.applyStateTopInset = true,
  });

  final IconData icon;
  final String title;
  final String? description;
  final Widget? action;
  final EdgeInsetsGeometry? padding;
  final bool applyStateTopInset;

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final EdgeInsetsGeometry resolvedPadding =
        padding ??
        EdgeInsets.only(
          top: applyStateTopInset
              ? PageLayoutSpec.of(context).stateTopInset
              : 0,
          bottom: theme.spacing.xl,
        );

    return Padding(
      padding: resolvedPadding,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 48, color: scheme.outline),
              SizedBox(height: theme.spacing.sm),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.typeScale.titleMedium.copyWith(
                  color: scheme.onSurface,
                ),
              ),
              if (description != null && description!.trim().isNotEmpty) ...<
                Widget
              >[
                SizedBox(height: theme.spacing.xs),
                Text(
                  description!,
                  textAlign: TextAlign.center,
                  style: theme.typeScale.bodyMedium.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
              if (action != null) ...<Widget>[
                SizedBox(height: theme.spacing.md),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
