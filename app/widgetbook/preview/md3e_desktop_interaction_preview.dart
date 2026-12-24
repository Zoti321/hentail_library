import 'package:eromi/design-system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Resize the viewport, enlarge text, switch theme and use pointer or keyboard.
class Md3eDesktopInteractionPreview extends StatefulWidget {
  const Md3eDesktopInteractionPreview({super.key});

  @override
  State<Md3eDesktopInteractionPreview> createState() =>
      _Md3eDesktopInteractionPreviewState();
}

class _Md3eDesktopInteractionPreviewState
    extends State<Md3eDesktopInteractionPreview> {
  final TextEditingController _search = TextEditingController(text: '水彩');
  final FocusNode _searchFocus = FocusNode();
  int _activations = 0;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageSearchShortcut(
    focusNode: _searchFocus,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: ListView(
        children: <Widget>[
          const Text('Desktop explanations · 桌面悬浮标签'),
          const SizedBox(height: 16),
          AppDenseSearchBar(
            controller: _search,
            focusNode: _searchFocus,
            hintText: 'Search / 搜索',
            matchCountLabel: '找到 1,234,567 个匹配结果 · matching comics',
            onChanged: (_) {},
          ),
          const SizedBox(height: 24),
          Row(
            children: <Widget>[
              AppIconButton(
                tooltip: 'Filter and sort / 筛选与排序',
                variant: M3EIconButtonVariant.standard,
                icon: const Icon(Icons.filter_list),
                onPressed: () => setState(() => _activations++),
              ),
              AppIconButton(
                tooltip: 'More actions / 更多操作',
                variant: M3EIconButtonVariant.standard,
                icon: const Icon(Icons.more_vert),
                onPressed: () => setState(() => _activations++),
              ),
              Text('$_activations'),
            ],
          ),
          const SizedBox(height: 24),
          const SizedBox(
            width: 160,
            child: ComicDetailTitle(
              title: 'A long selectable title / 可以选择复制、只在截断时显示悬浮标签的长标题',
            ),
          ),
          const SizedBox(height: 24),
          const Align(
            alignment: Alignment.centerRight,
            child: DesktopHoverLabel(
              message: 'The explanation stays inside the window, respects text scaling, and lets the pointer enter for reading. 标签适应窗口和文字缩放，可移入阅读。',
              child: Icon(Icons.info_outline),
            ),
          ),
        ],
      ),
    ),
  );
}
