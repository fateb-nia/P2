import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/validators.dart';
import '../services/api_service.dart';

class UsuariosScreen extends StatefulWidget {
  final String empresa;
  final String perfilLogado;

  const UsuariosScreen({
    super.key,
    required this.empresa,
    required this.perfilLogado,
  });

  @override
  State<UsuariosScreen> createState() => _UsuariosScreenState();
}

class _UsuariosScreenState extends State<UsuariosScreen> {
  List _todosUsuarios = [];
  bool _carregando = true;
  String _busca = '';
  String _filtroPerfil = 'Todos';

  final List _todosPerfisFiltro = ['Admin', 'Gestor', 'Operador', 'Usuario'];

  bool get _isAdminLogado => widget.perfilLogado == 'Admin';

  List get _perfisPermitidosCadastro {
    if (_isAdminLogado) {
      return ['Admin', 'Gestor', 'Operador', 'Usuario'];
    }
    return ['Gestor', 'Operador', 'Usuario'];
  }

  bool _podeGerenciarUsuario(Map usuario) {
    final perfilAlvo = (usuario['perfil'] ?? '').toString();
    if (perfilAlvo == 'Admin' && !_isAdminLogado) {
      return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    _carregarUsuarios();
  }

  Future<void> _carregarUsuarios() async {
    setState(() => _carregando = true);
    try {
      final lista = await ApiService.listarUsuarios(empresa: widget.empresa);
      if (mounted) {
        setState(() {
          _todosUsuarios = lista is List ? lista : [];
          _carregando = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _carregando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao carregar usuários: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  List get _usuariosFiltrados {
    return _todosUsuarios.where((u) {
      final nome = (u['nome'] ?? '').toString().toLowerCase();
      final email = (u['email'] ?? '').toString().toLowerCase();
      final ra = (u['ra'] ?? '').toString().toLowerCase();
      final perfil = (u['perfil'] ?? '').toString();

      final batePerfil = _filtroPerfil == 'Todos' || perfil == _filtroPerfil;
      final termo = _busca.trim().toLowerCase();
      final bateBusca = termo.isEmpty ||
          nome.contains(termo) ||
          email.contains(termo) ||
          ra.contains(termo);

      return batePerfil && bateBusca;
    }).toList();
  }

  Future<void> _alternarAtivo(Map usuario, bool novoValor) async {
    if (!_podeGerenciarUsuario(usuario)) return;

    await ApiService.alternarStatusUsuario(
      id: usuario['id'] ?? 0,
      ativo: novoValor,
    );
    setState(() {
      usuario['ativo'] = novoValor;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(novoValor ? 'Usuário ativado.' : 'Usuário inativado.'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _abrirModalUsuario({Map? usuarioEdicao}) {
    if (usuarioEdicao != null && !_podeGerenciarUsuario(usuarioEdicao)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Apenas usuários Admin podem editar cadastros de Admin.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final editando = usuarioEdicao != null;
    final formKey = GlobalKey<FormState>();
    final nomeCtrl = TextEditingController(text: usuarioEdicao?['nome'] ?? '');
    final emailCtrl = TextEditingController(text: usuarioEdicao?['email'] ?? '');
    final raCtrl = TextEditingController(text: usuarioEdicao?['ra'] ?? '');
    final cpfCtrl = TextEditingController(text: usuarioEdicao?['cpf'] ?? '');
    final senhaCtrl = TextEditingController(text: editando ? '' : '123456');

    final perfisDisponiveis = _perfisPermitidosCadastro;
    String perfilSelecionado = (usuarioEdicao?['perfil'] ?? 'Usuario').toString();
    if (!perfisDisponiveis.contains(perfilSelecionado)) {
      perfilSelecionado = 'Usuario';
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
                      Text(
                        editando ? 'Editar Usuário' : 'Novo Usuário na Instituição',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.empresa,
                        style: const TextStyle(fontSize: 13, color: Colors.grey),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        initialValue: perfilSelecionado,
                        decoration: const InputDecoration(
                          labelText: 'Perfil de Acesso *',
                          prefixIcon: Icon(Icons.badge_outlined),
                        ),
                        items: perfisDisponiveis.map((p) {
                          return DropdownMenuItem<String>(
                            value: p.toString(),
                            child: Text(p.toString()),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setModalState(() => perfilSelecionado = val);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: nomeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nome Completo *',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Informe o nome' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: raCtrl,
                        decoration: const InputDecoration(
                          labelText: 'RA / Matrícula (único na empresa) *',
                          prefixIcon: Icon(Icons.numbers),
                        ),
                        validator: Validators.ra,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: cpfCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'CPF (opcional)',
                          prefixIcon: Icon(Icons.credit_card),
                        ),
                        validator: (v) => Validators.cpf(v, obrigatorio: false),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'E-mail *',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                        validator: Validators.email,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: senhaCtrl,
                        decoration: InputDecoration(
                          labelText: editando
                              ? 'Nova Senha (deixe em branco para manter)'
                              : 'Senha Inicial (mín. 6 dígitos) *',
                          prefixIcon: const Icon(Icons.lock_outline),
                        ),
                        validator: (v) => Validators.senha(v, obrigatoria: !editando),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        onPressed: salvando
                            ? null
                            : () async {
                                if (!formKey.currentState!.validate()) return;
                                setModalState(() => salvando = true);
                                try {
                                  if (editando) {
                                    await ApiService.editarUsuario(
                                      id: usuarioEdicao['id'],
                                      empresa: widget.empresa,
                                      nome: nomeCtrl.text,
                                      email: emailCtrl.text,
                                      ra: raCtrl.text,
                                      cpf: cpfCtrl.text,
                                      perfil: perfilSelecionado,
                                      novaSenha: senhaCtrl.text,
                                    );
                                  } else {
                                    await ApiService.cadastrarUsuario(
                                      empresa: widget.empresa,
                                      nome: nomeCtrl.text,
                                      email: emailCtrl.text,
                                      ra: raCtrl.text,
                                      cpf: cpfCtrl.text,
                                      perfil: perfilSelecionado,
                                      senha: senhaCtrl.text,
                                    );
                                  }
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  await _carregarUsuarios();
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(editando
                                            ? 'Usuário atualizado com sucesso!'
                                            : 'Usuário cadastrado com sucesso!'),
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
                        child: salvando
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                            : Text(editando ? 'SALVAR ALTERAÇÕES' : 'SALVAR USUÁRIO'),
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

  Color _corPerfil(String perfil) {
    switch (perfil) {
      case 'Admin':
        return Colors.indigo;
      case 'Gestor':
        return Colors.teal;
      case 'Operador':
        return Colors.orange.shade800;
      default:
        return Colors.blueGrey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final lista = _usuariosFiltrados;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestão de Usuários'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirModalUsuario(),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add),
        label: const Text('Novo Usuário'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Buscar por nome, RA ou e-mail...',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (val) => setState(() => _busca = val),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: ['Todos', ..._todosPerfisFiltro].map((p) {
                final selecionado = _filtroPerfil == p;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(p.toString()),
                    selected: selecionado,
                    onSelected: (_) => setState(() => _filtroPerfil = p.toString()),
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
                    ? const Center(child: Text('Nenhum usuário encontrado.'))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 80),
                        itemCount: lista.length,
                        itemBuilder: (context, index) {
                          final u = lista[index] as Map;
                          final ativo = u['ativo'] != false;
                          final perfil = (u['perfil'] ?? 'Usuario').toString();
                          final podeGerenciar = _podeGerenciarUsuario(u);

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: _corPerfil(perfil).withValues(alpha: 0.15),
                                    child: Icon(Icons.person, color: _corPerfil(perfil)),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          u['nome'] ?? '',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                            decoration: ativo ? null : TextDecoration.lineThrough,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'RA: ${u['ra'] ?? '-'} •${u['email'] ?? ''}',
                                          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
                                        ),
                                        const SizedBox(height: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: _corPerfil(perfil).withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            perfil,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: _corPerfil(perfil),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (podeGerenciar) ...[
                                    IconButton(
                                      tooltip: 'Editar cadastro',
                                      icon: const Icon(Icons.edit_outlined, color: AppTheme.primaryColor),
                                      onPressed: () => _abrirModalUsuario(usuarioEdicao: u),
                                    ),
                                    Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: ativo ? Colors.green.shade50 : Colors.red.shade50,
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(
                                              color: ativo ? Colors.green.shade300 : Colors.red.shade300,
                                            ),
                                          ),
                                          child: Text(
                                            ativo ? 'ATIVO' : 'INATIVO',
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.bold,
                                              color: ativo ? Colors.green.shade800 : Colors.red.shade700,
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          height: 34,
                                          child: Switch(
                                            value: ativo,
                                            activeThumbColor: AppTheme.primaryColor,
                                            inactiveThumbColor: Colors.red.shade400,
                                            inactiveTrackColor: Colors.red.shade100,
                                            onChanged: (val) => _alternarAtivo(u, val),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ] else
                                    const Tooltip(
                                      message: 'Protegido (somente Admin)',
                                      child: Padding(
                                        padding: EdgeInsets.all(8.0),
                                        child: Icon(Icons.lock_outline, color: Colors.grey),
                                      ),
                                    ),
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