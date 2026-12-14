import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/validators.dart';
import '../services/api_service.dart';

class CadastroEmpresaScreen extends StatefulWidget {
  const CadastroEmpresaScreen({super.key});

  @override
  State<CadastroEmpresaScreen> createState() => _CadastroEmpresaScreenState();
}

class _CadastroEmpresaScreenState extends State<CadastroEmpresaScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nomeEmpresaCtrl = TextEditingController();
  final _cnpjCtrl = TextEditingController();
  final _nomeAdminCtrl = TextEditingController();
  final _emailAdminCtrl = TextEditingController();
  final _raAdminCtrl = TextEditingController();
  final _cpfAdminCtrl = TextEditingController();
  final _senhaAdminCtrl = TextEditingController();

  bool _carregando = false;
  bool _ocultarSenha = true;

  @override
  void dispose() {
    _nomeEmpresaCtrl.dispose();
    _cnpjCtrl.dispose();
    _nomeAdminCtrl.dispose();
    _emailAdminCtrl.dispose();
    _raAdminCtrl.dispose();
    _cpfAdminCtrl.dispose();
    _senhaAdminCtrl.dispose();
    super.dispose();
  }

  Future<void> _cadastrar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _carregando = true);

    try {
      final resposta = await ApiService.cadastrarEmpresaNomeado(
        nomeEmpresa: _nomeEmpresaCtrl.text,
        cnpj: _cnpjCtrl.text,
        nomeAdmin: _nomeAdminCtrl.text,
        emailAdmin: _emailAdminCtrl.text,
        raAdmin: _raAdminCtrl.text,
        cpfAdmin: _cpfAdminCtrl.text,
        senhaAdmin: _senhaAdminCtrl.text,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(resposta['mensagem'] ?? 'Empresa cadastrada com sucesso!'),
          backgroundColor: Colors.green.shade700,
        ),
      );

      Navigator.pop(context);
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
      appBar: AppBar(
        title: const Text('Cadastrar Instituição'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Dados da Instituição / Empresa',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryColor,
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nomeEmpresaCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nome da Instituição *',
                    prefixIcon: Icon(Icons.business),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Informe o nome da instituição' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _cnpjCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'CNPJ (opcional)',
                    hintText: 'Somente números (14 dígitos)',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  validator: Validators.cnpjOpcional,
                ),
                const SizedBox(height: 24),
                const Text(
                  'Administrador Principal (Admin)',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryColor,
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nomeAdminCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nome Completo *',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Informe o nome do administrador' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _emailAdminCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'E-mail *',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                  validator: Validators.email,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _raAdminCtrl,
                  decoration: const InputDecoration(
                    labelText: 'RA / Matrícula *',
                    prefixIcon: Icon(Icons.numbers),
                  ),
                  validator: Validators.ra,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _cpfAdminCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'CPF (opcional)',
                    prefixIcon: Icon(Icons.credit_card),
                  ),
                  validator: (v) => Validators.cpf(v, obrigatorio: false),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _senhaAdminCtrl,
                  obscureText: _ocultarSenha,
                  decoration: InputDecoration(
                    labelText: 'Senha de Acesso (mín. 6 dígitos) *',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(_ocultarSenha ? Icons.visibility : Icons.visibility_off),
                      onPressed: () => setState(() => _ocultarSenha = !_ocultarSenha),
                    ),
                  ),
                  validator: (v) => Validators.senha(v, obrigatoria: true),
                ),
                const SizedBox(height: 28),
                ElevatedButton(
                  onPressed: _carregando ? null : _cadastrar,
                  child: _carregando
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                        )
                      : const Text('CONCLUIR CADASTRO'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}