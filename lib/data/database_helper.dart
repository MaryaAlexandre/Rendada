import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import '../models/peca.dart';

/// Abre (e cria, na primeira vez) o banco rendada.db.
class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instancia = DatabaseHelper._();

  static const _nomeBanco = 'rendada.db';
  static const _versao = 1;
  static const tabelaPecas = 'pecas';

  Future<Database>? _db;

  // abre uma vez só
  Future<Database> get database => _db ??= _abrir();

  // linux/windows usam ffi
  bool get _desktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux || defaultTargetPlatform == TargetPlatform.windows);

  Future<Database> _abrir() async {
    if (_desktop) {
      ffi.sqfliteFfiInit();
      final fabrica = ffi.databaseFactoryFfi;
      final pasta = await fabrica.getDatabasesPath();
      return fabrica.openDatabase(
        join(pasta, _nomeBanco),
        options: OpenDatabaseOptions(version: _versao, onCreate: _criar),
      );
    }
    final pasta = await getDatabasesPath();
    return openDatabase(join(pasta, _nomeBanco), version: _versao, onCreate: _criar);
  }

  // cria tabela
  Future<void> _criar(Database db, int versao) async {
    await db.execute('''
      CREATE TABLE $tabelaPecas (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL,
        categoria TEXT NOT NULL,
        tamanho TEXT NOT NULL,
        preco REAL NOT NULL,
        preco_original REAL,
        condicao TEXT NOT NULL,
        status TEXT NOT NULL,
        favorita INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // peças de exemplo
    final lote = db.batch();
    for (final peca in _pecasIniciais) {
      final dados = peca.toMap()..remove('id');
      lote.insert(tabelaPecas, dados);
    }
    await lote.commit(noResult: true);
  }

  static final _pecasIniciais = [
    Peca(nome: 'Vestido floral', categoria: 'Vestido', tamanho: 'M', preco: 45, precoOriginal: 75, condicao: 'Poucos usos'),
    Peca(nome: 'Blusa de renda', categoria: 'Blusa', tamanho: 'P', preco: 30, status: 'vendida'),
    Peca(nome: 'Calça jeans', categoria: 'Calça', tamanho: 'G', preco: 55, precoOriginal: 90, condicao: 'Seminova'),
    Peca(nome: 'Saia jeans', categoria: 'Calça', tamanho: 'M', preco: 38),
  ];
}
