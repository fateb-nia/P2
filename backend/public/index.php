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
use App\Services\PerfilService;
use App\Services\UsuarioService;

// Erros esperados (HttpException) viram a resposta com o status dela.
// Os demais: registra no log do container e devolve 500 sem expor detalhes ao cliente.
set_exception_handler(function (Throwable $e): void {
    if ($e instanceof HttpException) {
        Response::erro($e->getMessage(), $e->status());
    }
    error_log((string) $e);
    $debug = getenv('APP_DEBUG') === 'true';
    Response::json(
        $debug ? ['erro' => 'Erro interno.', 'detalhe' => $e->getMessage()] : ['erro' => 'Erro interno.'],
        500
    );
});

$method = $_SERVER['REQUEST_METHOD'];
$uri = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH) ?? '/';

$body = [];
$raw = file_get_contents('php://input');
if ($raw !== '' && $raw !== false) {
    $body = json_decode($raw, true);
    if (!is_array($body)) {
        Response::erro('JSON invalido no corpo da requisicao.', 400);
    }
}

$authorization = $_SERVER['HTTP_AUTHORIZATION'] ?? (function_exists('getallheaders') ? (getallheaders()['Authorization'] ?? null) : null);
$auth = fn (): AuthService => new AuthService(Database::getConnection(), new TokenService());

$logado = fn (): Contexto => $auth()->autenticar($authorization);

/** ?ativo=1 / ?ativo=0 / ausente */
$filtroAtivo = function (): ?bool {
    if (!isset($_GET['ativo']) || $_GET['ativo'] === '') {
        return null;
    }
    return in_array(strtolower((string) $_GET['ativo']), ['1', 'true'], true);
};

$router = new Router();

$router->add('GET', '/api/v1/health', function (): void {
    Database::getConnection()->query('SELECT 1');
    Response::json(['status' => 'ok', 'banco' => 'conectado', 'versao' => 'v1']);
});

// RF02 - Efetuar login
$router->add('POST', '/api/v1/auth/login', function (array $params, array $body) use ($auth): void {
    $resultado = $auth()->login(
        (string) ($body['login'] ?? ''),
        (string) ($body['senha'] ?? '')
    );
    Response::json($resultado);
});

// Dados do usuario logado (usado pelo app para validar a sessao salva)
$router->add('GET', '/api/v1/auth/me', function () use ($auth, $authorization): void {
    $ctx = $auth()->autenticar($authorization);
    Response::json([
        'id' => $ctx->usuarioId,
        'nome' => $ctx->nome,
        'perfil' => $ctx->perfil,
        'permissoes' => $ctx->permissoes,
    ]);
});

$router->add('POST', '/api/v1/auth/logout', function () use ($auth, $authorization): void {
    $servico = $auth();
    $servico->logout($servico->autenticar($authorization));
    Response::semConteudo();
});

// RF03 - Perfis
$router->add('GET', '/api/v1/permissoes', function () use ($logado): void {
    $logado()->exigir(Permissoes::PERFIS_GERENCIAR);
    $lista = [];
    foreach (Permissoes::catalogo() as $codigo => $descricao) {
        $lista[] = ['codigo' => $codigo, 'descricao' => $descricao];
    }
    Response::json($lista);
});

$router->add('GET', '/api/v1/perfis', function () use ($logado, $filtroAtivo): void {
    $ctx = $logado();
    // usuarios.gerenciar precisa listar perfis para escolher um ao cadastrar usuario (RF04).
    $ctx->exigir(Permissoes::PERFIS_GERENCIAR, Permissoes::USUARIOS_GERENCIAR);
    Response::json((new PerfilService(Database::getConnection()))->listar($ctx, $filtroAtivo()));
});

$router->add('GET', '/api/v1/perfis/{id}', function (array $p) use ($logado): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::PERFIS_GERENCIAR, Permissoes::USUARIOS_GERENCIAR);
    Response::json((new PerfilService(Database::getConnection()))->buscar($ctx, (int) $p['id']));
});

$router->add('POST', '/api/v1/perfis', function (array $p, array $body) use ($logado): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::PERFIS_GERENCIAR);
    Response::json((new PerfilService(Database::getConnection()))->criar($ctx, $body), 201);
});

$router->add('PUT', '/api/v1/perfis/{id}', function (array $p, array $body) use ($logado): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::PERFIS_GERENCIAR);
    Response::json((new PerfilService(Database::getConnection()))->atualizar($ctx, (int) $p['id'], $body));
});

$router->add('PATCH', '/api/v1/perfis/{id}/status', function (array $p, array $body) use ($logado): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::PERFIS_GERENCIAR);
    Response::json(
        (new PerfilService(Database::getConnection()))->alterarStatus($ctx, (int) $p['id'], $body['ativo'] ?? null)
    );
});

// RF04 - Usuarios
$router->add('GET', '/api/v1/usuarios', function () use ($logado, $filtroAtivo): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::USUARIOS_GERENCIAR);
    $busca = isset($_GET['busca']) ? (string) $_GET['busca'] : null;
    Response::json((new UsuarioService(Database::getConnection()))->listar($ctx, $filtroAtivo(), $busca));
});

$router->add('GET', '/api/v1/usuarios/{id}', function (array $p) use ($logado): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::USUARIOS_GERENCIAR);
    Response::json((new UsuarioService(Database::getConnection()))->buscar($ctx, (int) $p['id']));
});

$router->add('POST', '/api/v1/usuarios', function (array $p, array $body) use ($logado): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::USUARIOS_GERENCIAR);
    Response::json((new UsuarioService(Database::getConnection()))->criar($ctx, $body), 201);
});

$router->add('PUT', '/api/v1/usuarios/{id}', function (array $p, array $body) use ($logado): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::USUARIOS_GERENCIAR);
    Response::json((new UsuarioService(Database::getConnection()))->atualizar($ctx, (int) $p['id'], $body));
});

$router->add('PATCH', '/api/v1/usuarios/{id}/status', function (array $p, array $body) use ($logado): void {
    $ctx = $logado();
    $ctx->exigir(Permissoes::USUARIOS_GERENCIAR);
    Response::json(
        (new UsuarioService(Database::getConnection()))->alterarStatus($ctx, (int) $p['id'], $body['ativo'] ?? null)
    );
});

$router->dispatch($method, $uri, $body);
