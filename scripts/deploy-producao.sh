#!/usr/bin/env bash
# Comando forçado da chave do W7 na VPS (restrict,command="..." no authorized_keys de kompraki-deploy).
# Instalado em /srv/kompraki/scripts/deploy-producao.sh: um push não troca este arquivo.
# A chave só escolhe entre as ações abaixo e não manda código nem manifest para a VPS: quem aplica as
# imagens é o Flux, a partir do branch producao. Quem roubar a chave só consegue esperar uma versão e
# conferir se a loja responde.
#
#   esperar <digest-api> <digest-front>  espera os pods da api e do front rodarem essas imagens, os
#                                        rollouts terminarem e a loja responder. Só lê (get/list/watch
#                                        da conta kompraki-deploy).
#   conferir                             a loja responde por HTTPS.
set -euo pipefail

espera=${KOMPRAKI_ESPERA:-600} # segundos: Recreate e até 5 min para a JVM da api subir na VM pequena

k() { kubectl --kubeconfig "${KOMPRAKI_KUBECONFIG:-$HOME/.kube/kompraki-deploy.yaml}" -n kompraki "$@"; }

# Pelo caminho de quem usa: o front e uma consulta somente leitura que passa pelo Nuxt até a api e o banco.
responde() {
    local url=https://kompraki.com.br pagina saida codigo
    for _ in {1..20}; do
        if pagina=$(curl -sS --max-time 5 -o /dev/null -w '%{http_code}' "$url/") && [[ $pagina == 200 ]] &&
           saida=$(curl -sS --max-time 5 -w '\n%{http_code}' "$url/loja/produto/1/estoque") &&
           codigo=${saida##*$'\n'} &&
           jq -e --arg codigo "$codigo" '
               ($codigo == "200" and .codigo == 1 and (.estoque | type) == "number") or
               ($codigo == "404" and .status == 404 and (.codigoErro | type) == "string")
           ' <<< "${saida%$'\n'*}" > /dev/null 2>&1; then
            return 0
        fi
        sleep 3
    done
    echo 'O front ou a consulta de estoque falhou na verificação HTTPS.' >&2
    # a conta do deploy não lê logs (podem ter dados da loja): o estado dos pods basta para o diagnóstico
    k get pods -o wide >&2 || true
    return 1
}

# A versão entrou quando: o Deployment, se fixa um digest, fixa este; o rollout dele terminou; e todo
# pod dele roda este digest (o imageID do pod é o digest do índice multi-arquitetura que o nó baixou).
entrou() {
    local parte=$1 digest=$2 imagem pods p
    imagem=$(k get deploy "$parte" -o jsonpath='{.spec.template.spec.containers[0].image}') || return 1
    if [[ $imagem == *@* && ${imagem##*@} != "$digest" ]]; then
        return 1
    fi
    k rollout status "deploy/$parte" --timeout=5s > /dev/null 2>&1 || return 1
    # nome=imageID por pod: um pod que ainda não baixou a imagem fica "nome=" e não passa
    pods=$(k get pods -l "app=$parte" -o jsonpath='{range .items[*]}{.metadata.name}={.status.containerStatuses[0].imageID}{"\n"}{end}') || return 1
    [[ -n $pods ]] || return 1
    for p in $pods; do
        [[ $p == *"@$digest" ]] || return 1
    done
}

# só um digest sha256: o argumento é comparado com o cluster, nunca executado
digest_valido() { [[ $1 =~ ^sha256:[0-9a-f]{64}$ ]]; }

recusar() {
    echo 'comando não permitido' >&2
    exit 2
}

comando=${SSH_ORIGINAL_COMMAND:-}
case $comando in
    'esperar '*)
        resto=${comando#esperar }
        api=${resto%% *}
        front=${resto#* }
        if [[ $resto != "$api $front" ]] || ! digest_valido "$api" || ! digest_valido "$front"; then
            recusar
        fi
        fim=$(($(date +%s) + espera))
        until entrou api "$api" && entrou front "$front"; do
            if (($(date +%s) >= fim)); then
                echo "A versão (api $api, front $front) não entrou em ${espera}s: veja a Kustomization kompraki/kompraki no cluster." >&2
                k get deploy api front -o jsonpath='{range .items[*]}{.metadata.name} {.spec.template.spec.containers[0].image}{"\n"}{end}' >&2 || true
                k get pods -o wide >&2 || true
                exit 1
            fi
            sleep 5
        done
        echo "no ar: api $api, front $front"
        responde
        ;;
    conferir)
        responde
        ;;
    *)
        recusar
        ;;
esac
