import '../services/run_comparison.dart';

String formatComparisonNumber(double value) =>
    value.abs() < 0.05 ? '0,0' : value.toStringAsFixed(1).replaceAll('.', ',');
String comparisonGroupLabel(ComparisonGroup group, bool average) =>
    average ? group.display.skiName : 'Åk ${group.display.runNumber}';
