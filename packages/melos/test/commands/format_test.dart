import 'dart:convert';
import 'dart:io';

import 'package:melos/melos.dart';
import 'package:melos/src/common/io.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:pubspec/pubspec.dart';
import 'package:test/test.dart';

import '../matchers.dart';
import '../utils.dart';

void main() {
  group('Melos Format', () {
    late Melos melos;
    late TestLogger logger;
    late Directory workspaceDir;
    late Directory aDir;

    setUp(() async {
      workspaceDir = await createTemporaryWorkspace();

      aDir = await createProject(
        workspaceDir,
        PubSpec(
          name: 'a',
          dependencies: {'c': HostedReference(VersionConstraint.any)},
        ),
      );

      await createProject(
        workspaceDir,
        const PubSpec(name: 'b'),
      );

      await createProject(
        workspaceDir,
        const PubSpec(
          name: 'c',
        ),
      );

      logger = TestLogger();
      final config = await MelosWorkspaceConfig.fromWorkspaceRoot(workspaceDir);

      melos = Melos(
        logger: logger,
        config: config,
      );
    });

    test('should run format with non flag', () async {
      await melos.format();

      expect(
        logger.output.normalizeNewLines(),
        ignoringFormatDurations(
          r'''
$ melos format
  └> dart format .
     └> RUNNING (in 3 packages)

--------------------------------------------------------------------------------
a:
Formatted no files in 0.01 seconds.
a: SUCCESS
--------------------------------------------------------------------------------
b:
Formatted no files in 0.01 seconds.
b: SUCCESS
--------------------------------------------------------------------------------
c:
Formatted no files in 0.01 seconds.
c: SUCCESS
--------------------------------------------------------------------------------

$ melos format
  └> dart format .
     └> SUCCESS
''',
        ),
      );
    });

    test('should run format with --set-exit-if-changed flag', () async {
      writeTextFile(
        p.join(aDir.path, 'main.dart'),
        r'''
        void main() {for (var i = 0; i < 10; i++) {print('hello ${i + 1}');}
        }
      ''',
      );

      final result = await Process.run(
        'melos',
        ['format', '--set-exit-if-changed'],
        workingDirectory: workspaceDir.path,
        runInShell: Platform.isWindows,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );

      expect(result.exitCode, equals(1));
    });

    test('should run format with --output show flag', () async {
      writeTextFile(
        p.join(aDir.path, 'main.dart'),
        r'''
        void main() {for (var i = 0; i < 10; i++) {print('hello ${i + 1}');}
        }
      ''',
      );

      await melos.format(output: 'show');

      expect(
        logger.output.normalizeNewLines(),
        ignoringFormatDurations(
          r'''
$ melos format
  └> dart format --output show .
     └> RUNNING (in 3 packages)

--------------------------------------------------------------------------------
a:
void main() {
  for (var i = 0; i < 10; i++) {
    print('hello ${i + 1}');
  }
}
Formatted 1 file (1 changed) in 0.07 seconds.
a: SUCCESS
--------------------------------------------------------------------------------
b:
Formatted no files in 0.00 seconds.
b: SUCCESS
--------------------------------------------------------------------------------
c:
Formatted no files in 0.00 seconds.
c: SUCCESS
--------------------------------------------------------------------------------

$ melos format
  └> dart format --output show .
     └> SUCCESS
''',
        ),
      );
    });

    // This integration test spawns `melos` as a subprocess and therefore
    // requires melos to be globally activated (upstream CI does this).
    // Without activation the spawned command silently fails on Windows
    // (cmd exits 1 with the error on stderr, stdout empty), so skip
    // honestly instead of asserting noise.
    final melosBinAvailable = Process.runSync(
          Platform.isWindows ? 'where' : 'which',
          ['melos'],
        ).exitCode ==
        0;

    test(
      'should run format with --output none and --set-exit-if-changed flag',
      () async {
        writeTextFile(
          p.join(aDir.path, 'main.dart'),
          r'''
        void main() {for (var i = 0; i < 10; i++) {print('hello ${i + 1}');}
        }
      ''',
        );

        final result = await Process.run(
          'melos',
          ['format', '--output', 'none', '--set-exit-if-changed'],
          workingDirectory: workspaceDir.path,
          runInShell: Platform.isWindows,
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );

        expect(result.exitCode, equals(1));
        expect(
          result.stdout,
          allOf([
            contains('Resolving dependencies...'),
            contains(r'$ melos format'),
            contains('dart format --set-exit-if-changed --output none .'),
            contains('RUNNING (in 3 packages)'),
            contains('Changed main.dart'),
            contains('Formatted 1 file (1 changed)'),
            contains('FAILED (in 1 packages)'),
            contains('a (with exit code 1)'),
          ]),
        );
      },
      skip: melosBinAvailable
          ? false
          : 'requires melos to be globally activated (dart pub global '
              'activate --source path <melos>)',
    );
  });
}
