import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:mockito/mockito.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:speech_to_text_platform_interface/speech_to_text_platform_interface.dart';

import 'test_speech_channel_handler.dart';
import 'test_speech_to_text_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TestSpeechToTextPlatform testPlatform;
  late TestSpeechListener listener;
  late SpeechToText speech;

  setUp(() {
    listener = TestSpeechListener();
    testPlatform = TestSpeechToTextPlatform();
    SpeechToTextPlatform.instance = testPlatform;
    speech = SpeechToText.withMethodChannel();
  });

  group('hasPermission', () {
    test('true if platform reports true', () async {
      expect(await speech.hasPermission, true);
    });
    test('false if platform reports false', () async {
      testPlatform.hasPermissionResult = false;
      expect(await speech.hasPermission, false);
    });
  });
  group('init', () {
    test('succeeds on platform success', () async {
      expect(await speech.initialize(), true);
      expect(speech.isAvailable, true);
    });
    test('only invokes once', () async {
      expect(await speech.initialize(), true);
      expect(await speech.initialize(), true);
    });
    test('fails on platform failure', () async {
      testPlatform.initResult = false;
      expect(await speech.initialize(), false);
      expect(speech.isAvailable, false);
    });
  });

  group('listen', () {
    test('fails with exception if not initialized', () async {
      try {
        await speech.listen();
        fail('Expected an exception.');
      } on SpeechToTextNotInitializedException {
        // This is a good result
      }
    });
    test('fails with exception if init fails', () async {
      try {
        testPlatform.initResult = false;
        await speech.initialize();
        await speech.listen();
        fail('Expected an exception.');
      } on SpeechToTextNotInitializedException {
        // This is a good result
      }
    });
    test('invokes listen after successful init', () async {
      await speech.initialize();
      await speech.listen();
      expect(testPlatform.listenLocale, isNull);
      expect(testPlatform.listenInvoked, true);
    });
    test('capture diagnostics do not end a listening session', () async {
      final statuses = <String>[];
      await speech.initialize(onStatus: statuses.add);
      await speech.listen();
      testPlatform.onStatus!(SpeechToText.listeningStatus);
      for (final status in [
        SpeechToText.androidSpeechReadyStatus,
        SpeechToText.androidSpeechEndpointStatus,
        SpeechToText.androidSegmentStatus,
        SpeechToText.androidAudioSourceFlowStatus,
        SpeechToText.webAudioTrackRequestedStatus,
        SpeechToText.webAudioStartedStatus,
        SpeechToText.webAudioEndedStatus,
      ]) {
        testPlatform.onStatus!(status);
        expect(speech.isListening, isTrue);
        expect(statuses.last, status);
      }
      await speech.cancel();
    });
    test('converts platformException to listenFailed', () async {
      await speech.initialize();
      testPlatform.listenException = true;
      try {
        await speech.listen();
        fail('Should have thrown');
      } on ListenFailedException catch (e) {
        expect(e.details, TestSpeechToTextPlatform.listenExceptionDetails);
      } catch (wrongE) {
        fail('Should have been ListenFailedException');
      }
    });
    test('stops listen after listenFor duration', () async {
      fakeAsync((fa) {
        speech.initialize();
        fa.flushMicrotasks();
        speech.listen(
          listenOptions: SpeechListenOptions(
            listenFor: const Duration(seconds: 2),
          ),
        );
        testPlatform.onStatus!(SpeechToText.listeningStatus);
        fa.flushMicrotasks();
        expect(speech.isListening, isTrue);
        fa.elapse(const Duration(seconds: 2));
        expect(speech.isListening, isFalse);
      });
    });
    test('stops listen after listenFor duration even with speech event',
        () async {
      fakeAsync((fa) {
        speech.initialize();
        fa.flushMicrotasks();
        speech.listen(
          listenOptions: SpeechListenOptions(
            listenFor: const Duration(seconds: 1),
          ),
        );
        testPlatform.onStatus!(SpeechToText.listeningStatus);
        testPlatform
            .onTextRecognition!(TestSpeechChannelHandler.firstRecognizedJson);
        fa.flushMicrotasks();
        expect(speech.isListening, isTrue);
        fa.elapse(const Duration(seconds: 1));
        expect(speech.isListening, isFalse);
      });
    });
    test('stops listen after pauseFor duration with no speech', () async {
      fakeAsync((fa) {
        speech.initialize();
        fa.flushMicrotasks();
        speech.listen(
          listenOptions: SpeechListenOptions(
            pauseFor: const Duration(seconds: 2),
          ),
        );
        testPlatform.onStatus!(SpeechToText.listeningStatus);
        fa.flushMicrotasks();
        expect(speech.isListening, isTrue);
        fa.elapse(const Duration(seconds: 2));
        expect(speech.isListening, isFalse);
      });
    });
    test('stops listen after pauseFor with longer listenFor duration',
        () async {
      fakeAsync((fa) {
        speech.initialize();
        fa.flushMicrotasks();
        speech.listen(
          listenOptions: SpeechListenOptions(
            pauseFor: const Duration(seconds: 1),
            listenFor: const Duration(seconds: 5),
          ),
        );
        testPlatform.onStatus!(SpeechToText.listeningStatus);
        fa.flushMicrotasks();
        expect(speech.isListening, isTrue);
        fa.elapse(const Duration(seconds: 1));
        expect(speech.isListening, isFalse);
      });
    });
    test('stops listen after listenFor with longer pauseFor duration',
        () async {
      fakeAsync((fa) {
        speech.initialize();
        fa.flushMicrotasks();
        speech.listen(
          listenOptions: SpeechListenOptions(
            listenFor: const Duration(seconds: 1),
            pauseFor: const Duration(seconds: 5),
          ),
        );
        testPlatform.onStatus!(SpeechToText.listeningStatus);
        fa.flushMicrotasks();
        expect(speech.isListening, isTrue);
        fa.elapse(const Duration(seconds: 1));
        expect(speech.isListening, isFalse);
      });
    });
    test('stops listen with one result when pauseFor == listenFor', () async {
      fakeAsync((fa) {
        speech.initialize();
        fa.flushMicrotasks();
        var resultCount = 0;
        speech.listen(
          listenOptions: SpeechListenOptions(
            listenFor: const Duration(seconds: 5),
            pauseFor: const Duration(seconds: 5),
          ),
          onResult: (result) => ++resultCount,
        );
        testPlatform.onStatus!(SpeechToText.listeningStatus);
        fa.flushMicrotasks();
        expect(speech.isListening, isTrue);
        testPlatform
            .onTextRecognition!(TestSpeechChannelHandler.finalRecognizedJson);
        fa.elapse(const Duration(seconds: 7));
        expect(speech.isListening, isFalse);
        expect(resultCount, 1);
      });
    });
    test('keeps listening after pauseFor with speech event', () async {
      fakeAsync((fa) {
        speech.initialize();
        fa.flushMicrotasks();
        speech.listen(
          listenOptions: SpeechListenOptions(
            pauseFor: const Duration(seconds: 2),
          ),
        );
        testPlatform.onStatus!(SpeechToText.listeningStatus);
        fa.flushMicrotasks();
        fa.elapse(const Duration(seconds: 1));
        testPlatform
            .onTextRecognition!(TestSpeechChannelHandler.firstRecognizedJson);
        fa.flushMicrotasks();
        fa.elapse(const Duration(seconds: 1));
        expect(speech.isListening, isTrue);
      });
    });
    test('throws on changePauseFor when not listening', () async {
      fakeAsync((fa) {
        speech.initialize();
        fa.flushMicrotasks();
        testPlatform.onStatus!(SpeechToText.notListeningStatus);
        fa.flushMicrotasks();
        expect(speech.isListening, isFalse);
        try {
          speech.changePauseFor(const Duration(seconds: 5));
          fail('Should have thrown');
        } on ListenNotStartedException {
          // This is a good result
        } catch (wrongE) {
          fail('Should have been ListenNotStartedException');
        }
      });
    });
    test('stops listen after late changePauseFor with no speech', () async {
      fakeAsync((fa) {
        speech.initialize();
        fa.flushMicrotasks();
        speech.listen(
          listenOptions: SpeechListenOptions(
            pauseFor: const Duration(seconds: 2),
          ),
        );
        testPlatform.onStatus!(SpeechToText.listeningStatus);
        fa.flushMicrotasks();
        expect(speech.isListening, isTrue);
        fa.elapse(const Duration(seconds: 1));
        speech.changePauseFor(const Duration(seconds: 5));
        fa.flushMicrotasks();
        fa.elapse(const Duration(seconds: 3));
        expect(speech.isListening, isTrue);
        fa.elapse(const Duration(seconds: 2));
        expect(speech.isListening, isFalse);
      });
    });
    test('keeps listening after late changePauseFor with speech event',
        () async {
      fakeAsync((fa) {
        speech.initialize();
        fa.flushMicrotasks();
        speech.listen(
          listenOptions: SpeechListenOptions(
            pauseFor: const Duration(seconds: 2),
          ),
        );
        testPlatform.onStatus!(SpeechToText.listeningStatus);
        fa.flushMicrotasks();
        fa.elapse(const Duration(seconds: 1));
        expect(speech.isListening, isTrue);
        speech.changePauseFor(const Duration(seconds: 5));
        fa.flushMicrotasks();
        fa.elapse(const Duration(seconds: 3));
        expect(speech.isListening, isTrue);
        testPlatform
            .onTextRecognition!(TestSpeechChannelHandler.firstRecognizedJson);
        fa.flushMicrotasks();
        fa.elapse(const Duration(seconds: 3));
        expect(speech.isListening, isTrue);
      });
    });
    group('timer re-arming', () {
      // A partial result whose words differ from the previous one: the
      // speech event that restarts the pause.
      String partialJson(int i) =>
          '{"alternates":[{"recognizedWords":"words $i","confidence":0.9}],'
          '"resultType":${ResultType.partial.value}}';

      void speakEvery(FakeAsync fa, Duration interval, Duration until) {
        var i = 0;
        while (fa.elapsed + interval <= until) {
          fa.elapse(interval);
          testPlatform.onTextRecognition!(partialJson(i++));
          fa.flushMicrotasks();
        }
      }

      test('keeps listening for the whole listenFor while speech continues',
          () async {
        fakeAsync((fa) {
          speech.initialize();
          fa.flushMicrotasks();
          speech.listen(
            listenOptions: SpeechListenOptions(
              pauseFor: const Duration(seconds: 3),
              listenFor: const Duration(seconds: 20),
            ),
          );
          testPlatform.onStatus!(SpeechToText.listeningStatus);
          fa.flushMicrotasks();
          speakEvery(
              fa, const Duration(seconds: 2), const Duration(seconds: 18));
          fa.elapse(const Duration(milliseconds: 1900));
          expect(speech.isListening, isTrue);
          fa.elapse(const Duration(milliseconds: 200));
          expect(speech.isListening, isFalse);
        });
      });

      test('waits the whole pauseFor after the last speech event', () async {
        fakeAsync((fa) {
          speech.initialize();
          fa.flushMicrotasks();
          speech.listen(
            listenOptions: SpeechListenOptions(
              pauseFor: const Duration(seconds: 3),
              listenFor: const Duration(seconds: 60),
            ),
          );
          testPlatform.onStatus!(SpeechToText.listeningStatus);
          fa.flushMicrotasks();
          speakEvery(
              fa, const Duration(seconds: 2), const Duration(seconds: 10));
          fa.elapse(const Duration(milliseconds: 2900));
          expect(speech.isListening, isTrue);
          fa.elapse(const Duration(milliseconds: 200));
          expect(speech.isListening, isFalse);
        });
      });

      test('waits the whole pauseFor without listenFor', () async {
        fakeAsync((fa) {
          speech.initialize();
          fa.flushMicrotasks();
          speech.listen(
            listenOptions: SpeechListenOptions(
              pauseFor: const Duration(seconds: 3),
            ),
          );
          testPlatform.onStatus!(SpeechToText.listeningStatus);
          fa.flushMicrotasks();
          speakEvery(
              fa, const Duration(seconds: 2), const Duration(seconds: 10));
          fa.elapse(const Duration(milliseconds: 2900));
          expect(speech.isListening, isTrue);
          fa.elapse(const Duration(milliseconds: 200));
          expect(speech.isListening, isFalse);
        });
      });

      test('keeps a single timer pending', () async {
        fakeAsync((fa) {
          speech.initialize();
          fa.flushMicrotasks();
          speech.listen(
            listenOptions: SpeechListenOptions(
              pauseFor: const Duration(seconds: 3),
              listenFor: const Duration(seconds: 60),
            ),
          );
          testPlatform.onStatus!(SpeechToText.listeningStatus);
          fa.flushMicrotasks();
          speakEvery(
              fa, const Duration(seconds: 2), const Duration(seconds: 10));
          speech.changePauseFor(const Duration(seconds: 5));
          expect(fa.pendingTimers, hasLength(1));
        });
      });

      test('a new session drops the timer of one the platform ended',
          () async {
        fakeAsync((fa) {
          speech.initialize();
          fa.flushMicrotasks();
          speech.listen(
            listenOptions: SpeechListenOptions(
              listenFor: const Duration(seconds: 10),
            ),
          );
          testPlatform.onStatus!(SpeechToText.listeningStatus);
          fa.flushMicrotasks();
          fa.elapse(const Duration(seconds: 2));
          testPlatform.onStatus!(SpeechToText.notListeningStatus);
          fa.flushMicrotasks();
          speech.listen(
            listenOptions: SpeechListenOptions(
              listenFor: const Duration(seconds: 10),
            ),
          );
          testPlatform.onStatus!(SpeechToText.listeningStatus);
          fa.flushMicrotasks();
          expect(fa.pendingTimers, hasLength(1));
        });
      });

      test('changePauseFor waits the new pause in full once re-armed',
          () async {
        fakeAsync((fa) {
          speech.initialize();
          fa.flushMicrotasks();
          speech.listen(
            listenOptions: SpeechListenOptions(
              pauseFor: const Duration(seconds: 2),
              listenFor: const Duration(seconds: 60),
            ),
          );
          testPlatform.onStatus!(SpeechToText.listeningStatus);
          fa.flushMicrotasks();
          fa.elapse(const Duration(seconds: 1));
          speech.changePauseFor(const Duration(seconds: 10));
          speakEvery(
              fa, const Duration(seconds: 3), const Duration(seconds: 13));
          fa.elapse(const Duration(milliseconds: 9900));
          expect(speech.isListening, isTrue);
          fa.elapse(const Duration(milliseconds: 200));
          expect(speech.isListening, isFalse);
        });
      });
    });
    test('Stop listen after late changePauseFor without initial pauseFor',
        () async {
      fakeAsync((fa) {
        speech.initialize();
        fa.flushMicrotasks();
        speech.listen();
        testPlatform.onStatus!(SpeechToText.listeningStatus);
        fa.flushMicrotasks();
        fa.elapse(const Duration(seconds: 5));
        expect(speech.isListening, isTrue);
        fa.elapse(const Duration(seconds: 1));
        speech.changePauseFor(const Duration(seconds: 5));
        fa.elapse(const Duration(seconds: 3));
        fa.flushMicrotasks();
        expect(speech.isListening, isTrue);
        fa.elapse(const Duration(seconds: 2));
        fa.flushMicrotasks();
        expect(speech.isListening, isFalse);
      });
    });
    test('creates resultType finalResult if none provided', () async {
      fakeAsync((fa) {
        speech.initialize(finalTimeout: const Duration(milliseconds: 100));
        fa.flushMicrotasks();
        speech.listen(
            listenOptions: SpeechListenOptions(
              pauseFor: const Duration(
                seconds: 2,
              ),
            ),
            onResult: listener.onSpeechResult);
        fa.flushMicrotasks();
        testPlatform
            .onTextRecognition!(TestSpeechChannelHandler.firstRecognizedJson);
        fa.flushMicrotasks();
        // 2200 because it is the 2 second duration of the pauseFor then
        // 100 milliseconds to create the synthetic result
        fa.elapse(const Duration(milliseconds: 2100));
        expect(listener.results.last.finalResult, isTrue);
      });
    });
    test('respects finalTimeout', () async {
      fakeAsync((fa) {
        speech.initialize(finalTimeout: const Duration(seconds: 0));
        fa.flushMicrotasks();
        speech.listen(
            listenOptions: SpeechListenOptions(
              pauseFor: const Duration(
                seconds: 2,
              ),
            ),
            onResult: listener.onSpeechResult);
        fa.flushMicrotasks();
        testPlatform
            .onTextRecognition!(TestSpeechChannelHandler.firstRecognizedJson);
        fa.flushMicrotasks();
        // 2200 because it is the 2 second duration of the pauseFor then
        // 200 milliseconds to create the synthetic result
        fa.elapse(const Duration(milliseconds: 2200));
        expect(listener.results.last.finalResult, isFalse);
      });
    });
    test('returns only one resultType finalResult if provided', () async {
      fakeAsync((fa) {
        speech.initialize(finalTimeout: const Duration(milliseconds: 100));
        fa.flushMicrotasks();
        speech.listen(
            listenOptions: SpeechListenOptions(
              pauseFor: const Duration(
                seconds: 2,
              ),
            ),
            onResult: listener.onSpeechResult);
        fa.flushMicrotasks();
        testPlatform
            .onTextRecognition!(TestSpeechChannelHandler.finalRecognizedJson);
        fa.flushMicrotasks();
        // 2200 because it is the 2 second duration of the pauseFor then
        // 100 milliseconds to create the synthetic result
        fa.elapse(const Duration(milliseconds: 2100));
        expect(listener.results.last.resultTypeValue, ResultType.finalResult);
        expect(listener.results, hasLength(1));
      });
    });
    test(
        'returns only one resultType finalResult if provided after finalTimeout',
        () async {
      fakeAsync((fa) {
        speech.initialize(finalTimeout: const Duration(milliseconds: 100));
        fa.flushMicrotasks();
        speech.listen(
            listenOptions: SpeechListenOptions(
              pauseFor: const Duration(
                seconds: 2,
              ),
            ),
            onResult: listener.onSpeechResult);
        testPlatform
            .onTextRecognition!(TestSpeechChannelHandler.firstRecognizedJson);
        fa.flushMicrotasks();
        // 2200 because it is the 2 second duration of the pauseFor then
        // 100 milliseconds to create the synthetic result
        fa.elapse(const Duration(milliseconds: 2100));
        expect(listener.results.last.finalResult, isTrue);
        testPlatform
            .onTextRecognition!(TestSpeechChannelHandler.finalRecognizedJson);
        fa.flushMicrotasks();
        expect(listener.results, hasLength(2));
      });
    });
    test('uses localeId if provided', () async {
      await speech.initialize();
      await speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: TestSpeechChannelHandler.localeId1,
        ),
      );
      expect(testPlatform.listenInvoked, true);
      expect(testPlatform.listenLocale, TestSpeechChannelHandler.localeId1);
    });
    test('calls speech listener', () async {
      await speech.initialize();
      await speech.listen(onResult: listener.onSpeechResult);
      testPlatform
          .onTextRecognition!(TestSpeechChannelHandler.firstRecognizedJson);
      expect(listener.speechResults, 1);
      expect(
          listener.results, [TestSpeechChannelHandler.firstRecognizedResult]);
      expect(speech.lastRecognizedWords,
          TestSpeechChannelHandler.firstRecognizedWords);
    });
    test('calls speech listener with multiple', () async {
      await speech.initialize();
      await speech.listen(onResult: listener.onSpeechResult);
      testPlatform
          .onTextRecognition!(TestSpeechChannelHandler.firstRecognizedJson);
      testPlatform
          .onTextRecognition!(TestSpeechChannelHandler.secondRecognizedJson);
      expect(listener.speechResults, 2);
      expect(listener.results, [
        TestSpeechChannelHandler.firstRecognizedResult,
        TestSpeechChannelHandler.secondRecognizedResult
      ]);
      expect(speech.lastRecognizedWords,
          TestSpeechChannelHandler.secondRecognizedWords);
    });
    test('aggregates phrases if provided', () async {
      await speech.initialize();
      await speech.listen(onResult: listener.onSpeechResult);
      final resultWithAggregaes = SpeechRecognitionResult.init([
        TestSpeechChannelHandler.firstPhrases,
      ], ResultType.partial);
      testPlatform.onTextRecognition!(jsonEncode(resultWithAggregaes.toJson()));
      expect(listener.speechResults, 1);
      expect(
        listener.results.first.recognizedWords,
        TestSpeechChannelHandler.firstAggregatePhrases,
      );
      expect(speech.lastRecognizedWords,
          TestSpeechChannelHandler.firstAggregatePhrases);
    });
    test('uses custom aggregator if provided', () async {
      await speech.initialize();
      speech.unexpectedPhraseAggregator = (phrases) => phrases.join('. ');
      await speech.listen(onResult: listener.onSpeechResult);
      final resultWithAggregaes = SpeechRecognitionResult.init([
        TestSpeechChannelHandler.firstPhrases,
      ], ResultType.partial);
      testPlatform.onTextRecognition!(jsonEncode(resultWithAggregaes.toJson()));
      expect(listener.speechResults, 1);
      const expectedAggregate =
          '${TestSpeechChannelHandler.firstRecognizedWords}. ${TestSpeechChannelHandler.secondRecognizedWords}';
      expect(
        listener.results.first.recognizedWords,
        expectedAggregate,
      );
      expect(speech.lastRecognizedWords, expectedAggregate);
    });
  });

  group('status callback', () {
    test('invoked on listen', () async {
      await speech.initialize(
          onError: listener.onSpeechError, onStatus: listener.onSpeechStatus);
      testPlatform.onStatus!(SpeechToText.listeningStatus);
      expect(listener.speechStatus, 1);
      expect(listener.statuses.contains(SpeechToText.listeningStatus), true);
    });
    test('done not sent if no final result', () async {
      await speech.initialize(
          onError: listener.onSpeechError, onStatus: listener.onSpeechStatus);
      testPlatform.onStatus!(SpeechToText.listeningStatus);
      testPlatform.onStatus!(SpeechToText.notListeningStatus);
      testPlatform.onStatus!(SpeechToText.doneStatus);
      expect(listener.speechStatus, 2);
      expect(listener.statuses.contains(SpeechToText.doneStatus), isFalse);
    });
    test('done sent if final result seen before done', () async {
      await speech.initialize(onStatus: listener.onSpeechStatus);
      await speech.listen();
      testPlatform.notifyFinalWords();
      testPlatform.onStatus!(SpeechToText.doneStatus);
      expect(listener.statuses.contains(SpeechToText.doneStatus), isTrue);
    });
    test('done sent if final result seen after done', () async {
      await speech.initialize(onStatus: listener.onSpeechStatus);
      await speech.listen();
      testPlatform.onStatus!(SpeechToText.doneStatus);
      testPlatform.notifyFinalWords();
      expect(listener.statuses.contains(SpeechToText.doneStatus), isTrue);
    });
    test('done sent with no results on doneNoResult', () async {
      await speech.initialize(onStatus: listener.onSpeechStatus);
      await speech.listen();
      testPlatform.onStatus!('doneNoResult');
      expect(listener.statuses.contains(SpeechToText.doneStatus), isTrue);
    });
  });

  group('soundLevel callback', () {
    test('invoked on listen', () async {
      await speech.initialize();
      await speech.listen(onSoundLevelChange: listener.onSoundLevel);
      testPlatform.onStatus!(SpeechToText.listeningStatus);
      testPlatform.onSoundLevel!(TestSpeechToTextPlatform.level1);
      expect(listener.soundLevel, 1);
      expect(listener.soundLevels, contains(TestSpeechChannelHandler.level1));
    });
    test('sets lastLevel', () async {
      await speech.initialize();
      await speech.listen(onSoundLevelChange: listener.onSoundLevel);
      testPlatform.onStatus!(SpeechToText.listeningStatus);
      testPlatform.onSoundLevel!(TestSpeechToTextPlatform.level1);
      expect(speech.lastSoundLevel, TestSpeechChannelHandler.level1);
    });
  });

  group('cancel', () {
    test('does nothing if not initialized', () async {
      await speech.cancel();
      expect(testPlatform.cancelInvoked, false);
    });
    test('cancels an active listen', () async {
      await speech.initialize();
      await speech.listen();
      await speech.cancel();
      expect(testPlatform.cancelInvoked, true);
      expect(speech.isListening, isFalse);
    });
  });
  group('stop', () {
    test('does nothing if not initialized', () async {
      await speech.stop();
      expect(testPlatform.stopInvoked, false);
    });
    test('stops an active listen', () async {
      await speech.initialize();
      await speech.listen();
      await speech.stop();
      expect(testPlatform.stopInvoked, true);
    });
    test('keeps a single final timer when stop is called twice', () async {
      fakeAsync((fa) {
        speech.initialize(finalTimeout: const Duration(milliseconds: 100));
        fa.flushMicrotasks();
        speech.listen(onResult: listener.onSpeechResult);
        fa.flushMicrotasks();
        speech.stop();
        speech.stop();
        fa.flushMicrotasks();
        expect(fa.pendingTimers, hasLength(1));
      });
    });
  });

  group('error', () {
    test('notifies handler with transient', () async {
      await speech.initialize(onError: listener.onSpeechError);
      await speech.listen();
      testPlatform.onError!(TestSpeechChannelHandler.transientErrorJson);
      expect(listener.speechErrors, 1);
      expect(listener.errors.first.permanent, isFalse);
    });
    test('notifies handler with permanent', () async {
      await speech.initialize(onError: listener.onSpeechError);
      await speech.listen();
      testPlatform.onError!(TestSpeechChannelHandler.permanentErrorJson);
      expect(listener.speechErrors, 1);
      expect(listener.errors.first.permanent, isTrue);
    });
    test('listening unaffected by transient', () async {
      await speech.initialize(onError: listener.onSpeechError);
      await speech.listen();
      testPlatform.onStatus!(SpeechToText.listeningStatus);
      testPlatform.onError!(TestSpeechChannelHandler.transientErrorJson);
      expect(speech.isListening, isTrue);
    });
    test('listening unaffected by permanent if cancel not explicitly requested',
        () async {
      await speech.initialize(onError: listener.onSpeechError);
      await speech.listen();
      testPlatform.onStatus!(SpeechToText.listeningStatus);
      testPlatform.onError!(TestSpeechChannelHandler.permanentErrorJson);
      expect(speech.isListening, isTrue);
    });
    test('stops listening on permanent if cancel explicitly requested',
        () async {
      await speech.initialize(onError: listener.onSpeechError);
      await speech.listen(
          listenOptions: SpeechListenOptions(cancelOnError: true));
      testPlatform.onStatus!(SpeechToText.listeningStatus);
      testPlatform.onError!(TestSpeechChannelHandler.permanentErrorJson);
      expect(speech.isListening, isFalse);
      expect(speech.hasError, isTrue);
    });
    test('Error not sent after cancel', () async {
      await speech.initialize(onError: listener.onSpeechError);
      await speech.listen();
      await speech.cancel();
      testPlatform.onError!(TestSpeechChannelHandler.permanentErrorJson);
      expect(speech.isListening, isFalse);
      expect(listener.speechErrors, 0);
      expect(speech.hasError, isFalse);
    });
    test('Error still sent after implicit cancel', () async {
      await speech.initialize(onError: listener.onSpeechError);
      await speech.listen(
          listenOptions: SpeechListenOptions(cancelOnError: true));
      testPlatform.onError!(TestSpeechChannelHandler.permanentErrorJson);
      testPlatform.onError!(TestSpeechChannelHandler.permanentErrorJson);
      expect(speech.isListening, isFalse);
      expect(listener.speechErrors, 2);
      expect(speech.hasError, isTrue);
    });
    test('Error status cleared on next listen', () async {
      await speech.initialize(onError: listener.onSpeechError);
      await speech.listen(
          listenOptions: SpeechListenOptions(cancelOnError: true));
      testPlatform.onError!(TestSpeechChannelHandler.permanentErrorJson);
      expect(speech.isListening, isFalse);
      await speech.listen(
          listenOptions: SpeechListenOptions(cancelOnError: true));
      await speech.stop();
      expect(speech.hasError, isFalse);
    });
  });

  group('locales', () {
    test('allows call even if not initialized', () async {
      try {
        testPlatform.localesResult.addAll([
          TestSpeechChannelHandler.locale1,
          TestSpeechChannelHandler.locale2
        ]);
        final locales = await speech.locales();
        expect(locales, hasLength(2));
      } on SpeechToTextNotInitializedException {
        fail('Should not have thrown');
      }
    });
    test('system locale first even if not initialized', () async {
      try {
        testPlatform.localesResult.addAll([
          TestSpeechChannelHandler.locale1,
          TestSpeechChannelHandler.locale2
        ]);
        var current = await speech.systemLocale();
        expect(current?.localeId, TestSpeechChannelHandler.localeId1);
      } on SpeechToTextNotInitializedException {
        fail('Should not have thrown');
      }
    });
    test('handles an empty list', () async {
      await speech.initialize();
      var localeNames = await speech.locales();
      expect(testPlatform.localesInvoked, true);
      expect(localeNames, isEmpty);
    });
    test('returns expected locales', () async {
      await speech.initialize();
      testPlatform.localesResult.addAll(
          [TestSpeechChannelHandler.locale1, TestSpeechChannelHandler.locale2]);
      var localeNames = await speech.locales();
      expect(localeNames, hasLength(2));
      expect(localeNames[0].localeId, TestSpeechChannelHandler.localeId1);
      expect(localeNames[0].name, TestSpeechChannelHandler.name1);
      expect(localeNames[1].localeId, TestSpeechChannelHandler.localeId2);
      expect(localeNames[1].name, TestSpeechChannelHandler.name2);
    });
    test('deduplicates returned locales', () async {
      await speech.initialize();
      testPlatform.localesResult.addAll([
        TestSpeechChannelHandler.locale1,
        TestSpeechChannelHandler.locale2,
        TestSpeechChannelHandler.locale1
      ]);
      var localeNames = await speech.locales();
      expect(localeNames, hasLength(2));
      expect(localeNames[0].localeId, TestSpeechChannelHandler.localeId1);
      expect(localeNames[0].name, TestSpeechChannelHandler.name1);
      expect(localeNames[1].localeId, TestSpeechChannelHandler.localeId2);
      expect(localeNames[1].name, TestSpeechChannelHandler.name2);
    });
    test('skips incorrect locales', () async {
      await speech.initialize();
      testPlatform.localesResult.addAll([
        'InvalidJunk',
        TestSpeechChannelHandler.locale1,
      ]);
      var localeNames = await speech.locales();
      expect(localeNames, hasLength(1));
      expect(localeNames[0].localeId, TestSpeechChannelHandler.localeId1);
      expect(localeNames[0].name, TestSpeechChannelHandler.name1);
    });
    test('system locale matches first returned locale', () async {
      await speech.initialize();
      testPlatform.localesResult.addAll(
          [TestSpeechChannelHandler.locale1, TestSpeechChannelHandler.locale2]);
      var current = await speech.systemLocale();
      expect(current?.localeId, TestSpeechChannelHandler.localeId1);
    });
  });

  group('status', () {
    test('recognized false at start', () async {
      expect(speech.hasRecognized, isFalse);
    });
    test('listening false at start', () async {
      expect(speech.isListening, isFalse);
    });
  });
  test('available false at start', () async {
    expect(speech.isAvailable, isFalse);
  });
  test('hasError false at start', () async {
    expect(speech.hasError, isFalse);
  });
  test('lastError null at start', () async {
    expect(speech.lastError, isNull);
  });
  test('status empty at start', () async {
    expect(speech.lastStatus, isEmpty);
  });
}

class TestSpeechListener {
  int speechResults = 0;
  List<SpeechRecognitionResult> results = [];
  int speechErrors = 0;
  List<SpeechRecognitionError> errors = [];
  int speechStatus = 0;
  List<String> statuses = [];
  int soundLevel = 0;
  List<double> soundLevels = [];

  void onSpeechResult(SpeechRecognitionResult result) {
    ++speechResults;
    results.add(result);
  }

  void onSpeechError(SpeechRecognitionError errorResult) {
    ++speechErrors;
    errors.add(errorResult);
  }

  void onSpeechStatus(String status) {
    ++speechStatus;
    statuses.add(status);
  }

  void onSoundLevel(double level) {
    ++soundLevel;
    soundLevels.add(level);
  }
}

class MockSpeechToText extends Mock
    with MockPlatformInterfaceMixin
    implements SpeechToTextPlatform {}
