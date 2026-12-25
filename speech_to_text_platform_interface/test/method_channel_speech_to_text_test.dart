import 'package:flutter_test/flutter_test.dart';
import 'package:speech_to_text_platform_interface/method_channel_speech_to_text.dart';
import 'package:speech_to_text_platform_interface/speech_to_text_platform_interface.dart';

import 'test_speech_channel_handler.dart';

void main() {
  MethodChannelSpeechToText? speechToText;
  TestSpeechChannelHandler channelHandler = TestSpeechChannelHandler();
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    speechToText = MethodChannelSpeechToText();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            speechToText!.channel, channelHandler.methodCallHandler);
    channelHandler.reset();
  });

  group('hasPermission', () {
    test('true if platform reports true', () async {
      expect(await speechToText?.hasPermission(), isTrue);
    });
    test('false if platform reports false', () async {
      channelHandler.hasPermissionResult = false;
      expect(await speechToText?.hasPermission(), isFalse);
    });
    test('false if platform reports null', () async {
      channelHandler.hasPermissionResult = null;
      expect(await speechToText?.hasPermission(), isFalse);
    });
  });

  group('hasOnDeviceSupport', () {
    test('true if platform reports true', () async {
      expect(await speechToText?.hasOnDeviceSupport(), isTrue);
    });
    test('false if platform reports false', () async {
      channelHandler.hasOnDeviceSupportResult = false;
      expect(await speechToText?.hasOnDeviceSupport(), isFalse);
    });
    test('false if the platform has no handler for it', () async {
      // A platform that predates this method returns null rather than
      // throwing. Answering false makes an app that checks before requesting
      // on-device recognition fall back to the network recognizer, which is
      // the behaviour it would have had without the check at all.
      channelHandler.hasOnDeviceSupportResult = null;
      expect(await speechToText?.hasOnDeviceSupport(), isFalse);
    });
    test('passes the locale through', () async {
      // iOS support is per-locale, so the answer is only meaningful for the
      // locale the session will actually use.
      await speechToText?.hasOnDeviceSupport(localeId: 'fr_FR');
      expect(channelHandler.onDeviceSupportLocale, 'fr_FR');
    });
    test('sends a null locale when none is given', () async {
      await speechToText?.hasOnDeviceSupport();
      expect(channelHandler.onDeviceSupportLocale, isNull);
    });
  });

  group('initialize', () {
    test('true if platform reports true', () async {
      expect(await speechToText?.initialize(), isTrue);
      expect(channelHandler.debugLogging, isFalse);
    });
    test('false if platform reports false', () async {
      channelHandler.initResult = false;
      expect(await speechToText?.initialize(), isFalse);
    });
    test('false if platform reports null', () async {
      channelHandler.initResult = null;
      expect(await speechToText?.initialize(), isFalse);
    });
    test('handles options if provided', () async {
      await speechToText?.initialize(
          options: [TestSpeechChannelHandler.androidAlwaysUseStop]);
      expect(channelHandler.initOption,
          TestSpeechChannelHandler.androidAlwaysUseStop.value);
    });
    test('passes debug flag', () async {
      await speechToText?.initialize(debugLogging: true);
      expect(channelHandler.debugLogging, isTrue);
    });
  });
  group('locales', () {
    test('returns empty array from platform', () async {
      expect(await speechToText?.locales(), isEmpty);
    });
    test('returns array provided by platform', () async {
      channelHandler.setupLocales();
      expect(await speechToText?.locales(), channelHandler.locales);
    });
    test('empty if platform reports null', () async {
      channelHandler.locales = null;
      expect(await speechToText?.locales(), isEmpty);
    });
  });
  group('listen', () {
    test(
        'Android segmented session flag is absent by default and sent when enabled',
        () async {
      Map? args;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(speechToText!.channel, (call) async {
        args = call.arguments as Map;
        return true;
      });
      await speechToText!.listen();
      expect(args!.containsKey('androidSegmentedSession'), isFalse);
      expect(args!.containsKey('androidAudioSource'), isFalse);
      await speechToText!
          .listen(options: SpeechListenOptions(androidSegmentedSession: true));
      expect(args!['androidSegmentedSession'], isTrue);
      expect(args!.containsKey('androidAudioSource'), isFalse);
      await speechToText!.listen(options: SpeechListenOptions(
          androidAudioSource: true, onDevice: true));
      expect(args!['androidAudioSource'], isTrue);
      expect(args!['onDevice'], isTrue);
    });
    test('true if platform reports true', () async {
      expect(await speechToText?.listen(), isTrue);
    });
    test('false if platform reports false', () async {
      channelHandler.listenResult = false;
      expect(await speechToText?.listen(), isFalse);
    });
    test('false if platform reports null', () async {
      channelHandler.listenResult = null;
      expect(await speechToText?.listen(), isFalse);
    });
    test('passes localeId parameter', () async {
      expect(
          await speechToText?.listen(
              localeId: TestSpeechChannelHandler.localeId1),
          isTrue);
      expect(channelHandler.listenLocale, TestSpeechChannelHandler.localeId1);
    });
    test('passes onDevice parameter', () async {
      expect(
          await speechToText?.listen(
            options: SpeechListenOptions(onDevice: true),
          ),
          isTrue);
      expect(channelHandler.onDevice, isTrue);
    });
    test('passes partialResults parameter', () async {
      expect(
          await speechToText?.listen(
            options: SpeechListenOptions(partialResults: false),
          ),
          isTrue);
      expect(channelHandler.partialResults, isFalse);
    });
    test('passes listenMode parameter', () async {
      expect(
        await speechToText?.listen(
          options: SpeechListenOptions(listenMode: ListenMode.search),
        ),
        isTrue,
      );
      expect(channelHandler.listenMode, ListenMode.search.index);
    });
    test('passes sampleRate parameter', () async {
      expect(
          await speechToText?.listen(
            options: SpeechListenOptions(sampleRate: 10000),
          ),
          isTrue);
      expect(channelHandler.sampleRate, 10000);
    });
    test('passes contextualPhrases parameter when non-empty', () async {
      expect(
          await speechToText?.listen(
            options: SpeechListenOptions(
                contextualPhrases: const ['Nosema', 'varroa', 'brood box']),
          ),
          isTrue);
      expect(
          channelHandler.contextualPhrases, ['Nosema', 'varroa', 'brood box']);
    });
    test('omits contextualPhrases when null', () async {
      expect(await speechToText?.listen(), isTrue);
      expect(channelHandler.contextualPhrases, isNull);
    });
    test('omits contextualPhrases when empty', () async {
      expect(
          await speechToText?.listen(
            options: SpeechListenOptions(contextualPhrases: const []),
          ),
          isTrue);
      expect(channelHandler.contextualPhrases, isNull);
    });
    test('passes preserveExistingAudioSession as true by default', () async {
      expect(await speechToText?.listen(), isTrue);
      expect(channelHandler.preserveExistingAudioSession, isTrue);
    });
    test(
        'passes preserveExistingAudioSession as false when explicitly disabled',
        () async {
      expect(
          await speechToText?.listen(
            options: SpeechListenOptions(preserveExistingAudioSession: false),
          ),
          isTrue);
      expect(channelHandler.preserveExistingAudioSession, isFalse);
    });
    test('passes preserveExistingAudioSession as true when explicitly true',
        () async {
      expect(
          await speechToText?.listen(
            options: SpeechListenOptions(preserveExistingAudioSession: true),
          ),
          isTrue);
      expect(channelHandler.preserveExistingAudioSession, isTrue);
    });
  });
  group('control methods invoked as expected', () {
    test('stop invoked', () async {
      await speechToText?.stop();
      expect(channelHandler.stopInvoked, isTrue);
    });
    test('cancel invoked', () async {
      await speechToText?.cancel();
      expect(channelHandler.cancelInvoked, isTrue);
    });
  });
}
