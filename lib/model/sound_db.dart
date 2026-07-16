import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'dart:io';

class SoundLog {
  final String filePath;
  final double db;
  final String status;
  final String time;

  SoundLog({
    required this.filePath,
    required this.db,
    required this.status,
    required this.time,
  });

  Map<String, dynamic> toMap() => {
        'filePath': filePath,
        'db': db,
        'status': status,
        'time': time,
      };
}

class SoundDB {
    /// Delete all logs with status 'uploaded' and remove their files
    Future<void> deleteUploadedLogsAndFiles() async {
      final db = await database;
      final uploadedLogs = await db.query('logs', where: 'status = ?', whereArgs: ['uploaded']);
      for (final log in uploadedLogs) {
        final filePath = log['filePath'] as String?;
        if (filePath != null) {
          try {
            final file = File(filePath);
            if (await file.exists()) {
              await file.delete();
              print('[CLEANUP] Deleted file: $filePath');
            } else {
              print('[CLEANUP] File not found: $filePath');
            }
          } catch (e) {
            print('[CLEANUP] Error deleting file $filePath: $e');
          }
        }
        print('[CLEANUP] Deleting log: $log');
      }
      final count = await db.delete('logs', where: 'status = ?', whereArgs: ['uploaded']);
      print('[CLEANUP] Deleted $count uploaded logs from database.');
    }
  static final SoundDB instance = SoundDB._();
  static Database? _db;

  SoundDB._();

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await openDatabase(
      join(await getDatabasesPath(), 'sound.db'),
      version: 1,
      onCreate: (db, version) {
        db.execute('''
          CREATE TABLE logs(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            filePath TEXT,
            db REAL,
            status TEXT,
            time TEXT
          )
        ''');
      },
    );
    return _db!;
  }

  Future<void> insert(SoundLog log) async {
    final db = await database;
    await db.insert('logs', log.toMap());
  }
}
