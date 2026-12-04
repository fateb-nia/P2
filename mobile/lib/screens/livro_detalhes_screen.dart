import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/validators.dart';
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
  List<String> _categoriasCadastradas = [];
  List<String> _autoresCadastrados = [];
  List<String> _editorasCadastradas = [];

  final List _statusEditaveis = ['Disponivel', 'Manutencao', 'Danificado', 'Perdido'];

  bool get _podeGerenciarAcervo =>
      widget.perfilLogado == 'Admin' ||
      widget.perfilLogado == 'Gestor' ||
      widget.perfilLogado == 'Operador';

  @override
  void initState() {
    super.initState();
    _livro = Map.from(widget.livro);
    _carregarAuxiliares();
  }

  Future<void> _carregarAuxiliares() async {
    final cats = await ApiService.listarAuxiliar(empresa: widget.empresa, tipo: 'categoria');
    final auts = await ApiService.listarAuxiliar(empresa: widget.empresa, tipo: 'autor');
    final eds = await ApiService.listarAuxiliar(empresa: widget.empresa, tipo: 'editora');
    if (mounted) {
      setState(() {
        _categoriasCadastradas =
            cats is List ? cats.map((e) => e['nome'].toString()).toList() : [];
        _autoresCadastrados =
            auts is List ? auts.map((e) => e['nome'].toString()).toList() : [];
        _editorasCadastradas =
            eds is List ? eds.map((e) => e['nome'].toString()).toList() : [];
      });
    }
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

  Widget _capaGrande(String? capaPath, {double largura = 72, double altura = 100}) {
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
      child: const Icon(Icons.menu_book, size: 36, color: AppTheme.primaryColor),
    );
  }

  Widget _linhaInfoNegrito(String titulo, String valor) {
    return RichText(
      text: TextSpan(
        style: TextStyle(fontSize: 14, color: Colors.grey.shade900),
        children: [
          TextSpan(
            text: '$titulo ',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          TextSpan(text: valor),
        ],
      ),
    );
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
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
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
                  child: const Text('SALVAR'),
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
    final isbnCtrl = TextEditingController(text: _livro['isbn'] ?? '');
    final anoCtrl = TextEditingController(text: _livro['ano'] ?? '');
    final nacionalidadeCtrl = TextEditingController(text: _livro['nacionalidade'] ?? '');
    final localizacaoCtrl = TextEditingController(text: _livro['localizacao'] ?? '');
    final sinopseCtrl = TextEditingController(text: _livro['sinopse'] ?? '');

    TextEditingController? autorInputCtrl;
    TextEditingController? categoriaInputCtrl;

    final List<String> autoresSelecionados =
        List<String>.from((_livro['autores'] as List?) ?? []);
    final List<String> categoriasSelecionadas =
        List<String>.from((_livro['categorias'] as List?) ?? []);
    String editoraSelecionada = (_livro['editora'] ?? '').toString();
    String? capaSelecionadaPath = _livro['capaPath']?.toString();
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

                      Row(
                        children: [
                          _capaGrande(capaSelecionadaPath, largura: 60, altura: 84),
                          const SizedBox(width: 14),
                          Expanded(
                            child: OutlinedButton.icon(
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
                              label: const Text('Alterar Foto da Capa'),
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
                            (v == null || v.trim().isEmpty) ? 'Informe o título' : null,
                      ),
                      const SizedBox(height: 12),

                      // AUTORES (limpa campo após adicionar)
                      Autocomplete<String>(
                        optionsBuilder: (val) {
                          final t = val.text.trim().toLowerCase();
                          return _autoresCadastrados.where((n) =>
                              !autoresSelecionados.contains(n) &&
                              (t.isEmpty || n.toLowerCase().contains(t)));
                        },
                        onSelected: (autor) {
                          setModalState(() {
                            if (!autoresSelecionados.contains(autor)) {
                              autoresSelecionados.add(autor);
                            }
                            autorInputCtrl?.clear();
                          });
                        },
                        fieldViewBuilder: (context, controller, focusNode, _) {
                          autorInputCtrl = controller;
                          return TextFormField(
                            controller: controller,
                            focusNode: focusNode,
                            decoration: const InputDecoration(
                              labelText: 'Adicionar Autor(es) *',
                              prefixIcon: Icon(Icons.person_add_alt_1_outlined),
                            ),
                          );
                        },
                      ),
                      if (autoresSelecionados.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          children: autoresSelecionados.map((a) {
                            return Chip(
                              label: Text(a, style: const TextStyle(fontSize: 12)),
                              onDeleted: () =>
                                  setModalState(() => autoresSelecionados.remove(a)),
                            );
                          }).toList(),
                        ),
                      ],
                      const SizedBox(height: 12),

                      // CATEGORIAS (limpa campo após adicionar)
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
                          });
                        },
                        fieldViewBuilder: (context, controller, focusNode, _) {
                          categoriaInputCtrl = controller;
                          return TextFormField(
                            controller: controller,
                            focusNode: focusNode,
                            decoration: const InputDecoration(
                              labelText: 'Adicionar Categoria(s) *',
                              prefixIcon: Icon(Icons.category_outlined),
                            ),
                          );
                        },
                      ),
                      if (categoriasSelecionadas.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          children: categoriasSelecionadas.asMap().entries.map((entry) {
                            final isPrincipal = entry.key == 0;
                            final cat = entry.value;
                            return Chip(
                              backgroundColor: isPrincipal ? Colors.amber.shade100 : null,
                              label: Text(
                                isPrincipal ? '$cat (Principal)' : cat,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isPrincipal ? FontWeight.bold : FontWeight.normal,
                                ),
                              ),
                              onDeleted: () =>
                                  setModalState(() => categoriasSelecionadas.remove(cat)),
                            );
                          }).toList(),
                        ),
                      ],
                      const SizedBox(height: 12),

                      // EDITORA
                      Autocomplete<String>(
                        initialValue: TextEditingValue(text: editoraSelecionada),
                        optionsBuilder: (val) {
                          final t = val.text.trim().toLowerCase();
                          return _editorasCadastradas
                              .where((e) => t.isEmpty || e.toLowerCase().contains(t));
                        },
                        onSelected: (ed) => editoraSelecionada = ed,
                        fieldViewBuilder: (context, controller, focusNode, _) {
                          return TextFormField(
                            controller: controller,
                            focusNode: focusNode,
                            onChanged: (v) => editoraSelecionada = v,
                            decoration: const InputDecoration(
                              labelText: 'Editora',
                              prefixIcon: Icon(Icons.apartment_outlined),
                            ),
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
                              decoration: const InputDecoration(
                                labelText: 'ISBN',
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
                        decoration: const InputDecoration(
                          labelText: 'País / Nacionalidade da Obra',
                          prefixIcon: Icon(Icons.public),
                        ),
                      ),
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: localizacaoCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Localização na Biblioteca / Obs',
                          prefixIcon: Icon(Icons.place_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: sinopseCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(labelText: 'Sinopse / Resumo'),
                      ),
                      const SizedBox(height: 20),

                      // BOTÕES CANCELAR (VERMELHO À ESQUERDA) E SALVAR (À DIREITA)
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
                                      if (!formKey.currentState!.validate()) return;
                                      if (autoresSelecionados.isEmpty ||
                                          categoriasSelecionadas.isEmpty) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(
                                            content: Text('Informe pelo menos um autor e uma categoria.'),
                                            backgroundColor: Colors.red,
                                          ),
                                        );
                                        return;
                                      }
                                      setModalState(() => salvando = true);
                                      try {
                                        await ApiService.editarLivro(
                                          id: _livro['id'],
                                          empresa: widget.empresa,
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
                              child: const Text('SALVAR'),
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

  Future<void> _selecionarStatusExemplar(int exemplarId, String novoStatus) async {
    if (novoStatus == 'Danificado' || novoStatus == 'Perdido') {
      final motivoCtrl = TextEditingController();
      final formKey = GlobalKey<FormState>();

      final motivoConfirmado = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Registrar Exemplar como $novoStatus'),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: motivoCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Motivo da ocorrência *',
                hintText: 'Descreva o dano ou motivo da perda...',
                prefixIcon: Icon(Icons.report_problem_outlined),
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'O motivo é obrigatório para continuar'
                  : null,
            ),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              onPressed: () => Navigator.pop(ctx, null),
              child: const Text('CANCELAR'),
            ),
            ElevatedButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                Navigator.pop(ctx, motivoCtrl.text.trim());
              },
              child: const Text('CONFIRMAR'),
            ),
          ],
        ),
      );

      if (motivoConfirmado == null || motivoConfirmado.isEmpty) return;

      await _executarMudancaStatus(exemplarId, novoStatus, motivo: motivoConfirmado);
    } else {
      await _executarMudancaStatus(exemplarId, novoStatus);
    }
  }

  Future<void> _executarMudancaStatus(
    int exemplarId,
    String novoStatus, {
    String? motivo,
  }) async {
    try {
      await ApiService.alterarStatusExemplar(
        livroId: _livro['id'],
        exemplarId: exemplarId,
        novoStatus: novoStatus,
        motivo: motivo,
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
    final List autores = (_livro['autores'] as List?) ?? [];
    final List categorias = (_livro['categorias'] as List?) ?? [];
    final localizacao = (_livro['localizacao'] ?? '').toString();
    final nacionalidade = (_livro['nacionalidade'] ?? '').toString();
    final isbn = (_livro['isbn'] ?? '').toString();
    final editora = (_livro['editora'] ?? '').toString();
    final ano = (_livro['ano'] ?? '').toString();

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
                        _capaGrande(_livro['capaPath']?.toString()),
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
                              const SizedBox(height: 6),
                              _linhaInfoNegrito('Autor(es):', autores.join(', ')),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  ...categorias.asMap().entries.map((entry) {
                                    final isPrincipal = entry.key == 0;
                                    return Chip(
                                      backgroundColor:
                                          isPrincipal ? Colors.amber.shade100 : null,
                                      label: Text(
                                        isPrincipal
                                            ? '${entry.value} (Principal)'
                                            : entry.value.toString(),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: isPrincipal
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                        ),
                                      ),
                                      visualDensity: VisualDensity.compact,
                                    );
                                  }),
                                  Chip(
                                    backgroundColor: disponiveis > 0
                                        ? Colors.green.shade50
                                        : Colors.red.shade50,
                                    label: Text(
                                      '$disponiveis de ${exemplares.length} disponíveis',
                                      style: TextStyle(
                                        fontSize: 11.5,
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

                    if (localizacao.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.blue.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.place, color: Colors.blue.shade800, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Localização: $localizacao',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue.shade900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    _linhaInfoNegrito('ISBN:', isbn.isEmpty ? 'Não informado' : isbn),
                    const SizedBox(height: 6),
                    RichText(
                      text: TextSpan(
                        style: TextStyle(fontSize: 14, color: Colors.grey.shade900),
                        children: [
                          const TextSpan(
                            text: 'Editora: ',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          TextSpan(text: editora.isEmpty ? '-' : editora),
                          const TextSpan(text: '  •  '),
                          const TextSpan(
                            text: 'Ano: ',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          TextSpan(text: ano.isEmpty ? '-' : ano),
                        ],
                      ),
                    ),
                    if (nacionalidade.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      _linhaInfoNegrito('País / Nacionalidade:', nacionalidade),
                    ],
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
                final motivo = (ex['motivo'] ?? '').toString();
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
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          status,
                          style: TextStyle(color: cor, fontWeight: FontWeight.w600),
                        ),
                        if (motivo.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              'Motivo: $motivo',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.red.shade800,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                      ],
                    ),
                    trailing: (_podeGerenciarAcervo && !emprestado)
                        ? PopupMenuButton<String>(
                            tooltip: 'Alterar status do exemplar',
                            icon: const Icon(Icons.more_vert),
                            onSelected: (novoStatus) =>
                                _selecionarStatusExemplar(ex['id'], novoStatus),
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