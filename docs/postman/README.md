# Coleção do Postman — API Biblioteca NIA

Arquivo: `Biblioteca-NIA.postman_collection.json` (75 requisições, todas as rotas de `backend/API.md`).

## Importar
Postman → **Import** → escolha o arquivo. A coleção já vem com `baseUrl = http://localhost:8080` e usa o token salvo no login automaticamente.

## Rodar o roteiro completo (testes da API)
As pastas **00 a 11** formam um roteiro: criam uma escola nova a cada execução, passam por todos os módulos e terminam provando que uma segunda escola não lê nem altera nada da primeira (RNF01). Cada requisição confere o código HTTP e o resultado.

- **No Postman:** clique com o botão direito na coleção → **Run collection** → desmarque a pasta `12 Extras (manual)` → **Run**.
- **No terminal (Newman):**
  ```
  npx newman run docs/postman/Biblioteca-NIA.postman_collection.json --folder "00 Status" --folder "01 Acesso (RF01, RF02)" --folder "02 Perfis (RF03)" --folder "03 Usuarios (RF04)" --folder "04 Categorias, editoras e autores (RF05-RF07)" --folder "05 Livros e exemplares (RF08-RF11, RF17)" --folder "06 Emprestimos (RF12, RF13, RF18)" --folder "07 Pedidos pelo app" --folder "08 Reservas (RF14-RF16)" --folder "09 Auditoria" --folder "10 Isolamento entre empresas (RNF01)" --folder "11 Painel da plataforma"
  ```

Resultado esperado (10/12/2026, banco com as migrations 002 a 013): 0 falhas.

## Painel da plataforma (pasta 11)
Precisa do dono da plataforma criado pelo terminal (README principal, passo 8). Nas variáveis da coleção, preencha `emailPlataforma` e `senhaPlataforma` só no seu Postman: **não salve a senha no arquivo nem no Git**. Sem essas variáveis, a pasta é pulada sem dar erro.

## Uso no dia a dia (Ana)
Cada pasta também serve de exemplo isolado: rode `01 Acesso` para ter o `{{token}}` e depois qualquer requisição. Os ids criados ficam nas variáveis da coleção (`{{livroId}}`, `{{alunoId}}`...).

## Atualizar a coleção
Ela é gerada por `gerar.py` (Python 3). Depois de mudar a API, edite o script e rode `python docs/postman/gerar.py`.
