import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../services/api_service.dart';

class CirculacaoScreen extends StatefulWidget {
  final Map usuarioLogado;
  final Map? livroPreSelecionado;

  const CirculacaoScreen({
    super.key,
    required this.usuarioLogado,
    this.livroPreSelecionado,
  });

  @override
  State<CirculacaoScreen> createState() => _CirculacaoScreenState();
}

class _CirculacaoScreenState extends State<CirculacaoScreen> {
  List _emprestimos = [];
  bool _carregando = true;
  String _filtroStatus = 'Todos';
  String _busca = '';

  String get _empresa => (widget.usuarioLogado['empresa'] ?? '').toString();
  String get _perfil => (widget.usuarioLogado['perfil'] ?? 'Usuario').toString();
  String get _nomeUsuario => (widget.usuarioLogado['nome'] ?? '').toString();

  bool get _isEquipe =>
      _perfil == 'Admin' || _perfil == 'Gestor' || _perfil == 'Operador';

  @override
  void initState() {
    super.initState();
    _carregarEmprestimos().then((_) {
      if (widget.livroPreSelecionado != null && mounted) {
        if (_isEquipe) {
          _abrirModalNovoEmprestimo(livroInicial: widget.livroPreSelecionado);
        } else {
          _abrirModalSolicitarLeitor(livroInicial: widget.livroPreSelecionado);
        }
      }
    });
  }

  Future<void> _carregarEmprestimos() async {
    setState(() => _carregando = true);
    try {
      final dados = await ApiService.listarEmprestimos(
        empresa: _empresa,
        usuarioNomeFiltro: _isEquipe ? null : _nomeUsuario,
      );
      if (mounted) {
        setState(() {
          _emprestimos = dados is List ? dados : [];
          _carregando = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _carregando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao carregar circulação: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  String _formatarData(String? iso) {
    if (iso == null || iso.isEmpty) return '-';
    final dt = DateTime.tryParse(iso);
    if (dt == null) return '-';
    final dia = dt.day.toString().padLeft(2, '0');
    final mes = dt.month.toString().padLeft(2, '0');
    return '$dia/$mes/${dt.year}';
  }

  int _calcularDiasAtraso(Map emp) {
    if (emp['status'] != 'Ativo') return 0;
    final prevStr = (emp['dataPrevistaDevolucao'] ?? '').toString();
    final prev = DateTime.tryParse(prevStr);
    if (prev == null) return 0;
    final hoje = DateTime.now();
    final diff = DateTime(hoje.year, hoje.month, hoje.day)
        .difference(DateTime(prev.year, prev.month, prev.day))
        .inDays;
    return diff > 0 ? diff : 0;
  }

  List get _listaFiltrada {
    return _emprestimos.where((e) {
      final emp = e as Map;
      final status = (emp['status'] ?? '').toString();
      final atrasado = _calcularDiasAtraso(emp) > 0;

      bool bateFiltro = true;
      if (_filtroStatus == 'Atrasados') {
        bateFiltro = atrasado;
      } else if (_filtroStatus != 'Todos') {
        bateFiltro = status == _filtroStatus;
      }

      final termo = _busca.trim().toLowerCase();
      final titulo = (emp['livroTitulo'] ?? '').toString().toLowerCase();
      final leitor = (emp['usuarioNome'] ?? '').toString().toLowerCase();
      final tombo = (emp['tombo'] ?? '').toString().toLowerCase();
      final ra = (emp['usuarioRa'] ?? '').toString().toLowerCase();

      final bateBusca = termo.isEmpty ||
          titulo.contains(termo) ||
          leitor.contains(termo) ||
          tombo.contains(termo) ||
          ra.contains(termo);

      return bateFiltro && bateBusca;
    }).toList();
  }

  // ===========================================================================
  // MODAL DO LEITOR: SOLICITAR UM OU MAIS LIVROS DE UMA VEZ
  // ===========================================================================

  Future<void> _abrirModalSolicitarLeitor({Map? livroInicial}) async {
    final livros = await ApiService.listarLivros(empresa: _empresa);
    if (!mounted) return;

    final List disponiveis = (livros is List ? livros : []).where((l) {
      final ex = (l['exemplares'] as List?) ?? [];
      return ex.any((e) => e['status'] == 'Disponivel');
    }).toList();

    if (disponiveis.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não há livros com exemplares disponíveis no momento.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final List livrosEscolhidos = [];
    if (livroInicial != null) {
      livrosEscolhidos.add(livroInicial);
    }

    String buscaObra = '';
    final obsCtrl = TextEditingController();
    bool enviando = false;
    String? erroModal;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final obrasFiltradas = disponiveis.where((l) {
              final jaEscolhido = livrosEscolhidos.any((sel) => sel['id'] == l['id']);
              if (jaEscolhido) return false;
              final t = buscaObra.trim().toLowerCase();
              if (t.isEmpty) return true;
              final titulo = (l['titulo'] ?? '').toString().toLowerCase();
              final autores = ((l['autores'] as List?) ?? []).join(', ').toLowerCase();
              return titulo.contains(t) || autores.contains(t);
            }).toList();

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Solicitar Empréstimo',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                    const SizedBox(height: 12),

                    Text(
                      'SELECIONAR OBRA(S) (${livrosEscolhidos.length} selecionada(s))',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 6),

                    if (livrosEscolhidos.isNotEmpty) ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: livrosEscolhidos.map((l) {
                          return Chip(
                            backgroundColor: Colors.blue.shade50,
                            label: Text(
                              l['titulo'].toString(),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            onDeleted: () {
                              setModalState(() => livrosEscolhidos.remove(l));
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 8),
                    ],

                    TextFormField(
                      decoration: const InputDecoration(
                        labelText: 'Pesquisar Obra Disponível',
                        hintText: 'Toque em um livro abaixo para adicionar...',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (v) => setModalState(() => buscaObra = v),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      constraints: const BoxConstraints(maxHeight: 160),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: obrasFiltradas.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: Text('Nenhuma outra obra disponível encontrada.'),
                            )
                          : ListView.builder(
                              shrinkWrap: true,
                              itemCount: obrasFiltradas.length,
                              itemBuilder: (_, idx) {
                                final l = obrasFiltradas[idx] as Map;
                                final ex = (l['exemplares'] as List?) ?? [];
                                final qtdDisp =
                                    ex.where((e) => e['status'] == 'Disponivel').length;
                                return ListTile(
                                  dense: true,
                                  leading: const Icon(Icons.add_circle_outline,
                                      color: AppTheme.primaryColor),
                                  title: Text(l['titulo'].toString()),
                                  subtitle: Text('$qtdDisp exemplar(es) disponível(is)'),
                                  onTap: () {
                                    setModalState(() {
                                      livrosEscolhidos.add(l);
                                      erroModal = null;
                                    });
                                  },
                                );
                              },
                            ),
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: obsCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Observação (opcional)',
                        hintText: 'Ex: Retiro hoje às 19h',
                        prefixIcon: Icon(Icons.note_alt_outlined),
                      ),
                    ),

                    if (erroModal != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        erroModal!,
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontWeight: FontWeight.w600,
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
                            onPressed: enviando ? null : () => Navigator.pop(ctx),
                            child: const Text('CANCELAR'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: enviando
                                ? null
                                : () async {
                                    if (livrosEscolhidos.isEmpty) {
                                      setModalState(() => erroModal =
                                          'Selecione pelo menos uma obra na lista acima.');
                                      return;
                                    }
                                    setModalState(() {
                                      enviando = true;
                                      erroModal = null;
                                    });
                                    try {
                                      for (final l in livrosEscolhidos) {
                                        await ApiService.solicitarEmprestimo(
                                          empresa: _empresa,
                                          usuario: widget.usuarioLogado,
                                          livroId: l['id'] as int,
                                          observacao: obsCtrl.text,
                                        );
                                      }
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      await _carregarEmprestimos();
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              livrosEscolhidos.length == 1
                                                  ? 'Solicitação enviada com sucesso!'
                                                  : '${livrosEscolhidos.length} solicitações enviadas com sucesso!',
                                            ),
                                            backgroundColor: Colors.green,
                                          ),
                                        );
                                      }
                                    } catch (e) {
                                      setModalState(() {
                                        enviando = false;
                                        erroModal = e.toString().replaceAll('Exception: ', '');
                                      });
                                    }
                                  },
                            child: Text(livrosEscolhidos.length > 1
                                ? 'SOLICITAR (${livrosEscolhidos.length})'
                                : 'SOLICITAR'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // LEITOR DE ETIQUETA / CÓDIGO DE BARRAS DO EXEMPLAR
  // ===========================================================================

  Future _abrirLeitorEtiqueta(List exemplaresDisponiveis) async {
    final codigoCtrl = TextEditingController();
    String? erroLeitura;

    return showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            void validarCodigo(String codigo) {
              final limpo = codigo.trim().toUpperCase();
              if (limpo.isEmpty) {
                setDialogState(() => erroLeitura = 'Leia ou digite o código da etiqueta.');
                return;
              }
              Map? encontrado;
              for (final item in exemplaresDisponiveis) {
                final mapa = item as Map;
                if (mapa['tombo'].toString().toUpperCase() == limpo ||
                    mapa['exemplarId'].toString() == limpo) {
                  encontrado = mapa;
                  break;
                }
              }
              if (encontrado == null) {
                setDialogState(() => erroLeitura =
                    'Etiqueta "$limpo" não encontrada ou exemplar indisponível.');
                return;
              }
              Navigator.pop(ctx, encontrado);
            }

            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.qr_code_scanner, color: AppTheme.primaryColor),
                  SizedBox(width: 8),
                  Expanded(child: Text('Leitor de Etiqueta')),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.3)),
                    ),
                    child: const Column(
                      children: [
                        Icon(Icons.barcode_reader, size: 42, color: AppTheme.primaryColor),
                        SizedBox(height: 6),
                        Text(
                          'Aponte o leitor de código de barras ou digite o tombo da etiqueta do livro',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: codigoCtrl,
                    autofocus: true,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: 'Código da Etiqueta / Tombo',
                      hintText: 'Ex: PAT-001',
                      prefixIcon: const Icon(Icons.qr_code),
                      errorText: erroLeitura,
                    ),
                    onSubmitted: validarCodigo,
                  ),
                ],
              ),
              actions: [
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('CANCELAR'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(minimumSize: const Size(110, 42)),
                  onPressed: () => validarCodigo(codigoCtrl.text),
                  child: const Text('ADICIONAR'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // MODAL DO OPERADOR: NOVO EMPRÉSTIMO (MÚLTIPLOS EXEMPLARES + BUSCA + ETIQUETA)
  // ===========================================================================

  Future<void> _abrirModalNovoEmprestimo({Map? livroInicial}) async {
    final usuariosResp = await ApiService.listarUsuarios(empresa: _empresa);
    final livrosResp = await ApiService.listarLivros(empresa: _empresa);
    if (!mounted) return;

    final List leitoresAtivos =
        (usuariosResp is List ? usuariosResp : []).where((u) => u['ativo'] == true).toList();

    final List exemplaresDisponiveis = [];
    for (final l in (livrosResp is List ? livrosResp : [])) {
      for (final ex in ((l['exemplares'] as List?) ?? [])) {
        if (ex['status'] == 'Disponivel') {
          exemplaresDisponiveis.add({
            'livroId': l['id'],
            'livroTitulo': l['titulo'],
            'exemplarId': ex['id'],
            'tombo': ex['tombo'],
          });
        }
      }
    }

    if (leitoresAtivos.isEmpty || exemplaresDisponiveis.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('É necessário ter leitores ativos e exemplares disponíveis no acervo.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    Map? leitorSelecionado;
    final List exemplaresSelecionados = [];
    String buscaLeitor = '';
    String buscaExemplar = livroInicial != null ? (livroInicial['titulo'] ?? '').toString() : '';

    final leitorInputCtrl = TextEditingController();
    final exemplarInputCtrl = TextEditingController(text: buscaExemplar);

    int diasPrazo = 7;
    bool salvando = false;
    String? erroModal;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final leitoresFiltrados = leitoresAtivos.where((u) {
              final t = buscaLeitor.trim().toLowerCase();
              if (t.isEmpty) return true;
              final nome = (u['nome'] ?? '').toString().toLowerCase();
              final ra = (u['ra'] ?? '').toString().toLowerCase();
              final cpf = (u['cpf'] ?? '').toString().toLowerCase();
              final codigo = (u['id'] ?? '').toString().toLowerCase();
              return nome.contains(t) ||
                  ra.contains(t) ||
                  cpf.contains(t) ||
                  codigo == t;
            }).toList();

            final exemplaresFiltrados = exemplaresDisponiveis.where((item) {
              final jaSelecionado = exemplaresSelecionados
                  .any((sel) => sel['exemplarId'] == item['exemplarId']);
              if (jaSelecionado) return false;

              final t = buscaExemplar.trim().toLowerCase();
              if (t.isEmpty) return true;
              final tombo = (item['tombo'] ?? '').toString().toLowerCase();
              final titulo = (item['livroTitulo'] ?? '').toString().toLowerCase();
              final codigo = (item['exemplarId'] ?? '').toString().toLowerCase();
              return tombo.contains(t) || titulo.contains(t) || codigo == t;
            }).toList();

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Novo Empréstimo',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 1. SELEÇÃO DE LEITOR
                    if (leitorSelecionado != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.blue.shade300),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.person, color: AppTheme.primaryColor),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    leitorSelecionado!['nome'].toString(),
                                    style: const TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                  Text(
                                    'Cód: ${leitorSelecionado!['id']} • RA: ${leitorSelecionado!['ra'] ?? '-'} • CPF: ${leitorSelecionado!['cpf'] ?? '-'}',
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Trocar leitor',
                              icon: const Icon(Icons.close, color: Colors.red),
                              onPressed: () {
                                setModalState(() {
                                  leitorSelecionado = null;
                                  buscaLeitor = '';
                                  leitorInputCtrl.clear();
                                });
                              },
                            ),
                          ],
                        ),
                      )
                    else ...[
                      TextFormField(
                        controller: leitorInputCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Pesquisar Leitor / Usuário *',
                          hintText: 'Digite código, nome, RA ou CPF...',
                          prefixIcon: Icon(Icons.person_search),
                        ),
                        onChanged: (v) => setModalState(() => buscaLeitor = v),
                      ),
                      if (buscaLeitor.trim().isNotEmpty)
                        Container(
                          constraints: const BoxConstraints(maxHeight: 140),
                          margin: const EdgeInsets.only(top: 4),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          child: leitoresFiltrados.isEmpty
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Text('Nenhum leitor encontrado.'),
                                )
                              : ListView.builder(
                                  shrinkWrap: true,
                                  itemCount: leitoresFiltrados.length,
                                  itemBuilder: (_, idx) {
                                    final u = leitoresFiltrados[idx] as Map;
                                    return ListTile(
                                      dense: true,
                                      leading: const Icon(Icons.person_outline, size: 20),
                                      title: Text(u['nome'].toString()),
                                      subtitle: Text(
                                        'Cód: ${u['id']} | RA: ${u['ra'] ?? '-'} | CPF: ${u['cpf'] ?? '-'}',
                                      ),
                                      onTap: () {
                                        setModalState(() {
                                          leitorSelecionado = u;
                                          erroModal = null;
                                        });
                                      },
                                    );
                                  },
                                ),
                        ),
                    ],
                    const SizedBox(height: 16),

                    // 2. RÓTULO EXPLICATIVO + LISTA DE EXEMPLARES SELECIONADOS (MÚLTIPLOS)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'SELECIONAR EXEMPLAR(ES) *',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                            color: Colors.grey.shade700,
                          ),
                        ),
                        if (exemplaresSelecionados.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.green.shade100,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${exemplaresSelecionados.length} selecionado(s)',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.green.shade900,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    if (exemplaresSelecionados.isNotEmpty) ...[
                      ...exemplaresSelecionados.map((ex) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.green.shade300),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.qr_code_2, color: Colors.green, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${ex['tombo']} — ${ex['livroTitulo']}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () {
                                  setModalState(() => exemplaresSelecionados.remove(ex));
                                },
                                child: const Icon(Icons.close, color: Colors.red, size: 20),
                              ),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 4),
                    ],

                    // CAMPO DE PESQUISA + BOTÃO LEITOR DE ETIQUETA
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: exemplarInputCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Pesquisar por Tombo ou Título',
                              hintText: 'Toque em um exemplar abaixo...',
                              prefixIcon: Icon(Icons.menu_book_outlined),
                            ),
                            onChanged: (v) => setModalState(() => buscaExemplar = v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: 'Ler etiqueta / código de barras',
                          child: SizedBox(
                            height: 54,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(54, 54),
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                              ),
                              onPressed: () async {
                                final lido = await _abrirLeitorEtiqueta(exemplaresDisponiveis);
                                if (lido != null) {
                                  final jaExiste = exemplaresSelecionados
                                      .any((e) => e['exemplarId'] == lido['exemplarId']);
                                  setModalState(() {
                                    if (!jaExiste) {
                                      exemplaresSelecionados.add(lido);
                                    }
                                    erroModal = null;
                                  });
                                }
                              },
                              child: const Icon(Icons.qr_code_scanner),
                            ),
                          ),
                        ),
                      ],
                    ),

                    if (buscaExemplar.trim().isNotEmpty)
                      Container(
                        constraints: const BoxConstraints(maxHeight: 150),
                        margin: const EdgeInsets.only(top: 4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: exemplaresFiltrados.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: Text('Nenhum exemplar disponível encontrado.'),
                              )
                            : ListView.builder(
                                shrinkWrap: true,
                                itemCount: exemplaresFiltrados.length,
                                itemBuilder: (_, idx) {
                                  final item = exemplaresFiltrados[idx] as Map;
                                  return ListTile(
                                    dense: true,
                                    leading: const Icon(Icons.add_circle_outline,
                                        size: 20, color: AppTheme.primaryColor),
                                    title: Text('${item['tombo']} — ${item['livroTitulo']}'),
                                    subtitle: const Text('Toque para adicionar ao empréstimo'),
                                    onTap: () {
                                      setModalState(() {
                                        exemplaresSelecionados.add(item);
                                        buscaExemplar = '';
                                        exemplarInputCtrl.clear();
                                        erroModal = null;
                                      });
                                    },
                                  );
                                },
                              ),
                      ),
                    const SizedBox(height: 14),

                    // 3. PRAZO DE DEVOLUÇÃO
                    DropdownButtonFormField<int>(
                      initialValue: diasPrazo,
                      decoration: const InputDecoration(
                        labelText: 'Prazo de Devolução',
                        prefixIcon: Icon(Icons.calendar_today_outlined),
                      ),
                      items: const [
                        DropdownMenuItem(value: 7, child: Text('7 dias (Padrão)')),
                        DropdownMenuItem(value: 14, child: Text('14 dias')),
                        DropdownMenuItem(value: 30, child: Text('30 dias')),
                      ],
                      onChanged: (val) {
                        if (val != null) setModalState(() => diasPrazo = val);
                      },
                    ),

                    if (erroModal != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.shade300),
                        ),
                        child: Text(
                          erroModal!,
                          style: TextStyle(
                            color: Colors.red.shade800,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),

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
                                    if (leitorSelecionado == null) {
                                      setModalState(() {
                                        erroModal =
                                            'Pesquise e selecione o Leitor / Usuário acima.';
                                      });
                                      return;
                                    }
                                    if (exemplaresSelecionados.isEmpty) {
                                      setModalState(() {
                                        erroModal =
                                            'Selecione pelo menos um exemplar físico na lista ou pelo leitor de etiqueta.';
                                      });
                                      return;
                                    }

                                    setModalState(() {
                                      salvando = true;
                                      erroModal = null;
                                    });

                                    try {
                                      for (final ex in exemplaresSelecionados) {
                                        await ApiService.registrarEmprestimoBalcao(
                                          empresa: _empresa,
                                          leitor: leitorSelecionado!,
                                          livroId: ex['livroId'] as int,
                                          exemplarId: ex['exemplarId'] as int,
                                          operadorNome: _nomeUsuario,
                                          diasPrazo: diasPrazo,
                                        );
                                      }
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      await _carregarEmprestimos();
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              exemplaresSelecionados.length == 1
                                                  ? 'Empréstimo registrado com sucesso!'
                                                  : '${exemplaresSelecionados.length} empréstimos registrados com sucesso!',
                                            ),
                                            backgroundColor: Colors.green,
                                          ),
                                        );
                                      }
                                    } catch (e) {
                                      setModalState(() {
                                        salvando = false;
                                        erroModal =
                                            e.toString().replaceAll('Exception: ', '');
                                      });
                                    }
                                  },
                            child: salvando
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(exemplaresSelecionados.length > 1
                                    ? 'CONFIRMAR (${exemplaresSelecionados.length})'
                                    : 'CONFIRMAR'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // AÇÕES DO OPERADOR: APROVAR, RECUSAR E DEVOLVER (COM VERIFICAÇÃO DE MULTA)
  // ===========================================================================

  Future<void> _aprovarPedido(int emprestimoId) async {
    try {
      await ApiService.aprovarSolicitacaoEmprestimo(
        emprestimoId: emprestimoId,
        operadorNome: _nomeUsuario,
      );
      await _carregarEmprestimos();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Solicitação aprovada e exemplar vinculado!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _recusarPedido(int emprestimoId) async {
    final motivoCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final motivo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Recusar Solicitação'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: motivoCtrl,
            decoration: const InputDecoration(
              labelText: 'Motivo da recusa *',
              hintText: 'Ex: Sem exemplares disponíveis no momento',
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Informe o motivo' : null,
          ),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCELAR'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(110, 42)),
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(ctx, motivoCtrl.text.trim());
            },
            child: const Text('RECUSAR'),
          ),
        ],
      ),
    );

    if (motivo == null) return;

    try {
      await ApiService.recusarSolicitacaoEmprestimo(
        emprestimoId: emprestimoId,
        operadorNome: _nomeUsuario,
        motivo: motivo,
      );
      await _carregarEmprestimos();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Solicitação recusada.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _confirmarDevolucao(Map emp) async {
    final diasAtraso = _calcularDiasAtraso(emp);

    if (diasAtraso > 0) {
      final multaPaga = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.red.shade700),
              const SizedBox(width: 8),
              const Expanded(child: Text('Devolução em Atraso')),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Este empréstimo está com $diasAtraso dia(s) de atraso.',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              const Text('O pagamento da multa por atraso já foi realizado pelo leitor?'),
            ],
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('NÃO FOI PAGA'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green.shade700,
                foregroundColor: Colors.white,
                minimumSize: const Size(140, 42),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('SIM, MULTA PAGA'),
            ),
          ],
        ),
      );

      if (multaPaga != true) {
        if (mounted && multaPaga == false) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'Devolução bloqueada: regularize o pagamento da multa antes de concluir.',
              ),
              backgroundColor: Colors.red.shade700,
            ),
          );
        }
        return;
      }
    }

    if (!mounted) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmar Devolução'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Obra: ${emp['livroTitulo']}'),
            Text('Tombo: ${emp['tombo']}'),
            Text('Leitor: ${emp['usuarioNome']}'),
            if (diasAtraso > 0) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.shade300),
                ),
                child: Text(
                  'Multa de $diasAtraso dia(s) de atraso confirmada como paga.',
                  style: TextStyle(
                    color: Colors.green.shade800,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCELAR'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('CONFIRMAR DEVOLUÇÃO'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    try {
      await ApiService.registrarDevolucao(
        emprestimoId: emp['id'],
        observacaoDevolucao: diasAtraso > 0
            ? 'Devolvido com $diasAtraso dia(s) de atraso (multa paga)'
            : 'Devolvido dentro do prazo',
      );
      await _carregarEmprestimos();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Devolução registrada e exemplar liberado!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lista = _listaFiltrada;
    final filtros = ['Todos', 'Pendente', 'Ativo', 'Atrasados', 'Devolvido'];

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEquipe ? 'Empréstimos e Devoluções' : 'Meus Empréstimos'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isEquipe
            ? () => _abrirModalNovoEmprestimo()
            : () => _abrirModalSolicitarLeitor(),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        icon: Icon(_isEquipe ? Icons.add_task : Icons.bookmark_add_outlined),
        label: Text(_isEquipe ? 'Novo Empréstimo' : 'Solicitar Livro'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                hintText: _isEquipe
                    ? 'Buscar por livro, leitor, RA ou tombo...'
                    : 'Buscar por título do livro ou tombo...',
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _busca = v),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: filtros.map((f) {
                final selecionado = _filtroStatus == f;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f),
                    selected: selecionado,
                    onSelected: (_) => setState(() => _filtroStatus = f),
                  ),
                );
              }).toList(),
            ),
          ),
          const Divider(),
          Expanded(
            child: _carregando
                ? const Center(child: CircularProgressIndicator())
                : lista.isEmpty
                    ? const Center(child: Text('Nenhuma movimentação encontrada.'))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 84),
                        itemCount: lista.length,
                        itemBuilder: (context, index) {
                          final emp = lista[index] as Map;
                          final status = (emp['status'] ?? '').toString();
                          final diasAtraso = _calcularDiasAtraso(emp);
                          final atrasado = diasAtraso > 0;

                          Color corBadge = Colors.grey;
                          String textoBadge = status;
                          if (status == 'Pendente') {
                            corBadge = Colors.amber.shade800;
                            textoBadge = 'Aguardando Aprovação';
                          } else if (status == 'Ativo' && atrasado) {
                            corBadge = Colors.red.shade700;
                            textoBadge = 'Atrasado ($diasAtraso dia(s))';
                          } else if (status == 'Ativo') {
                            corBadge = Colors.blue.shade700;
                            textoBadge = 'Emprestado';
                          } else if (status == 'Devolvido') {
                            corBadge = Colors.green.shade700;
                            textoBadge = 'Devolvido';
                          } else if (status == 'Recusado') {
                            corBadge = Colors.red.shade700;
                            textoBadge = 'Recusado';
                          }

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          emp['livroTitulo'] ?? '',
                                          style: const TextStyle(
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.bold,
                                            color: AppTheme.primaryColor,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: corBadge.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(
                                              color: corBadge.withValues(alpha: 0.5)),
                                        ),
                                        child: Text(
                                          textoBadge,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                            color: corBadge,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  if (_isEquipe)
                                    Text(
                                      'Leitor: ${emp['usuarioNome']}${(emp['usuarioRa'] ?? '').toString().isNotEmpty ? ' (RA: ${emp['usuarioRa']})' : ''}',
                                      style: const TextStyle(fontWeight: FontWeight.w600),
                                    ),
                                  if (emp['tombo'] != null)
                                    Text('Exemplar (Tombo): ${emp['tombo']}'),
                                  if (status == 'Pendente')
                                    Text(
                                        'Solicitado em: ${_formatarData(emp['dataSolicitacao'])}'),
                                  if (status == 'Ativo') ...[
                                    Text(
                                        'Retirado em: ${_formatarData(emp['dataEmprestimo'])}'),
                                    Text(
                                      'Devolução prevista: ${_formatarData(emp['dataPrevistaDevolucao'])}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: atrasado
                                            ? Colors.red.shade700
                                            : Colors.black87,
                                      ),
                                    ),
                                  ],
                                  if (status == 'Devolvido')
                                    Text(
                                        'Devolvido em: ${_formatarData(emp['dataDevolucao'])}'),
                                  if ((emp['observacao'] ?? '').toString().isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        'Obs: ${emp['observacao']}',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Colors.grey.shade700,
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                    ),

                                  if (_isEquipe && status == 'Pendente') ...[
                                    const Divider(height: 18),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        TextButton.icon(
                                          style: TextButton.styleFrom(
                                            foregroundColor: Colors.red,
                                            minimumSize: const Size(0, 40),
                                          ),
                                          onPressed: () => _recusarPedido(emp['id']),
                                          icon: const Icon(Icons.close, size: 18),
                                          label: const Text('Recusar'),
                                        ),
                                        const SizedBox(width: 8),
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            minimumSize: const Size(0, 40),
                                            padding: const EdgeInsets.symmetric(horizontal: 14),
                                          ),
                                          onPressed: () => _aprovarPedido(emp['id']),
                                          icon: const Icon(Icons.check, size: 18),
                                          label: const Text('Aprovar'),
                                        ),
                                      ],
                                    ),
                                  ],

                                  if (_isEquipe && status == 'Ativo') ...[
                                    const Divider(height: 18),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.green.shade700,
                                          foregroundColor: Colors.white,
                                          minimumSize: const Size(0, 40),
                                          padding: const EdgeInsets.symmetric(horizontal: 14),
                                        ),
                                        onPressed: () => _confirmarDevolucao(emp),
                                        icon: const Icon(Icons.assignment_return, size: 18),
                                        label: const Text('Registrar Devolução'),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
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