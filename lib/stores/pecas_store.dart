import 'package:flutter/foundation.dart';
import '../data/peca_repository.dart';
import '../models/peca.dart';

/// Estado da lista "Meus achados", lido do SQLite.
class PecasStore extends ChangeNotifier {
  PecasStore([PecaRepository? repo]) : _repo = repo ?? PecaRepository();
  final PecaRepository _repo;

  List<Peca> _pecas = [];
  bool _carregando = false;
  String? _erro;
  String _busca = '';
  String? _categoria;
  int _pedido = 0;

  // leitura
  List<Peca> get pecas => List.unmodifiable(_pecas);
  bool get carregando => _carregando;
  String? get erro => _erro;
  String get busca => _busca;
  String? get categoria => _categoria;

  // carrega do banco
  Future<void> carregar() async {
    final pedido = ++_pedido;
    _carregando = true;
    _erro = null;
    notifyListeners();
    try {
      final lista = await _repo.listar(busca: _busca, categoria: _categoria);
      if (pedido != _pedido) return; // resposta antiga
      _pecas = lista;
    } catch (_) {
      if (pedido != _pedido) return;
      _erro = 'Não foi possível ler as peças salvas.';
    } finally {
      if (pedido == _pedido) {
        _carregando = false;
        notifyListeners();
      }
    }
  }

  // filtros
  Future<void> buscar(String texto) {
    _busca = texto;
    return carregar();
  }

  Future<void> filtrarCategoria(String? categoria) {
    _categoria = categoria;
    return carregar();
  }

  // insere ou atualiza
  Future<Peca> salvar(Peca peca) async {
    Peca salva;
    if (peca.id == null) {
      final id = await _repo.inserir(peca);
      salva = peca.copyWith(id: id);
    } else {
      await _repo.atualizar(peca);
      salva = peca;
    }
    await carregar();
    return salva;
  }

  // exclui
  Future<void> excluir(Peca peca) async {
    final id = peca.id;
    if (id == null) return;
    await _repo.excluir(id);
    await carregar();
  }
}
