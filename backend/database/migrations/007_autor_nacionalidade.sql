-- 007: campo opcional de nacionalidade do autor (usado pelo app, tela de cadastros auxiliares).
USE biblioteca_nia;

ALTER TABLE autores
    ADD COLUMN nacionalidade VARCHAR(80) NULL AFTER nome;
