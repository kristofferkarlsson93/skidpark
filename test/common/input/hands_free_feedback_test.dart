import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skidpark/common/input/hands_free_controls_factory.dart';
import 'package:skidpark/common/services/volume_press_handler.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final platformCalls = <MethodCall>[];
  final speechCalls = <MethodCall>[];
  // Keep the retired speech channel observable to catch accidental reintroduction.
  const speechChannel = MethodChannel(
    'com.skidpark.app/ios_hands_free_feedback',
  );

  setUp(() {
    platformCalls.clear();
    speechCalls.clear();
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      platformCalls.add(call);
      return null;
    });
    messenger.setMockMethodCallHandler(speechChannel, (call) async {
      speechCalls.add(call);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    messenger.setMockMethodCallHandler(speechChannel, null);
  });

  test('iPhone hands-free feedback vibrates without speech or sound', () async {
    final feedback = HandsFreeControlsFactory(
      platform: TargetPlatform.iOS,
      volumeInput: UnsupportedVolumeButtonInput(),
    ).createFeedback();

    await feedback.signal();
    await feedback.stop();

    expect(platformCalls, hasLength(1));
    expect(platformCalls.single.method, 'HapticFeedback.vibrate');
    expect(platformCalls.single.arguments, 'HapticFeedbackType.mediumImpact');
    expect(speechCalls, isEmpty);
  });

  test('Android hands-free feedback retains vibration and a click', () async {
    final feedback = HandsFreeControlsFactory(
      platform: TargetPlatform.android,
      volumeInput: UnsupportedVolumeButtonInput(),
    ).createFeedback();

    await feedback.signal();
    await feedback.stop();

    expect(platformCalls.map((call) => call.method), [
      'HapticFeedback.vibrate',
      'SystemSound.play',
    ]);
    expect(platformCalls.last.arguments, 'SystemSoundType.click');
    expect(speechCalls, isEmpty);
  });
}
