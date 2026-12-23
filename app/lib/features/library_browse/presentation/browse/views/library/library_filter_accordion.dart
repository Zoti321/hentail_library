import 'package:flutter/material.dart';

import 'library_sort_section.dart' show kLibrarySortSectionInset;

import 'package:hentai_library/design-system/design_system.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const Duration _kFilterAccordionDuration = Duration(milliseconds: 200);
const Curve _kFilterAccordionCurve = Curves.easeOutCubic;

/// 可折叠筛选分组：标题行 + chevron，展开时高度动画显示 [child]。
class LibraryFilterAccordion extends StatefulWidget {
  const LibraryFilterAccordion({
    super.key,
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  State<LibraryFilterAccordion> createState() => _LibraryFilterAccordionState();
}

class _LibraryFilterAccordionState extends State<LibraryFilterAccordion> {
  bool _expanded = false;
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          button: true,
          expanded: _expanded,
          child: InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            overlayColor: m3eStateLayerOverlay(cs.onSurface),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: kLibrarySortSectionInset,
                vertical: 10,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      widget.title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: _kFilterAccordionDuration,
                    curve: _kFilterAccordionCurve,
                    child: Icon(
                      LucideIcons.chevronDown,
                      size: 16,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: _kFilterAccordionDuration,
          curve: _kFilterAccordionCurve,
          alignment: Alignment.topCenter,
          child: _expanded ? widget.child : const SizedBox.shrink(),
        ),
      ],
    );
  }
}
