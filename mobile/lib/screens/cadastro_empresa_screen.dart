import 'package:flutter/material.dart';
import '../services/api_service.dart';

class CadastroEmpresaScreen extends StatefulWidget {
  const CadastroEmpresaScreen({super.key});

  @override
  State<CadastroEmpresaScreen> createState() => _CadastroEmpresaScreenState();
}

class _CadastroEmpresaScreenState extends State<CadastroEmpresaScreen> {
  final _formKey = GlobalKey<FormState>();

  // Dados da Empresa (RF01)
  final _nomeEmpresaController = TextEditingController();
  final _cnpjController = TextEditingController();

  // Dados do Primeiro Administrador (RN02)
  final _nomeAdminController = TextEditingController();
  final _emailAdminController = TextEditingController();
  final _raAdminController = TextEditingController();
  final _cpfAdminController = TextEditingController();
  final _senhaController = TextEditingController();
  final _confirmarSenhaController = TextEditingController();

  bool _carregando = false;
  bool _ocultarSenha = true;

  @override
  void dispose() {
    _nomeEmpresaController.dispose();
    _cnpjController.dispose();
    _nomeAdminController.dispose();
    _emailAdminController.dispose();
    _raAdminController.dispose();
    _cpfAdminController.dispose();
    _senhaController.dispose();
    _confirmarSenhaController.dispose();
    super.dispose();
  }

  Future<void> _salvarCadastro() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _carregando = true);

    try {
      final resultado = await ApiService.cadastrarEmpresa(
        nomeEmpresa: _nomeEmpresaController.text,
        cnpj: _cnpjController.text,
        nomeAdmin: _nomeAdminController.text,
        emailAdmin: _emailAdminController.text,
        raAdmin: _raAdminController.text,
        cpfAdmin: _cpfAdminController.text,
        senhaAdmin: _senhaController.text,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(resultado['mensagem'] ?? 'Cadastro realizado com sucesso!'),
          backgroundColor: Colors.green.shade700,
        ),
      );

      Navigator.pop(context); // Volta para a tela de Login
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cadastrar Instituição')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Dados da Empresa / Instituição',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.primary,
                    ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nomeEmpresaController,
                decoration: const InputDecoration(
                  labelText: 'Nome da Instituição / Empresa *',
                  prefixIcon: Icon(Icons.business),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Informe o nome da empresa' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _cnpjController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'CNPJ (Opcional por enquanto)',
                  hintText: 'Somente números',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                validator: (v) {
                  if (v != null && v.trim().isNotEmpty) {
                    final digitos = v.replaceAll(RegExp(r'\D'), '');
                    if (digitos.length != 14) {
                      return 'Se informado, o CNPJ deve conter 14 dígitos';
                    }
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),
              Text(
                'Primeiro Usuário (Administrador)',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.primary,
                    ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Este usuário terá acesso total (Admin) para configurar perfis e acervo.',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nomeAdminController,
                decoration: const InputDecoration(
                  labelText: 'Nome Completo *',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Informe o nome do administrador' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailAdminController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'E-mail de Acesso *',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Informe o e-mail';
                  if (!v.contains('@')) return 'Informe um e-mail válido';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _raAdminController,
                      decoration: const InputDecoration(
                        labelText: 'RA / Código (Opcional)',
                        prefixIcon: Icon(Icons.numbers),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _cpfAdminController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'CPF (Opcional)',
                        prefixIcon: Icon(Icons.credit_card),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _senhaController,
                obscureText: _ocultarSenha,
                decoration: InputDecoration(
                  labelText: 'Senha *',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_ocultarSenha ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setState(() => _ocultarSenha = !_ocultarSenha),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.isEmpty) return 'Crie uma senha';
                  if (v.length < 6) return 'Mínimo de 6 caracteres';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirmarSenhaController,
                obscureText: _ocultarSenha,
                decoration: const InputDecoration(
                  labelText: 'Confirmar Senha *',
                  prefixIcon: Icon(Icons.lock_reset),
                ),
                validator: (v) {
                  if (v != _senhaController.text) return 'As senhas não coincidem';
                  return null;
                },
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _carregando ? null : _salvarCadastro,
                child: _carregando
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Text('Concluir Cadastro'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}