import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  static const String baseUrl = 'http://localhost:5000/api';
  static const bool modoOffline = true;

  static final List _empresasMock = [
    {'id': 1, 'nome': 'Instituição FATEB / NIA', 'ativa': true},
    {'id': 2, 'nome': 'Biblioteca Central', 'ativa': true},
  ];

  static final List _usuariosMock = [
    {
      'id': 1,
      'nome': 'Administrador Geral',
      'email': 'admin@nia.com',
      'senha': '123456',
      'perfil': 'Admin',
      'empresa': 'Instituição FATEB / NIA',
      'ra': '000001',
      'cpf': '11122233344',
      'telefone': '(18) 99999-0001',
      'ativo': true,
    },
    {
      'id': 2,
      'nome': 'Gestor Biblioteca',
      'email': 'gestor@nia.com',
      'senha': '123456',
      'perfil': 'Gestor',
      'empresa': 'Instituição FATEB / NIA',
      'ra': '000002',
      'cpf': '22233344455',
      'telefone': '(18) 99999-0002',
      'ativo': true,
    },
    {
      'id': 3,
      'nome': 'Operador Balcão',
      'email': 'operador@nia.com',
      'senha': '123456',
      'perfil': 'Operador',
      'empresa': 'Instituição FATEB / NIA',
      'ra': '000003',
      'cpf': '33344455566',
      'telefone': '(18) 99999-0003',
      'ativo': true,
    },
    {
      'id': 4,
      'nome': 'Carlos Aluno',
      'email': 'aluno@nia.com',
      'senha': '123456',
      'perfil': 'Usuario',
      'empresa': 'Instituição FATEB / NIA',
      'ra': '2026100',
      'cpf': '44455566677',
      'telefone': '(18) 99999-0004',
      'ativo': true,
    },
    {
      'id': 5,
      'nome': 'Mariana Leitora',
      'email': 'mariana@nia.com',
      'senha': '123456',
      'perfil': 'Usuario',
      'empresa': 'Instituição FATEB / NIA',
      'ra': '2026101',
      'cpf': '55566677788',
      'telefone': '(18) 99999-0005',
      'ativo': true,
    },
  ];

  static final List _auxiliaresMock = [
    {
      'id': 1,
      'empresa': 'Instituição FATEB / NIA',
      'tipo': 'categoria',
      'nome': 'Tecnologia'
    },
    {
      'id': 2,
      'empresa': 'Instituição FATEB / NIA',
      'tipo': 'categoria',
      'nome': 'Administração'
    },
    {
      'id': 3,
      'empresa': 'Instituição FATEB / NIA',
      'tipo': 'categoria',
      'nome': 'Direito'
    },
    {
      'id': 4,
      'empresa': 'Instituição FATEB / NIA',
      'tipo': 'categoria',
      'nome': 'Literatura'
    },
    {
      'id': 5,
      'empresa': 'Instituição FATEB / NIA',
      'tipo': 'categoria',
      'nome': 'Engenharia de Software'
    },
    {
      'id': 6,
      'empresa': 'Instituição FATEB / NIA',
      'tipo': 'autor',
      'nome': 'Robert C. Martin',
      'nacionalidade': 'Estados Unidos'
    },
    {
      'id': 7,
      'empresa': 'Instituição FATEB / NIA',
      'tipo': 'autor',
      'nome': 'Marco Tulio Valente',
      'nacionalidade': 'Brasil'
    },
    {
      'id': 8,
      'empresa': 'Instituição FATEB / NIA',
      'tipo': 'autor',
      'nome': 'Idalberto Chiavenato',
      'nacionalidade': 'Brasil'
    },
    {
      'id': 9,
      'empresa': 'Instituição FATEB / NIA',
      'tipo': 'autor',
      'nome': 'Machado de Assis',
      'nacionalidade': 'Brasil'
    },
    {
      'id': 10,
      'empresa': 'Instituição FATEB / NIA',
      'tipo': 'editora',
      'nome': 'Alta Books'
    },
    {
      'id': 11,
      'empresa': 'Instituição FATEB / NIA',
      'tipo': 'editora',
      'nome': 'Elsevier'
    },
    {
      'id': 12,
      'empresa': 'Instituição FATEB / NIA',
      'tipo': 'editora',
      'nome': 'Companhia das Letras'
    },
  ];

  static final List _livrosMock = [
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
      'sinopse':
          'Guia essencial de boas práticas, legibilidade e arquitetura limpa de código.',
      'exemplares': [
        {'id': 101, 'tombo': 'PAT-001', 'status': 'Disponivel'},
        {'id': 102, 'tombo': 'PAT-002', 'status': 'Disponivel'},
        {'id': 103, 'tombo': 'PAT-003', 'status': 'Emprestado'},
      ],
    },
    {
      'id': 2,
      'empresa': 'Instituição FATEB / NIA',
      'titulo': 'Engenharia de Software Moderna',
      'autores': ['Marco Tulio Valente'],
      'isbn': '9786500019506',
      'editora': 'Alta Books',
      'ano': '2020',
      'nacionalidade': 'Brasil',
      'categorias': ['Engenharia de Software', 'Tecnologia'],
      'localizacao': 'Corredor 2, Coluna 1, Prateleira 2',
      'capaPath': null,
      'sinopse':
          'Princípios e práticas modernas para desenvolvimento de sistemas.',
      'exemplares': [
        {'id': 201, 'tombo': 'PAT-004', 'status': 'Disponivel'},
        {'id': 202, 'tombo': 'PAT-005', 'status': 'Manutencao'},
      ],
    },
    {
      'id': 3,
      'empresa': 'Instituição FATEB / NIA',
      'titulo': 'Administração: Teoria, Processo e Prática',
      'autores': ['Idalberto Chiavenato'],
      'isbn': '9788535271621',
      'editora': 'Elsevier',
      'ano': '2014',
      'nacionalidade': 'Brasil',
      'categorias': ['Administração'],
      'localizacao': 'Corredor 1, Coluna 4, Prateleira 1',
      'capaPath': null,
      'sinopse':
          'Fundamentos clássicos e contemporâneos da administração organizacional.',
      'exemplares': [
        {'id': 301, 'tombo': 'PAT-006', 'status': 'Emprestado'},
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
      'sinopse':
          'Clássico da literatura brasileira narrado por Bento Santiago.',
      'exemplares': [
        {'id': 401, 'tombo': 'PAT-007', 'status': 'Disponivel'},
        {'id': 402, 'tombo': 'PAT-008', 'status': 'Disponivel'},
      ],
    },
  ];

  static final List _emprestimosMock = [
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
      'solicitacaoDevolucao': true,
      'dataSolicitacao':
          DateTime.now().subtract(const Duration(days: 3)).toIso8601String(),
      'dataEmprestimo':
          DateTime.now().subtract(const Duration(days: 3)).toIso8601String(),
      'dataPrevistaDevolucao':
          DateTime.now().add(const Duration(days: 4)).toIso8601String(),
      'dataDevolucao': null,
      'renovacoes': 0,
      'multaPaga': false,
      'observacao': 'Aluno solicitou devolução pelo app.',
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
      'solicitacaoDevolucao': false,
      'dataSolicitacao':
          DateTime.now().subtract(const Duration(days: 10)).toIso8601String(),
      'dataEmprestimo':
          DateTime.now().subtract(const Duration(days: 10)).toIso8601String(),
      'dataPrevistaDevolucao':
          DateTime.now().subtract(const Duration(days: 3)).toIso8601String(),
      'dataDevolucao': null,
      'renovacoes': 0,
      'multaPaga': false,
      'observacao': '',
    },
    {
      'id': 3,
      'empresa': 'Instituição FATEB / NIA',
      'usuarioId': 5,
      'usuarioNome': 'Mariana Leitora',
      'usuarioRa': '2026101',
      'livroId': 4,
      'livroTitulo': 'Dom Casmurro',
      'exemplarId': null,
      'tombo': null,
      'status': 'Pendente',
      'solicitacaoDevolucao': false,
      'dataSolicitacao': DateTime.now().toIso8601String(),
      'dataEmprestimo': null,
      'dataPrevistaDevolucao': null,
      'dataDevolucao': null,
      'renovacoes': 0,
      'multaPaga': false,
      'observacao': 'Solicitado pelo aplicativo',
    },
  ];

  static final List _reservasMock = [
    {
      'id': 1,
      'empresa': 'Instituição FATEB / NIA',
      'livroId': 3,
      'livroTitulo': 'Administração: Teoria, Processo e Prática',
      'usuarioId': 5,
      'usuarioNome': 'Mariana Leitora',
      'usuarioRa': '2026101',
      'status': 'Aguardando',
      'dataReserva':
          DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
      'dataDisponivel': null,
      'dataLimiteRetirada': null,
      'notificado': false,
    },
  ];

  static final List _notificacoesMock = [
    {
      'id': 1,
      'empresa': 'Instituição FATEB / NIA',
      'usuarioNome': 'Carlos Aluno',
      'titulo': 'Lembrete de Devolução',
      'mensagem':
          'O livro "Administração: Teoria, Processo e Prática" (PAT-006) está em atraso há 3 dia(s). Regularize a devolução no balcão.',
      'data':
          DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
      'lida': false,
    },
  ];

  // --- EMPRESAS ---
  static Future listarEmpresas() async {
    return List.from(_empresasMock);
  }

  static Future cadastrarEmpresa([
    String? nomePosicional,
    Map? dadosMapa,
  ]) async {
    return cadastrarEmpresaNomeado(
      nomeEmpresa: nomePosicional ??
          dadosMapa?['nomeEmpresa']?.toString() ??
          dadosMapa?['nome']?.toString(),
    );
  }

  static Future cadastrarEmpresaNomeado({
    String? nomeEmpresa,
    String? nome,
    String? cnpj,
    String? emailAdmin,
    String? senhaAdmin,
    String? nomeAdmin,
    String? raAdmin,
    String? cpfAdmin,
  }) async {
    final nomeFinal = (nomeEmpresa ?? nome ?? 'Nova Instituição').trim();
    final novo = {
      'id': _empresasMock.length + 1,
      'nome': nomeFinal,
      if (cnpj != null) 'cnpj': cnpj,
      'ativa': true,
    };
    _empresasMock.add(novo);

    if (emailAdmin != null && emailAdmin.trim().isNotEmpty) {
      _usuariosMock.add({
        'id': _usuariosMock.length + 1,
        'nome': (nomeAdmin ?? 'Administrador').trim(),
        'email': emailAdmin.trim(),
        'senha': (senhaAdmin ?? '123').trim(),
        'perfil': 'Admin',
        'empresa': nomeFinal,
        'ra': (raAdmin ?? '000001').trim(),
        'cpf': (cpfAdmin ?? '').trim(),
        'telefone': '',
        'ativo': true,
      });
    }

    return {'sucesso': true, 'empresa': novo, ...novo};
  }

  // --- LOGIN ---
  static Future login({
    String? email,
    String? identificador,
    required String senha,
    String? empresa,
  }) async {
    await Future.delayed(const Duration(milliseconds: 250));
    final loginInput = (email ?? identificador ?? '').trim().toLowerCase();

    final u = _usuariosMock.firstWhere(
      (item) {
        final em = (item['email'] ?? '').toString().toLowerCase();
        final ra = (item['ra'] ?? '').toString().toLowerCase();
        final cpf = (item['cpf'] ?? '').toString().toLowerCase();
        final bateUsuario =
            em == loginInput || ra == loginInput || cpf == loginInput;
        final bateEmpresa = empresa == null ||
            empresa.isEmpty ||
            item['empresa'].toString() == empresa;
        return bateUsuario &&
            item['senha'].toString() == senha &&
            bateEmpresa;
      },
      orElse: () => {},
    );

    if ((u as Map).isEmpty) {
      throw Exception('E-mail/RA, senha ou instituição inválidos.');
    }
    if (u['ativo'] != true) {
      throw Exception('Usuário inativo. Procure a administração.');
    }
    return Map.from(u);
  }

  // --- USUÁRIOS ---
  static Future listarUsuarios({required String empresa}) async {
    return _usuariosMock
        .where((u) => u['empresa'] == empresa)
        .map((e) => Map.from(e as Map))
        .toList();
  }

  static Future cadastrarUsuario({
    String? empresa,
    String? nome,
    String? email,
    String? senha,
    String? perfil,
    String? ra,
    String? cpf,
    String? telefone,
    Map? dados,
  }) async {
    final novo = {
      'id': _usuariosMock.length + 1,
      if (dados != null) ...dados,
      if (empresa != null) 'empresa': empresa,
      if (nome != null) 'nome': nome.trim(),
      if (email != null) 'email': email.trim(),
      if (senha != null) 'senha': senha,
      if (perfil != null) 'perfil': perfil,
      if (ra != null) 'ra': ra.trim(),
      if (cpf != null) 'cpf': cpf.trim(),
      if (telefone != null) 'telefone': telefone.trim(),
      'ativo': true,
    };
    _usuariosMock.add(novo);
    return novo;
  }

  static Future editarUsuario({
    int? id,
    int? usuarioId,
    String? empresa,
    String? nome,
    String? email,
    String? senha,
    String? novaSenha,
    String? perfil,
    String? ra,
    String? cpf,
    String? telefone,
    bool? ativo,
    Map? dados,
  }) async {
    final targetId = id ?? usuarioId;
    if (targetId == null) return;
    final idx = _usuariosMock.indexWhere((u) => u['id'] == targetId);
    if (idx != -1) {
      final atual = Map.from(_usuariosMock[idx] as Map);
      if (dados != null) atual.addAll(dados);
      if (empresa != null) atual['empresa'] = empresa;
      if (nome != null) atual['nome'] = nome.trim();
      if (email != null) atual['email'] = email.trim();
      final senhaFinal = novaSenha ?? senha;
      if (senhaFinal != null && senhaFinal.isNotEmpty) {
        atual['senha'] = senhaFinal;
      }
      if (perfil != null) atual['perfil'] = perfil;
      if (ra != null) atual['ra'] = ra.trim();
      if (cpf != null) atual['cpf'] = cpf.trim();
      if (telefone != null) atual['telefone'] = telefone.trim();
      if (ativo != null) atual['ativo'] = ativo;
      _usuariosMock[idx] = atual;
    }
  }

  static Future atualizarUsuario(int id, Map dados) async {
    await editarUsuario(id: id, dados: dados);
  }

  static Future alternarStatusUsuario({
    int? id,
    int? usuarioId,
    bool? ativo,
  }) async {
    final targetId = id ?? usuarioId;
    if (targetId == null) return;
    final idx = _usuariosMock.indexWhere((u) => u['id'] == targetId);
    if (idx != -1) {
      final atual = _usuariosMock[idx]['ativo'] == true;
      _usuariosMock[idx]['ativo'] = ativo ?? !atual;
    }
  }

  // --- CADASTROS AUXILIARES ---
  static Future listarAuxiliar({
    required String empresa,
    required String tipo,
  }) async {
    return _auxiliaresMock
        .where((a) => a['empresa'] == empresa && a['tipo'] == tipo)
        .map((e) => Map.from(e as Map))
        .toList();
  }

  static Future salvarAuxiliar({
    int? idEdicao,
    required String empresa,
    required String tipo,
    required String nome,
    String? nacionalidade,
  }) async {
    final nacLimpa = (nacionalidade ?? '').trim();
    if (idEdicao != null) {
      final idx = _auxiliaresMock.indexWhere((a) => a['id'] == idEdicao);
      if (idx != -1) {
        _auxiliaresMock[idx]['nome'] = nome.trim();
        if (nacLimpa.isNotEmpty) {
          _auxiliaresMock[idx]['nacionalidade'] = nacLimpa;
        }
        return _auxiliaresMock[idx];
      }
    }
    return cadastrarAuxiliar(
      empresa: empresa,
      tipo: tipo,
      nome: nome,
      nacionalidade: nacLimpa,
    );
  }

  static Future cadastrarAuxiliar({
    required String empresa,
    required String tipo,
    required String nome,
    String? nacionalidade,
  }) async {
    final nacLimpa = (nacionalidade ?? '').trim();
    final novo = {
      'id': _auxiliaresMock.length + 1,
      'empresa': empresa,
      'tipo': tipo,
      'nome': nome.trim(),
      if (nacLimpa.isNotEmpty) 'nacionalidade': nacLimpa,
    };
    _auxiliaresMock.add(novo);
    return novo;
  }

  static Future removerAuxiliar(int id) async {
    _auxiliaresMock.removeWhere((a) => a['id'] == id);
  }

  // --- PESQUISA ISBN POR IA ---
  static Future buscarLivroPorIsbnIa(String isbn) async {
    final limpo = isbn.replaceAll(RegExp(r'[^0-9Xx]'), '').trim();
    if (limpo.length != 10 && limpo.length != 13) {
      throw Exception(
          'Digite um ISBN válido com 10 ou 13 dígitos para pesquisar.');
    }

    try {
      final uri = Uri.parse(
          'https://www.googleapis.com/books/v1/volumes?q=isbn:$limpo');
      final resp = await http.get(uri).timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body);
        if ((data['totalItems'] ?? 0) > 0 && data['items'] != null) {
          final info = data['items'][0]['volumeInfo'] as Map;
          final autores = (info['authors'] as List?)
                  ?.map((e) => e.toString())
                  .toList() ??
              [];
          final categorias = (info['categories'] as List?)
                  ?.map((e) => e.toString())
                  .toList() ??
              [];
          final published = (info['publishedDate'] ?? '').toString();
          final ano = published.length >= 4 ? published.substring(0, 4) : '';
          final imageLinks = info['imageLinks'] as Map?;
          final capaUrl = (imageLinks?['thumbnail'] ??
                  imageLinks?['smallThumbnail'] ??
                  '')
              .toString();

          return {
            'titulo': (info['title'] ?? '').toString(),
            'autores': autores,
            'editora': (info['publisher'] ?? '').toString(),
            'ano': ano,
            'categorias': categorias,
            'sinopse': (info['description'] ?? '').toString(),
            'capaUrl': capaUrl.replaceFirst('http://', 'https://'),
            'nacionalidade':
                (info['language'] == 'pt' || info['language'] == 'pt-BR')
                    ? 'Brasil'
                    : 'Internacional',
          };
        }
      }
    } catch (_) {}

    try {
      final olUri = Uri.parse(
          'https://openlibrary.org/api/books?bibkeys=ISBN:$limpo&format=json&jscmd=data');
      final olResp = await http.get(olUri).timeout(const Duration(seconds: 6));
      if (olResp.statusCode == 200) {
        final olData = jsonDecode(olResp.body) as Map;
        final chave = 'ISBN:$limpo';
        if (olData.containsKey(chave)) {
          final book = olData[chave] as Map;
          final autores = (book['authors'] as List?)
                  ?.map((a) => (a['name'] ?? '').toString())
                  .toList() ??
              [];
          final editoras = book['publishers'] as List?;
          final editora = (editoras != null && editoras.isNotEmpty)
              ? (editoras.first['name'] ?? '').toString()
              : '';
          final cover = book['cover'] as Map?;
          final capaUrl =
              (cover?['medium'] ?? cover?['small'] ?? '').toString();

          return {
            'titulo': (book['title'] ?? '').toString(),
            'autores': autores,
            'editora': editora,
            'ano': (book['publish_date'] ?? '').toString(),
            'categorias': ['Geral'],
            'sinopse': '',
            'capaUrl': capaUrl,
            'nacionalidade': 'Internacional',
          };
        }
      }
    } catch (_) {}

    await Future.delayed(const Duration(milliseconds: 400));
    return {
      'titulo':
          'Arquitetura Limpa: O Guia do Artesão para Estrutura e Design de Software',
      'autores': ['Robert C. Martin'],
      'editora': 'Alta Books',
      'ano': '2019',
      'categorias': ['Engenharia de Software', 'Tecnologia'],
      'sinopse':
          'As regras universais da arquitetura de software reveladas por Robert C. Martin.',
      'capaUrl': '',
      'nacionalidade': 'Estados Unidos',
    };
  }

  // --- LIVROS E EXEMPLARES ---
  static Future listarLivros({required String empresa}) async {
    return _livrosMock
        .where((l) => l['empresa'] == empresa)
        .map((e) => Map.from(e as Map))
        .toList();
  }

  static Future cadastrarLivro({
    required String empresa,
    required String titulo,
    required List autores,
    required String isbn,
    required String editora,
    required String ano,
    required String nacionalidade,
    required List categorias,
    required String localizacao,
    String? capaPath,
    required String sinopse,
    required String tomboInicial,
    required int quantidadeExemplares,
  }) async {
    final baseTombo = tomboInicial.trim().toUpperCase();
    final List exemplares = [];
    for (int i = 0; i < quantidadeExemplares; i++) {
      final codigo = i == 0 ? baseTombo : '$baseTombo-${i + 1}';
      exemplares.add({
        'id': DateTime.now().millisecondsSinceEpoch + i,
        'tombo': codigo,
        'status': 'Disponivel',
      });
    }

    final novo = {
      'id': _livrosMock.length + 1,
      'empresa': empresa,
      'titulo': titulo.trim(),
      'autores': autores.map((e) => e.toString()).toList(),
      'isbn': isbn.trim(),
      'editora': editora.trim(),
      'ano': ano.trim(),
      'nacionalidade': nacionalidade.trim(),
      'categorias': categorias.map((e) => e.toString()).toList(),
      'localizacao': localizacao.trim(),
      'capaPath': capaPath,
      'sinopse': sinopse.trim(),
      'exemplares': exemplares,
    };
    _livrosMock.add(novo);
    return novo;
  }

  static Future editarLivro({
    int? id,
    int? livroId,
    String? empresa,
    String? titulo,
    List? autores,
    String? isbn,
    String? editora,
    String? ano,
    String? nacionalidade,
    List? categorias,
    String? localizacao,
    String? capaPath,
    String? sinopse,
    Map? dados,
  }) async {
    final targetId = id ?? livroId;
    if (targetId == null) return;
    final idx = _livrosMock.indexWhere((l) => l['id'] == targetId);
    if (idx != -1) {
      final atual = Map.from(_livrosMock[idx] as Map);
      if (dados != null) atual.addAll(dados);
      if (titulo != null) atual['titulo'] = titulo;
      if (autores != null) atual['autores'] = autores;
      if (isbn != null) atual['isbn'] = isbn;
      if (editora != null) atual['editora'] = editora;
      if (ano != null) atual['ano'] = ano;
      if (nacionalidade != null) atual['nacionalidade'] = nacionalidade;
      if (categorias != null) atual['categorias'] = categorias;
      if (localizacao != null) atual['localizacao'] = localizacao;
      if (capaPath != null) atual['capaPath'] = capaPath;
      if (sinopse != null) atual['sinopse'] = sinopse;
      _livrosMock[idx] = atual;
    }
  }

  static Future atualizarLivro(int livroId, Map dados) async {
    await editarLivro(id: livroId, dados: dados);
  }

  static Future adicionarExemplar({
    String? empresa,
    required int livroId,
    required String tombo,
  }) async {
    final idx = _livrosMock.indexWhere((l) => l['id'] == livroId);
    if (idx == -1) throw Exception('Livro não encontrado.');
    final List exs = (_livrosMock[idx]['exemplares'] as List?) ?? [];
    exs.add({
      'id': DateTime.now().millisecondsSinceEpoch,
      'tombo': tombo.trim().toUpperCase(),
      'status': 'Disponivel',
    });
  }

  static Future alterarStatusExemplar({
    String? empresa,
    required int livroId,
    required int exemplarId,
    required String novoStatus,
    String? motivo,
  }) async {
    final idx = _livrosMock.indexWhere((l) => l['id'] == livroId);
    if (idx == -1) return;
    final List exs = (_livrosMock[idx]['exemplares'] as List?) ?? [];
    for (final ex in exs) {
      if (ex['id'] == exemplarId) {
        ex['status'] = novoStatus;
        if (motivo != null && motivo.isNotEmpty) {
          ex['motivo'] = motivo;
        }
      }
    }
  }

  // --- EMPRÉSTIMOS E DEVOLUÇÕES ---
  static int contarEmprestimosEmAbertoLeitor({
    required String empresa,
    int? usuarioId,
    String? usuarioNome,
  }) {
    return _emprestimosMock.where((e) {
      if (e['empresa'] != empresa) return false;
      final st = (e['status'] ?? '').toString();
      if (st != 'Ativo' && st != 'Pendente') return false;
      if (usuarioId != null && e['usuarioId'] != null) {
        return e['usuarioId'] == usuarioId;
      }
      return (e['usuarioNome'] ?? '').toString() == usuarioNome;
    }).length;
  }

  static Future listarEmprestimos({
    required String empresa,
    String? usuarioNomeFiltro,
  }) async {
    return _emprestimosMock
        .where((e) {
          if (e['empresa'] != empresa) return false;
          if (usuarioNomeFiltro != null && usuarioNomeFiltro.isNotEmpty) {
            return e['usuarioNome'] == usuarioNomeFiltro;
          }
          return true;
        })
        .map((e) => Map.from(e as Map))
        .toList();
  }

  static Future solicitarEmprestimo({
    required String empresa,
    required Map usuario,
    required int livroId,
    String observacao = '',
  }) async {
    final emAberto = contarEmprestimosEmAbertoLeitor(
      empresa: empresa,
      usuarioId: usuario['id'] as int?,
      usuarioNome: usuario['nome']?.toString(),
    );
    if (emAberto >= 3) {
      throw Exception(
          'Limite atingido: você já possui $emAberto empréstimo(s) em aberto ou pendente(s) (máximo 3).');
    }

    final livro = _livrosMock.firstWhere(
      (l) => l['id'] == livroId,
      orElse: () => {},
    );
    if ((livro as Map).isEmpty) throw Exception('Livro não encontrado.');

    final novo = {
      'id': _emprestimosMock.length + 1,
      'empresa': empresa,
      'usuarioId': usuario['id'],
      'usuarioNome': usuario['nome'],
      'usuarioRa': usuario['ra'] ?? '',
      'livroId': livroId,
      'livroTitulo': livro['titulo'],
      'exemplarId': null,
      'tombo': null,
      'status': 'Pendente',
      'solicitacaoDevolucao': false,
      'dataSolicitacao': DateTime.now().toIso8601String(),
      'dataEmprestimo': null,
      'dataPrevistaDevolucao': null,
      'dataDevolucao': null,
      'renovacoes': 0,
      'multaPaga': false,
      'observacao': observacao.trim(),
    };
    _emprestimosMock.insert(0, novo);
    return novo;
  }

  static Future registrarEmprestimoBalcao({
    required String empresa,
    required Map leitor,
    required int livroId,
    required int exemplarId,
    required String operadorNome,
    int diasPrazo = 7,
  }) async {
    final emAberto = contarEmprestimosEmAbertoLeitor(
      empresa: empresa,
      usuarioId: leitor['id'] as int?,
      usuarioNome: leitor['nome']?.toString(),
    );
    if (emAberto >= 3) {
      throw Exception(
          'Bloqueado: ${leitor['nome']} já possui $emAberto livro(s) em aberto/atraso. O limite máximo é de 3 livros simultâneos.');
    }

    final livro = _livrosMock.firstWhere((l) => l['id'] == livroId);
    final List exs = (livro['exemplares'] as List?) ?? [];
    final ex = exs.firstWhere((e) => e['id'] == exemplarId);
    if (ex['status'] != 'Disponivel') {
      throw Exception('Exemplar ${ex['tombo']} não está disponível.');
    }
    ex['status'] = 'Emprestado';

    final agora = DateTime.now();
    final novo = {
      'id': _emprestimosMock.length + 1,
      'empresa': empresa,
      'usuarioId': leitor['id'],
      'usuarioNome': leitor['nome'],
      'usuarioRa': leitor['ra'] ?? '',
      'livroId': livroId,
      'livroTitulo': livro['titulo'],
      'exemplarId': exemplarId,
      'tombo': ex['tombo'],
      'status': 'Ativo',
      'solicitacaoDevolucao': false,
      'dataSolicitacao': agora.toIso8601String(),
      'dataEmprestimo': agora.toIso8601String(),
      'dataPrevistaDevolucao':
          agora.add(const Duration(days: 7)).toIso8601String(),
      'dataDevolucao': null,
      'renovacoes': 0,
      'multaPaga': false,
      'observacao': 'Registrado por $operadorNome (Prazo fixo: 7 dias)',
    };
    _emprestimosMock.insert(0, novo);
    return novo;
  }

  static Future aprovarSolicitacaoEmprestimo({
    required int emprestimoId,
    required String operadorNome,
  }) async {
    final emp = _emprestimosMock.firstWhere((e) => e['id'] == emprestimoId);
    final livro = _livrosMock.firstWhere((l) => l['id'] == emp['livroId']);
    final List exs = (livro['exemplares'] as List?) ?? [];
    final disponivel = exs.firstWhere(
      (e) => e['status'] == 'Disponivel',
      orElse: () => null,
    );
    if (disponivel == null) {
      throw Exception(
          'Não há exemplar físico disponível para aprovar este pedido.');
    }

    disponivel['status'] = 'Emprestado';
    final agora = DateTime.now();
    emp['exemplarId'] = disponivel['id'];
    emp['tombo'] = disponivel['tombo'];
    emp['status'] = 'Ativo';
    emp['solicitacaoDevolucao'] = false;
    emp['dataEmprestimo'] = agora.toIso8601String();
    emp['dataPrevistaDevolucao'] =
        agora.add(const Duration(days: 7)).toIso8601String();
    emp['observacao'] = 'Aprovado por $operadorNome';
  }

  static Future recusarSolicitacaoEmprestimo({
    required int emprestimoId,
    required String operadorNome,
    required String motivo,
  }) async {
    final emp = _emprestimosMock.firstWhere((e) => e['id'] == emprestimoId);
    emp['status'] = 'Recusado';
    emp['observacao'] = 'Recusado por $operadorNome: $motivo';
  }

  static Future solicitarDevolucaoAluno({
    required int emprestimoId,
  }) async {
    final emp = _emprestimosMock.firstWhere((e) => e['id'] == emprestimoId);
    emp['solicitacaoDevolucao'] = true;
    emp['observacao'] = 'Solicitação de devolução enviada pelo leitor.';
  }

  static Future recusarDevolucao({
    required int emprestimoId,
    required String operadorNome,
    required String motivoRecusa,
  }) async {
    final emp = _emprestimosMock.firstWhere((e) => e['id'] == emprestimoId);
    emp['status'] = 'Ativo';
    emp['solicitacaoDevolucao'] = false;
    emp['observacao'] =
        'Devolução recusada por $operadorNome ($motivoRecusa). Empréstimo continua em aberto.';

    _notificacoesMock.insert(0, {
      'id': _notificacoesMock.length + 1,
      'empresa': emp['empresa'],
      'usuarioNome': emp['usuarioNome'],
      'titulo': 'Devolução Recusada',
      'mensagem':
          'Sua solicitação de devolução do livro "${emp['livroTitulo']}" (${emp['tombo']}) foi recusada: $motivoRecusa. O empréstimo permanece em aberto.',
      'data': DateTime.now().toIso8601String(),
      'lida': false,
    });
  }

  static Future registrarDevolucao({
    required int emprestimoId,
    required String estadoLivroDevolvido,
    String observacaoDevolucao = '',
  }) async {
    final emp = _emprestimosMock.firstWhere((e) => e['id'] == emprestimoId);
    emp['status'] = 'Devolvido';
    emp['solicitacaoDevolucao'] = false;
    emp['dataDevolucao'] = DateTime.now().toIso8601String();
    if (observacaoDevolucao.trim().isNotEmpty) {
      emp['observacao'] = 'Vistoria: ${observacaoDevolucao.trim()}';
    }

    final livro = _livrosMock.firstWhere(
      (l) => l['id'] == emp['livroId'],
      orElse: () => {},
    );
    if ((livro as Map).isNotEmpty) {
      final List exs = (livro['exemplares'] as List?) ?? [];
      for (final ex in exs) {
        if (ex['id'] == emp['exemplarId']) {
          ex['status'] = estadoLivroDevolvido;
        }
      }
    }

    Map? reservaNotificada;
    if (estadoLivroDevolvido == 'Disponivel') {
      final fila = _reservasMock
          .where((r) =>
              r['livroId'] == emp['livroId'] && r['status'] == 'Aguardando')
          .toList();
      if (fila.isNotEmpty) {
        final primeira = fila.first;
        final agora = DateTime.now();
        final limite = agora.add(const Duration(days: 2));
        primeira['status'] = 'DisponivelParaRetirada';
        primeira['dataDisponivel'] = agora.toIso8601String();
        primeira['dataLimiteRetirada'] = limite.toIso8601String();
        primeira['notificado'] = true;
        reservaNotificada = Map.from(primeira as Map);

        _notificacoesMock.insert(0, {
          'id': _notificacoesMock.length + 1,
          'empresa': emp['empresa'],
          'usuarioNome': primeira['usuarioNome'],
          'titulo': 'Livro Reservado Disponível!',
          'mensagem':
              'O livro "${primeira['livroTitulo']}" já está disponível na biblioteca! Você tem 2 dias para retirá-lo no balcão antes que a reserva expire.',
          'data': agora.toIso8601String(),
          'lida': false,
        });
      }
    }

    return {
      'sucesso': true,
      'reservaNotificada': reservaNotificada,
    };
  }

  static Future renovarEmprestimo({
    required int emprestimoId,
  }) async {
    final emp = _emprestimosMock.firstWhere((e) => e['id'] == emprestimoId);
    final renovacoes = (emp['renovacoes'] as num?)?.toInt() ?? 0;
    if (renovacoes >= 2) {
      throw Exception('Limite máximo de 2 renovações já atingido.');
    }

    final filaReserva = _reservasMock.any(
      (r) => r['livroId'] == emp['livroId'] && r['status'] == 'Aguardando',
    );
    if (filaReserva) {
      throw Exception(
          'Renovação bloqueada: há leitores na lista de reserva para este livro.');
    }

    final prevAtual =
        DateTime.tryParse(emp['dataPrevistaDevolucao'] ?? '') ?? DateTime.now();
    final novaData = prevAtual.add(const Duration(days: 7));
    emp['dataPrevistaDevolucao'] = novaData.toIso8601String();
    emp['renovacoes'] = renovacoes + 1;

    return {
      'novaData': novaData.toIso8601String(),
      'renovacoes': emp['renovacoes'],
    };
  }

  static Future analisarComprovanteMultaIa({
    required String empresa,
    required int emprestimoId,
    required String nomeArquivo,
    String textoComprovanteSimulado = '',
  }) async {
    await Future.delayed(const Duration(milliseconds: 900));
    final emp = _emprestimosMock.firstWhere((e) => e['id'] == emprestimoId);
    final prev =
        DateTime.tryParse(emp['dataPrevistaDevolucao'] ?? '') ?? DateTime.now();
    final dias = DateTime.now().difference(prev).inDays;
    final valor = (dias > 0 ? dias : 1) * 2.0;

    emp['multaPaga'] = true;
    return {
      'aprovado': true,
      'recebedor': empresa,
      'dataHora': DateTime.now().toString().substring(0, 16),
      'valor': valor,
    };
  }

  // --- RESERVAS E NOTIFICAÇÕES ---
  static Future listarReservas({
    required String empresa,
    String? usuarioNomeFiltro,
  }) async {
    return _reservasMock
        .where((r) {
          if (r['empresa'] != empresa) return false;
          if (usuarioNomeFiltro != null && usuarioNomeFiltro.isNotEmpty) {
            return r['usuarioNome'] == usuarioNomeFiltro;
          }
          return true;
        })
        .map((e) => Map.from(e as Map))
        .toList();
  }

  static Future entrarListaReserva({
    required String empresa,
    required Map usuario,
    required int livroId,
  }) async {
    final jaExiste = _reservasMock.any(
      (r) =>
          r['empresa'] == empresa &&
          r['livroId'] == livroId &&
          r['usuarioNome'] == usuario['nome'] &&
          (r['status'] == 'Aguardando' ||
              r['status'] == 'DisponivelParaRetirada'),
    );
    if (jaExiste) {
      throw Exception(
          '${usuario['nome']} já possui uma reserva ativa para este livro.');
    }

    final livro = _livrosMock.firstWhere(
      (l) => l['id'] == livroId,
      orElse: () => {},
    );
    if ((livro as Map).isEmpty) throw Exception('Livro não encontrado.');

    final nova = {
      'id': _reservasMock.length + 1,
      'empresa': empresa,
      'livroId': livroId,
      'livroTitulo': livro['titulo'],
      'usuarioId': usuario['id'],
      'usuarioNome': usuario['nome'],
      'usuarioRa': usuario['ra'] ?? '',
      'status': 'Aguardando',
      'dataReserva': DateTime.now().toIso8601String(),
      'dataDisponivel': null,
      'dataLimiteRetirada': null,
      'notificado': false,
    };
    _reservasMock.add(nova);
    return nova;
  }

  static Future cancelarReserva(int reservaId) async {
    final idx = _reservasMock.indexWhere((r) => r['id'] == reservaId);
    if (idx != -1) {
      _reservasMock[idx]['status'] = 'Cancelada';
    }
  }

  static Future listarNotificacoes({
    required String empresa,
    String? usuarioNome,
    String? perfil,
  }) async {
    return _notificacoesMock
        .where((n) {
          if (n['empresa'] != empresa) return false;
          if (usuarioNome != null && usuarioNome.isNotEmpty) {
            return n['usuarioNome'] == usuarioNome ||
                n['usuarioNome'] == 'Todos';
          }
          return true;
        })
        .map((e) => Map.from(e as Map))
        .toList();
  }

  static Future simularNotificacaoReserva({
    required String empresa,
    required String usuarioNome,
    required String livroTitulo,
  }) async {
    _notificacoesMock.insert(0, {
      'id': _notificacoesMock.length + 1,
      'empresa': empresa,
      'usuarioNome': usuarioNome,
      'titulo': 'Reserva Liberada (Exemplo)',
      'mensagem':
          'Olá $usuarioNome! O livro "$livroTitulo" que você reservou acabou de ser devolvido. Você tem 2 dias para retirá-lo na biblioteca.',
      'data': DateTime.now().toIso8601String(),
      'lida': false,
    });
  }
}