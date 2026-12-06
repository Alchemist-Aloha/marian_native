import 'dart:convert';
import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:crypto/crypto.dart';
import 'package:hooks/hooks.dart';

Future<void> run(List<String> arguments) async {
  final result = await Process.run('cmake', arguments);
  if (result.exitCode != 0) {
    throw StateError('CMake failed: ${result.stdout}\n${result.stderr}');
  }
}

void main(List<String> arguments) async {
  await build(arguments, (input, output) async {
    if (!input.config.buildCodeAssets) return;
    final os = input.config.code.targetOS;
    final arch = input.config.code.targetArchitecture;
    final source = Directory.fromUri(input.packageRoot.resolve('src/'));
    await for (final file in source.list(recursive: true)) {
      if (file is File) output.dependencies.add(file.uri);
    }
    final flags = <String>[];
    if (os == OS.android) {
      var ndk = File.fromUri(input.config.code.cCompiler!.compiler).parent;
      while (!File(
        '${ndk.path}/build/cmake/android.toolchain.cmake',
      ).existsSync()) {
        final parent = ndk.parent;
        if (parent.path == ndk.path) throw StateError('Android NDK not found');
        ndk = parent;
      }
      flags.addAll([
        '-DCMAKE_TOOLCHAIN_FILE=${ndk.path}/build/cmake/android.toolchain.cmake',
        '-DANDROID_ABI=${{Architecture.arm: 'armeabi-v7a', Architecture.arm64: 'arm64-v8a', Architecture.x64: 'x86_64'}[arch]}',
        '-DANDROID_PLATFORM=android-${input.config.code.android.targetNdkApi}',
        '-DANDROID_STL=c++_static',
      ]);
    } else if (os == OS.macOS || os == OS.iOS) {
      flags.add(
        '-DCMAKE_OSX_ARCHITECTURES=${arch == Architecture.arm64 ? 'arm64' : 'x86_64'}',
      );
      if (os == OS.iOS) {
        final sdk = input.config.code.iOS.targetSdk == IOSSdk.iPhoneSimulator
            ? 'iphonesimulator'
            : 'iphoneos';
        final result = await Process.run('xcrun', [
          '--sdk',
          sdk,
          '--show-sdk-path',
        ]);
        if (result.exitCode != 0) throw StateError('Apple SDK unavailable');
        flags.addAll([
          '-DCMAKE_SYSTEM_NAME=iOS',
          '-DCMAKE_OSX_SYSROOT=${result.stdout.toString().trim()}',
          '-DCMAKE_OSX_DEPLOYMENT_TARGET=${input.config.code.iOS.deploymentVersion.major}',
        ]);
      }
    } else if (os == OS.windows) {
      flags.addAll(['-A', arch == Architecture.arm64 ? 'ARM64' : 'x64']);
    } else if (os != OS.linux) {
      throw UnsupportedError(
        'On-device translation is unavailable for ${os.name}',
      );
    }
    // Ruy's MSBuild tracking paths can exceed MAX_PATH under a pub cache.
    // Use a short, unique scratch directory and keep only the final DLL.
    final scratch = os == OS.windows
        ? await Directory.systemTemp.createTemp('mn-')
        : null;
    // Dart can reuse the hook output when the package moves, but CMake
    // caches an absolute source path. Never reuse it across checkouts.
    final sourceKey = sha256
        .convert(utf8.encode(source.uri.toString()))
        .toString()
        .substring(0, 16);
    final buildDir =
        scratch ??
        Directory.fromUri(input.outputDirectory.resolve('cmake-$sourceKey/'));
    try {
      await run([
        '-S',
        source.path,
        '-B',
        buildDir.path,
        '-DCMAKE_BUILD_TYPE=Release',
        ...flags,
      ]);
      await run([
        '--build',
        buildDir.path,
        '--config',
        'Release',
        '--target',
        'marian_native',
        '--parallel',
        '4',
      ]);
      final name = os == OS.windows
          ? 'marian_native.dll'
          : os == OS.macOS || os == OS.iOS
          ? 'libmarian_native.dylib'
          : 'libmarian_native.so';
      final library = File.fromUri(buildDir.uri.resolve('out/$name'));
      final asset = scratch == null
          ? library
          : await library.copy(
              File.fromUri(input.outputDirectory.resolve(name)).path,
            );
      output.assets.code.add(
        CodeAsset(
          package: input.packageName,
          name: 'marian_native.dart',
          linkMode: DynamicLoadingBundled(),
          file: asset.uri,
        ),
      );
    } finally {
      await scratch?.delete(recursive: true);
    }
  });
}
