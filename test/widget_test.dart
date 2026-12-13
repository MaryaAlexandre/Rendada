import 'package:flutter_test/flutter_test.dart';
import 'package:rendada/models/peca.dart';
import 'package:rendada/stores/favoritos_store.dart';

void main() {
  test('Peca vai e volta do formato do banco', () {
    final original = Peca(
      id: 7,
      nome: 'Vestido floral',
      categoria: 'Vestido',
      tamanho: 'M',
      preco: 45,
      precoOriginal: 75,
      condicao: 'Seminova',
      status: 'vendida',
      favorita: true,
    );
    final mapa = original.toMap();
    expect(mapa['favorita'], 1);
    expect(mapa['preco_original'], 75);

    final volta = Peca.fromMap(mapa);
    expect(volta.id, 7);
    expect(volta.nome, 'Vestido floral');
    expect(volta.precoOriginal, 75);
    expect(volta.status, 'vendida');
    expect(volta.favorita, isTrue);
    expect(volta.percentualDesconto, 40);
  });

  test('FavoritosStore alterna e notifica', () {
    final store = FavoritosStore();
    final peca = Peca(nome: 'Vestido floral', categoria: 'Vestido', tamanho: 'M', preco: 45);
    var notificacoes = 0;
    store.addListener(() => notificacoes++);

    store.alternar(peca);
    expect(store.isFavorita(peca), isTrue);
    expect(store.total, 1);

    store.alternar(peca);
    expect(store.isFavorita(peca), isFalse);
    expect(store.total, 0);
    expect(notificacoes, 2);
  });
}
