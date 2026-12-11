<?php

declare(strict_types=1);

namespace App\Services;

use App\Core\Paginacao;
use App\Auth\Contexto;
use App\Auth\Permissoes;
use App\Core\ConflitoException;
use App\Core\Documentos;
use App\Core\HttpException;
use App\Core\ValidacaoException;
use DateTimeImmutable;
use PDO;
use Throwable;

/**
 * RF12 (emprestar), RF13 (devolver, em dois passos pelo contrato do app), RF18 (renovar).
 * Regras fixas para todas as empresas (documento). Toda consulta filtra por empresa_id do token (RNF01).
 */
final class EmprestimoService
{
    public const PRAZO_DIAS = 7;          // RN10
    public const LIMITE_SIMULTANEOS = 3;  // RN11
    public const MAX_RENOVACOES = 2;      // RN13 / RF18
    public const MULTA_POR_DIA = 1.00;    // RN21

    private const EM_ABERTO = ['ABERTO', 'AGUARDANDO_CONFIRMACAO'];
    private const STATUS_APP = [
        'ABERTO' => 'Aberto',
        'AGUARDANDO_CONFIRMACAO' => 'Aguardando Confirmação',
        'ATRASADO' => 'Aberto', // legado: atraso agora e calculado pelas datas
        'DEVOLVIDO' => 'Devolvido',
        'PERDIDO' => 'Perdido',
        'DANIFICADO' => 'Danificado',
    ];

    private FilaReservas $fila;

    public function __construct(private PDO $pdo)
    {
        $this->fila = new FilaReservas($pdo);
    }

    // ------------------------------------------------------------- consultas

    /**
     * RF16 / RN18: quem nao tem historico.empresa nem emprestimos.operar ve so os proprios.
     * @param array{situacao: ?string, atrasados: bool, usuario_id: ?int, busca: ?string} $f
     * @return list<array<string, mixed>>
     */
    public function listar(Contexto $ctx, array $f, ?Paginacao $pag = null): array
    {
        $sql = self::SELECT . ' WHERE m.empresa_id = :empresa';
        $args = [':empresa' => $ctx->empresaId];

        if (!$this->veTodos($ctx)) {
            $sql .= ' AND m.usuario_id = :proprio';
            $args[':proprio'] = $ctx->usuarioId;
        } elseif ($f['usuario_id'] !== null) {
            $sql .= ' AND m.usuario_id = :usuario';
            $args[':usuario'] = $f['usuario_id'];
        }
        if ($f['situacao'] === 'abertos') {
            $sql .= " AND m.status IN ('ABERTO', 'AGUARDANDO_CONFIRMACAO', 'ATRASADO')";
        } elseif ($f['situacao'] === 'encerrados') {
            $sql .= " AND m.status IN ('DEVOLVIDO', 'PERDIDO', 'DANIFICADO')";
        } elseif ($f['situacao'] === 'aguardando') {
            $sql .= " AND m.status = 'AGUARDANDO_CONFIRMACAO'";
        }
        if ($f['atrasados']) {
            $sql .= " AND m.status IN ('ABERTO', 'AGUARDANDO_CONFIRMACAO', 'ATRASADO') AND DATE(m.data_prevista_devolucao) < :hoje";
            $args[':hoje'] = (new DateTimeImmutable())->format('Y-m-d');
        }
        $busca = trim((string) ($f['busca'] ?? ''));
        if ($busca !== '') {
            $like = '%' . addcslashes($busca, '%_\\') . '%';
            $sql .= ' AND (l.titulo LIKE :b1 OR e.tombo LIKE :b2 OR u.nome LIKE :b3 OR u.ra LIKE :b4)';
            $args += [':b1' => $like, ':b2' => $like, ':b3' => $like, ':b4' => $like];
        }
        $sql .= ' ORDER BY m.data_emprestimo DESC, m.id DESC';

        return $this->formatar($ctx, Paginacao::linhas($this->pdo, $sql, $args, $pag, 500));
    }

    /** @return array<string, mixed> */
    public function buscar(Contexto $ctx, int $id): array
    {
        $linha = $this->linha($ctx, $id, false);
        return $this->formatar($ctx, [$linha])[0];
    }

    // ------------------------------------------------------------ emprestar

    /**
     * RF12. Feito pelo Operador no balcao (RN22), inclusive para usuario sem acesso ao app.
     * Corpo: exemplar_id | tombo | codigo_barras  +  usuario_id | usuario (e-mail, RA ou CPF).
     * @return array<string, mixed>
     */
    public function emprestar(Contexto $ctx, array $dados, ?callable $naMesmaTransacao = null): array
    {
        $exemplarId = $this->acharExemplarId($ctx, $dados);
        $usuarioId = $this->acharUsuarioId($ctx, $dados);

        $previo = $this->pdo->prepare('SELECT livro_id FROM exemplares WHERE id = :id AND empresa_id = :empresa');
        $previo->execute([':id' => $exemplarId, ':empresa' => $ctx->empresaId]);
        $this->expirarReservas($ctx, (int) $previo->fetchColumn()); // RN16 antes de decidir

        $this->pdo->beginTransaction();
        try {

            // Trava usuario e exemplar: dois balcoes ao mesmo tempo nao passam do limite nem emprestam o mesmo exemplar.
            $u = $this->pdo->prepare('SELECT id, nome, ativo FROM usuarios WHERE id = :id AND empresa_id = :empresa FOR UPDATE');
            $u->execute([':id' => $usuarioId, ':empresa' => $ctx->empresaId]);
            $usuario = $u->fetch();
            $e = $this->pdo->prepare(
                'SELECT e.id, e.livro_id, e.status, e.ativo, l.ativo AS livro_ativo
                   FROM exemplares e JOIN livros l ON l.id = e.livro_id
                  WHERE e.id = :id AND e.empresa_id = :empresa FOR UPDATE'
            );
            $e->execute([':id' => $exemplarId, ':empresa' => $ctx->empresaId]);
            $exemplar = $e->fetch();

            if ((int) $usuario['ativo'] !== 1) {
                throw new ConflitoException('Usuário inativo não pode pegar livros emprestados.'); // RN09
            }
            if ((int) $exemplar['ativo'] !== 1) {
                throw new ConflitoException('Este exemplar está inativo.');
            }
            if ((int) $exemplar['livro_ativo'] !== 1) {
                throw new ConflitoException('Livro inativo não pode ser emprestado.'); // RN07
            }

            $livroId = (int) $exemplar['livro_id'];
            if ($exemplar['status'] === 'RESERVADO') {
                // RN08 / RN16: reservado so sai para o primeiro da fila.
                $r = $this->pdo->prepare(
                    "SELECT id FROM reservas WHERE empresa_id = :empresa AND exemplar_alocado_id = :ex
                        AND status = 'DISPONIVEL_RETIRADA' AND usuario_id = :usuario"
                );
                $r->execute([':empresa' => $ctx->empresaId, ':ex' => $exemplarId, ':usuario' => $usuarioId]);
                if ($r->fetchColumn() === false) {
                    throw new ConflitoException('Este exemplar está separado para o primeiro da fila de reserva.');
                }
            } elseif ($exemplar['status'] !== 'DISPONIVEL') {
                $rotulo = LivroService::STATUS[$exemplar['status']] ?? $exemplar['status'];
                throw new ConflitoException("Exemplar indisponível para empréstimo (situação: {$rotulo}).");
            }

            $c = $this->pdo->prepare(
                "SELECT COUNT(*) FROM emprestimos WHERE empresa_id = :empresa AND usuario_id = :usuario
                    AND status IN ('ABERTO', 'AGUARDANDO_CONFIRMACAO', 'ATRASADO')"
            );
            $c->execute([':empresa' => $ctx->empresaId, ':usuario' => $usuarioId]);
            if ((int) $c->fetchColumn() >= self::LIMITE_SIMULTANEOS) {
                throw new ConflitoException(
                    "{$usuario['nome']} já tem " . self::LIMITE_SIMULTANEOS . ' livros emprestados. Devolva um antes de pegar outro.'
                ); // RN11
            }

            $agora = new DateTimeImmutable();
            $prevista = $agora->modify('+' . self::PRAZO_DIAS . ' days'); // RN10
            $this->pdo->prepare(
                "INSERT INTO emprestimos (empresa_id, exemplar_id, usuario_id, operador_emprestimo_id,
                                          data_emprestimo, data_prevista_devolucao, status)
                 VALUES (:empresa, :ex, :usuario, :operador, :data, :prevista, 'ABERTO')"
            )->execute([
                ':empresa' => $ctx->empresaId,
                ':ex' => $exemplarId,
                ':usuario' => $usuarioId,
                ':operador' => $ctx->usuarioId,
                ':data' => $agora->format('Y-m-d H:i:s'),
                ':prevista' => $prevista->format('Y-m-d H:i:s'),
            ]);
            $emprestimoId = (int) $this->pdo->lastInsertId();
            if ($naMesmaTransacao !== null) {
                $naMesmaTransacao($emprestimoId); // ex.: aprovar o pedido de emprestimo junto
            }

            $this->pdo->prepare("UPDATE exemplares SET status = 'EMPRESTADO', motivo = NULL WHERE id = :id AND empresa_id = :empresa")
                ->execute([':id' => $exemplarId, ':empresa' => $ctx->empresaId]);

            $this->concluirReservasDoUsuario($ctx, $usuarioId, $livroId, $exemplarId);

            (new Auditoria($this->pdo))->registrar($ctx, 'emprestimo.criar', 'emprestimo', $emprestimoId, [
                'usuario_id' => $usuarioId, 'exemplar_id' => $exemplarId, 'livro_id' => $livroId,
                'prevista' => $prevista->format('Y-m-d H:i:s'),
            ]);
            $this->pdo->commit();
        } catch (Throwable $ex) {
            $this->pdo->rollBack();
            throw $ex;
        }
        return $this->buscar($ctx, $emprestimoId);
    }

    // ------------------------------------------------------------- devolver

    /** Passo 1 (contrato do app): o proprio usuario avisa que devolveu. Congela a contagem da multa. */
    public function solicitarDevolucao(Contexto $ctx, int $id): array
    {
        $this->pdo->beginTransaction();
        try {
            $m = $this->linha($ctx, $id, true);
            if ((int) $m['usuario_id'] !== $ctx->usuarioId) {
                if ($ctx->pode(Permissoes::EMPRESTIMOS_OPERAR)) {
                    throw new ConflitoException('Só quem pegou o livro solicita a devolução. No balcão, use a confirmação de devolução.');
                }
                throw new HttpException('Empréstimo não encontrado.', 404);
            }
            if ($m['status'] === 'AGUARDANDO_CONFIRMACAO') {
                throw new ConflitoException('A devolução deste empréstimo já foi solicitada.');
            }
            if (!in_array($m['status'], ['ABERTO', 'ATRASADO'], true)) {
                throw new ConflitoException('Este empréstimo já foi encerrado.');
            }
            $this->pdo->prepare(
                "UPDATE emprestimos SET status = 'AGUARDANDO_CONFIRMACAO', data_solicitacao_devolucao = :agora
                  WHERE id = :id AND empresa_id = :empresa"
            )->execute([':agora' => FilaReservas::agora(), ':id' => $id, ':empresa' => $ctx->empresaId]);
            (new Auditoria($this->pdo))->registrar($ctx, 'emprestimo.solicitar_devolucao', 'emprestimo', $id);
            $this->pdo->commit();
        } catch (Throwable $ex) {
            $this->pdo->rollBack();
            throw $ex;
        }
        return $this->buscar($ctx, $id);
    }

    /**
     * Passo 2 / RF13: o Operador recebe o livro. Funciona com ou sem solicitacao (usuario de balcao, RN22).
     * Corpo: situacao (Devolvido | Perdido | Danificado), motivo, valor_ressarcimento, multa_paga, ressarcimento_pago.
     * @return array<string, mixed>
     */
    public function confirmarDevolucao(Contexto $ctx, int $id, array $dados): array
    {
        $situacao = self::normalizar((string) ($dados['situacao'] ?? 'Devolvido'));
        $mapa = ['devolvido' => 'DEVOLVIDO', 'perdido' => 'PERDIDO', 'danificado' => 'DANIFICADO'];
        $erros = [];
        if (!isset($mapa[$situacao])) {
            $erros[] = 'situacao deve ser Devolvido, Perdido ou Danificado';
        }
        $final = $mapa[$situacao] ?? 'DEVOLVIDO';
        $motivo = trim((string) ($dados['motivo'] ?? ''));
        $ressarcimento = $dados['valor_ressarcimento'] ?? 0;
        $multaPaga = $dados['multa_paga'] ?? false;
        $ressarcimentoPago = $dados['ressarcimento_pago'] ?? false;

        if ($final !== 'DEVOLVIDO' && $motivo === '') {
            $erros[] = 'informe o motivo da perda ou do dano';
        }
        if (mb_strlen($motivo) > 255) {
            $erros[] = 'motivo com até 255 caracteres';
        }
        if (!is_int($ressarcimento) && !is_float($ressarcimento) || $ressarcimento < 0 || $ressarcimento > 100000) {
            $erros[] = 'valor_ressarcimento deve ser um número de 0 a 100000';
            $ressarcimento = 0;
        } elseif ($final === 'DEVOLVIDO' && $ressarcimento > 0) {
            $erros[] = 'valor_ressarcimento só vale para exemplar perdido ou danificado';
        }
        if (!is_bool($multaPaga) || !is_bool($ressarcimentoPago)) {
            $erros[] = 'multa_paga e ressarcimento_pago devem ser true ou false';
        }
        if ($erros !== []) {
            throw new ValidacaoException(ucfirst(implode('; ', $erros)) . '.');
        }

        $this->pdo->beginTransaction();
        try {
            $m = $this->linha($ctx, $id, true);
            if (!in_array($m['status'], ['ABERTO', 'AGUARDANDO_CONFIRMACAO', 'ATRASADO'], true)) {
                throw new ConflitoException('Este empréstimo já foi encerrado.');
            }
            $agora = new DateTimeImmutable();
            // Decisao de 04/12/2026: a multa conta ate a solicitacao, quando ela existe.
            $base = $m['data_solicitacao_devolucao'] !== null ? new DateTimeImmutable($m['data_solicitacao_devolucao']) : $agora;
            $dias = self::diasAtraso($m['data_prevista_devolucao'], $base);
            $multa = round($dias * self::MULTA_POR_DIA, 2); // RN13 do RF13 / RN21
            $ressarcimento = round((float) $ressarcimento, 2);

            $this->pdo->prepare(
                'UPDATE emprestimos SET status = :status, data_real_devolucao = :agora, dias_atraso = :dias,
                        multa_calculada = :multa, multa_paga = :multa_paga,
                        valor_ressarcimento = :ressarcimento, ressarcimento_pago = :ressarcimento_pago,
                        motivo_ocorrencia = :motivo, operador_devolucao_id = :operador
                  WHERE id = :id AND empresa_id = :empresa'
            )->execute([
                ':status' => $final,
                ':agora' => $agora->format('Y-m-d H:i:s'),
                ':dias' => $dias,
                ':multa' => $multa,
                ':multa_paga' => $multa > 0 && $multaPaga ? 1 : 0,
                ':ressarcimento' => $ressarcimento,
                ':ressarcimento_pago' => $ressarcimento > 0 && $ressarcimentoPago ? 1 : 0,
                ':motivo' => $motivo !== '' ? $motivo : null,
                ':operador' => $ctx->usuarioId,
                ':id' => $id,
                ':empresa' => $ctx->empresaId,
            ]);

            $exemplarId = (int) $m['exemplar_id'];
            if ($final === 'DEVOLVIDO') {
                $this->fila->liberarExemplar($ctx, $exemplarId, (int) $m['livro_id']); // RN12 / RN16
            } else {
                // RF13 item 4 / RN20: perda ou dano so pela devolucao.
                $this->pdo->prepare('UPDATE exemplares SET status = :status, motivo = :motivo WHERE id = :id AND empresa_id = :empresa')
                    ->execute([':status' => $final, ':motivo' => $motivo, ':id' => $exemplarId, ':empresa' => $ctx->empresaId]);
            }
            (new Auditoria($this->pdo))->registrar($ctx, 'emprestimo.devolver', 'emprestimo', $id, [
                'situacao' => self::STATUS_APP[$final], 'exemplar_id' => $exemplarId, 'dias_atraso' => $dias,
                'multa' => $multa, 'multa_paga' => $multa > 0 && $multaPaga,
                'valor_ressarcimento' => (float) $ressarcimento, 'motivo' => $motivo !== '' ? $motivo : null,
            ]);
            $this->pdo->commit();
        } catch (Throwable $ex) {
            $this->pdo->rollBack();
            throw $ex;
        }
        return $this->buscar($ctx, $id);
    }

    /** Registra o pagamento de multa e/ou ressarcimento depois da devolucao. */
    public function registrarPagamento(Contexto $ctx, int $id, array $dados): array
    {
        $campos = [];
        foreach (['multa_paga', 'ressarcimento_pago'] as $campo) {
            if (array_key_exists($campo, $dados)) {
                if (!is_bool($dados[$campo])) {
                    throw new ValidacaoException("{$campo} deve ser true ou false.");
                }
                $campos[$campo] = $dados[$campo] ? 1 : 0;
            }
        }
        if ($campos === []) {
            throw new ValidacaoException('Informe multa_paga e/ou ressarcimento_pago.');
        }
        $m = $this->linha($ctx, $id, false);
        if (isset($campos['multa_paga']) && (float) $m['multa_calculada'] <= 0) {
            throw new ConflitoException('Este empréstimo não tem multa.');
        }
        if (isset($campos['ressarcimento_pago']) && (float) $m['valor_ressarcimento'] <= 0) {
            throw new ConflitoException('Este empréstimo não tem valor a ressarcir.');
        }
        $sets = implode(', ', array_map(fn ($c) => "{$c} = :{$c}", array_keys($campos)));
        $args = [':id' => $id, ':empresa' => $ctx->empresaId];
        foreach ($campos as $c => $v) {
            $args[':' . $c] = $v;
        }
        $aud = new Auditoria($this->pdo);
        $aud->emTransacao(function () use ($ctx, $aud, $id, $sets, $args, $campos): void {
            $this->pdo->prepare("UPDATE emprestimos SET {$sets} WHERE id = :id AND empresa_id = :empresa")->execute($args);
            $aud->registrar($ctx, 'emprestimo.pagamento', 'emprestimo', $id, array_map(fn ($v) => $v === 1, $campos));
        });
        return $this->buscar($ctx, $id);
    }

    // -------------------------------------------------------------- renovar

    /**
     * RF18. O proprio usuario (pelo app) ou o Operador. Bloqueios, na ordem:
     * devolucao ja solicitada; usuario inativo; 2 renovacoes seguidas (RN13); emprestimo atrasado;
     * multa ou ressarcimento pendente (decisao de 06/12/2026); fila de reserva para o livro (idem).
     * @return array<string, mixed>
     */
    public function renovar(Contexto $ctx, int $id): array
    {
        $previo = $this->pdo->prepare('SELECT x.livro_id FROM emprestimos m JOIN exemplares x ON x.id = m.exemplar_id
              WHERE m.id = :id AND m.empresa_id = :empresa');
        $previo->execute([':id' => $id, ':empresa' => $ctx->empresaId]);
        $this->expirarReservas($ctx, (int) $previo->fetchColumn());

        $this->pdo->beginTransaction();
        try {
            $m = $this->linha($ctx, $id, true);
            $proprio = (int) $m['usuario_id'] === $ctx->usuarioId;
            if (!$proprio && !$ctx->pode(Permissoes::EMPRESTIMOS_OPERAR)) {
                throw new HttpException('Empréstimo não encontrado.', 404);
            }
            if ($m['status'] === 'AGUARDANDO_CONFIRMACAO') {
                throw new ConflitoException('A devolução deste empréstimo já foi solicitada; não é possível renovar.');
            }
            if (!in_array($m['status'], ['ABERTO', 'ATRASADO'], true)) {
                throw new ConflitoException('Só empréstimo em aberto pode ser renovado.');
            }
            if ((int) $m['usuario_ativo'] !== 1) {
                throw new ConflitoException('Usuário inativo não pode renovar.');
            }
            if ((int) $m['renovacoes'] >= self::MAX_RENOVACOES) {
                throw new ConflitoException('Este livro já foi renovado ' . self::MAX_RENOVACOES . ' vezes seguidas. Devolva-o para pegar de novo.');
            }
            $agora = new DateTimeImmutable();
            if (self::diasAtraso($m['data_prevista_devolucao'], $agora) > 0) {
                throw new ConflitoException('Empréstimo atrasado não pode ser renovado. Devolva o livro e acerte a multa.');
            }
            $p = $this->pdo->prepare(
                'SELECT COUNT(*) FROM emprestimos WHERE empresa_id = :empresa AND usuario_id = :usuario
                    AND ((multa_calculada > 0 AND multa_paga = 0) OR (valor_ressarcimento > 0 AND ressarcimento_pago = 0))'
            );
            $p->execute([':empresa' => $ctx->empresaId, ':usuario' => $m['usuario_id']]);
            if ((int) $p->fetchColumn() > 0) {
                throw new ConflitoException('Há multa ou ressarcimento pendente. Acerte o pagamento antes de renovar.');
            }
            if ($this->fila->temFila($ctx, (int) $m['livro_id'])) {
                throw new ConflitoException('Há reserva na fila para este livro; não é possível renovar.');
            }

            $anterior = new DateTimeImmutable($m['data_prevista_devolucao']);
            $nova = $anterior->modify('+' . self::PRAZO_DIAS . ' days'); // RF18 item 3
            $this->pdo->prepare(
                'UPDATE emprestimos SET data_prevista_devolucao = :nova, renovacoes = renovacoes + 1
                  WHERE id = :id AND empresa_id = :empresa'
            )->execute([':nova' => $nova->format('Y-m-d H:i:s'), ':id' => $id, ':empresa' => $ctx->empresaId]);
            $this->pdo->prepare(
                'INSERT INTO emprestimo_renovacoes (empresa_id, emprestimo_id, usuario_id, data_renovacao, data_prevista_anterior, data_prevista_nova)
                 VALUES (:empresa, :emprestimo, :usuario, :data, :anterior, :nova)'
            )->execute([
                ':empresa' => $ctx->empresaId,
                ':emprestimo' => $id,
                ':usuario' => $ctx->usuarioId,
                ':data' => $agora->format('Y-m-d H:i:s'),
                ':anterior' => $anterior->format('Y-m-d H:i:s'),
                ':nova' => $nova->format('Y-m-d H:i:s'),
            ]); // RF18 item 5
            (new Auditoria($this->pdo))->registrar($ctx, 'emprestimo.renovar', 'emprestimo', $id, [
                'prevista_anterior' => $anterior->format('Y-m-d H:i:s'), 'prevista_nova' => $nova->format('Y-m-d H:i:s'),
            ]);
            $this->pdo->commit();
        } catch (Throwable $ex) {
            $this->pdo->rollBack();
            throw $ex;
        }
        return $this->buscar($ctx, $id);
    }

    // ------------------------------------------------------------- internos

    private const SELECT = 'SELECT m.*, e.tombo, e.codigo_barras, e.livro_id, l.titulo,
                                   u.nome AS usuario_nome, u.ra AS usuario_ra, u.email AS usuario_email, u.ativo AS usuario_ativo
                              FROM emprestimos m
                              JOIN exemplares e ON e.id = m.exemplar_id
                              JOIN livros l ON l.id = e.livro_id
                              JOIN usuarios u ON u.id = m.usuario_id';

    /**
     * RN16 em transacao propria: a reserva vencida expira (e o exemplar passa ao proximo da fila)
     * mesmo que a operacao seguinte seja recusada e desfeita.
     */
    public function expirarReservas(Contexto $ctx, int $livroId): void
    {
        if ($livroId <= 0) {
            return;
        }
        $this->pdo->beginTransaction();
        try {
            $this->fila->processarExpiradas($ctx, $livroId);
            $this->pdo->commit();
        } catch (\Throwable $e) {
            $this->pdo->rollBack();
            throw $e;
        }
    }

    private function veTodos(Contexto $ctx): bool
    {
        return $ctx->pode(Permissoes::HISTORICO_EMPRESA) || $ctx->pode(Permissoes::EMPRESTIMOS_OPERAR);
    }

    /** Emprestimo da empresa; quem nao ve todos so enxerga os proprios (o resto e 404). */
    private function linha(Contexto $ctx, int $id, bool $travar): array
    {
        $stmt = $this->pdo->prepare(self::SELECT . ' WHERE m.id = :id AND m.empresa_id = :empresa' . ($travar ? ' FOR UPDATE' : ''));
        $stmt->execute([':id' => $id, ':empresa' => $ctx->empresaId]);
        $m = $stmt->fetch();
        if (!$m || (!$this->veTodos($ctx) && (int) $m['usuario_id'] !== $ctx->usuarioId)) {
            throw new HttpException('Empréstimo não encontrado.', 404);
        }
        return $m;
    }

    public function acharExemplarId(Contexto $ctx, array $d): int
    {
        if (isset($d['exemplar_id']) && is_int($d['exemplar_id'])) {
            $stmt = $this->pdo->prepare('SELECT id FROM exemplares WHERE id = :v AND empresa_id = :empresa');
            $valor = $d['exemplar_id'];
        } elseif (isset($d['tombo']) && is_string($d['tombo']) && trim($d['tombo']) !== '') {
            $stmt = $this->pdo->prepare('SELECT id FROM exemplares WHERE tombo = :v AND empresa_id = :empresa');
            $valor = strtoupper(trim($d['tombo']));
        } elseif (isset($d['codigo_barras']) && is_string($d['codigo_barras']) && trim($d['codigo_barras']) !== '') {
            $stmt = $this->pdo->prepare('SELECT id FROM exemplares WHERE codigo_barras = :v AND empresa_id = :empresa');
            $valor = trim($d['codigo_barras']);
        } else {
            throw new ValidacaoException('Informe o exemplar: exemplar_id, tombo ou codigo_barras.');
        }
        $stmt->execute([':v' => $valor, ':empresa' => $ctx->empresaId]);
        $id = $stmt->fetchColumn();
        if ($id === false) {
            throw new HttpException('Exemplar não encontrado.', 404);
        }
        return (int) $id;
    }

    public function acharUsuarioId(Contexto $ctx, array $d): int
    {
        if (isset($d['usuario_id']) && is_int($d['usuario_id'])) {
            $stmt = $this->pdo->prepare('SELECT id FROM usuarios WHERE id = :id AND empresa_id = :empresa');
            $stmt->execute([':id' => $d['usuario_id'], ':empresa' => $ctx->empresaId]);
            $ids = $stmt->fetchAll(PDO::FETCH_COLUMN);
        } elseif (isset($d['usuario']) && is_string($d['usuario']) && trim($d['usuario']) !== '') {
            $v = trim($d['usuario']);
            if (str_contains($v, '@')) {
                $stmt = $this->pdo->prepare('SELECT id FROM usuarios WHERE email = :v AND empresa_id = :empresa');
                $stmt->execute([':v' => Documentos::email($v), ':empresa' => $ctx->empresaId]);
            } else {
                $digitos = Documentos::somenteDigitos($v);
                $stmt = $this->pdo->prepare(
                    "SELECT id FROM usuarios WHERE empresa_id = :empresa AND (ra = :ra OR (:cpf <> '' AND cpf = :cpf2))"
                );
                $stmt->execute([':empresa' => $ctx->empresaId, ':ra' => $v, ':cpf' => $digitos, ':cpf2' => $digitos]);
            }
            $ids = $stmt->fetchAll(PDO::FETCH_COLUMN);
        } else {
            throw new ValidacaoException('Informe o usuário: usuario_id ou usuario (e-mail, RA ou CPF).');
        }
        if (count($ids) > 1) {
            throw new ConflitoException('Este CPF está ligado a mais de um cadastro. Use o RA ou o e-mail.');
        }
        if ($ids === []) {
            throw new HttpException('Usuário não encontrado.', 404);
        }
        return (int) $ids[0];
    }

    /**
     * Quem pega o livro sai da fila desse livro. Se ele tinha OUTRO exemplar separado para si,
     * esse exemplar passa para o proximo da fila (RN16).
     */
    private function concluirReservasDoUsuario(Contexto $ctx, int $usuarioId, int $livroId, int $exemplarId): void
    {
        $stmt = $this->pdo->prepare(
            "SELECT id, status, exemplar_alocado_id FROM reservas
              WHERE empresa_id = :empresa AND usuario_id = :usuario AND livro_id = :livro
                AND status IN ('AGUARDANDO', 'DISPONIVEL_RETIRADA') FOR UPDATE"
        );
        $stmt->execute([':empresa' => $ctx->empresaId, ':usuario' => $usuarioId, ':livro' => $livroId]);
        foreach ($stmt->fetchAll() as $r) {
            $this->pdo->prepare("UPDATE reservas SET status = 'CONCLUIDA', data_encerramento = :data WHERE id = :id AND empresa_id = :empresa")
                ->execute([':data' => FilaReservas::agora(), ':id' => $r['id'], ':empresa' => $ctx->empresaId]);
            $outro = $r['exemplar_alocado_id'] !== null ? (int) $r['exemplar_alocado_id'] : null;
            if ($r['status'] === 'DISPONIVEL_RETIRADA' && $outro !== null && $outro !== $exemplarId) {
                $this->fila->liberarExemplar($ctx, $outro, $livroId);
            }
        }
    }

    /** Dias corridos entre a data prevista e a data base (so as datas, sem horas). */
    public static function diasAtraso(string $prevista, DateTimeImmutable $base): int
    {
        $p = new DateTimeImmutable((new DateTimeImmutable($prevista))->format('Y-m-d'));
        $b = new DateTimeImmutable($base->format('Y-m-d'));
        return $b > $p ? (int) $p->diff($b)->days : 0;
    }

    private static function normalizar(string $s): string
    {
        return strtr(mb_strtolower(trim($s)), ['ç' => 'c', 'ã' => 'a', 'í' => 'i', 'á' => 'a', 'é' => 'e']);
    }

    /**
     * @param list<array<string, mixed>> $linhas
     * @return list<array<string, mixed>>
     */
    private function formatar(Contexto $ctx, array $linhas): array
    {
        if ($linhas === []) {
            return [];
        }
        $in = implode(',', array_map(fn ($l) => (int) $l['id'], $linhas));
        $stmt = $this->pdo->prepare(
            "SELECT emprestimo_id, data_renovacao, data_prevista_anterior, data_prevista_nova
               FROM emprestimo_renovacoes WHERE empresa_id = :empresa AND emprestimo_id IN ({$in}) ORDER BY id"
        );
        $stmt->execute([':empresa' => $ctx->empresaId]);
        $renovacoes = [];
        foreach ($stmt->fetchAll() as $r) {
            $renovacoes[(int) $r['emprestimo_id']][] = [
                'data' => $r['data_renovacao'],
                'prevista_anterior' => $r['data_prevista_anterior'],
                'prevista_nova' => $r['data_prevista_nova'],
            ];
        }

        $agora = new DateTimeImmutable();
        $saida = [];
        foreach ($linhas as $m) {
            $aberto = in_array($m['status'], ['ABERTO', 'AGUARDANDO_CONFIRMACAO', 'ATRASADO'], true);
            if ($aberto) {
                // Previa: quanto daria se devolvesse agora (ou na data da solicitacao).
                $base = $m['data_solicitacao_devolucao'] !== null ? new DateTimeImmutable($m['data_solicitacao_devolucao']) : $agora;
                $dias = self::diasAtraso($m['data_prevista_devolucao'], $base);
                $multa = round($dias * self::MULTA_POR_DIA, 2);
            } else {
                $dias = (int) $m['dias_atraso'];
                $multa = (float) $m['multa_calculada'];
            }
            $id = (int) $m['id'];
            $saida[] = [
                'id' => $id,
                'status' => self::STATUS_APP[$m['status']] ?? $m['status'],
                'livro' => ['id' => (int) $m['livro_id'], 'titulo' => $m['titulo']],
                'exemplar' => ['id' => (int) $m['exemplar_id'], 'tombo' => $m['tombo'], 'codigo_barras' => $m['codigo_barras']],
                'usuario' => ['id' => (int) $m['usuario_id'], 'nome' => $m['usuario_nome'], 'ra' => $m['usuario_ra'], 'email' => $m['usuario_email']],
                'data_emprestimo' => $m['data_emprestimo'],
                'data_prevista_devolucao' => $m['data_prevista_devolucao'],
                'data_solicitacao_devolucao' => $m['data_solicitacao_devolucao'],
                'data_real_devolucao' => $m['data_real_devolucao'],
                'atrasado' => $dias > 0,
                'dias_atraso' => $dias,
                'multa' => $multa,
                'multa_paga' => (int) $m['multa_paga'] === 1,
                'valor_ressarcimento' => (float) $m['valor_ressarcimento'],
                'ressarcimento_pago' => (int) $m['ressarcimento_pago'] === 1,
                'motivo_ocorrencia' => $m['motivo_ocorrencia'],
                'renovacoes' => (int) $m['renovacoes'],
                'renovacoes_restantes' => max(0, self::MAX_RENOVACOES - (int) $m['renovacoes']),
                'historico_renovacoes' => $renovacoes[$id] ?? [],
            ];
        }
        return $saida;
    }
}
