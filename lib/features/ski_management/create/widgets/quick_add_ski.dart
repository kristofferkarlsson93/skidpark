import 'package:material_ui/material_ui.dart';

class QuickAddSki extends StatelessWidget {
  const QuickAddSki({
    super.key,
    required this.isOpen,
    required this.isSaving,
    required this.nameController,
    required this.nameFocusNode,
    required this.nameError,
    required this.onNameChanged,
    required this.onOpen,
    required this.onCancel,
    required this.onSave,
    this.brandAndModelController,
    this.showBrandAndModel = true,
    this.nameHelperText,
    this.submitLabel = 'Lägg till',
    this.cancelLabel = 'Avbryt',
    this.showActions = true,
  }) : assert(
         !showBrandAndModel || brandAndModelController != null,
         'A brandAndModelController is required when the field is shown.',
       );

  final bool isOpen;
  final bool isSaving;
  final TextEditingController nameController;
  final TextEditingController? brandAndModelController;
  final FocusNode nameFocusNode;
  final String? nameError;
  final bool showBrandAndModel;
  final String? nameHelperText;
  final String submitLabel;
  final String cancelLabel;
  final bool showActions;
  final VoidCallback onNameChanged;
  final VoidCallback onOpen;
  final VoidCallback onCancel;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) => isOpen
      ? _QuickAddSkiSurface(child: _buildFields())
      : AddSkiTrigger(onPressed: onOpen);

  Widget _buildFields() {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            identifier: 'ski-name-field',
            child: TextField(
              controller: nameController,
              focusNode: nameFocusNode,
              enabled: !isSaving,
              decoration: InputDecoration(
                labelText: 'Skidans namn',
                hintText: 'Till exempel SP1 eller Atomic Röd',
                helperText: nameHelperText,
                errorText: nameError,
              ),
              textCapitalization: TextCapitalization.words,
              textInputAction: showBrandAndModel
                  ? TextInputAction.next
                  : TextInputAction.done,
              onChanged: (_) => onNameChanged(),
              onSubmitted: (_) {
                if (!showBrandAndModel && !isSaving) onSave();
              },
            ),
          ),
          if (showBrandAndModel) ...[
            const SizedBox(height: 12),
            TextField(
              controller: brandAndModelController,
              enabled: !isSaving,
              decoration: const InputDecoration(
                labelText: 'Märke och modell (valfritt)',
                hintText: 'Till exempel Fischer Speedmax 3D',
              ),
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) {
                if (!isSaving) onSave();
              },
            ),
          ],
          if (showActions) ...[
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton(
                  onPressed: isSaving ? null : onCancel,
                  child: Text(cancelLabel),
                ),
                FilledButton(
                  onPressed: isSaving ? null : onSave,
                  child: Text(isSaving ? 'Lägger till…' : submitLabel),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class AddSkiTrigger extends StatelessWidget {
  const AddSkiTrigger({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _QuickAddSkiSurface(
    child: InkWell(
      onTap: onPressed,
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(Icons.add, size: 20),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Lägg till ny skida',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _QuickAddSkiSurface extends StatelessWidget {
  const _QuickAddSkiSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outline),
      ),
      child: child,
    );
  }
}
