set windows-shell := ["powershell.exe", "-NoLogo", "-Command"]

mvnw := if os_family() == "windows" { ".\\mvnw.cmd" } else { "./mvnw" }

# lista os comandos
default:
    @just --list --unsorted

# instala as dependências do front e ativa o hook de pre-commit
[working-directory: 'frontend']
instalar *opcoes:
    bun install {{ opcoes }}
    git config core.hooksPath .githooks

# sobe a API em http://localhost:8080
[working-directory: 'backend/ecommerce']
api:
    {{ mvnw }} spring-boot:run

# sobe o front em http://localhost:3000
[working-directory: 'frontend']
front:
    bun run dev

# formata o back (Spotless) e o front (ESLint)
formatar: formatar-back formatar-front

# formata só o back
[working-directory: 'backend/ecommerce']
formatar-back:
    {{ mvnw }} spotless:apply

# formata só o front
[working-directory: 'frontend']
formatar-front:
    bun run lint:fix

# baixa as dependências do back (as do front vêm do `just instalar`)
[working-directory: 'backend/ecommerce']
dependencias-back:
    {{ mvnw }} -B dependency:resolve

# compila back e front, sem rodar os testes
build: build-back build-front

# compila e empacota o back, sem rodar os testes
[working-directory: 'backend/ecommerce']
build-back:
    {{ mvnw }} -B -DskipTests package

# build de produção do front
[working-directory: 'frontend']
build-front:
    bun run build

# roda tudo o que o CI roda
verificar: verificar-back verificar-front

# formatação, testes, arquitetura e cobertura do back
[working-directory: 'backend/ecommerce']
verificar-back:
    {{ mvnw }} verify

# lint, tipos, testes e build do front
[working-directory: 'frontend']
verificar-front:
    bun run lint
    bun run typecheck
    bun run test
    bun run build

# testes do back e do front
testar: testar-back testar-front

# testes do back
[working-directory: 'backend/ecommerce']
testar-back:
    {{ mvnw }} test

# roda apenas os testes unitários da camada de aplicação do back
[working-directory: 'backend/ecommerce']
testar-unitarios:
    {{ mvnw }} -B "-Dtest=**/aplicacao/**/*Tests" test

# análise estática (PMD no back, ESLint no front) gravada em um arquivo da raiz; não falha com achados (no Windows precisa do Git Bash)
[script("bash")]
qualidade $arquivo="quality.txt":
    saida="$PWD/$arquivo"
    {
        echo "== PMD (backend) =="
        rm -f backend/ecommerce/target/pmd.txt
        codigo=0
        # compila antes: sem as classes o PMD perde a resolução de tipos e acha menos
        (cd backend/ecommerce && ./mvnw -B -q compile pmd:pmd -Dformat=txt) 2>&1 || codigo=$?
        { cat backend/ecommerce/target/pmd.txt 2>/dev/null || true; } | sed "s|$PWD/||"
        echo "Código de saída: $codigo"
        echo
        echo "== ESLint (frontend) =="
        codigo=0
        (cd frontend && bun run lint) 2>&1 || codigo=$?
        echo "Código de saída: $codigo"
    } > "$saida"
    echo "Relatório gravado em $arquivo"

# testes do front
[working-directory: 'frontend']
testar-front:
    bun run test

# roda a suíte de testes da API (Hurl) contra uma API já no ar e grava o relatório JUnit
# Hurl em container: a imagem traz as dependências; o binário pede a libxml2.so.2, ausente no Ubuntu 26.04
# no Unix o container roda com o usuário local, senão o relatório fica com dono root no repositório
[unix]
testar-api base="http://localhost:8080":
    docker run --rm --user "$(id -u):$(id -g)" --network host -v "{{ justfile_directory() }}/testes-api:/testes-api" ghcr.io/orange-opensource/hurl:8.1.0 --test --glob "/testes-api/*.hurl" --variable {{ quote("base=" + base) }} --report-junit /testes-api/relatorio/junit.xml

# roda a suíte de testes da API (Hurl) contra uma API já no ar e grava o relatório JUnit
[windows]
testar-api base="http://localhost:8080":
    docker run --rm --network host -v "{{ justfile_directory() }}/testes-api:/testes-api" ghcr.io/orange-opensource/hurl:8.1.0 --test --glob "/testes-api/*.hurl" --variable {{ quote("base=" + base) }} --report-junit /testes-api/relatorio/junit.xml

# testa o script que calcula a próxima tag rel e o comando forçado do deploy (precisa de bash e jq;
# no Windows, o Git Bash)
testar-pipeline:
    bash scripts/proxima-rel.test.sh
    bash scripts/deploy-producao.test.sh
