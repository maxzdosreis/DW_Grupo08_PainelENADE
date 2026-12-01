# Painel ENADE: Gestão por Indicadores

Disciplina: **Desenvolvimento para Web** (2026/2), Projeto Final G2
Professor: Luis Antonio Leite Francisco da Costa

| Campo | Valor |
|---|---|
| Grupo | GRUPO_XX |
| Integrante 1 | Max Zimmermann dos Reis |
| Integrante 2 | INTEGRANTE_2 |
| Integrante 3 | INTEGRANTE_3 |
| Integrante 4 | INTEGRANTE_4 |
| Recorte | R09 (Direito e Gestão Pública), 2 ofertas |

## 1. Sobre o projeto

O Painel ENADE é um sistema web para acompanhar indicadores do ENADE por oferta de curso. O recorte do grupo é o **R09**: DIREITO (O07) e TECNOLOGIA EM GESTÃO PÚBLICA (O35), com 11 edições cada (2015 a 2025).

O que o sistema faz:

- **Login** com usuário e senha, sessão no servidor e saída (logout).
- **Painel** com filtros de oferta e de edição (ano), cards de conceito ENADE, conceito contínuo e participação, histórico em tabela, desempenho em barras (Formação Geral e Componente Específico), ponto forte e ponto de atenção, e um estado "sem dados" quando não há resultado para o filtro.
- **Ações de acompanhamento** (CRUD: criar, listar, ver detalhes, editar e excluir), sempre vinculadas a uma oferta, com **upload opcional de um anexo** (PDF, PNG, JPG ou JPEG de até 2 MB).

Onde cada parte do enunciado está no código:

| Parte | Backend (PHP + PDO) | Frontend (React) |
|---|---|---|
| Login | `app/api/login.php`, `logout.php`, `me.php`, `app/includes/auth.php` | `app/frontend/src/components/Login.jsx` |
| Painel | `app/api/ofertas.php`, `resultado.php`, `historico.php` | `Painel.jsx`, `Filtros.jsx`, `CardsIndicadores.jsx`, `TabelaHistorico.jsx`, `Desempenho.jsx`, `Sintese.jsx`, `EstadoSemDados.jsx` |
| CRUD de ações | `app/api/acoes.php`, `app/includes/acoes_repo.php`, `validacao_acao.php` | `Acoes.jsx`, `FormularioAcao.jsx`, `DetalhesAcao.jsx`, `ConfirmarExclusao.jsx` |
| Upload | `app/includes/uploads.php`, `app/uploads/` | `FormularioAcao.jsx`, `LinkAnexo.jsx` |

(Os componentes ficam em `app/frontend/src/components/`.)

## 2. Tecnologias

| Item | Versão |
|---|---|
| PHP (puro, com PDO) | 8.2 ou superior |
| MySQL / MariaDB | MariaDB 10.4+ ou MySQL 8.0+ (versão instalada na máquina de referência: a confirmar) |
| Apache / XAMPP | XAMPP com PHP 8.2+ (versão instalada na máquina de referência: a confirmar) |
| React | 19.3.x |
| Vite | 8.4.x (somente para recompilar) |
| Bootstrap | 5.3.x |
| Node.js / npm | 20 LTS+ / 10+ (somente para recompilar o front-end) |

## 3. Pré-requisitos

- **XAMPP** com **Apache** e **MySQL** (MariaDB), usando PHP 8.2 ou superior.
- Extensões do PHP: `pdo_mysql` e `mbstring` (já vêm habilitadas no XAMPP) e, recomendada, `fileinfo` (confere o tipo real do anexo; sem ela o upload continua funcionando, só com a conferência por extensão).
- **Não é preciso instalar Node.js** para rodar: o front-end já está compilado em `app/painel/`.
- Limites do PHP para o upload de anexos: `upload_max_filesize` de pelo menos `2M` e `post_max_size` de pelo menos `3M`. Os valores padrão do PHP (`2M` e `8M`) já atendem.

## 4. Instalação e configuração do banco

1. **Copie a pasta do projeto** para o `htdocs` do XAMPP (por exemplo, `htdocs/DW_GrupoXX_PainelENADE/`).
2. No **XAMPP Control Panel**, clique em *Start* em **Apache** e em **MySQL**.
3. **Crie o banco e carregue os dados.** O nome do banco é `painel_enade`. O arquivo `banco/estrutura.sql` já executa `CREATE DATABASE IF NOT EXISTS painel_enade` e `USE painel_enade`, então **não é preciso criar o banco antes**. Escolha uma das formas:

   **Forma A: phpMyAdmin** (`http://localhost/phpmyadmin`)
   1. Clique em *Importar* (com nenhum banco selecionado, na tela inicial).
   2. Escolha `banco/estrutura.sql` e clique em *Importar*. Ele cria o banco `painel_enade` e as tabelas `usuario`, `oferta`, `resultado` e `acao`.
   3. Clique em *Importar* de novo, escolha `banco/dados_iniciais.sql` e importe. Ele insere o usuário de demonstração, as 2 ofertas, os 22 resultados e 3 ações de exemplo.

   **Forma B: terminal** (na raiz do projeto, com o cliente `mysql` do XAMPP disponível no PATH; no XAMPP Control Panel, o botão *Shell* já abre um terminal assim)

   ```
   mysql -u root --default-character-set=utf8mb4 < banco/estrutura.sql
   mysql -u root --default-character-set=utf8mb4 < banco/dados_iniciais.sql
   ```

   No PowerShell o operador `<` não existe; use o `cmd`, ou então:

   ```
   mysql -u root --default-character-set=utf8mb4 -e "source banco/estrutura.sql"
   mysql -u root --default-character-set=utf8mb4 -e "source banco/dados_iniciais.sql"
   ```

   (Se o seu MySQL tiver senha no `root`, acrescente `-p`.)
4. **Confira a configuração de conexão** em `app/config/config.php`. Os valores padrão do XAMPP são:

   ```php
   define('DB_HOST', 'localhost');
   define('DB_NAME', 'painel_enade');
   define('DB_USER', 'root');
   define('DB_PASS', '');
   define('DB_CHARSET', 'utf8mb4');
   ```

   Se o arquivo `app/config/config.php` não existir, copie `app/config/config.example.php` para `app/config/config.php` (os valores de exemplo já são os do XAMPP: usuário `root` sem senha). Ajuste apenas se o seu MySQL for diferente.
5. **Confira os dados.** No phpMyAdmin (aba *SQL* do banco `painel_enade`) ou no terminal, execute:

   ```sql
   SELECT (SELECT COUNT(*) FROM oferta) AS ofertas,
          (SELECT COUNT(*) FROM resultado) AS resultados,
          (SELECT COUNT(*) FROM acao) AS acoes;
   ```

   O esperado é **2 ofertas, 22 resultados e 3 ações**.

Atenção: executar os dois scripts de novo em um banco que já existe **recria as tabelas e apaga os dados anteriores** (inclusive ações cadastradas por você). Isso é desejável para voltar ao estado inicial de demonstração (ver seção 10, "Reinstalar o banco do zero").

## 5. Execução

Com Apache e MySQL iniciados, acesse:

```
http://localhost/DW_GrupoXX_PainelENADE/app/painel/
```

`DW_GrupoXX_PainelENADE` é o nome da pasta que você usou dentro do `htdocs`; se usou outro nome, troque na URL.

Você deve ver a **tela de login**. Entre com o usuário de demonstração (seção 6) e o painel é exibido.

**Alternativa sem Apache** (servidor embutido do PHP, útil para testar). Na raiz do projeto, com o MySQL ligado, banco carregado e `config.php` conferido:

```
php -S localhost:8080 -t app -d upload_max_filesize=2M -d post_max_size=3M
```

Acesse `http://localhost:8080/painel/`. Nesse modo o `.htaccess` de `app/uploads/` não é aplicado (ver seção 8).

### Recompilar o front-end (somente se for alterar o código)

Exige Node.js 20+ e npm 10+. O código-fonte está em `app/frontend/` e o build é gerado em `app/painel/`.

```
cd app/frontend
npm ci
npm run build
```

Para desenvolver com recarga automática, deixe o PHP rodando em `http://localhost:8080` (comando da alternativa acima) e, em outro terminal:

```
cd app/frontend
npm run dev
```

O Vite encaminha `/api` e `/uploads` para `http://localhost:8080` (para outro destino, copie `.env.development.example` para `.env.development` e ajuste `VITE_PROXY_TARGET`).

## Execução com Docker (opcional)

> O Docker é um **extra**. A forma oficial de executar o projeto é o XAMPP (seções 4 e 5); nada aqui altera aquele fluxo nem o código da aplicação.

**Pré-requisitos:** Docker Desktop (ou Docker Engine) com o plugin Compose (`docker compose version`).

### Modo local (desenvolver e demonstrar)

Funciona sem `.env` (senhas de desenvolvimento). Na raiz do projeto:

```
docker compose -f docker-compose.yml -f docker-compose.dev.yml up -d --build
```

- Aplicação: http://localhost:8080/app/ (redireciona para `/app/painel/`); login `demo` / `demo123`.
- O código de `app/` é montado no container: alterações em PHP aparecem sem rebuild. Os anexos ficam na pasta `app/uploads/` do próprio projeto.
- Banco acessível às ferramentas do host em `127.0.0.1:3307` (usuário `painel`, senha `painel_dev`).
- Para mudar portas ou senhas: `copy .env.example .env` (PowerShell) e edite.
- **Front-end com recarga ao vivo** (profile `dev`): acrescente `--profile dev` ao comando acima e acesse http://localhost:5173/ (o Vite encaminha `/api` e `/uploads` ao backend do container).
- **phpMyAdmin** (profile `tools`): `docker compose --profile tools up -d phpmyadmin` e acesse http://localhost:8081/ (servidor `db`).
- Testes de endpoints contra o container: `bash scripts/testar_endpoints.sh http://localhost:8080/app` (as verificações que leem o banco e `app/uploads/` pelo host exigem o `config.php` do XAMPP e não se aplicam ao container).
- Logs: `docker compose logs -f`. Parar: `docker compose down`.
- Recomeçar do zero: `docker compose down -v`. **Atenção:** apaga o banco e os anexos dos volumes (no modo local os anexos ficam na pasta do projeto e não são apagados).

Atalhos opcionais existem no `Makefile` (`make local`, `make prod`, `make logs`...); no Windows use os comandos acima.

### Modo produção

1. `copy .env.production.example .env` e **troque** `DB_PASSWORD` e `DB_ROOT_PASSWORD` (o valor `TROQUE_ESTA_SENHA` e as senhas de desenvolvimento são recusados).
2. `docker compose up -d --build`
3. `docker compose ps` deve mostrar `db` e `app` como `healthy`. Com `APP_ENV=production` e senhas padrão, o container `app` **recusa iniciar** (veja `docker compose logs app`).

A imagem é imutável (código e front-end compilado dentro dela, sem bind mounts). Cabeçalhos de segurança, `ServerTokens Prod` e `expose_php=Off` já vêm configurados; `app/includes/` e `app/config/` não são servidos.

### HTTPS com proxy reverso (profile `proxy`)

Defina `DOMAIN` (domínio público com DNS apontando para o servidor), `SESSION_COOKIE_SECURE=1` e `HOST_BIND=127.0.0.1` no `.env`, e suba:

```
docker compose --profile proxy up -d --build
```

O Caddy abre as portas 80 e 443 e obtém o certificado automaticamente. Com `DOMAIN=localhost` usa um certificado local (o navegador avisa; `curl -k`).

### Persistência, backup e atualização

- Volumes nomeados: `dbdata` (banco) e `uploads` (anexos). `down` e `up` preservam os dados.
- Na primeira criação o volume `uploads` é populado com os anexos demo da imagem.
- **Os arquivos `banco/*.sql` só são carregados na primeira criação do volume `dbdata`.** Para recarregá-los é preciso `docker compose down -v` (apaga os dados).
- Backup do banco: `docker compose exec -T db sh -c 'mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --databases painel_enade' > backup_banco.sql`
- Restauração do banco: `docker compose exec -T db sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD"' < backup_banco.sql`
- Backup dos anexos: `docker compose exec -T app tar czf - -C /var/www/html/app uploads > backup_uploads.tar.gz`
- Restauração dos anexos: `docker compose exec -T app tar xzf - -C /var/www/html/app < backup_uploads.tar.gz`
- Atualizar sem perder dados (após `git pull` ou mudança no código): `docker compose up -d --build` (os volumes são mantidos).

### Publicação em um servidor

Roteiro genérico para uma máquina Linux com Docker e Compose: copiar o projeto, criar o `.env` a partir de `.env.production.example` com senhas fortes e o `DOMAIN`, apontar o DNS para a máquina, liberar as portas 80 e 443 e rodar `docker compose --profile proxy up -d --build`.

**Ressalvas:** isso **não foi testado em um servidor real**. A aplicação é didática: há um único usuário de demonstração (`demo` / `demo123`) e não há proteção contra CSRF. Antes de expor na internet, troque a senha do usuário `demo` ou remova-o. Para trocar: gere o hash com `docker compose exec app php -r 'echo password_hash("NOVA_SENHA", PASSWORD_DEFAULT);'` e aplique-o com `UPDATE usuario SET senha = '<hash>' WHERE login = 'demo';` (pelo `mysql` do container `db`).

## 6. Usuário de demonstração

| Campo | Valor |
|---|---|
| Login | `demo` |
| Senha | `demo123` |

É um usuário único (sem perfis ou permissões diferentes). Dados de demonstração já existentes: 2 ofertas (O07 e O35), 22 resultados e **3 ações de exemplo, 2 delas com anexo** (`demo_plano_acao.pdf` e `demo_registro_oficina.png`, em `app/uploads/`).

## 7. Decisões do projeto

### Exclusão de ações e arquivos anexos

Decisão: **o arquivo físico também é removido**.

- Ao excluir uma ação com anexo, o registro é removido do banco e o arquivo correspondente em `app/uploads/` também é apagado.
- Exceção: se outra ação ainda referenciar o mesmo arquivo, o arquivo é mantido.
- Se o registro for excluído mas o arquivo não puder ser removido do servidor (por exemplo, já não existir ou faltar permissão), a exclusão da ação continua valendo. A resposta da API traz o campo `aviso` (e o evento é gravado no log de erros do PHP).
- Na edição de uma ação:
  - **manter** o anexo (não enviar arquivo nem pedir remoção) não altera nada;
  - **substituir** grava o novo arquivo e apaga o antigo;
  - **remover** limpa o anexo da ação e apaga o arquivo antigo;
  - valem as mesmas exceções e o mesmo tipo de aviso. Na edição, o aviso só é gerado quando o arquivo antigo existe no disco e a remoção falha; se ele já não existia, nada é avisado.
  - enviar um arquivo novo e pedir a remoção na mesma requisição é rejeitado (HTTP 422).
- Motivo: evitar arquivos órfãos em `app/uploads/` e manter a pasta coerente com o banco.
- Segurança: o mecanismo só apaga arquivos dentro de `app/uploads/` (o nome gravado é validado como nome base, sem `/`, `\` ou `..`), nunca caminhos fora dela.

### Regras do upload de anexos

- Tipos aceitos: PDF, PNG, JPG e JPEG.
- Tamanho máximo: 2 MB por arquivo; arquivo vazio é rejeitado.
- Quando a extensão `fileinfo` do PHP está habilitada, o tipo real do conteúdo também é conferido com a extensão informada.
- O nome armazenado é gerado pelo sistema, no formato `acao_<16 caracteres hexadecimais>.<ext>`. O nome original enviado é guardado no banco apenas para exibição.
- O anexo é opcional.
- A pasta `app/uploads/` tem um `.htaccess` que impede a listagem do diretório e a execução de scripts.
- Limites do PHP que precisam estar ativos: `upload_max_filesize` de pelo menos `2M` e `post_max_size` de pelo menos `3M` (recomendado, para caber o arquivo de 2 MB mais os campos do formulário). Os valores padrão do PHP (`2M` e `8M`) já atendem.

### Dados do recorte R09

- 2 ofertas: DIREITO (O07) e TECNOLOGIA EM GESTÃO PÚBLICA (O35).
- 22 resultados (11 edições por oferta, 2015 a 2025): 4 oficiais do Inep e 18 simulados para fins didáticos.
- A origem de cada edição é identificada na tela (selo e aviso "oficial" ou "simulado") e no banco (coluna `resultado.origem_dado`, com os valores `OFICIAL_INEP` e `SIMULADO_DIDATICO`).
- Registros simulados **não** são resultados oficiais.

### Origem dos dados

Na tela, cada edição mostra um selo e um aviso de origem. Os valores marcados como simulados foram gerados para fins didáticos, seguindo a metodologia descrita no arquivo `METODOLOGIA_SIMULACAO.md` do material do professor, e **não representam resultado oficial do Inep**. Só os valores marcados como oficiais podem ser tratados como resultado do Inep.

## 8. Limitações conhecidas

- Existe um único tipo de usuário (tabela `usuario`, sem perfis ou permissões diferenciadas), com uma única senha de demonstração.
- Não há proteção contra CSRF nem controles avançados de segurança: estão fora do escopo até a Aula 12. A sessão usa cookie `HttpOnly` com `SameSite=Lax`.
- Dados simulados: 18 dos 22 resultados são didáticos, não oficiais (seção 7).
- Não há importador de CSV: os dados são inseridos por SQL (`banco/dados_iniciais.sql`).
- Não há biblioteca de gráficos: o desempenho é mostrado com barras e tabelas.
- O upload aceita apenas PDF, PNG, JPG e JPEG de até 2 MB. A validação confere extensão, tamanho e, quando a extensão `fileinfo` está habilitada, o tipo do conteúdo; não há verificação de vírus nem análise avançada do arquivo.
- O `.htaccess` de `app/uploads/` só tem efeito no Apache; no servidor embutido do PHP (`php -S`) a pasta não fica protegida.
- O uso com Docker é um extra e a publicação em servidor real não foi testada; no container, `app/includes/` e `app/config/` são protegidos pela configuração do Apache do container (`docker/apache.conf`), não por `.htaccess`.

## 9. Estrutura do projeto

```
README.md                    Este arquivo
Dockerfile, docker-compose.yml, docker-compose.dev.yml   Execução opcional com Docker (local e produção)
.env.example, .env.production.example, .dockerignore, .gitattributes, Makefile   Apoio ao Docker
docker/                      apache.conf, php.ini, entrypoint.sh, config.docker.php e Caddyfile usados nos containers
app/                         Aplicação (é o que o servidor web serve)
  api/                       Endpoints JSON em PHP: login, logout, me, ofertas, resultado, historico, acoes
  includes/                  Código PHP compartilhado: conexão PDO (db.php), sessão (auth.php), validações, upload, repositório de ações
  config/
    config.example.php       Modelo de configuração do banco (copiar para config.php)
    config.php               Configuração local do banco (não é versionada)
  uploads/                   Anexos das ações (com .htaccess de proteção e 2 anexos de demonstração)
  painel/                    Front-end já compilado (é o que o navegador abre)
  frontend/                  Código-fonte do front-end (React + Vite, JavaScript com JSX, Bootstrap)
banco/
  estrutura.sql              Cria o banco painel_enade e as tabelas
  dados_iniciais.sql         Insere usuário demo, ofertas, resultados e ações de exemplo
docs/
  ambiente.md                Versões e passos do ambiente da equipe
scripts/                     Ferramentas de apoio (testes de endpoints, verificação de anexos, geração de dados); não são necessárias para rodar
```

Observação: `docs/contribuicoes.pdf` acompanha o pacote de entrega.

## 10. Solução de problemas

| Problema | O que fazer |
|---|---|
| Apache ou MySQL não iniciam (porta 80 ou 3306 ocupada) | Feche o programa que usa a porta (outro servidor web ou outro MySQL) e inicie de novo no XAMPP Control Panel. Se trocar a porta do Apache, use-a na URL (por exemplo, `http://localhost:8080/...`). O sistema espera o MySQL na porta padrão 3306 (o `config.php` não tem opção de porta). |
| Mensagem "Erro interno. Tente novamente." ao entrar ou ao carregar o painel | A API não conseguiu usar o banco. Confirme que o MySQL está iniciado, que o banco `painel_enade` existe, que `app/config/config.php` existe (senão, copie `config.example.php`) e que usuário e senha estão corretos. O detalhe aparece no log de erros do Apache/PHP. |
| Página em branco ou erro 404 | O nome da pasta na URL deve ser igual ao da pasta em `htdocs`, e a URL deve terminar em `/app/painel/`. |
| "Login ou senha inválidos." | Use `demo` / `demo123`. Se persistir, o `dados_iniciais.sql` não foi importado (rode a consulta de conferência da seção 4). |
| Banco não encontrado (`Unknown database`) | Importe `banco/estrutura.sql` (ele cria o banco) e depois `banco/dados_iniciais.sql`. |
| "O anexo deve ter no máximo 2 MB." mesmo com arquivo pequeno, ou envio recusado | Verifique `upload_max_filesize` e `post_max_size` no `php.ini` do XAMPP (mínimos de `2M` e `3M`), salve e reinicie o Apache. |
| Anexo não abre | Confirme que o arquivo existe em `app/uploads/` e que a ação tem anexo. Arquivos acima de 2 MB ou de tipos não aceitos são recusados no envio. |
| "Sua sessão expirou. Entre novamente." | Faça login novamente. |
| Reinstalar o banco do zero | Rode de novo `banco/estrutura.sql` e `banco/dados_iniciais.sql` (seção 4). Isso apaga os dados atuais e volta ao estado de demonstração. |

## 11. Demonstração em 8 minutos

1. Abrir a URL do sistema e entrar com `demo` / `demo123`.
2. Mostrar os filtros do recorte R09: trocar a oferta (O07 e O35) e a edição.
3. Apresentar os indicadores: conceito ENADE, conceito contínuo e participação.
4. Mostrar o histórico em tabela e o selo oficial/simulado de cada edição.
5. Mostrar o desempenho em barras, o ponto forte e o ponto de atenção.
6. Comentar duas observações sobre os dados (por exemplo, quais anos são oficiais e o que a série de O35 representa).
7. Criar uma ação de acompanhamento vinculada a uma oferta, editar e consultar os detalhes.
8. Enviar um anexo permitido (PDF, PNG ou JPG de até 2 MB) e abri-lo pela ação.
9. Mostrar uma validação (por exemplo, salvar sem título ou enviar um arquivo não aceito).
10. Reduzir a largura da janela para mostrar a tela em celular e tablet; excluir a ação criada e sair.
