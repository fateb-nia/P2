import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../services/api_service.dart';

class LivroDetalhesScreen extends StatefulWidget {
  final Map livro;
  final String empresa;
  final String perfilLogado;

  const LivroDetalhesScreen({
    super.key,
    required this.livro,
    required this.empresa,
    required this.perfilLogado,
  });

  @override
  State<LivroDetalhesScreen> createState() => _LivroDetalhesScreenState();
}

class _LivroDetalhesScreenState extends State<LivroDetalhesScreen> {
  late Map _livro;
  final List _categorias = ['Tecnologia', 'Administração', 'Direito', 'Literatura', 'Outros'];
  final List _statusEditaveis = ['Disponivel', 'Manutencao', 'Danificado', 'Perdido'];

  bool get _podeGerenciarAcervo =>
      widget.perfilLogado == 'Admin' ||
      widget.perfilLogado == 'Gestor' ||
      widget.perfilLogado == 'Operador';

  @override
  void initState() {
    super.initState();
    _livro = Map.from(widget.livro);
  }

  Future<void> _recarregarLivro() async {
    final lista = await ApiService.listarLivros(empresa: widget.empresa);
    if (lista is List && mounted) {
      final atualizado = lista.firstWhere(
        (l) => l['id'] == _livro['id'],
        orElse: () => _livro,
      );
      setState(() {
        _livro = Map.from(atualizado);
      });
    }
  }

  void _abrirDialogNovoExemplar() {
    final tomboCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool salvando = false;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Text('Adicionar Exemplar Físico'),
              content: Form(
                key: formKey,
                child: TextFormField(
                  controller: tomboCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Código de Patrimônio / Tombo *',
                    hintText: 'Ex: PAT-009',
                    prefixIcon: Icon(Icons.qr_code),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Informe o código do tombo' : null,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: salvando ? null : () => Navigator.pop(ctx),
                  child: const Text('CANCELAR'),
                ),
                ElevatedButton(
                  onPressed: salvando
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          setDialogState(() => salvando = true);
                          try {
                            await ApiService.adicionarExemplar(
                              livroId: _livro['id'],
                              empresa: widget.empresa,
                              tombo: tomboCtrl.text,
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            await _recarregarLivro();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Exemplar adicionado ao acervo!'),
                                  backgroundColor: Colors.green,
                                ),
                              );
                            }
                          } catch (e) {
                            setDialogState(() => salvando = false);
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
                  child: const Text('ADICIONAR'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _abrirModalEditarLivro() {
    final formKey = GlobalKey<FormState>();
    final tituloCtrl = TextEditingController(text: _livro['titulo'] ?? '');
    final autorCtrl = TextEditingController(text: _livro['autor'] ?? '');
    final isbnCtrl = TextEditingController(text: _livro['isbn'] ?? '');
    final editoraCtrl = TextEditingController(text: _livro['editora'] ?? '');
    final anoCtrl = TextEditingController(text: _livro['ano'] ?? '');
    final sinopseCtrl = TextEditingController(text: _livro['sinopse'] ?? '');

    String categoriaSelecionada = (_livro['categoria'] ?? 'Outros').toString();
    if (!_categorias.contains(categoriaSelecionada)) {
      categoriaSelecionada = 'Outros';
    }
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
                        'Editar Dados da Obra',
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
                      TextFormField(
                        controller: autorCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Autor(es) *',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Informe o autor' : null,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: categoriaSelecionada,
                        decoration: const InputDecoration(
                          labelText: 'Categoria *',
                          prefixIcon: Icon(Icons.category_outlined),
                        ),
                        items: _categorias.map((c) {
                          return DropdownMenuItem<String>(
                            value: c.toString(),
                            child: Text(c.toString()),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setModalState(() => categoriaSelecionada = val);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: isbnCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'ISBN (único na empresa)',
                          prefixIcon: Icon(Icons.qr_code_2),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: editoraCtrl,
                              decoration: const InputDecoration(labelText: 'Editora'),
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
                        controller: sinopseCtrl,
                        maxLines: 3,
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
                                  await ApiService.editarLivro(
                                    id: _livro['id'],
                                    empresa: widget.empresa,
                                    titulo: tituloCtrl.text,
                                    autor: autorCtrl.text,
                                    isbn: isbnCtrl.text,
                                    editora: editoraCtrl.text,
                                    ano: anoCtrl.text,
                                    categoria: categoriaSelecionada,
                                    sinopse: sinopseCtrl.text,
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  await _recarregarLivro();
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Livro atualizado!'),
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
                        child: const Text('SALVAR ALTERAÇÕES'),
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

  Future<void> _mudarStatusExemplar(int exemplarId, String novoStatus) async {
    try {
      await ApiService.alterarStatusExemplar(
        livroId: _livro['id'],
        exemplarId: exemplarId,
        novoStatus: novoStatus,
      );
      await _recarregarLivro();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Status alterado para $novoStatus.')),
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

  Color _corStatus(String status) {
    switch (status) {
      case 'Disponivel':
        return Colors.green.shade700;
      case 'Emprestado':
        return Colors.orange.shade800;
      case 'Manutencao':
        return Colors.blue.shade700;
      case 'Danificado':
      case 'Perdido':
        return Colors.red.shade700;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final List exemplares = (_livro['exemplares'] as List?) ?? [];
    final disponiveis = exemplares.where((e) => e['status'] == 'Disponivel').length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalhes da Obra'),
        actions: [
          if (_podeGerenciarAcervo)
            IconButton(
              tooltip: 'Editar dados do livro',
              icon: const Icon(Icons.edit),
              onPressed: _abrirModalEditarLivro,
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 56,
                          height: 76,
                          decoration: BoxDecoration(
                            color: AppTheme.primaryColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.menu_book, size: 32, color: AppTheme.primaryColor),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _livro['titulo'] ?? '',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _livro['autor'] ?? '',
                                style: TextStyle(fontSize: 14, color: Colors.grey.shade800),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                children: [
                                  Chip(
                                    label: Text(
                                      _livro['categoria'] ?? 'Geral',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  Chip(
                                    backgroundColor:
                                        disponiveis > 0 ? Colors.green.shade50 : Colors.red.shade50,
                                    label: Text(
                                      '$disponiveis de ${exemplares.length} disponíveis',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: disponiveis > 0
                                            ? Colors.green.shade800
                                            : Colors.red.shade700,
                                      ),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    Text('ISBN: ${(_livro['isbn'] ?? '').toString().isEmpty ? 'Não informado' : _livro['isbn']}'),
                    const SizedBox(height: 4),
                    Text(
                      'Editora: ${(_livro['editora'] ?? '').toString().isEmpty ? '-' : _livro['editora']} • Ano: ${(_livro['ano'] ?? '').toString().isEmpty ? '-' : _livro['ano']}',
                    ),
                    if ((_livro['sinopse'] ?? '').toString().isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Sinopse',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _livro['sinopse'],
                        style: TextStyle(color: Colors.grey.shade800, height: 1.35),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Exemplares Físicos (Tombos)',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryColor,
                  ),
                ),
                if (_podeGerenciarAcervo)
                  TextButton.icon(
                    onPressed: _abrirDialogNovoExemplar,
                    icon: const Icon(Icons.add),
                    label: const Text('Adicionar'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (exemplares.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Nenhum exemplar físico cadastrado para este título.'),
                ),
              )
            else
              ...exemplares.map((ex) {
                final status = (ex['status'] ?? 'Disponivel').toString();
                final cor = _corStatus(status);
                final emprestado = status == 'Emprestado';

                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: Icon(Icons.qr_code_2, color: cor),
                    title: Text(
                      ex['tombo'] ?? '',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      status,
                      style: TextStyle(color: cor, fontWeight: FontWeight.w600),
                    ),
                    trailing: (_podeGerenciarAcervo && !emprestado)
                        ? PopupMenuButton<String>(
                            tooltip: 'Alterar status do exemplar',
                            icon: const Icon(Icons.more_vert),
                            onSelected: (novoStatus) => _mudarStatusExemplar(ex['id'], novoStatus),
                            itemBuilder: (_) => _statusEditaveis.map((st) {
                              return PopupMenuItem<String>(
                                value: st.toString(),
                                child: Text('Marcar como $st'),
                              );
                            }).toList(),
                          )
                        : null,
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}