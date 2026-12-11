<?php

declare(strict_types=1);

namespace App\Services;

use App\Auth\Permissoes;
use App\Core\ConflitoException;
use App\Core\Documentos;
use App\Core\ValidacaoException;
use PDO;
use PDOException;
use Throwable;

/**
 * RF01 - Autocadastro de empresa + primeiro admin (contrato do app, 04/12/2026; RN02).
 * Numa unica transacao: empresa ativa, os 4 perfis padrao e o admin com senha em hash.
 */
final class EmpresaService
{
    public const SENHA_MIN = 6; // Combinado com o app (validators.dart). Documento nao define.

    public function __construct(private PDO $pdo)
    {
    }

    /** @return array{empresa_id: int, usuario_id: int} */
    public function criar(array $empresa, array $admin): array
    {
        $nome = trim((string) ($empresa['nome'] ?? ''));
        $cnpj = Documentos::somenteDigitos($empresa['cnpj'] ?? null);
        $adminNome = trim((string) ($admin['nome'] ?? ''));
        $email = Documentos::email($admin['email'] ?? null);
        $ra = trim((string) ($admin['ra'] ?? ''));
        $cpf = Documentos::somenteDigitos($admin['cpf'] ?? null);
        $senha = (string) ($admin['senha'] ?? '');

        $erros = [];
        if ($nome === '' || mb_strlen($nome) > 150) {
            $erros[] = 'nome da empresa é obrigatório (até 150 caracteres)';
        }
        if ($cnpj !== '' && !Documentos::cnpjValido($cnpj)) {
            $erros[] = 'CNPJ deve ter 14 dígitos';
        }
        if ($adminNome === '' || mb_strlen($adminNome) > 150) {
            $erros[] = 'nome do administrador é obrigatório (até 150 caracteres)';
        }
        if (!Documentos::emailValido($email)) {
            $erros[] = 'e-mail do administrador é obrigatório e precisa ser válido';
        }
        if (mb_strlen($ra) > 50) {
            $erros[] = 'RA com até 50 caracteres';
        }
        if ($cpf !== '' && !Documentos::cpfValido($cpf)) {
            $erros[] = 'CPF deve ter 11 dígitos';
        }
        if (mb_strlen($senha) < self::SENHA_MIN) {
            $erros[] = 'senha deve ter pelo menos ' . self::SENHA_MIN . ' caracteres';
        }
        if ($erros !== []) {
            throw new ValidacaoException(ucfirst(implode('; ', $erros)) . '.');
        }
        if (PlataformaService::emailReservado($this->pdo, $email)) {
            throw new ConflitoException('Este e-mail já está em uso. Use outro e-mail para o administrador.');
        }

        $this->pdo->beginTransaction();
        try {
            $stmt = $this->pdo->prepare('INSERT INTO empresas (nome, cnpj, ativo) VALUES (:nome, :cnpj, 1)');
            $stmt->execute([':nome' => $nome, ':cnpj' => $cnpj !== '' ? $cnpj : null]);
            $empresaId = (int) $this->pdo->lastInsertId();

            $stmtPerfil = $this->pdo->prepare(
                'INSERT INTO perfis (empresa_id, nome, permissoes, sistema, ativo)
                 VALUES (:empresa, :nome, :permissoes, :sistema, 1)'
            );
            $adminPerfilId = 0;
            foreach (Permissoes::perfisPadrao() as $perfilNome => $permissoes) {
                $sistema = $perfilNome === 'Admin';
                $stmtPerfil->execute([
                    ':empresa' => $empresaId,
                    ':nome' => $perfilNome,
                    ':permissoes' => json_encode($permissoes),
                    ':sistema' => $sistema ? 1 : 0,
                ]);
                if ($sistema) {
                    $adminPerfilId = (int) $this->pdo->lastInsertId();
                }
            }

            $stmt = $this->pdo->prepare(
                'INSERT INTO usuarios (empresa_id, perfil_id, nome, email, ra, cpf, senha_hash, acesso_sistema, ativo)
                 VALUES (:empresa, :perfil, :nome, :email, :ra, :cpf, :senha_hash, 1, 1)'
            );
            $stmt->execute([
                ':empresa' => $empresaId,
                ':perfil' => $adminPerfilId,
                ':nome' => $adminNome,
                ':email' => $email,
                ':ra' => $ra !== '' ? $ra : null,
                ':cpf' => $cpf !== '' ? $cpf : null,
                ':senha_hash' => password_hash($senha, PASSWORD_DEFAULT),
            ]);
            $usuarioId = (int) $this->pdo->lastInsertId();

            (new Auditoria($this->pdo))->registrarComo($empresaId, $usuarioId, 'empresa.criar', 'empresa', $empresaId, [
                'nome' => $nome, 'cnpj' => $cnpj !== '' ? $cnpj : null, 'admin_id' => $usuarioId, 'admin_email' => $email,
            ]);
            $this->pdo->commit();
        } catch (PDOException $e) {
            $this->pdo->rollBack();
            if (($e->errorInfo[1] ?? null) === 1062) {
                if (str_contains($e->getMessage(), 'uk_empresa_cnpj')) {
                    throw new ConflitoException('Já existe uma empresa cadastrada com este CNPJ.');
                }
                if (str_contains($e->getMessage(), 'uk_usuario_email')) {
                    throw new ConflitoException('Este e-mail já está em uso. Use outro e-mail para o administrador.');
                }
            }
            throw $e;
        } catch (Throwable $e) {
            $this->pdo->rollBack();
            throw $e;
        }

        return ['empresa_id' => $empresaId, 'usuario_id' => $usuarioId];
    }
}
