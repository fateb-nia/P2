# Migrations

- `../schema.sql` e a migration 001 (estrutura inicial). Nao editar depois de aplicado.
- Toda alteracao de banco entra aqui como arquivo novo, numerado em sequencia: `002_...sql`, `003_...sql`.
- Aplicar na ordem, uma unica vez em cada maquina (CMD, na raiz do projeto):

```
docker exec -i biblioteca_db mysql -u devuser -pdevpassword biblioteca_nia < backend\database\migrations\002_codigo_empresa.sql
```

| Numero | Arquivo | O que faz |
|---|---|---|
| 001 | schema.sql | 10 tabelas iniciais |
| 002 | 002_codigo_empresa.sql | codigo unico da empresa (login multiempresa) |
| 003 | 003_token_versao.sql | versao do token JWT por usuario (logout/revogacao) |
| 004 | 004_perfil_sistema.sql | perfil Admin de sistema (nao editavel/inativavel) |
| 005 | 005_login_global.sql | login unico no sistema todo (login so com usuario e senha) |
| 006 | 006_contrato_app.sql | contrato do app: email/RA/CPF, sai login, CNPJ unico, perfis padrao |
| 007 | 007_autor_nacionalidade.sql | nacionalidade (opcional) do autor |
| 008 | 008_livros_app.sql | varios autores/categorias por livro, campos do app, capa, ISBN unico, exemplar DANIFICADO + motivo |
| 009 | 009_emprestimos.sql | devolucao em 2 passos, atraso calculado, ressarcimento, operadores, historico de renovacoes |
| 010 | 010_pedidos_emprestimo.sql | pedido de emprestimo pelo app (pendente, aprovado, recusado, cancelado) |
| 011 | 011_reservas.sql | reservas: data e autor do encerramento (RN17), indice por usuario |
| 012 | 012_auditoria.sql | auditoria das operacoes (so inclusao) |
| 013 | 013_plataforma.sql | administrador da plataforma (dono do software, fora das empresas) |
