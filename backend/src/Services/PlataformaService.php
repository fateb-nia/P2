<?php

declare(strict_types=1);

namespace App\Services;

use App\Core\Paginacao;
use App\Auth\ContextoPlataforma;
use App\Core\ConflitoException;
use App\Core\Documentos;
use App\Core\HttpException;
use App\Core\ValidacaoException;
use PDO;

/**
 * Painel do administrador da plataforma (dono do software). Escopo decidido em 10/12/2026:
 * listar as empresas com totais e ativar/inativar. Nao le nem altera dados internos das bibliotecas.
 */
final class PlataformaService
{
    /** Senha do dono da plataforma: minimo de 8 (recomendacao NIST), acima dos 6 dos usuarios. Decisao do Rafael, 10/12. */
    public const SENHA_MIN = 8;

    private const SELECT =
        "SELECT e.id, e.nome, e.cnpj, e.ativo, e.criado_em,
                (SELECT COUNT(*) FROM usuarios u WHERE u.empresa_id = e.id AND u.ativo = 1) AS usuarios_ativos,
                (SELECT COUNT(*) FROM livros l WHERE l.empresa_id = e.id AND l.ativo = 1) AS livros_ativos,
                (SELECT COUNT(*) FROM exemplares x WHERE x.empresa_id = e.id AND x.ativo = 1) AS exemplares_ativos,
                (SELECT COUNT(*) FROM emprestimos m WHERE m.empresa_id = e.id
                    AND m.status IN ('ABERTO', 'AGUARDANDO_CONFIRMACAO', 'ATRASADO')) AS emprestimos_abertos,
                (SELECT u.id FROM usuarios u JOIN perfis p ON p.id = u.perfil_id AND p.empresa_id = u.empresa_id
                  WHERE u.empresa_id = e.id AND p.sistema = 1 ORDER BY u.id LIMIT 1) AS admin_id
           FROM empresas e";

    public function __construct(private PDO $pdo)
    {
    }

    /**
     * @param array{ativo: ?bool, busca: ?string} $f
     * @return array{dados: list<array<string, mixed>>, resumo: array{total: int, ativas: int, inativas: int}}
     */
    public function listarEmpresas(array $f, ?Paginacao $pag = null): array
    {
        $sql = self::SELECT . ' WHERE 1 = 1';
        $args = [];
        if ($f['ativo'] !== null) {
            $sql .= ' AND e.ativo = :ativo';
            $args[':ativo'] = $f['ativo'] ? 1 : 0;
        }
        if ($f['busca'] !== null) {
            $sql .= ' AND (e.nome LIKE :b1 OR e.cnpj LIKE :b2)';
            $termo = '%' . addcslashes($f['busca'], '%_\\') . '%';
            $args[':b1'] = $termo;
            $args[':b2'] = $termo;
        }
        $linhas = Paginacao::linhas($this->pdo, $sql . ' ORDER BY e.nome, e.id', $args, $pag);
        $dados = array_map(fn (array $e) => $this->formatar($e), $linhas);

        $r = $this->pdo->query('SELECT COUNT(*) AS total, COALESCE(SUM(ativo = 1), 0) AS ativas FROM empresas')->fetch();
        return Paginacao::anexar([
            'dados' => $dados,
            'resumo' => [
                'total' => (int) $r['total'],
                'ativas' => (int) $r['ativas'],
                'inativas' => (int) $r['total'] - (int) $r['ativas'],
            ],
        ], $pag);
    }

    /** @return array<string, mixed> */
    public function buscarEmpresa(int $id): array
    {
        $stmt = $this->pdo->prepare(self::SELECT . ' WHERE e.id = :id');
        $stmt->execute([':id' => $id]);
        $e = $stmt->fetch();
        if (!$e) {
            throw new HttpException('Empresa não encontrada.', 404);
        }
        return $this->formatar($e);
    }

    /**
     * Ativa ou inativa a empresa. Inativa: ninguem dela entra, e quem estava logado
     * perde o acesso na proxima requisicao (RN01, conferido a cada chamada).
     * @return array<string, mixed>
     */
    public function alterarStatusEmpresa(ContextoPlataforma $ctx, int $id, mixed $ativo): array
    {
        if (!is_bool($ativo)) {
            throw new ValidacaoException('Informe ativo como true ou false.');
        }
        $this->buscarEmpresa($id);
        $aud = new Auditoria($this->pdo);
        $aud->emTransacao(function () use ($ctx, $aud, $id, $ativo): void {
            $this->pdo->prepare('UPDATE empresas SET ativo = :ativo WHERE id = :id')
                ->execute([':ativo' => $ativo ? 1 : 0, ':id' => $id]);
            // Registro na auditoria da propria empresa; usuario_id vazio porque o autor nao e usuario dela.
            $aud->registrarComo($id, null, $ativo ? 'empresa.ativar' : 'empresa.inativar', 'empresa', $id, [
                'por' => 'administrador da plataforma',
                'admin_plataforma' => $ctx->email,
            ]);
        });
        return $this->buscarEmpresa($id);
    }

    /**
     * Usado so pelo script bin/criar-admin-plataforma.php (sem rota HTTP).
     * @return int id do administrador criado
     */
    public function criarAdmin(string $nome, string $email, string $senha): int
    {
        $nome = trim($nome);
        $email = Documentos::email($email);
        $erros = [];
        if ($nome === '' || mb_strlen($nome) > 150) {
            $erros[] = 'nome é obrigatório (até 150 caracteres)';
        }
        if (!Documentos::emailValido($email)) {
            $erros[] = 'e-mail inválido';
        }
        if (mb_strlen($senha) < self::SENHA_MIN) {
            $erros[] = 'senha deve ter pelo menos ' . self::SENHA_MIN . ' caracteres';
        }
        if ($erros !== []) {
            throw new ValidacaoException(ucfirst(implode('; ', $erros)) . '.');
        }

        $u = $this->pdo->prepare('SELECT COUNT(*) FROM usuarios WHERE email = :email');
        $u->execute([':email' => $email]);
        if ((int) $u->fetchColumn() > 0 || self::emailReservado($this->pdo, $email)) {
            throw new ConflitoException('Este e-mail já está em uso.');
        }
        $this->pdo->prepare(
            'INSERT INTO administradores_plataforma (nome, email, senha_hash, ativo) VALUES (:nome, :email, :hash, 1)'
        )->execute([':nome' => $nome, ':email' => $email, ':hash' => password_hash($senha, PASSWORD_DEFAULT)]);
        return (int) $this->pdo->lastInsertId();
    }

    /**
     * Troca a senha do administrador da plataforma (so pelo script). Encerra as sessoes abertas dele
     * em todos os aparelhos (token_versao + 1).
     */
    public function trocarSenhaAdmin(string $email, string $senha): void
    {
        $email = Documentos::email($email);
        if (mb_strlen($senha) < self::SENHA_MIN) {
            throw new ValidacaoException('Senha deve ter pelo menos ' . self::SENHA_MIN . ' caracteres.');
        }
        $stmt = $this->pdo->prepare(
            'UPDATE administradores_plataforma SET senha_hash = :hash, token_versao = token_versao + 1 WHERE email = :email'
        );
        $stmt->execute([':hash' => password_hash($senha, PASSWORD_DEFAULT), ':email' => $email]);
        if ($stmt->rowCount() !== 1) {
            throw new HttpException('Administrador da plataforma não encontrado.', 404);
        }
    }

    /** O e-mail pertence a um administrador da plataforma? (e-mail unico entre as duas tabelas) */
    public static function emailReservado(PDO $pdo, string $email): bool
    {
        if ($email === '') {
            return false;
        }
        $stmt = $pdo->prepare('SELECT COUNT(*) FROM administradores_plataforma WHERE email = :email');
        $stmt->execute([':email' => $email]);
        return (int) $stmt->fetchColumn() > 0;
    }

    /** @param array<string, mixed> $e */
    private function formatar(array $e): array
    {
        $admin = null;
        if ($e['admin_id'] !== null) {
            $a = $this->pdo->prepare('SELECT id, nome, email FROM usuarios WHERE id = :id');
            $a->execute([':id' => $e['admin_id']]);
            $linha = $a->fetch();
            if ($linha) {
                $admin = ['id' => (int) $linha['id'], 'nome' => $linha['nome'], 'email' => $linha['email']];
            }
        }
        return [
            'id' => (int) $e['id'],
            'nome' => $e['nome'],
            'cnpj' => $e['cnpj'],
            'ativo' => (int) $e['ativo'] === 1,
            'criado_em' => $e['criado_em'],
            'administrador' => $admin,
            'totais' => [
                'usuarios_ativos' => (int) $e['usuarios_ativos'],
                'livros_ativos' => (int) $e['livros_ativos'],
                'exemplares_ativos' => (int) $e['exemplares_ativos'],
                'emprestimos_abertos' => (int) $e['emprestimos_abertos'],
            ],
        ];
    }
}
