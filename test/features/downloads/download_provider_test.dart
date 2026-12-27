import 'dart:io';

import 'package:flutter_downloader/flutter_downloader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zoomview/features/downloads/models/download_model.dart';
import 'package:zoomview/features/downloads/providers/download_provider.dart';

void main() {
  group('sanitizeDownloadFileName', () {
    test('drops directory segments and traversal', () {
      expect(sanitizeDownloadFileName('../../etc/passwd'), 'passwd');
      expect(sanitizeDownloadFileName(r'C:\temp\photo.png'), 'photo.png');
    });

    test('replaces illegal characters', () {
      expect(sanitizeDownloadFileName('a:b*c?.zip'), 'a_b_c_.zip');
      expect(sanitizeDownloadFileName('bad\nname.zip'), 'bad_name.zip');
    });

    test('falls back when name is empty or reserved', () {
      expect(sanitizeDownloadFileName(''), 'download');
      expect(sanitizeDownloadFileName('..'), 'download');
      expect(sanitizeDownloadFileName('dir/'), 'download');
    });
  });

  group('uniqueDownloadFileName', () {
    test('keeps name when free', () {
      expect(uniqueDownloadFileName('a.zip', (_) => false), 'a.zip');
    });

    test('adds counter before extension when names are taken', () {
      final taken = {'a.zip', 'a (1).zip'};
      expect(uniqueDownloadFileName('a.zip', taken.contains), 'a (2).zip');
    });

    test('handles names without extension', () {
      expect(
        uniqueDownloadFileName('README', {'README'}.contains),
        'README (1)',
      );
    });

    test('avoids paths reserved by records before file exists', () {
      final reserved = {'/downloads/a.zip'};
      final name = uniqueDownloadFileName(
        'a.zip',
        (candidate) => reserved.contains('/downloads/$candidate'),
      );
      expect(name, 'a (1).zip');
    });

    test('leaves existing file intact and returns a separate name', () async {
      final dir = await Directory.systemTemp.createTemp('downloads_test');
      addTearDown(() => dir.delete(recursive: true));
      final original = File('${dir.path}/a.zip')..writeAsStringSync('old');
      final name = uniqueDownloadFileName(
        'a.zip',
        (candidate) => File('${dir.path}/$candidate').existsSync(),
      );
      File('${dir.path}/$name').writeAsStringSync('new');
      expect(name, 'a (1).zip');
      expect(original.readAsStringSync(), 'old');
    });
  });

  group('downloadMatchesTask', () {
    DownloadTask task(String url, String? filename, {String savedDir = '/downloads'}) => DownloadTask(
      taskId: 't1',
      status: DownloadTaskStatus.complete,
      progress: 100,
      url: url,
      filename: filename,
      savedDir: savedDir,
      timeCreated: 0,
      allowCellular: true,
    );

    final download = DownloadModel(
      url: 'https://example.com/a.zip',
      fileName: 'a (1).zip',
      filePath: '/downloads/a (1).zip',
      status: DownloadStatus.downloading,
    );

    test('matches same url and same local path', () {
      expect(
        downloadMatchesTask(download, task(download.url, 'a (1).zip')),
        isTrue,
      );
    });

    test('does not match old task for same url with different local path', () {
      expect(
        downloadMatchesTask(download, task(download.url, 'a.zip')),
        isFalse,
      );
    });

    test('does not match task without filename', () {
      expect(downloadMatchesTask(download, task(download.url, null)), isFalse);
    });

    test('matches path regardless of trailing or alternative separators', () {
      expect(
        downloadMatchesTask(
          download,
          task(download.url, 'a (1).zip', savedDir: '/downloads/'),
        ),
        isTrue,
      );
      expect(
        downloadMatchesTask(
          download.copyWith(filePath: r'/downloads\a (1).zip'),
          task(download.url, 'a (1).zip'),
        ),
        isTrue,
      );
    });

    test('does not match non-downloading record', () {
      expect(
        downloadMatchesTask(
          download.copyWith(status: DownloadStatus.completed),
          task(download.url, 'a (1).zip'),
        ),
        isFalse,
      );
    });
  });
}
