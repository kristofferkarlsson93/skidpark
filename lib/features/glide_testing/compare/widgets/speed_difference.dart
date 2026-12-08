import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../compare_runs_view_model.dart';
import '../services/run_comparison.dart';

import 'comparison_format.dart';

double? _speedDifferenceKmh(
  ComparisonGroup group,
  ComparisonGroup reference,
  double distanceMeters,
) {
  final speed = group.speedAt(distanceMeters);
  final baseline = reference.speedAt(distanceMeters);
  return speed == null || baseline == null ? null : speed - baseline;
}

double _comparisonEndMeter(
  List<ComparisonGroup> groups,
  ComparisonGroup reference,
) {
  final longest = groups
      .where((group) => group != reference)
      .fold(
        0.0,
        (furthestMeter, group) => math.max(furthestMeter, group.reach),
      );
  return math.min(longest, reference.reach);
}

// Start where as many selected runs as possible can be read together.
double _selectedOrBestCoveredMeter(
  double? requested,
  List<ComparisonGroup> groups,
  ComparisonGroup reference,
  double limit,
) {
  if (requested != null) return requested.clamp(0, limit).toDouble();
  final boundaries = {
    0.0,
    for (final group in groups)
      ...group.boundaries.where(
        (distanceMeters) => distanceMeters >= 0 && distanceMeters <= limit,
      ),
  }.toList()..sort();
  var bestCoveredMeter = 0.0;
  var mostAvailableGroups = 0;
  for (final distanceMeters in boundaries) {
    if (reference.speedAt(distanceMeters) == null) continue;
    final available = groups
        .where(
          (group) =>
              group != reference && group.speedAt(distanceMeters) != null,
        )
        .length;
    if (available > mostAvailableGroups) {
      mostAvailableGroups = available;
      bestCoveredMeter = distanceMeters;
    }
    if (mostAvailableGroups == groups.length - 1) break;
  }
  return bestCoveredMeter;
}

class _ReferenceSelector extends StatelessWidget {
  final ComparisonGroup reference;
  final List<ComparisonGroup> groups;
  final CompareRunsViewModel viewModel;
  const _ReferenceSelector(this.reference, this.groups, this.viewModel);
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            isExpanded: true,
            value: reference.display.id,
            borderRadius: BorderRadius.circular(14),
            dropdownColor: theme.colorScheme.surfaceContainerHigh,
            icon: Icon(Icons.expand_more, color: theme.colorScheme.primary),
            selectedItemBuilder: (context) => [
              for (final group in groups)
                Row(
                  children: [
                    Text('Referens', style: theme.textTheme.labelMedium),
                    const SizedBox(width: 10),
                    Icon(Icons.circle, size: 9, color: group.display.runColor),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        comparisonGroupLabel(group, viewModel.useAverageView),
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
            ],
            items: [
              for (final group in groups)
                DropdownMenuItem(
                  value: group.display.id,
                  child: Row(
                    children: [
                      Icon(Icons.circle, size: 9, color: group.display.runColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          comparisonGroupLabel(group, viewModel.useAverageView),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            onChanged: (id) {
              if (id != null) viewModel.setReference(id);
            },
          ),
        ),
      ),
    );
  }
}

class SpeedDifferenceChart extends StatelessWidget {
  const SpeedDifferenceChart({super.key});
  List<LineChartBarData> _chartLines(
    CompareRunsViewModel viewModel,
    List<ComparisonGroup> groups,
    ComparisonGroup reference,
    Color surfaceColor,
  ) {
    final bars = <LineChartBarData>[];
    for (final group in groups.where((group) => group != reference)) {
      final curve = viewModel.differenceCurve(group, reference);
      final spots = <FlSpot>[
        for (final segment in curve.segments) ...[
          if (segment != curve.segments.first) FlSpot.nullSpot,
          for (final point in segment) FlSpot(point.meter, point.delta),
        ],
      ];
      if (spots.isEmpty) continue;
      final endpoints = <FlSpot>{spots.first, spots.last};
      for (var i = 1; i < spots.length - 1; i++) {
        if (spots[i] == FlSpot.nullSpot) {
          endpoints.addAll([spots[i - 1], spots[i + 1]]);
        }
      }
      final highlighted = viewModel.highlightedRunId;
      final faded =
          highlighted != null &&
          highlighted != reference.display.id &&
          highlighted != group.display.id;
      bars.add(
        LineChartBarData(
          spots: spots,
          color: faded
              ? group.display.runColor.withAlpha(75)
              : group.display.runColor,
          barWidth: highlighted == group.display.id ? 4 : 2.5,
          dotData: FlDotData(
            show: true,
            checkToShowDot: (spot, _) => endpoints.contains(spot),
            getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
              radius: 3,
              color: bar.color!,
              strokeWidth: 1,
              strokeColor: surfaceColor,
            ),
          ),
        ),
      );
    }
    return bars;
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<CompareRunsViewModel>();
    final groups = viewModel.comparisonGroups;
    if (groups.length < 2) {
      return Center(
        child: Text(
          groups.isEmpty
              ? 'Ingen data vald'
              : viewModel.useAverageView
              ? 'Välj minst två skidpar med åk.'
              : 'Välj minst två åk.',
        ),
      );
    }
    final reference = groups.firstWhere(
      (group) => group.display.id == viewModel.referenceId,
    );
    final chartEndMeters = _comparisonEndMeter(groups, reference);
    final bars = _chartLines(
      viewModel,
      groups,
      reference,
      Theme.of(context).colorScheme.surface,
    );
    final theme = Theme.of(context);
    final limit = bars
        .expand((line) => line.spots)
        .where((point) => point != FlSpot.nullSpot)
        .fold(
          1.0,
          (largestDifference, point) =>
              math.max(largestDifference, point.y.abs()),
        );
    final verticalLimitKmh = (limit / 2).ceil() * 2.0;
    const hidden = AxisTitles(sideTitles: SideTitles(showTitles: false));
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, kToolbarHeight + 2, 12, 8),
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 10, right: 12),
                child: bars.isEmpty
                    ? const Center(
                        child: Text(
                          'Ingen sträcka har fartvärden för både referensen och ett annat åk.',
                        ),
                      )
                    : LineChart(
                        LineChartData(
                          lineTouchData: LineTouchData(
                            touchTooltipData: LineTouchTooltipData(
                              fitInsideVertically: true,
                              fitInsideHorizontally: true,
                              getTooltipColor: (touchedSpot) => theme.cardColor,
                              getTooltipItems: (touchedSpots) =>
                                  touchedSpots.map((spot) {
                                    return LineTooltipItem(
                                      '${spot.y.toStringAsFixed(2)} km/h',
                                      TextStyle(color: spot.bar.color),
                                    );
                                  }).toList(),
                            ),
                          ),
                          minX: 0,
                          maxX: chartEndMeters,
                          minY: -verticalLimitKmh,
                          maxY: verticalLimitKmh,
                          titlesData: const FlTitlesData(
                            topTitles: hidden,
                            rightTitles: hidden,
                            leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 36,
                              ),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 26,
                                maxIncluded: false,
                              ),
                            ),
                          ),
                          gridData: const FlGridData(drawVerticalLine: false),
                          borderData: FlBorderData(show: false),
                          lineBarsData: bars,
                          clipData: const FlClipData.all(),
                          extraLinesData: ExtraLinesData(
                            horizontalLines: [
                              HorizontalLine(
                                y: 0,
                                color: theme.colorScheme.onSurfaceVariant,
                                strokeWidth: 1,
                              ),
                            ],
                            verticalLines: [
                              if (viewModel.inspectDifferenceAtMeter)
                                VerticalLine(
                                  x: _selectedOrBestCoveredMeter(
                                    viewModel.comparisonMeter,
                                    groups,
                                    reference,
                                    chartEndMeters,
                                  ),
                                  color: theme.colorScheme.onSurfaceVariant,
                                  strokeWidth: 1,
                                  dashArray: [4, 4],
                                ),
                            ],
                          ),
                        ),
                        duration: Duration.zero,
                      ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                bars.isNotEmpty &&
                        reference.speedAt(reference.reach) != null &&
                        groups.any(
                          (group) =>
                              group.reach > reference.reach &&
                              group.speedAt(reference.reach) != null,
                        )
                    ? 'Referensens sista mätpunkt · ${formatComparisonNumber(reference.reach)} m'
                    : 'm',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SpeedDifferencePanel extends StatelessWidget {
  const SpeedDifferencePanel({super.key});
  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<CompareRunsViewModel>();
    final groups = viewModel.comparisonGroups;
    if (groups.length < 2) return const SizedBox.shrink();
    final reference = groups.firstWhere(
      (group) => group.display.id == viewModel.referenceId,
    );
    final limit = _comparisonEndMeter(groups, reference);
    final distanceMeters = _selectedOrBestCoveredMeter(
      viewModel.comparisonMeter,
      groups,
      reference,
      limit,
    );
    final others = groups.where((group) => group != reference).toList();
    final shares = {
      for (final group in others)
        group: viewModel.differenceCurve(group, reference).share,
    };
    final lengths = shares.values
        .map(
          (share) =>
              share == null ? null : formatComparisonNumber(share.meters),
        )
        .toSet();
    final sharedLength = lengths.length == 1 ? lengths.first : null;
    final inspect = viewModel.inspectDifferenceAtMeter;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        _ReferenceSelector(reference, groups, viewModel),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Hela sträckan')),
            ButtonSegment(value: true, label: Text('Vid en punkt')),
          ],
          selected: {inspect},
          showSelectedIcon: false,
          onSelectionChanged: (choice) =>
              viewModel.setInspectDifferenceAtMeter(choice.single),
        ),
        if (inspect && limit > 0)
          Row(
            children: [
              Text('${formatComparisonNumber(distanceMeters)} m'),
              Expanded(
                child: Slider(
                  value: distanceMeters,
                  max: limit,
                  onChanged: viewModel.setComparisonMeter,
                  semanticFormatterCallback: (meter) =>
                      '${formatComparisonNumber(meter)} meter',
                ),
              ),
            ],
          ),
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: DefaultTextStyle(
            style: theme.textTheme.labelMedium!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            child: _DifferenceColumns(
              name: Text(viewModel.useAverageView ? 'Skidpar' : 'Åk'),
              values: inspect
                  ? const ['Skillnad i km/h']
                  : const ['Snabbare', 'Jämnt', 'Långsammare'],
            ),
          ),
        ),
        for (final group in others)
          _DifferenceRow(
            group: group,
            label: comparisonGroupLabel(group, viewModel.useAverageView),
            selected: viewModel.highlightedRunId == group.display.id,
            inspectPoint: inspect,
            distanceMeters: distanceMeters,
            speedDifferenceKmh: _speedDifferenceKmh(
              group,
              reference,
              distanceMeters,
            ),
            share: shares[group],
            showDistance: !inspect && sharedLength == null,
            onTap: () => viewModel.toggleHighlightedRun(group.display.id),
          ),
        if (!inspect && sharedLength != null)
          Text(
            'Jämförd sträcka: $sharedLength m',
            style: theme.textTheme.bodySmall,
          ),
        if (!inspect && shares.values.any((share) => share == null))
          Text('– Ingen gemensam mätsträcka', style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _DifferenceRow extends StatelessWidget {
  final ComparisonGroup group;
  final String label;
  final bool selected;
  final bool inspectPoint;
  final double distanceMeters;
  final double? speedDifferenceKmh;
  final DistanceShare? share;
  final bool showDistance;
  final VoidCallback onTap;
  const _DifferenceRow({
    required this.group,
    required this.label,
    required this.selected,
    required this.inspectPoint,
    required this.distanceMeters,
    required this.speedDifferenceKmh,
    required this.share,
    required this.showDistance,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final share = this.share;
    final List<String> values;
    final String spokenSummary;
    if (inspectPoint) {
      final difference = speedDifferenceKmh;
      final signedSpeed = difference == null
          ? '–'
          : '${difference >= 0.05 ? '+' : ''}${formatComparisonNumber(difference)}';
      values = [signedSpeed];
      spokenSummary =
          '$label, $signedSpeed km/h vid ${formatComparisonNumber(distanceMeters)} meter';
    } else if (share == null) {
      values = const ['–', '–', '–'];
      spokenSummary = '$label, ingen gemensam mätsträcka';
    } else {
      values = ['${share.faster} %', '${share.even} %', '${share.slower} %'];
      spokenSummary =
          '$label, snabbare ${values[0]}, jämnt ${values[1]}, långsammare ${values[2]}. Jämförd sträcka ${formatComparisonNumber(share.meters)} meter';
    }
    return Semantics(
      button: true,
      selected: selected,
      label: spokenSummary,
      child: InkWell(
        onTap: onTap,
        child: ExcludeSemantics(
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.center,
            color: selected ? theme.colorScheme.secondaryContainer : null,
            child: _DifferenceColumns(
              name: Row(
                children: [
                  Icon(Icons.circle, size: 9, color: group.display.runColor),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label),
                        if (showDistance && share != null)
                          Text(
                            '${formatComparisonNumber(share.meters)} m',
                            style: theme.textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              values: values,
            ),
          ),
        ),
      ),
    );
  }
}

class _DifferenceColumns extends StatelessWidget {
  final Widget name;
  final List<String> values;
  const _DifferenceColumns({required this.name, required this.values});

  int _columnWidth(int index) {
    if (values.length == 1) return 6;
    // The final percentage column has the longest heading ("Långsammare").
    return index == 2 ? 4 : 3;
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(flex: 4, child: name),
      for (var i = 0; i < values.length; i++)
        Expanded(
          flex: _columnWidth(i),
          child: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Text(values[i], textAlign: TextAlign.end),
          ),
        ),
    ],
  );
}
