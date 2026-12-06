import 'dart:io';

/// FRB 2.13 / Freezed 4 compatibility repairs. Remove when upstream output fixes
/// these templates; fail on unfamiliar output instead of silently patching it.
String repairThumbCopyWith(String source) {
  const broken = 'return _then(ImageSetImageThumbEventDto._(\n\n  ));';
  const fixed = '''return _then(ImageSetImageThumbEventDto.ready(
    imageSetImageId: imageSetImageId == null
        ? _self.imageSetImageId : imageSetImageId as String,
    thumbnail: identical(thumbnail, freezed)
        ? _self.thumbnail : thumbnail as Uint8List?,
  ));''';
  if (source.contains(broken)) {
    if (broken.allMatches(source).length != 1) {
      throw StateError('Unexpected ImageSetImageThumbEventDto copyWith count');
    }
    return source.replaceFirst(broken, fixed);
  }
  if (!_containsIgnoringWhitespace(source, fixed)) {
    throw StateError('Review updated Freezed thumbnail event template');
  }
  return source;
}

String repairInt64Decode(String source) {
  const broken = 'return dcoDecodeInt64List(raw);';
  const fixed = 'return dcoDecodeInt64List(_frbCheckedWireValue(raw));';
  const helper = '''
// Infer the platform-specific wire type from the runtime decoder signature.
T _frbCheckedWireValue<T>(Object? raw) => raw as T;
''';
  if (source.contains(broken)) {
    if (broken.allMatches(source).length != 1 || source.contains(helper)) {
      throw StateError('Unexpected FRB Int64 decoder template');
    }
    return '${source.replaceFirst(broken, fixed)}\n$helper';
  }
  if (!_containsIgnoringWhitespace(source, fixed) ||
      !_containsIgnoringWhitespace(source, helper)) {
    throw StateError('Review updated FRB Int64 decoder template');
  }
  return source;
}

bool _containsIgnoringWhitespace(String source, String template) {
  final whitespace = RegExp(r'\s+');
  return source
      .replaceAll(whitespace, '')
      .contains(template.replaceAll(whitespace, ''));
}

void main() {
  final thumb = File('lib/src/rust/api/image_set.freezed.dart');
  final bindings = File('lib/src/rust/frb_generated.dart');
  final thumbSource = thumb.readAsStringSync().replaceAll('\r\n', '\n');
  final bindingSource = bindings.readAsStringSync().replaceAll('\r\n', '\n');
  // Validate both templates before writing either output.
  final fixedThumb = repairThumbCopyWith(thumbSource);
  final fixedBindings = repairInt64Decode(bindingSource);
  if (fixedThumb != thumbSource) thumb.writeAsStringSync(fixedThumb);
  if (fixedBindings != bindingSource) bindings.writeAsStringSync(fixedBindings);
}
