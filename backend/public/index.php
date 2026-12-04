<?php

declare(strict_types=1);

require __DIR__ . '/../bootstrap.php';

use App\Auth\AuthService;
use App\Auth\Contexto;
use App\Auth\Permissoes;
use App\Auth\TokenService;
use App\Config\Database;
use App\Core\HttpException;
use App\Core\Response;
use App\Core\Router;
use App\Services\AuxiliarService;
use App\Services\EmpresaService;
use App\Services\PerfilService;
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
$raw = file_get_contents('php://input');
if ($raw !== '' && $raw !== false) {
    $body = json_decode($raw, true);
    if (!is_array($body)) {
        Response::erro('JSON inválido no corpo da requisição.', 400);
    }
}

$authorization = $_SERVER['HTTP_AUTHORIZATION'] ?? (function_exists('getallheaders') ? (getallheaders()['Authorization'] ?? null) : null);
$auth = fn (): AuthService => new AuthService(Database::getConnection(), new TokenService());
$logado = fn (): Contexto => $auth()->autenticar($authorization);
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

$router->add('GET', '/api/v1/auth/me', function () use ($logado): void {
    $ctx = $logado();
    Response::ok(['usuario' => [
        'id' => $ctx->usuarioId,
        'nome' => $ctx->nome,
        'perfil' => $ctx->perfil,
        'permissoes' => $ctx->permissoes,
        'empresa_id' => $ctx->empresaId,
    ]]);
});

$router->add('POST', '/api/v1/auth/logout', function () use ($auth, $authorization): void {
    $servico = $auth();
    $servico->logout($servico->autenticar($authorization));
    Response::semConteudo();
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
    Response::ok(['dados' => (new UsuarioService($pdo()))->listar($ctx, $filtroAtivo(), $busca, $perfil)]);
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
        Response::ok(['dados' => (new AuxiliarService($pdo(), $tipo))->listar($logado(), $filtroAtivo(), $busca)]);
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

$router->dispatch($method, $uri, $body);
