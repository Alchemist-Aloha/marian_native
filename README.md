# marian_native

Offline Marian text translation for Dart. Dart build hooks compile pinned
**CTranslate2 4.6.0** and **SentencePiece 0.2.1** into a bundled native library.
The caller supplies a local model directory; there is no catalog, downloader,
Flutter, Python, or network inference in the runtime.

## Build requirements

CMake 3.22+, Git and a C++17 compiler are required on the build host. First builds
fetch the pinned sources and submodules. Subsequent builds reuse the CMake cache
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

The hook targets native Linux, macOS, Windows, Android, and iOS. Web is not
supported. Successful cross-compilation does not verify device inference.

## Ownership

Create, translate and close a `MarianTranslator` on the same worker isolate.
Requests on a handle must be serialized. `MarianTranslator(directory, threads:)`
sets CTranslate2's intra-op threads; `translateAll` translates up to 64
phrases per native batch, preserving order. `close()` releases native memory;
no Dart finalizer races inference. Native exceptions never cross the C ABI.
Returned text/error strings are freed by the same library that allocated them.
Inference input/output token counts are bounded.

The model directory contains `model.bin`, `config.json`,
`source.spm`, `target.spm` and either a shared vocabulary or separate
source/target vocabularies (`.json` or legacy `.txt`). The bridge appends the
configured source EOS only when CTranslate2 does not already add it.
Multilingual models may require a source-side target tag such as
`>>cmn_Hans<<` or `>>cmn_Hant<<`. Supply it as `languageToken`; the package does
not select a model or derive a tag from a language code.

## Run without Flutter

```sh
dart pub get
dart run example/translate.dart /path/to/ct2-model 'Hello, how are you?' '>>cmn_Hans<<'
```

The third argument is optional. Run `dart test` to exercise model-load failure
without downloading weights. Set `MARIAN_TEST_MODEL_DIRECTORY` to an English to
Chinese model with the `>>cmn_Hans<<` tag to also test real inference, batch
order, input rejection and reopening a model. The package workflow uses the
`gaudi/opus-mt-en-zh-ctranslate2` snapshot at
`dcd22168f08b99dd34c62bc2195e31dc2f04e90b` and checks its file hashes.

## Licenses

The Dart wrapper and bridge retain their [GPLv3 license](LICENSE). See
[third-party notices](THIRD_PARTY_NOTICES.txt) for the bundled engine and
tokenizer dependencies. Model files are not distributed with this package;
retain the notices and model card for the model you supply.
