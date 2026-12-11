<?php

declare(strict_types=1);

namespace App\Services;

use App\Core\Paginacao;
use App\Auth\Contexto;
use App\Core\ConflitoException;
use App\Core\Documentos;
use App\Core\HttpException;
use App\Core\ValidacaoException;
use PDO;
use PDOException;
use Throwable;

/**
 * RF04 - Cadastrar Usuario (RN02, RN05, RN19, RN22, RNF02), RF10 (editar/inativar).
 * Contrato do app (04/12/2026): identificacao por e-mail, RA e CPF; perfil informado pelo nome.
 * empresa_id vem SEMPRE do token (Contexto); qualquer empresa_id enviado pelo app e ignorado (RNF01).
 */
final class UsuarioService
{
    private const SELECT = 'SELECT u.id, u.nome, u.email, u.ra, u.cpf, u.acesso_sistema, u.ativo, u.criado_em,
                                   p.id AS perfil_id, p.nome AS perfil_nome, p.permissoes AS perfil_permissoes
                              FROM usuarios u
                              JOIN perfis p ON p.id = u.perfil_id AND p.empresa_id = u.empresa_id';

    public function __construct(private PDO $pdo)
    {
    }

    /** @return list<array<string, mixed>> */
    public function listar(Contexto $ctx, ?bool $ativo, ?string $busca, ?string $perfil, ?Paginacao $pag = null): array
    {
        $sql = self::SELECT . ' WHERE u.empresa_id = :empresa';
        $args = [':empresa' => $ctx->empresaId];
        if ($ativo !== null) {
            $sql .= ' AND u.ativo = :ativo';
            $args[':ativo'] = $ativo ? 1 : 0;
        }
        if ($perfil !== null && trim($perfil) !== '') {
            $sql .= ' AND p.nome = :perfil';
            $args[':perfil'] = trim($perfil);
        }
        $busca = $busca !== null ? trim($busca) : '';
        if ($busca !== '') {
            $like = '%' . addcslashes($busca, '%_\\') . '%';
            $sql .= ' AND (u.nome LIKE :b1 OR u.email LIKE :b2 OR u.ra LIKE :b3 OR u.cpf LIKE :b4)';
            $args += [':b1' => $like, ':b2' => $like, ':b3' => $like, ':b4' => $like];
        }
        $sql .= ' ORDER BY u.nome';

        return array_map([self::class, 'formatar'], Paginacao::linhas($this->pdo, $sql, $args, $pag));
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

        $id = (new Auditoria($this->pdo))->emTransacao(function () use ($ctx, $d): int {
            try {
                $stmt = $this->pdo->prepare(
                    'INSERT INTO usuarios (empresa_id, perfil_id, nome, email, ra, cpf, senha_hash, acesso_sistema, ativo)
                     VALUES (:empresa, :perfil, :nome, :email, :ra, :cpf, :senha_hash, :acesso, 1)'
                );
                $stmt->execute([
                    ':empresa' => $ctx->empresaId,
                    ':perfil' => $d['perfil_id'],
                    ':nome' => $d['nome'],
                    ':email' => $d['email'],
                    ':ra' => $d['ra'],
                    ':cpf' => $d['cpf'],
                    ':senha_hash' => $d['senha'] !== null ? password_hash($d['senha'], PASSWORD_DEFAULT) : null,
                    ':acesso' => $d['acesso_sistema'] ? 1 : 0,
                ]);
            } catch (PDOException $e) {
                throw self::traduzirDuplicado($e);
            }
            $id = (int) $this->pdo->lastInsertId();
            (new Auditoria($this->pdo))->registrar($ctx, 'usuario.criar', 'usuario', $id, [
                'nome' => $d['nome'], 'email' => $d['email'], 'ra' => $d['ra'],
                'perfil_id' => $d['perfil_id'], 'acesso_sistema' => $d['acesso_sistema'],
            ]);
            return $id;
        });

        return $this->buscar($ctx, $id);
    }

    /**
     * Substitui os dados do usuario. "senha" e opcional: se vier, troca a senha e encerra
     * as sessoes abertas desse usuario.
     * @return array<string, mixed>
     */
    public function atualizar(Contexto $ctx, int $id, array $dados): array
    {
        $atual = $this->buscar($ctx, $id);
        $this->exigirGerenciavel($ctx, $atual);
        $d = $this->validar($ctx, $dados, $atual);

        if ($id === $ctx->usuarioId) {
            if ($d['perfil_id'] !== $atual['perfil_id']) {
                throw new ConflitoException('Você não pode trocar o seu próprio perfil.');
            }
            if (!$d['acesso_sistema']) {
                throw new ConflitoException('Você não pode remover o seu próprio acesso ao sistema.');
            }
        }

        $sql = 'UPDATE usuarios
                   SET perfil_id = :perfil, nome = :nome, email = :email, ra = :ra, cpf = :cpf,
                       acesso_sistema = :acesso';
        $args = [
            ':perfil' => $d['perfil_id'],
            ':nome' => $d['nome'],
            ':email' => $d['email'],
            ':ra' => $d['ra'],
            ':cpf' => $d['cpf'],
            ':acesso' => $d['acesso_sistema'] ? 1 : 0,
            ':id' => $id,
            ':empresa' => $ctx->empresaId,
        ];
        if (!$d['acesso_sistema']) {
            // RN22: sem acesso nao faz login -> remove a senha e encerra as sessoes.
            $sql .= ', senha_hash = NULL, token_versao = token_versao + 1';
        } elseif ($d['senha'] !== null) {
            $sql .= ', senha_hash = :senha_hash, token_versao = token_versao + 1';
            $args[':senha_hash'] = password_hash($d['senha'], PASSWORD_DEFAULT);
        }
        $sql .= ' WHERE id = :id AND empresa_id = :empresa';

        (new Auditoria($this->pdo))->emTransacao(function () use ($ctx, $id, $sql, $args, $atual, $d): void {
            try {
                $this->pdo->prepare($sql)->execute($args);
            } catch (PDOException $e) {
                throw self::traduzirDuplicado($e);
            }
            $mudou = Auditoria::mudancas($atual, $d, ['nome', 'email', 'ra', 'cpf', 'perfil_id', 'acesso_sistema']);
            if ($d['senha'] !== null && $d['acesso_sistema']) {
                $mudou['senha'] = 'alterada'; // nunca o valor
            }
            (new Auditoria($this->pdo))->registrar($ctx, 'usuario.alterar', 'usuario', $id, $mudou);
        });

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
        if ($ativo && !$this->perfilAtivo($ctx, $atual['perfil_id'])) {
            throw new ConflitoException('O perfil deste usuário está inativo. Troque o perfil antes de reativá-lo.');
        }

        (new Auditoria($this->pdo))->emTransacao(function () use ($ctx, $id, $ativo): void {
            $stmt = $this->pdo->prepare('UPDATE usuarios SET ativo = :ativo WHERE id = :id AND empresa_id = :empresa');
            $stmt->execute([':ativo' => $ativo ? 1 : 0, ':id' => $id, ':empresa' => $ctx->empresaId]);
            (new Auditoria($this->pdo))->registrar($ctx, $ativo ? 'usuario.ativar' : 'usuario.inativar', 'usuario', $id);
        });

        return $this->buscar($ctx, $id);
    }

    /**
     * @param array<string, mixed>|null $atual usuario existente (edicao) ou null (cadastro)
     * @return array{nome: string, perfil_id: int, email: ?string, ra: ?string, cpf: ?string, acesso_sistema: bool, senha: ?string}
     */
    private function validar(Contexto $ctx, array $dados, ?array $atual): array
    {
        $nome = trim((string) ($dados['nome'] ?? ''));
        $email = Documentos::email($dados['email'] ?? null);
        $ra = trim((string) ($dados['ra'] ?? ''));
        $cpf = Documentos::somenteDigitos($dados['cpf'] ?? null);
        $acesso = $dados['acesso_sistema'] ?? true;
        $senha = isset($dados['senha']) ? (string) $dados['senha'] : '';

        $erros = [];
        if ($nome === '' || mb_strlen($nome) > 150) {
            $erros[] = 'nome é obrigatório (até 150 caracteres)';
        }
        if ($email !== '' && !Documentos::emailValido($email)) {
            $erros[] = 'e-mail inválido';
        }
        if (mb_strlen($ra) > 50) {
            $erros[] = 'RA com até 50 caracteres';
        }
        if ($cpf !== '' && !Documentos::cpfValido($cpf)) {
            $erros[] = 'CPF deve ter 11 dígitos';
        }
        if (!is_bool($acesso)) {
            $erros[] = 'acesso_sistema deve ser true ou false';
            $acesso = true;
        }

        if ($acesso) {
            // Correcao 2 combinada: quem entra no app precisa de e-mail (unico no sistema todo),
            // para sempre existir um identificador sem ambiguidade.
            if ($email === '') {
                $erros[] = 'e-mail é obrigatório para quem tem acesso ao sistema';
            }
            $precisaSenha = $atual === null || !$atual['acesso_sistema'];
            if ($senha === '' && $precisaSenha) {
                $erros[] = 'senha é obrigatória para quem tem acesso ao sistema';
            } elseif ($senha !== '' && mb_strlen($senha) < EmpresaService::SENHA_MIN) {
                $erros[] = 'senha deve ter pelo menos ' . EmpresaService::SENHA_MIN . ' caracteres';
            }
        } else {
            $senha = ''; // RN22: usuario de balcao nao faz login.
        }

        $perfil = $this->resolverPerfil($ctx, $dados, $atual, $erros);

        if ($erros !== []) {
            throw new ValidacaoException(ucfirst(implode('; ', $erros)) . '.');
        }
        // E-mail unico no sistema todo, incluindo o administrador da plataforma (D15).
        if (PlataformaService::emailReservado($this->pdo, $email)) {
            throw new ConflitoException('Este e-mail já está em uso.');
        }

        // Regra anti-escalada: nao atribui perfil com permissoes que voce nao tem.
        $permissoesPerfil = json_decode((string) $perfil['permissoes'], true) ?: [];
        if (!$ctx->possuiTodas($permissoesPerfil)) {
            throw new HttpException('Você não pode atribuir um perfil com permissões que o seu próprio perfil não tem.', 403);
        }

        return [
            'nome' => $nome,
            'perfil_id' => (int) $perfil['id'],
            'email' => $email !== '' ? $email : null,
            'ra' => $ra !== '' ? $ra : null,
            'cpf' => $cpf !== '' ? $cpf : null,
            'acesso_sistema' => $acesso,
            'senha' => $senha !== '' ? $senha : null,
        ];
    }

    /**
     * Aceita "perfil" (nome, como o app envia) ou "perfil_id". Precisa ser da mesma empresa e ativo
     * (RN02, RN05); na edicao, manter o perfil atual e permitido mesmo que ele tenha sido inativado.
     * @param list<string> $erros
     * @return array{id: int|string, permissoes: string}|null
     */
    private function resolverPerfil(Contexto $ctx, array $dados, ?array $atual, array &$erros): ?array
    {
        if (isset($dados['perfil_id']) && is_int($dados['perfil_id'])) {
            $stmt = $this->pdo->prepare('SELECT id, permissoes, ativo FROM perfis WHERE id = :v AND empresa_id = :empresa');
            $stmt->execute([':v' => $dados['perfil_id'], ':empresa' => $ctx->empresaId]);
        } elseif (isset($dados['perfil']) && is_string($dados['perfil']) && trim($dados['perfil']) !== '') {
            $stmt = $this->pdo->prepare('SELECT id, permissoes, ativo FROM perfis WHERE nome = :v AND empresa_id = :empresa');
            $stmt->execute([':v' => trim($dados['perfil']), ':empresa' => $ctx->empresaId]);
        } else {
            $erros[] = 'perfil é obrigatório'; // RF04 item 2
            return null;
        }

        $perfil = $stmt->fetch();
        $mantem = $perfil && $atual !== null && (int) $perfil['id'] === $atual['perfil_id'];
        if (!$perfil || (!$mantem && (int) $perfil['ativo'] !== 1)) {
            $erros[] = 'perfil não existe ou está inativo';
            return null;
        }
        return $perfil;
    }

    /** Regra anti-escalada: nao edita nem inativa usuario cujo perfil esta "acima" do seu. */
    private function exigirGerenciavel(Contexto $ctx, array $usuario): void
    {
        if ($usuario['id'] !== $ctx->usuarioId && !$ctx->possuiTodas($usuario['permissoes'])) {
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
            if (str_contains($e->getMessage(), 'uk_usuario_email')) {
                return new ConflitoException('Este e-mail já está em uso.');
            }
            if (str_contains($e->getMessage(), 'uk_ra_empresa')) {
                return new ConflitoException('Já existe um usuário com este RA nesta empresa.'); // RN19
            }
        }
        return $e;
    }

    /** Formato plano esperado pelo app: "perfil" e o nome do perfil. */
    private static function formatar(array $l): array
    {
        $permissoes = json_decode((string) $l['perfil_permissoes'], true);
        return [
            'id' => (int) $l['id'],
            'nome' => $l['nome'],
            'email' => $l['email'],
            'ra' => $l['ra'],
            'cpf' => $l['cpf'],
            'perfil' => $l['perfil_nome'],
            'perfil_id' => (int) $l['perfil_id'],
            'permissoes' => is_array($permissoes) ? array_values($permissoes) : [],
            'acesso_sistema' => (int) $l['acesso_sistema'] === 1,
            'ativo' => (int) $l['ativo'] === 1,
            'criado_em' => $l['criado_em'],
        ];
    }
}
