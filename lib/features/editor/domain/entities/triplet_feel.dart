/// Performance interpretation of binary pairs, independent of input snapping.
enum TripletFeel {
  none('No Triplet Feel', 480, 1, 2),
  triplet8th('Triplet 8th', 480, 2, 3),
  triplet16th('Triplet 16th', 240, 2, 3),
  dotted8th('Dotted 8th', 480, 3, 4),
  dotted16th('Dotted 16th', 240, 3, 4),
  scottish8th('Scottish 8th', 480, 1, 4),
  scottish16th('Scottish 16th', 240, 1, 4);

  const TripletFeel(this.label, this.unit, this.first, this.total);
  final String label;
  final int unit;
  final int first;
  final int total;
  double get division => unit * 2 * first / total;
}
