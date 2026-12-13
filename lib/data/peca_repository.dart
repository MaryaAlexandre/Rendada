import '../models/peca.dart';
import 'database_helper.dart';

/// CRUD da tabela pecas.
class PecaRepository {
  PecaRepository([DatabaseHelper? helper]) : _helper = helper ?? DatabaseHelper.instancia;
  final DatabaseHelper _helper;

  static const _tabela = DatabaseHelper.tabelaPecas;

  // create
  Future<int> inserir(Peca peca) async {
    final db = await _helper.database;
    final dados = peca.toMap()..remove('id');
    return db.insert(_tabela, dados);
  }

  // read + busca
  Future<List<Peca>> listar({String busca = '', String? categoria}) async {
    final db = await _helper.database;
    final filtros = <String>[];
    final valores = <Object?>[];

    final termo = busca.trim();
    if (termo.isNotEmpty) {
      filtros.add('(nome LIKE ? OR condicao LIKE ?)');
      valores
        ..add('%$termo%')
        ..add('%$termo%');
    }
    if (categoria != null) {
      filtros.add('categoria = ?');
      valores.add(categoria);
    }

    final linhas = await db.query(
      _tabela,
      where: filtros.isEmpty ? null : filtros.join(' AND '),
      whereArgs: valores.isEmpty ? null : valores,
      orderBy: 'id DESC',
    );
    return linhas.map(Peca.fromMap).toList();
  }

  // read favoritas
  Future<List<Peca>> listarFavoritas() async {
    final db = await _helper.database;
    final linhas = await db.query(_tabela, where: 'favorita = ?', whereArgs: [1], orderBy: 'nome');
    return linhas.map(Peca.fromMap).toList();
  }

  // update (sem mexer no favorito)
  Future<int> atualizar(Peca peca) async {
    final db = await _helper.database;
    final dados = peca.toMap()
      ..remove('id')
      ..remove('favorita');
    return db.update(_tabela, dados, where: 'id = ?', whereArgs: [peca.id]);
  }

  // update favorito
  Future<int> marcarFavorita(int id, bool favorita) async {
    final db = await _helper.database;
    return db.update(_tabela, {'favorita': favorita ? 1 : 0}, where: 'id = ?', whereArgs: [id]);
  }

  // delete
  Future<int> excluir(int id) async {
    final db = await _helper.database;
    return db.delete(_tabela, where: 'id = ?', whereArgs: [id]);
  }
}
