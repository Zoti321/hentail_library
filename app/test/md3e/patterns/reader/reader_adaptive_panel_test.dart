import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/reader/presentation/shell/chrome/reader_adaptive_panel.dart';
import 'package:test/test.dart';

void main() {
  test('compact and medium use bottom sheet, expanded+ uses side sheet', () {
    expect(
      ReaderAdaptivePanel.preferBottomSheet(Breakpoints.medium - 1),
      isTrue,
    );
    expect(
      ReaderAdaptivePanel.preferBottomSheet(Breakpoints.expanded - 1),
      isTrue,
    );
    expect(
      ReaderAdaptivePanel.preferBottomSheet(Breakpoints.expanded),
      isFalse,
    );
  });
}
