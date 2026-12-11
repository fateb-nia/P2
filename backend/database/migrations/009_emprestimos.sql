-- 009: emprestimo, devolucao em dois passos e renovacao (RF12, RF13, RF18).
-- - Devolucao em dois passos (contrato do app): o usuario solicita, o Operador confirma.
--   A multa conta ate a data da solicitacao, quando existir (decisao de 04/12/2026).
-- - Atraso e calculado pelas datas; o status ATRASADO antigo deixa de ser usado.
-- - Perda/dano na devolucao: motivo e valor a ressarcir (alem do documento; card de escopo).
-- - Renovacoes ficam registradas com data (RF18 item 5).
USE biblioteca_nia;

ALTER TABLE emprestimos
    MODIFY status ENUM('ABERTO', 'AGUARDANDO_CONFIRMACAO', 'DEVOLVIDO', 'ATRASADO', 'PERDIDO', 'DANIFICADO') NOT NULL DEFAULT 'ABERTO',
    ADD COLUMN data_solicitacao_devolucao DATETIME NULL AFTER data_prevista_devolucao,
    ADD COLUMN dias_atraso INT UNSIGNED NOT NULL DEFAULT 0 AFTER renovacoes,
    ADD COLUMN valor_ressarcimento DECIMAL(10,2) NOT NULL DEFAULT 0.00 AFTER multa_paga,
    ADD COLUMN ressarcimento_pago TINYINT(1) NOT NULL DEFAULT 0 AFTER valor_ressarcimento,
    ADD COLUMN motivo_ocorrencia VARCHAR(255) NULL AFTER ressarcimento_pago,
    ADD COLUMN operador_emprestimo_id INT NULL AFTER usuario_id,
    ADD COLUMN operador_devolucao_id INT NULL AFTER operador_emprestimo_id,
    ADD CONSTRAINT fk_emprestimo_operador_emp FOREIGN KEY (operador_emprestimo_id) REFERENCES usuarios(id),
    ADD CONSTRAINT fk_emprestimo_operador_dev FOREIGN KEY (operador_devolucao_id) REFERENCES usuarios(id),
    ADD INDEX idx_emprestimo_exemplar (empresa_id, exemplar_id, status);

UPDATE emprestimos SET status = 'ABERTO' WHERE status = 'ATRASADO' AND data_real_devolucao IS NULL;
UPDATE emprestimos SET status = 'DEVOLVIDO' WHERE status = 'ATRASADO' AND data_real_devolucao IS NOT NULL;

CREATE TABLE emprestimo_renovacoes (
    id INT AUTO_INCREMENT PRIMARY KEY,
    empresa_id INT NOT NULL,
    emprestimo_id INT NOT NULL,
    usuario_id INT NOT NULL,
    data_renovacao DATETIME NOT NULL,
    data_prevista_anterior DATETIME NOT NULL,
    data_prevista_nova DATETIME NOT NULL,
    FOREIGN KEY (empresa_id) REFERENCES empresas(id),
    FOREIGN KEY (emprestimo_id) REFERENCES emprestimos(id),
    FOREIGN KEY (usuario_id) REFERENCES usuarios(id),
    INDEX idx_renovacao_emprestimo (empresa_id, emprestimo_id)
) ENGINE=InnoDB;
