# E-Commerce DIM0517 2026

[![Validação do PR](https://github.com/PauloFH/E-Commerce_DIM0517_2026/actions/workflows/validacao-pr.yml/badge.svg?event=pull_request)](https://github.com/PauloFH/E-Commerce_DIM0517_2026/actions/workflows/validacao-pr.yml)

Sistema simples de controle de produtos e estoque de uma loja virtual, feito para a disciplina de Gerência de Configuração e Mudanças (DIM0517) da UFRN.

## Participantes

Emanuel Kywal Pinto Cabral Filho e Paulo Roberto Fernandes Holanda

## Ferramentas necessárias

| Ferramenta | Versão | Para quê |
|---|---|---|
| [Git](https://git-scm.com) | qualquer recente | Versionamento e hook de pre-commit |
| [mise](https://mise.jdx.dev) | qualquer recente | Instala as versões abaixo a partir do `mise.toml` (recomendado) |
| JDK ([Temurin](https://adoptium.net)) | 25 | Backend |
| [Node.js](https://nodejs.org) | 24 | Nuxt e Vitest |
| [Bun](https://bun.sh) | 1.4.5 | Dependências e scripts do front |
| [just](https://just.systems) | 1.59 | Comandos do projeto |
| `unzip` | qualquer | O `mvnw` confere o Maven baixado (Linux, macOS e WSL) |
| [Docker](https://docs.docker.com/get-docker/) | com Compose v2 | `docker compose up`, os testes do adaptador PostgreSQL (Testcontainers) e a suíte da API (Hurl em container) |

Com o mise, depois de clonar:

```bash
mise trust
mise install
just instalar
```

Sem o mise, instale o JDK 25, o Node 24, o Bun 1.4.5 e o just pelo gerenciador do seu sistema, e deixe o JDK 25 no `JAVA_HOME` (o `mvnw` usa o Java de lá). O Maven não precisa ser instalado: o Maven Wrapper já vem no projeto.

## Comandos

Os comandos do dia a dia estão no `justfile` da raiz. O CI usa os mesmos comandos.

| Comando | O que faz |
|---|---|
| `just` | Lista os comandos |
| `just instalar` | Instala as dependências do front e ativa o hook de pre-commit (rode uma vez depois de clonar) |
| `just api` | Sobe a API em `http://localhost:8080` |
| `just front` | Sobe o front em `http://localhost:3000` |
| `just formatar` | Formata back e front (`formatar-back` e `formatar-front` fazem um lado só) |
| `just build` | Compila back e front sem rodar os testes, como o workflow Build (`build-back` e `build-front` fazem um lado só) |
| `just verificar` | Roda as checagens completas do projeto (`verificar-back` e `verificar-front` fazem um lado só) |
| `just testar` | Roda os testes do back e do front (`testar-back` e `testar-front` fazem um lado só) |
| `just testar-unitarios` | Roda os testes unitários dos serviços da camada de aplicação do back |
| `just testar-api [base]` | Roda por Docker (imagem do Hurl fixada) a suíte de `testes-api/` contra uma API já no ar (padrão `http://localhost:8080`) e grava o relatório JUnit em `testes-api/relatorio/junit.xml`. No Docker Desktop (macOS e Windows) precisa da rede host habilitada. Cada execução cadastra os mesmos códigos, então use uma instância de teste com armazenamento vazio |
| `just testar-pipeline` | Testa o `scripts/proxima-rel.sh`, que calcula a próxima tag `rel`, em repositórios temporários, e o comando forçado do deploy (`scripts/deploy-producao.sh`). Precisa de `jq`; no Windows, do Git Bash |
| `just qualidade [arquivo]` | Roda o PMD (back) e o ESLint (front) e grava os achados em `arquivo` (padrão `quality.txt`, na raiz); não falha quando há achados. No Windows precisa do Git Bash |

## Backend

O backend é feito em Spring Boot 4 e usa o Java 25; no Windows, o `just` chama o `mvnw.cmd`. Para subir a API:

```bash
just api
```

A API abre em `http://localhost:8080`, sem banco ou Docker. A primeira execução baixa o Maven e as dependências, então precisa de acesso à internet.

- Swagger UI: http://localhost:8080/swagger-ui/index.html
- OpenAPI JSON: http://localhost:8080/v3/api-docs

Outros comandos úteis: `just verificar-back` compila, roda os testes e confere a formatação e a cobertura mínima; `just formatar-back` formata o código; e `./mvnw javadoc:javadoc -Ddoclint=all`, dentro de `backend/ecommerce`, gera o Javadoc em `target/reports/apidocs/index.html`.

## Arquitetura

Cada pacote imediatamente abaixo de `br.ufrn.imd.ecommerce` representa um módulo do Spring Modulith. Os testes verificam as fronteiras entre os módulos e as dependências entre camadas (ver [Padrões do projeto](#padrões-do-projeto)).

```text
produto/
  dominio/
    modelo/         Produto imutável; somente Java
    excecao/        Exceções de negócio com chaves e argumentos
  aplicacao/
    dto/            Entradas com Jakarta Validation
    porta/          Contrato ProdutoRepository
    servico/        Casos de uso de produto
  adaptador/
    api/            Interface Swagger e controller
      dto/
        requisicao/ Corpos HTTP de entrada
        resposta/   Representações HTTP de saída
      mapper/       Conversões MapStruct
    memoria/        Implementação volátil de ProdutoRepository
    postgres/       Implementação durável de ProdutoRepository (profile postgres)
  config/           Composição dos beans Spring
  estoque/         BaixaDeEstoque e ItemBaixado, contratos públicos para venda
  EstoqueEntrou e EstoqueSaiu  Eventos públicos de estoque
venda/
  dominio/excecao/  Exceção de negócio da venda
  aplicacao/
    dto/            Entradas com Jakarta Validation e resultado da venda
    servico/        VendaService: valida, agrupa por código e baixa o estoque de uma vez
  adaptador/api/    Interface Swagger, controller, DTOs HTTP e mapper MapStruct
  config/           Composição dos beans Spring
auditoria/
  AuditoriaListener  Consumidor dos eventos de estoque e venda
  registro/        Modelo e armazenamento dos movimentos
compartilhado/
  api/             Handler global e schema de erro do OpenAPI
  config/          Jackson, idioma e transações em memória
  evento/          Porta de publicação e adaptador Spring
  ExcecaoNegocio   Exceção-base de negócio
```

O serviço não depende de Spring, HTTP ou armazenamento concreto. Recebe `ProdutoRepository` e `jakarta.validation.Validator` no construtor e executa validações também em chamadas diretas, sem contexto Spring. Fora do Spring, `new ProdutoService(new ProdutoRepositoryEmMemoria())` usa o Validator padrão do Jakarta Validation.

Os DTOs HTTP são convertidos em entradas da aplicação pelo MapStruct; não são compartilhados com o serviço. Mappings HTTP e documentação Swagger ficam em `ProdutoApi`; `ProdutoController` implementa esse contrato. O domínio contém somente `codigo` (`Integer`), `preco` (`BigDecimal`), `estoque` (`Integer`), `tipo` (`TipoProduto`) e `pontuacao` (`Integer`, nula fora do Destaque). O construtor completo de `Produto` recusa tipo nulo, `DESTAQUE` sem pontuação ou com pontuação negativa e qualquer produto fora do Destaque com pontuação.

## Contrato HTTP

O código e as quantidades de entrada, saída e venda devem ser positivos. O preço pode ser zero e não pode ser negativo. O cadastro recebe código, preço e, opcionalmente, `tipo` (`NORMAL`, o padrão, `DESTAQUE` ou `IMPORTADO`) e `estoque` (inteiro não negativo, com padrão zero quando ausente ou nulo). Estoque inicial negativo responde 400 sem criar o produto. Estoque inicial positivo gera um movimento de entrada na auditoria. Um `tipo` desconhecido responde 400, inclusive número ou texto numérico como `1` e `"1"`. O produto `DESTAQUE` nasce com `pontuacao` 10. Produtos `NORMAL` e `IMPORTADO` têm `pontuacao` nula. Valores monetários são expressos em reais; estoque e quantidade em unidades inteiras. Campos inteiros JSON não aceitam decimais, strings ou booleanos, mesmo strings numéricas como `"10"`; o `preco` também não aceita strings nem booleanos, como `"59.90"`.

| Operação | Entrada | Sucesso | Erros |
|---|---|---|---|
| `POST /loja/produto` | `codigo`, `preco`, `tipo` e `estoque` opcionais | 201 com `codigo`, `preco`, `estoque`, `tipo`, `pontuacao` | 400, 409 |
| `GET /loja/produto/reajuste` | `taxa` opcional na query | 200 com os preços vigentes ou a prévia dos importados, em ordem crescente de código | 400 |
| `PUT /loja/produto/reajuste` | `taxa` percentual positiva | 200 com os preços anteriores e gravados dos importados, em ordem crescente de código | 400 |
| `GET /loja/produto/{codigo}/estoque` | Código na rota | 200 com `codigo`, `estoque`, `tipo` e `pontuacao` (nula para `NORMAL` e `IMPORTADO`), sem `preco` | 400, 404 |
| `PUT /loja/produto/{codigo}/entrada` | `quantidade` | 200 com `codigo`, `estoque` atualizado | 400, 404 |
| `PUT /loja/produto/{codigo}/saida` | `quantidade` | 200 com `codigo`, `estoque` atualizado | 400, 404, 409 |
| `POST /loja/venda` | `itens`: lista de `codigo`, `quantidade` | 201 com `total` e `itens` (`codigo`, `quantidade`, `subtotal`, `estoque`, `pontuacao`) | 400, 404, 409 |

O reajuste aplica `preço × (1 + taxa / 100)` a todos os importados cadastrados, inclusive sem estoque. O cálculo arredonda para duas casas com `HALF_UP`. A V6 amplia o CHECK de tipo do PostgreSQL para permitir importados. O GET sem taxa devolve o preço vigente em ambos os campos de preço. Com taxa, calcula a prévia sem gravar. O PUT executa o reajuste em lote: se a taxa for inválida ou algum preço passar do limite de `NUMERIC(12,2)`, responde 400 sem alterar o lote. Cada PUT bem-sucedido reaplica a taxa. Sem importados, as duas rotas retornam `[]`.

Por exemplo, `PUT /loja/produto/reajuste` com `{"taxa": 10.5}` transforma o preço de R$ 200,00 em R$ 221,00 e devolve `[{"codigo":321,"precoAnterior":200.00,"preco":221.00}]` quando há apenas esse importado.

```bash
curl -i http://localhost:8080/loja/produto \
  -H 'Content-Type: application/json' \
  -d '{"codigo":123,"preco":59.90,"estoque":20}'

curl http://localhost:8080/loja/produto/123/estoque

curl -X PUT http://localhost:8080/loja/produto/123/entrada \
  -H 'Content-Type: application/json' \
  -d '{"quantidade":10}'

curl -X PUT http://localhost:8080/loja/produto/123/saida \
  -H 'Content-Type: application/json' \
  -d '{"quantidade":10}'
```

```bash
curl -i http://localhost:8080/loja/venda \
  -H 'Content-Type: application/json' \
  -d '{"itens":[{"codigo":123,"quantidade":2},{"codigo":456,"quantidade":1}]}'
```

Com os produtos 123 (R$ 59,90, estoque 15) e 456 (R$ 69,90, estoque 8), a venda acima responde 201, sem `Location`:

```json
{"total":189.70,"itens":[{"codigo":123,"quantidade":2,"subtotal":119.80,"estoque":13,"pontuacao":null},{"codigo":456,"quantidade":1,"subtotal":69.90,"estoque":7,"pontuacao":null}]}
```

A venda baixa o estoque de cada item e calcula `subtotal = preço × quantidade` e `total = Σ subtotal`, em reais com duas casas (arredondamento `HALF_EVEN`). Na mesma operação atômica da baixa, cada produto `DESTAQUE` vendido ganha `quantidade / 10` pontos (divisão inteira: 54 unidades dão 5 pontos e 9 não dão nenhum; as repetições do mesmo código são somadas antes da conta). A venda recusada não pontua. Cada item da resposta traz a `pontuacao` resultante do produto, nula para `NORMAL` e `IMPORTADO`. A venda é atômica: se qualquer item for inválido (lista ausente ou vazia, campo ausente, `"abc"`, `2.5`, quantidade ou código menor ou igual a zero), o produto não existir (404) ou a quantidade passar do estoque (409, corpo `{"erro": "Estoque insuficiente para o produto 123"}` com o código do primeiro item sem estoque, na ordem recebida), nenhum estoque muda. Itens com o mesmo código têm as quantidades somadas e aparecem uma única vez na resposta, na ordem da primeira aparição. Erros de validação trazem `erros[].campo` com a linha, como `itens[1].quantidade`. A venda não é idempotente: repetir a chamada baixa o estoque novamente. O módulo `venda` usa somente `BaixaDeEstoque`, contrato público de `produto.estoque`; `ProdutoService` implementa essa interface e a baixa de todos os itens ocorre em uma única chamada ao repositório.

Reposição e saída não são idempotentes. Cada chamada soma ou subtrai novamente. Nem a saída nem a venda deixam o estoque negativo. Retirar 10 unidades de um estoque de 5, por exemplo, retorna 409 com o corpo `{"erro": "Estoque insuficiente para o produto 123"}` e o estoque continua 5; retirar exatamente 5 é permitido e zera o estoque. Esse é o único erro fora do formato Problem Detail, e a frase é sempre em português, qualquer que seja o `Accept-Language`. A reposição soma ao saldo registrado; estoque acima de `2147483647` retorna 400 (`produto.estoque.limite.excedido`) sem alteração. Código duplicado retorna 409 sem sobrescrever; código ausente retorna 404.

O `GlobalHttpExceptionHandler` centraliza os erros de todos os módulos. As exceções de domínio estendem `ExcecaoNegocio`, contrato público em Java puro de `compartilhado`, e o handler converte suas categorias em status HTTP sem acessar o interior de produto.

Erros usam `application/problem+json`, com `type: about:blank`, `title`, `status`, `detail` e `instance` (caminho da requisição). `title` e `detail` vêm traduzidos; `codigoErro` traz a chave estável da mensagem (por exemplo `produto.nao.encontrado`), para o cliente reagir sem depender do texto. Exceções de negócio incluem `argumentos`; validações incluem `erros`, ordenado por campo e chave, com `campo`, `chave` e `mensagem` (traduzida), sem publicar valores rejeitados. No OpenAPI esse formato aparece como o schema `Problema`. O cabeçalho `Accept-Language` seleciona português brasileiro (`pt-BR`) ou inglês (`en`); sem idioma compatível, a API usa português brasileiro. As mensagens ficam em `messages.properties` e `messages_en.properties`, e um teste garante que toda chave usada no código existe nos dois arquivos.

## Armazenamento

`ProdutoRepository` define consulta, inserção sem sobrescrita, soma e subtração atômicas baixa em lote para vendas e reajuste em lote para importados. A baixa em lote soma, na mesma operação, `quantidade / 10` pontos a cada `DESTAQUE` e retorna um `ResultadoBaixa`: `Baixado` com os produtos atualizados (estoque e pontuação), `ProdutoInexistente` ou `EstoqueInsuficiente` (com o estoque disponível). A subtração individual (saída) só aplica se o estoque cobrir a quantidade; senão lança `EstoqueInsuficienteException` sem alterar nada. Se algum código não existe, esse resultado prevalece sobre estoque insuficiente; em ambos nada é alterado. Mapa vazio retorna `Baixado` sem itens. A porta recebe produtos válidos, códigos positivos, quantidades positivas e nenhum valor nulo.

Há dois adaptadores. O padrão é o **em memória**: usa um único monitor em todas as operações, inclusive leituras, impedindo observar uma baixa parcial, e substitui produtos imutáveis a cada atualização. Os dados são perdidos ao reiniciar e cada instância da API possui seu próprio estoque.

O adaptador **PostgreSQL** é ativado pelo profile `postgres` e guarda os dados de forma durável e compartilhada entre instâncias. O Flyway (`src/main/resources/db/migration`) cria a tabela `produto` (`codigo`, `preco`, `estoque`, `tipo`, `pontuacao`) quando a API sobe. A V4 removeu os `CHECK` de estoque não negativo de `produto` e `movimento_estoque`, deixando essa regra com a aplicação. A V5 exige pontuação não negativa para `DESTAQUE` e `NULL` nos demais tipos. A V7 permite preço zero com `CHECK (preco >= 0)`. A consistência fica com o banco, sem lock na aplicação nem coluna de versão. A inserção usa `ON CONFLICT DO NOTHING`. A entrada executa um único `UPDATE ... RETURNING` e o estouro do `integer` vira `ArithmeticException`. A saída executa um único `UPDATE ... SET estoque = estoque - ? WHERE codigo = ? AND estoque >= ? RETURNING estoque`. Quando nenhuma linha é alterada, a existência do produto distingue 404 de 409. Na venda, `SELECT ... ORDER BY codigo FOR UPDATE` trava os produtos na mesma transação e evita deadlocks entre baixas em ordens diferentes. O resultado é decidido na ordem do mapa recebido. Cada baixa executa `UPDATE ... RETURNING estoque, pontuacao`, que baixa o estoque e soma a pontuação de `DESTAQUE` via `CASE WHEN tipo = 'DESTAQUE'`, até `Integer.MAX_VALUE`. A pontuação devolvida vem do banco. Uma venda recusada preserva o estoque e a pontuação.

Sem o profile, a API sobe sem datasource e não abre conexão com banco. A mesma suíte de testes (`ProdutoRepositoryContrato`) roda contra os dois adaptadores; o do PostgreSQL usa Testcontainers (`postgres:18-alpine`) e por isso exige o Docker rodando.

### Auditoria de estoque

Entradas, saídas e vendas concluídas publicam eventos de domínio. O módulo `auditoria` processa os eventos depois da confirmação da operação, registra código, quantidade em unidades, estoque resultante e instante em UTC, e escreve os movimentos no log em nível INFO. A venda gera um movimento por código, somando as quantidades repetidas. Operações recusadas não publicam eventos.

Cada evento nasce com um identificador único (UUID) e com o instante da operação, preenchidos pelo serviço com um `Clock` injetável (UTC por padrão). O movimento guarda esse instante, e não o do processamento, então a ordem do histórico é a das operações mesmo com reprocessamento. A entrega dos eventos é de pelo menos uma vez, por isso o registro é idempotente: um movimento é identificado por evento e código, e reprocessar um evento já registrado não duplica nada, em memória e no PostgreSQL. O histórico em memória é devolvido na ordem dos instantes, e o log INFO só mostra o movimento gravado agora, não o repetido. Eventos gravados antes dessa mudança chegam sem id e sem instante; nesses casos a auditoria usa um UUID novo, para duas operações iguais não virarem um movimento só, e o instante do processamento.

No perfil padrão, o histórico fica em memória e o processamento é de melhor esforço. Tanto o histórico quanto a entrega de eventos dependem da instância em execução.

No perfil `postgres`, o estoque e o registro da publicação (`event_publication`) são gravados na mesma transação. A auditoria grava todos os movimentos de uma operação em `movimento_estoque` e conclui a publicação em uma segunda transação. Se essa etapa falhar, a alteração do estoque continua confirmada e a publicação pendente é reenviada quando a aplicação reiniciar. As tabelas são criadas pela migration V2 do Flyway. A V3 acrescenta `evento_id` a `movimento_estoque`, com `UNIQUE (evento_id, codigo)` e o registro feito com `INSERT ... ON CONFLICT DO NOTHING`; as linhas já existentes recebem um id gerado pelo banco. O histórico está disponível no banco e no log.

### Docker Compose

```bash
docker compose up --build
```

Sobe o PostgreSQL, a API com o profile `postgres` e o front. O front fica em `http://localhost:3000` e a API em `http://localhost:8080`; os dados ficam no volume `dados-banco` e sobrevivem a reiniciar a API (`docker compose restart api`) e a `docker compose down`. Para apagar também os dados, use `docker compose down -v`.

Portas e credenciais, todas de desenvolvimento, podem ser trocadas por variáveis de ambiente:

| Variável | Padrão | Uso |
|---|---|---|
| `API_PORTA` | `8080` | Porta da API no host |
| `FRONT_PORTA` | `3000` | Porta do front no host |
| `BANCO_PORTA` | `5432` | Porta do PostgreSQL no host |
| `BANCO_USUARIO` | `kompraki` | Usuário do banco |
| `BANCO_SENHA` | `kompraki` | Senha do banco |

Para rodar a API fora do Docker contra um banco local, suba só o banco com `docker compose up -d banco`, exporte `SPRING_DATASOURCE_USERNAME` e `SPRING_DATASOURCE_PASSWORD` com os valores de `BANCO_USUARIO` e `BANCO_SENHA` (os padrões estão no `docker-compose.yml`; o `application.properties` guarda só a URL local) e rode `SPRING_PROFILES_ACTIVE=postgres just api`. Venda, listagem, edição e exclusão não estão incluídas nesta entrega.

## Frontend

O front é feito em Nuxt 4 e usa o [Bun](https://bun.sh) 1.4. Para subir em modo de desenvolvimento:

```bash
just instalar
just front
```

Sem o Bun, `npm install` e `npm run dev` dentro de `frontend/` também funcionam.

A loja abre em `http://localhost:3000`.

As chamadas a `/loja/**` são repassadas pelo próprio servidor do front para a API em `http://localhost:8080`; para apontar para outro endereço, defina a variável `NUXT_API_BASE`.

Outros comandos úteis: `just verificar-front` roda o lint (padrão e formatação), a checagem de tipos, os testes e o build de produção em `frontend/.output/`; `just formatar-front` corrige o que o lint consegue.

## Padrões do projeto

O workflow **Build** (`.github/workflows/build.yml`) roda a cada push numa branch `feature/**`: baixa as dependências e compila back e front, sem rodar os testes, para dar um retorno rápido antes do PR. Os jobs dele se chamam `Build · Backend` e `Build · Frontend`, diferentes dos checks obrigatórios do PR, então um push na feature não libera merge.

O workflow **Validação do PR** (`.github/workflows/validacao-pr.yml`) roda ao abrir, reabrir ou atualizar com novos commits um PR destinado à `develop`. Os jobs `Validação · Backend` e `Validação · Frontend` são os checks obrigatórios da `develop`.

Se a `develop` estiver no commit `D` e a feature no commit `F`, o GitHub combina os dois em um commit temporário `M` quando o PR pode ser integrado. No PR nº 123, a referência desse commit é `refs/pull/123/merge`. A `develop` continua em `D` até o merge efetivo. Os dois jobs usam `github.sha` para baixar `M` e registram no log a referência do PR e o SHA da árvore de arquivos testada. Um novo push na feature gera outra combinação e dispara a validação novamente.

Depois do merge, compare o SHA da árvore no log com o resultado de `git rev-parse '<SHA_DO_COMMIT_INTEGRADO>^{tree}'`, substituindo o marcador pelo SHA do commit que integrou o PR à `develop`. Se os valores forem iguais, o conteúdo versionado é o mesmo.

Depois de baixar as dependências e compilar, o backend roda `just testar-unitarios` para testar os serviços isoladamente. Os testes das regras da versão 1 ficam numa classe por operação, chamando o service direto, sem Spring e sem a API: `CadastrarProdutoTests`, `ConsultarEstoqueTests`, `EntradaEstoqueTests` e `SaidaEstoqueTests` (em `produto/aplicacao/servico`) e `VendaTests` (em `venda/aplicacao/servico`). O Produto Destaque da versão 1.1 tem `ProdutoDestaqueTests` e `VendaDestaqueTests`. No log, cada classe aparece com o nome da operação, como "Versão 1 · Saída de Estoque". O frontend roda `just verificar-front` depois do build. Localmente, `just verificar-back` roda a suíte completa do backend, confere a formatação e verifica a cobertura. `just verificar` executa as checagens completas dos dois lados.

O workflow **Tag de build** (`.github/workflows/tag-build.yml`) publica uma tag leve no commit que integra um PR de `feature/` à `develop`. Por exemplo, `feature/29-marcar-config-integrada` gera `build-29-marcar-config-integrada`. Se a mesma branch for integrada novamente, a tag `build-*` passa a apontar para o novo commit integrado. As tags `rc-*` identificam releases.

O workflow **Validação de RC** (`.github/workflows/validacao-rc.yml`) roda no push de uma tag `rc-X.Y.Z` (por exemplo `rc-1.0.0` e `rc-1.0.1`); o filtro exige os três números, então a `rc-1.1` antiga e as tags `build-*` não disparam. Ele valida a versão marcada:

- **Origem da tag:** falha se o commit da tag não estiver em nenhuma `origin/release/*`. Estar também na `develop` não é erro.
- **Backend e Frontend:** repetem as etapas da Validação do PR (dependências, build e testes unitários no back; dependências, build e `just verificar-front` no front). Os jobs se chamam `RC · Backend` e `RC · Frontend`, diferentes dos checks obrigatórios da `develop`.
- **Qualidade:** roda `just qualidade` e publica o relatório como artefato `quality-<tag>.txt` (por exemplo `quality-rc-1.0.0.txt`), mesmo quando a análise aponta problemas. O PMD usa as regras de `backend/ecommerce/pmd-regras.xml` só em modo relatório, fora do `just build-back` e do `just verificar-back`.

O workflow só falha por build, por testes ou por tag fora de uma `release/*`; os achados do PMD e do ESLint não reprovam a RC.

O workflow **Validação de produção** (`.github/workflows/validacao-producao.yml`) roda ao abrir, reabrir ou atualizar um PR destinado à `main`. Só `release/*` e `hotfix/*` podem chegar à `main`, e os jobs são:

- **Produção · Origem:** falha na hora se a branch de origem do PR não começar com `release/` nem com `hotfix/`.
- **Produção · Backend e Produção · Frontend:** repetem as etapas da Validação de RC, sem a análise de qualidade.
- **Produção · API:** gera a imagem do `backend/ecommerce/Dockerfile`, sobe o container (armazenamento em memória), espera a API responder por 120 segundos (mais a última tentativa, de até 7 segundos) e roda `just testar-api`. O relatório JUnit é publicado como artefato `relatorio-testes-api`, e os logs do container aparecem se algo falhar.
- **Produção · Resultado:** só passa se todos os outros terminaram com `success`. Quando um job falha, os que dependem dele ficam *skipped*, e o GitHub conta check pulado como aprovado. Por isso o check obrigatório da `main` é este, e não os jobs individuais.

A suíte da API fica em `testes-api/`, com um arquivo [Hurl](https://hurl.dev) por endpoint (`cadastrar-produto`, `consultar-estoque`, `entrada-estoque`, `saida-estoque` e `venda`) e códigos de produto próprios em cada um, para não depender da ordem. Para rodar local: `docker build -t kompraki-api:local backend/ecommerce`, `docker run -d --rm --name api-teste -p 8080:8080 kompraki-api:local` e `just testar-api`.

O workflow **Marcação da release** (`.github/workflows/marcacao-release.yml`) roda quando um PR para a `main` é fechado, mas o job só executa se houve merge; PR fechado sem merge não marca nada. Ele cria uma tag anotada `rel-X.Y.Z` no commit de merge e a publica, e o resumo da execução mostra a tag anterior, a nova e o commit. O número vem do `scripts/proxima-rel.sh`:

- PR de `release/*`: `rel-X.(Y+1).0`, a partir da maior tag `rel` existente;
- PR de `hotfix/*`: `rel-X.Y.(Z+1)`;
- sem nenhuma tag `rel`: `rel-1.0.0`, venha o PR de onde vier (release ou hotfix).

A maior tag é achada pela ordem numérica, então `rel-1.10.0` vale mais que `rel-1.9.0`. Só entram tags no formato `rel-<n>.<n>.<n>`, e qualquer outra origem é erro. Os merges são serializados (`concurrency` sem cancelar) para dois merges seguidos não calcularem a mesma tag. A ruleset da `main` só aceita merge commit, e é nele que a tag cai. Reexecutar o workflow não cria outra tag: se o commit de merge já tem uma `rel`, ele só avisa, e o token de escrita só chega ao passo do push.

A sequência que mostra os três workflows juntos está registrada na issue #32: um push numa feature (Build verde); um PR para a `develop` com uma regra do service quebrada de propósito (Validação do PR vermelho na etapa "Testes unitários" e merge bloqueado); a correção na mesma branch (Validação do PR verde, merge liberado); e o merge, que cria a tag `build-32-demonstracao-workflows`.

- **Camadas:** em cada módulo, `dominio` e `aplicacao` são Java puro e não conhecem os adaptadores; o `adaptador.api` fala só com o service, nunca com o repositório. Um módulo só usa o que outro expõe. Quem garante isso são o ArchUnit e o Spring Modulith, no `ArquiteturaTests`.
- **Cobertura:** cada pacote de `dominio` e `aplicacao` precisa de 80% de linhas e de ramos cobertos (JaCoCo). `just verificar-back` gera o relatório em `backend/ecommerce/target/site/jacoco/index.html`.
- **Documentação dos módulos:** durante `just verificar-back`, o `Documenter` do Modulith gera os diagramas C4/PlantUML e o canvas de cada módulo em `backend/ecommerce/target/spring-modulith-docs`.
- **Formatação:** Java no google-java-format (estilo AOSP, 4 espaços, imports sem `*`), conferido pelo Spotless; front no ESLint Stylistic; o resto segue o `.editorconfig`.
- **Hook de pre-commit:** formata os arquivos do commit e barra o que não tem correção automática. O `just instalar` ativa o hook.
- **Branches:** GitFlow com `main`, `develop`, `feature/<nº>-...` (inclusive para correções), `release/<X.Y>` e `hotfix/...`, sempre com o número da issue no nome, e nenhuma branch é apagada.
- **Estabilização:** toda estabilização começa com a `release/<X.Y>`, criada da `develop` mais atual. O primeiro commit dela fixa a versão e recebe a tag `rc-<X.Y>.0`. Cada correção sai de uma `feature/<nº>-...` criada da release e entra nela por PR. Depois do merge, a correção ganha a próxima tag `rc-<X.Y>.<n>` e volta para a `develop` por uma `feature/<nº>-integra-rc-...` criada da `develop`, que recebe o merge da release. A release nunca recebe a `develop`, nem pelo botão "Update branch". As funcionalidades da versão seguinte continuam na `develop`.
- **Commits:** `gitmoji tipo(escopo): descrição (#nº)`, com escopo `backend` ou `frontend` quando a mudança é de um lado só. Exemplo: `:sparkles: feat(backend): saída de estoque (#8)`.

## Produção

A loja responde em [kompraki.com.br](https://kompraki.com.br) e roda no cluster k3s, no namespace `kompraki`. A api e o front ficam numa VM pequena (amd64, `conta2-micro-1`), e o banco é o PostgreSQL compartilhado do cluster (`banco/pg`, banco e usuário `kompraki`, com backup contínuo). O Nuxt encaminha `/loja/**` para a API pelo Service `api` do cluster (`NUXT_API_BASE=http://api:8080`, o mesmo nome do Compose). O HTTPS entra pela entrada única do cluster (Traefik no namespace `entrada`, Ingress `kompraki` no repositório `infra-k3s`).

O cluster segue o branch `producao` deste repositório pelo Flux. Esse branch só tem a pasta `k8s/`: os Deployments e Services ([k8s/kompraki.yaml](k8s/kompraki.yaml)) e o [k8s/kustomization.yaml](k8s/kustomization.yaml), que fixa a tag e o digest de cada imagem. O resto do namespace (o Namespace com Pod Security `restricted`, as políticas `kompraki-imagem-propria` e `kompraki-deploy-so-imagem`, as contas `kompraki-deploy` e `flux`) fica no `infra-k3s`, em `apps/kompraki/`; o Secret `kompraki-banco` (`SPRING_DATASOURCE_*`) é criado na VPS, nunca no git. A política `kompraki-imagem-propria` só aceita imagens `ghcr.io/paulofh/kompraki-*`, volumes temporários e nada privilegiado.

O [W7](.github/workflows/deploy-producao.yml) roda a partir de `develop` depois que o W6 publica uma tag com sucesso. O W7 seleciona a maior `rel-X.Y.Z`, compila as imagens arm64 a partir do commit da tag e roda `just testar-api` com PostgreSQL descartável (o `compose.producao.yml` só serve para essa validação). Depois publica no GHCR as imagens para **amd64 e arm64**. Os deploys são serializados.

O job `deploy` espera a aprovação no ambiente `producao`. Aprovado, ele:

1. confere que a tag ainda aponta para as imagens que o W7 publicou e que as duas têm a versão linux/amd64;
2. grava a tag e o digest das duas imagens no `k8s/kustomization.yaml` e avança o `producao` (só em fast-forward) com um commit `deploy: kompraki rel-X.Y.Z` que tem só a pasta `k8s/` da `develop` do W7. As rulesets da `develop` e da `main` exigem PR, então o registro do que está no ar fica só no `producao`;
3. pela chave de deploy, roda `esperar <digest-api> <digest-front>` na VPS ([scripts/deploy-producao.sh](scripts/deploy-producao.sh), comando forçado que só lê o cluster): espera até 10 minutos o Flux aplicar, os pods rodarem esses digests e a loja responder no front e numa consulta de estoque por HTTPS.

Um merge na `develop` não muda o cluster: uma mudança em `k8s/` só vai ao ar no próximo deploy aprovado, junto com as imagens da tag. Não aplique `k8s/` à mão: o Flux é o dono desses objetos e desfaz a mudança feita só no cluster.

### Configuração da VPS

A conta de deploy é `kompraki-deploy`, sem senha e sem `sudo`, com `kubectl`, `bash`, `curl` e `jq`. O kubeconfig `~/.kube/kompraki-deploy.yaml` usa o token da conta `kompraki-deploy`, que o `esperar` usa só para ler os Deployments e os pods do namespace. Instale `scripts/deploy-producao.sh` em `/srv/kompraki/scripts/` e registre um par de chaves exclusivo para o W7 no `authorized_keys` de `kompraki-deploy`:

```text
restrict,command="/usr/bin/bash /srv/kompraki/scripts/deploy-producao.sh" ssh-ed25519 CHAVE_PUBLICA_DO_W7
```

Em **Settings → Environments → producao** ficam os segredos `DEPLOY_HOST` e `DEPLOY_SSH_KEY`; `DEPLOY_USER=kompraki-deploy` e `DEPLOY_KNOWN_HOSTS` (a linha completa de `known_hosts` do host, conferida contra a impressão digital fornecida pelo administrador) são variáveis do repositório. Os pacotes `ghcr.io/paulofh/kompraki-api` e `ghcr.io/paulofh/kompraki-front` são públicos: o cluster baixa sem credencial.

### Reimplantar ou voltar uma versão

Em **Actions → Deploy de produção → Run workflow**, selecione `develop` e informe a tag. O equivalente pelo terminal é:

```bash
gh workflow run deploy-producao.yml --ref develop -f tag=rel-1.0.0
```

O W7 recompila e republica as imagens da tag, e o deploy grava os novos digests no `producao`. Se o `esperar` falhar, o `producao` já foi avançado e o Flux continua tentando aplicar: veja a Kustomization `kompraki/kompraki` no cluster e, para voltar, rode o W7 com a tag anterior. Reexecutar o job `deploy` só repete o `esperar` (o `producao` já tem aquele `k8s/`). Confira a compatibilidade das migrações com a versão anterior, pois o rollback troca só as imagens.

Rode `bash scripts/deploy-producao.test.sh` (ou `just testar-pipeline`) para testar o comando forçado localmente.
