import 'dart:developer' as developer;

import 'package:sqflite/sqflite.dart';

import 'database_helper.dart';
import 'location_model.dart';

/// Data-access layer for the `locations` table.
///
/// All SQLite reads/writes go through this class so the rest of the app
/// never touches raw SQL. Sync-related methods ([getPendingLocations],
/// [markAsSynced], [deleteSyncedLocations]) are ready for a future API
/// upload flow.
class LocationRepository {
  final DatabaseHelper _dbHelper;

  LocationRepository({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  static const String _table = DatabaseHelper.tableLocations;

  /// Inserts a location and returns the generated row id.
  /// Returns -1 when the insert fails.
  Future<int> insertLocation(LocationModel location) async {
    try {
      final Database db = await _dbHelper.database;
      final int id = await db.insert(
        _table,
        location.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      developer.log('SQLite Insert Success -> id: $id',
          name: 'LocationRepository');
      return id;
    } on DatabaseException catch (e, stackTrace) {
      developer.log('SQLite Error on insert: $e',
          name: 'LocationRepository', error: e, stackTrace: stackTrace);
      return -1;
    }
  }

  /// Returns every stored location, newest first.
  Future<List<LocationModel>> getAllLocations() async {
    try {
      final Database db = await _dbHelper.database;
      final List<Map<String, dynamic>> rows =
          await db.query(_table, orderBy: 'id DESC');
      return rows.map(LocationModel.fromMap).toList();
    } on DatabaseException catch (e, stackTrace) {
      developer.log('SQLite Error on getAllLocations: $e',
          name: 'LocationRepository', error: e, stackTrace: stackTrace);
      return <LocationModel>[];
    }
  }

  /// Returns locations not yet uploaded to the API (isSynced = 0),
  /// oldest first so they can be synced in chronological order.
  Future<List<LocationModel>> getPendingLocations() async {
    try {
      final Database db = await _dbHelper.database;
      final List<Map<String, dynamic>> rows = await db.query(
        _table,
        where: 'isSynced = ?',
        whereArgs: [0],
        orderBy: 'id ASC',
      );
      return rows.map(LocationModel.fromMap).toList();
    } on DatabaseException catch (e, stackTrace) {
      developer.log('SQLite Error on getPendingLocations: $e',
          name: 'LocationRepository', error: e, stackTrace: stackTrace);
      return <LocationModel>[];
    }
  }

  /// Deletes every row. Returns the number of deleted rows.
  Future<int> deleteAllLocations() async {
    try {
      final Database db = await _dbHelper.database;
      final int count = await db.delete(_table);
      developer.log('Deleted $count locations', name: 'LocationRepository');
      return count;
    } on DatabaseException catch (e, stackTrace) {
      developer.log('SQLite Error on deleteAllLocations: $e',
          name: 'LocationRepository', error: e, stackTrace: stackTrace);
      return 0;
    }
  }

  /// Marks the given row ids as synced. Returns the number of updated rows.
  Future<int> markAsSynced(List<int> ids) async {
    if (ids.isEmpty) return 0;
    try {
      final Database db = await _dbHelper.database;
      final String placeholders = List.filled(ids.length, '?').join(',');
      final int count = await db.update(
        _table,
        {'isSynced': 1},
        where: 'id IN ($placeholders)',
        whereArgs: ids,
      );
      developer.log('Marked $count locations as synced',
          name: 'LocationRepository');
      return count;
    } on DatabaseException catch (e, stackTrace) {
      developer.log('SQLite Error on markAsSynced: $e',
          name: 'LocationRepository', error: e, stackTrace: stackTrace);
      return 0;
    }
  }

  /// Removes rows that were already uploaded, keeping the database small.
  Future<int> deleteSyncedLocations() async {
    try {
      final Database db = await _dbHelper.database;
      return await db.delete(_table, where: 'isSynced = ?', whereArgs: [1]);
    } on DatabaseException catch (e, stackTrace) {
      developer.log('SQLite Error on deleteSyncedLocations: $e',
          name: 'LocationRepository', error: e, stackTrace: stackTrace);
      return 0;
    }
  }

  /// Sum of all stored segment distances, in meters.
  ///
  /// Pass [from] / [to] (inclusive ISO-8601 bounds) to compute the distance
  /// for a specific period, e.g. a daily travel report.
  Future<double> getTotalDistance({String? from, String? to}) async {
    try {
      final Database db = await _dbHelper.database;

      final List<String> conditions = <String>[];
      final List<Object?> args = <Object?>[];
      if (from != null) {
        conditions.add('timestamp >= ?');
        args.add(from);
      }
      if (to != null) {
        conditions.add('timestamp <= ?');
        args.add(to);
      }
      final String where =
          conditions.isEmpty ? '' : 'WHERE ${conditions.join(' AND ')}';

      final List<Map<String, dynamic>> result = await db.rawQuery(
        'SELECT COALESCE(SUM(segmentDistance), 0) AS total FROM $_table $where',
        args,
      );
      return (result.first['total'] as num).toDouble();
    } on DatabaseException catch (e, stackTrace) {
      developer.log('SQLite Error on getTotalDistance: $e',
          name: 'LocationRepository', error: e, stackTrace: stackTrace);
      return 0;
    }
  }

  /// Latest stored location, or null when the table is empty. Used to
  /// restore the filtering baseline after an app restart.
  Future<LocationModel?> getLastLocation() async {
    try {
      final Database db = await _dbHelper.database;
      final List<Map<String, dynamic>> rows =
          await db.query(_table, orderBy: 'id DESC', limit: 1);
      return rows.isEmpty ? null : LocationModel.fromMap(rows.first);
    } on DatabaseException catch (e, stackTrace) {
      developer.log('SQLite Error on getLastLocation: $e',
          name: 'LocationRepository', error: e, stackTrace: stackTrace);
      return null;
    }
  }
}
