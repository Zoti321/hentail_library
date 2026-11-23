import 'package:flutter/material.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/design-system/design_system.dart';

/// 作者资料顶栏：左返回，右编辑。
class AuthorDetailPageHeader extends StatelessWidget {
  const AuthorDetailPageHeader({super.key, this.onBack, this.onEdit});

  final VoidCallback? onBack;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    return PinnedToolbarChrome(
      child: Row(
        children: <Widget>[
          DetailHeaderBackButton(onBack: onBack),
          const Spacer(),
          DetailHeaderEditButton(
            onEdit: onEdit,
            tooltip: context.l10n.authorDetailEditTitle,
          ),
        ],
      ),
    );
  }
}
