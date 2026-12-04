# Contrato da API — v1

Versão combinada com o app em 04/12/2026 (base: "Contrato da API REST — Projeto Biblioteca NIA", com as correções de segurança abaixo).

Base: `http://localhost:8080` (no emulador Android: `http://10.0.2.2:8080`)

## Convenções

- JSON UTF-8 (`Content-Type: application/json`).
- **Sucesso:** `{"sucesso": true, ...}`. Listas vêm em `dados`; um registro vem com o nome dele (`usuario`, `perfil`).
- **Erro:** `{"sucesso": false, "mensagem": "..."}`. A mensagem pode ser mostrada ao usuário.

### Autenticação (correção 1 — obrigatória)
- O login devolve um `token`. Em **toda** rota que não for pública, o app envia:
  `Authorization: Bearer <token>`
- A empresa vem **sempre do token**. Qualquer `empresa_id` enviado pelo app é **ignorado** (garante RNF01: ninguém mexe em outra empresa trocando um número).
- Qualquer `401` em rota protegida = sessão inválida/expirada → voltar para o login. A sessão cai na hora se o usuário ou a empresa forem inativados, se a senha for trocada ou após logout.
- Rotas públicas: `GET /`, `POST /api/v1/empresas`, `POST /api/v1/login`.

| Status | Significado |
|---|---|
| 200 / 201 | OK / criado |
| 204 | OK, sem conteúdo |
| 400 | Campo obrigatório vazio, dado inválido ou JSON malformado |
| 401 | Credenciais inválidas, sem token ou sessão expirada |
| 403 | Bloqueado (inativo, sem acesso, sem permissão) |
| 404 | Rota ou registro não encontrado (inclusive de outra empresa) |
| 405 | Método não permitido na rota |
| 409 | Conflito (duplicado, ambíguo, estado não permite) |
| 500 | Erro interno (detalhes só no log do servidor) |

---

## 1. Acesso e autocadastro (EV1)

### GET /
```json
{"status": "ok", "mensagem": "API Biblioteca NIA rodando!"}
```
(`GET /api/v1/health` também testa o banco.)

### POST /api/v1/empresas — autocadastro (RF01) · pública
Cria numa transação: empresa ativa, os 4 perfis padrão e o admin (senha em hash).
```json
{
  "empresa": {"nome": "Instituição FATEB", "cnpj": "12345678000199"},
  "admin": {"nome": "Ana Beatriz", "email": "ana@fateb.br", "ra": "2026001", "cpf": "11122233344", "senha": "******"}
}
```
- Obrigatórios: `empresa.nome`, `admin.nome`, `admin.email`, `admin.senha` (mín. 6).
- `cnpj` opcional; aceita com ou sem pontuação (guardado só com dígitos, 14). Se informado, único.
- `ra` e `cpf` opcionais. `email` é único no sistema todo.

**201**
```json
{"sucesso": true, "mensagem": "Empresa e Administrador cadastrados com sucesso!", "empresa_id": 1}
```
**409** `Já existe uma empresa cadastrada com este CNPJ.` · `Este e-mail já está em uso. ...`
**400** lista de campos inválidos.

### POST /api/v1/login — multi-identificador (RF02) · pública
```json
{"identificador": "ana@fateb.br", "senha": "******"}
```
`identificador` = e-mail, RA ou CPF (com ou sem pontuação).

**Correção 2 — ambiguidade:** e-mail é único e sempre funciona. RA só é único dentro da empresa e CPF pode repetir (inclusive ex-aluno com novo RA); se o RA/CPF e a senha baterem com mais de um cadastro válido, a API responde **409** pedindo o e-mail.

**200**
```json
{
  "sucesso": true,
  "token": "eyJ0eXAiOiJKV1Qi...",
  "expira_em": "2026-12-05T13:50:12Z",
  "usuario": {
    "id": 1, "nome": "Ana Beatriz", "identificador": "ana@fateb.br",
    "perfil": "Admin", "permissoes": ["*"],
    "empresa_id": 1, "empresa": "Instituição FATEB"
  }
}
```
- `expira_em` em UTC; validade padrão 24 h.
- `empresa_id` é só informativo (a API nunca o aceita de volta).

| Status | Mensagem |
|---|---|
| 400 | `Informe o e-mail, RA ou CPF e a senha.` |
| 401 | `Credenciais inválidas.` (qualquer dado errado; usuário de balcão também) |
| 403 | `Empresa inativa. ...` · `Usuário inativo. ...` · `Usuário sem acesso ao sistema. ...` (só com a senha certa) |
| 409 | `Este RA/CPF está ligado a mais de um cadastro. Entre com o seu e-mail.` |

### GET /api/v1/auth/me
Valida a sessão salva ao abrir o app.
```json
{"sucesso": true, "usuario": {"id": 1, "nome": "Ana Beatriz", "perfil": "Admin", "permissoes": ["*"], "empresa_id": 1}}
```

### POST /api/v1/auth/logout
**204**. Encerra as sessões do usuário em todos os aparelhos.

---

## 2. Perfis e permissões (RF03)

### Correção 3 — telas por permissão, não por nome
Toda empresa nasce com 4 perfis padrão. Admin é fixo; os outros três podem ser editados pela empresa (inclusive renomeados), por isso **o app deve decidir o que mostrar pela lista `permissoes`**, não pelo nome do perfil.

| Perfil padrão | Permissões |
|---|---|
| Admin | `*` (todas; não editável, não inativável) |
| Gestor (secretaria) | `perfis.gerenciar`, `usuarios.gerenciar`, `acervo.gerenciar`, `emprestimos.operar`, `reservas.gerenciar`, `historico.empresa` |
| Operador (bibliotecário) | `usuarios.gerenciar`, `acervo.gerenciar`, `emprestimos.operar`, `reservas.gerenciar`, `historico.empresa` |
| Usuario (aluno/professor) | nenhuma |

| Permissão | Libera no app |
|---|---|
| `*` | tudo |
| `perfis.gerenciar` | tela de perfis |
| `usuarios.gerenciar` | tela de usuários |
| `acervo.gerenciar` | cadastros do acervo (livros, autores, editoras, categorias, tombos) |
| `emprestimos.operar` | balcão: emprestar, confirmar devolução, renovar |
| `reservas.gerenciar` | cancelar reserva de qualquer usuário |
| `historico.empresa` | histórico de toda a empresa |

Sem permissão própria (qualquer logado): catálogo, reservar, cancelar as próprias reservas, ver o próprio histórico.

**Hierarquia (anti-escalada):** ninguém concede, atribui ou altera algo com permissões que o próprio perfil não tem → **403**. Na prática: Gestor não mexe em Admin; Operador não mexe em Gestor nem em Admin.

Objeto perfil:
```json
{"id": 2, "nome": "Gestor", "permissoes": ["..."], "sistema": false, "ativo": true, "usuarios_ativos": 2}
```

| Rota | Permissão | Resposta |
|---|---|---|
| `GET /api/v1/permissoes` | `perfis.gerenciar` | `{"sucesso": true, "dados": [{"codigo", "descricao"}]}` |
| `GET /api/v1/perfis?ativo=1` | `perfis.gerenciar` ou `usuarios.gerenciar` | `{"sucesso": true, "dados": [perfil]}` |
| `GET /api/v1/perfis/{id}` | idem | `{"sucesso": true, "perfil": {...}}` |
| `POST /api/v1/perfis` `{"nome", "permissoes": []}` | `perfis.gerenciar` | 201 `{"sucesso": true, "perfil": {...}}` |
| `PUT /api/v1/perfis/{id}` (mesmo corpo) | `perfis.gerenciar` | 200 |
| `PATCH /api/v1/perfis/{id}/status` `{"ativo": false}` | `perfis.gerenciar` | 200 · 409 se houver usuários ativos (RN04) |

---

## 3. Usuários (RF04, EV2)

Todas exigem `usuarios.gerenciar`. Usuário de outra empresa → **404**.

Objeto usuário (formato plano, `perfil` = nome):
```json
{
  "id": 5, "nome": "Carlos Silva", "email": "carlos@aluno.br", "ra": "2026999", "cpf": "99988877766",
  "perfil": "Usuario", "perfil_id": 4, "permissoes": [],
  "acesso_sistema": true, "ativo": true, "criado_em": "2026-12-04 13:50:13"
}
```
A senha nunca é devolvida.

### POST /api/v1/usuarios
```json
{"nome": "Carlos Silva", "cpf": "99988877766", "ra": "2026999", "email": "carlos@aluno.br",
 "perfil": "Usuario", "acesso_sistema": true, "senha": "******"}
```
- `empresa_id` **não é enviado** (se vier, é ignorado).
- `perfil`: nome do perfil (ou `perfil_id`). Precisa estar ativo (RN05).
- Com `acesso_sistema: true` (padrão): `email` e `senha` (mín. 6) obrigatórios.
- Com `acesso_sistema: false` (balcão, RN22): não faz login; `senha` é ignorada.
- `ra`: único dentro da empresa (RN19). `cpf`: 11 dígitos, pode repetir (ex-aluno com novo RA). `email`: único no sistema todo.

**201** `{"sucesso": true, "usuario": {...}}`
**409** `Este e-mail já está em uso.` · `Já existe um usuário com este RA nesta empresa.`
**400** campos inválidos · **403** perfil acima do seu.

### GET /api/v1/usuarios
Filtros: `?ativo=1|0`, `?perfil=Operador`, `?busca=texto` (nome, e-mail, RA ou CPF). `{"sucesso": true, "dados": [...]}`

### GET /api/v1/usuarios/{id}
`{"sucesso": true, "usuario": {...}}`

### PUT /api/v1/usuarios/{id}
Mesmo corpo do POST. **Substitui todos os campos** (campo omitido = apagado).
- `senha` opcional na edição; se vier, troca e encerra as sessões do usuário.
- Ninguém troca o próprio perfil nem remove o próprio acesso → 409.

### PATCH /api/v1/usuarios/{id}/status
`{"ativo": false}` — inativa ou reativa (nunca exclui). Ninguém se inativa → 409.

---

## 4. Categorias, editoras e autores (RF05, RF06, RF07, RF10)

As três seguem as mesmas regras e rotas. Troque `{tipo}` por `categorias`, `editoras` ou `autores`.

- **Ler** (listar e buscar): qualquer usuário logado, porque o catálogo usa as listas como filtro.
- **Criar, editar e inativar**: exige `acervo.gerenciar` (Admin, Gestor, Operador).
- `nome` obrigatório, sem repetição na empresa. Maiúsculas e minúsculas não contam, e espaços extras são removidos. Tamanho máximo: categoria 100, editora 120, autor 150.
- Autor tem também `nacionalidade` (opcional, até 80).
- Nunca exclui: inativa. Inativo **não deve aparecer** para novos livros (use `?ativo=1` nas telas de cadastro de livro), mas continua nos livros antigos (RN05).
- Registro de outra empresa → **404**.

Objetos:
```json
{"id": 1, "nome": "Tecnologia", "ativo": true}
{"id": 1, "nome": "Robert C. Martin", "nacionalidade": "Estados Unidos", "ativo": true}
```

| Rota | Resposta |
|---|---|
| `GET /api/v1/{tipo}?ativo=1&busca=texto` | `{"sucesso": true, "dados": [...]}`, ordenado por nome |
| `GET /api/v1/{tipo}/{id}` | `{"sucesso": true, "categoria" \| "editora" \| "autor": {...}}` |
| `POST /api/v1/{tipo}` `{"nome": "...", "nacionalidade": "..."}` | 201 com o registro |
| `PUT /api/v1/{tipo}/{id}` (mesmo corpo) | 200 com o registro |
| `PATCH /api/v1/{tipo}/{id}/status` `{"ativo": false}` | 200 com o registro |

Erros: **409** `Já existe um registro com o nome "...".` (mesma mensagem que o app já usa) · **400** nome vazio ou longo demais · **403** sem `acervo.gerenciar` · **404**.

---

## Ainda não implementado

- Livros, exemplares e consulta do catálogo (RF08–RF11, RF17), empréstimos e devolução com confirmação (RF12, RF13, RF17, RF18), reservas e histórico (RF14–RF16).

## Histórico do contrato

| Data | Mudança |
|---|---|
| 2026-11-17 | health, auth, perfis, usuários (versão inicial do backend) |
| 2026-12-04 | **Contrato do app adotado**: respostas `sucesso`/`mensagem`; `GET /`; autocadastro público; login por e-mail/RA/CPF em `/api/v1/login`; 4 perfis padrão; usuário com e-mail, RA e CPF. Correções: token obrigatório, `empresa_id` só pelo token, ambiguidade de RA/CPF, telas por permissão |
| 2026-12-04 | categorias, editoras e autores (RF05–RF07); autor com `nacionalidade` |
