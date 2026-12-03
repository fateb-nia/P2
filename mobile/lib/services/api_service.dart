import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/constants/api_constants.dart';

class ApiService {
  static final List _usuariosSimulados = [
    {
      'id': 1,
      'nome': 'Ana Beatriz (Admin)',
      'email': 'admin@teste.com.br',
      'ra': '2026001',
      'cpf': '11122233344',
      'senha': 'admin1',
      'perfil': 'Admin',
      'empresa': 'Instituição FATEB / NIA',
      'ativo': true,
    },
    {
      'id': 2,
      'nome': 'Mariana Secretaria',
      'email': 'gestor@teste.com.br',
      'ra': '2026002',
      'cpf': '22233344455',
      'senha': '123456',
      'perfil': 'Gestor',
      'empresa': 'Instituição FATEB / NIA',
      'ativo': true,
    },
    {
      'id': 3,
      'nome': 'João Bibliotecário',
      'email': 'operador@teste.com.br',
      'ra': '2026003',
      'cpf': '33344455566',
      'senha': '123456',
      'perfil': 'Operador',
      'empresa': 'Instituição FATEB / NIA',
      'ativo': true,
    },
    {
      'id': 4,
      'nome': 'Carlos Aluno',
      'email': 'aluno@teste.com.br',
      'ra': '2026100',
      'cpf': '44455566677',
      'senha': '123456',
      'perfil': 'Usuario',
      'empresa': 'Instituição FATEB / NIA',
      'ativo': true,
    },
  ];

  static Future<dynamic> verificarConexao() async {
    final uri = Uri.parse(ApiConstants.baseUrl);
    final response = await http.get(uri).timeout(const Duration(seconds: 5));

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Erro HTTP: ${response.statusCode}');
    }
  }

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
        if (dados is Map && dados['usuario'] != null) {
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
      if (e.toString().contains('Credenciais') ||
          e.toString().contains('inativo') ||
          e.toString().contains('inválidos')) {
        rethrow;
      }
      return _simularLogin(identificador.trim(), senha);
    }
  }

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
        if (dados is Map && dados['sucesso'] == true) {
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

  static Future<dynamic> listarUsuarios({required String empresa}) async {
    final uri = Uri.parse('${ApiConstants.baseUrl}/api/v1/usuarios');
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final dados = jsonDecode(response.body);
        if (dados is Map && dados['usuarios'] != null) {
          return dados['usuarios'];
        }
      }
    } catch (_) {}

    await Future.delayed(const Duration(milliseconds: 250));
    return _usuariosSimulados
        .where((u) => u['empresa'] == empresa)
        .toList();
  }

  static Future<dynamic> cadastrarUsuario({
    required String empresa,
    required String nome,
    required String email,
    required String ra,
    required String cpf,
    required String perfil,
    required String senha,
  }) async {
    await Future.delayed(const Duration(milliseconds: 350));
    final raLimpo = ra.trim();
    if (raLimpo.isNotEmpty) {
      final raDuplicado = _usuariosSimulados.any(
        (u) => u['empresa'] == empresa && (u['ra'] ?? '').toString() == raLimpo,
      );
      if (raDuplicado) {
        throw Exception('Já existe um usuário com o RA "$raLimpo" nesta instituição.');
      }
    }

    final novoUsuario = {
      'id': _usuariosSimulados.length + 1,
      'nome': nome.trim(),
      'email': email.trim().toLowerCase(),
      'ra': raLimpo,
      'cpf': cpf.trim(),
      'senha': senha,
      'perfil': perfil,
      'empresa': empresa,
      'ativo': true,
    };
    _usuariosSimulados.add(novoUsuario);

    return {
      'sucesso': true,
      'mensagem': 'Usuário cadastrado com sucesso!',
      'usuario': novoUsuario,
    };
  }

  static Future<dynamic> editarUsuario({
    required int id,
    required String empresa,
    required String nome,
    required String email,
    required String ra,
    required String cpf,
    required String perfil,
    String? novaSenha,
  }) async {
    await Future.delayed(const Duration(milliseconds: 300));
    final raLimpo = ra.trim();

    if (raLimpo.isNotEmpty) {
      final raDuplicado = _usuariosSimulados.any(
        (u) =>
            u['id'] != id &&
            u['empresa'] == empresa &&
            (u['ra'] ?? '').toString() == raLimpo,
      );
      if (raDuplicado) {
        throw Exception('Já existe outro usuário com o RA "$raLimpo" nesta instituição.');
      }
    }

    for (final u in _usuariosSimulados) {
      if (u['id'] == id) {
        u['nome'] = nome.trim();
        u['email'] = email.trim().toLowerCase();
        u['ra'] = raLimpo;
        u['cpf'] = cpf.trim();
        u['perfil'] = perfil;
        if (novaSenha != null && novaSenha.trim().isNotEmpty) {
          u['senha'] = novaSenha.trim();
        }
        break;
      }
    }

    return {'sucesso': true, 'mensagem': 'Cadastro atualizado!'};
  }

  static Future<dynamic> alternarStatusUsuario({
    required int id,
    required bool ativo,
  }) async {
    await Future.delayed(const Duration(milliseconds: 200));
    for (final u in _usuariosSimulados) {
      if (u['id'] == id) {
        u['ativo'] = ativo;
        break;
      }
    }
    return {'sucesso': true};
  }

  static Future<dynamic> _salvarEmpresaSimulada(
    String nomeEmpresa,
    String nomeAdmin,
    String emailAdmin,
    String? raAdmin,
    String? cpfAdmin,
    String senhaAdmin,
  ) async {
    await Future.delayed(const Duration(milliseconds: 400));

    _usuariosSimulados.add({
      'id': _usuariosSimulados.length + 1,
      'nome': nomeAdmin.trim(),
      'email': emailAdmin.trim().toLowerCase(),
      'ra': raAdmin?.trim() ?? '',
      'cpf': cpfAdmin?.trim() ?? '',
      'senha': senhaAdmin,
      'perfil': 'Admin',
      'empresa': nomeEmpresa.trim(),
      'ativo': true,
    });

    return {
      'sucesso': true,
      'modo_simulacao': true,
      'mensagem': 'Empresa e Administrador cadastrados (Modo Simulação).',
    };
  }

  static Future<dynamic> _simularLogin(String identificador, String senha) async {
    await Future.delayed(const Duration(milliseconds: 350));
    final idLower = identificador.toLowerCase();

    for (final u in _usuariosSimulados) {
      final bateIdentificador = u['email'] == idLower ||
          (u['ra'] != '' && u['ra'] == identificador) ||
          (u['cpf'] != '' && u['cpf'] == identificador);
      if (bateIdentificador) {
        if (u['ativo'] == false) {
          throw Exception('Usuário inativo. Contate a administração.');
        }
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

    throw Exception('Usuário ou senha inválidos.');
  }
}