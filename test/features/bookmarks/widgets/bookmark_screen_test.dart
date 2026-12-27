import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zoomview/core/database/database_helper.dart';
import 'package:zoomview/core/theme.dart';
import 'package:zoomview/features/bookmarks/models/bookmark_model.dart';
import 'package:zoomview/features/bookmarks/models/folder_model.dart';
import 'package:zoomview/features/bookmarks/providers/bookmark_provider.dart';
import 'package:zoomview/features/bookmarks/repositories/bookmark_repository.dart';
import 'package:zoomview/features/bookmarks/widgets/bookmark_screen.dart';
import 'package:zoomview/l10n/app_localizations.dart';

const seededTitles = ['Alpha', 'Bravo', 'Charlie'];

class _MemoryBookmarks extends BookmarkRepository {
  _MemoryBookmarks() : super(DatabaseHelper.forTesting());

  final folders = <BookmarkFolder>[];
  final items = <Bookmark>[];
  int _nextId = 1;

  int _nextBookmarkId() => _nextId++;

  @override
  Future<int> createFolder(String name, {int? parentId}) async {
    final id = _nextId++;
    folders.add(
      BookmarkFolder(
        id: id,
        name: name,
        parentId: parentId,
        createdAt: DateTime(2020, 1, 1).add(Duration(seconds: id)),
      ),
    );
    return id;
  }

  @override
  Future<List<BookmarkFolder>> getFolders({int? parentId}) async {
    return folders.where((f) => f.parentId == parentId).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<List<BookmarkFolder>> getAllFolders() async => [...folders];

  @override
  Future<int> addBookmark(String title, String url, {int? folderId}) async {
    final id = _nextBookmarkId();
    items.add(
      Bookmark(
        id: id,
        title: title,
        url: url,
        folderId: folderId,
        sortOrder: 0,
        createdAt: DateTime(2020, 1, 1).add(Duration(seconds: id)),
      ),
    );
    return id;
  }

  List<Bookmark> _sorted(Iterable<Bookmark> source) {
    return source.toList()..sort((a, b) {
      final order = a.sortOrder.compareTo(b.sortOrder);
      return order != 0 ? order : b.createdAt.compareTo(a.createdAt);
    });
  }

  @override
  Future<List<Bookmark>> getBookmarks({int? folderId}) async {
    return _sorted(
      folderId == null
          ? items
          : items.where((bookmark) => bookmark.folderId == folderId),
    );
  }

  @override
  Future<void> reorderBookmarks(List<int> orderedBookmarkIds) async {
    for (var i = 0; i < orderedBookmarkIds.length; i++) {
      final index = items.indexWhere((b) => b.id == orderedBookmarkIds[i]);
      if (index < 0) continue;
      final old = items[index];
      items[index] = Bookmark(
        id: old.id,
        title: old.title,
        url: old.url,
        favicon: old.favicon,
        folderId: old.folderId,
        sortOrder: i,
        createdAt: old.createdAt,
      );
    }
  }

  @override
  Future<List<Bookmark>> searchBookmarks(String query) async {
    final lower = query.toLowerCase();
    return _sorted(
      items.where(
        (b) =>
            b.title.toLowerCase().contains(lower) ||
            b.url.toLowerCase().contains(lower),
      ),
    );
  }

  @override
  Future<void> updateBookmark(int id, String title, String url) async {
    final index = items.indexWhere((bookmark) => bookmark.id == id);
    if (index < 0) return;
    final old = items[index];
    items[index] = Bookmark(
      id: old.id,
      title: title,
      url: url,
      favicon: old.favicon,
      folderId: old.folderId,
      sortOrder: old.sortOrder,
      createdAt: old.createdAt,
    );
  }

  @override
  Future<void> deleteBookmark(int id) async {
    items.removeWhere((bookmark) => bookmark.id == id);
  }

  @override
  Future<void> moveBookmark(int bookmarkId, int? folderId) async {
    final index = items.indexWhere((bookmark) => bookmark.id == bookmarkId);
    if (index < 0) return;
    final old = items[index];
    items[index] = Bookmark(
      id: old.id,
      title: old.title,
      url: old.url,
      favicon: old.favicon,
      folderId: folderId,
      sortOrder: old.sortOrder,
      createdAt: old.createdAt,
    );
  }

  @override
  Future<void> deleteFolder(int id) async {
    folders.removeWhere((folder) => folder.id == id);
  }
}

void main() {
  late _MemoryBookmarks repo;

  setUp(() {
    repo = _MemoryBookmarks();
  });

  Widget app({Widget? home, ProviderContainer? container}) {
    final child = MaterialApp(
      theme: AppTheme.light(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home ?? const BookmarkScreen(),
    );
    if (container != null) {
      return UncontrolledProviderScope(container: container, child: child);
    }
    return ProviderScope(
      overrides: [bookmarkRepositoryProvider.overrideWithValue(repo)],
      child: child,
    );
  }

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
  }

  Future<int> seedFolderWithBookmarks() async {
    final folderId = await repo.createFolder('Dev');
    for (final title in seededTitles) {
      await repo.addBookmark(
        title,
        'https://${title.toLowerCase()}.com',
        folderId: folderId,
      );
    }
    return folderId;
  }

  Future<void> dragHandle(WidgetTester tester, double dy) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.drag_handle).first),
    );
    await tester.pump(const Duration(milliseconds: 100));
    for (var moved = 0.0; moved < dy; moved += 10) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
  }

  Future<List<String>> titles(WidgetTester tester) async {
    return find
        .byType(Text)
        .evaluate()
        .map((e) => (e.widget as Text).data)
        .whereType<String>()
        .where((t) => seededTitles.contains(t))
        .toList();
  }

  Finder editField(int index) {
    return find
        .descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        )
        .at(index);
  }

  Future<void> openEditDialog(WidgetTester tester, String title) async {
    await tester.longPress(find.text(title));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit Bookmark'));
    await tester.pumpAndSettle();
  }

  testWidgets('dragging a bookmark inside a folder persists the new order', (
    tester,
  ) async {
    final folderId = await seedFolderWithBookmarks();
    final before = (await repo.getBookmarks(
      folderId: folderId,
    )).map((b) => b.title).toList();
    await pumpScreen(tester);

    await tester.tap(find.text('Dev'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.drag_handle), findsNWidgets(3));
    expect(await titles(tester), before);

    await dragHandle(tester, 70);

    final expected = [before[1], before[0], before[2]];
    final saved = await repo.getBookmarks(folderId: folderId);
    expect(saved.map((b) => b.title), expected);
    expect(await titles(tester), expected);

    // The reordered list is what a fresh visit loads, not just local state.
    await tester.pumpWidget(const SizedBox());
    await pumpScreen(tester);
    await tester.tap(find.text('Dev'));
    await tester.pumpAndSettle();
    expect(await titles(tester), expected);
  });

  testWidgets('root list hides drag handles because it mixes folders', (
    tester,
  ) async {
    await seedFolderWithBookmarks();
    await pumpScreen(tester);

    expect(find.text('Alpha'), findsOneWidget);
    expect(find.byIcon(Icons.drag_handle), findsNothing);
  });

  testWidgets('search results hide drag handles', (tester) async {
    await seedFolderWithBookmarks();
    await pumpScreen(tester);
    await tester.tap(find.text('Dev'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'a');
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.drag_handle), findsNothing);
  });

  testWidgets('failed reorder restores the visible order', (tester) async {
    final folderId = await seedFolderWithBookmarks();
    final failing = _FailReorderBookmarks();
    failing.items.addAll(await repo.getBookmarks(folderId: folderId));
    failing.folders.addAll(await repo.getFolders());
    final container = ProviderContainer(
      overrides: [bookmarkRepositoryProvider.overrideWithValue(failing)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(app(container: container));
    await tester.pumpAndSettle();

    final before = await titles(tester).then(
      (_) async => (await failing.getBookmarks(
        folderId: folderId,
      )).map((b) => b.title).toList(),
    );
    await tester.tap(find.text('Dev'));
    await tester.pumpAndSettle();
    expect(await titles(tester), before);
    await dragHandle(tester, 70);

    expect(await titles(tester), before);
    expect(find.text('Couldn’t save the bookmark order'), findsOneWidget);
  });

  testWidgets('editing prefills fields and normalizes a bare domain', (
    tester,
  ) async {
    final folderId = await seedFolderWithBookmarks();
    final before = await repo.getBookmarks(folderId: folderId);
    await pumpScreen(tester);
    await tester.tap(find.text('Dev'));
    await tester.pumpAndSettle();

    await openEditDialog(tester, 'Alpha');
    final fields = tester
        .widgetList<TextField>(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          ),
        )
        .toList();
    expect(fields[0].controller!.text, 'Alpha');
    expect(fields[1].controller!.text, 'https://alpha.com');

    await tester.enterText(editField(0), 'Alpha Renamed');
    await tester.enterText(editField(1), 'example.com/docs');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final saved = await repo.getBookmarks(folderId: folderId);
    expect(saved.map((b) => b.id), before.map((b) => b.id));
    final updated = saved.firstWhere((b) => b.title == 'Alpha Renamed');
    expect(updated.url, 'https://example.com/docs');
    expect(updated.folderId, folderId);
    expect(find.text('Alpha Renamed'), findsOneWidget);
  });

  testWidgets('editing rejects an invalid URL and keeps the dialog open', (
    tester,
  ) async {
    final folderId = await seedFolderWithBookmarks();
    await pumpScreen(tester);
    await tester.tap(find.text('Dev'));
    await tester.pumpAndSettle();

    await openEditDialog(tester, 'Alpha');
    await tester.enterText(editField(1), 'ftp://example.com');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid HTTP or HTTPS address'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
    final saved = await repo.getBookmarks(folderId: folderId);
    expect(
      saved.firstWhere((b) => b.title == 'Alpha').url,
      'https://alpha.com',
    );
  });

  testWidgets('editing rejects an empty title', (tester) async {
    final folderId = await seedFolderWithBookmarks();
    await pumpScreen(tester);
    await tester.tap(find.text('Dev'));
    await tester.pumpAndSettle();

    await openEditDialog(tester, 'Alpha');
    await tester.enterText(editField(0), '   ');
    await tester.enterText(editField(1), 'https://changed.com');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    final saved = await repo.getBookmarks(folderId: folderId);
    final original = saved.firstWhere((b) => b.title == 'Alpha');
    expect(original.title, 'Alpha');
    expect(original.url, 'https://alpha.com');
  });

  testWidgets('editing during search keeps the query and refreshes results', (
    tester,
  ) async {
    final folderId = await seedFolderWithBookmarks();
    await pumpScreen(tester);
    await tester.tap(find.text('Dev'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'alpha');
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);

    await openEditDialog(tester, 'Alpha');
    await tester.enterText(editField(0), 'Zulu');
    await tester.enterText(editField(1), 'zulu.com');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Alpha'), findsNothing);
    expect(find.text('Zulu'), findsNothing);
    expect(find.text('Bravo'), findsNothing);
    expect(find.text('Charlie'), findsNothing);
    expect(find.byIcon(Icons.drag_handle), findsNothing);
    final saved = await repo.getBookmarks(folderId: folderId);
    expect(saved.length, 3);
    final updated = saved.firstWhere((b) => b.title == 'Zulu');
    expect(updated.url, 'https://zulu.com');
  });

  testWidgets('deleting a search result keeps the active search', (
    tester,
  ) async {
    final folderId = await seedFolderWithBookmarks();
    await pumpScreen(tester);
    await tester.tap(find.text('Dev'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'alpha');
    await tester.pumpAndSettle();

    await tester.drag(find.text('Alpha'), const Offset(-500, 0));
    await tester.pumpAndSettle();

    expect(find.text('Alpha'), findsNothing);
    expect(find.text('Bravo'), findsNothing);
    expect(find.text('Charlie'), findsNothing);
    expect(find.byIcon(Icons.drag_handle), findsNothing);
    final saved = await repo.getBookmarks(folderId: folderId);
    expect(saved.map((b) => b.title), unorderedEquals(['Bravo', 'Charlie']));
  });

  testWidgets('moving a search result keeps the active search', (tester) async {
    final folderId = await seedFolderWithBookmarks();
    await pumpScreen(tester);
    await tester.tap(find.text('Dev'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'alpha');
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Alpha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to Folder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dev').last);
    await tester.pumpAndSettle();

    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Bravo'), findsNothing);
    expect(find.text('Charlie'), findsNothing);
    expect(find.byIcon(Icons.drag_handle), findsNothing);
    final saved = await repo.getBookmarks(folderId: folderId);
    expect(saved.length, 3);
    expect(
      saved.map((b) => b.title),
      unorderedEquals(['Alpha', 'Bravo', 'Charlie']),
    );
  });

  testWidgets('tapping a bookmark still returns its url', (tester) async {
    await seedFolderWithBookmarks();
    String? opened;
    await tester.pumpWidget(
      app(
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              opened = await Navigator.push<String>(
                context,
                MaterialPageRoute(builder: (_) => const BookmarkScreen()),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();

    expect(opened, 'https://alpha.com');
  });
}

class _FailReorderBookmarks extends _MemoryBookmarks {
  @override
  Future<void> reorderBookmarks(List<int> orderedBookmarkIds) async {
    throw StateError('write failed');
  }
}
