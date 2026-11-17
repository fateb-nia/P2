<?php

declare(strict_types=1);

namespace App\Auth;

use App\Core\HttpException;
use App\Core\ValidacaoException;
use PDO;

/** RF02 - Efetuar Login, RN01, RN22, RNF03. */
final class AuthService
{
    private const MSG_CREDENCIAIS = 'Empresa, usuário ou senha inválidos.';
    private const MSG_SESSAO = 'Sessão inválida ou expirada.';

    public function __construct(private PDO $pdo, private TokenService $tokens)
    {
    }

    /** @return array<string, mixed> */
    public function login(string $empresa, string $login, string $senha): array
    {
        $empresa = strtolower(trim($empresa));
        $login = trim($login);
        if ($empresa === '' || $login === '' || $senha === '') {
            throw new ValidacaoException('Informe empresa, usuário e senha.');
        }

        $stmt = $this->pdo->prepare(
            'SELECT u.id, u.nome, u.senha_hash, u.ativo, u.acesso_sistema, u.token_versao,
                    e.id AS empresa_id, e.codigo AS empresa_codigo, e.nome AS empresa_nome, e.ativo AS empresa_ativa,
                    p.nome AS perfil, p.permissoes
               FROM usuarios u
               JOIN empresas e ON e.id = u.empresa_id
               JOIN perfis p ON p.id = u.perfil_id AND p.empresa_id = u.empresa_id
              WHERE e.codigo = :empresa AND u.login = :login
              LIMIT 1'
        );
        $stmt->execute([':empresa' => $empresa, ':login' => $login]);
        $u = $stmt->fetch();

        // Mesmo custo de tempo exista ou nao o usuario: nao revela quais empresas/logins existem.
        $hash = ($u && $u['senha_hash'] !== null) ? $u['senha_hash'] : self::hashFicticio();
        $senhaOk = password_verify($senha, $hash);

        // RF02 item 2: credencial invalida -> mensagem unica, sem dizer qual campo errou.
        if (!$u || $u['senha_hash'] === null || !$senhaOk) {
            throw new HttpException(self::MSG_CREDENCIAIS, 401);
        }

        // So depois da senha correta revela o motivo do bloqueio (RF02 itens 3 e 4).
        if ((int) $u['empresa_ativa'] !== 1) {
            throw new HttpException('Empresa inativa. Procure o administrador do sistema.', 403);
        }
        if ((int) $u['ativo'] !== 1) {
            throw new HttpException('Usuário inativo. Procure o administrador da biblioteca.', 403);
        }
        if ((int) $u['acesso_sistema'] !== 1) {
            throw new HttpException('Usuário sem acesso ao sistema. Procure o administrador da biblioteca.', 403);
        }

        $sessao = $this->tokens->emitir((int) $u['id'], (int) $u['empresa_id'], (int) $u['token_versao']);

        return [
            'token' => $sessao['token'],
            'expira_em' => $sessao['expira_em'],
            'usuario' => [
                'id' => (int) $u['id'],
                'nome' => $u['nome'],
                'perfil' => $u['perfil'],
                'permissoes' => self::permissoes($u['permissoes']),
            ],
            'empresa' => [
                'codigo' => $u['empresa_codigo'],
                'nome' => $u['empresa_nome'],
            ],
        ];
    }

    /**
     * Middleware: valida o token e confere no banco, a cada requisicao, se usuario e empresa
     * continuam ativos (RN01 vale na hora, nao so no login).
     */
    public function autenticar(?string $authorization): Contexto
    {
        if ($authorization === null || !preg_match('/^Bearer\s+(\S+)$/i', trim($authorization), $m)) {
            throw new HttpException('Autenticação necessária.', 401);
        }
        $claims = $this->tokens->validar($m[1]);

        $stmt = $this->pdo->prepare(
            'SELECT u.id, u.nome, u.ativo, u.acesso_sistema, u.token_versao,
                    e.ativo AS empresa_ativa, p.nome AS perfil, p.permissoes
               FROM usuarios u
               JOIN empresas e ON e.id = u.empresa_id
               JOIN perfis p ON p.id = u.perfil_id AND p.empresa_id = u.empresa_id
              WHERE u.id = :id AND u.empresa_id = :empresa
              LIMIT 1'
        );
        $stmt->execute([':id' => $claims['sub'], ':empresa' => $claims['emp']]);
        $u = $stmt->fetch();

        if (
            !$u
            || (int) $u['token_versao'] !== $claims['ver']
            || (int) $u['empresa_ativa'] !== 1
            || (int) $u['ativo'] !== 1
            || (int) $u['acesso_sistema'] !== 1
        ) {
            throw new HttpException(self::MSG_SESSAO, 401);
        }

        return new Contexto(
            (int) $u['id'],
            $claims['emp'],
            $u['nome'],
            $u['perfil'],
            self::permissoes($u['permissoes'])
        );
    }

    /** Invalida todos os tokens do usuario (todos os aparelhos). */
    public function logout(Contexto $ctx): void
    {
        $stmt = $this->pdo->prepare(
            'UPDATE usuarios SET token_versao = token_versao + 1 WHERE id = :id AND empresa_id = :empresa'
        );
        $stmt->execute([':id' => $ctx->usuarioId, ':empresa' => $ctx->empresaId]);
    }

    /** @return list<string> */
    private static function permissoes(string $json): array
    {
        $lista = json_decode($json, true);
        return is_array($lista) ? array_values(array_map('strval', $lista)) : [];
    }

    private static function hashFicticio(): string
    {
        static $hash = null;
        return $hash ??= password_hash('senha-ficticia-para-tempo-constante', PASSWORD_DEFAULT);
    }
}
