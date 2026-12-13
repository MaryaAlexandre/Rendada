import 'dart:async';
import 'package:flutter/foundation.dart';
import '../data/peca_repository.dart';
import '../models/peca.dart';

/// Favoritos compartilhados (Provider) e gravados na coluna favorita.
class FavoritosStore extends ChangeNotifier {
  FavoritosStore([this._repo]);
  final PecaRepository? _repo;
  final List<Peca> _favoritas = [];

  // leitura
  List<Peca> get favoritas => List.unmodifiable(_favoritas);
  int get total => _favoritas.length;
  bool isFavorita(Peca peca) => _favoritas.any((p) => _mesma(p, peca));

  bool _mesma(Peca a, Peca b) => a.id != null && b.id != null ? a.id == b.id : a.nome == b.nome;

  // carrega do banco
  Future<void> carregar() async {
    final repo = _repo;
    if (repo == null) return;
    try {
      final lista = await repo.listarFavoritas();
      _favoritas
        ..clear()
        ..addAll(lista);
      notifyListeners();
    } catch (_) {
      // banco indisponível: segue em memória
    }
  }

  // alterna
  void alternar(Peca peca) {
    final agora = !isFavorita(peca);
    if (agora) {
      _favoritas.add(peca.copyWith(favorita: true));
    } else {
      _favoritas.removeWhere((p) => _mesma(p, peca));
    }
    notifyListeners();
    _gravar(peca, agora);
  }

  // remove
  void remover(Peca peca) {
    _favoritas.removeWhere((p) => _mesma(p, peca));
    notifyListeners();
    _gravar(peca, false);
  }

  // após editar a peça
  void atualizarDados(Peca peca) {
    final i = _favoritas.indexWhere((p) => _mesma(p, peca));
    if (i == -1) return;
    _favoritas[i] = peca.copyWith(favorita: true);
    notifyListeners();
  }

  // após excluir a peça
  void esquecer(Peca peca) {
    _favoritas.removeWhere((p) => _mesma(p, peca));
    notifyListeners();
  }

  // grava sem travar a tela
  void _gravar(Peca peca, bool favorita) {
    final repo = _repo;
    final id = peca.id;
    if (repo == null || id == null) return;
    unawaited(repo.marcarFavorita(id, favorita).catchError((_) => 0));
  }
}
