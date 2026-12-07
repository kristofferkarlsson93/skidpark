import 'package:material_ui/material_ui.dart';

enum GlideTestMoreMenuOptions { sendFeedback, exportGlideText, deleteGlideTest }

class GlideTestMoreMenu extends StatelessWidget {
  final VoidCallback onSelectExport;
  final VoidCallback onSelectFeedback;
  final bool enabled;

  final VoidCallback onSelectDelete;

  const GlideTestMoreMenu({
    super.key,
    required this.onSelectExport,
    required this.onSelectFeedback,
    this.enabled = true,
    required this.onSelectDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopupMenuButton<GlideTestMoreMenuOptions>(
      enabled: enabled,
      position: PopupMenuPosition.under,
      tooltip: 'Fler alternativ',
      icon: CircleAvatar(
        backgroundColor: theme.colorScheme.surfaceContainerLowest,
        foregroundColor: theme.colorScheme.onSurface,
        child: const Icon(Icons.more_vert),
      ),
      onSelected: (GlideTestMoreMenuOptions item) {
        if (item == GlideTestMoreMenuOptions.sendFeedback) {
          onSelectFeedback();
        } else if (item == GlideTestMoreMenuOptions.exportGlideText) {
          onSelectExport();
        } else if (item == GlideTestMoreMenuOptions.deleteGlideTest) {
          onSelectDelete();
        }
      },
      itemBuilder: (BuildContext context) =>
          <PopupMenuEntry<GlideTestMoreMenuOptions>>[
            const PopupMenuItem<GlideTestMoreMenuOptions>(
              value: GlideTestMoreMenuOptions.sendFeedback,
              child: Text('Skicka test till Glidlabbet'),
            ),
            const PopupMenuItem<GlideTestMoreMenuOptions>(
              value: GlideTestMoreMenuOptions.exportGlideText,
              child: Text('Exportera test'),
            ),
            const PopupMenuItem<GlideTestMoreMenuOptions>(
              value: GlideTestMoreMenuOptions.deleteGlideTest,
              child: Text('Radera glidtestet'),
            ),
          ],
    );
  }
}
