import 'dart:typed_data';

import 'package:hentai_library/src/rust/api/image_set.dart';
import 'package:hentai_library/src/rust/frb_generated.dart';
import 'package:hentai_library/src/rust/frb_generated.io.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    as frb;
import 'package:flutter_rust_bridge/src/generalized_frb_rust_binding/generalized_frb_rust_binding.dart';
import 'package:flutter_rust_bridge/src/main_components/port_manager.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

class _Handler extends Mock implements frb.BaseHandler {}

class _Wire extends Mock implements RustLibWire {}

class _Binding extends Mock implements GeneralizedFrbRustBinding {}

class _Ports extends Mock implements PortManager {}

class _Decoder extends RustLibApiImpl {
  _Decoder()
    : super(
        handler: _Handler(),
        wire: _Wire(),
        generalizedFrbRustBinding: _Binding(),
        portManager: _Ports(),
      );

  frb.Int64List decode(Object? value) =>
      dco_decode_list_prim_i_64_strict(value);
}

void main() {
  test('generated Int64 decoder preserves large signed values and rejects invalid wire types', () {
    final decoder = _Decoder();
    final input = Int64List.fromList([9007199254740993, -9007199254740993]);
    expect(decoder.decode(input), [
      BigInt.parse('9007199254740993'),
      BigInt.parse('-9007199254740993'),
    ]);
    expect(() => decoder.decode(<int>[1]), throwsA(isA<TypeError>()));
  });

  test('generated thumbnail event copy retains and clears nullable bytes', () {
    final bytes = Uint8List.fromList([1, 2, 3]);
    final ImageSetImageThumbEventDto event = ImageSetImageThumbEventDto.ready(
      imageSetImageId: 'image-1',
      thumbnail: bytes,
    );
    final renamed = event.copyWith(imageSetImageId: 'image-2');
    expect(renamed.imageSetImageId, 'image-2');
    expect(renamed.thumbnail, bytes);
    expect(event.imageSetImageId, 'image-1');
    expect(renamed.copyWith(thumbnail: null).thumbnail, isNull);
  });
}
