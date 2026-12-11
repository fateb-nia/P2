import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import 'acervo_screen.dart';
import 'cadastros_auxiliares_screen.dart';
import 'circulacao_screen.dart';
import 'login_screen.dart';
import 'usuarios_screen.dart';

class HomeScreen extends StatelessWidget {
  final Map usuario;

  const HomeScreen({super.key, required this.usuario});

  Widget _tituloSecao(String texto) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8, left: 4),
      child: Text(
        texto,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.1,
          color: Colors.grey.shade700,
        ),
      ),
    );
  }

  Widget _cardModulo({
    required IconData icone,
    required String titulo,
    required String subtitulo,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.12),
          child: Icon(icone, color: AppTheme.primaryColor),
        ),
        title: Text(
          titulo,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(subtitulo),
        trailing: const Icon(Icons.chevron_right, color: AppTheme.primaryColor),
        onTap: onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nome = (usuario['nome'] ?? 'Usuário').toString();
    final perfil = (usuario['perfil'] ?? 'Usuario').toString();
    final empresa = (usuario['empresa'] ?? 'Instituição').toString();

    final isAdminOuGestor = perfil == 'Admin' || perfil == 'Gestor';

    return Scaffold(
      appBar: AppBar(
        title: Text(empresa),
        actions: [
          IconButton(
            tooltip: 'Sair',
            icon: const Icon(Icons.logout),
            onPressed: () {
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen()),
                (route) => false,
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppTheme.primaryColor,
                  child: Icon(Icons.person, color: Colors.white),
                ),
                title: Text(
                  nome,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text('Nível de Acesso: $perfil'),
              ),
            ),

            // SEÇÃO 1: CATÁLOGO E ACERVO
            _tituloSecao('CATÁLOGO / ACERVO'),
            _cardModulo(
              icone: Icons.menu_book,
              titulo: 'Acervo da Biblioteca',
              subtitulo: 'Consultar obras, exemplares e disponibilidade',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AcervoScreen(
                      usuarioLogado: usuario,
                    ),
                  ),
                );
              },
            ),

            // SEÇÃO 2: CIRCULAÇÃO
            _tituloSecao('CIRCULAÇÃO'),
            _cardModulo(
              icone: Icons.swap_horiz,
              titulo: perfil == 'Usuario'
                  ? 'Meus Empréstimos e Solicitações'
                  : 'Empréstimos e Devoluções',
              subtitulo: perfil == 'Usuario'
                  ? 'Solicitar obras, acompanhar prazos e histórico'
                  : 'Aprovar pedidos, registrar empréstimos e devoluções',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CirculacaoScreen(usuarioLogado: usuario),
                  ),
                );
              },
            ),

            // SEÇÃO 3: CADASTROS
            if (isAdminOuGestor) ...[
              _tituloSecao('CADASTROS'),
              _cardModulo(
                icone: Icons.manage_accounts,
                titulo: 'Usuários e Perfis',
                subtitulo: 'Cadastrar, editar e ativar membros da instituição',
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
              _cardModulo(
                icone: Icons.category_outlined,
                titulo: 'Categorias, Autores e Editoras',
                subtitulo: 'Cadastros auxiliares padronizados do acervo',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CadastrosAuxiliaresScreen(
                        empresa: empresa,
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}