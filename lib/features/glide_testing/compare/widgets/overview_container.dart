import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../common/input/hands_free_controls_factory.dart';

import 'package:skidpark/features/glide_testing/compare/models/graph_line.dart';
import 'package:skidpark/features/glide_testing/compare/widgets/compare_graph.dart';

import '../compare_runs_view_model.dart';
import '../services/run_comparison.dart';

class OverviewGraph extends StatelessWidget {
  final bool profile;
  const OverviewGraph({super.key, this.profile = false});

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<CompareRunsViewModel>();
    final controls = context.read<HandsFreeControlsFactory>();
    final selectedRuns = viewModel.currentDisplayRuns;
    if (selectedRuns.isNotEmpty &&
        selectedRuns.every((r) => r.positionData.isEmpty)) {
      return const Center(
        child: Text('Åken saknar användbara hastighetspunkter.'),
      );
    }
    return CompareGraph(
      window: !profile
          ? null
          : switch (viewModel.profileQuestion) {
              ProfileQuestion.earlyChange => viewModel.windows.early,
              ProfileQuestion.lateLoss => viewModel.windows.late,
              _ => null,
            },
      threshold:
          profile && viewModel.profileQuestion == ProfileQuestion.timeAbove
          ? viewModel.speedThreshold.toDouble()
          : null,
      lines: selectedRuns
          .where((run) => run.positionData.isNotEmpty)
          .map(
            (r) => GraphLine.fromEnrichedTestRun(
              r,
              viewModel.calculateRunLabel(r),
            ),
          )
          .toList(),
      maxY: selectedRuns.map((r) => r.maxSpeedKmh).fold(0, math.max),
      highlightedLineId: viewModel.highlightedRunId,
      emptyGraphContent: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (viewModel.testRuns.isNotEmpty) ...[
              Text("Välj ett eller flera åk i kontrollpanelen"),
              SizedBox(height: 12),
            ],
            if (controls.isSupported)
              Text(
                'Tips: ${controls.instructions.openRun}',
                style: TextStyle(fontStyle: FontStyle.italic),
              ),
          ],
        ),
      ),
    );
  }
}
