-- 013: administrador da plataforma (dono do software). Decisao do Rafael/professor em 10/12/2026.
-- Fica fora das empresas: nao tem empresa_id e nao acessa dados de nenhuma biblioteca.
-- Criado so pelo terminal no servidor (bin/criar-admin-plataforma.php); nao existe rota publica de cadastro.
USE biblioteca_nia;

CREATE TABLE administradores_plataforma (
    id INT AUTO_INCREMENT PRIMARY KEY,
    nome VARCHAR(150) NOT NULL,
    email VARCHAR(150) NOT NULL,
    senha_hash VARCHAR(255) NOT NULL,
    ativo TINYINT(1) NOT NULL DEFAULT 1,
    token_versao INT NOT NULL DEFAULT 1,
    criado_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uk_admin_plataforma_email (email)
) ENGINE=InnoDB;
