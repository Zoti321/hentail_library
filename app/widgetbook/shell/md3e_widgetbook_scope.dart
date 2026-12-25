import 'package:flutter/material.dart';
import 'package:eromi/design-system/design_system.dart';

import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:widgetbook/widgetbook.dart';

/// Viewport chrome for MD3E Widgetbook use cases (theme comes from [md3eWidgetbookAppBuilder]).
class Md3eWidgetbookScope extends StatelessWidget {
  const Md3eWidgetbookScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final M3EColorScheme scheme = M3ETheme.of(context).colorScheme;
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: context.knobs.boolean(label: 'Reduced motion'),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: kAppFontFamily),
        child: Scaffold(
          backgroundColor: labBrowseCanvasColor(scheme),
          body: child,
        ),
      ),
    );
  }
}
