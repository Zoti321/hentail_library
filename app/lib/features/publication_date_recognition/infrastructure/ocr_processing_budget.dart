/// Shared runtime limits, also exported with benchmark observations.
abstract final class OcrProcessingBudget {
  static const encodedBytes = 64 * 1024 * 1024;
  static const sourcePixels = 100000000;
  static const decodedPixels = 16000000;
  static const rasterSide = 3072;
  static const detectorSide = 1280;
  static const recognitionHeight = 48;
  static const recognitionWidth = 1536;
  static const regions = 256;
  static const detectorThreshold = 0.3;
  static const boxThreshold = 0.6;
  static const confidenceWarning = 0.60;
  static const pageAngles = [0, 90];
  static const cropAngles = <int?>[0, 90, 180, 270, null];

  static const measurement = <String, Object>{
    'encoded_bytes': encodedBytes,
    'source_pixels': sourcePixels,
    'decoded_pixels': decodedPixels,
    'raster_side': rasterSide,
    'detector_side': detectorSide,
    'recognition_height': recognitionHeight,
    'recognition_width': recognitionWidth,
    'regions': regions,
    'detector_threshold': detectorThreshold,
    'box_threshold': boxThreshold,
    'confidence_warning': confidenceWarning,
    'page_angles': pageAngles,
    'crop_angles_null_is_vertical_reflow': cropAngles,
  };
}
