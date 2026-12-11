<?php

declare(strict_types=1);

namespace App\Services;

use App\Auth\Contexto;
use App\Auth\Permissoes;
use App\Core\ConflitoException;
use App\Core\HttpException;
use App\Core\ValidacaoException;
use PDO;
use PDOException;

/**
 * RF03 - Cadastrar Perfil de Usuario (RN03, RN04, RF10).
 * Toda consulta filtra por empresa_id vindo do token (RNF01).
 */
final class PerfilService
{
    public function __construct(private PDO $pdo)
    {
    }

    /** @return list<array<string, mixed>> */
    public function listar(Contexto $ctx, ?bool $ativo): array
    {
        $sql = 'SELECT p.id, p.nome, p.permissoes, p.sistema, p.ativo,
                       (SELECT COUNT(*) FROM usuarios u
                         WHERE u.perfil_id = p.id AND u.empresa_id = p.empresa_id AND u.ativo = 1) AS usuarios_ativos
                  FROM perfis p
                 WHERE p.empresa_id = :empresa';
        $args = [':empresa' => $ctx->empresaId];
        if ($ativo !== null) {
            $sql .= ' AND p.ativo = :ativo';
            $args[':ativo'] = $ativo ? 1 : 0;
        }
        $sql .= ' ORDER BY p.nome';

        $stmt = $this->pdo->prepare($sql);
        $stmt->execute($args);
        return array_map([self::class, 'formatar'], $stmt->fetchAll());
    }

    /** @return array<string, mixed> */
    public function buscar(Contexto $ctx, int $id): array
    {
        $stmt = $this->pdo->prepare(
            'SELECT p.id, p.nome, p.permissoes, p.sistema, p.ativo,
                    (SELECT COUNT(*) FROM usuarios u
                      WHERE u.perfil_id = p.id AND u.empresa_id = p.empresa_id AND u.ativo = 1) AS usuarios_ativos
               FROM perfis p
              WHERE p.id = :id AND p.empresa_id = :empresa'
        );
        $stmt->execute([':id' => $id, ':empresa' => $ctx->empresaId]);
        $linha = $stmt->fetch();
        if (!$linha) {
            // 404 tambem para perfil de outra empresa: nao revela que o id existe.
            throw new HttpException('Perfil não encontrado.', 404);
        }
        return self::formatar($linha);
    }

    /** @return array<string, mixed> */
    public function criar(Contexto $ctx, array $dados): array
    {
        [$nome, $permissoes] = $this->validar($ctx, $dados);

        $id = (new Auditoria($this->pdo))->emTransacao(function () use ($ctx, $nome, $permissoes): int {
            try {
                $stmt = $this->pdo->prepare(
                    'INSERT INTO perfis (empresa_id, nome, permissoes, sistema, ativo)
                     VALUES (:empresa, :nome, :permissoes, 0, 1)'
                );
                $stmt->execute([
                    ':empresa' => $ctx->empresaId,
                    ':nome' => $nome,
                    ':permissoes' => json_encode($permissoes),
                ]);
            } catch (PDOException $e) {
                throw self::traduzirDuplicado($e, $nome);
            }
            $id = (int) $this->pdo->lastInsertId();
            (new Auditoria($this->pdo))->registrar($ctx, 'perfil.criar', 'perfil', $id, ['nome' => $nome, 'permissoes' => $permissoes]);
            return $id;
        });

        return $this->buscar($ctx, $id);
    }

    /** @return array<string, mixed> */
    public function atualizar(Contexto $ctx, int $id, array $dados): array
    {
        $atual = $this->buscar($ctx, $id);
        $this->exigirEditavel($ctx, $atual);
        [$nome, $permissoes] = $this->validar($ctx, $dados);

        (new Auditoria($this->pdo))->emTransacao(function () use ($ctx, $id, $nome, $permissoes, $atual): void {
            try {
                $stmt = $this->pdo->prepare(
                    'UPDATE perfis SET nome = :nome, permissoes = :permissoes
                      WHERE id = :id AND empresa_id = :empresa'
                );
                $stmt->execute([
                    ':nome' => $nome,
                    ':permissoes' => json_encode($permissoes),
                    ':id' => $id,
                    ':empresa' => $ctx->empresaId,
                ]);
            } catch (PDOException $e) {
                throw self::traduzirDuplicado($e, $nome);
            }
            // Troca de permissoes: grava o antes e o depois completos.
            (new Auditoria($this->pdo))->registrar($ctx, 'perfil.alterar', 'perfil', $id, Auditoria::mudancas(
                $atual,
                ['nome' => $nome, 'permissoes' => $permissoes],
                ['nome', 'permissoes']
            ));
        });

        return $this->buscar($ctx, $id);
    }

    /** RF10 / RN04: inativa ou reativa. Nunca exclui. */
    public function alterarStatus(Contexto $ctx, int $id, mixed $ativo): array
    {
        if (!is_bool($ativo)) {
            throw new ValidacaoException('Informe "ativo" como true ou false.');
        }
        $this->pdo->beginTransaction();
        try {
            // Trava a linha do perfil para a contagem de usuarios nao mudar no meio (RN04).
            $stmt = $this->pdo->prepare('SELECT id FROM perfis WHERE id = :id AND empresa_id = :empresa FOR UPDATE');
            $stmt->execute([':id' => $id, ':empresa' => $ctx->empresaId]);
            if (!$stmt->fetch()) {
                throw new HttpException('Perfil não encontrado.', 404);
            }
            $atual = $this->buscar($ctx, $id);
            $this->exigirEditavel($ctx, $atual);

            if (!$ativo && $atual['usuarios_ativos'] > 0) {
                throw new ConflitoException(
                    "Este perfil não pode ser inativado: {$atual['usuarios_ativos']} usuário(s) ativo(s) usam este perfil. "
                    . 'Troque o perfil desses usuários ou inative-os antes.'
                );
            }

            $stmt = $this->pdo->prepare('UPDATE perfis SET ativo = :ativo WHERE id = :id AND empresa_id = :empresa');
            $stmt->execute([':ativo' => $ativo ? 1 : 0, ':id' => $id, ':empresa' => $ctx->empresaId]);
            (new Auditoria($this->pdo))->registrar($ctx, $ativo ? 'perfil.ativar' : 'perfil.inativar', 'perfil', $id);
            $this->pdo->commit();
        } catch (\Throwable $e) {
            $this->pdo->rollBack();
            throw $e;
        }

        return $this->buscar($ctx, $id);
    }

    /** @return array{0: string, 1: list<string>} */
    private function validar(Contexto $ctx, array $dados): array
    {
        $nome = trim((string) ($dados['nome'] ?? ''));
        $permissoes = $dados['permissoes'] ?? [];

        $erros = [];
        if ($nome === '' || mb_strlen($nome) > 80) {
            $erros[] = 'nome é obrigatório (até 80 caracteres)';
        }
        if (!is_array($permissoes) || !array_is_list($permissoes)) {
            $erros[] = 'permissoes deve ser uma lista';
            $permissoes = [];
        }
        $permissoes = array_values(array_unique(array_map('strval', $permissoes)));
        foreach ($permissoes as $p) {
            if (!Permissoes::existe($p)) {
                $erros[] = "permissão desconhecida: {$p}";
            }
        }
        if ($erros !== []) {
            throw new ValidacaoException(implode('; ', $erros));
        }

        if (in_array(Permissoes::TODAS, $permissoes, true)) {
            $permissoes = [Permissoes::TODAS];
        }
        sort($permissoes);

        // Regra anti-escalada: nao concede o que nao possui.
        if (!$ctx->possuiTodas($permissoes)) {
            throw new HttpException('Você não pode conceder permissões que o seu próprio perfil não tem.', 403);
        }

        return [$nome, $permissoes];
    }

    private function exigirEditavel(Contexto $ctx, array $perfil): void
    {
        if ($perfil['sistema']) {
            throw new ConflitoException('O perfil de administrador criado com a empresa não pode ser alterado nem inativado.');
        }
        // Regra anti-escalada: nao mexe em perfil "acima" do seu.
        if (!$ctx->possuiTodas($perfil['permissoes'])) {
            throw new HttpException('Você não pode alterar um perfil com permissões que o seu próprio perfil não tem.', 403);
        }
    }

    private static function traduzirDuplicado(PDOException $e, string $nome): \Throwable
    {
        if (($e->errorInfo[1] ?? null) === 1062) {
            return new ConflitoException("Já existe um perfil com o nome '{$nome}'.");
        }
        return $e;
    }

    /** @return array<string, mixed> */
    private static function formatar(array $linha): array
    {
        $permissoes = json_decode((string) $linha['permissoes'], true);
        return [
            'id' => (int) $linha['id'],
            'nome' => $linha['nome'],
            'permissoes' => is_array($permissoes) ? array_values($permissoes) : [],
            'sistema' => (int) $linha['sistema'] === 1,
            'ativo' => (int) $linha['ativo'] === 1,
            'usuarios_ativos' => (int) $linha['usuarios_ativos'],
        ];
    }
}
