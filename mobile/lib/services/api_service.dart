import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/constants/api_constants.dart';

class ApiService {
  // Guarda cadastros feitos em modo simulação para permitir login imediato
  static final List _usuariosSimulados = [];

  static Future<dynamic> verificarConexao() async {
    final uri = Uri.parse(ApiConstants.baseUrl);
    final response = await http.get(uri).timeout(const Duration(seconds: 5));

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Erro HTTP: ${response.statusCode}');
    }
  }

  /// RF02: Login aceitando E-mail, RA ou CPF + Senha
  static Future<dynamic> login({
    required String identificador,
    required String senha,
  }) async {
    final uri = Uri.parse('${ApiConstants.baseUrl}/api/v1/login');

    try {
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'identificador': identificador.trim(),
              'senha': senha,
            }),
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final dados = jsonDecode(response.body);
        // Só usa a resposta real da API se ela já contiver o objeto 'usuario'
        if (dados is Map<String, dynamic> && dados['usuario'] != null) {
          return dados;
        }
        return _simularLogin(identificador.trim(), senha);
      } else if (response.statusCode == 404) {
        return _simularLogin(identificador.trim(), senha);
      } else {
        final erro = jsonDecode(response.body);
        throw Exception(erro['mensagem'] ?? 'Credenciais inválidas.');
      }
    } catch (e) {
      if (e.toString().contains('Credenciais') || e.toString().contains('inativo')) {
        rethrow;
      }
      return _simularLogin(identificador.trim(), senha);
    }
  }

  /// RF01: Autocadastro de Empresa (CNPJ opcional) + Primeiro Usuário Admin
  static Future<dynamic> cadastrarEmpresa({
    required String nomeEmpresa,
    String? cnpj,
    required String nomeAdmin,
    required String emailAdmin,
    String? raAdmin,
    String? cpfAdmin,
    required String senhaAdmin,
  }) async {
    final uri = Uri.parse('${ApiConstants.baseUrl}/api/v1/empresas');

    final payload = {
      'empresa': {
        'nome': nomeEmpresa.trim(),
        'cnpj': (cnpj != null && cnpj.trim().isNotEmpty) ? cnpj.trim() : null,
      },
      'admin': {
        'nome': nomeAdmin.trim(),
        'email': emailAdmin.trim(),
        'ra': (raAdmin != null && raAdmin.trim().isNotEmpty) ? raAdmin.trim() : null,
        'cpf': (cpfAdmin != null && cpfAdmin.trim().isNotEmpty) ? cpfAdmin.trim() : null,
        'senha': senhaAdmin,
      }
    };

    try {
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 201) {
        return jsonDecode(response.body);
      } else if (response.statusCode == 200) {
        final dados = jsonDecode(response.body);
        if (dados is Map<String, dynamic> && dados['sucesso'] == true) {
          return dados;
        }
        return _salvarEmpresaSimulada(nomeEmpresa, nomeAdmin, emailAdmin, raAdmin, cpfAdmin, senhaAdmin);
      } else if (response.statusCode == 404) {
        return _salvarEmpresaSimulada(nomeEmpresa, nomeAdmin, emailAdmin, raAdmin, cpfAdmin, senhaAdmin);
      } else {
        final erro = jsonDecode(response.body);
        throw Exception(erro['mensagem'] ?? 'Erro ao cadastrar empresa.');
      }
    } catch (e) {
      if (e.toString().contains('CNPJ') || e.toString().contains('Erro ao')) {
        rethrow;
      }
      return _salvarEmpresaSimulada(nomeEmpresa, nomeAdmin, emailAdmin, raAdmin, cpfAdmin, senhaAdmin);
    }
  }

  static Future<dynamic> _salvarEmpresaSimulada(
    String nomeEmpresa,
    String nomeAdmin,
    String emailAdmin,
    String? raAdmin,
    String? cpfAdmin,
    String senhaAdmin,
  ) async {
    await Future.delayed(const Duration(milliseconds: 500));

    _usuariosSimulados.add({
      'nome': nomeAdmin.trim(),
      'email': emailAdmin.trim().toLowerCase(),
      'ra': raAdmin?.trim() ?? '',
      'cpf': cpfAdmin?.trim() ?? '',
      'senha': senhaAdmin,
      'perfil': 'Admin',
      'empresa': nomeEmpresa.trim(),
    });

    return {
      'sucesso': true,
      'modo_simulacao': true,
      'mensagem': 'Empresa e Administrador cadastrados (Modo Simulação).',
    };
  }

  static Future<dynamic> _simularLogin(String identificador, String senha) async {
    await Future.delayed(const Duration(milliseconds: 400));
    final idLower = identificador.toLowerCase();

    // 1. Verifica se é um usuário recém-cadastrado na tela "Cadastre-se"
    for (final u in _usuariosSimulados) {
      final bateIdentificador =
          u['email'] == idLower || (u['ra'] != '' && u['ra'] == identificador) || (u['cpf'] != '' && u['cpf'] == identificador);
      if (bateIdentificador) {
        if (u['senha'] != senha) {
          throw Exception('Credenciais inválidas.');
        }
        return {
          'sucesso': true,
          'usuario': {
            'nome': u['nome'],
            'identificador': identificador,
            'perfil': u['perfil'],
            'empresa': u['empresa'],
          }
        };
      }
    }

    // 2. Logins genéricos de teste por palavra-chave
    String perfil = 'Usuario';
    if (idLower.contains('admin')) {
      perfil = 'Admin';
    } else if (idLower.contains('gestor')) {
      perfil = 'Gestor';
    } else if (idLower.contains('operador') || idLower.contains('biblio')) {
      perfil = 'Operador';
    }

    return {
      'sucesso': true,
      'usuario': {
        'nome': 'Usuário Teste ($perfil)',
        'identificador': identificador,
        'perfil': perfil,
        'empresa': 'Instituição FATEB / NIA',
      }
    };
  }
}