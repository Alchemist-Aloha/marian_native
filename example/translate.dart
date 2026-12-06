import 'dart:io';

import 'package:marian_native/marian_native.dart';

void main(List<String> args) {
  if (args.length < 2 || args.length > 3) {
    stderr.writeln(
      'Usage: dart run example/translate.dart <model-dir> <text> [language-token]',
    );
    exitCode = 64;
    return;
  }

  final translator = MarianTranslator(args[0]);
  try {
    stdout.writeln(
      translator.translate(
        args[1],
        languageToken: args.length == 3 ? args[2] : '',
      ),
    );
  } finally {
    translator.close();
  }
}
