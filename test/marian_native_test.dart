import 'dart:io';

import 'package:marian_native/marian_native.dart';
import 'package:test/test.dart';

const _inputs = ['Hello, how are you?', 'Good night.'];
const _languageToken = '>>cmn_Hans<<';

void main() {
  test('rejects a directory without a model', () async {
    final directory = await Directory.systemTemp.createTemp('marian-empty-');
    addTearDown(() => directory.delete(recursive: true));

    expect(() => MarianTranslator(directory.path), throwsStateError);
  });

  final fixture = Platform.environment['MARIAN_TEST_MODEL_DIRECTORY'];
  group('real Marian model', skip: fixture == null || fixture.isEmpty, () {
    test('batch translation preserves the order of distinct translations', () {
      final translator = MarianTranslator(fixture!);
      addTearDown(translator.close);
      final outputs = translator.translateAll(
        _inputs,
        languageToken: _languageToken,
      );

      expect(outputs, [
        for (final text in _inputs)
          translator.translate(text, languageToken: _languageToken),
      ]);
      expect(outputs.toSet(), hasLength(_inputs.length));
      expect(outputs, everyElement(matches(RegExp(r'[\u4e00-\u9fff]'))));
    });

    test('an oversized phrase fails the batch without poisoning the model', () {
      final translator = MarianTranslator(fixture!);
      addTearDown(translator.close);
      final oversized = List<String>.filled(16385, 'a').join();

      expect(
        () => translator.translateAll([
          _inputs.first,
          oversized,
        ], languageToken: _languageToken),
        throwsStateError,
      );
      expect(
        translator.translate(_inputs.first, languageToken: _languageToken),
        matches(RegExp(r'[\u4e00-\u9fff]')),
      );
    });

    test('closing a model does not prevent reopening it', () {
      final translator = MarianTranslator(fixture!);
      addTearDown(translator.close);
      final expected = translator.translate(
        _inputs.first,
        languageToken: _languageToken,
      );
      translator.close();
      translator.close();
      expect(() => translator.translate(_inputs.first), throwsStateError);

      final reopened = MarianTranslator(fixture);
      addTearDown(reopened.close);
      expect(
        reopened.translate(_inputs.first, languageToken: _languageToken),
        expected,
      );
    });
  });
}
