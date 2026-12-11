<?php

declare(strict_types=1);

require __DIR__ . '/../bootstrap.php';

use App\Auth\AuthService;
use App\Auth\Contexto;
use App\Auth\ContextoPlataforma;
use App\Auth\Permissoes;
use App\Auth\TokenService;
use App\Config\Database;
use App\Core\HttpException;
use App\Core\Paginacao;
use App\Core\ValidacaoException;
use App\Core\Response;
use App\Core\Router;
use App\Services\Auditoria;
use App\Services\AuxiliarService;
use App\Services\CapaStorage;
use App\Services\EmpresaService;
use App\Services\EmprestimoService;
use App\Services\LivroService;
use App\Services\PedidoService;
use App\Services\PerfilService;
use App\Services\PlataformaService;
use App\Services\ReservaService;
use App\Services\UsuarioService;

// Erros esperados (HttpException) viram {"sucesso": false, "mensagem": ...} com o status dela.
// Os demais: registra no log do container e devolve 500 sem expor detalhes ao cliente.
set_exception_handler(function (Throwable $e): void {
    if ($e instanceof HttpException) {
        Response::erro($e->getMessage(), $e->status());
    }
    error_log((string) $e);
    $debug = getenv('APP_DEBUG') === 'true';
    Response::erro($debug ? 'Erro interno: ' . $e->getMessage() : 'Erro interno.', 500);
});

$method = $_SERVER['REQUEST_METHOD'];
$uri = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH) ?? '/';

$body = [];
$contentType = strtolower((string) ($_SERVER['CONTENT_TYPE'] ?? ''));
$tamanho = (int) ($_SERVER['CONTENT_LENGTH'] ?? 0);
$limitePost = (function (string $v): int {
    $n = (int) $v;
    return match (strtolower(substr(trim($v), -1))) { 'g' => $n << 30, 'm' => $n << 20, 'k' => $n << 10, default => $n };
})((string) ini_get('post_max_size'));
if ($limitePost > 0 && $tamanho > $limitePost) {
    // O PHP descarta o corpo inteiro quando passa de post_max_size (ex.: imagem muito grande).
    Response::erro('Arquivo grande demais. A capa deve ter no máximo 2 MB.', 413);
}
$raw = str_starts_with($contentType, 'multipart/form-data') ? '' : file_get_contents('php://input');
if ($raw !== '' && $raw !== false) {
    $body = json_decode($raw, true);
    if (!is_array($body)) {
        Response::erro('JSON inválido no corpo da requisição.', 400);
    }
}

$authorization = $_SERVER['HTTP_AUTHORIZATION'] ?? (function_exists('getallheaders') ? (getallheaders()['Authorization'] ?? null) : null);
$auth = fn (): AuthService => new AuthService(Database::getConnection(), new TokenService());
$logado = fn (): Contexto => $auth()->autenticar($authorization);
$dono = fn (): ContextoPlataforma => $auth()->autenticarPlataforma($authorization);
$pdo = fn (): PDO => Database::getConnection();

/** ?ativo=1 / ?ativo=0 / ausente */
$filtroAtivo = function (): ?bool {
    if (!isset($_GET['ativo']) || $_GET['ativo'] === '') {
        return null;
    }
    return in_array(strtolower((string) $_GET['ativo']), ['1', 'true'], true);
};

$router = new Router();

// --- Status -----------------------------------------------------------------
$router->add('GET', '/', function (): void {
    Response::json(['status' => 'ok', 'mensagem' => 'API Biblioteca NIA rodando!']);
});

$router->add('GET', '/api/v1/health', function () use ($pdo): void {
    $pdo()->query('SELECT 1');
    Response::json(['status' => 'ok', 'banco' => 'conectado', 'versao' => 'v1']);
});

// --- RF01: autocadastro de empresa + admin (publico) ------------------------
$router->add('POST', '/api/v1/empresas', function (array $p, array $body) use ($pdo): void {
    $empresa = is_array($body['empresa'] ?? null) ? $body['empresa'] : [];
    $admin = is_array($body['admin'] ?? null) ? $body['admin'] : [];
    $r = (new EmpresaService($pdo()))->criar($empresa, $admin);
    Response::ok([
        'mensagem' => 'Empresa e Administrador cadastrados com sucesso!',
        'empresa_id' => $r['empresa_id'],
    ], 201);
});

// --- RF02: login por e-mail, RA ou CPF ---------------------------------------
$router->add('POST', '/api/v1/login', function (array $p, array $body) use ($auth): void {
    Response::ok($auth()->login(
        (string) ($body['identificador'] ?? ''),
        (string) ($body['senha'] ?? '')
    ));
});

$router->add('GET', '/api/v1/auth/me', function () use ($auth, $authorization): void {
    $ctx = $auth()->sessao($authorization);
    if ($ctx instanceof ContextoPlataforma) {
        Response::ok(['usuario' => [
            'id' => $ctx->adminId,
            'nome' => $ctx->nome,
            'perfil' => 'Administrador da plataforma',
            'permissoes' => [Permissoes::PLATAFORMA_ADMIN],
            'empresa_id' => null,
            'plataforma' => true,
        ]]);
    }
    Response::ok(['usuario' => [
        'id' => $ctx->usuarioId,
        'nome' => $ctx->nome,
        'perfil' => $ctx->perfil,
        'permissoes' => $ctx->permissoes,
        'empresa_id' => $ctx->empresaId,
        'plataforma' => false,
    ]]);
});

$router->add('POST', '/api/v1/auth/logout', function () use ($auth, $authorization): void {
    $servico = $auth();
    $ctx = $servico->sessao($authorization);
    $ctx instanceof ContextoPlataforma ? $servico->logoutPlataforma($ctx) : $servico->logout($ctx);
    Response::semConteudo();
});

// --- Painel do administrador da plataforma (dono do software), decisao de 10/12/2026 ------------
// So o token do administrador da plataforma entra aqui; o de qualquer usuario de empresa recebe 403.
$router->add('GET', '/api/v1/plataforma/empresas', function () use ($dono, $pdo, $filtroAtivo): void {
    $dono();
    $busca = isset($_GET['busca']) && trim((string) $_GET['busca']) !== '' ? trim((string) $_GET['busca']) : null;
    $pag = Paginacao::daQuery();
    Response::ok((new PlataformaService($pdo()))->listarEmpresas(['ativo' => $filtroAtivo(), 'busca' => $busca], $pag));
});

$router->add('GET', '/api/v1/plataforma/empresas/{id}', function (array $p) use ($dono, $pdo): void {
    $dono();
    Response::ok(['empresa' => (new PlataformaService($pdo()))->buscarEmpresa((int) $p['id'])]);
});

$router->add('PATCH', '/api/v1/plataforma/empresas/{id}/status', function (array $p, array $body) use ($dono, $pdo): void {
    $ctx = $dono();
    Response::ok(['empresa' => (new PlataformaService($pdo()))->alterarStatusEmpresa($ctx, (int) $p['id'], $body['ativo'] ?? null)]);
});

// --- RF03: permissoes e perfis ----------------------------------------------
$router->add('GET', '/api/v1/permissoes', function () use ($logado): void {
    $logado()->exigir(Permissoes::PERFIS_GERENCIAR);
    $lista = [];
    foreach (Permissoes::catalogo() as $codigo => $descricao) {
        $lista[] = ['codigo' => $codigo, 'descricao' => $descricao];
    }
    Response::ok(['dados' => $lista]);
});

$router->add('GET', '/api/v1/perfis', function () use ($logado, $pdo, $filtroAtivo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::PERFIS_GERENCIAR, Permissoes::USUARIOS_GERENCIAR);
    Response::ok(['dados' => (new PerfilService($pdo()))->listar($ctx, $filtroAtivo())]);
});

$router->add('GET', '/api/v1/perfis/{id}', function (array $p) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::PERFIS_GERENCIAR, Permissoes::USUARIOS_GERENCIAR);
    Response::ok(['perfil' => (new PerfilService($pdo()))->buscar($ctx, (int) $p['id'])]);
});

$router->add('POST', '/api/v1/perfis', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::PERFIS_GERENCIAR);
    Response::ok(['perfil' => (new PerfilService($pdo()))->criar($ctx, $body)], 201);
});

$router->add('PUT', '/api/v1/perfis/{id}', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::PERFIS_GERENCIAR);
    Response::ok(['perfil' => (new PerfilService($pdo()))->atualizar($ctx, (int) $p['id'], $body)]);
});

$router->add('PATCH', '/api/v1/perfis/{id}/status', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::PERFIS_GERENCIAR);
    Response::ok(['perfil' => (new PerfilService($pdo()))->alterarStatus($ctx, (int) $p['id'], $body['ativo'] ?? null)]);
});

// --- RF04: usuarios ---------------------------------------------------------
$router->add('GET', '/api/v1/usuarios', function () use ($logado, $pdo, $filtroAtivo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::USUARIOS_GERENCIAR);
    $busca = isset($_GET['busca']) ? (string) $_GET['busca'] : null;
    $perfil = isset($_GET['perfil']) ? (string) $_GET['perfil'] : null;
    $pag = Paginacao::daQuery();
    Response::ok(Paginacao::anexar(['dados' => (new UsuarioService($pdo()))->listar($ctx, $filtroAtivo(), $busca, $perfil, $pag)], $pag));
});

$router->add('GET', '/api/v1/usuarios/{id}', function (array $p) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::USUARIOS_GERENCIAR);
    Response::ok(['usuario' => (new UsuarioService($pdo()))->buscar($ctx, (int) $p['id'])]);
});

$router->add('POST', '/api/v1/usuarios', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::USUARIOS_GERENCIAR);
    Response::ok(['usuario' => (new UsuarioService($pdo()))->criar($ctx, $body)], 201);
});

$router->add('PUT', '/api/v1/usuarios/{id}', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::USUARIOS_GERENCIAR);
    Response::ok(['usuario' => (new UsuarioService($pdo()))->atualizar($ctx, (int) $p['id'], $body)]);
});

$router->add('PATCH', '/api/v1/usuarios/{id}/status', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::USUARIOS_GERENCIAR);
    Response::ok(['usuario' => (new UsuarioService($pdo()))->alterarStatus($ctx, (int) $p['id'], $body['ativo'] ?? null)]);
});

// --- RF05/RF06/RF07: categorias, editoras e autores --------------------------
// Leitura: qualquer usuario logado (filtros do catalogo). Escrita: acervo.gerenciar.
foreach (AuxiliarService::tipos() as $tipo) {
    $router->add('GET', "/api/v1/{$tipo}", function () use ($logado, $pdo, $filtroAtivo, $tipo): void {
        $busca = isset($_GET['busca']) ? (string) $_GET['busca'] : null;
        $pag = Paginacao::daQuery();
        Response::ok(Paginacao::anexar(['dados' => (new AuxiliarService($pdo(), $tipo))->listar($logado(), $filtroAtivo(), $busca, $pag)], $pag));
    });

    $router->add('GET', "/api/v1/{$tipo}/{id}", function (array $p) use ($logado, $pdo, $tipo): void {
        $s = new AuxiliarService($pdo(), $tipo);
        Response::ok([$s->singular() => $s->buscar($logado(), (int) $p['id'])]);
    });

    $router->add('POST', "/api/v1/{$tipo}", function (array $p, array $body) use ($logado, $pdo, $tipo): void {
        $ctx = $logado();
        $ctx->exigir(Permissoes::ACERVO_GERENCIAR);
        $s = new AuxiliarService($pdo(), $tipo);
        Response::ok([$s->singular() => $s->criar($ctx, $body)], 201);
    });

    $router->add('PUT', "/api/v1/{$tipo}/{id}", function (array $p, array $body) use ($logado, $pdo, $tipo): void {
        $ctx = $logado();
        $ctx->exigir(Permissoes::ACERVO_GERENCIAR);
        $s = new AuxiliarService($pdo(), $tipo);
        Response::ok([$s->singular() => $s->atualizar($ctx, (int) $p['id'], $body)]);
    });

    $router->add('PATCH', "/api/v1/{$tipo}/{id}/status", function (array $p, array $body) use ($logado, $pdo, $tipo): void {
        $ctx = $logado();
        $ctx->exigir(Permissoes::ACERVO_GERENCIAR);
        $s = new AuxiliarService($pdo(), $tipo);
        Response::ok([$s->singular() => $s->alterarStatus($ctx, (int) $p['id'], $body['ativo'] ?? null)]);
    });
}

// --- RF08/RF09/RF10/RF11/RF17: livros, exemplares e capa -----------------------
// Leitura: qualquer usuario logado (catalogo). Escrita: acervo.gerenciar.
$inteiroGet = fn (string $k): ?int => isset($_GET[$k]) && ctype_digit((string) $_GET[$k]) ? (int) $_GET[$k] : null;

$router->add('GET', '/api/v1/livros', function () use ($logado, $pdo, $filtroAtivo, $inteiroGet): void {
    $pag = Paginacao::daQuery();
    Response::ok(Paginacao::anexar(['dados' => (new LivroService($pdo()))->listar($logado(), [
        'ativo' => $filtroAtivo(),
        'busca' => isset($_GET['busca']) ? (string) $_GET['busca'] : null,
        'autor_id' => $inteiroGet('autor_id'),
        'categoria_id' => $inteiroGet('categoria_id'),
    ], $pag)], $pag));
});

$router->add('GET', '/api/v1/livros/{id}', function (array $p) use ($logado, $pdo): void {
    Response::ok(['livro' => (new LivroService($pdo()))->buscar($logado(), (int) $p['id'])]);
});

$router->add('POST', '/api/v1/livros', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::ACERVO_GERENCIAR);
    Response::ok(['livro' => (new LivroService($pdo()))->criar($ctx, $body)], 201);
});

$router->add('PUT', '/api/v1/livros/{id}', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::ACERVO_GERENCIAR);
    Response::ok(['livro' => (new LivroService($pdo()))->atualizar($ctx, (int) $p['id'], $body)]);
});

$router->add('PATCH', '/api/v1/livros/{id}/status', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::ACERVO_GERENCIAR);
    Response::ok(['livro' => (new LivroService($pdo()))->alterarStatus($ctx, (int) $p['id'], $body['ativo'] ?? null)]);
});

$router->add('POST', '/api/v1/livros/{id}/exemplares', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::ACERVO_GERENCIAR);
    Response::ok(['exemplar' => (new LivroService($pdo()))->adicionarExemplar($ctx, (int) $p['id'], $body)], 201);
});

$router->add('PUT', '/api/v1/exemplares/{id}', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::ACERVO_GERENCIAR);
    Response::ok(['exemplar' => (new LivroService($pdo()))->atualizarExemplar($ctx, (int) $p['id'], $body)]);
});

$router->add('PATCH', '/api/v1/exemplares/{id}/status', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::ACERVO_GERENCIAR);
    Response::ok(['exemplar' => (new LivroService($pdo()))->alterarStatusExemplar(
        $ctx, (int) $p['id'], $body['status'] ?? null, $body['motivo'] ?? null
    )]);
});

$router->add('PATCH', '/api/v1/exemplares/{id}/ativo', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::ACERVO_GERENCIAR);
    Response::ok(['exemplar' => (new LivroService($pdo()))->alterarAtivoExemplar($ctx, (int) $p['id'], $body['ativo'] ?? null)]);
});

// Capa: multipart/form-data, campo "capa" (JPG, PNG ou WEBP, ate 2 MB). Substitui a anterior.
$router->add('POST', '/api/v1/livros/{id}/capa', function (array $p) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::ACERVO_GERENCIAR);
    $livros = new LivroService($pdo());
    $id = (int) $p['id'];
    $anterior = $livros->capaArquivo($ctx, $id);
    $storage = new CapaStorage();
    $novo = $storage->salvar($ctx->empresaId, $id, $_FILES['capa'] ?? null);
    $livros->definirCapa($ctx, $id, $novo);
    $storage->remover($anterior);
    Response::ok(['livro' => $livros->buscar($ctx, $id)]);
});

$router->add('GET', '/api/v1/livros/{id}/capa', function (array $p) use ($logado, $pdo): void {
    $arquivo = (new LivroService($pdo()))->capaArquivo($logado(), (int) $p['id']);
    if ($arquivo === null) {
        Response::erro('Este livro não tem capa.', 404);
    }
    (new CapaStorage())->enviar($arquivo);
});

$router->add('DELETE', '/api/v1/livros/{id}/capa', function (array $p) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::ACERVO_GERENCIAR);
    $livros = new LivroService($pdo());
    $anterior = $livros->capaArquivo($ctx, (int) $p['id']);
    $livros->definirCapa($ctx, (int) $p['id'], null);
    (new CapaStorage())->remover($anterior);
    Response::semConteudo();
});

// --- RF12/RF13/RF18: emprestimos -------------------------------------------
// Emprestar e confirmar devolucao: emprestimos.operar (balcao). Solicitar devolucao: o proprio usuario.
// Renovar: o proprio usuario ou o Operador. Listar: os proprios, ou todos com historico.empresa (RN18).
$router->add('GET', '/api/v1/emprestimos', function () use ($logado, $pdo, $inteiroGet): void {
    $situacao = isset($_GET['situacao']) ? (string) $_GET['situacao'] : null;
    $pag = Paginacao::daQuery();
    Response::ok(Paginacao::anexar(['dados' => (new EmprestimoService($pdo()))->listar($logado(), [
        'situacao' => in_array($situacao, ['abertos', 'encerrados', 'aguardando'], true) ? $situacao : null,
        'atrasados' => in_array(strtolower((string) ($_GET['atrasados'] ?? '')), ['1', 'true'], true),
        'usuario_id' => $inteiroGet('usuario_id'),
        'busca' => isset($_GET['busca']) ? (string) $_GET['busca'] : null,
    ], $pag)], $pag));
});

$router->add('GET', '/api/v1/emprestimos/{id}', function (array $p) use ($logado, $pdo): void {
    Response::ok(['emprestimo' => (new EmprestimoService($pdo()))->buscar($logado(), (int) $p['id'])]);
});

$router->add('POST', '/api/v1/emprestimos', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::EMPRESTIMOS_OPERAR);
    Response::ok(['emprestimo' => (new EmprestimoService($pdo()))->emprestar($ctx, $body)], 201);
});

$router->add('POST', '/api/v1/emprestimos/{id}/solicitar-devolucao', function (array $p) use ($logado, $pdo): void {
    Response::ok(['emprestimo' => (new EmprestimoService($pdo()))->solicitarDevolucao($logado(), (int) $p['id'])]);
});

$router->add('POST', '/api/v1/emprestimos/{id}/confirmar-devolucao', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::EMPRESTIMOS_OPERAR);
    Response::ok(['emprestimo' => (new EmprestimoService($pdo()))->confirmarDevolucao($ctx, (int) $p['id'], $body)]);
});

$router->add('POST', '/api/v1/emprestimos/{id}/renovar', function (array $p) use ($logado, $pdo): void {
    Response::ok(['emprestimo' => (new EmprestimoService($pdo()))->renovar($logado(), (int) $p['id'])]);
});

$router->add('PATCH', '/api/v1/emprestimos/{id}/pagamento', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::EMPRESTIMOS_OPERAR);
    Response::ok(['emprestimo' => (new EmprestimoService($pdo()))->registrarPagamento($ctx, (int) $p['id'], $body)]);
});

// --- Pedido de emprestimo pelo app (fluxo do app, decisao de 06/12/2026) -------------------------
// Pedir e cancelar: o proprio usuario. Aprovar e recusar: emprestimos.operar. Listar: os proprios, ou todos (RN18).
$router->add('GET', '/api/v1/pedidos', function () use ($logado, $pdo, $inteiroGet): void {
    $situacao = isset($_GET['situacao']) ? (string) $_GET['situacao'] : null;
    $pag = Paginacao::daQuery();
    Response::ok(Paginacao::anexar(['dados' => (new PedidoService($pdo()))->listar($logado(), [
        'situacao' => in_array($situacao, ['pendentes', 'encerrados'], true) ? $situacao : null,
        'usuario_id' => $inteiroGet('usuario_id'),
    ], $pag)], $pag));
});

$router->add('GET', '/api/v1/pedidos/{id}', function (array $p) use ($logado, $pdo): void {
    Response::ok(['pedido' => (new PedidoService($pdo()))->buscar($logado(), (int) $p['id'])]);
});

$router->add('POST', '/api/v1/pedidos', function (array $p, array $body) use ($logado, $pdo): void {
    Response::ok(['pedido' => (new PedidoService($pdo()))->criar($logado(), $body)], 201);
});

$router->add('POST', '/api/v1/pedidos/{id}/aprovar', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::EMPRESTIMOS_OPERAR);
    Response::ok((new PedidoService($pdo()))->aprovar($ctx, (int) $p['id'], $body));
});

$router->add('POST', '/api/v1/pedidos/{id}/recusar', function (array $p, array $body) use ($logado, $pdo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::EMPRESTIMOS_OPERAR);
    Response::ok(['pedido' => (new PedidoService($pdo()))->recusar($ctx, (int) $p['id'], $body)]);
});

$router->add('POST', '/api/v1/pedidos/{id}/cancelar', function (array $p) use ($logado, $pdo): void {
    Response::ok(['pedido' => (new PedidoService($pdo()))->cancelar($logado(), (int) $p['id'])]);
});

// --- RF14/RF15: reservas (a fila e o RN16 ficam em FilaReservas) ---------------------------------
// Reservar: o proprio usuario, ou para outro com reservas.gerenciar. Cancelar: as proprias, ou qualquer uma com
// reservas.gerenciar (RN17). Listar: as proprias, ou todas com reservas/emprestimos/historico (RN18).
$router->add('GET', '/api/v1/reservas', function () use ($logado, $pdo, $inteiroGet): void {
    $situacao = isset($_GET['situacao']) ? (string) $_GET['situacao'] : null;
    $pag = Paginacao::daQuery();
    Response::ok(Paginacao::anexar(['dados' => (new ReservaService($pdo()))->listar($logado(), [
        'situacao' => in_array($situacao, ['ativas', 'encerradas'], true) ? $situacao : null,
        'livro_id' => $inteiroGet('livro_id'),
        'usuario_id' => $inteiroGet('usuario_id'),
    ], $pag)], $pag));
});

$router->add('GET', '/api/v1/reservas/{id}', function (array $p) use ($logado, $pdo): void {
    Response::ok(['reserva' => (new ReservaService($pdo()))->buscar($logado(), (int) $p['id'])]);
});

$router->add('POST', '/api/v1/reservas', function (array $p, array $body) use ($logado, $pdo): void {
    Response::ok(['reserva' => (new ReservaService($pdo()))->criar($logado(), $body)], 201);
});

$router->add('POST', '/api/v1/reservas/{id}/cancelar', function (array $p) use ($logado, $pdo): void {
    Response::ok(['reserva' => (new ReservaService($pdo()))->cancelar($logado(), (int) $p['id'])]);
});

// --- Auditoria (TAP, objetivo 13): so consulta; quem grava sao os servicos ---------------------------
$router->add('GET', '/api/v1/auditoria', function () use ($logado, $pdo, $inteiroGet): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::AUDITORIA_VER);
    $data = function (string $k): ?string {
        if (!isset($_GET[$k]) || $_GET[$k] === '') {
            return null;
        }
        $v = (string) $_GET[$k];
        $d = DateTimeImmutable::createFromFormat('!Y-m-d', $v);
        if ($d === false || $d->format('Y-m-d') !== $v) {
            throw new ValidacaoException("{$k} deve estar no formato AAAA-MM-DD.");
        }
        return $v;
    };
    $texto = fn (string $k): ?string => isset($_GET[$k]) && trim((string) $_GET[$k]) !== '' ? trim((string) $_GET[$k]) : null;
    Response::ok((new Auditoria($pdo()))->listar($ctx, [
        'de' => $data('de'),
        'ate' => $data('ate'),
        'usuario_id' => $inteiroGet('usuario_id'),
        'acao' => $texto('acao'),
        'entidade' => $texto('entidade'),
        'entidade_id' => $inteiroGet('entidade_id'),
        'pagina' => $inteiroGet('pagina') ?? 1,
    ]));
});

$router->dispatch($method, $uri, $body);
