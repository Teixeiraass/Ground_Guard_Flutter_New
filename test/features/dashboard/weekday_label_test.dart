import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/features/dashboard/presentation/pages/dashboard_page.dart';

void main() {
  test('weekdayLabel matches the labels the API sends', () {
    expect(weekdayLabel(DateTime(2026, 12, 14)), 'Seg');
    expect(weekdayLabel(DateTime(2026, 12, 19)), 'Sab');
    expect(weekdayLabel(DateTime(2026, 12, 20)), 'Dom');
  });
}
