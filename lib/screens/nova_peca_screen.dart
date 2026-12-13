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
