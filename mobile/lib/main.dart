import 'package:flutter/material.dart';
import 'services/api_service.dart';

void main() {
  runApp(const BibliotecaNiaApp());
}

class BibliotecaNiaApp extends StatelessWidget {
  const BibliotecaNiaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Biblioteca NIA',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1E3A8A)),
        useMaterial3: true,
      ),
      home: const TesteConexaoScreen(),
    );
  }
}

class TesteConexaoScreen extends StatefulWidget {
  const TesteConexaoScreen({super.key});

  @override
  State<TesteConexaoScreen> createState() => _TesteConexaoScreenState();
}

class _TesteConexaoScreenState extends State<TesteConexaoScreen> {
  String _statusMensagem = 'Testando comunicação com a API...';
  bool _conectado = false;

  @override
  void initState() {
    super.initState();
    _testarApi();
  }

  Future<void> _testarApi() async {
    try {
      final dados = await ApiService.verificarConexao();
      setState(() {
        _conectado = true;
        _statusMensagem = 'Conectado!\nResposta: ${dados['mensagem']}';
      });
    } catch (e) {
      setState(() {
        _conectado = false;
        _statusMensagem = 'Falha na conexão com o Docker.\nDetalhe: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Biblioteca Virtual NIA')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _conectado ? Icons.check_circle : Icons.error_outline,
                color: _conectado ? Colors.green : Colors.red,
                size: 64,
              ),
              const SizedBox(height: 16),
              Text(
                _statusMensagem,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _testarApi,
                child: const Text('Testar Novamente'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}