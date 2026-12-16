import 'dart:ffi' as ffi;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:onnxruntime/onnxruntime.dart';

/// Synchronous borrowed view of a CPU float tensor. The callback must finish
/// before the owning OrtValue is released and must not retain the view.
abstract final class OrtFloatTensor {
  static T read<T>(
    OrtValue tensor,
    T Function(Float32List values, List<int> shape) consume,
  ) {
    final api = OrtEnv.instance.ortApiPtr.ref;
    final infoSlot = calloc<ffi.Pointer<ffi.Void>>();
    final dataSlot = calloc<ffi.Pointer<ffi.Void>>();
    final rankSlot = calloc<ffi.Size>();
    final typeSlot = calloc<ffi.Int32>();
    ffi.Pointer<ffi.Int64> dimensions = ffi.nullptr;
    try {
      final status =
          api.GetTensorTypeAndShape.cast<
                ffi.NativeFunction<
                  ffi.Pointer<ffi.Void> Function(
                    ffi.Pointer<ffi.Void>,
                    ffi.Pointer<ffi.Pointer<ffi.Void>>,
                  )
                >
              >()
              .asFunction<
                ffi.Pointer<ffi.Void> Function(
                  ffi.Pointer<ffi.Void>,
                  ffi.Pointer<ffi.Pointer<ffi.Void>>,
                )
              >()(tensor.ptr.cast(), infoSlot);
      OrtStatus.checkOrtStatus(status.cast());
      final typeStatus =
          api.GetTensorElementType.cast<
                ffi.NativeFunction<
                  ffi.Pointer<ffi.Void> Function(
                    ffi.Pointer<ffi.Void>,
                    ffi.Pointer<ffi.Int32>,
                  )
                >
              >()
              .asFunction<
                ffi.Pointer<ffi.Void> Function(
                  ffi.Pointer<ffi.Void>,
                  ffi.Pointer<ffi.Int32>,
                )
              >()(infoSlot.value, typeSlot);
      OrtStatus.checkOrtStatus(typeStatus.cast());
      // ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT is the C API's Float32 type.
      if (typeSlot.value != 1) throw StateError('OCR output must be Float32');
      final rankStatus =
          api.GetDimensionsCount.cast<
                ffi.NativeFunction<
                  ffi.Pointer<ffi.Void> Function(
                    ffi.Pointer<ffi.Void>,
                    ffi.Pointer<ffi.Size>,
                  )
                >
              >()
              .asFunction<
                ffi.Pointer<ffi.Void> Function(
                  ffi.Pointer<ffi.Void>,
                  ffi.Pointer<ffi.Size>,
                )
              >()(infoSlot.value, rankSlot);
      OrtStatus.checkOrtStatus(rankStatus.cast());
      final rank = rankSlot.value;
      if (rank < 1 || rank > 4) throw StateError('Unexpected OCR tensor rank');
      dimensions = calloc<ffi.Int64>(rank);
      final shapeStatus =
          api.GetDimensions.cast<
                ffi.NativeFunction<
                  ffi.Pointer<ffi.Void> Function(
                    ffi.Pointer<ffi.Void>,
                    ffi.Pointer<ffi.Int64>,
                    ffi.Size,
                  )
                >
              >()
              .asFunction<
                ffi.Pointer<ffi.Void> Function(
                  ffi.Pointer<ffi.Void>,
                  ffi.Pointer<ffi.Int64>,
                  int,
                )
              >()(infoSlot.value, dimensions, rank);
      OrtStatus.checkOrtStatus(shapeStatus.cast());
      final shape = List<int>.generate(rank, (i) => dimensions[i]);
      var length = 1;
      for (final size in shape) {
        if (size <= 0 || size > 32000000 ~/ length) {
          throw StateError('OCR tensor exceeds output budget');
        }
        length *= size;
      }
      final dataStatus =
          api.GetTensorMutableData.cast<
                ffi.NativeFunction<
                  ffi.Pointer<ffi.Void> Function(
                    ffi.Pointer<ffi.Void>,
                    ffi.Pointer<ffi.Pointer<ffi.Void>>,
                  )
                >
              >()
              .asFunction<
                ffi.Pointer<ffi.Void> Function(
                  ffi.Pointer<ffi.Void>,
                  ffi.Pointer<ffi.Pointer<ffi.Void>>,
                )
              >()(tensor.ptr.cast(), dataSlot);
      OrtStatus.checkOrtStatus(dataStatus.cast());
      if (dataSlot.value == ffi.nullptr) {
        throw StateError('Missing OCR tensor data');
      }
      return consume(
        dataSlot.value.cast<ffi.Float>().asTypedList(length),
        shape,
      );
    } finally {
      if (infoSlot.value != ffi.nullptr) {
        api.ReleaseTensorTypeAndShapeInfo.cast<
              ffi.NativeFunction<ffi.Void Function(ffi.Pointer<ffi.Void>)>
            >()
            .asFunction<void Function(ffi.Pointer<ffi.Void>)>()(infoSlot.value);
      }
      if (dimensions != ffi.nullptr) calloc.free(dimensions);
      calloc.free(typeSlot);
      calloc.free(rankSlot);
      calloc.free(dataSlot);
      calloc.free(infoSlot);
    }
  }
}
