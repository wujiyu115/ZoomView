import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zoomview/core/database/database_helper.dart';
import 'package:zoomview/features/bookmarks/repositories/bookmark_repository.dart';

void main() {
  late DatabaseHelper dbHelper;
  late BookmarkRepository repo;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    dbHelper = DatabaseHelper.forTesting();
    repo = BookmarkRepository(dbHelper);
  });

  tearDown(() async {
    await dbHelper.close();
  });

  group('folders', () {
    test('createFolder and getFolders', () async {
      await repo.createFolder('News');
      await repo.createFolder('Tech');
      final folders = await repo.getFolders();
      expect(folders.length, 2);
      expect(folders.map((f) => f.name), containsAll(['News', 'Tech']));
    });

    test('createFolder with parent', () async {
      final parentId = await repo.createFolder('Parent');
      await repo.createFolder('Child', parentId: parentId);
      final folders = await repo.getFolders(parentId: parentId);
      expect(folders.length, 1);
      expect(folders.first.name, 'Child');
    });

    test(
      'getAllFolders includes nested folders for moving bookmarks',
      () async {
        final parentId = await repo.createFolder('Parent');
        await repo.createFolder('Child', parentId: parentId);
        final folders = await repo.getAllFolders();
        expect(folders.map((f) => f.name), containsAll(['Parent', 'Child']));
      },
    );

    test('deleteFolder', () async {
      final id = await repo.createFolder('ToDelete');
      await repo.deleteFolder(id);
      final folders = await repo.getFolders();
      expect(folders, isEmpty);
    });
  });

  group('bookmarks', () {
    test('addBookmark and getBookmarks', () async {
      await repo.addBookmark('Google', 'https://google.com');
      await repo.addBookmark('GitHub', 'https://github.com');
      final bookmarks = await repo.getBookmarks();
      expect(bookmarks.length, 2);
    });

    test('addBookmark to folder', () async {
      final folderId = await repo.createFolder('Dev');
      await repo.addBookmark(
        'GitHub',
        'https://github.com',
        folderId: folderId,
      );
      final bookmarks = await repo.getBookmarks(folderId: folderId);
      expect(bookmarks.length, 1);
      expect(bookmarks.first.folderId, folderId);
    });

    test('updateBookmark keeps folder, order and creation time', () async {
      final folderId = await repo.createFolder('Dev');
      final firstId = await repo.addBookmark(
        'A',
        'https://a.com',
        folderId: folderId,
      );
      final secondId = await repo.addBookmark(
        'B',
        'https://b.com',
        folderId: folderId,
      );
      await repo.reorderBookmarks([firstId, secondId]);
      final before = await repo.getBookmarks(folderId: folderId);

      await repo.updateBookmark(firstId, 'Alpha', 'https://alpha.com');

      final after = await repo.getBookmarks(folderId: folderId);
      expect(after.map((b) => b.id), [firstId, secondId]);
      expect(after.map((b) => b.title), ['Alpha', 'B']);
      expect(after.first.url, 'https://alpha.com');
      expect(after.first.folderId, folderId);
      expect(after.first.sortOrder, before.first.sortOrder);
      expect(after.first.createdAt, before.first.createdAt);
    });

    test('deleteBookmark', () async {
      await repo.addBookmark('Test', 'https://test.com');
      final bookmarks = await repo.getBookmarks();
      await repo.deleteBookmark(bookmarks.first.id!);
      final after = await repo.getBookmarks();
      expect(after, isEmpty);
    });

    test('searchBookmarks', () async {
      await repo.addBookmark('Flutter Docs', 'https://flutter.dev');
      await repo.addBookmark('Dart Docs', 'https://dart.dev');
      await repo.addBookmark('GitHub', 'https://github.com');
      final results = await repo.searchBookmarks('docs');
      expect(results.length, 2);
    });

    test('moveBookmark to folder', () async {
      await repo.addBookmark('Test', 'https://test.com');
      final bookmarks = await repo.getBookmarks();
      final folderId = await repo.createFolder('Target');
      await repo.moveBookmark(bookmarks.first.id!, folderId);
      final moved = await repo.getBookmarks(folderId: folderId);
      expect(moved.length, 1);
    });

    test('reorderBookmarks persists the new order', () async {
      final folderId = await repo.createFolder('Dev');
      await repo.addBookmark('A', 'https://a.com', folderId: folderId);
      await repo.addBookmark('B', 'https://b.com', folderId: folderId);
      await repo.addBookmark('C', 'https://c.com', folderId: folderId);
      final before = await repo.getBookmarks(folderId: folderId);
      final titles = before.map((b) => b.title).toList();

      await repo.reorderBookmarks(before.reversed.map((b) => b.id!).toList());

      final after = await repo.getBookmarks(folderId: folderId);
      expect(after.map((b) => b.title), titles.reversed);
      expect(after.map((b) => b.sortOrder), [0, 1, 2]);
    });

    test('reorderBookmarks leaves other folders untouched', () async {
      final first = await repo.createFolder('First');
      final second = await repo.createFolder('Second');
      await repo.addBookmark('A', 'https://a.com', folderId: first);
      await repo.addBookmark('B', 'https://b.com', folderId: first);
      await repo.addBookmark('X', 'https://x.com', folderId: second);
      await repo.addBookmark('Y', 'https://y.com', folderId: second);
      final otherBefore = await repo.getBookmarks(folderId: second);
      final firstBefore = await repo.getBookmarks(folderId: first);

      await repo.reorderBookmarks(
        firstBefore.reversed.map((b) => b.id!).toList(),
      );

      final firstAfter = await repo.getBookmarks(folderId: first);
      expect(
        firstAfter.map((b) => b.title),
        firstBefore.reversed.map((b) => b.title),
      );
      final otherAfter = await repo.getBookmarks(folderId: second);
      expect(
        otherAfter.map((b) => [b.title, b.sortOrder]),
        otherBefore.map((b) => [b.title, b.sortOrder]),
      );
    });

    test('reorderBookmarks ignores unknown ids', () async {
      final folderId = await repo.createFolder('Dev');
      await repo.addBookmark('A', 'https://a.com', folderId: folderId);
      final id = (await repo.getBookmarks(folderId: folderId)).first.id!;

      await repo.reorderBookmarks([-1, id]);

      final after = await repo.getBookmarks(folderId: folderId);
      expect(after.map((b) => b.title), ['A']);
    });
  });
}
