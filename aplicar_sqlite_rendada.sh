#!/bin/bash
set -e

if [ ! -f pubspec.yaml ]; then
  echo 'ERRO: rode este script dentro da pasta do projeto (onde fica o pubspec.yaml)'
  exit 1
fi
w
echo 'Adicionando sqflite no pubspec.yaml...'
if ! grep -q '^  sqflite:' pubspec.yaml; then
  sed -i '/^  provider:/a\  sqflite: ^2.4.1\n  sqflite_common_ffi: ^2.3.4\n  path: ^1.9.0' pubspec.yaml
fi
grep -n '^  sqflite\|^  path:' pubspec.yaml

mkdir -p "$(dirname "lib/models/peca.dart")"
cat > "lib/models/peca.dart" << 'RENDADA_EOF'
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
RENDADA_EOF
echo 'OK: lib/models/peca.dart'

mkdir -p "$(dirname "lib/data/database_helper.dart")"
cat > "lib/data/database_helper.dart" << 'RENDADA_EOF'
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
RENDADA_EOF
echo 'OK: lib/data/database_helper.dart'

mkdir -p "$(dirname "lib/data/peca_repository.dart")"
cat > "lib/data/peca_repository.dart" << 'RENDADA_EOF'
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
RENDADA_EOF
echo 'OK: lib/data/peca_repository.dart'

mkdir -p "$(dirname "lib/stores/pecas_store.dart")"
cat > "lib/stores/pecas_store.dart" << 'RENDADA_EOF'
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
RENDADA_EOF
echo 'OK: lib/stores/pecas_store.dart'

mkdir -p "$(dirname "lib/stores/favoritos_store.dart")"
cat > "lib/stores/favoritos_store.dart" << 'RENDADA_EOF'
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
RENDADA_EOF
echo 'OK: lib/stores/favoritos_store.dart'

mkdir -p "$(dirname "lib/main.dart")"
cat > "lib/main.dart" << 'RENDADA_EOF'
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'data/peca_repository.dart';
import 'screens/sessao_gate.dart';
import 'stores/auth_store.dart';
import 'stores/favoritos_store.dart';
import 'stores/pecas_store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = PecaRepository();

  runApp(
    // providers globais
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => PecasStore(repo)..carregar()),
        ChangeNotifierProvider(create: (_) => FavoritosStore(repo)..carregar()),
        ChangeNotifierProvider(create: (_) => AuthStore()),
      ],
      child: const RendadaApp(),
    ),
  );
}

class RendadaApp extends StatelessWidget {
  const RendadaApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rendada',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(scaffoldBackgroundColor: const Color(0xFFFFF8F0)),
      home: const SessaoGate(),
    );
  }
}
RENDADA_EOF
echo 'OK: lib/main.dart'

mkdir -p "$(dirname "lib/screens/home_screen.dart")"
cat > "lib/screens/home_screen.dart" << 'RENDADA_EOF'
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../models/peca.dart';
import '../stores/favoritos_store.dart';
import '../stores/pecas_store.dart';
import 'nova_peca_screen.dart';
import 'detalhe_peca_screen.dart';
import 'favoritos_screen.dart';
import 'perfil_screen.dart';
import 'consulta_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String categoriaSelecionada = 'Todas';
  final categorias = ['Todas', 'Vestidos', 'Blusas', 'Calças'];

  // chip -> valor salvo no banco
  static const _categoriaBanco = {'Vestidos': 'Vestido', 'Blusas': 'Blusa', 'Calças': 'Calça'};

  final _buscaController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // mantém filtros que já estavam ativos
    final store = context.read<PecasStore>();
    _buscaController.text = store.busca;
    final atual = _categoriaBanco.entries.where((e) => e.value == store.categoria);
    if (atual.isNotEmpty) categoriaSelecionada = atual.first.key;
  }

  @override
  void dispose() {
    _buscaController.dispose();
    super.dispose();
  }

  // estado vazio / erro / carregando
  Widget _semPecas(PecasStore store) {
    if (store.carregando) return const Center(child: CircularProgressIndicator());
    final filtrando = store.busca.trim().isNotEmpty || store.categoria != null;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          store.erro ??
              (filtrando
                  ? 'Nenhuma peça encontrada com esse filtro.'
                  : 'Nenhuma peça salva ainda.\nToque no + pra publicar a primeira.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFF8A7B6C)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final crossAxisCount = width >= 900 ? 4 : (width >= 600 ? 3 : 2);
    final aspectRatio = width >= 600 ? 0.85 : 0.72;
    final hPad = width >= 600 ? 32.0 : 16.0;

    // lista vinda do SQLite
    final store = context.watch<PecasStore>();
    final pecas = store.pecas;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                    onTap: () => Navigator.of(context).popUntil((route) => route.isFirst),
                    child: Row(
                      children: [
                        const Icon(Icons.flutter_dash, size: 20, color: Color(0xFF7A2E2E)),
                        const SizedBox(width: 4),
                        Text('Rendada', style: GoogleFonts.bevan(fontSize: 22, color: const Color(0xFFC1502E))),
                        const SizedBox(width: 2),
                        const Icon(Icons.auto_awesome, size: 14, color: Color(0xFFF0A202)),
                      ],
                    ),
                  ),
                  // garimpo online
                  IconButton(
                    tooltip: 'Garimpo online',
                    icon: const Icon(Icons.cloud_outlined, color: Color(0xFF7A2E2E)),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ConsultaScreen())),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: const Align(
                alignment: Alignment.centerLeft,
                child: Text('Oi, flor! Bora garimpar hoje?', style: TextStyle(fontSize: 13, color: Color(0xFF8A7B6C))),
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: TextField(
                controller: _buscaController,
                // busca no banco (LIKE)
                onChanged: (texto) => context.read<PecasStore>().buscar(texto),
                decoration: InputDecoration(
                  hintText: 'Garimpar peça...',
                  hintStyle: const TextStyle(color: Color(0xFFA89985)),
                  prefixIcon: const Icon(Icons.search, color: Color(0xFFA89985)),
                  filled: true,
                  fillColor: const Color(0xFFF5EEE2),
                  contentPadding: EdgeInsets.zero,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 12),
              color: const Color(0xFF2A9D8F),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Garimpo da semana', style: TextStyle(fontSize: 12, color: Color(0xFFDFF4F1))),
                      Text('até 30% off', style: GoogleFonts.bevan(fontSize: 18, color: Colors.white)),
                    ],
                  ),
                  const Icon(Icons.sell_outlined, color: Colors.white, size: 26),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: const Align(
                alignment: Alignment.centerLeft,
                child: Text('Meus achados', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF3A2A1F))),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: hPad),
                itemCount: categorias.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final selecionada = categorias[i] == categoriaSelecionada;
                  return GestureDetector(
                    onTap: () {
                      setState(() => categoriaSelecionada = categorias[i]);
                      // filtro no banco (WHERE categoria = ?)
                      context.read<PecasStore>().filtrarCategoria(_categoriaBanco[categorias[i]]);
                    },
                    child: Chip(
                      label: Text(categorias[i], style: TextStyle(color: selecionada ? Colors.white : const Color(0xFF7A6B5C))),
                      backgroundColor: selecionada ? const Color(0xFFC1502E) : Colors.white,
                      side: BorderSide(color: selecionada ? Colors.transparent : const Color(0xFFEADFC8)),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: pecas.isEmpty
                  ? _semPecas(store)
                  : GridView.builder(
                padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 16),
                itemCount: pecas.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: aspectRatio),
                itemBuilder: (context, index) {
                  final peca = pecas[index];
                  final vendida = peca.status == 'vendida';
                  final paleta = [
                    (const Color(0xFFFBE4E8), const Color(0xFFC23A55)), // rosa
                    (const Color(0xFFFCE9C7), const Color(0xFF8A5A02)), // mostarda
                    (const Color(0xFFE0F2EF), const Color(0xFF2A9D8F)), // turquesa
                  ];
                  final (corFundo, corTexto) = paleta[index % paleta.length];
                  return GestureDetector(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DetalhePecaScreen(peca: peca))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Stack(
                            children: [
                              Container(
                                width: double.infinity,
                                decoration: BoxDecoration(color: const Color(0xFFEADFC8), borderRadius: BorderRadius.circular(14)),
                                child: const Icon(Icons.checkroom, color: Color(0xFF7A2E2E), size: 32),
                              ),
                              if (peca.percentualDesconto != null)
                                Positioned(
                                  top: 6, left: 6,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(color: corFundo, borderRadius: BorderRadius.circular(6)),
                                    child: Text('-${peca.percentualDesconto}%', style: TextStyle(fontSize: 11, color: corTexto)),
                                  ),
                                ),
                              if (vendida)
                                Positioned(
                                  top: 6, left: 6,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(color: const Color(0xFFEDEDE8), borderRadius: BorderRadius.circular(6)),
                                    child: const Text('Essa já voou!', style: TextStyle(fontSize: 10, color: Color(0xFF8A8A85))),
                                  ),
                                ),
                              Positioned(
                                top: 6, right: 6,
                                child: _CoracaoCard(peca: peca),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(peca.nome, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                        Row(
                          children: [
                            Text('R\$ ${peca.preco.toStringAsFixed(0)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                            if (peca.precoOriginal != null) ...[
                              const SizedBox(width: 5),
                              Text('R\$ ${peca.precoOriginal!.toStringAsFixed(0)}',
                                  style: const TextStyle(fontSize: 11, color: Color(0xFFB5A894), decoration: TextDecoration.lineThrough)),
                            ],
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFFC1502E),
        shape: const CircleBorder(),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NovaPecaScreen())),
        child: const Icon(Icons.add),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            const Icon(Icons.home, color: Color(0xFFC1502E)),
            const Icon(Icons.search, color: Color(0xFFB8AB98)),
            const SizedBox(width: 40),
            // contador reativo
            Consumer<FavoritosStore>(
              builder: (context, store, _) => IconButton(
                icon: Badge(
                  isLabelVisible: store.total > 0,
                  label: Text('${store.total}'),
                  child: Icon(
                    store.total > 0 ? Icons.favorite : Icons.favorite_border,
                    color: store.total > 0 ? const Color(0xFFC1502E) : const Color(0xFFB8AB98),
                  ),
                ),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FavoritosScreen())),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.person_outline, color: Color(0xFFB8AB98)),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PerfilScreen())),
            ),
          ],
        ),
      ),
    );
  }
}

// coração do card
class _CoracaoCard extends StatelessWidget {
  final Peca peca;
  const _CoracaoCard({required this.peca});

  @override
  Widget build(BuildContext context) {
    final favorita = context.watch<FavoritosStore>().isFavorita(peca);
    return GestureDetector(
      onTap: () => context.read<FavoritosStore>().alternar(peca),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
        child: Icon(favorita ? Icons.favorite : Icons.favorite_border, size: 12, color: const Color(0xFFC1502E)),
      ),
    );
  }
}
RENDADA_EOF
echo 'OK: lib/screens/home_screen.dart'

mkdir -p "$(dirname "lib/screens/nova_peca_screen.dart")"
cat > "lib/screens/nova_peca_screen.dart" << 'RENDADA_EOF'
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../models/peca.dart';
import '../stores/pecas_store.dart';
import '../theme/app_colors.dart';

/// Cadastro (peca == null) ou edição (peca != null).
class NovaPecaScreen extends StatefulWidget {
  final Peca? peca;
  const NovaPecaScreen({super.key, this.peca});

  @override
  State<NovaPecaScreen> createState() => _NovaPecaScreenState();
}

class _NovaPecaScreenState extends State<NovaPecaScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nomeController = TextEditingController();
  final _precoController = TextEditingController();
  final _originalController = TextEditingController();

  static const categorias = ['Vestido', 'Blusa', 'Calça'];
  static const tamanhos = ['P', 'M', 'G'];
  static const condicoes = ['Nova com etiqueta', 'Seminova', 'Poucos usos', 'Bem usada'];
  static const situacoes = ['à venda', 'vendida'];

  String categoria = 'Vestido';
  String tamanho = 'M';
  String condicao = 'Poucos usos';
  String status = 'à venda';
  bool _salvando = false;

  bool get _editando => widget.peca != null;

  @override
  void initState() {
    super.initState();
    // preenche na edição
    final peca = widget.peca;
    if (peca != null) {
      _nomeController.text = peca.nome;
      _precoController.text = _formatar(peca.preco);
      if (peca.precoOriginal != null) _originalController.text = _formatar(peca.precoOriginal!);
      if (categorias.contains(peca.categoria)) categoria = peca.categoria;
      if (tamanhos.contains(peca.tamanho)) tamanho = peca.tamanho;
      if (condicoes.contains(peca.condicao)) condicao = peca.condicao;
      if (situacoes.contains(peca.status)) status = peca.status;
    }
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _precoController.dispose();
    _originalController.dispose();
    super.dispose();
  }

  String _formatar(double valor) => valor.toStringAsFixed(2).replaceAll('.', ',');
  double? _lerValor(String texto) => double.tryParse(texto.trim().replaceAll(',', '.'));

  // validações
  String? _validarNome(String? texto) {
    if (texto == null || texto.trim().length < 3) return 'Dê um nome com pelo menos 3 letras';
    return null;
  }

  String? _validarPreco(String? texto) {
    final valor = _lerValor(texto ?? '');
    if (valor == null || valor <= 0) return 'Informe um preço maior que zero';
    return null;
  }

  String? _validarOriginal(String? texto) {
    if (texto == null || texto.trim().isEmpty) return null;
    final original = _lerValor(texto);
    final preco = _lerValor(_precoController.text);
    if (original == null) return 'Valor inválido';
    if (preco != null && original <= preco) return 'Deve ser maior que o preço atual';
    return null;
  }

  // salva no SQLite
  Future<void> _salvar() async {
    if (!_formKey.currentState!.validate()) return;
    final store = context.read<PecasStore>();
    setState(() => _salvando = true);

    final peca = Peca(
      id: widget.peca?.id,
      nome: _nomeController.text.trim(),
      categoria: categoria,
      tamanho: tamanho,
      preco: _lerValor(_precoController.text)!,
      precoOriginal: _lerValor(_originalController.text),
      condicao: condicao,
      status: status,
      favorita: widget.peca?.favorita ?? false,
    );

    try {
      final salva = await store.salvar(peca);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_editando ? 'Peça atualizada!' : 'Peça publicada!')),
      );
      Navigator.pop(context, salva);
    } catch (_) {
      if (!mounted) return;
      setState(() => _salvando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não deu pra salvar. Tente de novo.')),
      );
    }
  }

  Widget _chip(String label, bool selecionado, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selecionado ? AppColors.terracota : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selecionado ? Colors.transparent : AppColors.bege),
        ),
        child: Text(label, style: TextStyle(color: selecionado ? Colors.white : const Color(0xFF7A6B5C), fontSize: 12)),
      ),
    );
  }

  Widget _grupo(String titulo, List<String> opcoes, String atual, ValueChanged<String> aoEscolher) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titulo, style: const TextStyle(fontSize: 12, color: AppColors.muted2)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: opcoes.map((o) => _chip(o, o == atual, () => setState(() => aoEscolher(o)))).toList(),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  InputDecoration _campo(String label, {String? prefixo}) => InputDecoration(
        labelText: label,
        prefixText: prefixo,
        filled: true,
        fillColor: AppColors.searchBg,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) {
    final mascaraValor = [
      FilteringTextInputFormatter.allow(RegExp(r'[0-9,]')),
      _UmaVirgulaFormatter(),
    ];

    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        backgroundColor: AppColors.cream,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.texto),
        title: Text(
          _editando ? 'EDITAR PEÇA' : 'NOVA PEÇA',
          style: GoogleFonts.bevan(fontSize: 16, color: AppColors.terracota),
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 90,
                decoration: BoxDecoration(color: AppColors.bege, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.add_a_photo_outlined, color: AppColors.bordo),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _nomeController,
                textCapitalization: TextCapitalization.sentences,
                validator: _validarNome,
                decoration: _campo('Nome da peça'),
              ),
              const SizedBox(height: 16),
              _grupo('Categoria', categorias, categoria, (v) => categoria = v),
              _grupo('Tamanho', tamanhos, tamanho, (v) => tamanho = v),
              _grupo('Condição', condicoes, condicao, (v) => condicao = v),
              if (_editando) _grupo('Situação', situacoes, status, (v) => status = v),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _precoController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: mascaraValor,
                      validator: _validarPreco,
                      decoration: _campo('Preço', prefixo: 'R\$ '),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _originalController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: mascaraValor,
                      validator: _validarOriginal,
                      decoration: _campo('Preço original', prefixo: 'R\$ '),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.terracota,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _salvando ? null : _salvar,
                child: _salvando
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(
                        _editando ? 'SALVAR ALTERAÇÕES' : 'PUBLICAR PEÇA',
                        style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// bloqueia segunda vírgula
class _UmaVirgulaFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.split(',').length > 2) return oldValue;
    return newValue;
  }
}
RENDADA_EOF
echo 'OK: lib/screens/nova_peca_screen.dart'

mkdir -p "$(dirname "lib/screens/detalhe_peca_screen.dart")"
cat > "lib/screens/detalhe_peca_screen.dart" << 'RENDADA_EOF'
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/peca.dart';
import '../stores/favoritos_store.dart';
import '../stores/pecas_store.dart';
import '../theme/app_colors.dart';
import 'fale_com_vendedora_screen.dart';
import 'nova_peca_screen.dart';

/// 3 seções (cabeçalho, conteúdo, rodapé), responsiva via LayoutBuilder.
/// Editar e excluir gravam no SQLite.
class DetalhePecaScreen extends StatefulWidget {
  final Peca peca;
  const DetalhePecaScreen({super.key, required this.peca});

  @override
  State<DetalhePecaScreen> createState() => _DetalhePecaScreenState();
}

class _DetalhePecaScreenState extends State<DetalhePecaScreen> {
  late Peca _peca = widget.peca;

  // update
  Future<void> _editar() async {
    final favoritos = context.read<FavoritosStore>();
    final atualizada = await Navigator.push<Peca>(
      context,
      MaterialPageRoute(builder: (_) => NovaPecaScreen(peca: _peca)),
    );
    if (atualizada == null || !mounted) return;
    setState(() => _peca = atualizada);
    favoritos.atualizarDados(atualizada);
  }

  // delete
  Future<void> _excluir() async {
    final pecas = context.read<PecasStore>();
    final favoritos = context.read<FavoritosStore>();
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (dialogo) => AlertDialog(
        title: const Text('Excluir peça?'),
        content: Text('"${_peca.nome}" vai sair dos seus achados. Não dá pra desfazer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogo, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(dialogo, true),
            child: const Text('Excluir', style: TextStyle(color: AppColors.descTxt)),
          ),
        ],
      ),
    );
    if (confirmou != true || !mounted) return;

    try {
      await pecas.excluir(_peca);
      favoritos.esquecer(_peca);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Peça excluída.')));
      Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Não deu pra excluir. Tente de novo.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    // ações só pra peças salvas no banco
    final acoes = _peca.id == null ? null : _Acoes(onEditar: _editar, onExcluir: _excluir);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final telaEstreita = constraints.maxWidth < 600;
            return telaEstreita
                ? _LayoutRetrato(peca: _peca, acoes: acoes)
                : _LayoutPaisagem(peca: _peca, acoes: acoes);
          },
        ),
      ),
    );
  }
}

// editar / excluir
class _Acoes {
  final VoidCallback onEditar;
  final VoidCallback onExcluir;
  const _Acoes({required this.onEditar, required this.onExcluir});
}

// Celular: cabeçalho, conteúdo e rodapé empilhados numa Column.
class _LayoutRetrato extends StatelessWidget {
  final Peca peca;
  final _Acoes? acoes;
  const _LayoutRetrato({required this.peca, this.acoes});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _Cabecalho(peca: peca, altura: 280, acoes: acoes),
        Expanded(child: SingleChildScrollView(child: _Conteudo(peca: peca))),
        _Rodape(peca: peca),
      ],
    );
  }
}

// Tablet/web: foto de um lado, conteúdo+rodapé do outro.
class _LayoutPaisagem extends StatelessWidget {
  final Peca peca;
  final _Acoes? acoes;
  const _LayoutPaisagem({required this.peca, this.acoes});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _Cabecalho(peca: peca, altura: double.infinity, acoes: acoes)),
        Expanded(
          child: Column(
            children: [
              Expanded(child: SingleChildScrollView(child: _Conteudo(peca: peca))),
              _Rodape(peca: peca),
            ],
          ),
        ),
      ],
    );
  }
}

/// ---------------- Seção 1: Cabeçalho ----------------
class _Cabecalho extends StatelessWidget {
  final Peca peca;
  final double altura;
  final _Acoes? acoes;
  const _Cabecalho({required this.peca, required this.altura, this.acoes});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: altura,
      width: double.infinity,
      child: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              color: AppColors.bege,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
            ),
            child: const Center(child: Icon(Icons.checkroom, size: 64, color: AppColors.bordo)),
          ),
          Positioned(
            top: 16,
            left: 16,
            child: _botaoCirculo(Icons.arrow_back, AppColors.texto, () => Navigator.pop(context)),
          ),
          Positioned(
            top: 16,
            right: 16,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (acoes != null) ...[
                  _botaoCirculo(Icons.edit_outlined, AppColors.texto, acoes!.onEditar),
                  const SizedBox(width: 8),
                  _botaoCirculo(Icons.delete_outline, AppColors.descTxt, acoes!.onExcluir),
                  const SizedBox(width: 8),
                ],
                _BotaoFavoritoTopo(peca: peca),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _botaoCirculo(IconData icon, Color cor, VoidCallback onTap) {
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
        child: Icon(icon, size: 18, color: cor),
      ),
    );
  }
}

/// ---------------- Seção 2: Conteúdo ----------------
class _Conteudo extends StatelessWidget {
  final Peca peca;
  const _Conteudo({required this.peca});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(peca.categoria, style: const TextStyle(fontSize: 13, color: AppColors.muted2)),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: AppColors.condBg, borderRadius: BorderRadius.circular(10)),
                child: Text(peca.condicao, style: const TextStyle(fontSize: 12, color: AppColors.condTxt)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(peca.nome, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: AppColors.texto)),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (peca.precoOriginal != null) ...[
                Text(
                  'R\$ ${peca.precoOriginal!.toStringAsFixed(0)}',
                  style: const TextStyle(fontSize: 15, color: AppColors.muted2, decoration: TextDecoration.lineThrough),
                ),
                const SizedBox(width: 8),
              ],
              Text(
                'R\$ ${peca.preco.toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: AppColors.texto),
              ),
              if (peca.percentualDesconto != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: AppColors.descBg, borderRadius: BorderRadius.circular(10)),
                  child: Text('-${peca.percentualDesconto}%', style: const TextStyle(fontSize: 12, color: AppColors.descTxt)),
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),
          const Text('Tamanho', style: TextStyle(fontSize: 13, color: AppColors.muted2)),
          const SizedBox(height: 8),
          Row(
            children: ['P', 'M', 'G'].map((t) {
              final selecionado = t == peca.tamanho;
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: selecionado ? AppColors.terracota : Colors.transparent,
                    shape: BoxShape.circle,
                    border: Border.all(color: selecionado ? Colors.transparent : AppColors.bege),
                  ),
                  alignment: Alignment.center,
                  child: Text(t, style: TextStyle(color: selecionado ? Colors.white : const Color(0xFF7A6B5C))),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Icon(Icons.sell_outlined, size: 18, color: AppColors.muted),
              const SizedBox(width: 8),
              Text('${peca.categoria} · Tam. ${peca.tamanho}', style: const TextStyle(fontSize: 14, color: AppColors.texto)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.autorenew, size: 18, color: AppColors.muted),
              const SizedBox(width: 8),
              Text('Moda circular · ${peca.condicao.toLowerCase()}', style: const TextStyle(fontSize: 14, color: AppColors.texto)),
            ],
          ),
        ],
      ),
    );
  }
}

/// ---------------- Seção 3: Rodapé ----------------
class _Rodape extends StatelessWidget {
  final Peca peca;
  const _Rodape({required this.peca});

  @override
  Widget build(BuildContext context) {
    if (peca.status == 'vendida') {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.linha)),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: AppColors.soldBg, borderRadius: BorderRadius.circular(26)),
          child: const Text('Essa já voou!', style: TextStyle(color: AppColors.soldTxt, fontWeight: FontWeight.w600)),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.linha)),
      ),
      child: Row(
        children: [
          _BotaoFavoritoRodape(peca: peca),
          const SizedBox(width: 10),
          Expanded(
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.bordo,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
              ),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => FaleComVendedoraScreen(peca: peca)),
              ),
              child: const Text('Falar com a vendedora', overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
      ),
    );
  }
}

/// ---------------- Favorito (estado compartilhado) ----------------
// topo
class _BotaoFavoritoTopo extends StatelessWidget {
  final Peca peca;
  const _BotaoFavoritoTopo({required this.peca});

  @override
  Widget build(BuildContext context) {
    final favorita = context.watch<FavoritosStore>().isFavorita(peca);
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: () => context.read<FavoritosStore>().alternar(peca),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
        child: Icon(favorita ? Icons.favorite : Icons.favorite_border, size: 18, color: AppColors.terracota),
      ),
    );
  }
}

// rodapé
class _BotaoFavoritoRodape extends StatelessWidget {
  final Peca peca;
  const _BotaoFavoritoRodape({required this.peca});

  @override
  Widget build(BuildContext context) {
    return Consumer<FavoritosStore>(
      builder: (context, store, _) {
        final favorita = store.isFavorita(peca);
        return InkWell(
          customBorder: const CircleBorder(),
          onTap: () => store.alternar(peca),
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: favorita ? AppColors.terracota : Colors.transparent,
              border: Border.all(color: favorita ? AppColors.terracota : AppColors.bege),
            ),
            child: Icon(favorita ? Icons.favorite : Icons.favorite_border, color: favorita ? Colors.white : AppColors.bordo),
          ),
        );
      },
    );
  }
}
RENDADA_EOF
echo 'OK: lib/screens/detalhe_peca_screen.dart'

mkdir -p "$(dirname "test/widget_test.dart")"
cat > "test/widget_test.dart" << 'RENDADA_EOF'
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
RENDADA_EOF
echo 'OK: test/widget_test.dart'

flutter pub get || echo 'Rode flutter pub get manualmente.'
echo 'PRONTO: 10 arquivos escritos, sqflite adicionado.'
