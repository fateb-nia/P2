# Contrato da API — v1

Versão combinada com o app em 04/12/2026 (base: "Contrato da API REST — Projeto Biblioteca NIA", com as correções de segurança abaixo).

Base: `http://localhost:8080` (no emulador Android: `http://10.0.2.2:8080`)

## Convenções

- JSON UTF-8 (`Content-Type: application/json`).
- **Sucesso:** `{"sucesso": true, ...}`. Listas vêm em `dados`; um registro vem com o nome dele (`usuario`, `perfil`).
- **Erro:** `{"sucesso": false, "mensagem": "..."}`. A mensagem pode ser mostrada ao usuário.

### Paginação (opcional)
Vale para as listas de usuários, categorias, editoras, autores, livros, empréstimos, pedidos, reservas e empresas (painel).
- **Sem** `?pagina=` nem `?por_pagina=`: a lista vem inteira, como sempre (livros e empréstimos têm limite de segurança de 500).
- **Com** `?pagina=1&por_pagina=50` (padrão 50, máximo 200): vem só aquela página, na mesma ordem, e a resposta ganha:
```json
"paginacao": {"pagina": 1, "por_pagina": 50, "total": 132, "total_paginas": 3}
```
- Página além do fim → `dados: []`. `pagina` menor que 1, `por_pagina` fora de 1–200 ou valor não numérico → **400**.
- A auditoria tem paginação própria (seção 9).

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
    "empresa_id": 1, "empresa": "Instituição FATEB", "plataforma": false
  }
}
```
- `expira_em` em UTC; validade padrão 24 h.
- `empresa_id` é só informativo (a API nunca o aceita de volta).
- `plataforma: true` = é o **administrador da plataforma** (seção 10): `empresa_id` e `empresa` vêm `null`, `permissoes` é `["plataforma.admin"]`. O app deve abrir o painel da plataforma em vez das telas da biblioteca.

| Status | Mensagem |
|---|---|
| 400 | `Informe o e-mail, RA ou CPF e a senha.` |
| 401 | `Credenciais inválidas.` (qualquer dado errado; usuário de balcão também) |
| 403 | `Empresa inativa. ...` · `Usuário inativo. ...` · `Usuário sem acesso ao sistema. ...` · `Acesso de administrador da plataforma desativado.` (só com a senha certa) |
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
| `auditoria.ver` | consultar a auditoria (nenhum perfil padrão tem, só o Admin por ter `*`; a empresa pode dar a outro perfil) |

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

## 5. Livros, exemplares e capa (RF08, RF09, RF10, RF11, RF17)

**Ler** (catálogo): qualquer usuário logado. Quem não tem `acervo.gerenciar` só vê livros e exemplares **ativos**.
**Criar, editar, inativar, mudar status e enviar capa**: exige `acervo.gerenciar`.

> Escopo em validação com o professor (card "Escopo" no Trello): **vários autores e categorias por livro** (o documento original deixava fora do MVP) e **código de barras opcional** no exemplar (o RF09 exige).

### Objeto livro
```json
{
  "id": 1, "titulo": "Código Limpo",
  "autores": ["Robert C. Martin", "Martin Fowler"], "autor_ids": [1, 2],
  "categorias": ["Tecnologia", "Engenharia de Software"], "categoria_ids": [1, 2],
  "editora": "Alta Books", "editora_id": 1,
  "isbn": "9788576082675", "ano": "2009", "nacionalidade": "Estados Unidos",
  "localizacao": "Corredor 2, Coluna 3", "sinopse": "...",
  "capa_url": "/api/v1/livros/1/capa",
  "ativo": true, "exemplares_total": 3, "exemplares_disponiveis": 2,
  "exemplares": [
    {"id": 1, "livro_id": 1, "tombo": "PAT-001-1", "codigo_barras": null, "status": "Disponivel", "motivo": null, "ativo": true}
  ]
}
```
- `exemplares_total` e `exemplares_disponiveis` contam só exemplares ativos (RF11 item 2).
- `status` do exemplar: `Disponivel`, `Emprestado`, `Reservado`, `Manutencao`, `Danificado`, `Perdido`.
- `capa_url` é `null` quando não há capa.

### GET /api/v1/livros
Filtros: `?busca=texto` (título, ISBN, nome de autor ou de categoria — RF11), `?autor_id=1`, `?categoria_id=2`, `?ativo=1|0` (só para quem gerencia o acervo). `{"sucesso": true, "dados": [livro]}`, ordenado por título.

### GET /api/v1/livros/{id}
`{"sucesso": true, "livro": {...}}` · **404** `Livro não encontrado.` (inclusive livro inativo para quem não gerencia).

### POST /api/v1/livros (RF08)
```json
{
  "titulo": "Código Limpo",
  "autores": ["Robert C. Martin", "Martin Fowler"],
  "categorias": ["Tecnologia", "Engenharia de Software"],
  "editora": "Alta Books",
  "isbn": "978-85-7608-267-5", "ano": "2009",
  "nacionalidade": "Estados Unidos", "localizacao": "Corredor 2", "sinopse": "...",
  "tombo_inicial": "PAT-001", "quantidade_exemplares": 3
}
```
- `autores`, `categorias`: lista de **nomes** (como o app envia) ou de **ids**. Pelo menos um de cada.
- `editora`: nome, ou `editora_id`.
- Autor, categoria e editora precisam existir e estar **ativos** (RN06, RN05).
- `isbn` opcional; pontuação é removida; 10 ou 13 dígitos; não repete na empresa.
- `ano` opcional (até 4 dígitos). `nacionalidade` (80), `localizacao` (150), `sinopse` (5000) opcionais.
- Exemplares junto (opcional): `tombo_inicial` + `quantidade_exemplares` (1 a 50). Um exemplar usa o tombo como está; vários viram `PAT-001-1`, `PAT-001-2`… Tombo é salvo em maiúsculas. Se um tombo já existir, nada é gravado.

**201** `{"sucesso": true, "livro": {...}}` · **400** lista de problemas · **409** `Já existe um livro cadastrado com o ISBN "..." nesta instituição.` ou `O código de tombo "..." já está em uso no acervo.`

### PUT /api/v1/livros/{id}
Mesmo corpo, sem os campos de exemplar. Substitui tudo, inclusive a lista de autores e categorias. Autor, categoria ou editora **já ligados** ao livro podem continuar mesmo se inativados depois (RF10 item 2).

### PATCH /api/v1/livros/{id}/status
`{"ativo": false}` · **409** `Este livro tem N empréstimo(s) em aberto e não pode ser inativado. Registre a devolução antes.` (RN07)

### POST /api/v1/livros/{id}/exemplares (RF09)
`{"tombo": "DC-01", "codigo_barras": "789000001"}` — nasce `Disponivel`. Tombo e código de barras únicos na empresa (RN19). Livro inativo não recebe exemplar (409).
**201** `{"sucesso": true, "exemplar": {...}}`

### PUT /api/v1/exemplares/{id}
`{"tombo": "...", "codigo_barras": "..."}` — edita os dois.

### PATCH /api/v1/exemplares/{id}/status (RF17)
```json
{"status": "Danificado", "motivo": "Capa rasgada"}
```
- Aceita `Disponivel`, `Manutencao` (com ou sem acento), `Perdido`, `Danificado`. `Perdido` e `Danificado` exigem `motivo`.
- `Emprestado` e `Reservado` só mudam pelos fluxos de empréstimo e reserva; exemplar com empréstimo em aberto não muda à mão → **409**.

### PATCH /api/v1/exemplares/{id}/ativo
`{"ativo": false}` — inativa (nunca exclui). Emprestado, reservado ou com empréstimo em aberto → **409**.

### Capa do livro
As imagens ficam numa pasta do servidor (`backend/storage/capas`), fora da pasta pública, e só saem pela API, com login e da mesma empresa.

| Rota | Detalhe |
|---|---|
| `POST /api/v1/livros/{id}/capa` | `multipart/form-data`, campo **`capa`**. JPG, PNG ou WEBP, até **2 MB** e 5000 px. Substitui a anterior. Resposta: o livro atualizado. |
| `GET /api/v1/livros/{id}/capa` | Devolve a imagem. Precisa do cabeçalho `Authorization` (no Flutter: `Image.network(url, headers: {'Authorization': 'Bearer $token'})`). |
| `DELETE /api/v1/livros/{id}/capa` | Remove a capa. **204**. |

Erros: **400** `A capa deve ser uma imagem JPG, PNG ou WEBP.` (o tipo é conferido pelo conteúdo do arquivo, não pelo nome) · **400** `A imagem deve ter no máximo 2 MB.` · **413** arquivo muito grande · **404** `Este livro não tem capa.`

---

## 6. Empréstimos, devolução e renovação (RF12, RF13, RF18)

Regras: prazo de **7 dias**; até **3 empréstimos** ao mesmo tempo por usuário (RN11); multa de **R$ 1,00 por dia** de atraso; no máximo **2 renovações seguidas** (RN13), cada uma soma 7 dias à data prevista. Datas no fuso `APP_TIMEZONE` (padrão `America/Sao_Paulo`), formato `AAAA-MM-DD HH:MM:SS`.

### Objeto empréstimo
```json
{"id": 9, "status": "Aberto",
 "livro": {"id": 1, "titulo": "Código Limpo"},
 "exemplar": {"id": 4, "tombo": "A-4", "codigo_barras": null},
 "usuario": {"id": 6, "nome": "Dora", "ra": "200", "email": "d@f.br"},
 "data_emprestimo": "2026-12-06 15:15:36", "data_prevista_devolucao": "2026-12-13 15:15:36",
 "data_solicitacao_devolucao": null, "data_real_devolucao": null,
 "atrasado": false, "dias_atraso": 0, "multa": 0, "multa_paga": false,
 "valor_ressarcimento": 0, "ressarcimento_pago": false, "motivo_ocorrencia": null,
 "renovacoes": 0, "renovacoes_restantes": 2, "historico_renovacoes": []}
```
- `status`: `Aberto`, `Aguardando Confirmação`, `Devolvido`, `Perdido`, `Danificado`.
- Em empréstimo aberto, `dias_atraso` e `multa` são uma **prévia** (calculada até hoje); o valor final é gravado na confirmação da devolução.
- `historico_renovacoes`: `[{"data", "prevista_anterior", "prevista_nova"}]`.

### GET /api/v1/emprestimos
Quem tem `historico.empresa` ou `emprestimos.operar` vê todos da empresa; os demais veem só os próprios (RN18).
Filtros: `situacao=abertos|aguardando|encerrados`, `atrasados=1`, `usuario_id`, `busca` (título, tombo, nome ou RA do usuário). Resposta: `{"sucesso": true, "dados": [...]}`.

### GET /api/v1/emprestimos/{id}
`{"sucesso": true, "emprestimo": {...}}`. Empréstimo de outra pessoa (sem permissão) ou de outra empresa → **404**.

### POST /api/v1/emprestimos (RF12) · `emprestimos.operar`
```json
{"tombo": "A-4", "usuario": "200"}
```
- Exemplar: `exemplar_id`, `tombo` ou `codigo_barras`. Usuário: `usuario_id` ou `usuario` (e-mail, RA ou CPF).
- **201** com o empréstimo. Se o usuário tinha reserva do livro, ela fica concluída.
- **409**: usuário inativo (RN09) · exemplar inativo · livro inativo (RN07) · exemplar indisponível · exemplar separado para outra pessoa da fila (RN08/RN16) · limite de 3 (RN11) · CPF/RA ligado a mais de um cadastro.
- **400**: exemplar ou usuário não informado. **404**: exemplar ou usuário não encontrado.

### POST /api/v1/emprestimos/{id}/solicitar-devolucao (RF13, passo 1)
Só quem pegou o livro. `Aberto` → `Aguardando Confirmação`, com `data_solicitacao_devolucao`. **A multa para de contar aqui.**
- Operador tentando no empréstimo de outra pessoa → **409** (usar a confirmação no balcão). Outros → **404**.
- Já solicitada ou encerrada → **409**.

### POST /api/v1/emprestimos/{id}/confirmar-devolucao (RF13, passo 2) · `emprestimos.operar`
Vale para `Aberto` (devolução direta no balcão) ou `Aguardando Confirmação`.
```json
{"situacao": "Devolvido", "multa_paga": true}
{"situacao": "Perdido", "motivo": "Perdeu no ônibus", "valor_ressarcimento": 89.90, "ressarcimento_pago": false}
```
- `situacao`: `Devolvido` (padrão), `Perdido`, `Danificado`. Perdido/Danificado exigem `motivo`; `valor_ressarcimento` (0 a 100000) só vale nesses dois.
- Multa = dias de atraso até a **solicitação** (ou até a confirmação, se não houve solicitação) × R$ 1,00.
- Devolvido: o exemplar vai para o primeiro da fila de reserva (fica `Reservado` por 3 dias) ou volta a `Disponivel`. Perdido/Danificado: o exemplar muda para esse status, com o motivo.
- Já encerrado → **409**. Erros de validação → **400**.

### PATCH /api/v1/emprestimos/{id}/pagamento · `emprestimos.operar`
`{"multa_paga": true}` e/ou `{"ressarcimento_pago": true}`. Sem multa ou sem valor a ressarcir → **409**; nenhum campo → **400**.

### POST /api/v1/emprestimos/{id}/renovar (RF18)
O próprio usuário ou o Operador. Sem corpo. Bloqueios (**409**), nesta ordem:
1. devolução já solicitada; 2. empréstimo não está aberto; 3. usuário inativo; 4. já renovado 2 vezes seguidas (RN13); 5. empréstimo atrasado; 6. multa ou ressarcimento não pago (em qualquer empréstimo do usuário); 7. há reserva na fila para o livro.

### Reservas vencidas (RN16)
Reserva separada (`DISPONIVEL_RETIRADA`) não retirada em 3 dias expira; o exemplar passa ao próximo da fila. Isso é conferido antes de cada empréstimo e renovação e fica gravado mesmo que a operação seja recusada.

---

## 7. Pedido de empréstimo pelo app

Fluxo do app: o usuário pede um livro, o pedido fica **Pendente** e a equipe aprova (vira empréstimo, com todas as regras do RF12) ou recusa com motivo. O empréstimo no balcão (`POST /api/v1/emprestimos`) continua valendo.

### Objeto pedido
```json
{"id": 1, "status": "Pendente",
 "livro": {"id": 1, "titulo": "Código Limpo"},
 "usuario": {"id": 4, "nome": "Carlos", "ra": "100", "email": "c@f.br"},
 "observacao": "Para o TCC", "motivo_recusa": null,
 "data_pedido": "2026-12-06 15:47:29", "data_decisao": null,
 "operador": null, "emprestimo_id": null}
```
`status`: `Pendente`, `Aprovado`, `Recusado`, `Cancelado`. Quando aprovado, `emprestimo_id` aponta para o empréstimo criado.

| Rota | Quem | Detalhe |
|---|---|---|
| `GET /api/v1/pedidos` | logado | Filtros `situacao=pendentes\|encerrados`, `usuario_id`. Com `emprestimos.operar` ou `historico.empresa` vê todos; os demais, só os próprios. |
| `GET /api/v1/pedidos/{id}` | logado | `{"pedido": {...}}`. Pedido de outra pessoa (sem permissão) ou de outra empresa → **404**. |
| `POST /api/v1/pedidos` | o próprio usuário | `{"livro_id": 1, "observacao": "opcional"}` → **201**. |
| `POST /api/v1/pedidos/{id}/aprovar` | `emprestimos.operar` | Corpo opcional: `exemplar_id`, `tombo` ou `codigo_barras`. Sem exemplar, o sistema usa o separado para o usuário na fila de reserva ou o primeiro disponível. Resposta: `{"pedido": {...}, "emprestimo": {...}}`. |
| `POST /api/v1/pedidos/{id}/recusar` | `emprestimos.operar` | `{"motivo": "..."}` obrigatório. |
| `POST /api/v1/pedidos/{id}/cancelar` | só quem pediu | Cancela o próprio pedido pendente. |

Erros ao pedir: **409** já tem pedido pendente ou empréstimo em aberto do mesmo livro · empréstimos em aberto + pedidos pendentes já somam 3 (RN11) · nenhum exemplar disponível ("Faça uma reserva") · livro inativo (RN07). **404** livro não encontrado. **400** sem `livro_id`.
Erros ao decidir: **409** pedido já aprovado, recusado ou cancelado · qualquer regra do RF12 na aprovação (limite, usuário inativo, exemplar indisponível); nesse caso o pedido continua pendente. **400** exemplar de outro livro, recusa sem motivo.

---

## 8. Reservas e histórico (RF14, RF15, RF16)

Regras: só se reserva livro **sem exemplar disponível** e cada usuário tem **uma reserva ativa por livro** (RN14); a fila segue a ordem de criação (RN15). Quando um exemplar volta, fica separado para o primeiro da fila por **3 dias** e só ele pode pegá-lo; passado o prazo, a reserva expira e o exemplar vai para o próximo (RN16).

### Objeto reserva
```json
{"id": 6, "status": "Disponível para Retirada",
 "livro": {"id": 1, "titulo": "Código Limpo"},
 "usuario": {"id": 1, "nome": "Ana", "ra": null, "email": "ana@f.br"},
 "posicao_fila": null, "exemplar": {"id": 3, "tombo": "A-3"},
 "data_reserva": "2026-12-09 09:58:13", "retirar_ate": "2026-12-12 09:58:13", "data_encerramento": null}
```
- `status`: `Aguardando`, `Disponível para Retirada`, `Concluída` (pegou o livro), `Cancelada`, `Expirada`.
- `posicao_fila` só em `Aguardando` (1 = próximo). `exemplar` e `retirar_ate` só em `Disponível para Retirada`.

| Rota | Quem | Detalhe |
|---|---|---|
| `GET /api/v1/reservas` | logado | Filtros `situacao=ativas\|encerradas`, `livro_id`, `usuario_id`. Com `reservas.gerenciar`, `emprestimos.operar` ou `historico.empresa` vê todas; os demais, só as próprias. Reservas vencidas são expiradas antes de listar. |
| `GET /api/v1/reservas/{id}` | logado | `{"reserva": {...}}`. De outra pessoa (sem permissão) ou de outra empresa → **404**. |
| `POST /api/v1/reservas` | logado | `{"livro_id": 1}` reserva para si → **201**. Com `reservas.gerenciar`, pode reservar para outro usuário (ex.: balcão, RN22) com `usuario_id` ou `usuario` (e-mail, RA ou CPF). |
| `POST /api/v1/reservas/{id}/cancelar` | dono ou `reservas.gerenciar` | RN17. Se o exemplar já estava separado, ele passa ao próximo da fila. |

Erros ao reservar: **409** há exemplar disponível ("peça o empréstimo") · já tem reserva ativa do livro · já está com o livro emprestado · usuário inativo · livro inativo. **404** livro ou usuário não encontrado. **403** reservar para outro sem `reservas.gerenciar`. **400** sem `livro_id`.
Erros ao cancelar: **409** reserva já concluída, cancelada ou expirada. **404** reserva de outra pessoa sem permissão.

Para retirar o livro separado: empréstimo no balcão (`POST /api/v1/emprestimos`) ou pedido pelo app (`POST /api/v1/pedidos`, que usa o exemplar separado). A reserva fica `Concluída`.

### Histórico (RF16)
O histórico é `GET /api/v1/emprestimos` (todas as situações, ou `situacao=encerrados`) e `GET /api/v1/reservas`. O usuário comum vê só o próprio; quem tem `historico.empresa` vê o da empresa (RN18). Cada empréstimo traz as datas de empréstimo, devolução prevista e real (RF16 item 2) e as renovações com data (RF18 item 5).

---

## 9. Auditoria (TAP, objetivo 13)

Registra **quem fez o quê e quando** nas operações de circulação, cadastros e permissões (escopo decidido em 09/12/2026). Os registros são gravados pelo próprio backend, na mesma transação da operação: operação recusada ou desfeita não gera registro. Não existe rota para alterar ou apagar. Senha e token nunca são gravados (troca de senha aparece só como `"senha": "alterada"`).

### GET /api/v1/auditoria · `auditoria.ver`
Filtros (todos opcionais): `de` e `ate` (`AAAA-MM-DD`), `usuario_id` (quem fez), `acao` (`emprestimo` traz o grupo todo; `emprestimo.devolver` só essa ação), `entidade` e `entidade_id` (ex.: `entidade=usuario&entidade_id=11` = tudo que aconteceu com esse usuário), `pagina` (200 por página, mais recentes primeiro).

```json
{"sucesso": true, "pagina": 1, "por_pagina": 200, "total": 1,
 "dados": [{"id": 7, "data": "2026-12-09 10:14:32", "usuario": {"id": 3, "nome": "Op"},
            "acao": "usuario.alterar", "entidade": "usuario", "entidade_id": 11,
            "detalhes": {"nome": {"de": "Eva Teste", "para": "Eva Souza"}, "senha": "alterada"},
            "ip": "127.0.0.1"}]}
```
Erros: **403** sem `auditoria.ver` · **400** data fora do formato.

### Ações registradas
| Grupo | Ações | Detalhes gravados |
|---|---|---|
| Empresa | `empresa.criar` | nome, CNPJ, admin criado |
| Usuários | `usuario.criar`, `usuario.alterar`, `usuario.ativar`, `usuario.inativar` | dados no cadastro; na alteração, só o que mudou (`de`/`para`) |
| Perfis | `perfil.criar`, `perfil.alterar`, `perfil.ativar`, `perfil.inativar` | nome e permissões; na alteração, permissões antes e depois |
| Acervo | `categoria.*`, `editora.*`, `autor.*`, `livro.*` (`criar`, `alterar`, `ativar`, `inativar`), `livro.capa`, `exemplar.criar`, `exemplar.alterar`, `exemplar.status`, `exemplar.ativar`, `exemplar.inativar` | o que mudou; no status do exemplar, de/para e motivo |
| Empréstimos | `emprestimo.criar`, `emprestimo.solicitar_devolucao`, `emprestimo.devolver`, `emprestimo.pagamento`, `emprestimo.renovar` | usuário, exemplar, datas; na devolução, situação, atraso, multa, ressarcimento e motivo |
| Pedidos | `pedido.criar`, `pedido.aprovar`, `pedido.recusar`, `pedido.cancelar` | livro, empréstimo criado, motivo da recusa |
| Reservas | `reserva.criar`, `reserva.cancelar`, `reserva.expirar` | livro, usuário; expiração marcada como automática |

---

## 10. Painel do administrador da plataforma (dono do software)

Decisão de 10/12/2026: existe um **administrador da plataforma**, fora de todas as empresas, criado **só pelo terminal no servidor** (`bin/criar-admin-plataforma.php`, senha de no mínimo 8 caracteres; `--trocar-senha` troca a senha e encerra as sessões dele). Ele entra pela **mesma tela de login**, com o e-mail, e o app mostra a tela do painel quando o login vier com `"plataforma": true`.

- O token dele **só** vale nas rotas `/api/v1/plataforma/*` (e em `/auth/me` e `/auth/logout`). Em qualquer rota de biblioteca → **403** `A conta do administrador da plataforma não acessa os dados de uma biblioteca.`
- Token de usuário de empresa (inclusive Admin) nas rotas da plataforma → **403** `Acesso restrito ao administrador da plataforma.`
- O e-mail dele é único no sistema todo: nenhum usuário ou autocadastro pode usá-lo (**409**). A permissão `plataforma.admin` não pode ser dada a perfil de empresa (**400**).
- Escolas continuam se cadastrando pelo app e já podem usar na hora; o painel serve para acompanhar e inativar.

### Objeto empresa (painel)
```json
{"id": 1, "nome": "FATEB", "cnpj": null, "ativo": true, "criado_em": "2026-11-17 19:43:02",
 "administrador": {"id": 1, "nome": "Rafael Alencar", "email": "rafael.alencar.lima@fateb.br"},
 "totais": {"usuarios_ativos": 8, "livros_ativos": 5, "exemplares_ativos": 11, "emprestimos_abertos": 3}}
```
`administrador` = o primeiro usuário do perfil Admin da empresa.

| Rota | Detalhe |
|---|---|
| `GET /api/v1/plataforma/empresas` | Filtros `ativo=1\|0`, `busca` (nome ou CNPJ). Resposta: `{"sucesso": true, "dados": [empresa], "resumo": {"total", "ativas", "inativas"}}` |
| `GET /api/v1/plataforma/empresas/{id}` | `{"sucesso": true, "empresa": {...}}` · **404** se não existir |
| `PATCH /api/v1/plataforma/empresas/{id}/status` | `{"ativo": false}` inativa: ninguém da empresa entra e quem estava logado perde o acesso na próxima requisição. `{"ativo": true}` reativa. **400** se `ativo` não for true/false. Fica registrado na auditoria da empresa (`empresa.inativar` / `empresa.ativar`). |

O painel **não** lê nem altera dados internos das bibliotecas (usuários, livros, empréstimos): só os totais acima.

---

## Ainda não implementado

- Dashboard/indicadores e biblioteca digital (citados no TAP, sem RF no documento de requisitos).

## Histórico do contrato

| Data | Mudança |
|---|---|
| 2026-11-17 | health, auth, perfis, usuários (versão inicial do backend) |
| 2026-12-04 | **Contrato do app adotado**: respostas `sucesso`/`mensagem`; `GET /`; autocadastro público; login por e-mail/RA/CPF em `/api/v1/login`; 4 perfis padrão; usuário com e-mail, RA e CPF. Correções: token obrigatório, `empresa_id` só pelo token, ambiguidade de RA/CPF, telas por permissão |
| 2026-12-04 | categorias, editoras e autores (RF05–RF07); autor com `nacionalidade` |
| 2026-12-04 | livros (vários autores/categorias), exemplares, status RF17, capa com upload; consulta RF11 |
| 2026-12-06 | empréstimos (RF12), devolução em 2 passos com multa até a solicitação e ressarcimento em perda/dano (RF13), renovação com bloqueios (RF18) |
| 2026-12-06 | pedido de empréstimo pelo app: pedir, aprovar, recusar, cancelar (fluxo do app de 04/12) |
| 2026-12-09 | reservas: reservar, cancelar, listar com posição na fila (RF14, RF15); histórico pelas listas de empréstimos e reservas (RF16) |
| 2026-12-09 | auditoria: registro de circulação, cadastros e permissões; consulta com `auditoria.ver` (nova permissão) |
| 2026-12-10 | administrador da plataforma: login com `plataforma: true`, painel de empresas (listar com totais, ativar/inativar) |
| 2026-12-11 | paginação opcional nas listas (`?pagina=&por_pagina=`, bloco `paginacao`); sem os parâmetros nada muda |
