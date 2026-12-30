import 'package:flutter_test/flutter_test.dart';
import 'package:openpagelex/screens/line_place.dart';

void main() {
  const page = (top: 100.0, bottom: 600.0);
  Span line(double top, double height) => (top: top, bottom: top + height);

  /// Where the top of the line is after the way, from the top of the page.
  double restOf(Span line, {Span? next, Span? title}) =>
      line.top - wayTo(line, page, next: next, title: title) - page.top;

  test('a line is seen from 24 points on, or whole if it is lower', () {
    expect(isSeen(line(576, 80), page), isTrue);
    expect(isSeen(line(577, 80), page), isFalse);
    expect(isSeen(line(44, 80), page), isTrue);
    expect(isSeen(line(43, 80), page), isFalse);
    expect(isSeen(line(580, 20), page), isTrue);
    expect(isSeen(line(581, 20), page), isFalse);
    // Higher than the page, its end is read.
    expect(isSeen(line(-900, 1024), page), isTrue);
  });

  test('a line is whole between the bars', () {
    expect(isWhole(line(100, 500), page), isTrue);
    expect(isWhole(line(99, 80), page), isFalse);
    expect(isWhole(line(521, 80), page), isFalse);
  });

  test('it comes to a fifth of the page, from below and from above', () {
    for (final top in [900.0, -400.0]) {
      expect(restOf(line(top, 80)), 100);
      expect(restOf(line(top, 80), next: line(top + 92, 80)), 100);
    }
  });

  test('it goes higher until the next line fits, but not under the bar', () {
    expect(restOf(line(900, 200), next: line(1112, 200)), 500 - 12 - 412);
    expect(restOf(line(900, 300), next: line(1212, 300)), 12);
  });

  test('a high line shows its start', () {
    expect(restOf(line(900, 470)), 18);
    expect(restOf(line(900, 480)), 12);
    expect(restOf(line(900, 2000), next: line(2912, 80)), 12);
  });

  test('the title of a part is more important than the next line', () {
    final title = line(800, 60);
    expect(restOf(line(860, 80), title: title), 100);
    expect(restOf(line(860, 300), next: line(1172, 300), title: title), 60);
    // Not than the line itself.
    expect(restOf(line(860, 460), title: title), 28);
  });
}
