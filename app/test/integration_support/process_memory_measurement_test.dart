import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/support/process_memory_measurement.dart';

void main() {
  test(
    'reads kernel VmRSS KiB independently of statm or userspace page size',
    () {
      const status =
          'Name:\tapplication\n'
          'VmHWM:\t 1161016 kB\n'
          'VmRSS:\t  534208 kB\n'
          'RssAnon:\t275700 kB\n';
      expect(parseProcStatusRssBytes(status), 547028992);
      expect(parseProcStatusRssBytes('VmRSS: 0 kB\r\n'), 0);
      expect(parseProcStatusRssBytes('VmRSS:\t1 kB\n'), 1024);
    },
  );

  test('unavailable and malformed values cannot become measured zero RSS', () {
    for (final status in [
      '',
      'VmHWM: 1161016 kB\n',
      'VmRSS: -1 kB\n',
      'VmRSS: 1.5 kB\n',
      'VmRSS: not-a-number kB\n',
      'VmRSS: 534208\n',
      'VmRSS: 534208 MB\n',
      'VmRSS: 534208 bytes\n',
      'VmRSS: 1 kB trailing\n',
      'VmRSS: 1 kB\nVmRSS: 2 kB\n',
      'VmRSS: 9007199254740992 kB\n',
    ]) {
      expect(parseProcStatusRssBytes(status), isNull, reason: status);
    }
  });
}
