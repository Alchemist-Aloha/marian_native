# marian_native

Offline Marian machine translation for Dart. Translate text on the CPU with
local models, without Flutter, Python, or a network connection at runtime.
Models are not included. The native build hook targets Android, iOS, Linux,
macOS, and Windows; web is not supported.

## Quick start

From a project using Dart 3.11 or later:

```sh
dart pub add marian_native
```

Supply a directory containing a Marian model already converted to CTranslate2
format and its matching SentencePiece tokenizers:

- `model.bin` and `config.json`
- `source.spm` and `target.spm`
- `shared_vocabulary.json`, or both `source_vocabulary.json` and
  `target_vocabulary.json` (legacy `.txt` vocabularies are also supported)

An unconverted Marian checkpoint is not sufficient. Multilingual models may
require a target tag such as `>>cmn_Hans<<`. Pass the model's tag as
`languageToken`; the package does not infer it from a language code.

```dart
import 'package:marian_native/marian_native.dart';

void main() {
  final translator = MarianTranslator('/path/to/ct2-model');
  try {
    print(translator.translate('Hello, how are you?'));
  } finally {
    translator.close();
  }
}
```

For multiple phrases, use `translateAll` to preserve input order. Calls are
synchronous; in apps, load, use, and close the translator on the same worker
isolate, not the UI isolate.

## Build requirements

Dart build hooks compile and bundle pinned **CTranslate2 4.6.0** and
**SentencePiece 0.2.1**. Make CMake 3.22+, Git, and a C++17 toolchain available
on the build host. The first build needs network access to fetch the pinned
sources and submodules from GitHub. Subsequent builds reuse the CMake cache
for the same source checkout.

Android uses Flutter's configured NDK, static libc++, 16 KB ELF alignment and
all three release ABIs. ARMv7 uses CT2 scalar elementwise kernels and Ruy's
supported matrix kernels; performance on 32-bit devices is not guaranteed.
The Android compatibility header declines explicit pthread affinity, an
unavailable Bionic API; the app never requests thread pinning.
Windows builds use the static MSVC runtime throughout the bridge, CTranslate2
and SentencePiece. Windows ARM64 uses Ruy's fallback CPU detection because the
pinned cpuinfo dependency does not implement that platform; other targets retain
CPU detection.
x86_64 targets enable CTranslate2's AVX/AVX2/AVX-512 runtime dispatch when
`CMAKE_SYSTEM_PROCESSOR` agrees with the target (Apple cross-builds need
`CMAKE_APPLE_SILICON_PROCESSOR`); ARM64 uses NEON kernels directly. Apple
targets link Accelerate for float32 GEMM through `src/cmake/FindBLAS.cmake`,
which avoids FindBLAS link probes that cannot run for iOS devices; int8 models
stay on Ruy. CTranslate2's only GPU backend is CUDA, which is not bundled.
Windows builds use a short, unique temporary directory for CMake to keep Ruy's
MSBuild tracking paths below Windows path limits. Only the finished DLL is
kept in the Dart hook output. Other platforms keep CMake intermediates there.

The repository CI exercises native inference on Linux, macOS, and Windows.
Cross-compilation alone does not verify inference on Android or iOS devices.

## Run the example

From this repository, run the [command-line example](example/main.dart) with a
compatible local model directory:

```sh
dart pub get
dart run example/main.dart /path/to/ct2-model 'Hello, how are you?' '>>cmn_Hans<<'
```

The third argument is optional unless the model requires a language token.
Run `dart test` to exercise model-load failure without downloading weights.
Set `MARIAN_TEST_MODEL_DIRECTORY` to an English-to-Chinese model with the
`>>cmn_Hans<<` tag to test real inference, batch order, input rejection, and
reopening a model. CI uses a [pinned CTranslate2 model snapshot][test-model]
and checks its file hashes.

[test-model]: https://huggingface.co/gaudi/opus-mt-en-zh-ctranslate2/tree/dcd22168f08b99dd34c62bc2195e31dc2f04e90b

## Licenses

The Dart wrapper and bridge retain their [GPLv3 license](LICENSE). See
[third-party notices](THIRD_PARTY_NOTICES.txt) for the bundled engine and
tokenizer dependencies. Model files are not distributed with this package;
retain the notices and model card for the model you supply.
