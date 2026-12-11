<?php

declare(strict_types=1);

/*
 * RF01 pela linha de comando (mesma regra do autocadastro do app: POST /api/v1/empresas).
 * Uso (CMD, na raiz do projeto):
 *   docker exec -it biblioteca_api php bin/criar-empresa.php --nome="FATEB" --admin-nome="Fulano" --admin-email=fulano@fateb.br [--cnpj=...] [--admin-ra=...] [--admin-cpf=...]
 * A senha do admin e pedida no terminal (nao vai para o historico de comandos).
 */

if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}

require __DIR__ . '/../bootstrap.php';

use App\Config\Database;
use App\Core\HttpException;
use App\Services\EmpresaService;

$opts = getopt('', ['nome:', 'cnpj::', 'admin-nome:', 'admin-email:', 'admin-ra::', 'admin-cpf::']);
foreach (['nome', 'admin-nome', 'admin-email'] as $obrigatorio) {
    if (!isset($opts[$obrigatorio]) || !is_string($opts[$obrigatorio])) {
        fwrite(STDERR, "Faltou --{$obrigatorio}.\n");
        fwrite(STDERR, "Uso: php bin/criar-empresa.php --nome=\"...\" --admin-nome=\"...\" --admin-email=... [--cnpj=...] [--admin-ra=...] [--admin-cpf=...]\n");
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

$senha = lerSenha('Senha do admin: ');
if ($senha !== lerSenha('Repita a senha: ')) {
    fwrite(STDERR, "As senhas nao conferem.\n");
    exit(2);
}

$opcional = fn (string $k): ?string => isset($opts[$k]) && is_string($opts[$k]) ? $opts[$k] : null;

try {
    $r = (new EmpresaService(Database::getConnection()))->criar(
        ['nome' => $opts['nome'], 'cnpj' => $opcional('cnpj')],
        [
            'nome' => $opts['admin-nome'],
            'email' => $opts['admin-email'],
            'ra' => $opcional('admin-ra'),
            'cpf' => $opcional('admin-cpf'),
            'senha' => $senha,
        ]
    );
} catch (HttpException $e) {
    fwrite(STDERR, 'Erro: ' . $e->getMessage() . "\n");
    exit(1);
}

echo "Empresa criada (id {$r['empresa_id']}) com os perfis Admin, Gestor, Operador e Usuario.\n";
echo "Admin: usuario id {$r['usuario_id']}. Login no app: {$opts['admin-email']}\n";
