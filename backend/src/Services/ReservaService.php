<?php

declare(strict_types=1);

namespace App\Services;

use App\Core\Paginacao;
use App\Auth\Contexto;
use App\Auth\Permissoes;
use App\Core\ConflitoException;
use App\Core\HttpException;
use App\Core\ValidacaoException;
use PDO;
use Throwable;

/**
 * RF14 (reservar), RF15 (cancelar) e consulta de reservas. A fila e o RN16 ficam em FilaReservas.
 * Toda consulta filtra por empresa_id do token (RNF01).
 */
final class ReservaService
{
    private const STATUS_APP = [
        'AGUARDANDO' => 'Aguardando',
        'DISPONIVEL_RETIRADA' => 'Disponível para Retirada',
        'CONCLUIDA' => 'Concluída',
        'CANCELADA' => 'Cancelada',
        'EXPIRADA' => 'Expirada',
    ];
    private const ATIVAS = "('AGUARDANDO', 'DISPONIVEL_RETIRADA')";

    private const SELECT =
        'SELECT r.*, l.titulo AS livro_titulo, u.nome AS usuario_nome, u.ra AS usuario_ra, u.email AS usuario_email,
                x.tombo AS exemplar_tombo,
                (SELECT COUNT(*) FROM reservas f
                  WHERE f.empresa_id = r.empresa_id AND f.livro_id = r.livro_id AND f.status = \'AGUARDANDO\'
                    AND (f.data_reserva < r.data_reserva OR (f.data_reserva = r.data_reserva AND f.id < r.id))) + 1 AS posicao
           FROM reservas r
           JOIN livros l ON l.id = r.livro_id
           JOIN usuarios u ON u.id = r.usuario_id
           LEFT JOIN exemplares x ON x.id = r.exemplar_alocado_id';

    private FilaReservas $fila;

    public function __construct(private PDO $pdo)
    {
        $this->fila = new FilaReservas($pdo);
    }

    /**
     * Quem tem reservas.gerenciar, emprestimos.operar ou historico.empresa ve todas; os demais, so as proprias (RN18).
     * @param array{situacao: ?string, livro_id: ?int, usuario_id: ?int} $f
     * @return list<array<string, mixed>>
     */
    public function listar(Contexto $ctx, array $f, ?Paginacao $pag = null): array
    {
        $this->expirar($ctx, null); // RN16: a lista mostra a situacao real

        $sql = self::SELECT . ' WHERE r.empresa_id = :empresa';
        $args = [':empresa' => $ctx->empresaId];
        if (!$this->veTodas($ctx)) {
            $sql .= ' AND r.usuario_id = :eu';
            $args[':eu'] = $ctx->usuarioId;
        } elseif (($f['usuario_id'] ?? null) !== null) {
            $sql .= ' AND r.usuario_id = :usuario';
            $args[':usuario'] = $f['usuario_id'];
        }
        if (($f['livro_id'] ?? null) !== null) {
            $sql .= ' AND r.livro_id = :livro';
            $args[':livro'] = $f['livro_id'];
        }
        $situacao = $f['situacao'] ?? null;
        if ($situacao === 'ativas') {
            $sql .= ' AND r.status IN ' . self::ATIVAS;
            $sql .= ' ORDER BY r.livro_id, r.data_reserva, r.id';
        } else {
            if ($situacao === 'encerradas') {
                $sql .= ' AND r.status NOT IN ' . self::ATIVAS;
            }
            $sql .= ' ORDER BY r.data_reserva DESC, r.id DESC';
        }
        return array_map(fn (array $r) => $this->formatar($r), Paginacao::linhas($this->pdo, $sql, $args, $pag));
    }

    /** @return array<string, mixed> */
    public function buscar(Contexto $ctx, int $id): array
    {
        return $this->formatar($this->linha($ctx, $id, false));
    }

    /**
     * RF14. O usuario reserva para si. Quem tem reservas.gerenciar pode reservar para outro usuario
     * (ex.: usuario de balcao, RN22), informando usuario_id ou usuario (e-mail, RA ou CPF).
     * @param array<string, mixed> $dados
     * @return array<string, mixed>
     */
    public function criar(Contexto $ctx, array $dados): array
    {
        $livroId = $dados['livro_id'] ?? null;
        if (!is_int($livroId) || $livroId <= 0) {
            throw new ValidacaoException('Informe livro_id.');
        }
        $paraOutro = isset($dados['usuario_id']) || isset($dados['usuario']);
        if ($paraOutro) {
            $ctx->exigir(Permissoes::RESERVAS_GERENCIAR);
            $usuarioId = (new EmprestimoService($this->pdo))->acharUsuarioId($ctx, $dados);
        } else {
            $usuarioId = $ctx->usuarioId;
        }

        $this->expirar($ctx, $livroId);

        $this->pdo->beginTransaction();
        try {
            // Trava o livro: duas reservas ao mesmo tempo entram na fila em ordem e sem duplicar.
            $l = $this->pdo->prepare('SELECT id, titulo, ativo FROM livros WHERE id = :id AND empresa_id = :empresa FOR UPDATE');
            $l->execute([':id' => $livroId, ':empresa' => $ctx->empresaId]);
            $livro = $l->fetch();
            if (!$livro) {
                throw new HttpException('Livro não encontrado.', 404);
            }
            if ((int) $livro['ativo'] !== 1) {
                throw new ConflitoException('Livro inativo não pode ser reservado.'); // RN07
            }

            $u = $this->pdo->prepare('SELECT nome, ativo FROM usuarios WHERE id = :id AND empresa_id = :empresa');
            $u->execute([':id' => $usuarioId, ':empresa' => $ctx->empresaId]);
            $usuario = $u->fetch();
            if (!$usuario || (int) $usuario['ativo'] !== 1) {
                throw new ConflitoException('Usuário inativo não pode reservar.'); // RN09
            }

            $d = $this->pdo->prepare(
                "SELECT COUNT(*) FROM exemplares WHERE empresa_id = :empresa AND livro_id = :livro AND ativo = 1 AND status = 'DISPONIVEL'"
            );
            $d->execute([':empresa' => $ctx->empresaId, ':livro' => $livroId]);
            if ((int) $d->fetchColumn() > 0) {
                throw new ConflitoException("Há exemplar disponível de \"{$livro['titulo']}\". Peça o empréstimo em vez de reservar."); // RN14
            }

            $a = $this->pdo->prepare(
                'SELECT COUNT(*) FROM reservas WHERE empresa_id = :empresa AND usuario_id = :usuario AND livro_id = :livro
                    AND status IN ' . self::ATIVAS
            );
            $a->execute([':empresa' => $ctx->empresaId, ':usuario' => $usuarioId, ':livro' => $livroId]);
            if ((int) $a->fetchColumn() > 0) {
                throw new ConflitoException("{$usuario['nome']} já tem uma reserva ativa de \"{$livro['titulo']}\"."); // RN14
            }

            // Suposicao: quem ja esta com o livro emprestado nao entra na fila do mesmo livro.
            $m = $this->pdo->prepare(
                "SELECT COUNT(*) FROM emprestimos m JOIN exemplares x ON x.id = m.exemplar_id
                  WHERE m.empresa_id = :empresa AND m.usuario_id = :usuario AND x.livro_id = :livro
                    AND m.status IN ('ABERTO', 'AGUARDANDO_CONFIRMACAO', 'ATRASADO')"
            );
            $m->execute([':empresa' => $ctx->empresaId, ':usuario' => $usuarioId, ':livro' => $livroId]);
            if ((int) $m->fetchColumn() > 0) {
                throw new ConflitoException("{$usuario['nome']} já está com \"{$livro['titulo']}\" emprestado.");
            }

            $this->pdo->prepare(
                "INSERT INTO reservas (empresa_id, livro_id, usuario_id, data_reserva, status)
                 VALUES (:empresa, :livro, :usuario, :data, 'AGUARDANDO')"
            )->execute([
                ':empresa' => $ctx->empresaId,
                ':livro' => $livroId,
                ':usuario' => $usuarioId,
                ':data' => FilaReservas::agora(),
            ]); // RN15: entra no fim da fila
            $id = (int) $this->pdo->lastInsertId();
            (new Auditoria($this->pdo))->registrar($ctx, 'reserva.criar', 'reserva', $id, [
                'livro_id' => $livroId, 'usuario_id' => $usuarioId,
            ]);
            $this->pdo->commit();
        } catch (Throwable $e) {
            $this->pdo->rollBack();
            throw $e;
        }
        return $this->buscar($ctx, $id);
    }

    /**
     * RF15 / RN17: o usuario cancela as proprias; quem tem reservas.gerenciar cancela qualquer uma.
     * Se o exemplar ja estava separado para esta reserva, ele passa ao proximo da fila (RN16).
     * @return array<string, mixed>
     */
    public function cancelar(Contexto $ctx, int $id): array
    {
        $this->pdo->beginTransaction();
        try {
            $r = $this->linha($ctx, $id, true);
            $propria = (int) $r['usuario_id'] === $ctx->usuarioId;
            if (!$propria && !$ctx->pode(Permissoes::RESERVAS_GERENCIAR)) {
                throw new HttpException('Você só pode cancelar as próprias reservas.', 403);
            }
            if (!in_array($r['status'], ['AGUARDANDO', 'DISPONIVEL_RETIRADA'], true)) {
                throw new ConflitoException('Esta reserva já está ' . mb_strtolower(self::STATUS_APP[$r['status']]) . '.');
            }
            $this->pdo->prepare(
                "UPDATE reservas SET status = 'CANCELADA', data_encerramento = :data, encerrada_por_id = :por
                  WHERE id = :id AND empresa_id = :empresa"
            )->execute([':data' => FilaReservas::agora(), ':por' => $ctx->usuarioId, ':id' => $id, ':empresa' => $ctx->empresaId]);

            if ($r['status'] === 'DISPONIVEL_RETIRADA' && $r['exemplar_alocado_id'] !== null) {
                $this->fila->liberarExemplar($ctx, (int) $r['exemplar_alocado_id'], (int) $r['livro_id']);
            }
            (new Auditoria($this->pdo))->registrar($ctx, 'reserva.cancelar', 'reserva', $id, [
                'usuario_id' => (int) $r['usuario_id'], 'situacao_anterior' => self::STATUS_APP[$r['status']],
            ]);
            $this->pdo->commit();
        } catch (Throwable $e) {
            $this->pdo->rollBack();
            throw $e;
        }
        return $this->buscar($ctx, $id);
    }

    // ------------------------------------------------------------- internos

    private function expirar(Contexto $ctx, ?int $livroId): void
    {
        $this->pdo->beginTransaction();
        try {
            $this->fila->processarExpiradas($ctx, $livroId);
            $this->pdo->commit();
        } catch (Throwable $e) {
            $this->pdo->rollBack();
            throw $e;
        }
    }

    private function veTodas(Contexto $ctx): bool
    {
        return $ctx->pode(Permissoes::RESERVAS_GERENCIAR)
            || $ctx->pode(Permissoes::EMPRESTIMOS_OPERAR)
            || $ctx->pode(Permissoes::HISTORICO_EMPRESA);
    }

    /** Reserva da empresa; quem nao ve todas so enxerga as proprias (o resto e 404). */
    private function linha(Contexto $ctx, int $id, bool $travar): array
    {
        $sql = $travar
            ? 'SELECT * FROM reservas r WHERE r.id = :id AND r.empresa_id = :empresa FOR UPDATE'
            : self::SELECT . ' WHERE r.id = :id AND r.empresa_id = :empresa';
        $stmt = $this->pdo->prepare($sql);
        $stmt->execute([':id' => $id, ':empresa' => $ctx->empresaId]);
        $r = $stmt->fetch();
        if (!$r || (!$this->veTodas($ctx) && (int) $r['usuario_id'] !== $ctx->usuarioId)) {
            throw new HttpException('Reserva não encontrada.', 404);
        }
        return $r;
    }

    /** @param array<string, mixed> $r */
    private function formatar(array $r): array
    {
        return [
            'id' => (int) $r['id'],
            'status' => self::STATUS_APP[$r['status']],
            'livro' => ['id' => (int) $r['livro_id'], 'titulo' => $r['livro_titulo']],
            'usuario' => [
                'id' => (int) $r['usuario_id'],
                'nome' => $r['usuario_nome'],
                'ra' => $r['usuario_ra'],
                'email' => $r['usuario_email'],
            ],
            'posicao_fila' => $r['status'] === 'AGUARDANDO' ? (int) $r['posicao'] : null,
            'exemplar' => $r['exemplar_alocado_id'] !== null && $r['status'] === 'DISPONIVEL_RETIRADA'
                ? ['id' => (int) $r['exemplar_alocado_id'], 'tombo' => $r['exemplar_tombo']]
                : null,
            'data_reserva' => $r['data_reserva'],
            'retirar_ate' => $r['status'] === 'DISPONIVEL_RETIRADA' ? $r['data_expiracao_retirada'] : null,
            'data_encerramento' => $r['data_encerramento'],
        ];
    }
}
