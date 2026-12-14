import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../services/api_service.dart';

class DashboardScreen extends StatefulWidget {
  final Map usuarioLogado;

  const DashboardScreen({
    super.key,
    required this.usuarioLogado,
  });

  @override
  State createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State {
  List _livros = [];
  List _emprestimos = [];
  bool _carregando = true;
  final _perguntaCtrl = TextEditingController();
  String _respostaIa = '';

  DashboardScreen get _widget => widget as DashboardScreen;
  String get _empresa => (_widget.usuarioLogado['empresa'] ?? '').toString();

  @override
  void initState() {
    super.initState();
    _carregarDados();
  }

  Future _carregarDados() async {
    setState(() => _carregando = true);
    final livros = await ApiService.listarLivros(empresa: _empresa);
    final emps = await ApiService.listarEmprestimos(empresa: _empresa);
    if (mounted) {
      setState(() {
        _livros = livros is List ? livros : [];
        _emprestimos = emps is List ? emps : [];
        _carregando = false;
      });
    }
  }

  String _formatarData(dynamic iso) {
    if (iso == null) return '-';
    final dt = DateTime.tryParse(iso.toString());
    if (dt == null) return '-';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  int _diasAtraso(Map emp) {
    if (emp['status'] != 'Ativo') return 0;
    final prev = DateTime.tryParse((emp['dataPrevistaDevolucao'] ?? '').toString());
    if (prev == null) return 0;
    final hoje = DateTime.now();
    final diff = DateTime(hoje.year, hoje.month, hoje.day)
        .difference(DateTime(prev.year, prev.month, prev.day))
        .inDays;
    return diff > 0 ? diff : 0;
  }

  // Item 14: Responde consultas sobre livros específicos, exemplares, resumos, indicações e status geral
  void _responderPerguntaIa(String pergunta) {
    final p = pergunta.trim().toLowerCase();
    if (p.isEmpty) return;

    // 1. Verifica se perguntou sobre algum livro específico do acervo
    for (final l in _livros) {
      final livro = l as Map;
      final titulo = (livro['titulo'] ?? '').toString();
      final tituloLower = titulo.toLowerCase();
      final palavrasChave =
          tituloLower.split(RegExp(r'[\s:,-]+')).where((w) => w.length >= 4);

      final mencionouLivro = tituloLower.contains(p) ||
          palavrasChave.any((palavra) => p.contains(palavra));

      if (mencionouLivro) {
        final exs = (livro['exemplares'] as List?) ?? [];
        final disp = exs.where((e) => e['status'] == 'Disponivel').length;
        final emp = exs.where((e) => e['status'] == 'Emprestado').length;
        final autores = ((livro['autores'] as List?) ?? []).join(', ');
        final local = (livro['localizacao'] ?? 'Não informada').toString();
        final sinopse = (livro['sinopse'] ?? '').toString();

        setState(() {
          if (p.contains('resumo') || p.contains('sinopse') || p.contains('sobre')) {
            _respostaIa =
                'Resumo de "$titulo" ($autores): $sinopse\nLocalização: $local • Disponíveis: $disp de ${exs.length} exemplar(es).';
          } else {
            _respostaIa =
                'O livro "$titulo" ($autores) possui ${exs.length} exemplar(es) cadastrado(s): $disp disponível(is) e $emp emprestado(s).\nLocalização: $local.';
          }
        });
        return;
      }
    }

    // 2. Pedido de indicação de livros
    if (p.contains('indic') || p.contains('sugest') || p.contains('recomenda')) {
      final disponiveis = _livros.where((l) {
        final exs = ((l as Map)['exemplares'] as List?) ?? [];
        return exs.any((e) => e['status'] == 'Disponivel');
      }).map((l) => '"${(l as Map)['titulo']}"').toList();

      setState(() {
        _respostaIa = disponiveis.isEmpty
            ? 'No momento não há exemplares disponíveis para indicação imediata.'
            : 'Indicações disponíveis para retirada imediata no acervo: ${disponiveis.join(', ')}.';
      });
      return;
    }

    // 3. Resumo geral da biblioteca
    int totalEx = 0;
    int totalDisp = 0;
    for (final l in _livros) {
      final exs = ((l as Map)['exemplares'] as List?) ?? [];
      totalEx += exs.length;
      totalDisp += exs.where((e) => e['status'] == 'Disponivel').length;
    }
    final ativos =
        _emprestimos.where((e) => (e as Map)['status'] == 'Ativo').toList();
    final atrasados = ativos.where((e) => _diasAtraso(e as Map) > 0).length;

    setState(() {
      _respostaIa =
          'Resumo em tempo real ($_empresa): ${_livros.length} títulos ($totalDisp/$totalEx exemplares disponíveis), ${ativos.length} emprestado(s) e $atrasados em atraso.';
    });
  }

  // Item 12: Modal detalhado de Exemplares Emprestados (com nome, RA, data empréstimo, data devolução e status atraso)
  void _abrirDetalhesEmprestados(List emprestimosAtivos) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.outbound_outlined, color: Colors.blue),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Exemplares Emprestados (${emprestimosAtivos.length})'),
            ),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: emprestimosAtivos.isEmpty
              ? const Text('Nenhum exemplar emprestado no momento.')
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: emprestimosAtivos.length,
                  separatorBuilder: (_, __) => const Divider(height: 16),
                  itemBuilder: (_, idx) {
                    final emp = emprestimosAtivos[idx] as Map;
                    final atraso = _diasAtraso(emp);
                    final emAtraso = atraso > 0;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                (emp['livroTitulo'] ?? '').toString(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14.5,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: emAtraso
                                    ? Colors.red.shade50
                                    : Colors.green.shade50,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: emAtraso
                                      ? Colors.red.shade400
                                      : Colors.green.shade400,
                                ),
                              ),
                              child: Text(
                                emAtraso
                                    ? 'Em atraso ($atraso dia(s))'
                                    : 'No prazo',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: emAtraso
                                      ? Colors.red.shade800
                                      : Colors.green.shade800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Leitor: ${emp['usuarioNome']} • RA: ${emp['usuarioRa'] ?? '-'}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text('Tombo: ${emp['tombo'] ?? '-'}'),
                        Text(
                          'Emprestado em: ${_formatarData(emp['dataEmprestimo'])} • Devolução prevista: ${_formatarData(emp['dataPrevistaDevolucao'])}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: emAtraso
                                ? Colors.red.shade700
                                : Colors.black87,
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(100, 40)),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  // Item 13: Modal de Todos os Exemplares com cores diferentes para DISPONÍVEL e EMPRESTADO
  void _abrirTodosExemplares(List todosExemplares) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.inventory_2_outlined,
                color: AppTheme.primaryColor),
            const SizedBox(width: 8),
            Expanded(
              child:
                  Text('Todos os Exemplares (Tombos) (${todosExemplares.length})'),
            ),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: todosExemplares.length,
            separatorBuilder: (_, __) => const Divider(height: 14),
            itemBuilder: (_, idx) {
              final item = todosExemplares[idx] as Map;
              final status = (item['status'] ?? 'Disponivel').toString();

              Color corTexto = Colors.green.shade800;
              Color corFundo = Colors.green.shade50;
              Color corBorda = Colors.green.shade300;
              String labelStatus = 'Disponível';

              if (status == 'Emprestado') {
                corTexto = Colors.blue.shade800;
                corFundo = Colors.blue.shade50;
                corBorda = Colors.blue.shade300;
                labelStatus = 'Emprestado';
              } else if (status != 'Disponivel') {
                corTexto = Colors.orange.shade900;
                corFundo = Colors.orange.shade50;
                corBorda = Colors.orange.shade300;
                labelStatus = status;
              }

              return Row(
                children: [
                  const Icon(Icons.qr_code_2, color: AppTheme.primaryColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (item['livroTitulo'] ?? '').toString(),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'Tombo: ${item['tombo']} • Local: ${item['localizacao']}',
                          style: TextStyle(
                              fontSize: 12, color: Colors.grey.shade700),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: corFundo,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: corBorda),
                    ),
                    child: Text(
                      labelStatus,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: corTexto,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(100, 40)),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List todosExemplares = [];
    int disponiveis = 0;

    for (final l in _livros) {
      final livro = l as Map;
      for (final ex in ((livro['exemplares'] as List?) ?? [])) {
        final mapaEx = ex as Map;
        if (mapaEx['status'] == 'Disponivel') disponiveis++;
        todosExemplares.add({
          'livroTitulo': livro['titulo'],
          'localizacao': livro['localizacao'] ?? '-',
          'tombo': mapaEx['tombo'],
          'status': mapaEx['status'],
        });
      }
    }

    final ativos =
        _emprestimos.where((e) => (e as Map)['status'] == 'Ativo').toList();
    final atrasados = ativos.where((e) => _diasAtraso(e as Map) > 0).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard Gerencial'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _carregarDados,
          ),
        ],
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _kpiCard(
                        titulo: 'Exemplares (Tombos)',
                        valor: '${todosExemplares.length}',
                        icone: Icons.inventory_2_outlined,
                        cor: AppTheme.primaryColor,
                        onTap: () => _abrirTodosExemplares(todosExemplares),
                      ),
                      _kpiCard(
                        titulo: 'Disponíveis',
                        valor: '$disponiveis',
                        icone: Icons.check_circle_outline,
                        cor: Colors.green.shade700,
                        onTap: () => _abrirTodosExemplares(todosExemplares),
                      ),
                      _kpiCard(
                        titulo: 'Emprestados',
                        valor: '${ativos.length}',
                        icone: Icons.outbound_outlined,
                        cor: Colors.blue.shade700,
                        onTap: () => _abrirDetalhesEmprestados(ativos),
                      ),
                      _kpiCard(
                        titulo: 'Em Atraso',
                        valor: '${atrasados.length}',
                        icone: Icons.warning_amber_rounded,
                        cor: Colors.red.shade700,
                        onTap: () => _abrirDetalhesEmprestados(atrasados),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Analista IA da Biblioteca
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.deepPurple.shade50,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.deepPurple.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.auto_awesome, color: Colors.deepPurple),
                            SizedBox(width: 8),
                            Text(
                              'Analista IA da Biblioteca (Tempo Real)',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.deepPurple,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _perguntaCtrl,
                          onSubmitted: _responderPerguntaIa,
                          decoration: InputDecoration(
                            hintText:
                                'Pergunte sobre exemplares, resumos ou indicações...',
                            filled: true,
                            fillColor: Colors.white,
                            suffixIcon: IconButton(
                              icon: const Icon(Icons.send,
                                  color: Colors.deepPurple),
                              onPressed: () =>
                                  _responderPerguntaIa(_perguntaCtrl.text),
                            ),
                          ),
                        ),
                        if (_respostaIa.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: Colors.deepPurple.shade200),
                            ),
                            child: Text(
                              _respostaIa,
                              style: const TextStyle(fontSize: 13.5),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _kpiCard({
    required String titulo,
    required String valor,
    required IconData icone,
    required Color cor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 175,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cor.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icone, color: cor),
            const SizedBox(height: 8),
            Text(
              valor,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: cor,
              ),
            ),
            Text(titulo, style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 4),
            Text(
              'Toque para ver detalhes',
              style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }
}