<?php

declare(strict_types=1);

namespace App\Services;

use App\Auth\Contexto;
use App\Core\ConflitoException;
use App\Core\HttpException;
use App\Core\ValidacaoException;
use PDO;
use PDOException;
use Throwable;

/**
 * RF04 - Cadastrar Usuario (RN02, RN05, RN19, RN22, RNF02), RF10 (editar/inativar).
 * Toda consulta filtra por empresa_id vindo do token (RNF01).
 */
final class UsuarioService
{
    private const SENHA_MIN = 8; // Suposicao (mesma do RF01): documento nao define.
    private const LOGIN_REGEX = '/^[A-Za-z0-9._@-]{3,80}$/'; // Suposicao: permite e-mail como login.

    private const SELECT = 'SELECT u.id, u.nome, u.matricula, u.login, u.acesso_sistema, u.ativo, u.criado_em,
                                   p.id AS perfil_id, p.nome AS perfil_nome, p.permissoes AS perfil_permissoes
                              FROM usuarios u
                              JOIN perfis p ON p.id = u.perfil_id AND p.empresa_id = u.empresa_id';

    public function __construct(private PDO $pdo)
    {
    }

    /** @return list<array<string, mixed>> */
    public function listar(Contexto $ctx, ?bool $ativo, ?string $busca): array
    {
        $sql = self::SELECT . ' WHERE u.empresa_id = :empresa';
        $args = [':empresa' => $ctx->empresaId];
        if ($ativo !== null) {
            $sql .= ' AND u.ativo = :ativo';
            $args[':ativo'] = $ativo ? 1 : 0;
        }
        $busca = $busca !== null ? trim($busca) : '';
        if ($busca !== '') {
            $sql .= ' AND (u.nome LIKE :b1 OR u.matricula LIKE :b2 OR u.login LIKE :b3)';
            $like = '%' . addcslashes($busca, '%_\\') . '%';
            $args[':b1'] = $like;
            $args[':b2'] = $like;
            $args[':b3'] = $like;
        }
        $sql .= ' ORDER BY u.nome';

        $stmt = $this->pdo->prepare($sql);
        $stmt->execute($args);
        return array_map([self::class, 'formatar'], $stmt->fetchAll());
    }

    /** @return array<string, mixed> */
    public function buscar(Contexto $ctx, int $id): array
    {
        $stmt = $this->pdo->prepare(self::SELECT . ' WHERE u.id = :id AND u.empresa_id = :empresa');
        $stmt->execute([':id' => $id, ':empresa' => $ctx->empresaId]);
        $linha = $stmt->fetch();
        if (!$linha) {
            throw new HttpException('Usuário não encontrado.', 404);
        }
        return self::formatar($linha);
    }

    /** @return array<string, mixed> */
    public function criar(Contexto $ctx, array $dados): array
    {
        $d = $this->validar($ctx, $dados, null);

        try {
            $stmt = $this->pdo->prepare(
                'INSERT INTO usuarios (empresa_id, perfil_id, nome, matricula, login, senha_hash, acesso_sistema, ativo)
                 VALUES (:empresa, :perfil, :nome, :matricula, :login, :senha_hash, :acesso, 1)'
            );
            $stmt->execute([
                ':empresa' => $ctx->empresaId,
                ':perfil' => $d['perfil_id'],
                ':nome' => $d['nome'],
                ':matricula' => $d['matricula'],
                ':login' => $d['login'],
                ':senha_hash' => $d['senha'] !== null ? password_hash($d['senha'], PASSWORD_DEFAULT) : null,
                ':acesso' => $d['acesso_sistema'] ? 1 : 0,
            ]);
        } catch (PDOException $e) {
            throw self::traduzirDuplicado($e);
        }

        return $this->buscar($ctx, (int) $this->pdo->lastInsertId());
    }

    /**
     * Substitui os dados do usuario. "senha" e opcional: se vier, troca a senha e
     * derruba as sessoes abertas desse usuario.
     * @return array<string, mixed>
     */
    public function atualizar(Contexto $ctx, int $id, array $dados): array
    {
        $atual = $this->buscar($ctx, $id);
        $this->exigirGerenciavel($ctx, $atual);
        $d = $this->validar($ctx, $dados, $atual);

        if ($id === $ctx->usuarioId) {
            if ($d['perfil_id'] !== $atual['perfil']['id']) {
                throw new ConflitoException('Você não pode trocar o seu próprio perfil.');
            }
            if (!$d['acesso_sistema']) {
                throw new ConflitoException('Você não pode remover o seu próprio acesso ao sistema.');
            }
        }

        $sql = 'UPDATE usuarios
                   SET perfil_id = :perfil, nome = :nome, matricula = :matricula, login = :login,
                       acesso_sistema = :acesso';
        $args = [
            ':perfil' => $d['perfil_id'],
            ':nome' => $d['nome'],
            ':matricula' => $d['matricula'],
            ':login' => $d['login'],
            ':acesso' => $d['acesso_sistema'] ? 1 : 0,
            ':id' => $id,
            ':empresa' => $ctx->empresaId,
        ];
        if (!$d['acesso_sistema']) {
            // RN22: sem acesso nao faz login -> remove credenciais e derruba sessoes.
            $sql .= ', senha_hash = NULL, token_versao = token_versao + 1';
        } elseif ($d['senha'] !== null) {
            $sql .= ', senha_hash = :senha_hash, token_versao = token_versao + 1';
            $args[':senha_hash'] = password_hash($d['senha'], PASSWORD_DEFAULT);
        }
        $sql .= ' WHERE id = :id AND empresa_id = :empresa';

        try {
            $this->pdo->prepare($sql)->execute($args);
        } catch (PDOException $e) {
            throw self::traduzirDuplicado($e);
        }

        return $this->buscar($ctx, $id);
    }

    /** RF10: inativa ou reativa. Nunca exclui. */
    public function alterarStatus(Contexto $ctx, int $id, mixed $ativo): array
    {
        if (!is_bool($ativo)) {
            throw new ValidacaoException('Informe "ativo" como true ou false.');
        }
        $atual = $this->buscar($ctx, $id);
        $this->exigirGerenciavel($ctx, $atual);
        if (!$ativo && $id === $ctx->usuarioId) {
            throw new ConflitoException('Você não pode inativar o seu próprio usuário.');
        }
        if ($ativo && !$this->perfilAtivo($ctx, $atual['perfil']['id'])) {
            throw new ConflitoException('O perfil deste usuário está inativo. Troque o perfil antes de reativá-lo.');
        }

        $stmt = $this->pdo->prepare('UPDATE usuarios SET ativo = :ativo WHERE id = :id AND empresa_id = :empresa');
        $stmt->execute([':ativo' => $ativo ? 1 : 0, ':id' => $id, ':empresa' => $ctx->empresaId]);

        return $this->buscar($ctx, $id);
    }

    /**
     * @param array<string, mixed>|null $atual usuario existente (edicao) ou null (cadastro)
     * @return array{nome: string, perfil_id: int, matricula: ?string, acesso_sistema: bool, login: ?string, senha: ?string}
     */
    private function validar(Contexto $ctx, array $dados, ?array $atual): array
    {
        $nome = trim((string) ($dados['nome'] ?? ''));
        $perfilId = $dados['perfil_id'] ?? null;
        $matricula = isset($dados['matricula']) ? trim((string) $dados['matricula']) : '';
        $acesso = $dados['acesso_sistema'] ?? true;
        $login = isset($dados['login']) ? trim((string) $dados['login']) : '';
        $senha = isset($dados['senha']) ? (string) $dados['senha'] : '';

        $erros = [];
        if ($nome === '' || mb_strlen($nome) > 150) {
            $erros[] = 'nome é obrigatório (até 150 caracteres)';
        }
        if (!is_int($perfilId)) {
            $erros[] = 'perfil_id é obrigatório (número do perfil)'; // RF04 item 2
        }
        if (mb_strlen($matricula) > 50) {
            $erros[] = 'matrícula com até 50 caracteres';
        }
        if (!is_bool($acesso)) {
            $erros[] = 'acesso_sistema deve ser true ou false';
            $acesso = true;
        }

        if ($acesso) {
            // RF04 item 5: login e senha obrigatorios para quem tem acesso ao sistema.
            if (!preg_match(self::LOGIN_REGEX, $login)) {
                $erros[] = 'login é obrigatório para quem tem acesso ao sistema (3 a 80 caracteres: letras, números, ponto, hífen, _ ou @)';
            }
            $precisaSenha = $atual === null || $atual['login'] === null || !$atual['acesso_sistema'];
            if ($senha === '' && $precisaSenha) {
                $erros[] = 'senha é obrigatória para quem tem acesso ao sistema';
            } elseif ($senha !== '' && mb_strlen($senha) < self::SENHA_MIN) {
                $erros[] = 'senha deve ter pelo menos ' . self::SENHA_MIN . ' caracteres';
            }
        } else {
            // RN22: usuario de balcao nao faz login.
            $login = '';
            $senha = '';
        }

        if ($erros !== []) {
            throw new ValidacaoException(implode('; ', $erros));
        }

        // Perfil precisa ser da mesma empresa e ativo (RN02, RN05).
        // Na edicao, manter o perfil atual e permitido mesmo que ele tenha sido inativado depois.
        $mantemPerfil = $atual !== null && $atual['perfil']['id'] === $perfilId;
        $stmt = $this->pdo->prepare('SELECT permissoes, ativo FROM perfis WHERE id = :id AND empresa_id = :empresa');
        $stmt->execute([':id' => $perfilId, ':empresa' => $ctx->empresaId]);
        $perfil = $stmt->fetch();
        if (!$perfil || (!$mantemPerfil && (int) $perfil['ativo'] !== 1)) {
            throw new ValidacaoException('perfil_id não existe ou está inativo');
        }
        // Regra anti-escalada: nao atribui perfil com permissoes que voce nao tem.
        $permissoesPerfil = json_decode((string) $perfil['permissoes'], true) ?: [];
        if (!$ctx->possuiTodas($permissoesPerfil)) {
            throw new HttpException('Você não pode atribuir um perfil com permissões que o seu próprio perfil não tem.', 403);
        }

        return [
            'nome' => $nome,
            'perfil_id' => $perfilId,
            'matricula' => $matricula !== '' ? $matricula : null, // RF04 item 6: opcional
            'acesso_sistema' => $acesso,
            'login' => $login !== '' ? $login : null,
            'senha' => $senha !== '' ? $senha : null,
        ];
    }

    /** Regra anti-escalada: nao edita nem inativa usuario cujo perfil esta "acima" do seu. */
    private function exigirGerenciavel(Contexto $ctx, array $usuario): void
    {
        if ($usuario['id'] !== $ctx->usuarioId && !$ctx->possuiTodas($usuario['perfil']['permissoes'])) {
            throw new HttpException('Você não pode alterar um usuário com permissões que o seu próprio perfil não tem.', 403);
        }
    }

    private function perfilAtivo(Contexto $ctx, int $perfilId): bool
    {
        $stmt = $this->pdo->prepare('SELECT ativo FROM perfis WHERE id = :id AND empresa_id = :empresa');
        $stmt->execute([':id' => $perfilId, ':empresa' => $ctx->empresaId]);
        return (int) $stmt->fetchColumn() === 1;
    }

    private static function traduzirDuplicado(PDOException $e): Throwable
    {
        if (($e->errorInfo[1] ?? null) === 1062) {
            if (str_contains($e->getMessage(), 'uk_usuario_login')) {
                return new ConflitoException('Este login já está em uso. Escolha outro.');
            }
            if (str_contains($e->getMessage(), 'uk_matricula_empresa')) {
                return new ConflitoException('Já existe um usuário com esta matrícula nesta empresa.'); // RN19
            }
        }
        return $e;
    }

    /** @return array<string, mixed> */
    private static function formatar(array $l): array
    {
        $permissoes = json_decode((string) $l['perfil_permissoes'], true);
        return [
            'id' => (int) $l['id'],
            'nome' => $l['nome'],
            'matricula' => $l['matricula'],
            'login' => $l['login'],
            'acesso_sistema' => (int) $l['acesso_sistema'] === 1,
            'ativo' => (int) $l['ativo'] === 1,
            'perfil' => [
                'id' => (int) $l['perfil_id'],
                'nome' => $l['perfil_nome'],
                'permissoes' => is_array($permissoes) ? array_values($permissoes) : [],
            ],
            'criado_em' => $l['criado_em'],
        ];
    }
}
