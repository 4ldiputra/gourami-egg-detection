import 'dart:async';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/detection_result.dart';

class DatabaseService {
  static final DatabaseService instance = DatabaseService._init();
  static Database? _database;

  DatabaseService._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('telur_gurame.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 1,
      onCreate: _createDB,
    );
  }

  Future _createDB(Database db, int version) async {
    const idType = 'INTEGER PRIMARY KEY AUTOINCREMENT';
    const textType = 'TEXT NOT NULL';
    const integerType = 'INTEGER NOT NULL';

    await db.execute('''
      CREATE TABLE detection_results (
        id $idType,
        eggCount $integerType,
        imagePath $textType,
        timestamp $integerType,
        sessionId $textType
      )
    ''');
  }

  Future<DetectionResult> createDetectionResult(DetectionResult result) async {
    final db = await instance.database;
    final id = await db.insert('detection_results', result.toMap());
    
    return result.copyWith(id: id);
  }

  Future<List<DetectionResult>> readAllDetectionResults() async {
    final db = await instance.database;
    const orderBy = 'timestamp DESC';
    final result = await db.query('detection_results', orderBy: orderBy);

    return result.map((json) => DetectionResult.fromMap(json)).toList();
  }

  Future<List<DetectionResult>> getResultsBySession(String sessionId) async {
    final db = await instance.database;
    final result = await db.query(
      'detection_results',
      where: 'sessionId = ?',
      whereArgs: [sessionId],
      orderBy: 'timestamp DESC',
    );

    return result.map((json) => DetectionResult.fromMap(json)).toList();
  }

  Future<int> getTotalEggsBySession(String sessionId) async {
    final db = await instance.database;
    final result = await db.rawQuery(
      'SELECT SUM(eggCount) as total FROM detection_results WHERE sessionId = ?',
      [sessionId],
    );
    
    return result.first['total'] as int? ?? 0;
  }

  Future<List<String>> getAllSessions() async {
    final db = await instance.database;
    final result = await db.rawQuery(
      'SELECT DISTINCT sessionId FROM detection_results ORDER BY timestamp DESC',
    );
    
    return result.map((row) => row['sessionId'] as String).toList();
  }

  Future<int> deleteDetectionResult(int id) async {
    final db = await instance.database;
    return await db.delete(
      'detection_results',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteSession(String sessionId) async {
    final db = await instance.database;
    return await db.delete(
      'detection_results',
      where: 'sessionId = ?',
      whereArgs: [sessionId],
    );
  }

  Future close() async {
    final db = await instance.database;
    db.close();
  }
}

extension DetectionResultExtension on DetectionResult {
  DetectionResult copyWith({
    int? id,
    int? eggCount,
    String? imagePath,
    DateTime? timestamp,
    String? sessionId,
  }) {
    return DetectionResult(
      id: id ?? this.id,
      eggCount: eggCount ?? this.eggCount,
      imagePath: imagePath ?? this.imagePath,
      timestamp: timestamp ?? this.timestamp,
      sessionId: sessionId ?? this.sessionId,
    );
  }
}