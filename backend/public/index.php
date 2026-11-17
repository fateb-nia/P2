<?php

declare(strict_types=1);

require __DIR__ . '/../bootstrap.php';

use App\Auth\AuthService;
use App\Auth\TokenService;
use App\Config\Database;
use App\Core\HttpException;
use App\Core\Response;
use App\Core\Router;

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

$router = new Router();

$router->add('GET', '/api/v1/health', function (): void {
    Database::getConnection()->query('SELECT 1');
    Response::json(['status' => 'ok', 'banco' => 'conectado', 'versao' => 'v1']);
});

// RF02 - Efetuar login
$router->add('POST', '/api/v1/auth/login', function (array $params, array $body) use ($auth): void {
    $resultado = $auth()->login(
        (string) ($body['empresa'] ?? ''),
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

$router->dispatch($method, $uri, $body);
