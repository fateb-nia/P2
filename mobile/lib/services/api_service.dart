import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/constants/api_constants.dart';

class ApiService {
  // ===========================================================================
  // DADOS SIMULADOS EM MEMÓRIA (EV1, EV2, EV3 e EV4)
  // ===========================================================================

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

  static final List _categoriasSimuladas = [
    {'id': 1, 'empresa': 'Instituição FATEB / NIA', 'nome': 'Tecnologia'},
    {'id': 2, 'empresa': 'Instituição FATEB / NIA', 'nome': 'Administração'},
    {'id': 3, 'empresa': 'Instituição FATEB / NIA', 'nome': 'Direito'},
    {'id': 4, 'empresa': 'Instituição FATEB / NIA', 'nome': 'Literatura'},
    {'id': 5, 'empresa': 'Instituição FATEB / NIA', 'nome': 'Engenharia de Software'},
  ];

  static final List _autoresSimulados = [
    {'id': 1, 'empresa': 'Instituição FATEB / NIA', 'nome': 'Robert C. Martin', 'nacionalidade': 'Estados Unidos'},
    {'id': 2, 'empresa': 'Instituição FATEB / NIA', 'nome': 'Marco Tulio Valente', 'nacionalidade': 'Brasil'},
    {'id': 3, 'empresa': 'Instituição FATEB / NIA', 'nome': 'Idalberto Chiavenato', 'nacionalidade': 'Brasil'},
    {'id': 4, 'empresa': 'Instituição FATEB / NIA', 'nome': 'Machado de Assis', 'nacionalidade': 'Brasil'},
  ];

  static final List _editorasSimuladas = [
    {'id': 1, 'empresa': 'Instituição FATEB / NIA', 'nome': 'Alta Books'},
    {'id': 2, 'empresa': 'Instituição FATEB / NIA', 'nome': 'Independente'},
    {'id': 3, 'empresa': 'Instituição FATEB / NIA', 'nome': 'Manole'},
    {'id': 4, 'empresa': 'Instituição FATEB / NIA', 'nome': 'Companhia das Letras'},
  ];

  static final List _livrosSimulados = [
    {
      'id': 1,
      'empresa': 'Instituição FATEB / NIA',
      'titulo': 'Código Limpo: Habilidades Práticas do Agile Software',
      'autores': ['Robert C. Martin'],
      'isbn': '9788576082675',
      'editora': 'Alta Books',
      'ano': '2009',
      'nacionalidade': 'Estados Unidos',
      'categorias': ['Tecnologia', 'Engenharia de Software'],
      'localizacao': 'Corredor 2, Coluna 3, Prateleira 5',
      'capaPath': null,
      'sinopse': 'Guia essencial sobre boas práticas de escrita, leitura e refatoração de código de software.',
      'exemplares': [
        {'id': 101, 'tombo': 'PAT-001', 'status': 'Disponivel', 'motivo': null},
        {'id': 102, 'tombo': 'PAT-002', 'status': 'Disponivel', 'motivo': null},
        {'id': 103, 'tombo': 'PAT-003', 'status': 'Emprestado', 'motivo': null},
      ],
    },
    {
      'id': 2,
      'empresa': 'Instituição FATEB / NIA',
      'titulo': 'Engenharia de Software Moderna',
      'autores': ['Marco Tulio Valente'],
      'isbn': '9786500019506',
      'editora': 'Independente',
      'ano': '2020',
      'nacionalidade': 'Brasil',
      'categorias': ['Engenharia de Software', 'Tecnologia'],
      'localizacao': 'Corredor 2, Coluna 1, Prateleira 2',
      'capaPath': null,
      'sinopse': 'Princípios e práticas atuais de desenvolvimento, requisitos, arquitetura e testes de sistemas.',
      'exemplares': [
        {'id': 201, 'tombo': 'PAT-004', 'status': 'Disponivel', 'motivo': null},
        {'id': 202, 'tombo': 'PAT-005', 'status': 'Manutencao', 'motivo': null},
      ],
    },
    {
      'id': 3,
      'empresa': 'Instituição FATEB / NIA',
      'titulo': 'Administração: Teoria, Processo e Prática',
      'autores': ['Idalberto Chiavenato'],
      'isbn': '9788520445501',
      'editora': 'Manole',
      'ano': '2014',
      'nacionalidade': 'Brasil',
      'categorias': ['Administração'],
      'localizacao': 'Corredor 1, Coluna 4, Prateleira 1',
      'capaPath': null,
      'sinopse': 'Fundamentos clássicos e contemporâneos da gestão organizacional e liderança.',
      'exemplares': [
        {'id': 301, 'tombo': 'PAT-006', 'status': 'Emprestado', 'motivo': null},
      ],
    },
    {
      'id': 4,
      'empresa': 'Instituição FATEB / NIA',
      'titulo': 'Dom Casmurro',
      'autores': ['Machado de Assis'],
      'isbn': '9788535910663',
      'editora': 'Companhia das Letras',
      'ano': '1899',
      'nacionalidade': 'Brasil',
      'categorias': ['Literatura'],
      'localizacao': 'Corredor 4, Coluna 2, Prateleira 3',
      'capaPath': null,
      'sinopse': 'Clássico da literatura brasileira narrado por Bento Santiago sobre memória e ciúme.',
      'exemplares': [
        {'id': 401, 'tombo': 'PAT-007', 'status': 'Disponivel', 'motivo': null},
        {'id': 402, 'tombo': 'PAT-008', 'status': 'Disponivel', 'motivo': null},
      ],
    },
  ];

  // ===========================================================================
  // EV4: EMPRÉSTIMOS E CIRCULAÇÃO SIMULADOS EM MEMÓRIA
  // ===========================================================================

  static final List _emprestimosSimulados = [
    {
      'id': 1,
      'empresa': 'Instituição FATEB / NIA',
      'usuarioId': 4,
      'usuarioNome': 'Carlos Aluno',
      'usuarioRa': '2026100',
      'livroId': 1,
      'livroTitulo': 'Código Limpo: Habilidades Práticas do Agile Software',
      'exemplarId': 103,
      'tombo': 'PAT-003',
      'status': 'Ativo',
      'dataSolicitacao': DateTime.now().subtract(const Duration(days: 3)).toIso8601String(),
      'dataEmprestimo': DateTime.now().subtract(const Duration(days: 3)).toIso8601String(),
      'dataPrevistaDevolucao': DateTime.now().add(const Duration(days: 4)).toIso8601String(),
      'dataDevolucao': null,
      'operadorAprovacao': 'João Bibliotecário',
      'observacao': null,
    },
    {
      'id': 2,
      'empresa': 'Instituição FATEB / NIA',
      'usuarioId': 4,
      'usuarioNome': 'Carlos Aluno',
      'usuarioRa': '2026100',
      'livroId': 3,
      'livroTitulo': 'Administração: Teoria, Processo e Prática',
      'exemplarId': 301,
      'tombo': 'PAT-006',
      'status': 'Ativo',
      'dataSolicitacao': DateTime.now().subtract(const Duration(days: 10)).toIso8601String(),
      'dataEmprestimo': DateTime.now().subtract(const Duration(days: 10)).toIso8601String(),
      'dataPrevistaDevolucao': DateTime.now().subtract(const Duration(days: 3)).toIso8601String(),
      'dataDevolucao': null,
      'operadorAprovacao': 'João Bibliotecário',
      'observacao': null,
    },
    {
      'id': 3,
      'empresa': 'Instituição FATEB / NIA',
      'usuarioId': 4,
      'usuarioNome': 'Carlos Aluno',
      'usuarioRa': '2026100',
      'livroId': 4,
      'livroTitulo': 'Dom Casmurro',
      'exemplarId': null,
      'tombo': null,
      'status': 'Pendente',
      'dataSolicitacao': DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
      'dataEmprestimo': null,
      'dataPrevistaDevolucao': null,
      'dataDevolucao': null,
      'operadorAprovacao': null,
      'observacao': 'Solicitado pelo aplicativo',
    },
  ];

  static Map? _buscarPrimeiro(List lista, bool Function(Map) teste) {
    for (final item in lista) {
      final mapa = item as Map;
      if (teste(mapa)) return mapa;
    }
    return null;
  }

  // ===========================================================================
  // EV1: CONEXÃO, LOGIN E AUTOCADASTRO DE EMPRESA
  // ===========================================================================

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

  // ===========================================================================
  // EV2: GESTÃO DE USUÁRIOS E PERFIS
  // ===========================================================================

  static Future<dynamic> listarUsuarios({required String empresa}) async {
    await Future.delayed(const Duration(milliseconds: 200));
    return _usuariosSimulados.where((u) => u['empresa'] == empresa).toList();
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
    await Future.delayed(const Duration(milliseconds: 250));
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
    return {'sucesso': true, 'usuario': novoUsuario};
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
    await Future.delayed(const Duration(milliseconds: 250));
    final raLimpo = ra.trim();

    if (raLimpo.isNotEmpty) {
      final raDuplicado = _usuariosSimulados.any(
        (u) => u['id'] != id && u['empresa'] == empresa && (u['ra'] ?? '').toString() == raLimpo,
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
    return {'sucesso': true};
  }

  static Future<dynamic> alternarStatusUsuario({
    required int id,
    required bool ativo,
  }) async {
    await Future.delayed(const Duration(milliseconds: 150));
    for (final u in _usuariosSimulados) {
      if (u['id'] == id) {
        u['ativo'] = ativo;
        break;
      }
    }
    return {'sucesso': true};
  }

  // ===========================================================================
  // EV3: CADASTROS AUXILIARES (CATEGORIAS, AUTORES, EDITORAS)
  // ===========================================================================

  static List _listaAuxiliarPorTipo(String tipo) {
    if (tipo == 'categoria') return _categoriasSimuladas;
    if (tipo == 'autor') return _autoresSimulados;
    return _editorasSimuladas;
  }

  static Future<dynamic> listarAuxiliar({
    required String empresa,
    required String tipo,
  }) async {
    await Future.delayed(const Duration(milliseconds: 150));
    final lista = _listaAuxiliarPorTipo(tipo);
    return lista.where((item) => item['empresa'] == empresa).toList();
  }

  static Future<dynamic> salvarAuxiliar({
    required String empresa,
    required String tipo,
    required String nome,
    String? nacionalidade,
    int? idEdicao,
  }) async {
    await Future.delayed(const Duration(milliseconds: 200));
    final nomeLimpo = nome.trim();
    final lista = _listaAuxiliarPorTipo(tipo);

    final duplicado = lista.any(
      (item) =>
          item['empresa'] == empresa &&
          item['id'] != idEdicao &&
          (item['nome'] ?? '').toString().toLowerCase() == nomeLimpo.toLowerCase(),
    );

    if (duplicado) {
      throw Exception('Já existe um registro com o nome "$nomeLimpo".');
    }

    if (idEdicao != null) {
      for (final item in lista) {
        if (item['id'] == idEdicao) {
          item['nome'] = nomeLimpo;
          if (tipo == 'autor') {
            item['nacionalidade'] = (nacionalidade ?? '').trim();
          }
          break;
        }
      }
    } else {
      final novoItem = {
        'id': DateTime.now().millisecondsSinceEpoch,
        'empresa': empresa,
        'nome': nomeLimpo,
      };
      if (tipo == 'autor') {
        novoItem['nacionalidade'] = (nacionalidade ?? '').trim();
      }
      lista.add(novoItem);
    }

    return {'sucesso': true};
  }

  // ===========================================================================
  // EV3: CATÁLOGO E ACERVO DE LIVROS / EXEMPLARES
  // ===========================================================================

  static Future<dynamic> listarLivros({required String empresa}) async {
    await Future.delayed(const Duration(milliseconds: 200));
    return _livrosSimulados.where((l) => l['empresa'] == empresa).toList();
  }

  static Future<dynamic> cadastrarLivro({
    required String empresa,
    required String titulo,
    required List<String> autores,
    required String isbn,
    required String editora,
    required String ano,
    required String nacionalidade,
    required List<String> categorias,
    required String localizacao,
    String? capaPath,
    required String sinopse,
    required String tomboInicial,
    int quantidadeExemplares = 1,
  }) async {
    await Future.delayed(const Duration(milliseconds: 250));
    final isbnLimpo = isbn.replaceAll(RegExp(r'[^0-9Xx]'), '').toUpperCase();

    if (isbnLimpo.isNotEmpty) {
      final isbnDuplicado = _livrosSimulados.any(
        (l) => l['empresa'] == empresa && (l['isbn'] ?? '').toString() == isbnLimpo,
      );
      if (isbnDuplicado) {
        throw Exception('Já existe um livro cadastrado com o ISBN "$isbnLimpo" nesta instituição.');
      }
    }

    final tomboBase = tomboInicial.trim().toUpperCase();
    final List exemplares = [];

    for (int i = 0; i < quantidadeExemplares; i++) {
      final codigoTombo = quantidadeExemplares == 1 ? tomboBase : '$tomboBase-${i + 1}';

      for (final l in _livrosSimulados) {
        if (l['empresa'] == empresa) {
          final listaEx = (l['exemplares'] as List?) ?? [];
          if (listaEx.any((e) => (e['tombo'] ?? '').toString().toUpperCase() == codigoTombo)) {
            throw Exception('O código de tombo "$codigoTombo" já está em uso no acervo.');
          }
        }
      }

      exemplares.add({
        'id': DateTime.now().millisecondsSinceEpoch + i,
        'tombo': codigoTombo,
        'status': 'Disponivel',
        'motivo': null,
      });
    }

    final novoLivro = {
      'id': _livrosSimulados.length + 1,
      'empresa': empresa,
      'titulo': titulo.trim(),
      'autores': List<String>.from(autores),
      'isbn': isbnLimpo,
      'editora': editora.trim(),
      'ano': ano.trim(),
      'nacionalidade': nacionalidade.trim(),
      'categorias': List<String>.from(categorias),
      'localizacao': localizacao.trim(),
      'capaPath': capaPath,
      'sinopse': sinopse.trim(),
      'exemplares': exemplares,
    };

    _livrosSimulados.add(novoLivro);
    return {'sucesso': true, 'livro': novoLivro};
  }

  static Future<dynamic> editarLivro({
    required int id,
    required String empresa,
    required String titulo,
    required List<String> autores,
    required String isbn,
    required String editora,
    required String ano,
    required String nacionalidade,
    required List<String> categorias,
    required String localizacao,
    String? capaPath,
    required String sinopse,
  }) async {
    await Future.delayed(const Duration(milliseconds: 250));
    final isbnLimpo = isbn.replaceAll(RegExp(r'[^0-9Xx]'), '').toUpperCase();

    if (isbnLimpo.isNotEmpty) {
      final isbnDuplicado = _livrosSimulados.any(
        (l) => l['id'] != id && l['empresa'] == empresa && (l['isbn'] ?? '').toString() == isbnLimpo,
      );
      if (isbnDuplicado) {
        throw Exception('Já existe outro livro com o ISBN "$isbnLimpo" nesta instituição.');
      }
    }

    for (final l in _livrosSimulados) {
      if (l['id'] == id) {
        l['titulo'] = titulo.trim();
        l['autores'] = List<String>.from(autores);
        l['isbn'] = isbnLimpo;
        l['editora'] = editora.trim();
        l['ano'] = ano.trim();
        l['nacionalidade'] = nacionalidade.trim();
        l['categorias'] = List<String>.from(categorias);
        l['localizacao'] = localizacao.trim();
        l['capaPath'] = capaPath;
        l['sinopse'] = sinopse.trim();
        break;
      }
    }
    return {'sucesso': true};
  }

  static Future<dynamic> adicionarExemplar({
    required int livroId,
    required String empresa,
    required String tombo,
  }) async {
    await Future.delayed(const Duration(milliseconds: 200));
    final tomboLimpo = tombo.trim().toUpperCase();

    for (final l in _livrosSimulados) {
      if (l['empresa'] == empresa) {
        final listaEx = (l['exemplares'] as List?) ?? [];
        if (listaEx.any((e) => (e['tombo'] ?? '').toString().toUpperCase() == tomboLimpo)) {
          throw Exception('O código de patrimônio "$tomboLimpo" já está em uso nesta instituição.');
        }
      }
    }

    for (final l in _livrosSimulados) {
      if (l['id'] == livroId) {
        (l['exemplares'] as List).add({
          'id': DateTime.now().millisecondsSinceEpoch,
          'tombo': tomboLimpo,
          'status': 'Disponivel',
          'motivo': null,
        });
        break;
      }
    }
    return {'sucesso': true};
  }

  static Future<dynamic> alterarStatusExemplar({
    required int livroId,
    required int exemplarId,
    required String novoStatus,
    String? motivo,
  }) async {
    await Future.delayed(const Duration(milliseconds: 200));
    final precisaMotivo = novoStatus == 'Danificado' || novoStatus == 'Perdido';
    if (precisaMotivo && (motivo == null || motivo.trim().isEmpty)) {
      throw Exception('É obrigatório informar o motivo para marcar como $novoStatus.');
    }

    for (final l in _livrosSimulados) {
      if (l['id'] == livroId) {
        for (final ex in (l['exemplares'] as List)) {
          if (ex['id'] == exemplarId) {
            if (ex['status'] == 'Emprestado') {
              throw Exception('Não é possível alterar manualmente um exemplar que está emprestado.');
            }
            ex['status'] = novoStatus;
            ex['motivo'] = precisaMotivo ? motivo!.trim() : null;
            break;
          }
        }
        break;
      }
    }
    return {'sucesso': true};
  }

  // ===========================================================================
  // EV4: CIRCULAÇÃO (EMPRÉSTIMOS, APROVAÇÃO E DEVOLUÇÕES)
  // ===========================================================================

  static Future<dynamic> listarEmprestimos({
    required String empresa,
    String? usuarioNomeFiltro,
  }) async {
    await Future.delayed(const Duration(milliseconds: 200));
    return _emprestimosSimulados.where((emp) {
      final mesmaEmpresa = emp['empresa'] == empresa;
      if (!mesmaEmpresa) return false;
      if (usuarioNomeFiltro != null && usuarioNomeFiltro.isNotEmpty) {
        return emp['usuarioNome'] == usuarioNomeFiltro;
      }
      return true;
    }).toList();
  }

  static Future<dynamic> solicitarEmprestimo({
    required String empresa,
    required Map usuario,
    required int livroId,
    String? observacao,
  }) async {
    await Future.delayed(const Duration(milliseconds: 200));

    final livro = _buscarPrimeiro(
      _livrosSimulados,
      (l) => l['id'] == livroId && l['empresa'] == empresa,
    );
    if (livro == null) {
      throw Exception('Livro não encontrado.');
    }

    final List exemplares = (livro['exemplares'] as List?) ?? [];
    final temDisponivel = exemplares.any((e) => e['status'] == 'Disponivel');
    if (!temDisponivel) {
      throw Exception('Não há exemplares disponíveis de "${livro['titulo']}" no momento.');
    }

    final nomeUsuario = (usuario['nome'] ?? '').toString();
    final jaPossuiAtivoOuPendente = _emprestimosSimulados.any(
      (emp) =>
          emp['empresa'] == empresa &&
          emp['usuarioNome'] == nomeUsuario &&
          emp['livroId'] == livroId &&
          (emp['status'] == 'Pendente' || emp['status'] == 'Ativo'),
    );
    if (jaPossuiAtivoOuPendente) {
      throw Exception(
          'Você já possui uma solicitação pendente ou empréstimo ativo de "${livro['titulo']}".');
    }

    final regUsuario = _buscarPrimeiro(
          _usuariosSimulados,
          (u) => u['nome'] == nomeUsuario && u['empresa'] == empresa,
        ) ??
        {'id': usuario['id'] ?? 0, 'ra': ''};

    final novoPedido = {
      'id': DateTime.now().millisecondsSinceEpoch + livroId,
      'empresa': empresa,
      'usuarioId': regUsuario['id'],
      'usuarioNome': nomeUsuario,
      'usuarioRa': regUsuario['ra'] ?? '',
      'livroId': livro['id'],
      'livroTitulo': livro['titulo'],
      'exemplarId': null,
      'tombo': null,
      'status': 'Pendente',
      'dataSolicitacao': DateTime.now().toIso8601String(),
      'dataEmprestimo': null,
      'dataPrevistaDevolucao': null,
      'dataDevolucao': null,
      'operadorAprovacao': null,
      'observacao': (observacao != null && observacao.trim().isNotEmpty)
          ? observacao.trim()
          : 'Solicitado pelo aplicativo',
    };

    _emprestimosSimulados.insert(0, novoPedido);
    return {'sucesso': true, 'emprestimo': novoPedido};
  }

  static Future<dynamic> aprovarSolicitacaoEmprestimo({
    required int emprestimoId,
    required String operadorNome,
    int diasPrazo = 7,
  }) async {
    await Future.delayed(const Duration(milliseconds: 250));

    final emp = _buscarPrimeiro(
      _emprestimosSimulados,
      (e) => e['id'] == emprestimoId,
    );
    if (emp == null || emp['status'] != 'Pendente') {
      throw Exception('Solicitação não encontrada ou já processada.');
    }

    final livro = _buscarPrimeiro(
      _livrosSimulados,
      (l) => l['id'] == emp['livroId'],
    );
    if (livro == null) {
      throw Exception('Obra não encontrada no acervo.');
    }

    final List exemplares = (livro['exemplares'] as List?) ?? [];
    Map? exemplarLivre;
    for (final ex in exemplares) {
      if (ex['status'] == 'Disponivel') {
        exemplarLivre = ex as Map;
        break;
      }
    }

    if (exemplarLivre == null) {
      throw Exception('Nenhum exemplar disponível no momento para aprovar este pedido.');
    }

    exemplarLivre['status'] = 'Emprestado';
    emp['exemplarId'] = exemplarLivre['id'];
    emp['tombo'] = exemplarLivre['tombo'];
    emp['status'] = 'Ativo';
    emp['dataEmprestimo'] = DateTime.now().toIso8601String();
    emp['dataPrevistaDevolucao'] =
        DateTime.now().add(Duration(days: diasPrazo)).toIso8601String();
    emp['operadorAprovacao'] = operadorNome;

    return {'sucesso': true};
  }

  static Future<dynamic> recusarSolicitacaoEmprestimo({
    required int emprestimoId,
    required String operadorNome,
    required String motivo,
  }) async {
    await Future.delayed(const Duration(milliseconds: 200));
    if (motivo.trim().isEmpty) {
      throw Exception('Informe o motivo da recusa.');
    }

    final emp = _buscarPrimeiro(
      _emprestimosSimulados,
      (e) => e['id'] == emprestimoId,
    );
    if (emp == null || emp['status'] != 'Pendente') {
      throw Exception('Solicitação não encontrada ou já processada.');
    }

    emp['status'] = 'Recusado';
    emp['operadorAprovacao'] = operadorNome;
    emp['observacao'] = 'Recusado: ${motivo.trim()}';
    return {'sucesso': true};
  }

  static Future<dynamic> registrarEmprestimoBalcao({
    required String empresa,
    required Map leitor,
    required int livroId,
    required int exemplarId,
    required String operadorNome,
    int diasPrazo = 7,
  }) async {
    await Future.delayed(const Duration(milliseconds: 200));

    final livro = _buscarPrimeiro(
      _livrosSimulados,
      (l) => l['id'] == livroId && l['empresa'] == empresa,
    );
    if (livro == null) {
      throw Exception('Obra não encontrada.');
    }

    final List exemplares = (livro['exemplares'] as List?) ?? [];
    Map? exemplar;
    for (final ex in exemplares) {
      if (ex['id'] == exemplarId) {
        exemplar = ex as Map;
        break;
      }
    }

    if (exemplar == null || exemplar['status'] != 'Disponivel') {
      throw Exception('O exemplar selecionado não está mais disponível.');
    }

    exemplar['status'] = 'Emprestado';

    final agora = DateTime.now();
    final novoEmprestimo = {
      'id': agora.millisecondsSinceEpoch + exemplarId,
      'empresa': empresa,
      'usuarioId': leitor['id'],
      'usuarioNome': leitor['nome'],
      'usuarioRa': leitor['ra'] ?? '',
      'livroId': livro['id'],
      'livroTitulo': livro['titulo'],
      'exemplarId': exemplar['id'],
      'tombo': exemplar['tombo'],
      'status': 'Ativo',
      'dataSolicitacao': agora.toIso8601String(),
      'dataEmprestimo': agora.toIso8601String(),
      'dataPrevistaDevolucao': agora.add(Duration(days: diasPrazo)).toIso8601String(),
      'dataDevolucao': null,
      'operadorAprovacao': operadorNome,
      'observacao': 'Retirada registrada pela equipe',
    };

    _emprestimosSimulados.insert(0, novoEmprestimo);
    return {'sucesso': true, 'emprestimo': novoEmprestimo};
  }

  static Future<dynamic> registrarDevolucao({
    required int emprestimoId,
    String? observacaoDevolucao,
  }) async {
    await Future.delayed(const Duration(milliseconds: 250));

    final emp = _buscarPrimeiro(
      _emprestimosSimulados,
      (e) => e['id'] == emprestimoId,
    );
    if (emp == null || emp['status'] != 'Ativo') {
      throw Exception('Empréstimo ativo não encontrado.');
    }

    for (final l in _livrosSimulados) {
      if (l['id'] == emp['livroId']) {
        for (final ex in (l['exemplares'] as List)) {
          if (ex['id'] == emp['exemplarId']) {
            ex['status'] = 'Disponivel';
            break;
          }
        }
        break;
      }
    }

    emp['status'] = 'Devolvido';
    emp['dataDevolucao'] = DateTime.now().toIso8601String();
    if (observacaoDevolucao != null && observacaoDevolucao.trim().isNotEmpty) {
      emp['observacao'] = observacaoDevolucao.trim();
    }

    return {'sucesso': true};
  }

  // ===========================================================================
  // AUXILIARES PRIVADOS DE SIMULAÇÃO
  // ===========================================================================

  static Future<dynamic> _salvarEmpresaSimulada(
    String nomeEmpresa,
    String nomeAdmin,
    String emailAdmin,
    String? raAdmin,
    String? cpfAdmin,
    String senhaAdmin,
  ) async {
    await Future.delayed(const Duration(milliseconds: 300));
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
    return {'sucesso': true, 'mensagem': 'Empresa cadastrada com sucesso!'};
  }

  static Future<dynamic> _simularLogin(String identificador, String senha) async {
    await Future.delayed(const Duration(milliseconds: 300));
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
            'id': u['id'],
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