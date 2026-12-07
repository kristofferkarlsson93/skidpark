import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../compare_runs_view_model.dart';
import '../test_notes_view_model.dart';

class TestNotes extends StatefulWidget {
  const TestNotes({super.key});

  @override
  State<TestNotes> createState() => _TestNotesState();
}

class _TestNotesState extends State<TestNotes> with WidgetsBindingObserver {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _fieldKey = GlobalKey();
  late TestNotesViewModel _editor;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _focusNode.addListener(_handleFocusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _editor = context.read<CompareRunsViewModel>().notesEditor;
  }

  void _handleFocusChanged() {
    if (_focusNode.hasFocus) {
      _revealEditorAfterLayout();
    } else {
      unawaited(_editor.save());
    }
  }

  @override
  void didChangeMetrics() => _revealEditorAfterLayout();

  void _revealEditorAfterLayout() {
    // Keyboard resizing changes the pane above the tabs after focus is gained.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_focusNode.hasFocus) return;
      final fieldContext = _fieldKey.currentContext;
      if (fieldContext == null) return;
      unawaited(
        Scrollable.ensureVisible(
          fieldContext,
          alignment: 1,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ),
      );
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_editor.save());
  }

  void _beginEditing() {
    _editor.beginEditing();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  Future<void> _finishEditing() async {
    if (await _editor.finishEditing() && mounted) _focusNode.unfocus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focusNode.removeListener(_handleFocusChanged);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = context.watch<CompareRunsViewModel>();
    final editor = model.notesEditor;
    final theme = Theme.of(context);
    final isExample = model.glideTest?.isExample ?? true;
    if (_controller.text != editor.text) {
      _controller.value = TextEditingValue(
        text: editor.text,
        selection: TextSelection.collapsed(offset: editor.text.length),
      );
    }
    if (!editor.isEditing && editor.text.isEmpty && !editor.canUndo) {
      if (isExample) return const Text('Inga anteckningar.');
      return Semantics(
        identifier: 'test-info-edit-notes',
        child: TextButton.icon(
          onPressed: _beginEditing,
          icon: const Icon(Icons.add),
          label: const Text('Lägg till anteckning'),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text('Anteckningar', style: theme.textTheme.titleMedium),
              ),
            ),
            if (!isExample)
              Semantics(
                identifier: 'test-info-edit-notes',
                child: TextButton(
                  onPressed: editor.isEditing ? _finishEditing : _beginEditing,
                  child: Text(editor.isEditing ? 'Klar' : 'Redigera'),
                ),
              ),
          ],
        ),
        if (editor.isEditing)
          Semantics(
            key: _fieldKey,
            identifier: 'test-info-notes-field',
            child: TextFormField(
              controller: _controller,
              focusNode: _focusNode,
              decoration: const InputDecoration(
                labelText: 'Anteckningar om testet',
                hintText: 'Till exempel snöförhållanden, preparering eller sådant du vill komma ihåg.',
                alignLabelWithHint: true,
              ),
              textCapitalization: TextCapitalization.sentences,
              keyboardType: TextInputType.multiline,
              minLines: 3,
              maxLines: 6,
              onChanged: editor.changeText,
              onTapOutside: (_) => _focusNode.unfocus(),
            ),
          )
        else
          Text(editor.text, style: theme.textTheme.bodyMedium),
        if (editor.isEditing || editor.canUndo || editor.hasSaveError) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              editor.hasSaveError
                  ? 'Kunde inte spara. Texten finns kvar. Försök igen.'
                  : editor.hasUnsavedChanges || editor.isSaving
                  ? 'Sparar…'
                  : 'Sparat automatiskt',
              style: theme.textTheme.bodySmall?.copyWith(
                color: editor.hasSaveError ? theme.colorScheme.error : null,
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              if (editor.hasSaveError)
                TextButton(
                  onPressed: editor.save,
                  child: const Text('Försök igen'),
                ),
              if (editor.canUndo)
                TextButton.icon(
                  onPressed: editor.undo,
                  icon: const Icon(Icons.undo),
                  label: const Text('Ångra ändringar'),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
