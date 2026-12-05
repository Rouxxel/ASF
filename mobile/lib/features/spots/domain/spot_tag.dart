/// A tag grouping spots. Either one of the presets or free text.
class SpotTag {
  const SpotTag(this.label);

  static const study = SpotTag('Study');
  static const outdoors = SpotTag('Outdoors');
  static const cafe = SpotTag('Cafe');
  static const transit = SpotTag('Transit');
  static const nature = SpotTag('Nature');

  /// Preset tags offered by default.
  static const presets = <SpotTag>[study, outdoors, cafe, transit, nature];

  /// Example labels shown as suggestions for custom tags.
  static const suggestedLabels = <String>[
    'Quiet Study',
    'Breezy Bench',
    'Lively Cafe',
  ];

  /// Text stored in the database.
  final String label;

  /// Whether this tag is one of [presets].
  bool get isPreset => presets.contains(this);

  /// Builds a tag from user text. Returns null for blank input.
  static SpotTag? parse(String? text) {
    final trimmed = text?.trim() ?? '';
    return trimmed.isEmpty ? null : SpotTag(trimmed);
  }

  @override
  bool operator ==(Object other) => other is SpotTag && other.label == label;

  @override
  int get hashCode => label.hashCode;

  @override
  String toString() => label;
}
