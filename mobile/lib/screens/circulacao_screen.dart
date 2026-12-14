import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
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
  State createState() => _CirculacaoScreenState();
}

class _CirculacaoScreenState extends State {
  List _emprestimos = [];
  bool _carregando = true;
  String _filtroStatus = 'Todos';
  String _busca = '';

  CirculacaoScreen get _widget => widget as CirculacaoScreen;

  String get _empresa => (_widget.usuarioLogado['empresa'] ?? '').toString();
  String get _perfil =>
      (_widget.usuarioLogado['perfil'] ?? 'Usuario').toString();
  String get _nomeUsuario => (_widget.usuarioLogado['nome'] ?? '').toString();

  bool get _isEquipe =>
      _perfil == 'Admin' || _perfil == 'Gestor' || _perfil == 'Operador';

  @override
  void initState() {
    super.initState();
    _carregarEmprestimos().then((_) {
      if (_widget.livroPreSelecionado != null && mounted) {
        if (_isEquipe) {
          _abrirModalNovoEmprestimo(livroInicial: _widget.livroPreSelecionado);
        } else {
          _abrirModalSolicitarLeitor(livroInicial: _widget.livroPreSelecionado);
        }
      }
    });
  }

  Future _carregarEmprestimos() async {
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
          SnackBar(
              content: Text('Erro ao carregar circulação: $e'),
              backgroundColor: Colors.red),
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

  bool _bateBusca(Map emp) {
    final termo = _busca.trim().toLowerCase();
    if (termo.isEmpty) return true;
    final titulo = (emp['livroTitulo'] ?? '').toString().toLowerCase();
    final leitor = (emp['usuarioNome'] ?? '').toString().toLowerCase();
    final tombo = (emp['tombo'] ?? '').toString().toLowerCase();
    final ra = (emp['usuarioRa'] ?? '').toString().toLowerCase();
    return titulo.contains(termo) ||
        leitor.contains(termo) ||
        tombo.contains(termo) ||
        ra.contains(termo);
  }

  // Aba 1: Empréstimos (Pendentes de aprovação + Ativos sem pedido de devolução + Recusados)
  List get _listaAbaEmprestimos {
    return _emprestimos.where((e) {
      final emp = e as Map;
      if (!_bateBusca(emp)) return false;
      final status = (emp['status'] ?? '').toString();
      final solDev = emp['solicitacaoDevolucao'] == true;
      final atrasado = _calcularDiasAtraso(emp) > 0;

      if (status == 'Devolvido' || solDev) return false;

      if (_filtroStatus == 'Pendente') return status == 'Pendente';
      if (_filtroStatus == 'Ativo') return status == 'Ativo';
      if (_filtroStatus == 'Atrasados') return atrasado;
      return true;
    }).toList();
  }

  // Aba 2: Devoluções (Solicitações de devolução enviadas + Empréstimos Ativos para devolução no balcão + Histórico de Devolvidos)
  List get _listaAbaDevolucoes {
    return _emprestimos.where((e) {
      final emp = e as Map;
      if (!_bateBusca(emp)) return false;
      final status = (emp['status'] ?? '').toString();
      return status == 'Ativo' || status == 'Devolvido';
    }).toList()
      ..sort((a, b) {
        final aSol = (a as Map)['solicitacaoDevolucao'] == true ? 0 : 1;
        final bSol = (b as Map)['solicitacaoDevolucao'] == true ? 0 : 1;
        return aSol.compareTo(bSol);
      });
  }

  Future _renovarEmprestimoLeitor(Map emp) async {
    try {
      final resp = await ApiService.renovarEmprestimo(
        emprestimoId: emp['id'] as int,
      );
      await _carregarEmprestimos();
      if (!mounted) return;
      final novaData = _formatarData(resp['novaData']?.toString());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Empréstimo renovado com sucesso! Nova devolução: $novaData'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  Future _solicitarDevolucaoPeloAluno(Map emp) async {
    await ApiService.solicitarDevolucaoAluno(emprestimoId: emp['id'] as int);
    await _carregarEmprestimos();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
            'Solicitação de devolução enviada! Entregue o livro no balcão para vistoria.'),
        backgroundColor: Colors.blue,
      ),
    );
  }

  Future _abrirModalComprovanteMulta(Map emp) async {
    final diasAtraso = _calcularDiasAtraso(emp);
    final valorMulta = diasAtraso * 2.0;
    final textoCtrl = TextEditingController();
    String? nomeArquivo;
    bool analisando = false;
    Map? resultadoIa;
    String? erroAnalise;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.auto_awesome, color: Colors.deepPurple),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text('Pagamento de Multa • Análise por IA'),
                  ),
                ],
              ),
              content: SizedBox(
                width: 460,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Obra: ${emp['livroTitulo']}'),
                      Text('Atraso: $diasAtraso dia(s)'),
                      const SizedBox(height: 6),
                      Text(
                        'Valor da Multa: R\$ ${valorMulta.toStringAsFixed(2).replaceAll('.', ',')}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.red,
                        ),
                      ),
                      const Divider(height: 20),
                      const Text(
                        'Anexe o comprovante PIX/Transferência para validação automática.',
                        style: TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: analisando
                            ? null
                            : () async {
                                final picker = ImagePicker();
                                final arq = await picker.pickImage(
                                  source: ImageSource.gallery,
                                );
                                if (arq != null) {
                                  setModalState(() {
                                    nomeArquivo = arq.name;
                                    erroAnalise = null;
                                  });
                                }
                              },
                        icon: const Icon(Icons.upload_file),
                        label: Text(nomeArquivo == null
                            ? 'Anexar Imagem do Comprovante'
                            : 'Anexado: $nomeArquivo'),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: textoCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Código / Identificador PIX (opcional)',
                          hintText: 'Ex: E12345678PIX2026',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      if (erroAnalise != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          erroAnalise!,
                          style: TextStyle(
                            color: Colors.red.shade900,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      if (resultadoIa != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.green.shade400),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Comprovante Validado pela IA!',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green,
                                ),
                              ),
                              Text('Recebedor: ${resultadoIa!['recebedor']}'),
                              Text('Data/Hora: ${resultadoIa!['dataHora']}'),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: analisando ? null : () => Navigator.pop(ctx),
                  child: const Text('Fechar'),
                ),
                if (resultadoIa == null)
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: analisando
                        ? null
                        : () async {
                            if (nomeArquivo == null &&
                                textoCtrl.text.trim().isEmpty) {
                              setModalState(() => erroAnalise =
                                  'Anexe a imagem do comprovante ou informe o código PIX.');
                              return;
                            }
                            setModalState(() {
                              analisando = true;
                              erroAnalise = null;
                            });
                            final resp =
                                await ApiService.analisarComprovanteMultaIa(
                              empresa: _empresa,
                              emprestimoId: emp['id'] as int,
                              nomeArquivo:
                                  nomeArquivo ?? 'comprovante_pix.png',
                              textoComprovanteSimulado: textoCtrl.text,
                            );
                            if (resp['aprovado'] == true) {
                              setModalState(() {
                                analisando = false;
                                resultadoIa = resp as Map;
                              });
                              await _carregarEmprestimos();
                            } else {
                              setModalState(() {
                                analisando = false;
                                erroAnalise = resp['motivo'].toString();
                              });
                            }
                          },
                    icon: const Icon(Icons.verified),
                    label: Text(
                        analisando ? 'Analisando IA...' : 'Validar e Quitar'),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  // Item 7: Leitor também respeita o limite máximo de 3 livros simultâneos
  Future _abrirModalSolicitarLeitor({Map? livroInicial}) async {
    final jaEmAberto = ApiService.contarEmprestimosEmAbertoLeitor(
      empresa: _empresa,
      usuarioId: _widget.usuarioLogado['id'] as int?,
      usuarioNome: _nomeUsuario,
    );
    final vagasRestantes = 3 - jaEmAberto;

    if (vagasRestantes <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Limite atingido: você já possui $jaEmAberto livro(s) em aberto/pendente(s). Devolva um livro antes de solicitar outro (máximo 3).'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

    final livros = await ApiService.listarLivros(empresa: _empresa);
    if (!mounted) return;

    final List disponiveis = (livros is List ? livros : []).where((l) {
      final ex = (l['exemplares'] as List?) ?? [];
      return ex.any((e) => e['status'] == 'Disponivel');
    }).toList();

    if (disponiveis.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Não há livros com exemplares disponíveis no momento.'),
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
              final jaEscolhido =
                  livrosEscolhidos.any((sel) => sel['id'] == l['id']);
              if (jaEscolhido) return false;
              final t = buscaObra.trim().toLowerCase();
              if (t.isEmpty) return true;
              final titulo = (l['titulo'] ?? '').toString().toLowerCase();
              final autores =
                  ((l['autores'] as List?) ?? []).join(', ').toLowerCase();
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
                      'Solicitar Empréstimo (Prazo: 7 dias)',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Você possui $jaEmAberto livro(s) ativo(s). Pode adicionar até $vagasRestantes livro(s) neste pedido (limite total: 3).',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.amber.shade900,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (livrosEscolhidos.isNotEmpty) ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: livrosEscolhidos.map((l) {
                          return Chip(
                            backgroundColor: Colors.blue.shade50,
                            label: Text(
                              l['titulo'].toString(),
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            onDeleted: () {
                              setModalState(() {
                                livrosEscolhidos.remove(l);
                                erroModal = null;
                              });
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
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: obrasFiltradas.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: Text(
                                'Nenhuma outra obra disponível encontrada.',
                                style: TextStyle(color: Colors.white),
                              ),
                            )
                          : ListView.builder(
                              shrinkWrap: true,
                              itemCount: obrasFiltradas.length,
                              itemBuilder: (_, idx) {
                                final l = obrasFiltradas[idx] as Map;
                                final ex = (l['exemplares'] as List?) ?? [];
                                final qtdDisp = ex
                                    .where((e) => e['status'] == 'Disponivel')
                                    .length;
                                return ListTile(
                                  dense: true,
                                  leading: const Icon(Icons.add_circle_outline,
                                      color: Colors.white),
                                  title: Text(l['titulo'].toString(),
                                      style:
                                          const TextStyle(color: Colors.white)),
                                  subtitle: Text(
                                    '$qtdDisp exemplar(es) disponível(is)',
                                    style:
                                        const TextStyle(color: Colors.white70),
                                  ),
                                  onTap: () {
                                    if (livrosEscolhidos.length >=
                                        vagasRestantes) {
                                      setModalState(() => erroModal =
                                          'Limite de 3 livros por aluno atingido! Remova um livro ou finalize o pedido.');
                                      return;
                                    }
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
                            onPressed:
                                enviando ? null : () => Navigator.pop(ctx),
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
                                          usuario: _widget.usuarioLogado,
                                          livroId: l['id'] as int,
                                          observacao: obsCtrl.text,
                                        );
                                      }
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      await _carregarEmprestimos();
                                      if (mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                                'Solicitação enviada com sucesso!'),
                                            backgroundColor: Colors.green,
                                          ),
                                        );
                                      }
                                    } catch (e) {
                                      setModalState(() {
                                        enviando = false;
                                        erroModal = e
                                            .toString()
                                            .replaceAll('Exception: ', '');
                                      });
                                    }
                                  },
                            child: const Text('SOLICITAR'),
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
                setDialogState(
                    () => erroLeitura = 'Leia ou digite o código da etiqueta.');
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
                  style:
                      ElevatedButton.styleFrom(minimumSize: const Size(110, 42)),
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

  // Itens 6, 7 e 8: Caixa escura na busca do leitor, limite de 3 livros considerando em aberto/atraso, e prazo fixo de 7 dias
  Future _abrirModalNovoEmprestimo({Map? livroInicial}) async {
    final usuariosResp = await ApiService.listarUsuarios(empresa: _empresa);
    final livrosResp = await ApiService.listarLivros(empresa: _empresa);
    if (!mounted) return;

    final List leitoresAtivos = (usuariosResp is List ? usuariosResp : [])
        .where((u) => u['ativo'] == true)
        .toList();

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
          content: Text(
              'É necessário ter leitores ativos e exemplares disponíveis no acervo.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    Map? leitorSelecionado;
    int livrosJaEmAbertoLeitor = 0;
    final List exemplaresSelecionados = [];
    String buscaLeitor = '';
    String buscaExemplar = livroInicial != null
        ? (livroInicial['titulo'] ?? '').toString()
        : '';

    final leitorInputCtrl = TextEditingController();
    final exemplarInputCtrl = TextEditingController(text: buscaExemplar);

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
            final int limiteDisponivelLeitor = leitorSelecionado == null
                ? 3
                : (3 - livrosJaEmAbertoLeitor).clamp(0, 3);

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
              final titulo =
                  (item['livroTitulo'] ?? '').toString().toLowerCase();
              final codigo =
                  (item['exemplarId'] ?? '').toString().toLowerCase();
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
                    if (leitorSelecionado != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.person, color: Colors.white),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    leitorSelecionado!['nome'].toString(),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white),
                                  ),
                                  Text(
                                    'RA: ${leitorSelecionado!['ra'] ?? '-'} • Em aberto: $livrosJaEmAbertoLeitor/3 (Pode retirar até $limiteDisponivelLeitor)',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: limiteDisponivelLeitor == 0
                                            ? Colors.redAccent
                                            : Colors.amber.shade200),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Trocar leitor',
                              icon: const Icon(Icons.close,
                                  color: Colors.redAccent),
                              onPressed: () {
                                setModalState(() {
                                  leitorSelecionado = null;
                                  livrosJaEmAbertoLeitor = 0;
                                  buscaLeitor = '';
                                  leitorInputCtrl.clear();
                                  erroModal = null;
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
                        // Item 6: Caixa escura destacada quando o leitor aparece na pesquisa
                        Container(
                          constraints: const BoxConstraints(maxHeight: 150),
                          margin: const EdgeInsets.only(top: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: AppTheme.primaryColor, width: 1.5),
                          ),
                          child: leitoresFiltrados.isEmpty
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Text(
                                    'Nenhum leitor encontrado.',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                )
                              : ListView.builder(
                                  shrinkWrap: true,
                                  itemCount: leitoresFiltrados.length,
                                  itemBuilder: (_, idx) {
                                    final u = leitoresFiltrados[idx] as Map;
                                    final emAberto = ApiService
                                        .contarEmprestimosEmAbertoLeitor(
                                      empresa: _empresa,
                                      usuarioId: u['id'] as int?,
                                      usuarioNome: u['nome']?.toString(),
                                    );
                                    return ListTile(
                                      dense: true,
                                      leading: const Icon(Icons.person,
                                          size: 20, color: Colors.white),
                                      title: Text(
                                        u['nome'].toString(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      subtitle: Text(
                                        'RA: ${u['ra'] ?? '-'} | Em aberto: $emAberto/3',
                                        style: const TextStyle(
                                            color: Colors.white70),
                                      ),
                                      onTap: () {
                                        final vagas = (3 - emAberto).clamp(0, 3);
                                        setModalState(() {
                                          leitorSelecionado = u;
                                          livrosJaEmAbertoLeitor = emAberto;
                                          if (exemplaresSelecionados.length >
                                              vagas) {
                                            exemplaresSelecionados.removeRange(
                                                vagas,
                                                exemplaresSelecionados.length);
                                          }
                                          erroModal = vagas == 0
                                              ? 'Este leitor já possui 3 livros em aberto/atraso e não pode retirar mais.'
                                              : null;
                                        });
                                      },
                                    );
                                  },
                                ),
                        ),
                    ],
                    const SizedBox(height: 16),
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
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.green.shade100,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${exemplaresSelecionados.length} de $limiteDisponivelLeitor permitido(s)',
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
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.green.shade300),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.qr_code_2,
                                  color: Colors.green, size: 20),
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
                                  setModalState(() {
                                    exemplaresSelecionados.remove(ex);
                                    erroModal = null;
                                  });
                                },
                                child: const Icon(Icons.close,
                                    color: Colors.red, size: 20),
                              ),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 4),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: exemplarInputCtrl,
                            enabled: limiteDisponivelLeitor > 0,
                            decoration: const InputDecoration(
                              labelText: 'Pesquisar por Tombo ou Título',
                              hintText: 'Toque em um exemplar abaixo...',
                              prefixIcon: Icon(Icons.menu_book_outlined),
                            ),
                            onChanged: (v) =>
                                setModalState(() => buscaExemplar = v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 54,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(54, 54),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            onPressed: limiteDisponivelLeitor <= 0
                                ? null
                                : () async {
                                    if (exemplaresSelecionados.length >=
                                        limiteDisponivelLeitor) {
                                      setModalState(() => erroModal =
                                          'Limite atingido: este leitor pode retirar no máximo $limiteDisponivelLeitor livro(s) agora.');
                                      return;
                                    }
                                    final lido = await _abrirLeitorEtiqueta(
                                        exemplaresDisponiveis);
                                    if (lido != null) {
                                      final jaExiste = exemplaresSelecionados
                                          .any((e) =>
                                              e['exemplarId'] ==
                                              lido['exemplarId']);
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
                      ],
                    ),
                    if (buscaExemplar.trim().isNotEmpty &&
                        limiteDisponivelLeitor > 0)
                      Container(
                        constraints: const BoxConstraints(maxHeight: 150),
                        margin: const EdgeInsets.only(top: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: exemplaresFiltrados.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: Text(
                                  'Nenhum exemplar disponível encontrado.',
                                  style: TextStyle(color: Colors.white),
                                ),
                              )
                            : ListView.builder(
                                shrinkWrap: true,
                                itemCount: exemplaresFiltrados.length,
                                itemBuilder: (_, idx) {
                                  final item = exemplaresFiltrados[idx] as Map;
                                  return ListTile(
                                    dense: true,
                                    leading: const Icon(
                                        Icons.add_circle_outline,
                                        size: 20,
                                        color: Colors.white),
                                    title: Text(
                                      '${item['tombo']} — ${item['livroTitulo']}',
                                      style:
                                          const TextStyle(color: Colors.white),
                                    ),
                                    onTap: () {
                                      if (exemplaresSelecionados.length >=
                                          limiteDisponivelLeitor) {
                                        setModalState(() => erroModal =
                                            'Bloqueado: limite de 3 livros por aluno atingido (vagas disponíveis: $limiteDisponivelLeitor).');
                                        return;
                                      }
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

                    // Item 8: Prazo de devolução fixo em 7 dias (sem opção de selecionar)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 14),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.grey.shade400),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.calendar_today_outlined,
                              color: AppTheme.primaryColor),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Prazo de Devolução',
                                  style: TextStyle(
                                      fontSize: 12, color: Colors.black54),
                                ),
                                Text(
                                  '7 dias (Prazo único padrão)',
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.black87),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.lock_outline,
                              size: 18, color: Colors.black45),
                        ],
                      ),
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
                            onPressed:
                                salvando ? null : () => Navigator.pop(ctx),
                            child: const Text('CANCELAR'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: (salvando || limiteDisponivelLeitor <= 0)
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
                                            'Selecione pelo menos um exemplar físico.';
                                      });
                                      return;
                                    }

                                    setModalState(() {
                                      salvando = true;
                                      erroModal = null;
                                    });

                                    try {
                                      for (final ex in exemplaresSelecionados) {
                                        await ApiService
                                            .registrarEmprestimoBalcao(
                                          empresa: _empresa,
                                          leitor: leitorSelecionado!,
                                          livroId: ex['livroId'] as int,
                                          exemplarId: ex['exemplarId'] as int,
                                          operadorNome: _nomeUsuario,
                                          diasPrazo: 7,
                                        );
                                      }
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      await _carregarEmprestimos();
                                      if (mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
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
                                        erroModal = e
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

  Future _aprovarPedido(int emprestimoId) async {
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

  Future _recusarPedido(int emprestimoId) async {
    final motivoCtrl = TextEditingController();
    final formKey = GlobalKey();

    final motivo = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Recusar Solicitação de Empréstimo'),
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
              final fState = formKey.currentState as FormState?;
              if (fState != null && !fState.validate()) return;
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
        motivo: motivo.toString(),
      );
      await _carregarEmprestimos();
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

  // Item 9: Quando recusa a devolução, volta para o aluno como em aberto ('Ativo')
  Future _recusarDevolucaoOperador(Map emp) async {
    final motivoCtrl = TextEditingController();
    final formKey = GlobalKey();

    final motivo = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.report_problem, color: Colors.red),
            SizedBox(width: 8),
            Expanded(child: Text('Recusar Devolução')),
          ],
        ),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Obra: ${emp['livroTitulo']}'),
              Text('Tombo: ${emp['tombo']}'),
              const SizedBox(height: 12),
              TextFormField(
                controller: motivoCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Motivo da recusa (Obrigatório) *',
                  hintText:
                      'Ex: Exemplar entregue pertence a outra obra / páginas rasgadas',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'É obrigatório informar o motivo da recusa'
                    : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final fState = formKey.currentState as FormState?;
              if (fState != null && !fState.validate()) return;
              Navigator.pop(ctx, motivoCtrl.text.trim());
            },
            child: const Text('Confirmar Recusa'),
          ),
        ],
      ),
    );

    if (motivo == null) return;

    try {
      await ApiService.recusarDevolucao(
        emprestimoId: emp['id'] as int,
        operadorNome: _nomeUsuario,
        motivoRecusa: motivo.toString(),
      );
      await _carregarEmprestimos();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Devolução recusada! O empréstimo voltou como em aberto para o aluno.'),
            backgroundColor: Colors.orange,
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

  Future _confirmarDevolucao(Map emp) async {
    final diasAtraso = _calcularDiasAtraso(emp);
    final multaJaPaga = emp['multaPaga'] == true;

    if (diasAtraso > 0 && !multaJaPaga) {
      final multaPaga = await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.red.shade700),
              const SizedBox(width: 8),
              const Expanded(child: Text('Devolução em Atraso')),
            ],
          ),
          content: Text(
            'Este empréstimo está com $diasAtraso dia(s) de atraso. O pagamento da multa já foi realizado pelo leitor?',
          ),
          actions: [
            TextButton(
              style:
                  TextButton.styleFrom(foregroundColor: Colors.red.shade700),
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

      if (multaPaga != true) return;
    }

    if (!mounted) return;
    String estadoSelecionado = 'Disponivel';
    final obsCtrl = TextEditingController();

    final confirmar = await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: const Text('Aceitar Devolução e Vistoria'),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Obra: ${emp['livroTitulo']}'),
                  Text('Tombo: ${emp['tombo']}'),
                  Text('Leitor: ${emp['usuarioNome']}'),
                  const Divider(height: 20),
                  const Text(
                    'Estado físico em que o livro voltou *',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField(
                    value: estadoSelecionado,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'Disponivel',
                        child: Text('Bom estado (Disponível para acervo)'),
                      ),
                      DropdownMenuItem(
                        value: 'Danificado',
                        child: Text('Danificado (Enviar para Manutenção)'),
                      ),
                      DropdownMenuItem(
                        value: 'Perdido',
                        child: Text('Perdido / Extraviado (Baixa)'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(
                            () => estadoSelecionado = val.toString());
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: obsCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Observação da vistoria (opcional)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
              ),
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
          );
        },
      ),
    );

    if (confirmar != true) return;

    try {
      final resp = await ApiService.registrarDevolucao(
        emprestimoId: emp['id'] as int,
        estadoLivroDevolvido: estadoSelecionado,
        observacaoDevolucao: obsCtrl.text,
      );
      await _carregarEmprestimos();
      if (!mounted) return;

      final reservaNotificada = resp['reservaNotificada'] as Map?;
      if (reservaNotificada != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 6),
            content: Text(
              'Devolvido! Notificação enviada ao aluno ${reservaNotificada['usuarioNome']} (prazo de 2 dias para retirar).',
            ),
            backgroundColor: Colors.teal.shade800,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Devolução registrada com sucesso!'),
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

  Widget _buildCardMovimentacao(Map emp, {required bool isAbaDevolucao}) {
    final status = (emp['status'] ?? '').toString();
    final solDev = emp['solicitacaoDevolucao'] == true;
    final diasAtraso = _calcularDiasAtraso(emp);
    final atrasado = diasAtraso > 0;
    final multaPaga = emp['multaPaga'] == true;
    final renovacoes = (emp['renovacoes'] as num?)?.toInt() ?? 0;

    Color corBadge = Colors.grey;
    String textoBadge = status;
    if (status == 'Pendente') {
      corBadge = Colors.amber.shade800;
      textoBadge = 'Solicitação de Empréstimo';
    } else if (solDev && status == 'Ativo') {
      corBadge = Colors.deepOrange.shade700;
      textoBadge = 'Solicitação de Devolução';
    } else if (status == 'Ativo' && atrasado) {
      corBadge = Colors.red.shade700;
      textoBadge = 'Atrasado ($diasAtraso dia(s))';
    } else if (status == 'Ativo') {
      corBadge = Colors.blue.shade700;
      textoBadge = 'Emprestado (Em aberto)';
    } else if (status == 'Devolvido') {
      corBadge = Colors.green.shade700;
      textoBadge = 'Devolvido';
    } else if (status == 'Recusado') {
      corBadge = Colors.red.shade700;
      textoBadge = 'Recusado';
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: solDev && status == 'Ativo'
            ? BorderSide(color: Colors.deepOrange.shade300, width: 1.5)
            : BorderSide.none,
      ),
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
                    (emp['livroTitulo'] ?? '').toString(),
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: corBadge.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: corBadge.withValues(alpha: 0.5)),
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
            if (emp['tombo'] != null) Text('Exemplar (Tombo): ${emp['tombo']}'),
            if (status == 'Pendente')
              Text('Solicitado em: ${_formatarData(emp['dataSolicitacao'])}'),
            if (status == 'Ativo') ...[
              Text('Retirado em: ${_formatarData(emp['dataEmprestimo'])}'),
              Text(
                'Devolução prevista: ${_formatarData(emp['dataPrevistaDevolucao'])} • Renovações: $renovacoes/2',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: atrasado ? Colors.red.shade700 : Colors.black87,
                ),
              ),
              if (atrasado)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    multaPaga
                        ? 'Multa quitada (comprovante validado)'
                        : 'Multa em aberto: R\$ ${(diasAtraso * 2.0).toStringAsFixed(2).replaceAll('.', ',')} (R\$ 2,00/dia)',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: multaPaga
                          ? Colors.green.shade700
                          : Colors.red.shade800,
                    ),
                  ),
                ),
            ],
            if (status == 'Devolvido')
              Text('Devolvido em: ${_formatarData(emp['dataDevolucao'])}'),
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

            // Ações do Aluno
            if (!_isEquipe && status == 'Ativo') ...[
              const Divider(height: 18),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  if (atrasado && !multaPaga)
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.deepPurple,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _abrirModalComprovanteMulta(emp),
                      icon: const Icon(Icons.upload_file, size: 18),
                      label: const Text('Pagar Multa (Comprovante IA)'),
                    ),
                  if (!solDev)
                    OutlinedButton.icon(
                      onPressed: () => _solicitarDevolucaoPeloAluno(emp),
                      icon: const Icon(Icons.assignment_return, size: 18),
                      label: const Text('Solicitar Devolução'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _renovarEmprestimoLeitor(emp),
                    icon: const Icon(Icons.autorenew, size: 18),
                    label: const Text('Renovar (+7 dias)'),
                  ),
                ],
              ),
            ],

            // Ações da Equipe na Aba 1 (Empréstimos Pendentes)
            if (_isEquipe && !isAbaDevolucao && status == 'Pendente') ...[
              const Divider(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.red,
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: () => _recusarPedido(emp['id'] as int),
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('Recusar'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () => _aprovarPedido(emp['id'] as int),
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Aprovar Empréstimo'),
                  ),
                ],
              ),
            ],

            // Ações da Equipe na Aba 2 (Devoluções)
            if (_isEquipe && isAbaDevolucao && status == 'Ativo') ...[
              const Divider(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (solDev)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.red,
                        minimumSize: const Size(0, 40),
                      ),
                      onPressed: () => _recusarDevolucaoOperador(emp),
                      icon: const Icon(Icons.cancel_outlined, size: 18),
                      label: const Text('Recusar Devolução'),
                    ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () => _confirmarDevolucao(emp),
                    icon: const Icon(Icons.assignment_return, size: 18),
                    label: const Text('Aceitar Devolução'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final listaEmp = _listaAbaEmprestimos;
    final listaDev = _listaAbaDevolucoes;
    final pendentesEmp =
        listaEmp.where((e) => (e as Map)['status'] == 'Pendente').length;
    final pendentesDev = listaDev
        .where((e) => (e as Map)['solicitacaoDevolucao'] == true)
        .length;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
              _isEquipe ? 'Empréstimos e Devoluções' : 'Meus Empréstimos'),
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.amber,
            indicatorWeight: 3,
            tabs: [
              Tab(
                icon: const Icon(Icons.book_outlined),
                text: pendentesEmp > 0
                    ? 'Empréstimos ($pendentesEmp pend.)'
                    : 'Empréstimos',
              ),
              Tab(
                icon: const Icon(Icons.assignment_return_outlined),
                text: pendentesDev > 0
                    ? 'Devoluções ($pendentesDev solic.)'
                    : 'Devoluções',
              ),
            ],
          ),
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
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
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
            Expanded(
              child: _carregando
                  ? const Center(child: CircularProgressIndicator())
                  : TabBarView(
                      children: [
                        // ABA 1: EMPRÉSTIMOS
                        Column(
                          children: [
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 4),
                              child: Row(
                                children: ['Todos', 'Pendente', 'Ativo', 'Atrasados']
                                    .map((f) {
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ChoiceChip(
                                      label: Text(f),
                                      selected: _filtroStatus == f,
                                      onSelected: (_) =>
                                          setState(() => _filtroStatus = f),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                            const Divider(height: 1),
                            Expanded(
                              child: listaEmp.isEmpty
                                  ? const Center(
                                      child: Text(
                                          'Nenhum empréstimo encontrado nesta aba.'))
                                  : ListView.builder(
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 8, 16, 84),
                                      itemCount: listaEmp.length,
                                      itemBuilder: (_, idx) =>
                                          _buildCardMovimentacao(
                                        listaEmp[idx] as Map,
                                        isAbaDevolucao: false,
                                      ),
                                    ),
                            ),
                          ],
                        ),

                        // ABA 2: DEVOLUÇÕES
                        listaDev.isEmpty
                            ? const Center(
                                child: Text(
                                    'Nenhuma devolução ou empréstimo ativo para baixa.'))
                            : ListView.builder(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 8, 16, 84),
                                itemCount: listaDev.length,
                                itemBuilder: (_, idx) =>
                                    _buildCardMovimentacao(
                                  listaDev[idx] as Map,
                                  isAbaDevolucao: true,
                                ),
                              ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}