import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../compare_runs_view_model.dart';
import '../services/profile_ranking.dart';
import '../services/run_comparison.dart';
import 'comparison_format.dart';

String _formatWindow(DistanceWindow? window) => window == null
    ? '(saknar gemensamt intervall)'
    : '${window.start}–${window.end} m';
String _questionTitle(
  CompareRunsViewModel viewModel,
  ProfileQuestion question,
) => switch (question) {
  ProfileQuestion.earlyChange =>
    'Hur förändrades farten vid ${_formatWindow(viewModel.windows.early)}?',
  ProfileQuestion.timeAbove =>
    'Hur länge var farten över ${viewModel.speedThreshold} km/h?',
  ProfileQuestion.lateLoss =>
    'Hur mycket fart tappades vid ${_formatWindow(viewModel.windows.late)}?',
};

class RunProfilePanel extends StatefulWidget {
  const RunProfilePanel({super.key});
  @override
  State<RunProfilePanel> createState() => _RunProfilePanelState();
}

class _RunProfilePanelState extends State<RunProfilePanel> {
  ProfileQuestion? editing;
  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<CompareRunsViewModel>();
    final question = editing;
    if (question != null && viewModel.maxWindowMeter >= 10) {
      return _WindowEditor(
        viewModel: viewModel,
        question: question,
        onDone: () => setState(() => editing = null),
      );
    }
    return ListView(
      key: const PageStorageKey('profile-questions'),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      children: [
        for (final question in ProfileQuestion.values)
          _ProfileSection(
            viewModel: viewModel,
            question: question,
            onEdit: () {
              if (viewModel.windows.forQuestion(question) == null) {
                viewModel.setProfileWindow(question, (start: 0, end: 10));
              }
              viewModel.setProfileQuestion(question);
              setState(() => editing = question);
            },
          ),
      ],
    );
  }
}

class _WindowEditor extends StatelessWidget {
  final CompareRunsViewModel viewModel;
  final ProfileQuestion question;
  final VoidCallback onDone;
  const _WindowEditor({
    required this.viewModel,
    required this.question,
    required this.onDone,
  });
  @override
  Widget build(BuildContext context) {
    final span = viewModel.windows.forQuestion(question) ?? (start: 0, end: 10);
    final automatic = viewModel.automaticWindow(question);
    final selected = viewModel.currentSelectedTestRuns;
    final count = viewModel.comparableRunCount(question);
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                question == ProfileQuestion.earlyChange
                    ? 'Tidig fartändring'
                    : 'Sent farttapp',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton(onPressed: onDone, child: const Text('Klar')),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text('Från ${span.start} m'), Text('Till ${span.end} m')],
        ),
        RangeSlider(
          values: RangeValues(span.start.toDouble(), span.end.toDouble()),
          max: viewModel.maxWindowMeter.toDouble(),
          divisions: viewModel.maxWindowMeter,
          labels: RangeLabels('${span.start} m', '${span.end} m'),
          semanticFormatterCallback: (meters) => '${meters.round()} meter',
          onChanged: (selectedRange) {
            final start = selectedRange.start.round();
            final end = selectedRange.end.round();
            viewModel.setProfileWindow(
              question,
              start != span.start
                  ? (start: start.clamp(0, span.end - 10), end: span.end)
                  : (
                      start: span.start,
                      end: end.clamp(span.start + 10, viewModel.maxWindowMeter),
                    ),
            );
          },
        ),
        Text('$count av ${selected.length} åk kan jämföras'),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () {
              viewModel.setProfileWindow(question, null);
              onDone();
            },
            child: Text(
              automatic == null
                  ? 'Återställ automatiskt val'
                  : 'Återställ till ${automatic.start}–${automatic.end} m',
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfileSection extends StatelessWidget {
  final CompareRunsViewModel viewModel;
  final ProfileQuestion question;
  final VoidCallback onEdit;
  const _ProfileSection({
    required this.viewModel,
    required this.question,
    required this.onEdit,
  });
  @override
  Widget build(BuildContext context) {
    final unit = switch (question) {
      ProfileQuestion.earlyChange => 'km/h per sekund',
      ProfileQuestion.timeAbove => 's',
      ProfileQuestion.lateLoss => 'km/h',
    };
    final rows = rankProfileResults(
      viewModel.comparisonGroups,
      question,
      viewModel.windows,
      viewModel.speedThreshold.toDouble(),
    );
    String format(double? measuredValue, {bool partial = false}) =>
        measuredValue == null
        ? '–'
        : '${partial ? 'Minst ' : ''}${formatComparisonNumber(measuredValue)} $unit';
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          ListTile(
            title: Text(_questionTitle(viewModel, question)),
            selected: question == viewModel.profileQuestion,
            onTap: () => viewModel.setProfileQuestion(question),
          ),
          if (question != ProfileQuestion.timeAbove)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: viewModel.maxWindowMeter >= 10 ? onEdit : null,
                icon: const Icon(Icons.tune, size: 16),
                label: const Text('Ändra sträcka'),
              ),
            ),
          if (question == ProfileQuestion.timeAbove)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Sänk fartgränsen',
                  onPressed: viewModel.speedThreshold > 1
                      ? () => viewModel.setSpeedThreshold(
                          viewModel.speedThreshold - 1,
                        )
                      : null,
                  icon: const Icon(Icons.remove),
                ),
                Text('${viewModel.speedThreshold} km/h'),
                IconButton(
                  tooltip: 'Höj fartgränsen',
                  onPressed: () =>
                      viewModel.setSpeedThreshold(viewModel.speedThreshold + 1),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          for (final row in rows)
            if (viewModel.useAverageView)
              ExpansionTile(
                key: PageStorageKey(
                  'profile-${question.name}-${row.group.display.skiId}',
                ),
                title: Text(
                  '${row.group.display.skiName} · ${format(row.value, partial: row.hasPartialTime)}',
                ),
                subtitle: Text(
                  '${row.measuredRunCount} av ${row.measurements.length} åk',
                ),
                children: [
                  for (final measurement in row.measurements)
                    ListTile(
                      title: Text('Åk ${measurement.runNumber}'),
                      trailing: Text(
                        format(
                          measurement.value,
                          partial: measurement.hasPartialTime,
                        ),
                      ),
                    ),
                ],
              )
            else
              ListTile(
                dense: true,
                leading: Icon(
                  Icons.circle,
                  size: 12,
                  color: row.group.display.runColor,
                ),
                title: Text(comparisonGroupLabel(row.group, false)),
                trailing: Text(format(row.value, partial: row.hasPartialTime)),
                subtitle: row.value == null
                    ? Text(
                        question == ProfileQuestion.timeAbove
                            ? 'Fartvärden saknas för att mäta tiden.'
                            : 'Hela intervallet kunde inte mätas.',
                      )
                    : null,
                onTap: () {
                  viewModel.setProfileQuestion(question);
                  viewModel.toggleHighlightedRun(row.group.display.id);
                },
              ),
        ],
      ),
    );
  }
}
