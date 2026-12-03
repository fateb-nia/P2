import 'package:flutter/material.dart';
import 'login_screen.dart';
import 'usuarios_screen.dart';
import '../core/theme/app_theme.dart';

class HomeScreen extends StatelessWidget {
  final Map<String, dynamic> usuario;

  const HomeScreen({super.key, required this.usuario});

  @override
  Widget build(BuildContext context) {
    final perfil = usuario['perfil'] ?? 'Usuario';
    final nome = usuario['nome'] ?? 'Usuário';
    final empresa = usuario['empresa'] ?? 'Biblioteca NIA';

    return Scaffold(
      appBar: AppBar(
        title: Text(empresa),
        actions: [
          IconButton(
            tooltip: 'Sair',
            icon: const Icon(Icons.logout),
            onPressed: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              );
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              elevation: 1,
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  child: const Icon(Icons.person, color: Colors.white),
                ),
                title: Text(nome, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('Nível de Acesso: $perfil'),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Módulos disponíveis para este perfil serão construídos nas próximas entregas:',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 12),
            if (perfil == 'Admin' || perfil == 'Gestor')
              Card(
                margin: const EdgeInsets.only(bottom: 12),
                elevation: 2,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  leading: CircleAvatar(
                    backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.12),
                    child: const Icon(Icons.manage_accounts, color: AppTheme.primaryColor),
                  ),
                  title: const Text(
                    'Gestão de Usuários e Perfis',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('Cadastrar, editar e ativar membros (EV2)'),
                  trailing: const Icon(Icons.chevron_right, color: AppTheme.primaryColor),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => UsuariosScreen(
                          empresa: empresa,
                          perfilLogado: perfil,
                        ),
                      ),
                    );
                  },
                ),
              ),
            const ListTile(
              leading: Icon(Icons.menu_book),
              title: Text('Consulta de Acervo e Livros (EV3)'),
            ),
            if (perfil == 'Operador' || perfil == 'Admin')
              const ListTile(
                leading: Icon(Icons.swap_horiz),
                title: Text('Balcão: Empréstimos e Confirmar Devoluções (EV4)'),
              ),
            if (perfil == 'Usuario')
              const ListTile(
                leading: Icon(Icons.assignment_return),
                title: Text('Meus Empréstimos / Solicitar Devolução (EV4)'),
              ),
          ],
        ),
      ),
    );
  }
}