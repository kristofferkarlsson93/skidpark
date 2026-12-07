import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../compare_runs_view_model.dart';
import 'glide_test_guide.dart';
import 'test_skis_section.dart';
import 'test_notes.dart';

class TestInfo extends StatelessWidget {
  const TestInfo({super.key});

  @override
  Widget build(BuildContext context) => const TestInfoEditor();
}

class TestInfoEditor extends StatefulWidget {
  const TestInfoEditor({super.key});

  @override
  State<TestInfoEditor> createState() => _TestInfoEditorState();
}

class _TestInfoEditorState extends State<TestInfoEditor> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _titleFocus = FocusNode();
  String? _saveError;

  @override
  void dispose() {
    _title.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  void _edit(CompareRunsViewModel model) {
    _title.text = model.testTitle;
    setState(() => _saveError = null);
    model.beginEditingDetails();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _titleFocus.requestFocus();
    });
  }

  void _changed(CompareRunsViewModel model) {
    model.setDetailsChanged(_title.text != model.testTitle);
  }

  Future<void> _save(CompareRunsViewModel model) async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _saveError = null);
    try {
      await model.saveTitle(_title.text);
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _saveError = 'Kunde inte spara. Texten finns kvar. Försök igen.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = context.watch<CompareRunsViewModel>();
    final theme = Theme.of(context);
    final isExample = model.glideTest?.isExample ?? true;
    if (model.isEditingTitle) {
      return Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              identifier: 'test-info-name-field',
              child: TextFormField(
                controller: _title,
                focusNode: _titleFocus,
                enabled: !model.isSavingDetails,
                decoration: const InputDecoration(labelText: 'Testnamn'),
                textCapitalization: TextCapitalization.sentences,
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Ange ett testnamn.'
                    : null,
                onChanged: (_) => _changed(model),
              ),
            ),
            if (_saveError != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _saveError!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              children: [
                FilledButton(
                  onPressed: model.isSavingDetails ? null : () => _save(model),
                  child: Text(model.isSavingDetails ? 'Sparar…' : 'Spara'),
                ),
                TextButton(
                  onPressed: model.isSavingDetails
                      ? null
                      : () {
                          FocusScope.of(context).unfocus();
                          model.cancelEditingDetails();
                        },
                  child: const Text('Avbryt'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const TestSkisSection(),
          ],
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
                container: true,
                header: true,
                child: Text(
                  model.testTitle,
                  style: theme.textTheme.headlineSmall,
                ),
              ),
            ),
            if (!isExample)
              IconButton(
                tooltip: 'Redigera testnamn',
                onPressed: model.isEditingDetails ? null : () => _edit(model),
                icon: const Icon(Icons.edit_outlined),
              ),
          ],
        ),
        if (isExample)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Exempeltest · kan inte redigeras'),
          ),
        const SizedBox(height: 12),
        const TestSkisSection(),
        const SizedBox(height: 12),
        const TestNotes(),
      ],
    );
  }
}

class TestGuide extends StatelessWidget {
  final bool initiallyExpanded;
  const TestGuide({super.key, this.initiallyExpanded = false});

  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: PageStorageKey('test-guide-$initiallyExpanded'),
    initiallyExpanded: initiallyExpanded,
    title: const Text('Så gör du ett glidtest'),
    childrenPadding: const EdgeInsets.fromLTRB(4, 12, 4, 20),
    children: const [GuideInstructions(), GuideDetails()],
  );
}
