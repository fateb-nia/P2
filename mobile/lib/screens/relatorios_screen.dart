import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../services/api_service.dart';

class RelatoriosScreen extends StatefulWidget {
  final Map usuarioLogado;

  const RelatoriosScreen({
    super.key,
    required this.usuarioLogado,
  });

  @override
  State createState() => _RelatoriosScreenState();
}

class _RelatoriosScreenState extends State {
  List _livros = [];
  List _emprestimos = [];
  bool _carregando = true;

  RelatoriosScreen get _widget => widget as RelatoriosScreen;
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
    final texto = iso.toString();
    if (texto.isEmpty) return '-';
    final dt = DateTime.tryParse(texto);
    if (dt == null) return '-';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Relatórios e Histórico'),
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.amber,
            tabs: [
              Tab(icon: Icon(Icons.history), text: 'Histórico Geral'),
              Tab(icon: Icon(Icons.menu_book), text: 'Inventário do Acervo'),
            ],
          ),
        ),
        body: _carregando
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  // ABA 1: HISTÓRICO GERAL (Sem null values)
                  _emprestimos.isEmpty
                      ? const Center(
                          child: Text('Nenhuma movimentação registrada.'))
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _emprestimos.length,
                          itemBuilder: (_, idx) {
                            final emp = _emprestimos[idx] as Map;
                            final status =
                                (emp['status'] ?? 'Ativo').toString();
                            final titulo =
                                (emp['livroTitulo'] ?? 'Livro').toString();
                            final leitor =
                                (emp['usuarioNome'] ?? 'Leitor').toString();
                            final ra = (emp['usuarioRa'] ?? '-').toString();
                            final tombo = (emp['tombo'] ?? '-').toString();

                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: ListTile(
                                leading: Icon(
                                  status == 'Devolvido'
                                      ? Icons.check_circle
                                      : Icons.swap_horiz,
                                  color: status == 'Devolvido'
                                      ? Colors.green
                                      : AppTheme.primaryColor,
                                ),
                                title: Text(
                                  titulo,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                                subtitle: Text(
                                  'Leitor: $leitor (RA: $ra) • Tombo: $tombo\n'
                                  'Status: $status • Retirada: ${_formatarData(emp['dataEmprestimo'])} • Devolução: ${_formatarData(emp['dataDevolucao'] ?? emp['dataPrevistaDevolucao'])}',
                                ),
                                isThreeLine: true,
                              ),
                            );
                          },
                        ),

                  // ABA 2: INVENTÁRIO DO ACERVO
                  _livros.isEmpty
                      ? const Center(child: Text('Nenhum livro no acervo.'))
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _livros.length,
                          itemBuilder: (_, idx) {
                            final livro = _livros[idx] as Map;
                            final exs = (livro['exemplares'] as List?) ?? [];
                            final disp = exs
                                .where((e) => e['status'] == 'Disponivel')
                                .length;
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: ListTile(
                                title: Text(
                                  (livro['titulo'] ?? '').toString(),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                                subtitle: Text(
                                  'ISBN: ${livro['isbn'] ?? '-'} • Editora: ${livro['editora'] ?? '-'}\n'
                                  'Exemplares: ${exs.length} total ($disp disponível(is))',
                                ),
                                isThreeLine: true,
                              ),
                            );
                          },
                        ),
                ],
              ),
      ),
    );
  }
}