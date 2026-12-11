-- 010: pedido de emprestimo pelo app (fluxo do app da Ana, 04/12/2026; decisao do Rafael em 06/12/2026).
-- O usuario pede um livro; o pedido fica PENDENTE ate o Operador aprovar (vira emprestimo, com as
-- regras do RF12) ou recusar com motivo. O usuario pode cancelar o proprio pedido pendente.
-- Tabela propria: o pedido ainda nao tem exemplar, entao nao entra em emprestimos.
USE biblioteca_nia;

CREATE TABLE pedidos_emprestimo (
    id INT AUTO_INCREMENT PRIMARY KEY,
    empresa_id INT NOT NULL,
    livro_id INT NOT NULL,
    usuario_id INT NOT NULL,
    status ENUM('PENDENTE', 'APROVADO', 'RECUSADO', 'CANCELADO') NOT NULL DEFAULT 'PENDENTE',
    observacao VARCHAR(255) NULL,
    motivo_recusa VARCHAR(255) NULL,
    data_pedido DATETIME NOT NULL,
    data_decisao DATETIME NULL,
    operador_id INT NULL,
    emprestimo_id INT NULL,
    FOREIGN KEY (empresa_id) REFERENCES empresas(id),
    FOREIGN KEY (livro_id) REFERENCES livros(id),
    FOREIGN KEY (usuario_id) REFERENCES usuarios(id),
    FOREIGN KEY (operador_id) REFERENCES usuarios(id),
    FOREIGN KEY (emprestimo_id) REFERENCES emprestimos(id),
    INDEX idx_pedido_status (empresa_id, status, data_pedido),
    INDEX idx_pedido_usuario (empresa_id, usuario_id, livro_id, status)
) ENGINE=InnoDB;
