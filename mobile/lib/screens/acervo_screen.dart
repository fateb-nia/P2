import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/validators.dart';
import '../services/api_service.dart';
import 'circulacao_screen.dart';
import 'livro_detalhes_screen.dart';
import 'reservas_screen.dart';

class AcervoScreen extends StatefulWidget {
  final Map usuarioLogado;

  const AcervoScreen({
    super.key,
    required this.usuarioLogado,
  });

  @override
  State createState() => _AcervoScreenState();
}

class _AcervoScreenState extends State {
  List _todosLivros = [];
  List _categoriasCadastradas = [];
  List _autoresCadastrados = [];
  List _editorasCadastradas = [];
  bool _carregando = true;
  String _busca = '';
  String _filtroCategoria = 'Todos';
  bool _apenasDisponiveis = false;

  AcervoScreen get _widget => widget as AcervoScreen;

  String get _empresa => (_widget.usuarioLogado['empresa'] ?? '').toString();
  String get _perfilLogado =>
      (_widget.usuarioLogado['perfil'] ?? 'Usuario').toString();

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

  Future _carregarDados() async {
    setState(() => _carregando = true);
    try {
      final livros = await ApiService.listarLivros(empresa: _empresa);
      final cats = await ApiService.listarAuxiliar(
          empresa: _empresa, tipo: 'categoria');
      final auts =
          await ApiService.listarAuxiliar(empresa: _empresa, tipo: 'autor');
      final eds =
          await ApiService.listarAuxiliar(empresa: _empresa, tipo: 'editora');

      if (mounted) {
        setState(() {
          _todosLivros = livros;
          _categoriasCadastradas =
              cats.map((e) => e['nome'].toString()).toList();
          _autoresCadastrados = List.from(auts);
          _editorasCadastradas =
              eds.map((e) => e['nome'].toString()).toList();
          _carregando = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _carregando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Erro ao carregar acervo: $e'),
              backgroundColor: Colors.red),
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
      final categorias = ((l['categorias'] as List?) ?? [])
          .map((e) => e.toString())
          .toList();

      final bateCat =
          _filtroCategoria == 'Todos' || categorias.contains(_filtroCategoria);
      final bateDisp = !_apenasDisponiveis || _contarDisponiveis(l as Map) > 0;
      final termo = _busca.trim().toLowerCase();
      final bateBusca = termo.isEmpty ||
          titulo.contains(termo) ||
          autores.contains(termo) ||
          isbn.contains(termo);

      return bateCat && bateDisp && bateBusca;
    }).toList();
  }

  Widget _capaWidget(String? capaPath,
      {double largura = 46, double altura = 64}) {
    if (capaPath != null && capaPath.isNotEmpty) {
      if (capaPath.startsWith('http://') || capaPath.startsWith('https://')) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.network(
            capaPath,
            width: largura,
            height: altura,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _capaFallback(largura, altura),
          ),
        );
      }
      if (!kIsWeb && File(capaPath).existsSync()) {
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
    }
    return _capaFallback(largura, altura);
  }

  Widget _capaFallback(double largura, double altura) {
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

  // Item 1: Janelinha de confirmação SIM ou NÃO para entrar na lista de reserva
  Future _confirmarEntradaListaReserva(Map livro) async {
    final confirmar = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.bookmark_add_outlined, color: AppTheme.primaryColor),
            SizedBox(width: 8),
            Expanded(child: Text('Confirmar Reserva')),
          ],
        ),
        content: Text(
          'Deseja realmente entrar na lista de reserva do livro "${livro['titulo']}"?\n\nAssim que um exemplar voltar ao acervo, você receberá uma notificação e terá 2 dias para retirá-lo.',
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('NÃO'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(100, 42)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('SIM'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    try {
      await ApiService.entrarListaReserva(
        empresa: _empresa,
        usuario: _widget.usuarioLogado,
        livroId: livro['id'] as int,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Reserva confirmada! Acompanhe sua posição no menu Lista de Reserva.'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ReservasScreen(
            usuarioLogado: _widget.usuarioLogado,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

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
                    _capaWidget(livro['capaPath']?.toString(),
                        largura: 42, altura: 58),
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
                              color: disponiveis > 0
                                  ? Colors.green.shade700
                                  : Colors.red.shade700,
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
                    child: Icon(Icons.visibility_outlined,
                        color: AppTheme.primaryColor),
                  ),
                  title: const Text('Ver Detalhes',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text(
                      'Ficha completa, sinopse e lista de exemplares'),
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
                      child: Icon(Icons.edit_outlined,
                          color: Colors.amber.shade900),
                    ),
                    title: const Text('Editar Obra',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text(
                        'Alterar título, autores, categorias, capa ou localização'),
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
                if (disponiveis > 0)
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.green.shade100,
                      child: Icon(
                        Icons.swap_horiz,
                        color: Colors.green.shade800,
                      ),
                    ),
                    title: Text(
                      _podeGerenciarAcervo
                          ? 'Emprestar Livro'
                          : 'Solicitar Empréstimo',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      _podeGerenciarAcervo
                          ? 'Registrar retirada rápida para um leitor'
                          : 'Enviar pedido de empréstimo desta obra',
                    ),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CirculacaoScreen(
                            usuarioLogado: _widget.usuarioLogado,
                            livroPreSelecionado: livro,
                          ),
                        ),
                      );
                      _carregarDados();
                    },
                  )
                else if (_podeGerenciarAcervo)
                  // Item 2: Operador/Gestor/Admin vê "Visualizar Lista de Reserva"
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.orange.shade100,
                      child: Icon(
                        Icons.list_alt,
                        color: Colors.orange.shade900,
                      ),
                    ),
                    title: const Text(
                      'Visualizar Lista de Reserva',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Ver fila de espera deste livro e registrar nova reserva',
                    ),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ReservasScreen(
                            usuarioLogado: _widget.usuarioLogado,
                            livroFiltroInicial: livro,
                          ),
                        ),
                      );
                      _carregarDados();
                    },
                  )
                else
                  // Item 1: Usuário comum vê "Entrar na Lista de Reserva" com confirmação SIM/NÃO
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.orange.shade100,
                      child: Icon(
                        Icons.bookmark_add_outlined,
                        color: Colors.orange.shade900,
                      ),
                    ),
                    title: const Text(
                      'Entrar na Lista de Reserva',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Receba um aviso com prazo de 2 dias assim que o livro voltar',
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _confirmarEntradaListaReserva(livro);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _abrirModalNovoLivro() {
    final formKey = GlobalKey();
    final tituloCtrl = TextEditingController();
    final isbnCtrl = TextEditingController();
    final anoCtrl = TextEditingController();
    final nacionalidadeCtrl = TextEditingController();
    final localizacaoCtrl = TextEditingController();
    final tomboCtrl = TextEditingController();
    final sinopseCtrl = TextEditingController();

    final autorInputCtrl = TextEditingController();
    final categoriaInputCtrl = TextEditingController();
    final editoraInputCtrl = TextEditingController();

    String buscaAutor = '';
    String buscaCategoria = '';
    String buscaEditora = '';

    final List autoresSelecionados = [];
    final List categoriasSelecionadas = [];
    String editoraSelecionada = '';
    String? capaSelecionadaPath;
    int qtdExemplares = 1;
    bool salvando = false;
    bool buscandoIsbn = false;
    bool tentouSalvar = false;
    String? mensagemErroModal;

    final nomesAutores =
        _autoresCadastrados.map((a) => a['nome'].toString()).toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final autoresFiltrados = nomesAutores.where((n) {
              if (autoresSelecionados.contains(n)) return false;
              final t = buscaAutor.trim().toLowerCase();
              return t.isEmpty || n.toLowerCase().contains(t);
            }).toList();

            final categoriasFiltradas = _categoriasCadastradas.where((c) {
              final texto = c.toString();
              if (categoriasSelecionadas.contains(texto)) return false;
              final t = buscaCategoria.trim().toLowerCase();
              return t.isEmpty || texto.toLowerCase().contains(t);
            }).toList();

            final editorasFiltradas = _editorasCadastradas.where((e) {
              final texto = e.toString();
              final t = buscaEditora.trim().toLowerCase();
              return t.isEmpty || texto.toLowerCase().contains(t);
            }).toList();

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
                      const SizedBox(height: 14),

                      // Item 5: Pesquisa automática por ISBN com IA
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: isbnCtrl,
                              keyboardType: TextInputType.text,
                              decoration: const InputDecoration(
                                labelText: 'ISBN (10 ou 13 dígitos)',
                                hintText: 'Ex: 9788576082675',
                                prefixIcon: Icon(Icons.qr_code_2),
                              ),
                              validator: Validators.validarIsbn,
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 54,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.deepPurple,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(135, 54),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                              ),
                              onPressed: buscandoIsbn
                                  ? null
                                  : () async {
                                      setModalState(() {
                                        buscandoIsbn = true;
                                        mensagemErroModal = null;
                                      });
                                      try {
                                        final dados = await ApiService
                                            .buscarLivroPorIsbnIa(
                                                isbnCtrl.text);
                                        setModalState(() {
                                          if ((dados['titulo'] ?? '')
                                              .toString()
                                              .isNotEmpty) {
                                            tituloCtrl.text =
                                                dados['titulo'].toString();
                                          }
                                          if ((dados['ano'] ?? '')
                                              .toString()
                                              .isNotEmpty) {
                                            anoCtrl.text =
                                                dados['ano'].toString();
                                          }
                                          if ((dados['nacionalidade'] ?? '')
                                              .toString()
                                              .isNotEmpty) {
                                            nacionalidadeCtrl.text =
                                                dados['nacionalidade']
                                                    .toString();
                                          }
                                          if ((dados['sinopse'] ?? '')
                                              .toString()
                                              .isNotEmpty) {
                                            sinopseCtrl.text =
                                                dados['sinopse'].toString();
                                          }
                                          if ((dados['capaUrl'] ?? '')
                                              .toString()
                                              .isNotEmpty) {
                                            capaSelecionadaPath =
                                                dados['capaUrl'].toString();
                                          }

                                          final ed = (dados['editora'] ?? '')
                                              .toString();
                                          if (ed.isNotEmpty) {
                                            if (!_editorasCadastradas
                                                .contains(ed)) {
                                              _editorasCadastradas.add(ed);
                                            }
                                            editoraSelecionada = ed;
                                            editoraInputCtrl.text = ed;
                                          }

                                          for (final a
                                              in (dados['autores'] as List? ??
                                                  [])) {
                                            final nomeA = a.toString();
                                            if (!autoresSelecionados
                                                .contains(nomeA)) {
                                              autoresSelecionados.add(nomeA);
                                            }
                                          }

                                          for (final c
                                              in (dados['categorias']
                                                      as List? ??
                                                  [])) {
                                            final nomeC = c.toString();
                                            if (!categoriasSelecionadas
                                                .contains(nomeC)) {
                                              categoriasSelecionadas.add(nomeC);
                                            }
                                          }
                                          buscandoIsbn = false;
                                        });
                                      } catch (e) {
                                        setModalState(() {
                                          buscandoIsbn = false;
                                          mensagemErroModal = e
                                              .toString()
                                              .replaceAll('Exception: ', '');
                                        });
                                      }
                                    },
                              icon: buscandoIsbn
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          color: Colors.white, strokeWidth: 2),
                                    )
                                  : const Icon(Icons.auto_awesome, size: 18),
                              label: const Text('Buscar ISBN'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      Row(
                        children: [
                          _capaWidget(capaSelecionadaPath,
                              largura: 64, altura: 88),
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
                                      setModalState(() =>
                                          capaSelecionadaPath = arquivo.path);
                                    }
                                  },
                                  icon: const Icon(Icons.photo_library_outlined),
                                  label: Text(capaSelecionadaPath == null
                                      ? 'Selecionar Foto da Capa'
                                      : 'Trocar Foto da Capa'),
                                ),
                                if (capaSelecionadaPath != null)
                                  TextButton(
                                    onPressed: () => setModalState(
                                        () => capaSelecionadaPath = null),
                                    child: const Text('Remover foto',
                                        style: TextStyle(
                                            color: Colors.red, fontSize: 12)),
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
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Informe o título da obra'
                            : null,
                      ),
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: autorInputCtrl,
                        onChanged: (v) => setModalState(() => buscaAutor = v),
                        decoration: const InputDecoration(
                          labelText: 'Pesquisar e Adicionar Autor(es) *',
                          hintText: 'Digite o nome e toque abaixo...',
                          prefixIcon: Icon(Icons.person_add_alt_1_outlined),
                        ),
                        validator: (_) => autoresSelecionados.isEmpty
                            ? 'Selecione pelo menos um autor cadastrado'
                            : null,
                      ),
                      if (buscaAutor.trim().isNotEmpty &&
                          autoresFiltrados.isNotEmpty)
                        Container(
                          constraints: const BoxConstraints(maxHeight: 130),
                          margin: const EdgeInsets.only(top: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: autoresFiltrados.length,
                            itemBuilder: (_, idx) {
                              final autor = autoresFiltrados[idx];
                              return ListTile(
                                dense: true,
                                leading: const Icon(Icons.add_circle_outline,
                                    size: 18, color: Colors.white),
                                title: Text(autor,
                                    style:
                                        const TextStyle(color: Colors.white)),
                                onTap: () {
                                  setModalState(() {
                                    if (!autoresSelecionados.contains(autor)) {
                                      autoresSelecionados.add(autor);
                                    }
                                    buscaAutor = '';
                                    autorInputCtrl.clear();
                                    mensagemErroModal = null;
                                  });
                                },
                              );
                            },
                          ),
                        ),
                      if (autoresSelecionados.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: autoresSelecionados.map((a) {
                            return Chip(
                              label: Text(a.toString(),
                                  style: const TextStyle(fontSize: 12)),
                              onDeleted: () {
                                setModalState(
                                    () => autoresSelecionados.remove(a));
                              },
                            );
                          }).toList(),
                        ),
                      ],
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: categoriaInputCtrl,
                        onChanged: (v) =>
                            setModalState(() => buscaCategoria = v),
                        decoration: const InputDecoration(
                          labelText: 'Pesquisar e Adicionar Categoria(s) *',
                          hintText: 'A 1ª selecionada será a Principal',
                          prefixIcon: Icon(Icons.category_outlined),
                        ),
                        validator: (_) => categoriasSelecionadas.isEmpty
                            ? 'Selecione pelo menos uma categoria cadastrada'
                            : null,
                      ),
                      if (buscaCategoria.trim().isNotEmpty &&
                          categoriasFiltradas.isNotEmpty)
                        Container(
                          constraints: const BoxConstraints(maxHeight: 130),
                          margin: const EdgeInsets.only(top: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: categoriasFiltradas.length,
                            itemBuilder: (_, idx) {
                              final cat = categoriasFiltradas[idx].toString();
                              return ListTile(
                                dense: true,
                                leading: const Icon(Icons.add_circle_outline,
                                    size: 18, color: Colors.white),
                                title: Text(cat,
                                    style:
                                        const TextStyle(color: Colors.white)),
                                onTap: () {
                                  setModalState(() {
                                    if (!categoriasSelecionadas.contains(cat)) {
                                      categoriasSelecionadas.add(cat);
                                    }
                                    buscaCategoria = '';
                                    categoriaInputCtrl.clear();
                                    mensagemErroModal = null;
                                  });
                                },
                              );
                            },
                          ),
                        ),
                      if (categoriasSelecionadas.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: categoriasSelecionadas
                              .asMap()
                              .entries
                              .map((entry) {
                            final idx = entry.key;
                            final cat = entry.value.toString();
                            final isPrincipal = idx == 0;
                            return Chip(
                              backgroundColor:
                                  isPrincipal ? Colors.amber.shade100 : null,
                              label: Text(
                                isPrincipal ? '$cat (Principal)' : cat,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isPrincipal
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                              onDeleted: () {
                                setModalState(
                                    () => categoriasSelecionadas.remove(cat));
                              },
                            );
                          }).toList(),
                        ),
                      ],
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: editoraInputCtrl,
                        onChanged: (v) {
                          setModalState(() {
                            editoraSelecionada = v;
                            buscaEditora = v;
                          });
                        },
                        decoration: const InputDecoration(
                          labelText: 'Editora *',
                          hintText: 'Digite e toque na editora abaixo...',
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
                      ),
                      if (buscaEditora.trim().isNotEmpty &&
                          !_editorasCadastradas
                              .contains(editoraSelecionada.trim()) &&
                          editorasFiltradas.isNotEmpty)
                        Container(
                          constraints: const BoxConstraints(maxHeight: 130),
                          margin: const EdgeInsets.only(top: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: editorasFiltradas.length,
                            itemBuilder: (_, idx) {
                              final ed = editorasFiltradas[idx].toString();
                              return ListTile(
                                dense: true,
                                leading: const Icon(Icons.apartment,
                                    size: 18, color: Colors.white),
                                title: Text(ed,
                                    style:
                                        const TextStyle(color: Colors.white)),
                                onTap: () {
                                  setModalState(() {
                                    editoraSelecionada = ed;
                                    editoraInputCtrl.text = ed;
                                    buscaEditora = '';
                                    mensagemErroModal = null;
                                  });
                                },
                              );
                            },
                          ),
                        ),
                      const SizedBox(height: 12),

                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: anoCtrl,
                              keyboardType: TextInputType.number,
                              decoration:
                                  const InputDecoration(labelText: 'Ano'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: nacionalidadeCtrl,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'País / Nacionalidade',
                                prefixIcon: Icon(Icons.public),
                              ),
                            ),
                          ),
                        ],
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
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Informe o código do tombo'
                            : null,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Icon(Icons.library_books_outlined,
                              color: AppTheme.primaryColor),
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
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold),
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
                        decoration: const InputDecoration(
                            labelText: 'Sinopse / Resumo'),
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
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red.shade600,
                                foregroundColor: Colors.white,
                              ),
                              onPressed:
                                  salvando ? null : () => Navigator.pop(ctx),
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

                                      final fState =
                                          formKey.currentState as FormState?;
                                      if (fState != null &&
                                          !fState.validate()) {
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
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                  'Livro adicionado ao acervo!'),
                                              backgroundColor: Colors.green,
                                            ),
                                          );
                                        }
                                      } catch (e) {
                                        setModalState(() {
                                          salvando = false;
                                          mensagemErroModal = e
                                              .toString()
                                              .replaceAll('Exception: ', '');
                                        });
                                      }
                                    },
                              child: salvando
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(
                                          color: Colors.white, strokeWidth: 2),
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
                  onSelected: (val) =>
                      setState(() => _apenasDisponiveis = val),
                ),
                const SizedBox(width: 8),
                ...['Todos', ..._categoriasCadastradas].map((cat) {
                  final textoCat = cat.toString();
                  final selecionado = _filtroCategoria == textoCat;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(textoCat),
                      selected: selecionado,
                      onSelected: (_) =>
                          setState(() => _filtroCategoria = textoCat),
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
                    ? const Center(
                        child: Text('Nenhum livro encontrado no acervo.'))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 80),
                        itemCount: lista.length,
                        itemBuilder: (context, index) {
                          final livro = lista[index] as Map;
                          final List exemplares =
                              (livro['exemplares'] as List?) ?? [];
                          final disponiveis = _contarDisponiveis(livro);
                          final autoresTexto =
                              ((livro['autores'] as List?) ?? []).join(', ');
                          final cats = (livro['categorias'] as List?) ?? [];
                          final catPrincipal =
                              cats.isNotEmpty ? cats.first.toString() : '';

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 8),
                              leading:
                                  _capaWidget(livro['capaPath']?.toString()),
                              title: Text(
                                livro['titulo'] ?? '',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 2),
                                  Text('$autoresTexto • $catPrincipal'),
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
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
                                          : 'Indisponível (0/${exemplares.length}) • Toque para Reservar',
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