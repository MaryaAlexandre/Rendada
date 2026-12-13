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
