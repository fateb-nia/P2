<?php

declare(strict_types=1);

namespace App\Core;

/**
 * Roteador minimo. Rotas aceitam parametros no formato {nome}, ex.: /api/v1/livros/{id}.
 * O handler recebe (array $params, array $body).
 */
final class Router
{
    /** @var array<int, array{method: string, pattern: string, handler: callable}> */
    private array $routes = [];

    public function add(string $method, string $path, callable $handler): void
    {
        $pattern = '#^' . preg_replace('#\{(\w+)\}#', '(?P<$1>[^/]+)', rtrim($path, '/') ?: '/') . '$#';
        $this->routes[] = ['method' => strtoupper($method), 'pattern' => $pattern, 'handler' => $handler];
    }

    public function dispatch(string $method, string $uri, array $body): never
    {
        $path = rtrim($uri, '/') ?: '/';
        $pathExiste = false;

        foreach ($this->routes as $route) {
            if (!preg_match($route['pattern'], $path, $matches)) {
                continue;
            }
            $pathExiste = true;
            if ($route['method'] !== $method) {
                continue;
            }
            $params = array_filter($matches, 'is_string', ARRAY_FILTER_USE_KEY);
            ($route['handler'])($params, $body);
            Response::erro('Rota não retornou resposta.', 500);
        }

        if ($pathExiste) {
            Response::erro('Método não permitido.', 405);
        }
        Response::erro('Endpoint não encontrado.', 404);
    }
}
