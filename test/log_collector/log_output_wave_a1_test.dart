// Wave A1 — medium-severity fixes for `log_output`, plus FileLogOutput
// real-behavior tests added when the stub was implemented (mirrors
// LogStorage's rotation behavior). NetworkLogOutput remains a throwing stub.
//
// Strict TDD: each test was first observed to FAIL for the right reason,
// then the minimal fix was applied under `lib/log_collector/log_output.dart`.

import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

import 'package:cutils/log_collector/log_entry.dart';
import 'package:cutils/log_collector/log_output.dart';

/// A recording delegate: appends each received entry's message to [received]
/// and throws when an entry's message matches [throwOn].
class _RecordingOutput extends LogOutput {
  final List<String> received;
  final String? throwOn;

  _RecordingOutput(this.received, {this.throwOn});

  @override
  Future<void> output(LogEntry entry) async {
    if (throwOn != null && entry.message == throwOn) {
      throw StateError('boom on ${entry.message}');
    }
    received.add(entry.message);
  }
}

LogEntry _entry(String msg) => LogEntry(level: LogLevel.info, message: msg);

void main() {
  // ---------- A1-output-1: BatchLogOutput batch timer ----------
  group('BatchLogOutput periodic flush', () {
    test(
        'flushes buffered entries when batchInterval elapses without new '
        'entries', () {
      fakeAsync((async) {
        final received = <String>[];
        final batch = BatchLogOutput(
          delegate: _RecordingOutput(received),
          batchSize: 100,
          batchInterval: const Duration(seconds: 5),
        );

        // Buffer an entry without triggering flush (under batchSize, under
        // interval). With the bug, no Timer is armed and the entry waits
        // forever.
        batch.output(_entry('a'));
        expect(received, isEmpty, reason: 'Must not flush immediately.');

        // Advance PAST batchInterval WITHOUT feeding new entries.
        async.elapse(const Duration(seconds: 6));

        expect(
          received,
          ['a'],
          reason: 'A Timer(batchInterval) must flush buffered entries even '
              'when traffic stops.',
        );

        batch.dispose();
      });
    });
  });

  // ---------- A1-output-2: flush isolation ----------
  group('BatchLogOutput.flush isolation', () {
    test('a failing delegate.output does not drop remaining entries', () async {
      final received = <String>[];
      final batch = BatchLogOutput(
        delegate: _RecordingOutput(received, throwOn: 'bad'),
        batchSize: 100,
        batchInterval: const Duration(seconds: 5),
      );

      // Buffer three entries; none reach batchSize so no auto-flush.
      await batch.output(_entry('good1'));
      await batch.output(_entry('bad'));
      await batch.output(_entry('good2'));

      // Force a flush.
      await batch.flush();

      expect(
        received,
        containsAll(['good1', 'good2']),
        reason: 'Non-failing entries must still be output when the delegate '
            'throws on one entry.',
      );
      expect(
        received,
        isNot(contains('bad')),
        reason: 'The throwing entry must not be recorded.',
      );
    });
  });

  // ---------- FileLogOutput: real behavior (mirrors LogStorage) ----------
  group('FileLogOutput', () {
    late Directory tmpDir;

    setUp(() async {
      tmpDir = await Directory.systemTemp.createTemp('file_log_output_test');
    });

    tearDown(() async {
      if (await tmpDir.exists()) {
        await tmpDir.delete(recursive: true);
      }
    });

    String logPath(String name) => '${tmpDir.path}/$name';

    LogEntry fileEntry(String msg) =>
        LogEntry(level: LogLevel.info, message: msg, tag: 'T');

    /// Archived files of the active `app` base: basename starts with `app_`.
    List<File> archivesOf(String baseName) => tmpDir
        .listSync()
        .whereType<File>()
        .where((f) => path.basename(f.path).startsWith('${baseName}_'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    test('is constructible (no longer a throwing stub)', () {
      expect(
        FileLogOutput(filePath: logPath('app.log')),
        isA<FileLogOutput>(),
      );
    });

    test('writes entry lines to the file in toString format', () async {
      final file = File(logPath('app.log'));
      final out = FileLogOutput(filePath: file.path);
      await out.output(fileEntry('hello'));
      await out.dispose();

      final content = await file.readAsString();
      expect(content, contains('hello'));
      // LogLevel is a plain enum, so toString() renders "LogLevel.info".
      expect(content, contains('[LogLevel.info]'));
      expect(content, contains('[T]'));
      expect(content.endsWith('\n'), isTrue,
          reason: 'Each entry is written as one line.');
    });

    test('appends: two outputs produce two lines', () async {
      final file = File(logPath('app.log'));
      final out = FileLogOutput(filePath: file.path);
      await out.output(fileEntry('a'));
      await out.output(fileEntry('b'));
      await out.dispose();

      final lines = (await file.readAsString()).split('\n')..removeLast();
      expect(lines, hasLength(2));
    });

    test('creates missing parent directories on first output', () async {
      final file = File(logPath('deep/nested/app.log'));
      final out = FileLogOutput(filePath: file.path);
      await out.output(fileEntry('a'));
      await out.dispose();

      expect(await file.exists(), isTrue,
          reason: 'Missing parent dirs are created like LogStorage does.');
      expect(await file.readAsString(), contains('a'));
    });

    test('output to a bad path (directory) does not throw', () async {
      final dirPath = logPath('a-dir');
      await Directory(dirPath).create();
      final out = FileLogOutput(filePath: dirPath);

      // Must not throw — internal errors are caught and reported like
      // every other output in this library.
      await out.output(fileEntry('a'));
      await out.dispose();
    });

    test('failure paths bypass debugPrint (no interceptor feedback loop)',
        () async {
      // The default quickInitialize() wires a DebugPrintInterceptor that
      // feeds every debugPrint back into the collector. A failing
      // FileLogOutput must therefore report through developer.log (like
      // ConsoleLogOutput does), or failure → log → dispatch → failure
      // becomes a livelock.
      final printed = <String>[];
      final original = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        printed.add(message ?? '');
      };
      addTearDown(() => debugPrint = original);

      final dirPath = logPath('a-dir');
      await Directory(dirPath).create();
      final out = FileLogOutput(filePath: dirPath);
      await out.output(fileEntry('a'));
      await out.dispose();

      expect(printed, isEmpty,
          reason: 'Failures must not go through debugPrint.');
    });

    test('rotates when maxFileSize exceeded: archive + fresh active file',
        () async {
      final file = File(logPath('app.log'));
      final out = FileLogOutput(filePath: file.path, maxFileSize: 10);
      await out.output(fileEntry('first-long-message'));
      await out.output(fileEntry('second-long-message'));
      await out.dispose();

      final archives = archivesOf('app');
      expect(archives, hasLength(1),
          reason: 'First (oversize) entry lands in one archive.');
      expect(await archives.first.readAsString(), contains('first'));
      expect(await file.readAsString(), contains('second'),
          reason: 'Active file keeps receiving entries after rotation.');
    });

    test('rotation resets the size counter (no re-rotation loop)', () async {
      // Probe the real on-disk line length for the longest message, then
      // cap maxFileSize exactly at it: the second output must rotate, and —
      // with the counter reset — the shorter third output must NOT. If the
      // counter were not reset, the third output would rotate again and the
      // archive count would be 2, failing this test.
      final probe = File(logPath('probe.log'));
      final probeOut = FileLogOutput(filePath: probe.path);
      await probeOut.output(fileEntry('first-longest-message'));
      await probeOut.dispose();
      final lineLen = await probe.length();
      await probe.delete();

      final file = File(logPath('app.log'));
      final out = FileLogOutput(filePath: file.path, maxFileSize: lineLen);
      await out.output(fileEntry('first-longest-message'));
      await out.output(fileEntry('middle-msg'));
      await out.output(fileEntry('tiny'));
      await out.dispose();

      expect(archivesOf('app'), hasLength(1),
          reason: 'Only the first (full-capacity) entry rotates; the '
              'counter must reset so the shorter follow-ups share the '
              'fresh active file.');
      expect(await file.readAsString(), contains('middle-msg'));
      expect(await file.readAsString(), contains('tiny'));
    });

    test('rotation with extensionless path archives without dangling dot',
        () async {
      final file = File(logPath('app'));
      final out = FileLogOutput(filePath: file.path, maxFileSize: 10);
      await out.output(fileEntry('first-long-message'));
      await out.output(fileEntry('second-long-message'));
      await out.dispose();

      final archives = archivesOf('app');
      expect(archives, hasLength(1));
      expect(path.basename(archives.first.path).endsWith('.'), isFalse,
          reason: 'No extension → no trailing dot in the archive name.');
    });

    test('enforces maxFileCount: deletes oldest, keeps unrelated files',
        () async {
      // Seed three stale archives older than anything this run writes.
      final stamps = ['2020-01-01_000000', '2020-01-02_000000', '2020-01-03'];
      for (var i = 0; i < stamps.length; i++) {
        final f = File(logPath('app_${stamps[i]}.log'));
        await f.writeAsString('stale $i\n');
        f.setLastModifiedSync(DateTime(2020, 1, 1 + i));
      }
      // Unrelated file sharing the directory but not the `app_` prefix.
      final unrelated = File(logPath('sibling.log'));
      await unrelated.writeAsString('keep me\n');

      final file = File(logPath('app.log'));
      final out =
          FileLogOutput(filePath: file.path, maxFileSize: 10, maxFileCount: 3);
      await out.output(fileEntry('first-long-message'));
      await out.output(fileEntry('second-long-message'));
      await out.dispose();

      final archives = archivesOf('app');
      // LogStorage semantics: when the archive list reaches maxFileCount,
      // the oldest (length - maxFileCount + 1) are deleted so the archive
      // count after rotation is maxFileCount - 1.
      expect(archives, hasLength(2));
      expect(path.basename(archives.first.path), isNot(contains('2020-01-01')),
          reason: 'The oldest seeded archive must be deleted.');
      expect(await unrelated.exists(), isTrue,
          reason: 'Files not matching the base prefix are never touched.');
    });

    test('dispose flushes buffered content to disk', () async {
      final file = File(logPath('app.log'));
      final out = FileLogOutput(filePath: file.path);
      await out.output(fileEntry('buffered-line'));

      await out.dispose();
      expect(await file.readAsString(), contains('buffered-line'));
    });

    test('output after dispose does not revive the file', () async {
      final file = File(logPath('app.log'));
      final out = FileLogOutput(filePath: file.path);
      await out.output(fileEntry('a'));
      await out.dispose();

      await out.output(fileEntry('b'));

      expect(await file.readAsString(), isNot(contains('b')));
    });
  });

  // ---------- NetworkLogOutput: still a throwing stub ----------
  group('NetworkLogOutput stub', () {
    test('constructor throws rather than silently no-op', () {
      expect(
        () => NetworkLogOutput(endpoint: 'http://example'),
        throwsA(isA<UnimplementedError>()),
        reason: 'Unimplemented stub must not be silently instantiable.',
      );
    });
  });

  // Guard against an unused-import lint since [debugPrint] is only referenced
  // transitively through the package under test in some analyzer configs.
  test('sanity: debugPrint is accessible', () {
    expect(debugPrint, isA<Function>());
  });
}
