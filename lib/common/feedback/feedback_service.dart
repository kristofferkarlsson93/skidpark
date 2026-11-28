import 'package:flutter_email_sender/flutter_email_sender.dart';

import '../utils/device_info.dart';

class FeedbackService {
  static const emailAddress = 'minskidpark@gmail.com';

  static Future<void> compose({
    String? testTitle,
    String? attachmentPath,
    Map<String, dynamic>? deviceInfo,
  }) async {
    final info = deviceInfo ?? await getDeviceInfo();
    final app = info['app'] as Map<String, dynamic>? ?? {};
    final model = [info['brand'], info['model']].whereType<String>().join(' ');
    await FlutterEmailSender.send(
      Email(
        recipients: const [emailAddress],
        subject: testTitle == null
            ? 'Feedback Glidlabbet'
            : 'Glidtest till Glidlabbet – $testTitle',
        body:
            '${testTitle == null ? 'Vad vill du berätta eller fråga?' : 'Vad såg du i spåret, och hur stämde det med appens resultat? Ange gärna åknummer.'}\n\n\n'
            '---\nGlidlabbet ${app['version'] ?? 'okänd version'} '
            '(${app['buildNumber'] ?? '?'})\n'
            '${info['os'] ?? 'Okänt system'} '
            '${info['systemVersion'] ?? info['version'] ?? ''}\n'
            'Telefonmodell: $model',
        attachments: [
          if (attachmentPath != null) EmailAttachment.file(attachmentPath),
        ],
      ),
    );
  }
}
