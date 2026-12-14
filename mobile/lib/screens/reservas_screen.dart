import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../services/api_service.dart';

class ReservasScreen extends StatefulWidget {
  final Map usuarioLogado;
  final Map? livroFiltroInicial;

  const ReservasScreen({
    super.key,
    required this.usuarioLogado,
    this.livroFiltroInicial,
  });

  @override
  State createState() => _ReservasScreenState();
}

class _ReservasScreenState extends State {
  List _reservas = [];
  bool _carregando = true;
  String _busca = '';

  ReservasScreen get _widget => widget as ReservasScreen;

  String get _empresa => (_widget.usuarioLogado['empresa'] ?? '').toString();
  String get _perfil =>
      (_widget.usuarioLogado['perfil'] ?? 'Usuario').toString();
  String get _nomeUsuario => (_widget.usuarioLogado['nome'] ?? '').toString();

  bool get _isEquipe =>
      _perfil == 'Admin' || _perfil == 'Gestor' || _perfil == 'Operador';

  @override
  void initState() {
    super.initState();
    if (_widget.livroFiltroInicial != null) {
      _busca = (_widget.livroFiltroInicial!['titulo'] ?? '').toString();
    }
    _carregarReservas();
  }

  Future _carregarReservas() async {
    setState(() => _carregando = true);
    try {
      final dados = await ApiService.listarReservas(
        empresa: _empresa,
        usuarioNomeFiltro: _isEquipe ? null : _nomeUsuario,
      );
      if (mounted) {
        setState(() {
          _reservas = dados is List ? dados : [];
          _carregando = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _carregando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Erro ao carregar reservas: $e'),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  String _formatarData(dynamic iso) {
    if (iso == null) return '-';
    final texto = iso.toString();
    if (texto.isEmpty) return '-';
    final dt = DateTime.tryParse(texto);
    if (dt == null) return '-';
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m/${dt.year}';
  }

  List get _reservasFiltradas {
    final t = _busca.trim().toLowerCase();
    return _reservas.where((r) {
      final mapa = r as Map;
      if (t.isEmpty) return true;
      final titulo = (mapa['livroTitulo'] ?? '').toString().toLowerCase();
      final nome = (mapa['usuarioNome'] ?? '').toString().toLowerCase();
      final ra = (mapa['usuarioRa'] ?? '').toString().toLowerCase();
      return titulo.contains(t) || nome.contains(t) || ra.contains(t);
    }).toList();
  }

  Future _mostrarExemploNotificacao() async {
    await ApiService.simularNotificacaoReserva(
      empresa: _empresa,
      usuarioNome: _nomeUsuario,
      livroTitulo: _widget.livroFiltroInicial?['titulo']?.toString() ??
          'Administração: Teoria, Processo e Prática',
    );
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.notifications_active, color: Colors.amber),
            SizedBox(width: 8),
            Expanded(child: Text('Exemplo de Notificação')),
          ],
        ),
        content: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.amber.shade400, width: 1.5),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.menu_book, color: Colors.amber, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '$_empresa • Agora',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Livro Reservado Disponível!',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Olá $_nomeUsuario! O livro "${_widget.livroFiltroInicial?['titulo'] ?? 'Administração: Teoria, Processo e Prática'}" que você reservou acabou de ser devolvido.\n\nVocê tem 2 dias para retirá-lo no balcão antes que a reserva passe para o próximo da fila.',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(110, 42)),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ENTENDI'),
          ),
        ],
      ),
    );
  }

  Future _abrirModalNovaReserva() async {
    final livrosResp = await ApiService.listarLivros(empresa: _empresa);
    final usuariosResp = _isEquipe
        ? await ApiService.listarUsuarios(empresa: _empresa)
        : [];

    if (!mounted) return;

    final List listaLivros = livrosResp is List ? livrosResp : [];
    final List listaUsuarios = usuariosResp is List ? usuariosResp : [];

    final List indisponiveis = listaLivros.where((l) {
      final exs = (l['exemplares'] as List?) ?? [];
      final disp = exs.where((e) => e['status'] == 'Disponivel').length;
      return disp == 0;
    }).toList();

    if (indisponiveis.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Todos os livros do acervo possuem exemplares disponíveis no momento. Solicite empréstimo diretamente!'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    Map? livroSelecionado = _widget.livroFiltroInicial;
    Map? leitorSelecionado = _isEquipe ? null : _widget.usuarioLogado;
    String buscaLeitor = '';
    final leitorInputCtrl = TextEditingController();
    bool salvando = false;
    String? erroModal;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final leitoresFiltrados = listaUsuarios.where((u) {
              if (u['ativo'] != true) return false;
              final t = buscaLeitor.trim().toLowerCase();
              if (t.isEmpty) return true;
              final nome = (u['nome'] ?? '').toString().toLowerCase();
              final ra = (u['ra'] ?? '').toString().toLowerCase();
              final cpf = (u['cpf'] ?? '').toString().toLowerCase();
              return nome.contains(t) || ra.contains(t) || cpf.contains(t);
            }).toList();

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Nova Reserva de Livro',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_isEquipe) ...[
                      if (leitorSelecionado != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.person, color: Colors.white),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (leitorSelecionado!['nome'] ?? '')
                                          .toString(),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white),
                                    ),
                                    Text(
                                      'RA: ${leitorSelecionado!['ra'] ?? '-'} • Perfil: ${leitorSelecionado!['perfil'] ?? '-'}',
                                      style: const TextStyle(
                                          fontSize: 12, color: Colors.white70),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close,
                                    color: Colors.redAccent),
                                onPressed: () {
                                  setModalState(() {
                                    leitorSelecionado = null;
                                    buscaLeitor = '';
                                    leitorInputCtrl.clear();
                                  });
                                },
                              ),
                            ],
                          ),
                        )
                      else ...[
                        TextFormField(
                          controller: leitorInputCtrl,
                          decoration: const InputDecoration(
                            labelText:
                                'Pesquisar Leitor / Usuário (ou você mesmo) *',
                            hintText: 'Digite nome, RA ou CPF...',
                            prefixIcon: Icon(Icons.person_search),
                          ),
                          onChanged: (v) =>
                              setModalState(() => buscaLeitor = v),
                        ),
                        if (buscaLeitor.trim().isNotEmpty)
                          Container(
                            constraints: const BoxConstraints(maxHeight: 150),
                            margin: const EdgeInsets.only(top: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E293B),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: leitoresFiltrados.isEmpty
                                ? const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: Text('Nenhum usuário encontrado.',
                                        style: TextStyle(color: Colors.white)),
                                  )
                                : ListView.builder(
                                    shrinkWrap: true,
                                    itemCount: leitoresFiltrados.length,
                                    itemBuilder: (_, idx) {
                                      final u = leitoresFiltrados[idx] as Map;
                                      return ListTile(
                                        dense: true,
                                        leading: const Icon(Icons.person,
                                            color: Colors.white, size: 20),
                                        title: Text(
                                          (u['nome'] ?? '').toString(),
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold),
                                        ),
                                        subtitle: Text(
                                          'RA: ${u['ra'] ?? '-'} | Perfil: ${u['perfil'] ?? '-'}',
                                          style: const TextStyle(
                                              color: Colors.white70),
                                        ),
                                        onTap: () {
                                          setModalState(() {
                                            leitorSelecionado = u;
                                            erroModal = null;
                                          });
                                        },
                                      );
                                    },
                                  ),
                          ),
                      ],
                      const SizedBox(height: 14),
                    ],
                    const Text(
                      'Selecione o Livro Indisponível *',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    ...indisponiveis.map((l) {
                      final mapa = l as Map;
                      final selecionado = livroSelecionado != null &&
                          livroSelecionado!['id'] == mapa['id'];
                      return Card(
                        color: selecionado
                            ? AppTheme.primaryColor.withValues(alpha: 0.12)
                            : null,
                        child: ListTile(
                          leading: Icon(
                            selecionado
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            color: AppTheme.primaryColor,
                          ),
                          title: Text((mapa['titulo'] ?? '').toString()),
                          subtitle: Text(((mapa['autores'] as List?) ?? [])
                              .join(', ')),
                          onTap: () =>
                              setModalState(() => livroSelecionado = mapa),
                        ),
                      );
                    }),
                    if (erroModal != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        erroModal!,
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red.shade600,
                              foregroundColor: Colors.white,
                            ),
                            onPressed:
                                salvando ? null : () => Navigator.pop(ctx),
                            child: const Text('CANCELAR'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: salvando
                                ? null
                                : () async {
                                    if (leitorSelecionado == null) {
                                      setModalState(() => erroModal =
                                          'Selecione o leitor/usuário para a reserva.');
                                      return;
                                    }
                                    if (livroSelecionado == null) {
                                      setModalState(() => erroModal =
                                          'Selecione um livro na lista.');
                                      return;
                                    }
                                    setModalState(() => salvando = true);
                                    try {
                                      await ApiService.entrarListaReserva(
                                        empresa: _empresa,
                                        usuario: leitorSelecionado!,
                                        livroId: livroSelecionado!['id'] as int,
                                      );
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      await _carregarReservas();
                                      if (mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                                'Reserva registrada para ${leitorSelecionado!['nome']}!'),
                                            backgroundColor: Colors.green,
                                          ),
                                        );
                                      }
                                    } catch (e) {
                                      setModalState(() {
                                        salvando = false;
                                        erroModal = e
                                            .toString()
                                            .replaceAll('Exception: ', '');
                                      });
                                    }
                                  },
                            child: const Text('CONFIRMAR'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final lista = _reservasFiltradas;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lista de Reserva'),
        actions: [
          IconButton(
            tooltip: 'Ver exemplo de notificação',
            icon: const Icon(Icons.notifications_active_outlined),
            onPressed: _mostrarExemploNotificacao,
          ),
          IconButton(
            tooltip: 'Atualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _carregarReservas,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _abrirModalNovaReserva,
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.bookmark_add_outlined),
        label: const Text('Nova Reserva'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: TextField(
              controller: TextEditingController.fromValue(
                TextEditingValue(
                  text: _busca,
                  selection: TextSelection.collapsed(offset: _busca.length),
                ),
              ),
              decoration: InputDecoration(
                hintText: _isEquipe
                    ? 'Filtrar por livro, leitor ou RA...'
                    : 'Filtrar por título do livro...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _busca.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() => _busca = ''),
                      )
                    : null,
              ),
              onChanged: (v) => setState(() => _busca = v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _mostrarExemploNotificacao,
                icon: const Icon(Icons.notifications_outlined, size: 18),
                label: const Text('Ver exemplo de notificação ao leitor'),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _carregando
                ? const Center(child: CircularProgressIndicator())
                : lista.isEmpty
                    ? const Center(
                        child: Text('Nenhuma reserva registrada no momento.'))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 84),
                        itemCount: lista.length,
                        itemBuilder: (_, index) {
                          final r = lista[index] as Map;
                          final status =
                              (r['status'] ?? 'Aguardando').toString();
                          final tituloLivro =
                              (r['livroTitulo'] ?? 'Livro').toString();
                          final nomeLeitor =
                              (r['usuarioNome'] ?? 'Leitor').toString();
                          final raLeitor = (r['usuarioRa'] ?? '').toString();

                          Color cor = Colors.orange.shade800;
                          String labelStatus = 'Aguardando na fila';
                          if (status == 'DisponivelParaRetirada') {
                            cor = Colors.green.shade700;
                            labelStatus = 'Disponível (Retirar em 2 dias)';
                          } else if (status == 'Cancelada') {
                            cor = Colors.red.shade700;
                            labelStatus = 'Cancelada';
                          }

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      CircleAvatar(
                                        radius: 14,
                                        backgroundColor: AppTheme.primaryColor,
                                        child: Text(
                                          '${index + 1}º',
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          tituloLivro,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                            color: AppTheme.primaryColor,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: cor.withValues(alpha: 0.12),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          labelStatus,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                            color: cor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Leitor: $nomeLeitor${raLeitor.isNotEmpty ? ' (RA: $raLeitor)' : ''}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600),
                                  ),
                                  Text(
                                      'Reservado em: ${_formatarData(r['dataReserva'])}'),
                                  if (status == 'DisponivelParaRetirada')
                                    Text(
                                      'Prazo limite para retirada: ${_formatarData(r['dataLimiteRetirada'])}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.green.shade800,
                                      ),
                                    ),
                                  if (status == 'Aguardando' ||
                                      status == 'DisponivelParaRetirada') ...[
                                    const Divider(height: 16),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: TextButton.icon(
                                        style: TextButton.styleFrom(
                                            foregroundColor: Colors.red),
                                        onPressed: () async {
                                          await ApiService.cancelarReserva(
                                              r['id'] as int);
                                          _carregarReservas();
                                        },
                                        icon:
                                            const Icon(Icons.close, size: 18),
                                        label: const Text('Cancelar Reserva'),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}