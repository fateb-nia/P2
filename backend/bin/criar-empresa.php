<?php

declare(strict_types=1);

/*
 * RF01 - Cadastro de empresa pelo administrador da plataforma (MVP: linha de comando).
 * Uso (CMD, na raiz do projeto):
 *   docker exec -it biblioteca_api php bin/criar-empresa.php --nome="FATEB" --codigo=fateb --admin-nome="Fulano" --admin-login=admin [--cnpj=00.000.000/0000-00]
 * A senha do admin e pedida no terminal (nao vai para o historico de comandos).
 */

if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}

require __DIR__ . '/../bootstrap.php';

use App\Config\Database;
use App\Core\ConflitoException;
use App\Core\ValidacaoException;
use App\Services\EmpresaService;

$opts = getopt('', ['nome:', 'codigo:', 'cnpj::', 'admin-nome:', 'admin-login:']);
foreach (['nome', 'codigo', 'admin-nome', 'admin-login'] as $obrigatorio) {
    if (!isset($opts[$obrigatorio]) || !is_string($opts[$obrigatorio])) {
        fwrite(STDERR, "Faltou --{$obrigatorio}.\n");
        fwrite(STDERR, "Uso: php bin/criar-empresa.php --nome=\"...\" --codigo=... --admin-nome=\"...\" --admin-login=... [--cnpj=...]\n");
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

try {
    $resultado = (new EmpresaService(Database::getConnection()))->criar(
        $opts['nome'],
        $opts['codigo'],
        isset($opts['cnpj']) && is_string($opts['cnpj']) ? $opts['cnpj'] : null,
        $opts['admin-nome'],
        $opts['admin-login'],
        $senha
    );
} catch (ValidacaoException | ConflitoException $e) {
    fwrite(STDERR, 'Erro: ' . $e->getMessage() . "\n");
    exit(1);
}

echo "Empresa criada.\n";
echo "  empresa_id: {$resultado['empresa_id']}\n";
echo "  perfil Admin id: {$resultado['perfil_id']}\n";
echo "  usuario admin id: {$resultado['usuario_id']}\n";
echo "Login no app: usuario={$opts['admin-login']} (codigo da empresa: {$resultado['codigo']})\n";
