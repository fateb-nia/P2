CREATE DATABASE IF NOT EXISTS biblioteca_nia CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE biblioteca_nia;

-- 1. Empresas (RF01, RNF01)
CREATE TABLE empresas (
    id INT AUTO_INCREMENT PRIMARY KEY,
    nome VARCHAR(150) NOT NULL,
    cnpj VARCHAR(18) NULL,
    ativo TINYINT(1) NOT NULL DEFAULT 1,
    criado_em TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- 2. Perfis de Acesso (RF03, RN03)
CREATE TABLE perfis (
    id INT AUTO_INCREMENT PRIMARY KEY,
    empresa_id INT NOT NULL,
    nome VARCHAR(80) NOT NULL,
    permissoes JSON NOT NULL,
    ativo TINYINT(1) NOT NULL DEFAULT 1,
    criado_em TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (empresa_id) REFERENCES empresas(id),
    UNIQUE KEY uk_perfil_empresa (empresa_id, nome)
) ENGINE=InnoDB;

-- 3. Usuários (RF02, RF04, RN02, RN19, RN22)
CREATE TABLE usuarios (
    id INT AUTO_INCREMENT PRIMARY KEY,
    empresa_id INT NOT NULL,
    perfil_id INT NOT NULL,
    nome VARCHAR(150) NOT NULL,
    matricula VARCHAR(50) NULL,
    login VARCHAR(80) NULL,
    senha_hash VARCHAR(255) NULL,
    acesso_sistema TINYINT(1) NOT NULL DEFAULT 1,
    ativo TINYINT(1) NOT NULL DEFAULT 1,
    criado_em TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (empresa_id) REFERENCES empresas(id),
    FOREIGN KEY (perfil_id) REFERENCES perfis(id),
    UNIQUE KEY uk_login_empresa (empresa_id, login),
    UNIQUE KEY uk_matricula_empresa (empresa_id, matricula)
) ENGINE=InnoDB;

-- 4. Categorias (RF05)
CREATE TABLE categorias (
    id INT AUTO_INCREMENT PRIMARY KEY,
    empresa_id INT NOT NULL,
    nome VARCHAR(100) NOT NULL,
    ativo TINYINT(1) NOT NULL DEFAULT 1,
    FOREIGN KEY (empresa_id) REFERENCES empresas(id),
    UNIQUE KEY uk_categoria_empresa (empresa_id, nome)
) ENGINE=InnoDB;

-- 5. Editoras (RF06)
CREATE TABLE editoras (
    id INT AUTO_INCREMENT PRIMARY KEY,
    empresa_id INT NOT NULL,
    nome VARCHAR(120) NOT NULL,
    ativo TINYINT(1) NOT NULL DEFAULT 1,
    FOREIGN KEY (empresa_id) REFERENCES empresas(id),
    UNIQUE KEY uk_editora_empresa (empresa_id, nome)
) ENGINE=InnoDB;

-- 6. Autores (RF07)
CREATE TABLE autores (
    id INT AUTO_INCREMENT PRIMARY KEY,
    empresa_id INT NOT NULL,
    nome VARCHAR(150) NOT NULL,
    ativo TINYINT(1) NOT NULL DEFAULT 1,
    FOREIGN KEY (empresa_id) REFERENCES empresas(id),
    UNIQUE KEY uk_autor_empresa (empresa_id, nome)
) ENGINE=InnoDB;

-- 7. Livros (RF08, RN06)
CREATE TABLE livros (
    id INT AUTO_INCREMENT PRIMARY KEY,
    empresa_id INT NOT NULL,
    categoria_id INT NOT NULL,
    editora_id INT NOT NULL,
    autor_id INT NOT NULL,
    titulo VARCHAR(200) NOT NULL,
    isbn VARCHAR(20) NULL,
    ano_publicacao SMALLINT NULL,
    ativo TINYINT(1) NOT NULL DEFAULT 1,
    criado_em TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (empresa_id) REFERENCES empresas(id),
    FOREIGN KEY (categoria_id) REFERENCES categorias(id),
    FOREIGN KEY (editora_id) REFERENCES editoras(id),
    FOREIGN KEY (autor_id) REFERENCES autores(id),
    INDEX idx_livro_busca (empresa_id, titulo)
) ENGINE=InnoDB;

-- 8. Exemplares (RF09, RF17, RN19)
CREATE TABLE exemplares (
    id INT AUTO_INCREMENT PRIMARY KEY,
    empresa_id INT NOT NULL,
    livro_id INT NOT NULL,
    codigo_barras VARCHAR(50) NOT NULL,
    tombo VARCHAR(50) NOT NULL,
    status ENUM('DISPONIVEL', 'EMPRESTADO', 'RESERVADO', 'PERDIDO', 'MANUTENCAO') NOT NULL DEFAULT 'DISPONIVEL',
    ativo TINYINT(1) NOT NULL DEFAULT 1,
    criado_em TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (empresa_id) REFERENCES empresas(id),
    FOREIGN KEY (livro_id) REFERENCES livros(id),
    UNIQUE KEY uk_barras_empresa (empresa_id, codigo_barras),
    UNIQUE KEY uk_tombo_empresa (empresa_id, tombo)
) ENGINE=InnoDB;

-- 9. Empréstimos e Devoluções (RF12, RF13, RF18, RN10-RN13, RN21)
CREATE TABLE emprestimos (
    id INT AUTO_INCREMENT PRIMARY KEY,
    empresa_id INT NOT NULL,
    exemplar_id INT NOT NULL,
    usuario_id INT NOT NULL,
    data_emprestimo DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    data_prevista_devolucao DATETIME NOT NULL,
    data_real_devolucao DATETIME NULL,
    renovacoes TINYINT UNSIGNED NOT NULL DEFAULT 0,
    multa_calculada DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    multa_paga TINYINT(1) NOT NULL DEFAULT 0,
    status ENUM('ABERTO', 'DEVOLVIDO', 'ATRASADO', 'PERDIDO', 'DANIFICADO') NOT NULL DEFAULT 'ABERTO',
    FOREIGN KEY (empresa_id) REFERENCES empresas(id),
    FOREIGN KEY (exemplar_id) REFERENCES exemplares(id),
    FOREIGN KEY (usuario_id) REFERENCES usuarios(id),
    INDEX idx_emprestimo_ativo (empresa_id, usuario_id, status)
) ENGINE=InnoDB;

-- 10. Fila de Reservas (RF14, RF15, RN14-RN17)
CREATE TABLE reservas (
    id INT AUTO_INCREMENT PRIMARY KEY,
    empresa_id INT NOT NULL,
    livro_id INT NOT NULL,
    usuario_id INT NOT NULL,
    exemplar_alocado_id INT NULL,
    data_reserva DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    data_expiracao_retirada DATETIME NULL,
    status ENUM('AGUARDANDO', 'DISPONIVEL_RETIRADA', 'CONCLUIDA', 'CANCELADA', 'EXPIRADA') NOT NULL DEFAULT 'AGUARDANDO',
    FOREIGN KEY (empresa_id) REFERENCES empresas(id),
    FOREIGN KEY (livro_id) REFERENCES livros(id),
    FOREIGN KEY (usuario_id) REFERENCES usuarios(id),
    FOREIGN KEY (exemplar_alocado_id) REFERENCES exemplares(id),
    INDEX idx_reserva_fila (empresa_id, livro_id, status, data_reserva)
) ENGINE=InnoDB;