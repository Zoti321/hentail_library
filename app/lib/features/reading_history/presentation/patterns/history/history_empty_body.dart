import 'package:flutter/material.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/page_edge_state_body.dart';
import 'package:material_symbols_icons/symbols.dart';

/// 阅读历史页无记录时的正文占位。
class HistoryEmptyBody extends StatelessWidget {
  const HistoryEmptyBody({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final String? custom = message?.trim();
    final String title = (custom != null && custom.isNotEmpty)
        ? custom
        : context.l10n.historyEmpty;

    return PageEdgeStateBody(
      icon: Symbols.history,
      title: title,
    );
  }
}
