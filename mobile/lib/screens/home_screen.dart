import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../services/api_service.dart';
import 'acervo_screen.dart';
import 'cadastros_auxiliares_screen.dart';
import 'circulacao_screen.dart';
import 'dashboard_screen.dart';
import 'login_screen.dart';
import 'relatorios_screen.dart';
import 'reservas_screen.dart';
import 'usuarios_screen.dart';

class HomeScreen extends StatefulWidget {
  final Map usuarioLogado;

  const HomeScreen({
    super.key,
    required this.usuarioLogado,
  });

  @override
  State createState() => _HomeScreenState();
}

class _HomeScreenState extends State {
  HomeScreen get _widget => widget as HomeScreen;

  String get _nome => (_widget.usuarioLogado['nome'] ?? '').toString();
  String get _perfil =>
      (_widget.usuarioLogado['perfil'] ?? 'Usuario').toString();
  String get _empresa => (_widget.usuarioLogado['empresa'] ?? '').toString();

  bool get _isAdmin => _perfil == 'Admin';
  bool get _isGestor => _perfil == 'Gestor';
  bool get _isOperador => _perfil == 'Operador';
  bool get _isUsuario => _perfil == 'Usuario';

  Future _abrirNotificacoes() async {
    final notifs = await ApiService.listarNotificacoes(
      empresa: _empresa,
      usuarioNome: (_isAdmin || _isGestor || _isOperador) ? null : _nome,
    );
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.notifications_active, color: AppTheme.primaryColor),
            SizedBox(width: 8),
            Text('Notificações'),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: notifs.isEmpty
              ? const Text('Nenhuma notificação no momento.')
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: notifs.length,
                  separatorBuilder: (_, __) => const Divider(),
                  itemBuilder: (_, idx) {
                    final n = notifs[idx] as Map;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.notifications,
                          color: Colors.amber),
                      title: Text(
                        (n['titulo'] ?? '').toString(),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text((n['mensagem'] ?? '').toString()),
                    );
                  },
                ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(100, 40)),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List modulos = [
      {
        'titulo': 'Acervo da Biblioteca',
        'subtitulo': _isUsuario
            ? 'Consultar livros, disponibilidade e reservar'
            : 'Gerenciar livros, exemplares e tombos',
        'icone': Icons.menu_book_rounded,
        'cor': const Color(0xFF1A3A5C),
        'tela': AcervoScreen(usuarioLogado: _widget.usuarioLogado),
      },
      {
        'titulo': _isUsuario
            ? 'Meus Empréstimos'
            : 'Empréstimos e Devoluções',
        'subtitulo': _isUsuario
            ? 'Solicitar, renovar, devolver e quitar multas'
            : 'Balcão, solicitações e devoluções em abas',
        'icone': Icons.swap_horiz_rounded,
        'cor': const Color(0xFF2E7D32),
        'tela': CirculacaoScreen(usuarioLogado: _widget.usuarioLogado),
      },
      {
        'titulo': 'Lista de Reserva',
        'subtitulo': _isUsuario
            ? 'Acompanhar minhas reservas e prazo de retirada'
            : 'Visualizar fila de espera e reservar para leitores',
        'icone': Icons.bookmark_added_outlined,
        'cor': const Color(0xFFE65100),
        'tela': ReservasScreen(usuarioLogado: _widget.usuarioLogado),
      },
      if (_isAdmin || _isGestor || _isOperador)
        {
          'titulo': 'Cadastros Auxiliares',
          'subtitulo': 'Autores, categorias e editoras',
          'icone': Icons.category_outlined,
          'cor': const Color(0xFF6A1B9A),
          'tela': CadastrosAuxiliaresScreen(
            empresa: _empresa,
          ),
        },
      if (_isAdmin || _isGestor)
        {
          'titulo': 'Dashboard Gerencial',
          'subtitulo': 'Indicadores, atrasos e Analista IA',
          'icone': Icons.analytics_outlined,
          'cor': const Color(0xFF00695C),
          'tela': DashboardScreen(usuarioLogado: _widget.usuarioLogado),
        },
      if (_isAdmin || _isGestor)
        {
          'titulo': 'Relatórios',
          'subtitulo': 'Histórico completo e inventário do acervo',
          'icone': Icons.summarize_outlined,
          'cor': const Color(0xFF37474F),
          'tela': RelatoriosScreen(usuarioLogado: _widget.usuarioLogado),
        },
      if (_isAdmin || _isGestor)
        {
          'titulo': 'Usuários e Leitores',
          'subtitulo': 'Gerenciar alunos, operadores e permissões',
          'icone': Icons.people_alt_outlined,
          'cor': const Color(0xFFAD1457),
          'tela': UsuariosScreen(
            empresa: _empresa,
            perfilLogado: _perfil,
          ),
        },
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('NIA • Biblioteca'),
        actions: [
          IconButton(
            tooltip: 'Notificações',
            icon: const Icon(Icons.notifications_outlined),
            onPressed: _abrirNotificacoes,
          ),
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
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Olá, $_nome',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$_empresa • Perfil: $_perfil',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            ...modulos.map((m) {
              final mapa = m as Map;
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  leading: CircleAvatar(
                    backgroundColor:
                        (mapa['cor'] as Color).withValues(alpha: 0.14),
                    child: Icon(mapa['icone'] as IconData,
                        color: mapa['cor'] as Color),
                  ),
                  title: Text(
                    mapa['titulo'].toString(),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  subtitle: Text(mapa['subtitulo'].toString()),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => mapa['tela'] as Widget),
                    );
                  },
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}