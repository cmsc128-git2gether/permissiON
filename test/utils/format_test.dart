import 'package:flutter_test/flutter_test.dart';
import 'package:permission_app/utils/format.dart';

void main() {
  group('formatDateTime', () {
    test('morning', () {
      expect(
        formatDateTime(DateTime(2026, 11, 10, 6, 7)),
        '11/10/2026 \n (6:07 AM)',
      );
    });

    test('afternoon', () {
      expect(
        formatDateTime(DateTime(2026, 10, 10, 18, 30)),
        '10/10/2026 \n (6:30 PM)',
      );
    });

    test('just after midnight shows 12 AM', () {
      expect(
        formatDateTime(DateTime(2026, 1, 2, 0, 5)),
        '01/02/2026 \n (12:05 AM)',
      );
    });

    test('noon shows 12 PM', () {
      expect(
        formatDateTime(DateTime(2026, 1, 2, 12, 0)),
        '01/02/2026 \n (12:00 PM)',
      );
    });
  });
}
