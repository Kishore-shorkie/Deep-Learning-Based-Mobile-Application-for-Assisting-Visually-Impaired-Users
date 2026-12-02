class DecisionLogic {
  static const Set<String> highHazardObjects = {
    'bicycle',
    'car',
    'motorcycle',
    'bus',
    'truck',
    'traffic light',
    'stop sign',
  };
  static const Set<String> mediumHazardObjects = {
    'person',
    'bench',
    'chair',
    'table',
    'potted plant',
  };

  static String decide({
    required String object,
    required bool isLarge,
    required bool isInPath,
  }) {
    if (highHazardObjects.contains(object) || object == 'stairs') {
      return 'HIGH';
    }
    if (mediumHazardObjects.contains(object)) {
      return 'MEDIUM';
    }
    if (isLarge && isInPath) {
      return 'LOW';
    }
    return 'IGNORE';
  }
}
