import 'dart:convert';
import 'dart:io';

/// `/proc` reports these values in KiB despite the kernel's `kB` label.
/// Reading the byte-labelled field avoids statm pages × emulated getpagesize().
int? parseProcStatusRssBytes(String status) {
  final fields = const LineSplitter()
      .convert(status)
      .where((line) => line.startsWith('VmRSS:'))
      .toList();
  if (fields.length != 1) return null;
  final match = RegExp(r'^VmRSS:[ \t]*([0-9]+)[ \t]+kB[ \t]*$')
      .firstMatch(fields.single);
  final kibibytes = int.tryParse(match?.group(1) ?? '');
  if (kibibytes == null || kibibytes > 0x7fffffffffffffff ~/ 1024) {
    return null;
  }
  return kibibytes * 1024;
}

String get processRssMeasurementSource => Platform.isAndroid || Platform.isLinux
    ? '/proc/self/status VmRSS (kB × 1024)'
    : 'dart:io ProcessInfo.currentRss (${Platform.operatingSystem})';

typedef ProcessRssReading = ({int? bytes, String? unavailableReason});

ProcessRssReading readProcessRss() {
  try {
    if (Platform.isAndroid || Platform.isLinux) {
      final bytes = parseProcStatusRssBytes(
        File('/proc/self/status').readAsStringSync(),
      );
      return (
        bytes: bytes,
        unavailableReason: bytes == null
            ? 'Missing or invalid VmRSS kB field'
            : null,
      );
    }
    return (bytes: ProcessInfo.currentRss, unavailableReason: null);
  } on Object catch (error) {
    // Never silently fall back to statm/getpagesize on a failed /proc reading:
    // x86_64 Android 16 KiB emulation can expose a different kernel page unit.
    return (bytes: null, unavailableReason: error.toString());
  }
}
