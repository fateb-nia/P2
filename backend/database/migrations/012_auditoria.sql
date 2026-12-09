-- 012: auditoria das operacoes (TAP, objetivo 13). Escopo decidido pelo Rafael em 09/12/2026:
-- circulacao, cadastros e permissoes; consulta so por quem tem auditoria.ver (Admin).
-- Tabela so de inclusao: a aplicacao nunca altera nem apaga linhas daqui.
USE biblioteca_nia;

CREATE TABLE auditoria (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    empresa_id INT NOT NULL,
    usuario_id INT NULL,
    acao VARCHAR(50) NOT NULL,
    entidade VARCHAR(30) NOT NULL,
    entidade_id INT NULL,
    detalhes JSON NULL,
    ip VARCHAR(45) NULL,
    criado_em DATETIME NOT NULL,
    FOREIGN KEY (empresa_id) REFERENCES empresas(id),
    FOREIGN KEY (usuario_id) REFERENCES usuarios(id),
    INDEX idx_auditoria_data (empresa_id, criado_em),
    INDEX idx_auditoria_entidade (empresa_id, entidade, entidade_id),
    INDEX idx_auditoria_usuario (empresa_id, usuario_id, criado_em),
    INDEX idx_auditoria_acao (empresa_id, acao, criado_em)
) ENGINE=InnoDB;
