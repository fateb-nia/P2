import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/validators.dart';
import '../services/api_service.dart';
import 'circulacao_screen.dart';
import 'livro_detalhes_screen.dart';

class AcervoScreen extends StatefulWidget {
  final Map usuarioLogado;

  const AcervoScreen({
    super.key,
    required this.usuarioLogado,
  });

  @override
  State<AcervoScreen> createState() => _AcervoScreenState();
}

class _AcervoScreenState extends State<AcervoScreen> {
  List _todosLivros = [];
  List<String> _categoriasCadastradas = [];
  List _autoresCadastrados = [];
  List<String> _editorasCadastradas = [];
  bool _carregando = true;
  String _busca = '';
  String _filtroCategoria = 'Todos';
  bool _apenasDisponiveis = false;

  String get _empresa => (widget.usuarioLogado['empresa'] ?? '').toString();
  String get _perfilLogado => (widget.usuarioLogado['perfil'] ?? 'Usuario').toString();

  bool get _podeGerenciarAcervo =>
      _perfilLogado == 'Admin' ||
      _perfilLogado == 'Gestor' ||
      _perfilLogado == 'Operador';

  bool get _podeEditarObra =>
      _perfilLogado == 'Admin' || _perfilLogado == 'Gestor';

  @override
  void initState() {
    super.initState();
    _carregarDados();
  }

  Future<void> _carregarDados() async {
    setState(() => _carregando = true);
    try {
      final livros = await ApiService.listarLivros(empresa: _empresa);
      final cats = await ApiService.listarAuxiliar(empresa: _empresa, tipo: 'categoria');
      final auts = await ApiService.listarAuxiliar(empresa: _empresa, tipo: 'autor');
      final eds = await ApiService.listarAuxiliar(empresa: _empresa, tipo: 'editora');

      if (mounted) {
        setState(() {
          _todosLivros = livros is List ? livros : [];
          _categoriasCadastradas =
              cats is List ? cats.map((e) => e['nome'].toString()).toList() : [];
          _autoresCadastrados = auts is List ? List.from(auts) : [];
          _editorasCadastradas =
              eds is List ? eds.map((e) => e['nome'].toString()).toList() : [];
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
      final autores = ((l['autores'] as List?) ?? []).join(', ').toLowerCase();
      final isbn = (l['isbn'] ?? '').toString().toLowerCase();
      final categorias = ((l['categorias'] as List?) ?? []).map((e) => e.toString()).toList();

      final bateCat = _filtroCategoria == 'Todos' || categorias.contains(_filtroCategoria);
      final bateDisp = !_apenasDisponiveis || _contarDisponiveis(l as Map) > 0;
      final termo = _busca.trim().toLowerCase();
      final bateBusca = termo.isEmpty ||
          titulo.contains(termo) ||
          autores.contains(termo) ||
          isbn.contains(termo);

      return bateCat && bateDisp && bateBusca;
    }).toList();
  }

  Widget _capaWidget(String? capaPath, {double largura = 46, double altura = 64}) {
    if (capaPath != null && capaPath.isNotEmpty && File(capaPath).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(
          File(capaPath),
          width: largura,
          height: altura,
          fit: BoxFit.cover,
        ),
      );
    }
    return Container(
      width: largura,
      height: altura,
      decoration: BoxDecoration(
        color: AppTheme.primaryColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Icon(Icons.menu_book, color: AppTheme.primaryColor),
    );
  }

  // ===========================================================================
  // MENU RÁPIDO AO CLICAR NO LIVRO DO ACERVO (DETALHES / EDITAR / EMPRESTAR)
  // ===========================================================================

  void _abrirMenuOpcoesLivro(Map livro) {
    final disponiveis = _contarDisponiveis(livro);

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _capaWidget(livro['capaPath']?.toString(), largura: 42, altura: 58),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            livro['titulo'] ?? '',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            disponiveis > 0
                                ? '$disponiveis exemplar(es) disponível(is)'
                                : 'Sem exemplares disponíveis no momento',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: disponiveis > 0 ? Colors.green.shade700 : Colors.red.shade700,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 22),

                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFE8EEF5),
                    child: Icon(Icons.visibility_outlined, color: AppTheme.primaryColor),
                  ),
                  title: const Text('Ver Detalhes', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Ficha completa, sinopse e lista de exemplares'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => LivroDetalhesScreen(
                          livro: livro,
                          empresa: _empresa,
                          perfilLogado: _perfilLogado,
                        ),
                      ),
                    );
                    _carregarDados();
                  },
                ),

                if (_podeEditarObra)
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.amber.shade100,
                      child: Icon(Icons.edit_outlined, color: Colors.amber.shade900),
                    ),
                    title: const Text('Editar Obra', style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text('Alterar título, autores, categorias, capa ou localização'),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => LivroDetalhesScreen(
                            livro: livro,
                            empresa: _empresa,
                            perfilLogado: _perfilLogado,
                            abrirEdicaoInicial: true,
                          ),
                        ),
                      );
                      _carregarDados();
                    },
                  ),

                ListTile(
                  enabled: disponiveis > 0,
                  leading: CircleAvatar(
                    backgroundColor: disponiveis > 0 ? Colors.green.shade100 : Colors.grey.shade200,
                    child: Icon(
                      Icons.swap_horiz,
                      color: disponiveis > 0 ? Colors.green.shade800 : Colors.grey,
                    ),
                  ),
                  title: Text(
                    _podeGerenciarAcervo ? 'Emprestar Livro' : 'Solicitar Empréstimo',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    disponiveis > 0
                        ? (_podeGerenciarAcervo
                            ? 'Registrar retirada rápida para um leitor'
                            : 'Enviar pedido de empréstimo desta obra')
                        : 'Indisponível para empréstimo no momento',
                  ),
                  onTap: disponiveis > 0
                      ? () async {
                          Navigator.pop(ctx);
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => CirculacaoScreen(
                                usuarioLogado: widget.usuarioLogado,
                                livroPreSelecionado: livro,
                              ),
                            ),
                          );
                          _carregarDados();
                        }
                      : null,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _abrirModalNovoLivro() {
    final formKey = GlobalKey<FormState>();
    final tituloCtrl = TextEditingController();
    final isbnCtrl = TextEditingController();
    final anoCtrl = TextEditingController();
    final nacionalidadeCtrl = TextEditingController();
    final localizacaoCtrl = TextEditingController();
    final tomboCtrl = TextEditingController();
    final sinopseCtrl = TextEditingController();

    TextEditingController? autorInputCtrl;
    TextEditingController? categoriaInputCtrl;

    final List<String> autoresSelecionados = [];
    final List<String> categoriasSelecionadas = [];
    String editoraSelecionada = '';
    String? capaSelecionadaPath;
    int qtdExemplares = 1;
    bool salvando = false;
    bool tentouSalvar = false;
    String? mensagemErroModal;

    final nomesAutores = _autoresCadastrados.map((a) => a['nome'].toString()).toList();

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

                      Row(
                        children: [
                          _capaWidget(capaSelecionadaPath, largura: 64, altura: 88),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () async {
                                    final picker = ImagePicker();
                                    final arquivo = await picker.pickImage(
                                      source: ImageSource.gallery,
                                      imageQuality: 80,
                                    );
                                    if (arquivo != null) {
                                      setModalState(() => capaSelecionadaPath = arquivo.path);
                                    }
                                  },
                                  icon: const Icon(Icons.photo_library_outlined),
                                  label: Text(capaSelecionadaPath == null
                                      ? 'Selecionar Foto da Capa'
                                      : 'Trocar Foto da Capa'),
                                ),
                                if (capaSelecionadaPath != null)
                                  TextButton(
                                    onPressed: () =>
                                        setModalState(() => capaSelecionadaPath = null),
                                    child: const Text('Remover foto',
                                        style: TextStyle(color: Colors.red, fontSize: 12)),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      TextFormField(
                        controller: tituloCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Título da Obra *',
                          prefixIcon: Icon(Icons.book_outlined),
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Informe o título da obra' : null,
                      ),
                      const SizedBox(height: 12),

                      Autocomplete<String>(
                        optionsBuilder: (val) {
                          final t = val.text.trim().toLowerCase();
                          return nomesAutores.where((n) =>
                              !autoresSelecionados.contains(n) &&
                              (t.isEmpty || n.toLowerCase().contains(t)));
                        },
                        onSelected: (autor) {
                          setModalState(() {
                            if (!autoresSelecionados.contains(autor)) {
                              autoresSelecionados.add(autor);
                              if (nacionalidadeCtrl.text.trim().isEmpty) {
                                final reg = _autoresCadastrados.firstWhere(
                                  (a) => a['nome'] == autor,
                                  orElse: () => {},
                                );
                                final nac = (reg['nacionalidade'] ?? '').toString();
                                if (nac.isNotEmpty) {
                                  nacionalidadeCtrl.text = nac;
                                }
                              }
                            }
                            autorInputCtrl?.clear();
                            mensagemErroModal = null;
                          });
                          if (tentouSalvar) {
                            formKey.currentState?.validate();
                          }
                        },
                        fieldViewBuilder: (context, controller, focusNode, _) {
                          autorInputCtrl = controller;
                          return TextFormField(
                            controller: controller,
                            focusNode: focusNode,
                            decoration: const InputDecoration(
                              labelText: 'Adicionar Autor(es) *',
                              hintText: 'Pesquise e selecione na lista...',
                              prefixIcon: Icon(Icons.person_add_alt_1_outlined),
                            ),
                            validator: (_) => autoresSelecionados.isEmpty
                                ? 'Selecione pelo menos um autor cadastrado'
                                : null,
                          );
                        },
                      ),
                      if (autoresSelecionados.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: autoresSelecionados.map((a) {
                            return Chip(
                              label: Text(a, style: const TextStyle(fontSize: 12)),
                              onDeleted: () {
                                setModalState(() => autoresSelecionados.remove(a));
                                if (tentouSalvar) {
                                  formKey.currentState?.validate();
                                }
                              },
                            );
                          }).toList(),
                        ),
                      ],
                      const SizedBox(height: 12),

                      Autocomplete<String>(
                        optionsBuilder: (val) {
                          final t = val.text.trim().toLowerCase();
                          return _categoriasCadastradas.where((c) =>
                              !categoriasSelecionadas.contains(c) &&
                              (t.isEmpty || c.toLowerCase().contains(t)));
                        },
                        onSelected: (cat) {
                          setModalState(() {
                            if (!categoriasSelecionadas.contains(cat)) {
                              categoriasSelecionadas.add(cat);
                            }
                            categoriaInputCtrl?.clear();
                            mensagemErroModal = null;
                          });
                          if (tentouSalvar) {
                            formKey.currentState?.validate();
                          }
                        },
                        fieldViewBuilder: (context, controller, focusNode, _) {
                          categoriaInputCtrl = controller;
                          return TextFormField(
                            controller: controller,
                            focusNode: focusNode,
                            decoration: const InputDecoration(
                              labelText: 'Adicionar Categoria(s) *',
                              hintText: 'A 1ª selecionada será a Principal',
                              prefixIcon: Icon(Icons.category_outlined),
                            ),
                            validator: (_) => categoriasSelecionadas.isEmpty
                                ? 'Selecione pelo menos uma categoria cadastrada'
                                : null,
                          );
                        },
                      ),
                      if (categoriasSelecionadas.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: categoriasSelecionadas.asMap().entries.map((entry) {
                            final idx = entry.key;
                            final cat = entry.value;
                            final isPrincipal = idx == 0;
                            return Chip(
                              backgroundColor: isPrincipal ? Colors.amber.shade100 : null,
                              label: Text(
                                isPrincipal ? '$cat (Principal)' : cat,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isPrincipal ? FontWeight.bold : FontWeight.normal,
                                ),
                              ),
                              onDeleted: () {
                                setModalState(() => categoriasSelecionadas.remove(cat));
                                if (tentouSalvar) {
                                  formKey.currentState?.validate();
                                }
                              },
                            );
                          }).toList(),
                        ),
                      ],
                      const SizedBox(height: 12),

                      Autocomplete<String>(
                        optionsBuilder: (val) {
                          final t = val.text.trim().toLowerCase();
                          return _editorasCadastradas
                              .where((e) => t.isEmpty || e.toLowerCase().contains(t));
                        },
                        onSelected: (ed) {
                          setModalState(() {
                            editoraSelecionada = ed;
                            mensagemErroModal = null;
                          });
                          if (tentouSalvar) {
                            formKey.currentState?.validate();
                          }
                        },
                        fieldViewBuilder: (context, controller, focusNode, _) {
                          return TextFormField(
                            controller: controller,
                            focusNode: focusNode,
                            onChanged: (v) => editoraSelecionada = v,
                            decoration: const InputDecoration(
                              labelText: 'Editora *',
                              hintText: 'Pesquise e selecione na lista...',
                              prefixIcon: Icon(Icons.apartment_outlined),
                            ),
                            validator: (val) {
                              final texto = (val ?? '').trim();
                              if (texto.isEmpty) {
                                return 'Selecione uma editora cadastrada';
                              }
                              if (!_editorasCadastradas.contains(texto)) {
                                return 'Selecione uma editora válida da lista';
                              }
                              return null;
                            },
                          );
                        },
                      ),
                      const SizedBox(height: 12),

                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: isbnCtrl,
                              keyboardType: TextInputType.text,
                              decoration: const InputDecoration(
                                labelText: 'ISBN (opcional, 10 ou 13 díg.)',
                                prefixIcon: Icon(Icons.qr_code_2),
                              ),
                              validator: Validators.validarIsbn,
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
                        controller: nacionalidadeCtrl,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'País / Nacionalidade da Obra',
                          hintText: 'Ex: Brasil, Estados Unidos',
                          prefixIcon: Icon(Icons.public),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: localizacaoCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Localização na Biblioteca / Obs',
                          hintText: 'Ex: Corredor 2, Coluna 3, Prateleira 5',
                          prefixIcon: Icon(Icons.place_outlined),
                        ),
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
                      const SizedBox(height: 10),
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

                      if (mensagemErroModal != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.red.shade300),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.error_outline, color: Colors.red.shade700, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  mensagemErroModal!,
                                  style: TextStyle(
                                    color: Colors.red.shade900,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),

                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red.shade600,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: salvando ? null : () => Navigator.pop(ctx),
                              child: const Text('CANCELAR'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: salvando
                                  ? null
                                  : () async {
                                      setModalState(() {
                                        tentouSalvar = true;
                                        mensagemErroModal = null;
                                      });

                                      if (!formKey.currentState!.validate()) {
                                        setModalState(() {
                                          mensagemErroModal =
                                              'Preencha todos os campos obrigatórios destacados em vermelho.';
                                        });
                                        return;
                                      }

                                      setModalState(() => salvando = true);
                                      try {
                                        await ApiService.cadastrarLivro(
                                          empresa: _empresa,
                                          titulo: tituloCtrl.text,
                                          autores: autoresSelecionados,
                                          isbn: isbnCtrl.text,
                                          editora: editoraSelecionada,
                                          ano: anoCtrl.text,
                                          nacionalidade: nacionalidadeCtrl.text,
                                          categorias: categoriasSelecionadas,
                                          localizacao: localizacaoCtrl.text,
                                          capaPath: capaSelecionadaPath,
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
                                        setModalState(() {
                                          salvando = false;
                                          mensagemErroModal =
                                              e.toString().replaceAll('Exception: ', '');
                                        });
                                      }
                                    },
                              child: salvando
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                    )
                                  : const Text('SALVAR'),
                            ),
                          ),
                        ],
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
                      label: Text(cat),
                      selected: selecionado,
                      onSelected: (_) => setState(() => _filtroCategoria = cat),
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
                          final autoresTexto = ((livro['autores'] as List?) ?? []).join(', ');
                          final cats = (livro['categorias'] as List?) ?? [];
                          final catPrincipal = cats.isNotEmpty ? cats.first.toString() : '';

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              leading: _capaWidget(livro['capaPath']?.toString()),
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
                                  Text('$autoresTexto • $catPrincipal'),
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
                                          ? '$disponiveis de ${exemplares.length} disponível(is)'
                                          : 'Indisponível (0/${exemplares.length})',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: disponiveis > 0
                                            ? Colors.green.shade800
                                            : Colors.red.shade800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              trailing: const Icon(Icons.more_vert),
                              onTap: () => _abrirMenuOpcoesLivro(livro),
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