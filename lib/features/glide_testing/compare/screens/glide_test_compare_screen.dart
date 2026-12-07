import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:skidpark/common/shared_widgets/hands_free_input_handler.dart';
import 'package:skidpark/features/glide_testing/compare/widgets/glide_test_more_menu.dart';

import '../../../../common/database/repository/glide_test_repository.dart';
import '../../../../common/feedback/feedback_service.dart';
import '../../../../common/feedback/feedback_fallback_dialog.dart';
import '../../../../common/database/repository/test_run_repository.dart';
import '../../../../common/input/hands_free_controls_factory.dart';
import '../../../../common/input/hands_free_input.dart';
import '../../compare/compare_runs_view_model.dart';
import '../../test_runs/data_recorder.dart';
import '../../test_runs/screen/run_recording_screen.dart';
import '../models/analysis_page.dart';
import '../services/glide_test_export_service.dart';
import '../widgets/analysis_workspace.dart';
import '../widgets/compare_controls.dart';

class GlideTestCompareScreen extends StatefulWidget {
  final int glideTestId;

  const GlideTestCompareScreen({super.key, required this.glideTestId});

  @override
  State<GlideTestCompareScreen> createState() => _GlideTestCompareScreenState();
}

class _GlideTestCompareScreenState extends State<GlideTestCompareScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _activateHandsFreeInput = true;
  bool _isDrawerOpen = false;
  bool _indicateNewRunMarked = false;
  bool _isStartingRecordingFlow = false;
  bool _handsFreeFailed = false;
  bool _isSharing = false;

  Future<void> _shareTest(
    BuildContext context,
    CompareRunsViewModel viewModel, {
    required bool forFeedback,
  }) async {
    if (_isSharing) return;
    final box = context.findRenderObject() as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    setState(() => _isSharing = true);
    try {
      if (!await viewModel.notesEditor.save()) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Anteckningen kunde inte sparas. Försök igen under Testet.',
              ),
            ),
          );
        }
        return;
      }
      if (!context.mounted) return;
      if (forFeedback) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            scrollable: true,
            title: const Text('Skicka test till Glidlabbet'),
            content: const Text(
              'Testfilen innehåller alla åk, GPS-positioner, tidpunkter, '
              'sensordata, anteckningar och enhetsinformation. '
              'Den skickas till ${FeedbackService.emailAddress}.\n\n'
              'Du kan beskriva dina observationer och granska mejlet innan '
              'du själv skickar det.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Avbryt'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Fortsätt till mejl'),
              ),
            ],
          ),
        );
        if (confirmed != true || !context.mounted) return;
      }
      final data = await viewModel.exportAllGlideTestData();
      if (!context.mounted) return;
      if (forFeedback) {
        final file = await GlideTestExportService.writeExport(data);
        if (!context.mounted) return;
        try {
          await FeedbackService.compose(
            testTitle: data.test.title,
            attachmentPath: file.path,
            deviceInfo: data.deviceInfo,
          );
          return;
        } catch (error) {
          if (!context.mounted) return;
          final exportInstead = await showFeedbackFallback(
            context,
            hasAttachment: true,
          );
          if (!exportInstead || !context.mounted) return;
        }
      }
      await GlideTestExportService.exportAndShare(
        data,
        sharePositionOrigin: origin,
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Kunde inte förbereda eller dela testet. Försök igen.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _openRunRecorder(BuildContext context) async {
    if (_isSharing ||
        _isStartingRecordingFlow ||
        _isDrawerOpen ||
        context.read<CompareRunsViewModel>().isEditingTitle ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _isStartingRecordingFlow = true;

    DataRecorder? dataRecorder;
    try {
      final notesSaved = await context
          .read<CompareRunsViewModel>()
          .notesEditor
          .finishEditing();
      if (!notesSaved || !context.mounted) return;
      final test = await context.read<GlideTestRepository>().getTestById(
        widget.glideTestId,
      );
      if (test == null || test.isExample || !context.mounted) return;

      final hasPermissions = await DataRecorder.handleLocationPermissions(
        context,
      );
      if (!hasPermissions || !context.mounted) return;

      final activeRecorder = DataRecorder();
      dataRecorder = activeRecorder;
      activeRecorder.startGPSSubscription(GpsMode.passive);
      setState(() => _activateHandsFreeInput = false);

      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (context) => RunRecorderScreen(
            glideTestId: widget.glideTestId,
            dataRecorder: activeRecorder,
          ),
        ),
      );
    } finally {
      await dataRecorder?.close();
      dataRecorder?.dispose();
      _isStartingRecordingFlow = false;
      if (mounted) {
        setState(() {
          _indicateNewRunMarked = false;
          _activateHandsFreeInput = true;
        });
      }
    }
  }

  void _deleteGlideTest(
    BuildContext context,
    CompareRunsViewModel viewModel,
  ) async {
    bool didConfirm =
        await showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Radera "${viewModel.testTitle}"?'),
            content: Text(
              'Är du säker på att du vill radera "${viewModel.testTitle}"? All testdata i detta test kommer gå förlorad.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Avbryt'),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Radera'),
              ),
            ],
          ),
        ) ??
        false; // in case of discard (click outside) return false.

    if (didConfirm && context.mounted) {
      await viewModel.deleteCurrentGlideTest();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Testet raderat')));
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final glideTestRepository = context.read<GlideTestRepository>();
    final testRunRepository = context.read<TestRunRepository>();
    final theme = Theme.of(context);
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => CompareRunsViewModel(
            testRunRepository: testRunRepository,
            glideTestRepository: glideTestRepository,
            glideTestId: widget.glideTestId,
          ),
        ),
      ],
      child: SafeArea(
        bottom: false,
        child: Consumer<CompareRunsViewModel>(
          builder: (context, viewModel, _) => HandsFreeInputHandler(
            controller: context.read<HandsFreeControlsFactory>().controller,
            stage: HandsFreeStage.overview,
            enabled:
                _activateHandsFreeInput &&
                !_isSharing &&
                !_isDrawerOpen &&
                !viewModel.isEditingDetails &&
                !_handsFreeFailed &&
                viewModel.glideTest != null &&
                !viewModel.glideTest!.isExample,
            onError: (message) {
              setState(() => _handsFreeFailed = true);
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(message)));
            },
            onAction: (action) async {
              if (action == HandsFreeAction.confirm &&
                  !_isDrawerOpen &&
                  ModalRoute.of(context)?.isCurrent == true) {
                setState(() {
                  _indicateNewRunMarked = true;
                });
                await Future.delayed(const Duration(milliseconds: 250));
                if (context.mounted) {
                  _openRunRecorder(context);
                }
              }
            },
            child: PopScope(
              canPop: !viewModel.isEditingDetails,
              onPopInvokedWithResult: (didPop, result) async {
                if (didPop || viewModel.isSavingDetails) return;
                if (viewModel.notesEditor.isEditing ||
                    viewModel.notesEditor.hasUnsavedChanges ||
                    viewModel.notesEditor.isSaving) {
                  await viewModel.notesEditor.finishEditing();
                  if (!context.mounted) return;
                }
                final discard =
                    !viewModel.hasUnsavedDetails ||
                    await showDialog<bool>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: const Text('Lämna utan att spara?'),
                            content: const Text(
                              'Dina ändringar i testinformationen sparas inte.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.pop(dialogContext, false),
                                child: const Text('Fortsätt skriva'),
                              ),
                              TextButton(
                                onPressed: () =>
                                    Navigator.pop(dialogContext, true),
                                child: const Text('Lämna'),
                              ),
                            ],
                          ),
                        ) ==
                        true;
                if (discard && context.mounted) {
                  viewModel.cancelEditingDetails();
                  Navigator.of(context).pop();
                }
              },
              child: Scaffold(
                extendBodyBehindAppBar: true,
                key: _scaffoldKey,
                appBar: AppBar(
                  backgroundColor: Colors.transparent,
                  actions: [
                    Consumer<CompareRunsViewModel>(
                      builder: (context, viewModel, _) {
                        if (viewModel.glideTest?.isExample ?? false) {
                          return const SizedBox.shrink();
                        }
                        return FilledButton.icon(
                          style: ButtonStyle(
                            foregroundColor: WidgetStateProperty.resolveWith(
                              (states) => states.contains(WidgetState.disabled)
                                  ? theme.colorScheme.onSurface.withValues(
                                      alpha: .38,
                                    )
                                  : theme.colorScheme.onSurface,
                            ),
                            backgroundColor: WidgetStateProperty.all(
                              _indicateNewRunMarked
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.surfaceContainerLowest,
                            ),
                          ),
                          onPressed: viewModel.isEditingTitle
                              ? null
                              : () => _openRunRecorder(context),
                          label: const Text('Nytt åk'),
                          icon: const Icon(Icons.play_circle_outline),
                        );
                      },
                    ),
                    Consumer<CompareRunsViewModel>(
                      builder: (context, viewModel, _) {
                        return GlideTestMoreMenu(
                          enabled: !_isSharing && !viewModel.isLoading,
                          onSelectFeedback: () =>
                              _shareTest(context, viewModel, forFeedback: true),
                          onSelectExport: () => _shareTest(
                            context,
                            viewModel,
                            forFeedback: false,
                          ),
                          onSelectDelete: () {
                            _deleteGlideTest(context, viewModel);
                          },
                        );
                      },
                    ),
                  ],
                ),
                onEndDrawerChanged: (isOpen) {
                  setState(() => _isDrawerOpen = isOpen);
                },
                endDrawer: Drawer(
                  backgroundColor: theme.colorScheme.surfaceContainerHigh,
                  child: const CompareControls(),
                ),
                body: Consumer<CompareRunsViewModel>(
                  builder: (context, viewModel, child) {
                    if (viewModel.isLoading) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final isTestInfo =
                        viewModel.testRuns.isEmpty ||
                        viewModel.activeAnalysisPage == AnalysisPage.testInfo;
                    return Stack(
                      children: [
                        AnalysisWorkspace(
                          onOpenControls: () =>
                              _scaffoldKey.currentState?.openEndDrawer(),
                        ),
                        if (!isTestInfo)
                          Positioned(
                            top: kToolbarHeight,
                            right: 8,
                            child: CircleAvatar(
                              backgroundColor:
                                  theme.colorScheme.surfaceContainerLowest,
                              child: IconButton(
                                icon: const Icon(Icons.tune),
                                color: theme.colorScheme.onSurface,
                                tooltip: 'Filtrera',
                                onPressed: () =>
                                    _scaffoldKey.currentState?.openEndDrawer(),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
