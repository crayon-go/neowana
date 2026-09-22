import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/data/saju_card.dart';

void main() {
  final valid = <String, dynamic>{
    'name': '가상 인연',
    'gan': 0,
    'yearZhi': 0,
    'elements': [2, 2, 2, 1, 1],
  };
  for (final bad in <Object?>[
    null,
    [],
    [2, 2, 2],
    [2, 2, 2, 2, 2],
    [-1, 2, 2, 2, 3],
    [1.0, 2, 2, 1, 2],
    [9, 0, 0, 0, 0]
  ]) {
    test('malformed element counts $bad cannot reach relation calculation', () {
      expect(() => SajuCard.fromJson({...valid, 'elements': bad}),
          throwsFormatException);
    });
  }
  test('valid six/eight character distributions are immutable', () {
    for (final counts in [
      [2, 2, 2, 0, 0],
      [2, 2, 2, 1, 1]
    ]) {
      final card = SajuCard.fromJson({...valid, 'elements': counts});
      expect(card.toJson()['elements'], counts);
      expect(() => card.elementCounts[0] = 99, throwsUnsupportedError);
    }
  });
}
