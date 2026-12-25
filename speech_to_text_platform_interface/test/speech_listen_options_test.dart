import 'package:flutter_test/flutter_test.dart';
import 'package:speech_to_text_platform_interface/speech_to_text_platform_interface.dart';

void main() {
  test(
      'segmented Android listening is explicitly opt-in and preserved by copyWith',
      () {
    expect(SpeechListenOptions().androidSegmentedSession, isFalse);
    final enabled = SpeechListenOptions(androidSegmentedSession: true);
    expect(enabled.copyWith(onDevice: true).androidSegmentedSession, isTrue);
    expect(
        enabled
            .copyWith(androidSegmentedSession: false)
            .androidSegmentedSession,
        isFalse);
  });
  test('Android audio source is opt-in and copyWith preserves it', () {
    expect(SpeechListenOptions().androidAudioSource, isFalse);
    final enabled = SpeechListenOptions(androidAudioSource: true);
    expect(enabled.copyWith(onDevice: true).androidAudioSource, isTrue);
    expect(enabled.copyWith(androidAudioSource: false).androidAudioSource,
        isFalse);
  });
  test('web audio source is opt-in and preserved by copyWith', () {
    expect(SpeechListenOptions().webAudioSource, isFalse);
    final enabled = SpeechListenOptions(webAudioSource: true);
    expect(
        enabled.copyWith(pauseFor: const Duration(seconds: 60)).webAudioSource,
        isTrue);
    expect(enabled.copyWith(webAudioSource: false).webAudioSource, isFalse);
  });
  group('constructor', () {
    test('contextualPhrases defaults to null', () {
      final options = SpeechListenOptions();
      expect(options.contextualPhrases, isNull);
    });
    test('contextualPhrases is stored when supplied', () {
      final options = SpeechListenOptions(
          contextualPhrases: const ['Nosema', 'Langstroth']);
      expect(options.contextualPhrases, ['Nosema', 'Langstroth']);
    });
  });
  group('copyWith', () {
    test('modifies expected properties', () async {
      final options = SpeechListenOptions(
        onDevice: true,
        partialResults: true,
        listenMode: ListenMode.search,
        sampleRate: 16000,
        cancelOnError: true,
        autoPunctuation: true,
        enableHapticFeedback: true,
        contextualPhrases: const ['Nosema'],
      );
      final modifiedOptions = options.copyWith(
        onDevice: false,
        partialResults: false,
        listenMode: ListenMode.confirmation,
        sampleRate: 8000,
        cancelOnError: false,
        autoPunctuation: false,
        enableHapticFeedback: false,
        contextualPhrases: const ['varroa', 'brood box'],
      );
      expect(modifiedOptions.onDevice, false);
      expect(modifiedOptions.partialResults, false);
      expect(modifiedOptions.listenMode, ListenMode.confirmation);
      expect(modifiedOptions.sampleRate, 8000);
      expect(modifiedOptions.cancelOnError, false);
      expect(modifiedOptions.autoPunctuation, false);
      expect(modifiedOptions.enableHapticFeedback, false);
      expect(modifiedOptions.contextualPhrases, ['varroa', 'brood box']);
    });
    test('preserves contextualPhrases when not modified', () {
      final options =
          SpeechListenOptions(contextualPhrases: const ['Nosema', 'varroa']);
      final modified = options.copyWith(onDevice: true);
      expect(modified.contextualPhrases, ['Nosema', 'varroa']);
    });
  });
}
