-- 011: reservas (RF14, RF15) e fila (RN14, RN15, RN16).
-- - Quando e por quem a reserva foi encerrada (cancelamento pela equipe fica registrado, RN17).
-- - Indice para as reservas de cada usuario (a fila por livro ja tem idx_reserva_fila no schema).
USE biblioteca_nia;

ALTER TABLE reservas
    ADD COLUMN data_encerramento DATETIME NULL AFTER data_expiracao_retirada,
    ADD COLUMN encerrada_por_id INT NULL AFTER data_encerramento,
    ADD CONSTRAINT fk_reserva_encerrada_por FOREIGN KEY (encerrada_por_id) REFERENCES usuarios(id),
    ADD INDEX idx_reserva_usuario (empresa_id, usuario_id, status);
