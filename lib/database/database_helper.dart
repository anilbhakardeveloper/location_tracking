import 'dart:developer' as developer;

import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

/// Singleton that owns the single SQLite connection for the app.
class DatabaseHelper {
  DatabaseHelper._();

  static final DatabaseHelper instance = DatabaseHelper._();

  static const String _dbName = 'location_tracking.db';
  static const int _dbVersion = 1;

  static const String tableLocations = 'locations';

  Database? _database;

  /// Lazily opens (and creates if needed) the database.
  Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final String path = join(await getDatabasesPath(), _dbName);
    developer.log('Opening database at $path', name: 'DatabaseHelper');

    return openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $tableLocations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        accuracy REAL NOT NULL,
        speed REAL NOT NULL,
        heading REAL NOT NULL,
        altitude REAL NOT NULL,
        timestamp TEXT NOT NULL,
        isSynced INTEGER DEFAULT 0,
        segmentDistance REAL DEFAULT 0
      )
    ''');

    // Indexes to keep sync queries and daily reports fast as data grows.
    await db.execute(
      'CREATE INDEX idx_locations_isSynced ON $tableLocations (isSynced)',
    );
    await db.execute(
      'CREATE INDEX idx_locations_timestamp ON $tableLocations (timestamp)',
    );

    developer.log('Table $tableLocations created', name: 'DatabaseHelper');
  }

  /// Closes the connection. Call only when the app is shutting down.
  Future<void> close() async {
    final Database? db = _database;
    if (db != null && db.isOpen) {
      await db.close();
      _database = null;
    }
  }
}
