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
  final bool abrirEdicaoInicial;

  const LivroDetalhesScreen({
    super.key,
    required this.livro,
    required this.empresa,
    required this.perfilLogado,
    this.abrirEdicaoInicial = false,
  });

  @override
  State<LivroDetalhesScreen> createState() => _LivroDetalhesScreenState();
}

class _LivroDetalhesScreenState extends State<LivroDetalhesScreen> {
  late Map _livroAtual;

  bool get _podeEditarObra =>
      widget.perfilLogado == 'Admin' || widget.perfilLogado == 'Gestor';

  bool get _podeGerenciarExemplares =>
      widget.perfilLogado == 'Admin' ||
      widget.perfilLogado == 'Gestor' ||
      widget.perfilLogado == 'Operador';

  @override
  void initState() {
    super.initState();
    _livroAtual = Map.from(widget.livro);

    if (widget.abrirEdicaoInicial && _podeEditarObra) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _abrirModalEditarObra();
      });
    }
  }

  Future<void> _recarregarLivro() async {
    final livros = await ApiService.listarLivros(empresa: widget.empresa);
    if (livros is List && mounted) {
      for (final l in livros) {
        if (l['id'] == _livroAtual['id']) {
          setState(() => _livroAtual = Map.from(l));
          break;
        }
      }
    }
  }

  Widget _capaWidget(String? capaPath, {double largura = 90, double altura = 126}) {
    if (capaPath != null && capaPath.isNotEmpty && File(capaPath).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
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
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Icon(Icons.menu_book, size: 42, color: AppTheme.primaryColor),
    );
  }

  // ===========================================================================
  // MODAL EDITAR DADOS DA OBRA
  // ===========================================================================

  Future<void> _abrirModalEditarObra() async {
    final cats = await ApiService.listarAuxiliar(empresa: widget.empresa, tipo: 'categoria');
    final auts = await ApiService.listarAuxiliar(empresa: widget.empresa, tipo: 'autor');
    final eds = await ApiService.listarAuxiliar(empresa: widget.empresa, tipo: 'editora');
    if (!mounted) return;

    final List<String> categoriasCadastradas =
        cats is List ? cats.map((e) => e['nome'].toString()).toList() : [];
    final List autoresCadastrados = auts is List ? List.from(auts) : [];
    final List<String> editorasCadastradas =
        eds is List ? eds.map((e) => e['nome'].toString()).toList() : [];
    final nomesAutores = autoresCadastrados.map((a) => a['nome'].toString()).toList();

    final formKey = GlobalKey<FormState>();
    final tituloCtrl = TextEditingController(text: (_livroAtual['titulo'] ?? '').toString());
    final isbnCtrl = TextEditingController(text: (_livroAtual['isbn'] ?? '').toString());
    final anoCtrl = TextEditingController(text: (_livroAtual['ano'] ?? '').toString());
    final nacionalidadeCtrl =
        TextEditingController(text: (_livroAtual['nacionalidade'] ?? '').toString());
    final localizacaoCtrl =
        TextEditingController(text: (_livroAtual['localizacao'] ?? '').toString());
    final sinopseCtrl = TextEditingController(text: (_livroAtual['sinopse'] ?? '').toString());

    TextEditingController? autorInputCtrl;
    TextEditingController? categoriaInputCtrl;

    final List<String> autoresSelecionados =
        ((_livroAtual['autores'] as List?) ?? []).map((e) => e.toString()).toList();
    final List<String> categoriasSelecionadas =
        ((_livroAtual['categorias'] as List?) ?? []).map((e) => e.toString()).toList();
    String editoraSelecionada = (_livroAtual['editora'] ?? '').toString();
    String? capaSelecionadaPath = _livroAtual['capaPath']?.toString();
    bool salvando = false;
    String? mensagemErroModal;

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

                      // CAPA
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
                                      ? 'Adicionar Foto da Capa'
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

                      // AUTORES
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
                            }
                            autorInputCtrl?.clear();
                            mensagemErroModal = null;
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
                            validator: (_) => autoresSelecionados.isEmpty
                                ? 'Selecione pelo menos um autor'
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
                              onDeleted: () =>
                                  setModalState(() => autoresSelecionados.remove(a)),
                            );
                          }).toList(),
                        ),
                      ],
                      const SizedBox(height: 12),

                      // CATEGORIAS
                      Autocomplete<String>(
                        optionsBuilder: (val) {
                          final t = val.text.trim().toLowerCase();
                          return categoriasCadastradas.where((c) =>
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
                            validator: (_) => categoriasSelecionadas.isEmpty
                                ? 'Selecione pelo menos uma categoria'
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
                            final isPrincipal = entry.key == 0;
                            final cat = entry.value;
                            return Chip(
                              backgroundColor: isPrincipal ? Colors.amber.shade100 : null,
                              label: Text(
                                isPrincipal ? '$cat (Principal)' : cat,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight:
                                      isPrincipal ? FontWeight.bold : FontWeight.normal,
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
                          return editorasCadastradas
                              .where((e) => t.isEmpty || e.toLowerCase().contains(t));
                        },
                        onSelected: (ed) => setModalState(() => editoraSelecionada = ed),
                        fieldViewBuilder: (context, controller, focusNode, _) {
                          return TextFormField(
                            controller: controller,
                            focusNode: focusNode,
                            onChanged: (v) => editoraSelecionada = v,
                            decoration: const InputDecoration(
                              labelText: 'Editora *',
                              prefixIcon: Icon(Icons.apartment_outlined),
                            ),
                            validator: (val) {
                              final texto = (val ?? '').trim();
                              if (texto.isEmpty) return 'Selecione uma editora';
                              if (!editorasCadastradas.contains(texto)) {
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
                              decoration: const InputDecoration(
                                labelText: 'ISBN (opcional)',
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

                      if (mensagemErroModal != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          mensagemErroModal!,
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
                                      setModalState(() {
                                        salvando = true;
                                        mensagemErroModal = null;
                                      });
                                      try {
                                        await ApiService.editarLivro(
                                          id: _livroAtual['id'] as int,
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
                                              content: Text('Obra atualizada com sucesso!'),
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
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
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

  // ===========================================================================
  // GERENCIAMENTO DE EXEMPLARES (ADICIONAR / ALTERAR STATUS COM MOTIVO)
  // ===========================================================================

  Future<void> _abrirModalAdicionarExemplar() async {
    final tomboCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final tombo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Adicionar Novo Exemplar'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: tomboCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Código do Tombo / Patrimônio *',
              hintText: 'Ex: PAT-015',
              prefixIcon: Icon(Icons.qr_code),
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Informe o código do tombo' : null,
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
              Navigator.pop(ctx, tomboCtrl.text.trim());
            },
            child: const Text('ADICIONAR'),
          ),
        ],
      ),
    );

    if (tombo == null) return;

    try {
      await ApiService.adicionarExemplar(
        livroId: _livroAtual['id'] as int,
        empresa: widget.empresa,
        tombo: tombo,
      );
      await _recarregarLivro();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Exemplar adicionado com sucesso!'),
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

  Future<void> _alterarStatusExemplar(Map ex, String novoStatus) async {
    String? motivo;
    if (novoStatus == 'Danificado' || novoStatus == 'Perdido') {
      final motivoCtrl = TextEditingController();
      final formKey = GlobalKey<FormState>();

      motivo = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Registrar Exemplar como $novoStatus'),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: motivoCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Observação / Motivo obrigatório *',
                hintText: 'Descreva o ocorrido com o exemplar...',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'O motivo é obrigatório' : null,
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
              child: const Text('CONFIRMAR'),
            ),
          ],
        ),
      );

      if (motivo == null) return;
    }

    try {
      await ApiService.alterarStatusExemplar(
        livroId: _livroAtual['id'] as int,
        exemplarId: ex['id'] as int,
        novoStatus: novoStatus,
        motivo: motivo,
      );
      await _recarregarLivro();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Status do exemplar atualizado!'),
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
    final autores = ((_livroAtual['autores'] as List?) ?? []).join(', ');
    final categorias = ((_livroAtual['categorias'] as List?) ?? []).join(', ');
    final List exemplares = (_livroAtual['exemplares'] as List?) ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalhes da Obra'),
        actions: [
          if (_podeEditarObra)
            IconButton(
              tooltip: 'Editar Obra',
              icon: const Icon(Icons.edit),
              onPressed: _abrirModalEditarObra,
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // CABEÇALHO DA OBRA
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _capaWidget(_livroAtual['capaPath']?.toString()),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (_livroAtual['titulo'] ?? '').toString(),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Autor(es): $autores',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text('Editora: ${_livroAtual['editora'] ?? '-'}'),
                      Text('Ano: ${_livroAtual['ano'] ?? '-'}'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // FICHA TÉCNICA
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Categorias: $categorias'),
                    const SizedBox(height: 4),
                    Text('ISBN: ${(_livroAtual['isbn'] ?? '').toString().isNotEmpty ? _livroAtual['isbn'] : 'Não informado'}'),
                    const SizedBox(height: 4),
                    Text('País / Nacionalidade: ${(_livroAtual['nacionalidade'] ?? '').toString().isNotEmpty ? _livroAtual['nacionalidade'] : '-'}'),
                    const SizedBox(height: 4),
                    Text('Localização Física: ${(_livroAtual['localizacao'] ?? '').toString().isNotEmpty ? _livroAtual['localizacao'] : 'Não informada'}'),
                    if ((_livroAtual['sinopse'] ?? '').toString().isNotEmpty) ...[
                      const Divider(height: 18),
                      const Text(
                        'Sinopse:',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(_livroAtual['sinopse'].toString()),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // LISTA DE EXEMPLARES FÍSICOS
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Exemplares Físicos (${exemplares.length})',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryColor,
                  ),
                ),
                if (_podeGerenciarExemplares)
                  TextButton.icon(
                    onPressed: _abrirModalAdicionarExemplar,
                    icon: const Icon(Icons.add),
                    label: const Text('Novo Exemplar'),
                  ),
              ],
            ),
            const SizedBox(height: 6),

            ...exemplares.map((item) {
              final ex = item as Map;
              final status = (ex['status'] ?? 'Disponivel').toString();
              final motivo = (ex['motivo'] ?? '').toString();

              Color corStatus = Colors.green.shade700;
              if (status == 'Emprestado') corStatus = Colors.blue.shade700;
              if (status == 'Manutencao') corStatus = Colors.amber.shade800;
              if (status == 'Danificado' || status == 'Perdido') {
                corStatus = Colors.red.shade700;
              }

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.qr_code_2, color: AppTheme.primaryColor),
                  title: Text(
                    'Tombo: ${ex['tombo']}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Status: $status',
                        style: TextStyle(color: corStatus, fontWeight: FontWeight.w600),
                      ),
                      if (motivo.isNotEmpty)
                        Text(
                          'Obs: $motivo',
                          style: TextStyle(fontSize: 12, color: Colors.red.shade800),
                        ),
                    ],
                  ),
                  trailing: (_podeGerenciarExemplares && status != 'Emprestado')
                      ? PopupMenuButton<String>(
                          onSelected: (novo) => _alterarStatusExemplar(ex, novo),
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'Disponivel', child: Text('Disponível')),
                            PopupMenuItem(value: 'Manutencao', child: Text('Manutenção')),
                            PopupMenuItem(value: 'Danificado', child: Text('Danificado')),
                            PopupMenuItem(value: 'Perdido', child: Text('Perdido')),
                          ],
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