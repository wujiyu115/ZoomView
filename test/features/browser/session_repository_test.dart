import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zoomview/core/database/database_helper.dart';
import 'package:zoomview/features/browser/models/tab_model.dart';
import 'package:zoomview/features/browser/repositories/session_repository.dart';

void main() {
  late DatabaseHelper dbHelper;
  late SessionRepository repo;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    dbHelper = DatabaseHelper.forTesting();
    repo = SessionRepository(dbHelper);
  });

  tearDown(() async => dbHelper.close());

  test('load returns null when nothing stored', () async {
    expect(await repo.load(), isNull);
  });

  test('save then load round-trips tabs and active index', () async {
    final lastViewed = DateTime.utc(2025, 1, 2, 3, 4, 5);
    final tabs = [
      TabModel(
        url: 'https://a.com',
        title: 'A',
        zoomLevel: 1.5,
        scrollPosition: 100,
        lastViewedAt: lastViewed,
      ),
      TabModel(url: 'https://b.com', title: 'B'),
    ];
    await repo.save(tabs, 1);
    final data = await repo.load();
    expect(data, isNotNull);
    expect(data!.tabs.length, 2);
    expect(data.tabs[0].url, 'https://a.com');
    expect(data.tabs[0].zoomLevel, 1.5);
    expect(data.tabs[0].scrollPosition, 100.0);
    expect(data.tabs[0].lastViewedAt, lastViewed);
    expect(data.tabs[1].url, 'https://b.com');
    expect(data.activeIndex, 1);
  });

  test('save drops scroll position for start page tabs', () async {
    await repo.save([
      TabModel(url: '', showStartPage: true, scrollPosition: 480),
      TabModel(url: 'https://b.com', scrollPosition: 120),
    ], 0);
    final data = await repo.load();
    expect(data!.tabs[0].showStartPage, isTrue);
    expect(data.tabs[0].scrollPosition, 0.0);
    expect(data.tabs[1].scrollPosition, 120.0);
  });

  test('load clears scroll position on legacy start page tabs', () async {
    final db = await dbHelper.database;
    await db.insert(
      'settings',
      {
        'key': 'session_tabs',
        'value': '[{"url":"","scrollPosition":480}]',
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    final data = await repo.load();
    expect(data!.tabs.single.showStartPage, isTrue);
    expect(data.tabs.single.scrollPosition, 0.0);
  });

  test('load treats legacy tabs without lastViewedAt as viewed now', () async {
    final db = await dbHelper.database;
    await db.insert(
      'settings',
      {
        'key': 'session_tabs',
        'value': '[{"url":"https://a.com","title":"A"}]',
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    final before = DateTime.now();
    final data = await repo.load();
    expect(data, isNotNull);
    expect(data!.tabs.single.lastViewedAt.isBefore(before), isFalse);
  });

  test('save empty list makes load return null', () async {
    await repo.save([], 0);
    expect(await repo.load(), isNull);
  });

  test('clear removes stored session', () async {
    await repo.save([TabModel(url: 'https://a.com')], 0);
    await repo.clear();
    expect(await repo.load(), isNull);
  });

  test('load returns null on malformed json', () async {
    final db = await dbHelper.database;
    await db.insert('settings', {'key': 'session_tabs', 'value': '{not json'},
        conflictAlgorithm: ConflictAlgorithm.replace);
    expect(await repo.load(), isNull);
  });

  test('load keeps valid tabs and skips corrupted entries', () async {
    final db = await dbHelper.database;
    await db.insert(
      'settings',
      {
        'key': 'session_tabs',
        'value': '[{"url":"https://a.com","title":"A"},null,"junk",'
            '{"url":"https://b.com","zoomLevel":"oops",'
            '"lastViewedAt":1700000000000}]',
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    final data = await repo.load();
    expect(data, isNotNull);
    expect(data!.tabs.map((tab) => tab.url), ['https://a.com', 'https://b.com']);
    expect(data.tabs[1].zoomLevel, 1.0);
    expect(data.activeIndex, 0);
  });

  test('load clamps an out-of-range active index', () async {
    final db = await dbHelper.database;
    await db.insert(
      'settings',
      {
        'key': 'session_tabs',
        'value': '[{"url":"https://a.com"},{"url":"https://b.com"}]',
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await db.insert(
      'settings',
      {'key': 'session_active', 'value': '7'},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    expect((await repo.load())!.activeIndex, 1);

    await db.insert(
      'settings',
      {'key': 'session_active', 'value': '-3'},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    expect((await repo.load())!.activeIndex, 0);
  });

  test('save rolls back both keys when the second write fails', () async {
    await repo.save([TabModel(url: 'https://a.com', title: 'A')], 0);
    final db = await dbHelper.database;
    await db.execute('''
      CREATE TRIGGER fail_active BEFORE INSERT ON settings
      WHEN NEW.key = 'session_active'
      BEGIN SELECT RAISE(ABORT, 'active write failed'); END
    ''');

    await expectLater(
      repo.save([TabModel(url: 'https://b.com', title: 'B')], 0),
      throwsA(isA<DatabaseException>()),
    );

    final data = await repo.load();
    expect(data!.tabs.single.url, 'https://a.com');
  });
}
