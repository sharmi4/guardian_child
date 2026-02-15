import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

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
