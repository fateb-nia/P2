<?php

declare(strict_types=1);

/*
 * Administrador da plataforma (dono do software). So por aqui: nao existe rota HTTP para isso.
 * Criar (CMD, na raiz do projeto):
 *   docker exec -it biblioteca_api php bin/criar-admin-plataforma.php --nome="Fulano" --email=fulano@exemplo.com
 * Trocar a senha (encerra as sessoes abertas dele):
 *   docker exec -it biblioteca_api php bin/criar-admin-plataforma.php --trocar-senha --email=fulano@exemplo.com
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

$opts = getopt('', ['nome:', 'email:', 'trocar-senha']);
$trocar = array_key_exists('trocar-senha', $opts);
$obrigatorios = $trocar ? ['email'] : ['nome', 'email'];
foreach ($obrigatorios as $obrigatorio) {
    if (!isset($opts[$obrigatorio]) || !is_string($opts[$obrigatorio])) {
        fwrite(STDERR, "Faltou --{$obrigatorio}.\n");
        fwrite(STDERR, "Criar:        php bin/criar-admin-plataforma.php --nome=\"...\" --email=...\n");
        fwrite(STDERR, "Trocar senha: php bin/criar-admin-plataforma.php --trocar-senha --email=...\n");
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

$rotulo = $trocar ? 'Nova senha' : 'Senha do administrador da plataforma';
$senha = lerSenha($rotulo . ' (min. ' . PlataformaService::SENHA_MIN . '): ');
if ($senha !== lerSenha('Repita a senha: ')) {
    fwrite(STDERR, "As senhas nao conferem.\n");
    exit(2);
}

$servico = new PlataformaService(Database::getConnection());
try {
    if ($trocar) {
        $servico->trocarSenhaAdmin($opts['email'], $senha);
        echo "Senha trocada. As sessoes abertas desse administrador foram encerradas.\n";
        exit(0);
    }
    $id = $servico->criarAdmin($opts['nome'], $opts['email'], $senha);
} catch (HttpException $e) {
    fwrite(STDERR, 'Erro: ' . $e->getMessage() . "\n");
    exit(1);
}

echo "Administrador da plataforma criado (id {$id}). Login no app: {$opts['email']}\n";
