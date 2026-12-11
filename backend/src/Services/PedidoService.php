<?php

declare(strict_types=1);

namespace App\Services;

use App\Core\Paginacao;
use App\Auth\Contexto;
use App\Auth\Permissoes;
use App\Core\ConflitoException;
use App\Core\HttpException;
use App\Core\ValidacaoException;
use DateTimeImmutable;
use PDO;
use Throwable;

/**
 * Pedido de emprestimo pelo app (fluxo do app, decisao de 06/12/2026).
 * O usuario pede um livro; o Operador aprova (vira emprestimo com todas as regras do RF12) ou recusa.
 * Toda consulta filtra por empresa_id do token (RNF01).
 */
final class PedidoService
{
    private const STATUS_APP = [
        'PENDENTE' => 'Pendente',
        'APROVADO' => 'Aprovado',
        'RECUSADO' => 'Recusado',
        'CANCELADO' => 'Cancelado',
    ];

    private const SELECT =
        'SELECT p.*, l.titulo AS livro_titulo, u.nome AS usuario_nome, u.ra AS usuario_ra, u.email AS usuario_email,
                o.nome AS operador_nome
           FROM pedidos_emprestimo p
           JOIN livros l ON l.id = p.livro_id
           JOIN usuarios u ON u.id = p.usuario_id
           LEFT JOIN usuarios o ON o.id = p.operador_id';

    private EmprestimoService $emprestimos;

    public function __construct(private PDO $pdo)
    {
        $this->emprestimos = new EmprestimoService($pdo);
    }

    /**
     * Quem tem emprestimos.operar ou historico.empresa ve todos; os demais, so os proprios (RN18).
     * @param array{situacao: ?string, usuario_id: ?int} $f
     * @return list<array<string, mixed>>
     */
    public function listar(Contexto $ctx, array $f, ?Paginacao $pag = null): array
    {
        $sql = self::SELECT . ' WHERE p.empresa_id = :empresa';
        $args = [':empresa' => $ctx->empresaId];
        if (!$this->veTodos($ctx)) {
            $sql .= ' AND p.usuario_id = :eu';
            $args[':eu'] = $ctx->usuarioId;
        } elseif (($f['usuario_id'] ?? null) !== null) {
            $sql .= ' AND p.usuario_id = :usuario';
            $args[':usuario'] = $f['usuario_id'];
        }
        $situacao = $f['situacao'] ?? null;
        if ($situacao === 'pendentes') {
            $sql .= " AND p.status = 'PENDENTE'";
        } elseif ($situacao === 'encerrados') {
            $sql .= " AND p.status <> 'PENDENTE'";
        }
        $sql .= ' ORDER BY p.data_pedido DESC, p.id DESC';
        return array_map(fn (array $p) => $this->formatar($p), Paginacao::linhas($this->pdo, $sql, $args, $pag));
    }

    /** @return array<string, mixed> */
    public function buscar(Contexto $ctx, int $id): array
    {
        return $this->formatar($this->linha($ctx, $id, false));
    }

    /**
     * O proprio usuario pede um livro.
     * @param array<string, mixed> $dados
     * @return array<string, mixed>
     */
    public function criar(Contexto $ctx, array $dados): array
    {
        $erros = [];
        $livroId = $dados['livro_id'] ?? null;
        if (!is_int($livroId) || $livroId <= 0) {
            $erros[] = 'informe livro_id';
        }
        $obs = $dados['observacao'] ?? null;
        if ($obs !== null && !is_string($obs)) {
            $erros[] = 'observacao deve ser texto';
        }
        $obs = is_string($obs) ? trim($obs) : '';
        if (mb_strlen($obs) > 255) {
            $erros[] = 'observacao com até 255 caracteres';
        }
        if ($erros !== []) {
            throw new ValidacaoException(ucfirst(implode('; ', $erros)) . '.');
        }

        $this->emprestimos->expirarReservas($ctx, $livroId); // RN16: libera exemplar de reserva vencida

        $this->pdo->beginTransaction();
        try {
            // Trava o usuario: dois pedidos ao mesmo tempo nao passam das regras abaixo.
            $u = $this->pdo->prepare('SELECT id, ativo FROM usuarios WHERE id = :id AND empresa_id = :empresa FOR UPDATE');
            $u->execute([':id' => $ctx->usuarioId, ':empresa' => $ctx->empresaId]);
            $usuario = $u->fetch();
            if (!$usuario || (int) $usuario['ativo'] !== 1) {
                throw new ConflitoException('Usuário inativo não pode pedir livros.'); // RN09
            }

            $l = $this->pdo->prepare('SELECT id, titulo, ativo FROM livros WHERE id = :id AND empresa_id = :empresa');
            $l->execute([':id' => $livroId, ':empresa' => $ctx->empresaId]);
            $livro = $l->fetch();
            if (!$livro) {
                throw new HttpException('Livro não encontrado.', 404);
            }
            if ((int) $livro['ativo'] !== 1) {
                throw new ConflitoException('Livro inativo não pode ser emprestado.'); // RN07
            }

            $dup = $this->pdo->prepare(
                "SELECT
                    (SELECT COUNT(*) FROM pedidos_emprestimo
                      WHERE empresa_id = :e1 AND usuario_id = :u1 AND livro_id = :l1 AND status = 'PENDENTE') AS pedido,
                    (SELECT COUNT(*) FROM emprestimos m JOIN exemplares x ON x.id = m.exemplar_id
                      WHERE m.empresa_id = :e2 AND m.usuario_id = :u2 AND x.livro_id = :l2
                        AND m.status IN ('ABERTO', 'AGUARDANDO_CONFIRMACAO', 'ATRASADO')) AS emprestimo"
            );
            $dup->execute([
                ':e1' => $ctx->empresaId, ':u1' => $ctx->usuarioId, ':l1' => $livroId,
                ':e2' => $ctx->empresaId, ':u2' => $ctx->usuarioId, ':l2' => $livroId,
            ]);
            $d = $dup->fetch();
            if ((int) $d['pedido'] > 0 || (int) $d['emprestimo'] > 0) {
                throw new ConflitoException("Você já tem um pedido pendente ou um empréstimo em aberto de \"{$livro['titulo']}\".");
            }

            // RN11: emprestimos em aberto + pedidos pendentes nao passam do limite.
            $c = $this->pdo->prepare(
                "SELECT
                    (SELECT COUNT(*) FROM emprestimos WHERE empresa_id = :e1 AND usuario_id = :u1
                        AND status IN ('ABERTO', 'AGUARDANDO_CONFIRMACAO', 'ATRASADO'))
                  + (SELECT COUNT(*) FROM pedidos_emprestimo WHERE empresa_id = :e2 AND usuario_id = :u2 AND status = 'PENDENTE')"
            );
            $c->execute([':e1' => $ctx->empresaId, ':u1' => $ctx->usuarioId, ':e2' => $ctx->empresaId, ':u2' => $ctx->usuarioId]);
            if ((int) $c->fetchColumn() >= EmprestimoService::LIMITE_SIMULTANEOS) {
                throw new ConflitoException(
                    'Você já tem ' . EmprestimoService::LIMITE_SIMULTANEOS . ' livros entre empréstimos e pedidos. Devolva um antes de pedir outro.'
                );
            }

            if ($this->exemplarParaAprovar($ctx, $livroId, $ctx->usuarioId) === null) {
                throw new ConflitoException("Não há exemplar disponível de \"{$livro['titulo']}\" no momento. Faça uma reserva.");
            }

            $this->pdo->prepare(
                "INSERT INTO pedidos_emprestimo (empresa_id, livro_id, usuario_id, status, observacao, data_pedido)
                 VALUES (:empresa, :livro, :usuario, 'PENDENTE', :obs, :data)"
            )->execute([
                ':empresa' => $ctx->empresaId,
                ':livro' => $livroId,
                ':usuario' => $ctx->usuarioId,
                ':obs' => $obs !== '' ? $obs : null,
                ':data' => FilaReservas::agora(),
            ]);
            $id = (int) $this->pdo->lastInsertId();
            (new Auditoria($this->pdo))->registrar($ctx, 'pedido.criar', 'pedido', $id, ['livro_id' => $livroId]);
            $this->pdo->commit();
        } catch (Throwable $e) {
            $this->pdo->rollBack();
            throw $e;
        }
        return $this->buscar($ctx, $id);
    }

    /**
     * Operador aprova: escolhe o exemplar (ou o sistema escolhe) e o emprestimo e criado com as regras do RF12.
     * @param array<string, mixed> $dados
     * @return array{pedido: array<string, mixed>, emprestimo: array<string, mixed>}
     */
    public function aprovar(Contexto $ctx, int $id, array $dados): array
    {
        $p = $this->linha($ctx, $id, false);
        $this->exigirPendente($p);
        $livroId = (int) $p['livro_id'];
        $usuarioId = (int) $p['usuario_id'];

        $this->emprestimos->expirarReservas($ctx, $livroId);

        $temExemplar = isset($dados['exemplar_id']) || isset($dados['tombo']) || isset($dados['codigo_barras']);
        if ($temExemplar) {
            $exemplarId = $this->emprestimos->acharExemplarId($ctx, $dados);
            $x = $this->pdo->prepare('SELECT livro_id FROM exemplares WHERE id = :id AND empresa_id = :empresa');
            $x->execute([':id' => $exemplarId, ':empresa' => $ctx->empresaId]);
            if ((int) $x->fetchColumn() !== $livroId) {
                throw new ValidacaoException('O exemplar informado não é do livro pedido.');
            }
        } else {
            $exemplarId = $this->exemplarParaAprovar($ctx, $livroId, $usuarioId);
            if ($exemplarId === null) {
                throw new ConflitoException('Nenhum exemplar disponível para aprovar este pedido agora.');
            }
        }

        // O emprestimo e o pedido mudam na mesma transacao: se o pedido ja tiver sido decidido
        // por outro operador, o emprestimo tambem e desfeito.
        $emprestimo = $this->emprestimos->emprestar(
            $ctx,
            ['exemplar_id' => $exemplarId, 'usuario_id' => $usuarioId],
            function (int $emprestimoId) use ($ctx, $id): void {
                $u = $this->pdo->prepare(
                    "UPDATE pedidos_emprestimo SET status = 'APROVADO', data_decisao = :data, operador_id = :operador,
                            emprestimo_id = :emprestimo
                      WHERE id = :id AND empresa_id = :empresa AND status = 'PENDENTE'"
                );
                $u->execute([
                    ':data' => FilaReservas::agora(),
                    ':operador' => $ctx->usuarioId,
                    ':emprestimo' => $emprestimoId,
                    ':id' => $id,
                    ':empresa' => $ctx->empresaId,
                ]);
                if ($u->rowCount() !== 1) {
                    throw new ConflitoException('Este pedido já foi decidido.');
                }
                (new Auditoria($this->pdo))->registrar($ctx, 'pedido.aprovar', 'pedido', $id, ['emprestimo_id' => $emprestimoId]);
            }
        );
        return ['pedido' => $this->buscar($ctx, $id), 'emprestimo' => $emprestimo];
    }

    /** @param array<string, mixed> $dados */
    public function recusar(Contexto $ctx, int $id, array $dados): array
    {
        $motivo = isset($dados['motivo']) && is_string($dados['motivo']) ? trim($dados['motivo']) : '';
        if ($motivo === '') {
            throw new ValidacaoException('Informe o motivo da recusa.');
        }
        if (mb_strlen($motivo) > 255) {
            throw new ValidacaoException('Motivo com até 255 caracteres.');
        }
        $this->decidir($ctx, $id, 'RECUSADO', $motivo);
        return $this->buscar($ctx, $id);
    }

    /** So o proprio usuario cancela o proprio pedido pendente. */
    public function cancelar(Contexto $ctx, int $id): array
    {
        $p = $this->linha($ctx, $id, false);
        if ((int) $p['usuario_id'] !== $ctx->usuarioId) {
            throw new ConflitoException('Só quem fez o pedido pode cancelá-lo. A equipe usa a recusa.');
        }
        $this->decidir($ctx, $id, 'CANCELADO', null);
        return $this->buscar($ctx, $id);
    }

    // ------------------------------------------------------------- internos

    private function decidir(Contexto $ctx, int $id, string $status, ?string $motivo): void
    {
        $this->pdo->beginTransaction();
        try {
            $p = $this->linha($ctx, $id, true);
            $this->exigirPendente($p);
            $this->pdo->prepare(
                'UPDATE pedidos_emprestimo SET status = :status, motivo_recusa = :motivo, data_decisao = :data, operador_id = :operador
                  WHERE id = :id AND empresa_id = :empresa'
            )->execute([
                ':status' => $status,
                ':motivo' => $motivo,
                ':data' => FilaReservas::agora(),
                ':operador' => $status === 'RECUSADO' ? $ctx->usuarioId : null,
                ':id' => $id,
                ':empresa' => $ctx->empresaId,
            ]);
            (new Auditoria($this->pdo))->registrar(
                $ctx,
                $status === 'RECUSADO' ? 'pedido.recusar' : 'pedido.cancelar',
                'pedido',
                $id,
                $motivo !== null ? ['motivo' => $motivo] : []
            );
            $this->pdo->commit();
        } catch (Throwable $e) {
            $this->pdo->rollBack();
            throw $e;
        }
    }

    /** @param array<string, mixed> $p */
    private function exigirPendente(array $p): void
    {
        if ($p['status'] !== 'PENDENTE') {
            throw new ConflitoException('Este pedido já foi ' . mb_strtolower(self::STATUS_APP[$p['status']]) . '.');
        }
    }

    /**
     * Exemplar que a aprovacao usaria: o separado para este usuario na fila (RN16) ou o primeiro disponivel.
     */
    private function exemplarParaAprovar(Contexto $ctx, int $livroId, int $usuarioId): ?int
    {
        $r = $this->pdo->prepare(
            "SELECT exemplar_alocado_id FROM reservas
              WHERE empresa_id = :empresa AND livro_id = :livro AND usuario_id = :usuario
                AND status = 'DISPONIVEL_RETIRADA' AND exemplar_alocado_id IS NOT NULL LIMIT 1"
        );
        $r->execute([':empresa' => $ctx->empresaId, ':livro' => $livroId, ':usuario' => $usuarioId]);
        $reservado = $r->fetchColumn();
        if ($reservado !== false) {
            return (int) $reservado;
        }
        $d = $this->pdo->prepare(
            "SELECT id FROM exemplares WHERE empresa_id = :empresa AND livro_id = :livro AND ativo = 1 AND status = 'DISPONIVEL'
              ORDER BY tombo, id LIMIT 1"
        );
        $d->execute([':empresa' => $ctx->empresaId, ':livro' => $livroId]);
        $livre = $d->fetchColumn();
        return $livre === false ? null : (int) $livre;
    }

    private function veTodos(Contexto $ctx): bool
    {
        return $ctx->pode(Permissoes::EMPRESTIMOS_OPERAR) || $ctx->pode(Permissoes::HISTORICO_EMPRESA);
    }

    /** Pedido da empresa; quem nao ve todos so enxerga os proprios (o resto e 404). */
    private function linha(Contexto $ctx, int $id, bool $travar): array
    {
        $stmt = $this->pdo->prepare(self::SELECT . ' WHERE p.id = :id AND p.empresa_id = :empresa' . ($travar ? ' FOR UPDATE' : ''));
        $stmt->execute([':id' => $id, ':empresa' => $ctx->empresaId]);
        $p = $stmt->fetch();
        if (!$p || (!$this->veTodos($ctx) && (int) $p['usuario_id'] !== $ctx->usuarioId)) {
            throw new HttpException('Pedido não encontrado.', 404);
        }
        return $p;
    }

    /** @param array<string, mixed> $p */
    private function formatar(array $p): array
    {
        return [
            'id' => (int) $p['id'],
            'status' => self::STATUS_APP[$p['status']],
            'livro' => ['id' => (int) $p['livro_id'], 'titulo' => $p['livro_titulo']],
            'usuario' => [
                'id' => (int) $p['usuario_id'],
                'nome' => $p['usuario_nome'],
                'ra' => $p['usuario_ra'],
                'email' => $p['usuario_email'],
            ],
            'observacao' => $p['observacao'],
            'motivo_recusa' => $p['motivo_recusa'],
            'data_pedido' => $p['data_pedido'],
            'data_decisao' => $p['data_decisao'],
            'operador' => $p['operador_id'] !== null ? ['id' => (int) $p['operador_id'], 'nome' => $p['operador_nome']] : null,
            'emprestimo_id' => $p['emprestimo_id'] !== null ? (int) $p['emprestimo_id'] : null,
        ];
    }
}
