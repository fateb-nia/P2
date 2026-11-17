<?php

declare(strict_types=1);

spl_autoload_register(function (string $class): void {
    $prefix = 'App\\';
    if (strncmp($class, $prefix, strlen($prefix)) !== 0) {
        return;
    }
    $file = __DIR__ . '/../src/' . str_replace('\\', '/', substr($class, strlen($prefix))) . '.php';
    if (is_file($file)) {
        require $file;
    }
});

use App\Config\Database;
use App\Core\Response;
use App\Core\Router;

// Erro nao tratado: registra no log do container e devolve 500 sem expor detalhes ao cliente.
set_exception_handler(function (Throwable $e): void {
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

$router = new Router();

$router->add('GET', '/api/v1/health', function (): void {
    Database::getConnection()->query('SELECT 1');
    Response::json(['status' => 'ok', 'banco' => 'conectado', 'versao' => 'v1']);
});

$router->dispatch($method, $uri, $body);
