#!/usr/bin/env bash
# Exercita o comando forçado da VPS (scripts/deploy-producao.sh) sem cluster, rede ou acesso ao
# ambiente de produção: kubectl, curl e sleep falsos; o jq é o de verdade.
set -euo pipefail

script="$(cd "$(dirname "$0")" && pwd)/deploy-producao.sh"
raiz=$(mktemp -d)
trap 'rm -rf -- "$raiz"' EXIT
mkdir "$raiz/bin"

# O cluster visto pela conta kompraki-deploy: a imagem de cada Deployment, o rollout e os pods
# (nome=imageID). PODS_<PARTE>_ANTES é o que os pods mostram nas primeiras TROCA_EM leituras (o Flux
# ainda não aplicou). Qualquer escrita (set image, apply, scale, delete...) não é do script e falha.
cat > "$raiz/bin/kubectl" <<'BASH'
#!/usr/bin/env bash
set -eu
printf 'kubectl %s\n' "$*" >> "$HOME/comandos"
case "$*" in
    *' get deploy api -o '*) echo "${IMAGEM_API:-ghcr.io/paulofh/kompraki-api:rel-1.1.0}" ;;
    *' get deploy front -o '*) echo "${IMAGEM_FRONT:-ghcr.io/paulofh/kompraki-front:rel-1.1.0}" ;;
    *' get deploy api front '*) echo 'api ... front ...' ;;
    *' rollout status deploy/api '*) [[ -z ${ROLLOUT_PENDENTE_API:-} ]] ;;
    *' rollout status deploy/front '*) [[ -z ${ROLLOUT_PENDENTE_FRONT:-} ]] ;;
    *' get pods -l app=api '* | *' get pods -l app=front '*)
        args="$*"; parte=${args#* -l app=}; parte=${parte%% *}
        n=$(cat "$HOME/pods-$parte" 2>/dev/null || echo 0)
        echo $((n + 1)) > "$HOME/pods-$parte"
        if [[ $parte == api ]]; then antes=${PODS_API_ANTES:-}; depois=${PODS_API-}; else antes=${PODS_FRONT_ANTES:-}; depois=${PODS_FRONT-}; fi
        if ((n < ${TROCA_EM:-0})); then printf '%s\n' $antes; else printf '%s\n' $depois; fi
        ;;
    *' get pods -o wide') echo 'api-1 Running' ;;
    *) exit 1 ;;
esac
BASH

# A loja por HTTPS: só https://kompraki.com.br conta. CURL_ERRO_1 faz a primeira chamada falhar;
# FRONT_FORA devolve 503 no front; ESTOQUE escolhe a resposta da consulta de estoque.
cat > "$raiz/bin/curl" <<'BASH'
#!/usr/bin/env bash
set -eu
n=$(cat "$HOME/curl-n" 2>/dev/null || echo 0)
echo $((n + 1)) > "$HOME/curl-n"
if ((n == 0)) && [[ -n ${CURL_ERRO_1:-} ]]; then exit 7; fi
case "${!#}" in
    https://kompraki.com.br/)
        if [[ -n ${FRONT_FORA:-} ]]; then printf 503; else printf 200; fi ;;
    https://kompraki.com.br/loja/produto/1/estoque)
        case ${ESTOQUE:-ok} in
            ok) printf '{"codigo":1,"estoque":2}\n200' ;;
            vazio) printf '{"status":404,"codigoErro":"produto.naoEncontrado"}\n404' ;;
            html) printf '<html>404 do proxy</html>\n404' ;;
        esac ;;
    *) printf 000; exit 6 ;;
esac
BASH

printf '#!/usr/bin/env bash\nexit 0\n' > "$raiz/bin/sleep"
chmod +x "$raiz/bin/"*

falhas=0
caso=0
# roda o script num HOME próprio e deixa em $saida e $comandos o que ele imprimiu e chamou
rodar() {
    local comando=$1
    shift
    caso=$((caso + 1))
    home="$raiz/caso-$caso"
    mkdir "$home"
    touch "$home/comandos"
    resultado=0
    # o sleep é falso: com um bug, o laço do esperar giraria sem pausa; 20 s bastam para o teste
    saida=$(env KOMPRAKI_ESPERA=20 "$@" PATH="$raiz/bin:$PATH" HOME="$home" KOMPRAKI_KUBECONFIG=/dev/null \
        SSH_ORIGINAL_COMMAND="$comando" bash "$script" 2>&1) || resultado=$?
    comandos=$(cat "$home/comandos")
}
falha() {
    printf 'FALHA %s\n%s\n' "$1" "$saida" >&2
    falhas=$((falhas + 1))
}
# o script só lê o cluster: get e rollout status
so_leitura() {
    local l
    while IFS= read -r l; do
        [[ -z $l || $l == *' get '* || $l == *' rollout status '* ]] || falha "$1: escreveu no cluster: $l"
    done <<< "$comandos"
}

api="sha256:$(printf 'ab%.0s' {1..32})"
front="sha256:$(printf 'cd%.0s' {1..32})"
velho="sha256:$(printf 'ef%.0s' {1..32})"

# só as ações conhecidas, e nada é executado: nem cluster nem rede
for c in '' id rel-1.1.0 deploy 'conferir x' 'conferir && id' 'conferir; id' 'sh -c conferir' \
    esperar 'esperar ' "esperar $api" "esperar $api " "esperar $api $front " "esperar $api  $front" \
    "esperar  $api $front" "esperar $api $front $front" "esperar $api $front; id" "esperar $api $front"$'\n'id \
    "esperar $api"$'\n'"$front" "esperar \$(id) $front" "esperar $api \$(id)" "esperar ${api^^} $front" \
    "esperar ${api:0:70} $front" "esperar ${api}0 $front" "esperar sha512:${api#sha256:} $front" \
    "esperar sha256: $front" "esperar $api,$front"; do
    rodar "$c"
    if [[ $resultado != 2 || -n $comandos || $saida != *'não permitido'* ]] || [[ -e $home/curl-n ]]; then
        falha "comando $(printf '%q' "$c"): saída $resultado"
    fi
done
printf 'ok   comandos recusados\n'

rodar conferir
[[ $resultado == 0 ]] || falha 'conferir'
rodar conferir CURL_ERRO_1=1
[[ $resultado == 0 ]] || falha 'conferir desistiu no primeiro erro do curl'
rodar conferir ESTOQUE=vazio
[[ $resultado == 0 ]] || falha 'conferir: 404 da API (produto inexistente) é resposta válida'
rodar conferir ESTOQUE=html
[[ $resultado == 1 && $saida == *'falhou na verificação HTTPS'* ]] || falha 'conferir aceitou o 404 do proxy'
rodar conferir FRONT_FORA=1
[[ $resultado == 1 ]] || falha 'conferir aceitou o front fora'
printf 'ok   conferir\n'

# esperar: o deploy pelo Flux. O W7 só sabe que a versão entrou quando os pods rodam os digests aprovados.
no_ar=("PODS_API=api-1=ghcr.io/paulofh/kompraki-api@$api" "PODS_FRONT=front-1=ghcr.io/paulofh/kompraki-front@$front")
for imagens in 'IMAGEM_API=ghcr.io/paulofh/kompraki-api:rel-1.1.0' "IMAGEM_API=ghcr.io/paulofh/kompraki-api:rel-1.1.0@$api"; do
    rodar "esperar $api $front" "${no_ar[@]}" "$imagens" "IMAGEM_FRONT=ghcr.io/paulofh/kompraki-front:rel-1.1.0@$front"
    [[ $resultado == 0 && $saida == *"no ar: api $api, front $front"* ]] || falha "esperar já no ar ($imagens)"
    [[ $comandos == *'rollout status deploy/api'* && $comandos == *'rollout status deploy/front'* ]] || falha 'esperar não conferiu os rollouts'
    so_leitura "esperar já no ar"
done
rodar "esperar $api $front" "${no_ar[@]}" TROCA_EM=3 \
    "PODS_API_ANTES=api-1=ghcr.io/paulofh/kompraki-api@$velho" "PODS_FRONT_ANTES=front-1=ghcr.io/paulofh/kompraki-front@$velho"
[[ $resultado == 0 && $saida == *'no ar: '* ]] || falha 'esperar: o Flux aplica depois de algumas voltas'
# a api passa na 4ª leitura e o front só é lido depois dela: o front também precisa de 4
(($(cat "$home/pods-api") >= 4)) && [[ $(cat "$home/pods-front") == 4 ]] ||
    falha "esperar leu os pods $(cat "$home/pods-api") vezes (api) e $(cat "$home/pods-front") (front), esperava ≥ 4 e 4"
so_leitura 'esperar depois de algumas voltas'
printf 'ok   esperar: versão no ar\n'

# KOMPRAKI_ESPERA=0: uma volta só, para o teste não esperar os 10 minutos
declare -A desiste=(
    ['a api fixa outro digest']="IMAGEM_API=ghcr.io/paulofh/kompraki-api:rel-1.0.9@$velho"
    ['o front fixa outro digest']="IMAGEM_FRONT=ghcr.io/paulofh/kompraki-front:rel-1.0.9@$velho"
    ['o rollout da api não terminou']=ROLLOUT_PENDENTE_API=1
    ['o rollout do front não terminou']=ROLLOUT_PENDENTE_FRONT=1
    ['o pod da api roda a versão velha']="PODS_API=api-1=ghcr.io/paulofh/kompraki-api@$velho"
    ['o pod do front roda a versão velha']="PODS_FRONT=front-1=ghcr.io/paulofh/kompraki-front@$velho"
    ['o pod da api ainda não baixou a imagem']=PODS_API=api-1=
    ['o pod local, sem digest do registro']=PODS_API=api-1=sha256:${api#sha256:}
    ['um dos pods do front é da versão velha']="PODS_FRONT=front-1=ghcr.io/paulofh/kompraki-front@$front front-2=ghcr.io/paulofh/kompraki-front@$velho"
    ['nenhum pod da api']=PODS_API=
    ['os digests trocados']="PODS_API=api-1=ghcr.io/paulofh/kompraki-api@$front"
)
for nome in "${!desiste[@]}"; do
    rodar "esperar $api $front" "${no_ar[@]}" "${desiste[$nome]}" KOMPRAKI_ESPERA=0
    if [[ $resultado != 1 || $saida != *'não entrou'* || $saida == *'no ar'* ]] || [[ -e $home/curl-n ]]; then
        falha "esperar devia desistir sem conferir: $nome"
    fi
    so_leitura "esperar: $nome"
done
printf 'ok   esperar: versão fora do ar\n'

rodar "esperar $api $front" "${no_ar[@]}" FRONT_FORA=1
[[ $resultado == 1 && $saida == *'no ar: '* && $saida == *'falhou na verificação HTTPS'* ]] || falha 'esperar: entrou mas não responde'
printf 'ok   esperar: entrou mas não responde\n'

if ((falhas > 0)); then
    printf '%d falha(s)\n' "$falhas" >&2
    exit 1
fi
