enum Difficulty {
  easy('Easy', 16, 22, 0, 0.04, 'About 50 arrows'),
  medium('Medium', 36, 50, 0, 0.04, 'About 200 arrows'),
  hard('Hard', 50, 70, 20, 1e-6, 'About 400 arrows, few ways in'),
  brutal('Brutal', 80, 110, 20, 1e-6, 'About 1,000 arrows, hardly any ways in');

  const Difficulty(
    this.label,
    this.width,
    this.height,
    this.depthBias,
    this.edgeWeight,
    this.blurb,
  );

  final String label;
  final int width;
  final int height;

  /// How strongly new arrows are buried behind long chains of other arrows.
  final double depthBias;

  /// How readily an arrow is placed with nothing in its way at all.
  final double edgeWeight;

  final String blurb;
}
