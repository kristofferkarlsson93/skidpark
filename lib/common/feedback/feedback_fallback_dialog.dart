import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'feedback_service.dart';

/// Returns true when the user chooses the ordinary file-sharing fallback.
Future<bool> showFeedbackFallback(
  BuildContext context, {
  bool hasAttachment = false,
}) async {
  return await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: const Text('Kunde inte öppna mejlet'),
          content: SelectableText(
            'Kontrollera att du har en mejlapp med ett konfigurerat konto. '
            'Du kan också kontakta oss på ${FeedbackService.emailAddress}.'
            '${hasAttachment ? '\n\nExportera testet för att spara eller dela filen på annat sätt.' : ''}',
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(
                  const ClipboardData(text: FeedbackService.emailAddress),
                );
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(content: Text('Adressen kopierad.')),
                  );
                }
              },
              child: const Text('Kopiera adress'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Stäng'),
            ),
            if (hasAttachment)
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Exportera test'),
              ),
          ],
        ),
      ) ??
      false;
}
