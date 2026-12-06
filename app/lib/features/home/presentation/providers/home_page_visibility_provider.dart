import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_page_visibility_provider.g.dart';

@Riverpod(keepAlive: true)
class HomePageVisible extends _$HomePageVisible {
  @override
  bool build() => false;

  void setVisible(bool visible) {
    if (!ref.mounted || state == visible) {
      return;
    }
    state = visible;
  }
}
