import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../services/api_service.dart';

class CadastrosAuxiliaresScreen extends StatefulWidget {
  final String empresa;

  const CadastrosAuxiliaresScreen({
    super.key,
    required this.empresa,
  });

  @override
  State<CadastrosAuxiliaresScreen> createState() => _CadastrosAuxiliaresScreenState();
}

class _CadastrosAuxiliaresScreenState extends State<CadastrosAuxiliaresScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List _categorias = [];
  List _autores = [];
  List _editoras = [];
  String _busca = '';
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() => setState(() {}));
    _carregarTudo();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _carregarTudo() async {
    setState(() => _carregando = true);
    final cats = await ApiService.listarAuxiliar(empresa: widget.empresa, tipo: 'categoria');
    final auts = await ApiService.listarAuxiliar(empresa: widget.empresa, tipo: 'autor');
    final eds = await ApiService.listarAuxiliar(empresa: widget.empresa, tipo: 'editora');
    if (mounted) {
      setState(() {
        _categorias = cats is List ? cats : [];
        _autores = auts is List ? auts : [];
        _editoras = eds is List ? eds : [];
        _carregando = false;
      });
    }
  }

  String get _tipoAtual {
    if (_tabController.index == 0) return 'categoria';
    if (_tabController.index == 1) return 'autor';
    return 'editora';
  }

  String get _tituloTipoAtual {
    if (_tabController.index == 0) return 'Categoria';
    if (_tabController.index == 1) return 'Autor';
    return 'Editora';
  }

  List get _listaAtual {
    List base;
    if (_tabController.index == 0) {
      base = _categorias;
    } else if (_tabController.index == 1) {
      base = _autores;
    } else {
      base = _editoras;
    }
    final termo = _busca.trim().toLowerCase();
    if (termo.isEmpty) return base;
    return base
        .where((i) =>
            (i['nome'] ?? '').toString().toLowerCase().contains(termo) ||
            (i['nacionalidade'] ?? '').toString().toLowerCase().contains(termo))
        .toList();
  }

  void _abrirDialogSalvar({Map? itemEdicao}) {
    final nomeCtrl = TextEditingController(text: itemEdicao?['nome'] ?? '');
    final nacionalidadeCtrl = TextEditingController(text: itemEdicao?['nacionalidade'] ?? '');
    final formKey = GlobalKey<FormState>();
    final isAutor = _tipoAtual == 'autor';
    bool salvando = false;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: Text(itemEdicao == null
                  ? 'Cadastrar $_tituloTipoAtual'
                  : 'Editar $_tituloTipoAtual'),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nomeCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: 'Nome ($_tituloTipoAtual) *',
                        prefixIcon: const Icon(Icons.edit_note),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Campo obrigatório' : null,
                    ),
                    if (isAutor) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: nacionalidadeCtrl,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Nacionalidade / País',
                          hintText: 'Ex: Brasil, Estados Unidos',
                          prefixIcon: Icon(Icons.public),
                        ),
                      ),
                    ],
                  ],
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
                            await ApiService.salvarAuxiliar(
                              empresa: widget.empresa,
                              tipo: _tipoAtual,
                              nome: nomeCtrl.text,
                              nacionalidade: isAutor ? nacionalidadeCtrl.text : null,
                              idEdicao: itemEdicao?['id'],
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            await _carregarTudo();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('$_tituloTipoAtual salvo com sucesso!'),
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

  @override
  Widget build(BuildContext context) {
    final lista = _listaAtual;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cadastros Auxiliares'),
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(icon: Icon(Icons.category_outlined), text: 'Categorias'),
            Tab(icon: Icon(Icons.person_outline), text: 'Autores'),
            Tab(icon: Icon(Icons.apartment_outlined), text: 'Editoras'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirDialogSalvar(),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: Text('Novo $_tituloTipoAtual'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Pesquisar $_tituloTipoAtual...',
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _busca = v),
            ),
          ),
          Expanded(
            child: _carregando
                ? const Center(child: CircularProgressIndicator())
                : lista.isEmpty
                    ? Center(child: Text('Nenhum registro de $_tituloTipoAtual encontrado.'))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 80),
                        itemCount: lista.length,
                        itemBuilder: (context, index) {
                          final item = lista[index] as Map;
                          final nac = (item['nacionalidade'] ?? '').toString();
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              title: Text(
                                item['nome'] ?? '',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: nac.isNotEmpty ? Text('País: $nac') : null,
                              trailing: IconButton(
                                icon: const Icon(Icons.edit_outlined, color: AppTheme.primaryColor),
                                onPressed: () => _abrirDialogSalvar(itemEdicao: item),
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