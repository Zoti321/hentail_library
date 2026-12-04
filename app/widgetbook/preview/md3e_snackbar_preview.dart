import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/shared/ui/shell/desktop_shell.dart';

class Md3eSnackbarPreview extends StatelessWidget {
  const Md3eSnackbarPreview({super.key});

  @override
  Widget build(BuildContext context) => DesktopShell(
    fillHeight: true,
    initialRailExtended: false,
    paneChild: Builder(
      builder: (context) => Center(
        child: Wrap(
          spacing: 16,
          children: <Widget>[
            TextButton(
              onPressed: () => showAppSnackbar(context, message: '已保存'),
              child: const Text('短消息'),
            ),
            TextButton(
              onPressed: () => showAppSnackbar(
                context,
                message: 'Library scan completed. New books are ready to browse in your library.',
              ),
              child: const Text('长消息'),
            ),
          ],
        ),
      ),
    ),
  );
}
