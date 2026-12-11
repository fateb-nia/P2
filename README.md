# Biblioteca Virtual Multiempresas — NIA / FATEB

Aplicativo Flutter (pasta `mobile/`) + API REST em PHP 8.1 (pasta `backend/`) + MySQL 8, rodando em Docker.

No Docker: `db` (MySQL), `api` (PHP-FPM) e `web` (nginx, que recebe as requisições na porta 8080). Em produção o nginx atende em HTTPS com certificado Let's Encrypt (seção **Produção**).

- Contrato da API: [`backend/API.md`](backend/API.md)
- Migrations do banco: [`backend/database/migrations/README.md`](backend/database/migrations/README.md)
- Coleção do Postman (todas as rotas + roteiro de testes): [`docs/postman/`](docs/postman/README.md)

## Pré-requisitos

- Git
- Docker Desktop (aberto, com "Engine running")
- Windows: use o **CMD** nos comandos abaixo (o PowerShell não aceita o redirecionamento `<`).

> **Atenção:** nunca rode `docker volume prune` nem `docker system prune`. Eles agem no Docker inteiro e podem apagar bancos de outros projetos da máquina. Para limpar este projeto, use só `docker compose stop` / `docker compose down` dentro da pasta dele.

## Primeira instalação (máquina nova)

Rode um comando por vez, na pasta onde ficam seus projetos (ex.: `C:\projetos`).

1. Clonar e entrar na pasta
   ```
   git clone https://github.com/fateb-nia/P2.git
   ```
   ```
   cd P2
   ```

2. Criar o `.env` a partir do modelo (o `.env` nunca vai para o Git)
   ```
   copy .env.example .env
   ```

3. Subir os containers
   ```
   docker compose up -d --build
   ```

4. Instalar as dependências PHP
   ```
   docker exec biblioteca_api composer install
   ```

5. Gerar um segredo JWT só seu
   ```
   docker exec biblioteca_api php -r "echo bin2hex(random_bytes(32));"
   ```
   Copie o texto gerado e cole no `.env`, na linha `JWT_SECRET=` (a linha vem vazia de propósito: sem segredo o login não funciona). Depois recarregue a API:
   ```
   docker compose up -d
   ```

6. Criar as tabelas e aplicar as migrations, **em ordem**
   ```
   docker exec -i biblioteca_db mysql -u devuser -pdevpassword biblioteca_nia < backend\database\schema.sql
   ```
   ```
   docker exec -i biblioteca_db mysql -u devuser -pdevpassword biblioteca_nia < backend\database\migrations\002_codigo_empresa.sql
   ```
   ```
   docker exec -i biblioteca_db mysql -u devuser -pdevpassword biblioteca_nia < backend\database\migrations\003_token_versao.sql
   ```
   ```
   docker exec -i biblioteca_db mysql -u devuser -pdevpassword biblioteca_nia < backend\database\migrations\004_perfil_sistema.sql
   ```
   ```
   docker exec -i biblioteca_db mysql -u devuser -pdevpassword biblioteca_nia < backend\database\migrations\005_login_global.sql
   ```
   ```
   docker exec -i biblioteca_db mysql -u devuser -pdevpassword biblioteca_nia < backend\database\migrations\006_contrato_app.sql
   ```
   ```
   docker exec -i biblioteca_db mysql -u devuser -pdevpassword biblioteca_nia < backend\database\migrations\007_autor_nacionalidade.sql
   ```
   ```
   docker exec -i biblioteca_db mysql -u devuser -pdevpassword biblioteca_nia < backend\database\migrations\008_livros_app.sql
   ```
   ```
   docker exec -i biblioteca_db mysql -u devuser -pdevpassword biblioteca_nia < backend\database\migrations\009_emprestimos.sql
   ```
   ```
   docker exec -i biblioteca_db mysql -u devuser -pdevpassword biblioteca_nia < backend\database\migrations\010_pedidos_emprestimo.sql
   ```
   ```
   docker exec -i biblioteca_db mysql -u devuser -pdevpassword biblioteca_nia < backend\database\migrations\011_reservas.sql
   ```
   ```
   docker exec -i biblioteca_db mysql -u devuser -pdevpassword biblioteca_nia < backend\database\migrations\012_auditoria.sql
   ```
   ```
   docker exec -i biblioteca_db mysql -u devuser -pdevpassword biblioteca_nia < backend\database\migrations\013_plataforma.sql
   ```

7. Criar uma empresa de teste: pelo app (tela "Cadastre-se") ou pelo terminal (a senha é pedida, mínimo 6 caracteres)
   ```
   docker exec -it biblioteca_api php bin/criar-empresa.php --nome="FATEB" --admin-nome="Seu Nome" --admin-email=seu@email.com
   ```
   A empresa nasce com os perfis Admin, Gestor, Operador e Usuario. No app, entre com o e-mail do admin.

8. (Opcional) Criar o administrador da plataforma (dono do software, fora das empresas; a senha é pedida, mínimo 8 caracteres). No app, ele entra com esse e-mail e vê o painel das empresas.
   ```
   docker exec -it biblioteca_api php bin/criar-admin-plataforma.php --nome="Seu Nome" --email=dono@exemplo.com
   ```
   Para trocar a senha dele depois (encerra as sessões abertas):
   ```
   docker exec -it biblioteca_api php bin/criar-admin-plataforma.php --trocar-senha --email=dono@exemplo.com
   ```

9. Testar: abra `http://localhost:8080/` — deve aparecer `{"status":"ok","mensagem":"API Biblioteca NIA rodando!"}`.

## Atualizar uma máquina que já tinha o projeto

Depois de um `git pull` que trouxe mudanças no backend:

1. Reconstruir os containers (se `Dockerfile` ou `docker-compose.yaml` mudaram)
   ```
   docker compose up -d --build
   ```
2. Instalar/atualizar dependências (se `composer.json` ou `composer.lock` mudaram)
   ```
   docker exec biblioteca_api composer install
   ```
3. Comparar seu `.env` com o `.env.example` e acrescentar as variáveis novas (ex.: `JWT_SECRET`, gerado como no passo 5 acima).
4. Aplicar **só as migrations que você ainda não aplicou**, em ordem (lista em `backend/database/migrations/README.md`).

Erro `Dependencias nao instaladas` na API = faltou o passo 2.
Erro `Duplicate column name` numa migration = ela já estava aplicada; pode seguir.

## Uso no dia a dia

| Ação | Comando |
|---|---|
| Ligar o ambiente | `docker compose up -d` |
| Desligar (mantém os dados) | `docker compose stop` |
| Ver logs da API | `docker compose logs -f api` |
| Ver logs do nginx | `docker compose logs -f web` |
| Capas dos livros | ficam em `backend/storage/capas` (fora do Git) |
| Entrar no MySQL | `docker exec -it biblioteca_db mysql -u devuser -pdevpassword biblioteca_nia` |

App Flutter no emulador Android: a API fica em `http://10.0.2.2:8080` (o emulador não enxerga `localhost` da máquina).

## Produção (servidor com domínio)

Arquivo próprio: `docker-compose.prod.yaml`. Diferenças para o desenvolvimento: HTTPS obrigatório (RNF04) com certificado gratuito do Let's Encrypt renovado sozinho, HTTP redirecionado para HTTPS, banco **sem** porta aberta, código e dependências dentro da imagem (sem volume), capas num volume próprio.

Pré-requisitos no servidor (Linux): Docker com o plugin compose, portas **80 e 443** liberadas, e o domínio (ex.: `api.biblioteca.exemplo.com.br`) com registro DNS tipo **A** apontando para o IP do servidor.

1. Clonar o repositório e criar o `.env` a partir do `.env.example`, com **senhas novas** (nunca as de desenvolvimento), `JWT_SECRET` novo, `DOMINIO` e `EMAIL_CERTIFICADO` preenchidos.
2. Emitir o certificado pela primeira vez (o nginx ainda não está no ar):
   ```
   docker compose -f docker-compose.prod.yaml run --rm -p 80:80 --entrypoint certbot certbot certonly --standalone -d SEU_DOMINIO -m SEU_EMAIL --agree-tos --no-eff-email
   ```
3. Subir tudo:
   ```
   docker compose -f docker-compose.prod.yaml up -d --build
   ```
4. Criar as tabelas: `schema.sql` e as migrations em ordem, como no passo 6 da instalação, trocando `docker exec -i biblioteca_db` por `docker compose -f docker-compose.prod.yaml exec -T db` e usando o usuário e a senha do `.env` de produção.
5. Criar o administrador da plataforma: `docker compose -f docker-compose.prod.yaml exec api php bin/criar-admin-plataforma.php --nome="..." --email=...`
6. Testar: `https://SEU_DOMINIO/api/v1/health`. No app, trocar a URL base para `https://SEU_DOMINIO`.

Renovação: o serviço `certbot` confere o certificado 2 vezes por dia e o nginx recarrega a cada 6 horas; não há nada a fazer.
Atualizar a versão: `git pull` e de novo o passo 3. Backup: volume do banco (`db_data`) **e** volume das capas (`capas`).

## Fluxo de trabalho no Git

- Nunca commitar direto na `main`.
- Uma branch curta por funcionalidade: `feat/rf03-perfis`, `fix/...`, `docs/...`.
- Abrir Pull Request para a `main`; a outra pessoa revisa antes do merge.
- Mensagens de commit: `tipo: descrição` (`feat`, `fix`, `chore`, `docs`).
