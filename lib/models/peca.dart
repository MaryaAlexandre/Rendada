/// Entidade persistida no SQLite (tabela pecas).
class Peca {
  final int? id;
  final String nome;
  final String categoria;
  final String tamanho;
  final double preco;
  final double? precoOriginal;
  final String condicao;
  final String status;
  final bool favorita;

  Peca({
    this.id,
    required this.nome,
    required this.categoria,
    required this.tamanho,
    required this.preco,
    this.precoOriginal,
    this.condicao = 'Poucos usos',
    this.status = 'à venda',
    this.favorita = false,
  });

  int? get percentualDesconto {
    final original = precoOriginal;
    if (original == null || original <= preco) return null;
    return (((original - preco) / original) * 100).round();
  }

  // objeto -> banco
  Map<String, Object?> toMap() => {
        'id': id,
        'nome': nome,
        'categoria': categoria,
        'tamanho': tamanho,
        'preco': preco,
        'preco_original': precoOriginal,
        'condicao': condicao,
        'status': status,
        'favorita': favorita ? 1 : 0,
      };

  // banco -> objeto
  factory Peca.fromMap(Map<String, Object?> map) => Peca(
        id: map['id'] as int?,
        nome: map['nome'] as String,
        categoria: map['categoria'] as String,
        tamanho: map['tamanho'] as String,
        preco: (map['preco'] as num).toDouble(),
        precoOriginal: (map['preco_original'] as num?)?.toDouble(),
        condicao: map['condicao'] as String? ?? 'Poucos usos',
        status: map['status'] as String? ?? 'à venda',
        favorita: (map['favorita'] as int? ?? 0) == 1,
      );

  // cópia
  Peca copyWith({int? id, String? status, bool? favorita}) => Peca(
        id: id ?? this.id,
        nome: nome,
        categoria: categoria,
        tamanho: tamanho,
        preco: preco,
        precoOriginal: precoOriginal,
        condicao: condicao,
        status: status ?? this.status,
        favorita: favorita ?? this.favorita,
      );
}
