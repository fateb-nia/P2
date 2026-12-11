<?php

declare(strict_types=1);

/*
 * Cria o administrador da plataforma (dono do software). So por aqui: nao existe rota HTTP para isso.
 * Uso (CMD, na raiz do projeto):
 *   docker exec -it biblioteca_api php bin/criar-admin-plataforma.php --nome="Fulano" --email=fulano@exemplo.com
 * A senha e pedida no terminal (nao vai para o historico de comandos). Minimo de 8 caracteres.
 */

if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}

require __DIR__ . '/../bootstrap.php';

use App\Config\Database;
use App\Core\HttpException;
use App\Services\PlataformaService;

$opts = getopt('', ['nome:', 'email:']);
foreach (['nome', 'email'] as $obrigatorio) {
    if (!isset($opts[$obrigatorio]) || !is_string($opts[$obrigatorio])) {
        fwrite(STDERR, "Faltou --{$obrigatorio}.\n");
        fwrite(STDERR, "Uso: php bin/criar-admin-plataforma.php --nome=\"...\" --email=...\n");
        exit(2);
    }
}

function lerSenha(string $prompt): string
{
    fwrite(STDOUT, $prompt);
    $interativo = function_exists('posix_isatty') ? posix_isatty(STDIN) : true;
    if ($interativo) {
        shell_exec('stty -echo 2>/dev/null');
    }
    $senha = rtrim((string) fgets(STDIN), "\r\n");
    if ($interativo) {
        shell_exec('stty echo 2>/dev/null');
    }
    fwrite(STDOUT, "\n");
    return $senha;
}

$senha = lerSenha('Senha do administrador da plataforma (min. ' . PlataformaService::SENHA_MIN . '): ');
if ($senha !== lerSenha('Repita a senha: ')) {
    fwrite(STDERR, "As senhas nao conferem.\n");
    exit(2);
}

try {
    $id = (new PlataformaService(Database::getConnection()))->criarAdmin($opts['nome'], $opts['email'], $senha);
} catch (HttpException $e) {
    fwrite(STDERR, 'Erro: ' . $e->getMessage() . "\n");
    exit(1);
}

echo "Administrador da plataforma criado (id {$id}). Login no app: {$opts['email']}\n";
