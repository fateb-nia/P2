import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../services/api_service.dart';
import 'livro_detalhes_screen.dart';

class AcervoScreen extends StatefulWidget {
  final String empresa;
  final String perfilLogado;

  const AcervoScreen({
    super.key,
    required this.empresa,
    required this.perfilLogado,
  });

  @override
  State<AcervoScreen> createState() => _AcervoScreenState();
}

class _AcervoScreenState extends State<AcervoScreen> {
  List _todosLivros = [];
  List _categoriasCadastradas = [];
  List _autoresCadastrados = [];
  List _editorasCadastradas = [];
  bool _carregando = true;
  String _busca = '';
  String _filtroCategoria = 'Todos';
  bool _apenasDisponiveis = false;

  bool get _podeGerenciarAcervo =>
      widget.perfilLogado == 'Admin' ||
      widget.perfilLogado == 'Gestor' ||
      widget.perfilLogado == 'Operador';

  @override
  void initState() {
    super.initState();
    _carregarDados();
  }

  Future<void> _carregarDados() async {
    setState(() => _carregando = true);
    try {
      final livros = await ApiService.listarLivros(empresa: widget.empresa);
      final cats = await ApiService.listarAuxiliar(empresa: widget.empresa, tipo: 'categoria');
      final auts = await ApiService.listarAuxiliar(empresa: widget.empresa, tipo: 'autor');
      final eds = await ApiService.listarAuxiliar(empresa: widget.empresa, tipo: 'editora');

      if (mounted) {
        setState(() {
          _todosLivros = livros is List ? livros : [];
          _categoriasCadastradas = cats is List ? cats.map((e) => e['nome'].toString()).toList() : [];
          _autoresCadastrados = auts is List ? auts.map((e) => e['nome'].toString()).toList() : [];
          _editorasCadastradas = eds is List ? eds.map((e) => e['nome'].toString()).toList() : [];
          _carregando = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _carregando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao carregar acervo: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  int _contarDisponiveis(Map livro) {
    final List ex = (livro['exemplares'] as List?) ?? [];
    return ex.where((e) => e['status'] == 'Disponivel').length;
  }

  List get _livrosFiltrados {
    return _todosLivros.where((l) {
      final titulo = (l['titulo'] ?? '').toString().toLowerCase();
      final autor = (l['autor'] ?? '').toString().toLowerCase();
      final isbn = (l['isbn'] ?? '').toString().toLowerCase();
      final categoria = (l['categoria'] ?? '').toString();

      final bateCat = _filtroCategoria == 'Todos' || categoria == _filtroCategoria;
      final bateDisp = !_apenasDisponiveis || _contarDisponiveis(l as Map) > 0;
      final termo = _busca.trim().toLowerCase();
      final bateBusca = termo.isEmpty ||
          titulo.contains(termo) ||
          autor.contains(termo) ||
          isbn.contains(termo);

      return bateCat && bateDisp && bateBusca;
    }).toList();
  }

  Widget _campoSelecaoPadronizada({
    required String label,
    required IconData icone,
    required List opcoes,
    required String valorAtual,
    required Function(String) onSelecionado,
    bool obrigatorio = true,
  }) {
    return Autocomplete<String>(
      initialValue: TextEditingValue(text: valorAtual),
      optionsBuilder: (TextEditingValue textEditingValue) {
        final termo = textEditingValue.text.trim().toLowerCase();
        if (termo.isEmpty) {
          return opcoes.map((e) => e.toString());
        }
        return opcoes
            .map((e) => e.toString())
            .where((opt) => opt.toLowerCase().contains(termo));
      },
      onSelected: (String selection) => onSelecionado(selection),
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
        return TextFormField(
          controller: controller,
          focusNode: focusNode,
          decoration: InputDecoration(
            labelText: label,
            hintText: 'Pesquise e selecione...',
            prefixIcon: Icon(icone),
            suffixIcon: const Icon(Icons.arrow_drop_down),
          ),
          onChanged: (val) => onSelecionado(val),
          validator: (val) {
            final texto = (val ?? '').trim();
            if (obrigatorio && texto.isEmpty) {
              return 'Selecione uma opção cadastrada';
            }
            if (texto.isNotEmpty && !opcoes.contains(texto)) {
              return 'Selecione um item válido da lista';
            }
            return null;
          },
        );
      },
    );
  }

  void _abrirModalNovoLivro() {
    final formKey = GlobalKey<FormState>();
    final tituloCtrl = TextEditingController();
    final isbnCtrl = TextEditingController();
    final anoCtrl = TextEditingController();
    final tomboCtrl = TextEditingController();
    final sinopseCtrl = TextEditingController();

    String autorSelecionado = '';
    String categoriaSelecionada = '';
    String editoraSelecionada = '';
    int qtdExemplares = 1;
    bool salvando = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Cadastrar Novo Livro no Acervo',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: tituloCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Título da Obra *',
                          prefixIcon: Icon(Icons.book_outlined),
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Informe o título' : null,
                      ),
                      const SizedBox(height: 12),
                      _campoSelecaoPadronizada(
                        label: 'Autor (pesquisar cadastro) *',
                        icone: Icons.person_outline,
                        opcoes: _autoresCadastrados,
                        valorAtual: autorSelecionado,
                        onSelecionado: (val) => autorSelecionado = val,
                        obrigatorio: true,
                      ),
                      const SizedBox(height: 12),
                      _campoSelecaoPadronizada(
                        label: 'Categoria (pesquisar cadastro) *',
                        icone: Icons.category_outlined,
                        opcoes: _categoriasCadastradas,
                        valorAtual: categoriaSelecionada,
                        onSelecionado: (val) => categoriaSelecionada = val,
                        obrigatorio: true,
                      ),
                      const SizedBox(height: 12),
                      _campoSelecaoPadronizada(
                        label: 'Editora (pesquisar cadastro)',
                        icone: Icons.apartment_outlined,
                        opcoes: _editorasCadastradas,
                        valorAtual: editoraSelecionada,
                        onSelecionado: (val) => editoraSelecionada = val,
                        obrigatorio: false,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: isbnCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'ISBN',
                                prefixIcon: Icon(Icons.qr_code_2),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: anoCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'Ano'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: tomboCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Código do Tombo / Patrimônio *',
                          hintText: 'Ex: PAT-010',
                          prefixIcon: Icon(Icons.qr_code),
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Informe o código do tombo' : null,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(Icons.library_books_outlined, color: AppTheme.primaryColor),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Quantidade de exemplares:',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          IconButton(
                            onPressed: qtdExemplares > 1
                                ? () => setModalState(() => qtdExemplares--)
                                : null,
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          Text(
                            '$qtdExemplares',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          IconButton(
                            onPressed: qtdExemplares < 20
                                ? () => setModalState(() => qtdExemplares++)
                                : null,
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: sinopseCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(labelText: 'Sinopse / Resumo'),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        onPressed: salvando
                            ? null
                            : () async {
                                if (!formKey.currentState!.validate()) return;
                                setModalState(() => salvando = true);
                                try {
                                  await ApiService.cadastrarLivro(
                                    empresa: widget.empresa,
                                    titulo: tituloCtrl.text,
                                    autor: autorSelecionado,
                                    isbn: isbnCtrl.text,
                                    editora: editoraSelecionada,
                                    ano: anoCtrl.text,
                                    categoria: categoriaSelecionada,
                                    sinopse: sinopseCtrl.text,
                                    tomboInicial: tomboCtrl.text,
                                    quantidadeExemplares: qtdExemplares,
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  await _carregarDados();
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Livro adicionado ao acervo!'),
                                        backgroundColor: Colors.green,
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  setModalState(() => salvando = false);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(e.toString().replaceAll('Exception: ', '')),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                  }
                                }
                              },
                        child: salvando
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                            : const Text('SALVAR LIVRO'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final lista = _livrosFiltrados;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Acervo da Biblioteca'),
      ),
      floatingActionButton: _podeGerenciarAcervo
          ? FloatingActionButton.extended(
              onPressed: _abrirModalNovoLivro,
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Novo Livro'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Buscar por título, autor ou ISBN...',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (val) => setState(() => _busca = val),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('Apenas Disponíveis'),
                  selected: _apenasDisponiveis,
                  selectedColor: Colors.green.shade100,
                  onSelected: (val) => setState(() => _apenasDisponiveis = val),
                ),
                const SizedBox(width: 8),
                ...['Todos', ..._categoriasCadastradas].map((cat) {
                  final selecionado = _filtroCategoria == cat;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(cat.toString()),
                      selected: selecionado,
                      onSelected: (_) => setState(() => _filtroCategoria = cat.toString()),
                    ),
                  );
                }),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: _carregando
                ? const Center(child: CircularProgressIndicator())
                : lista.isEmpty
                    ? const Center(child: Text('Nenhum livro encontrado no acervo.'))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 80),
                        itemCount: lista.length,
                        itemBuilder: (context, index) {
                          final livro = lista[index] as Map;
                          final List exemplares = (livro['exemplares'] as List?) ?? [];
                          final disponiveis = _contarDisponiveis(livro);

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              leading: Container(
                                width: 44,
                                height: 58,
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryColor.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.menu_book, color: AppTheme.primaryColor),
                              ),
                              title: Text(
                                livro['titulo'] ?? '',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 2),
                                  Text('${livro['autor'] ?? ''} • ${livro['categoria'] ?? ''}'),
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: disponiveis > 0
                                          ? Colors.green.shade50
                                          : Colors.red.shade50,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: disponiveis > 0
                                            ? Colors.green.shade300
                                            : Colors.red.shade300,
                                      ),
                                    ),
                                    child: Text(
                                      disponiveis > 0
                                          ? '$disponiveis de ${exemplares.length} disponíveis'
                                          : 'Indisponível (0 de ${exemplares.length})',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                        color: disponiveis > 0
                                            ? Colors.green.shade800
                                            : Colors.red.shade700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => LivroDetalhesScreen(
                                      livro: livro,
                                      empresa: widget.empresa,
                                      perfilLogado: widget.perfilLogado,
                                    ),
                                  ),
                                );
                                _carregarDados();
                              },
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}