import 'dart:async';
import 'dart:developer';

import 'package:flutter/foundation.dart';
import 'package:skidpark/common/database/database.dart';
import 'package:skidpark/common/database/models/exported_glide_test.dart';
import 'package:skidpark/common/database/repository/glide_test_repository.dart';
import 'package:skidpark/common/database/repository/test_run_repository.dart';
import 'package:skidpark/features/glide_testing/compare/models/analysis_page.dart';
import 'package:skidpark/features/glide_testing/compare/models/enriched_test_run.dart';
import 'package:skidpark/features/glide_testing/compare/services/average_per_ski_calculator.dart';
import 'package:skidpark/features/glide_testing/compare/services/release_point_analysis.dart';
import 'package:skidpark/features/glide_testing/compare/services/run_data_processor.dart';
import 'package:skidpark/features/glide_testing/compare/widgets/release_point_analysis/release_point_controls.dart';
import 'package:skidpark/features/glide_testing/models/decoded_test_run.dart';

import 'test_notes_view_model.dart';
import 'services/run_comparison.dart';

class CompareRunsViewModel extends ChangeNotifier {
  final TestRunRepository _testRunRepository;
  final GlideTestRepository _glideTestRepository;
  late final TestNotesViewModel notesEditor;

  StreamSubscription? _runsSubscription;
  StreamSubscription? _glideTestSubscription;
  StreamSubscription<List<StoredSkiData>>? _selectedSkisSubscription;
  List<StoredSkiData> _selectedSkis = const [];
  List<StoredSkiData> get selectedSkis => _selectedSkis;

  StoredGlideTestData? _glideTest;
  List<DecodedTestRun> _rawRuns = [];
  List<EnrichedTestRun> _testRuns = [];
  List<EnrichedTestRun> _releasePointTestRuns = [];
  List<EnrichedTestRun> _averageRunPerSki = [];

  bool _useAverageView = false;

  bool get useAverageView => _useAverageView;
  int? _highlightedRunId;

  int? get highlightedRunId => _highlightedRunId;

  final List<int> _deselectedRunIds = [];

  AnalysisPage _activeAnalysisPage = AnalysisPage.overview;

  final _traces = <int, ComparisonTrace>{};
  ComparisonWindows _automaticWindows = const ComparisonWindows(null, null);
  final _customWindows = <ProfileQuestion, DistanceWindow>{};
  int maxWindowMeter = 0;
  ComparisonWindows get windows => ComparisonWindows(
    _customWindows[ProfileQuestion.earlyChange] ?? _automaticWindows.early,
    _customWindows[ProfileQuestion.lateLoss] ?? _automaticWindows.late,
  );

  DistanceWindow? automaticWindow(ProfileQuestion question) =>
      question == ProfileQuestion.earlyChange
      ? _automaticWindows.early
      : _automaticWindows.late;

  int comparableRunCount(ProfileQuestion question) => currentSelectedTestRuns
      .where(
        (run) =>
            _traces[run.id]?.measure(
              question,
              windows,
              speedThreshold.toDouble(),
            ) !=
            null,
      )
      .length;

  void setProfileWindow(ProfileQuestion question, DistanceWindow? window) {
    if (question == ProfileQuestion.timeAbove) return;
    if (window == null) {
      _customWindows.remove(question);
    } else {
      if (window.start < 0 ||
          window.end > maxWindowMeter ||
          window.end - window.start < 10) {
        return;
      }
      _customWindows[question] = window;
    }
    notifyListeners();
  }

  void _updateWindowBounds() {
    _automaticWindows = ComparisonWindows.forTest(_traces.values);
    maxWindowMeter = 0;
    for (final trace in _traces.values) {
      final endMeter = trace.reach.floor();
      if (endMeter > maxWindowMeter) maxWindowMeter = endMeter;
    }
    _customWindows.removeWhere((_, window) => window.end > maxWindowMeter);
  }

  ProfileQuestion profileQuestion = ProfileQuestion.earlyChange;
  int speedThreshold = 20;
  double? comparisonMeter;
  bool inspectDifferenceAtMeter = false;

  void setInspectDifferenceAtMeter(bool inspect) {
    inspectDifferenceAtMeter = inspect;
    notifyListeners();
  }

  final _referenceIds = <bool, int>{};

  List<ComparisonGroup> get comparisonGroups {
    final selected = currentSelectedTestRuns;
    return currentDisplayRuns
        .map(
          (display) => ComparisonGroup(
            display,
            useAverageView
                ? selected.where((run) => run.skiId == display.skiId).toList()
                : [display],
            _traces,
          ),
        )
        .toList();
  }

  final _differenceCurves = <(int, int), DifferenceCurve>{};

  DifferenceCurve differenceCurve(
    ComparisonGroup group,
    ComparisonGroup reference,
  ) => _differenceCurves.putIfAbsent((
    group.display.id,
    reference.display.id,
  ), () => DifferenceCurve.between(group, reference));

  int? get referenceId => _referenceIds[useAverageView];

  void setReference(int id) {
    _differenceCurves.clear();
    _referenceIds[useAverageView] = id;
    _highlightedRunId = null;
    notifyListeners();
  }

  void setComparisonMeter(double distanceMeters) {
    comparisonMeter = distanceMeters;
    notifyListeners();
  }

  void setProfileQuestion(ProfileQuestion question) {
    profileQuestion = question;
    notifyListeners();
  }

  void setSpeedThreshold(int speed) {
    speedThreshold = speed;
    profileQuestion = ProfileQuestion.timeAbove;
    notifyListeners();
  }

  double? _releasePoint;

  ReleasePointAnalysisMode _releasePointAnalysisMode =
      ReleasePointAnalysisMode.edit;

  ReleasePointAnalysisMode get releasePointAnalysisMode =>
      _releasePointAnalysisMode;

  double get releasePoint {
    if (_releasePoint != null) {
      return _releasePoint!;
    } else {
      final positions = currentSelectedTestRuns
          .expand((run) => run.positionData)
          .toList();
      if (positions.isEmpty) return 0;
      return positions
          .reduce(
            (a, b) => a.speed > b.speed ? a : b,
          ) // Finding max speed of any run
          .distanceTraveled;
    }
  }

  AnalysisPage get activeAnalysisPage => _activeAnalysisPage;

  bool get isLoading => _glideTest == null;

  bool _isEditingDetails = false;
  bool _hasUnsavedDetails = false;
  bool _isSavingDetails = false;
  bool get isEditingTitle => _isEditingDetails;
  bool get isEditingDetails =>
      _isEditingDetails ||
      notesEditor.isEditing ||
      notesEditor.hasUnsavedChanges ||
      notesEditor.isSaving;
  bool get hasUnsavedDetails =>
      _hasUnsavedDetails || notesEditor.hasUnsavedChanges;
  bool get isSavingDetails => _isSavingDetails;

  void beginEditingDetails() {
    _isEditingDetails = true;
    notifyListeners();
  }

  void setDetailsChanged(bool changed) {
    if (_hasUnsavedDetails == changed) return;
    _hasUnsavedDetails = changed;
    notifyListeners();
  }

  void cancelEditingDetails() {
    notesEditor.discardUnsavedChanges();
    _isEditingDetails = false;
    _hasUnsavedDetails = false;
    notifyListeners();
  }

  Future<void> saveTitle(String title) async {
    if (_isSavingDetails) return;
    _isSavingDetails = true;
    notifyListeners();
    try {
      final id = _glideTest!.id;
      await _glideTestRepository.updateTitle(id, title);
      _glideTest = await _glideTestRepository.getTestById(id);
      _isEditingDetails = false;
      _hasUnsavedDetails = false;
    } finally {
      _isSavingDetails = false;
      notifyListeners();
    }
  }

  List<EnrichedTestRun> get testRuns => _testRuns;

  List<EnrichedTestRun> get currentSelectedTestRuns =>
      _testRuns.where((run) => !_deselectedRunIds.contains(run.id)).toList();

  List<EnrichedTestRun> get currentSelectedReleasePointTestRuns {
    if (_useAverageView) {
      return _releasePointTestRuns;
    } else {
      return _releasePointTestRuns
          .where((run) => !_deselectedRunIds.contains(run.id))
          .toList();
    }
  }

  StoredGlideTestData? get glideTest => _glideTest;

  bool get useSensorFusion => _glideTest?.useSensorFusion ?? false;

  String get testTitle => _glideTest?.title ?? "";

  List<EnrichedTestRun> get currentDisplayRuns {
    if (useAverageView) {
      return _averageRunPerSki;
    } else {
      return currentSelectedTestRuns;
    }
  }

  bool get areAllRunsSelected {
    if (_testRuns.isEmpty) return false;
    return _testRuns.every((run) => !_deselectedRunIds.contains(run.id));
  }

  CompareRunsViewModel({
    required this._testRunRepository,
    required GlideTestRepository glideTestRepository,
    required int glideTestId,
  }) : _glideTestRepository = glideTestRepository {
    log("Starting CompareRunsViewModel for glideTest $glideTestId");
    notesEditor = TestNotesViewModel(glideTestRepository, glideTestId)
      ..addListener(notifyListeners);
    _listenToGlideTest(glideTestId);
    _listenToRuns(glideTestId);
    _selectedSkisSubscription = _glideTestRepository
        .watchSkisForTest(glideTestId, includeArchived: true)
        .listen((skis) {
          _selectedSkis = skis;
          notifyListeners();
        });
  }

  void toggleSelectedTestRun(EnrichedTestRun testRun) {
    if (_highlightedRunId == testRun.id) _highlightedRunId = null;
    if (_deselectedRunIds.contains(testRun.id)) {
      _deselectedRunIds.remove(testRun.id);
    } else {
      _deselectedRunIds.add(testRun.id);
    }

    _refreshSelection();
    notifyListeners();
  }

  void toggleSelectAllRuns() {
    _highlightedRunId = null;
    if (areAllRunsSelected) {
      final allIds = _testRuns.map((r) => r.id).toList();
      _deselectedRunIds.clear();
      _deselectedRunIds.addAll(allIds);
    } else {
      _deselectedRunIds.clear();
    }

    _refreshSelection();
    notifyListeners();
  }

  bool isRunSelected(int testRunId) {
    return !_deselectedRunIds.contains(testRunId);
  }

  void setUseSensorFusion(bool shouldUse) {
    _glideTestRepository.setUseSensorFusion(_glideTest!.id, shouldUse);
    notifyListeners();
  }

  void setCurrentAnalysisPage(AnalysisPage page) {
    _activeAnalysisPage = page;
    notifyListeners();
  }

  void setReleasePoint(double newValue) {
    _releasePoint = newValue;
    notifyListeners();
  }

  void toggleAverageView(bool shouldUse) {
    _differenceCurves.clear();
    _useAverageView = shouldUse;
    _highlightedRunId = null;
    if (shouldUse) {
      _recalculateAverages();
    }
    notifyListeners();
  }

  void toggleHighlightedRun(int runId) {
    if (_highlightedRunId == runId) {
      _highlightedRunId = null;
    } else {
      _highlightedRunId = runId;
    }
    notifyListeners();
  }

  void triggerReleasePointAnalysis() {
    _releasePointAnalysisMode = ReleasePointAnalysisMode.view;
    _recalculateReleasePointAnalysisIfActive();

    notifyListeners();
  }

  void enterEditReleasePointAnalysisMode() {
    _releasePointAnalysisMode = ReleasePointAnalysisMode.edit;
    notifyListeners();
  }

  Future<ExportedGlideTest> exportAllGlideTestData() {
    final test = _glideTest;
    if (test == null) throw StateError('Testet är inte tillgängligt.');
    return _glideTestRepository.exportRelatedData(test.id);
  }

  String calculateRunLabel(EnrichedTestRun run) {
    if (_useAverageView) {
      return "${run.skiName} (${run.runNumber} åk)";
    } else {
      return "Åk ${run.runNumber} - ${run.skiName}";
    }
  }

  Future<void> deleteCurrentGlideTest() {
    return _glideTestRepository.deleteGlideTest(glideTest!.id);
  }

  void deleteTestRun(int testRunId) {
    // The Dismissible widget that performs the delete required immediate delete, else it throws an error.
    // No time to wait for the DB to refresh the stream
    _rawRuns.removeWhere((run) => run.id == testRunId);
    _testRuns.removeWhere((run) => run.id == testRunId);
    if (_highlightedRunId == testRunId) _highlightedRunId = null;
    _deselectedRunIds.remove(testRunId);
    _traces.remove(testRunId);
    _updateWindowBounds();
    _refreshSelection();
    notifyListeners();

    _testRunRepository.deleteById(testRunId);
  }

  void _listenToGlideTest(int glideTestId) {
    _glideTestSubscription = _glideTestRepository
        .watchTestById(glideTestId)
        .listen((test) {
          if (test == null) return;

          final sensorFusionChanged =
              _glideTest?.useSensorFusion != test.useSensorFusion;
          _glideTest = test;
          notesEditor.updateSavedNotes(test.notes);
          if (sensorFusionChanged) _recalculate();
          notifyListeners();
        });
  }

  void _listenToRuns(int glideTestId) {
    _runsSubscription = _testRunRepository
        .streamByGlideTest(glideTestId)
        .listen((storedRuns) {
          _rawRuns = storedRuns;
          _recalculate();
          notifyListeners();
        });
  }

  void _recalculate() {
    log("Recalculating runs. SensorFusion: $useSensorFusion");

    _traces.clear();
    _testRuns = _rawRuns.map(_calculateTestRunData).toList();
    _updateWindowBounds();
    _refreshSelection();
  }

  void _refreshSelection() {
    _differenceCurves.clear();
    if (useAverageView) _recalculateAverages();
    if (!currentDisplayRuns.any((run) => run.id == _highlightedRunId)) {
      _highlightedRunId = null;
    }
    final selected = currentSelectedTestRuns;
    for (final mode in [false, true]) {
      // Averaged runs use the negative ski ID as their display ID.
      final ids = selected.map((r) => mode ? -r.skiId : r.id);
      if (!ids.contains(_referenceIds[mode])) {
        if (ids.isEmpty) {
          _referenceIds.remove(mode);
        } else {
          _referenceIds[mode] = ids.first;
        }
      }
    }
  }

  void _recalculateAverages() {
    log("Recalculating average per ski");
    _averageRunPerSki = AveragePerSkiCalculator.calculateAveragedRuns(
      currentSelectedTestRuns,
    );
  }

  void _recalculateReleasePointAnalysisIfActive() {
    if (_releasePointAnalysisMode == ReleasePointAnalysisMode.view) {
      final runs = _useAverageView
          ? _averageRunPerSki
          : currentSelectedTestRuns;
      _releasePointTestRuns = ReleasePointAnalysis.performAnalysis(
        testRuns: runs,
        releasePoint: releasePoint,
      );
    }
  }

  EnrichedTestRun _calculateTestRunData(DecodedTestRun storedRun) {
    // calculate max speed on raw data, to not lose speed by interpolation.
    final maxSpeed = RunDataProcessor.calculateMaxSpeed(storedRun.gpsData);
    final validFixes = {
      for (final event in storedRun.gpsEvents)
        if (event.usableSpeed) event.position,
    };
    final timed = RunDataProcessor.calculateTimedPositions(
      usableSpeedFixes: validFixes,
      rawPositions: storedRun.gpsData,
      accelerometerReadings: storedRun.accelerometerEvents,
      useSensorFusion: useSensorFusion,
    );
    _traces[storedRun.id] = ComparisonTrace(
      timed,
      validFixes.map((p) => p.timestamp).toSet(),
      missingFinish:
          timed.isNotEmpty &&
          storedRun.gpsEvents.isNotEmpty &&
          ((useSensorFusion && storedRun.accelerometerEvents.isNotEmpty) ||
              !storedRun.gpsEvents.last.usableSpeed) &&
          storedRun.gpsEvents.last.position.timestamp.isAfter(
            timed.last.timestamp,
          ),
    );
    final normalizedPositions = RunDataProcessor.resampleByDistance(timed, 2);
    final totalDistance = normalizedPositions.isNotEmpty
        ? normalizedPositions.last.distanceTraveled
        : 0.0;
    final averageSpeed = RunDataProcessor.calculateAverageSpeed(
      normalizedPositions,
    );

    return EnrichedTestRun(
      storedRun.id,
      storedRun.startedAt,
      storedRun.skiId,
      storedRun.glideTestId,
      storedRun.elapsedSeconds,
      totalDistance,
      _msToKmh(averageSpeed),
      _msToKmh(maxSpeed),
      storedRun.skiName,
      normalizedPositions,
      storedRun.runNumber,
    );
  }

  double _msToKmh(double ms) {
    return ms * 3.6;
  }

  @override
  void dispose() {
    notesEditor.removeListener(notifyListeners);
    notesEditor.dispose();
    _runsSubscription?.cancel();
    _glideTestSubscription?.cancel();
    _selectedSkisSubscription?.cancel();
    super.dispose();
  }
}
