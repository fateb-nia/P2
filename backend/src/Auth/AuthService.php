<?php

declare(strict_types=1);

namespace App\Auth;

use App\Core\ConflitoException;
use App\Core\Documentos;
use App\Core\HttpException;
use App\Core\ValidacaoException;
use PDO;

/** RF02 - Efetuar Login, RN01, RN22, RNF03. */
final class AuthService
{
    private const MSG_CREDENCIAIS = 'Credenciais inválidas.';
    private const MSG_SESSAO = 'Sessão inválida ou expirada.';

    public function __construct(private PDO $pdo, private TokenService $tokens)
    {
    }

    /**
     * RF02 - login por e-mail, RA ou CPF (contrato do app, 04/12/2026).
     * - E-mail e unico no sistema todo: sempre identifica uma pessoa.
     * - RA e unico so dentro da empresa e CPF pode repetir: se mais de um cadastro
     *   valido tiver o mesmo RA/CPF e a mesma senha, pede para entrar com o e-mail.
     * @return array<string, mixed>
     */
    public function login(string $identificador, string $senha): array
    {
        $identificador = trim($identificador);
        if ($identificador === '' || $senha === '') {
            throw new ValidacaoException('Informe o e-mail, RA ou CPF e a senha.');
        }

        // Administrador da plataforma (dono do software): entra pela mesma tela, so com e-mail.
        // O e-mail e unico entre as duas tabelas (conferido no cadastro de usuarios e no script).
        if (str_contains($identificador, '@')) {
            $plataforma = $this->loginPlataforma(Documentos::email($identificador), $identificador, $senha);
            if ($plataforma !== null) {
                return $plataforma;
            }
        }

        $base = 'SELECT u.id, u.nome, u.senha_hash, u.ativo, u.acesso_sistema, u.token_versao,
                        e.id AS empresa_id, e.nome AS empresa_nome, e.ativo AS empresa_ativa,
                        p.nome AS perfil, p.permissoes
                   FROM usuarios u
                   JOIN empresas e ON e.id = u.empresa_id
                   JOIN perfis p ON p.id = u.perfil_id AND p.empresa_id = u.empresa_id';

        if (str_contains($identificador, '@')) {
            $stmt = $this->pdo->prepare($base . ' WHERE u.email = :email LIMIT 1');
            $stmt->execute([':email' => Documentos::email($identificador)]);
        } else {
            $digitos = Documentos::somenteDigitos($identificador);
            $stmt = $this->pdo->prepare($base . ' WHERE u.ra = :ra OR (:cpf <> \'\' AND u.cpf = :cpf2) LIMIT 10');
            $stmt->execute([':ra' => $identificador, ':cpf' => $digitos, ':cpf2' => $digitos]);
        }
        $candidatos = $stmt->fetchAll();

        // Confere a senha de cada candidato. Sem candidato, gasta o mesmo tempo (nao revela se existe).
        $senhaOk = [];
        foreach ($candidatos as $c) {
            if ($c['senha_hash'] !== null && password_verify($senha, $c['senha_hash'])) {
                $senhaOk[] = $c;
            }
        }
        if ($candidatos === [] || array_filter($candidatos, fn ($c) => $c['senha_hash'] !== null) === []) {
            password_verify($senha, self::hashFicticio());
        }

        // RF02 item 2: credencial invalida -> mensagem unica, sem dizer qual campo errou.
        if ($senhaOk === []) {
            throw new HttpException(self::MSG_CREDENCIAIS, 401);
        }

        $validos = array_values(array_filter($senhaOk, fn ($c) =>
            (int) $c['empresa_ativa'] === 1 && (int) $c['ativo'] === 1 && (int) $c['acesso_sistema'] === 1));

        if (count($validos) > 1) {
            throw new ConflitoException('Este RA/CPF está ligado a mais de um cadastro. Entre com o seu e-mail.');
        }

        if ($validos === []) {
            // So depois da senha correta revela o motivo do bloqueio (RF02 itens 3 e 4).
            $u = $senhaOk[0];
            if ((int) $u['empresa_ativa'] !== 1) {
                throw new HttpException('Empresa inativa. Procure o administrador do sistema.', 403);
            }
            if ((int) $u['ativo'] !== 1) {
                throw new HttpException('Usuário inativo. Procure o administrador da biblioteca.', 403);
            }
            throw new HttpException('Usuário sem acesso ao sistema. Procure o administrador da biblioteca.', 403);
        }

        $u = $validos[0];
        $sessao = $this->tokens->emitir((int) $u['id'], (int) $u['empresa_id'], (int) $u['token_versao']);

        return [
            'token' => $sessao['token'],
            'expira_em' => $sessao['expira_em'],
            'usuario' => [
                'id' => (int) $u['id'],
                'nome' => $u['nome'],
                'identificador' => $identificador,
                'perfil' => $u['perfil'],
                'permissoes' => self::permissoes($u['permissoes']),
                'empresa_id' => (int) $u['empresa_id'], // informativo: a API nunca aceita empresa_id vindo do app
                'empresa' => $u['empresa_nome'],
                'plataforma' => false,
            ],
        ];
    }

    /** @return array<string, mixed>|null null = o e-mail nao e de administrador da plataforma */
    private function loginPlataforma(string $email, string $identificador, string $senha): ?array
    {
        $stmt = $this->pdo->prepare(
            'SELECT id, nome, senha_hash, ativo, token_versao FROM administradores_plataforma WHERE email = :email LIMIT 1'
        );
        $stmt->execute([':email' => $email]);
        $a = $stmt->fetch();
        if (!$a) {
            return null;
        }
        if (!password_verify($senha, $a['senha_hash'])) {
            throw new HttpException(self::MSG_CREDENCIAIS, 401);
        }
        if ((int) $a['ativo'] !== 1) {
            throw new HttpException('Acesso de administrador da plataforma desativado.', 403);
        }
        $sessao = $this->tokens->emitir((int) $a['id'], 0, (int) $a['token_versao'], true);
        return [
            'token' => $sessao['token'],
            'expira_em' => $sessao['expira_em'],
            'usuario' => [
                'id' => (int) $a['id'],
                'nome' => $a['nome'],
                'identificador' => $identificador,
                'perfil' => 'Administrador da plataforma',
                'permissoes' => [Permissoes::PLATAFORMA_ADMIN],
                'empresa_id' => null,
                'empresa' => null,
                'plataforma' => true,
            ],
        ];
    }

    /**
     * Middleware: valida o token e confere no banco, a cada requisicao, se usuario e empresa
     * continuam ativos (RN01 vale na hora, nao so no login).
     */
    public function autenticar(?string $authorization): Contexto
    {
        $claims = $this->claims($authorization);
        if ($claims['plat']) {
            throw new HttpException('A conta do administrador da plataforma não acessa os dados de uma biblioteca.', 403);
        }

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

    /** Rotas /api/v1/plataforma/*: so o administrador da plataforma, ativo e com a sessao em vigor. */
    public function autenticarPlataforma(?string $authorization): ContextoPlataforma
    {
        $claims = $this->claims($authorization);
        if (!$claims['plat']) {
            throw new HttpException('Acesso restrito ao administrador da plataforma.', 403);
        }
        $stmt = $this->pdo->prepare(
            'SELECT id, nome, email, ativo, token_versao FROM administradores_plataforma WHERE id = :id LIMIT 1'
        );
        $stmt->execute([':id' => $claims['sub']]);
        $a = $stmt->fetch();
        if (!$a || (int) $a['ativo'] !== 1 || (int) $a['token_versao'] !== $claims['ver']) {
            throw new HttpException(self::MSG_SESSAO, 401);
        }
        return new ContextoPlataforma((int) $a['id'], $a['nome'], $a['email']);
    }

    /** /auth/me e /auth/logout: aceitam os dois tipos de conta. */
    public function sessao(?string $authorization): Contexto|ContextoPlataforma
    {
        return $this->claims($authorization)['plat']
            ? $this->autenticarPlataforma($authorization)
            : $this->autenticar($authorization);
    }

    public function logoutPlataforma(ContextoPlataforma $ctx): void
    {
        $this->pdo->prepare('UPDATE administradores_plataforma SET token_versao = token_versao + 1 WHERE id = :id')
            ->execute([':id' => $ctx->adminId]);
    }

    /** @return array{sub: int, emp: int, ver: int, plat: bool} */
    private function claims(?string $authorization): array
    {
        if ($authorization === null || !preg_match('/^Bearer\s+(\S+)$/i', trim($authorization), $m)) {
            throw new HttpException('Autenticação necessária.', 401);
        }
        return $this->tokens->validar($m[1]);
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
