import 'package:test/test.dart';

import '../../tool/frb_codegen_compat.dart';

void main() {
  test('thumbnail copyWith selects the public variant and is idempotent', () {
    const broken = 'return _then(ImageSetImageThumbEventDto._(\n\n  ));';
    final fixed = repairThumbCopyWith(broken);
    expect(fixed, contains('ImageSetImageThumbEventDto.ready('));
    expect(fixed, contains('imageSetImageId as String'));
    expect(fixed, contains('identical(thumbnail, freezed)'));
    expect(repairThumbCopyWith(fixed), fixed);
  });

  test('Int64 wire conversion checks the platform-inferred type', () {
    final fixed = repairInt64Decode('return dcoDecodeInt64List(raw);');
    expect(fixed, contains('dcoDecodeInt64List(_frbCheckedWireValue(raw))'));
    expect(
      fixed,
      contains('T _frbCheckedWireValue<T>(Object? raw) => raw as T;'),
    );
    expect(repairInt64Decode(fixed), fixed);
  });

  test('unknown or duplicated templates require review', () {
    expect(() => repairThumbCopyWith(''), throwsStateError);
    expect(() => repairInt64Decode(''), throwsStateError);
    expect(
      () => repairInt64Decode('return dcoDecodeInt64List(raw);' * 2),
      throwsStateError,
    );
  });
}
