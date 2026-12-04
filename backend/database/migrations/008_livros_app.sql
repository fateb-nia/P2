-- 008: livros e exemplares no formato do app (decisao de 04/12/2026).
-- - Varios autores e varias categorias por livro (tabelas de ligacao). O documento trata
--   "mais de um autor" como Won't: pendente de confirmacao do professor (card de escopo no Trello).
-- - Livro ganha nacionalidade, localizacao, sinopse e capa (arquivo guardado em backend/storage/capas).
-- - ISBN unico dentro da empresa (quando informado).
-- - Exemplar: status DANIFICADO, motivo (Perdido/Danificado) e codigo de barras opcional
--   (RF09 exige; opcional ate o professor responder).
USE biblioteca_nia;

CREATE TABLE livro_autores (
    empresa_id INT NOT NULL,
    livro_id INT NOT NULL,
    autor_id INT NOT NULL,
    ordem TINYINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (livro_id, autor_id),
    FOREIGN KEY (empresa_id) REFERENCES empresas(id),
    FOREIGN KEY (livro_id) REFERENCES livros(id),
    FOREIGN KEY (autor_id) REFERENCES autores(id),
    INDEX idx_livro_autores_autor (empresa_id, autor_id)
) ENGINE=InnoDB;

CREATE TABLE livro_categorias (
    empresa_id INT NOT NULL,
    livro_id INT NOT NULL,
    categoria_id INT NOT NULL,
    ordem TINYINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (livro_id, categoria_id),
    FOREIGN KEY (empresa_id) REFERENCES empresas(id),
    FOREIGN KEY (livro_id) REFERENCES livros(id),
    FOREIGN KEY (categoria_id) REFERENCES categorias(id),
    INDEX idx_livro_categorias_categoria (empresa_id, categoria_id)
) ENGINE=InnoDB;

-- Copia os vinculos que ja existirem (1 autor e 1 categoria por livro) para as novas tabelas.
INSERT INTO livro_autores (empresa_id, livro_id, autor_id) SELECT empresa_id, id, autor_id FROM livros;
INSERT INTO livro_categorias (empresa_id, livro_id, categoria_id) SELECT empresa_id, id, categoria_id FROM livros;

-- Remove as colunas antigas (o nome da chave estrangeira e gerado pelo banco, por isso a busca).
SET @fk := (SELECT CONSTRAINT_NAME FROM information_schema.KEY_COLUMN_USAGE
             WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'livros' AND COLUMN_NAME = 'autor_id'
               AND REFERENCED_TABLE_NAME IS NOT NULL LIMIT 1);
SET @sql := CONCAT('ALTER TABLE livros DROP FOREIGN KEY ', @fk);
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

SET @fk := (SELECT CONSTRAINT_NAME FROM information_schema.KEY_COLUMN_USAGE
             WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'livros' AND COLUMN_NAME = 'categoria_id'
               AND REFERENCED_TABLE_NAME IS NOT NULL LIMIT 1);
SET @sql := CONCAT('ALTER TABLE livros DROP FOREIGN KEY ', @fk);
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

ALTER TABLE livros
    DROP COLUMN autor_id,
    DROP COLUMN categoria_id,
    ADD COLUMN nacionalidade VARCHAR(80) NULL AFTER ano_publicacao,
    ADD COLUMN localizacao VARCHAR(150) NULL AFTER nacionalidade,
    ADD COLUMN sinopse TEXT NULL AFTER localizacao,
    ADD COLUMN capa_arquivo VARCHAR(120) NULL AFTER sinopse,
    ADD UNIQUE KEY uk_isbn_empresa (empresa_id, isbn);

ALTER TABLE exemplares
    MODIFY codigo_barras VARCHAR(50) NULL,
    MODIFY status ENUM('DISPONIVEL', 'EMPRESTADO', 'RESERVADO', 'PERDIDO', 'MANUTENCAO', 'DANIFICADO') NOT NULL DEFAULT 'DISPONIVEL',
    ADD COLUMN motivo VARCHAR(255) NULL AFTER status;
