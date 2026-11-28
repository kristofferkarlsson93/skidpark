import 'package:flutter/services.dart';
import 'package:flutter_email_sender_method_channel/flutter_email_sender_method_channel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skidpark/common/feedback/feedback_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter_email_sender');
  const info = <String, dynamic>{
    'app': {'version': '1.0.0', 'buildNumber': '7'},
    'os': 'Android',
    'version': '16',
    'brand': 'Google',
    'model': 'Pixel',
    'name': 'Private device name',
  };
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    MethodChannelFlutterEmailSender.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'getCapabilities') return {'canSend': true};
          return 'unknown';
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'test feedback includes recipient, observations prompt and attachment',
    () async {
      await FeedbackService.compose(
        testTitle: 'Backen',
        attachmentPath: '/tmp/test.json',
        deviceInfo: info,
      );
      final message = calls.last.arguments as Map;
      expect(message['recipients'], [FeedbackService.emailAddress]);
      expect(message['subject'], contains('Backen'));
      expect(message['body'], contains('Vad såg du i spåret'));
      expect(message['body'], contains('1.0.0 (7)'));
      expect(message['body'], contains('Google Pixel'));
      expect(message['body'], isNot(contains('Private device name')));
      expect(message['attachments'], isNotEmpty);
      expect(message.toString(), contains('/tmp/test.json'));
    },
  );

  test('general feedback has no test attachment', () async {
    await FeedbackService.compose(deviceInfo: info);
    final message = calls.last.arguments as Map;
    expect(message['subject'], 'Feedback Glidlabbet');
    expect(message['attachments'], isEmpty);
    expect(message['body'], contains('Vad vill du berätta eller fråga?'));
  });

  test('unavailable email is surfaced to the caller for fallback', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => {'canSend': false});
    await expectLater(
      FeedbackService.compose(deviceInfo: info),
      throwsException,
    );
  });
}
