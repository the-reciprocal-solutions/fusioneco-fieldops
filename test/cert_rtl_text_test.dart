// Arabic screens show the English BOC workbook (2026-11-14, seen on a phone):
// library text keeps its own direction, counters stay "3 / 12".
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:technician_portal/features/certification/cert_visuals.dart';

TextDirection _dirOf(WidgetTester t, String text) => Directionality.of(t.element(find.text(text)));

void main() {
  testWidgets('English data is LTR inside an RTL page, Arabic data stays RTL, counters are LTR', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Column(
            children: [
              dataText('MCC approval and licensed installer', const Text('MCC approval and licensed installer')),
              dataText('فحص لوحة الإنذار', const Text('فحص لوحة الإنذار')),
              ltrText(const Text('1 / 12')),
            ],
          ),
        ),
      ),
    );
    expect(_dirOf(tester, 'MCC approval and licensed installer'), TextDirection.ltr);
    expect(_dirOf(tester, 'فحص لوحة الإنذار'), TextDirection.rtl);
    expect(_dirOf(tester, '1 / 12'), TextDirection.ltr);
  });
}
