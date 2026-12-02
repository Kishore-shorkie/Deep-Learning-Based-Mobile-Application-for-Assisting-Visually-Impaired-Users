import 'package:flutter_test/flutter_test.dart';
import 'package:visual_assist_project/decision_logic.dart';

void main() {
  group('DecisionLogic', () {
    test('marks vehicles as high hazard', () {
      expect(
        DecisionLogic.decide(
          object: 'car',
          isLarge: true,
          isInPath: true,
        ),
        'HIGH',
      );
    });

    test('marks people and furniture as medium hazard', () {
      expect(
        DecisionLogic.decide(
          object: 'person',
          isLarge: false,
          isInPath: true,
        ),
        'MEDIUM',
      );
      expect(
        DecisionLogic.decide(
          object: 'chair',
          isLarge: true,
          isInPath: true,
        ),
        'MEDIUM',
      );
    });

    test('falls back to low hazard for large in-path objects', () {
      expect(
        DecisionLogic.decide(
          object: 'unknown',
          isLarge: true,
          isInPath: true,
        ),
        'LOW',
      );
    });
  });
}
