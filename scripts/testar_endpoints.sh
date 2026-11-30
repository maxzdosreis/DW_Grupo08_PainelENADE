#!/usr/bin/env bash
# Bateria de testes dos endpoints do Painel ENADE (T11). Fica fora de app/ (não vai no zip).
#
# Uso:
#   bash scripts/testar_endpoints.sh [URL_BASE] [CSV_R09] [--com-dados-extras]
#
#   URL_BASE  padrão http://localhost:8080 (servidor: php -S localhost:8080 -t app)
#   CSV_R09   opcional: R09_enade_2015_2025.csv (separador ';') para comparar as 22 linhas
#
# --com-dados-extras: INSERE duas ofertas temporárias (TMP_T11A com 1 resultado e
#   TMP_T11B sem resultados) no banco de app/config/config.php, testa "sem dados" e
#   "série limitada" e REMOVE as ofertas no final. Use só em BANCO DE TESTE: exige
#   CONFIRMA_BANCO_DE_TESTE=1 ou a digitação de SIM.
#
# Saída: PASSOU/FALHOU por verificação; código de saída 1 se algo falhar.
# Dependências: bash, curl e (python3|python) ou php para ler JSON.

URL="http://localhost:8080"
CSV=""
EXTRAS=0
pos=0
for arg in "$@"; do
    case "$arg" in
        --com-dados-extras) EXTRAS=1 ;;
        *) pos=$((pos + 1)); if [ $pos -eq 1 ]; then URL="$arg"; else CSV="$arg"; fi ;;
    esac
done
URL="${URL%/}"

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
JAR="$TMP/cookies.txt"
PASSOU=0
FALHOU=0
EXTRAS_INSERIDOS=0

# ---------- leitura de JSON ----------
# jget '<expressão Python sobre d>' lê JSON do stdin e imprime o valor em JSON
# (true/false/null/números/"textos"). Ex.: jget 'd["resultado"]["inscritos"]'
PY=""
for c in python3 python py; do
    if "$c" -I -c 'print(1)' >/dev/null 2>&1; then PY="$c"; break; fi
done
if [ -z "$PY" ]; then
    echo "Erro: python3/python não encontrado para ler JSON." >&2
    exit 2
fi
jget() {
    "$PY" -I -c '
import sys, json
try:
    d = json.load(sys.stdin)
    print(json.dumps(eval(sys.argv[1]), ensure_ascii=False))
except Exception as e:
    print("ERRO(" + type(e).__name__ + ")")
' "$1"
}

# ---------- verificações ----------
ok() { PASSOU=$((PASSOU + 1)); printf 'PASSOU  %s\n' "$1"; }
falha() { FALHOU=$((FALHOU + 1)); printf 'FALHOU  %s%s\n' "$1" "${2:+ -> $2}"; }
confere() { # descrição, esperado, obtido
    if [ "$2" = "$3" ]; then ok "$1"; else falha "$1" "esperado $2, obtido $3"; fi
}

# req MÉTODO CAMINHO [args extras do curl] -> define CODE e BODY
req() {
    local metodo="$1" caminho="$2"
    shift 2
    CODE="$(curl -s -o "$TMP/corpo.json" -w '%{http_code}' -X "$metodo" \
        -b "$JAR" -c "$JAR" "$@" "$URL$caminho")"
    BODY="$(cat "$TMP/corpo.json")"
    if printf '%s' "$BODY" | grep -q -E 'Warning|Notice|Deprecated|Fatal error|Stack trace'; then
        falha "sem warning/notice do PHP em $metodo $caminho" "$(printf '%s' "$BODY" | head -c 200)"
    fi
}
val() { printf '%s' "$BODY" | jget "$1"; }
campo() {
    confere "$1" "$3" "$(val "$2")"
}

limpar() {
    if [ "$EXTRAS_INSERIDOS" = "1" ]; then
        php_extras remover >/dev/null 2>&1 && echo "Ofertas temporárias removidas do banco."
    fi
    rm -rf "$TMP"
}
trap limpar EXIT

# ---------- acesso ao banco (só no modo extras) ----------
php_extras() {
    local opts=()
    if ! php -r 'exit(extension_loaded("pdo_mysql") ? 0 : 1);' >/dev/null 2>&1; then
        opts=(-d extension=pdo_mysql)
    fi
    cat >"$TMP/extras.php" <<'PHP'
<?php
error_reporting(E_ALL);
require $argv[1] . '/app/config/config.php';
$pdo = new PDO('mysql:host=' . DB_HOST . ';dbname=' . DB_NAME . ';charset=' . DB_CHARSET,
    DB_USER, DB_PASS, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
$remover = function () use ($pdo) {
    $pdo->exec("DELETE FROM acao WHERE oferta_id IN (SELECT id FROM oferta WHERE codigo IN ('TMP_T11A','TMP_T11B'))");
    $pdo->exec("DELETE FROM resultado WHERE oferta_id IN (SELECT id FROM oferta WHERE codigo IN ('TMP_T11A','TMP_T11B'))");
    $pdo->exec("DELETE FROM oferta WHERE codigo IN ('TMP_T11A','TMP_T11B')");
};
$remover();
if ($argv[2] === 'inserir') {
    $pdo->exec("INSERT INTO oferta (codigo, recorte_id, curso, grau_academico, modalidade) VALUES
        ('TMP_T11A', 'TMP', 'CURSO TESTE UMA EDICAO', 'Bacharelado', 'Educação Presencial'),
        ('TMP_T11B', 'TMP', 'CURSO TESTE SEM RESULTADO', 'Bacharelado', 'Educação Presencial')");
    $pdo->exec("INSERT INTO resultado (oferta_id, ano, inscritos, participantes, nota_formacao_geral,
        nota_componente_especifico, conceito_continuo, conceito_faixa, origem_dado)
        SELECT id, 2022, 10, 8, 50.5, 40.25, 2.5, '3', 'SIMULADO_DIDATICO' FROM oferta WHERE codigo = 'TMP_T11A'");
    $pdo->exec("INSERT INTO acao (oferta_id, titulo, descricao, situacao, responsavel, prazo,
        anexo_nome_original, anexo_arquivo)
        SELECT id, 'TMP anexo inexistente', 'teste', 'Planejada', 'Teste', '2030-01-01', 'a.pdf', 'nao_existe_tmp.pdf'
        FROM oferta WHERE codigo = 'TMP_T11A'");
    $pdo->exec("INSERT INTO acao (oferta_id, titulo, descricao, situacao, responsavel, prazo,
        anexo_nome_original, anexo_arquivo)
        SELECT id, 'TMP anexo com barras', 'teste', 'Planejada', 'Teste', '2030-01-02', 'x.pdf', '../x.pdf'
        FROM oferta WHERE codigo = 'TMP_T11A'");
    $ids = $pdo->query("SELECT codigo, id FROM oferta WHERE codigo IN ('TMP_T11A','TMP_T11B') ORDER BY codigo")
        ->fetchAll(PDO::FETCH_KEY_PAIR);
    echo $ids['TMP_T11A'] . ' ' . $ids['TMP_T11B'];
}
PHP
    php "${opts[@]}" "$TMP/extras.php" "$RAIZ" "$1"
}

if [ $EXTRAS -eq 1 ] && [ "${CONFIRMA_BANCO_DE_TESTE:-}" != "1" ]; then
    echo "ATENÇÃO: --com-dados-extras INSERE e REMOVE ofertas temporárias no banco de app/config/config.php."
    echo "Use apenas em um BANCO DE TESTE, nunca no banco principal."
    printf 'Digite SIM para continuar: '
    read -r resp
    if [ "$resp" != "SIM" ]; then echo "Cancelado."; EXTRAS=0; trap - EXIT; rm -rf "$TMP"; exit 2; fi
fi

echo "== Testando $URL =="

# ---------- a) autenticação ----------
echo "-- a) login, me, logout, 401 --"
req GET /api/ofertas.php;   confere "ofertas sem sessão -> 401" 401 "$CODE"
req GET /api/resultado.php?oferta_id=1; confere "resultado sem sessão -> 401" 401 "$CODE"
req GET /api/historico.php?oferta_id=1; confere "historico sem sessão -> 401" 401 "$CODE"
req GET /api/me.php;        confere "me sem sessão -> 401" 401 "$CODE"
req GET "/api/acoes.php?oferta_id=1"; confere "acoes ?oferta_id sem sessão -> 401" 401 "$CODE"
req GET "/api/acoes.php?id=1";        confere "acoes ?id sem sessão -> 401" 401 "$CODE"
req POST /api/login.php -H 'Content-Type: application/json' -d '{"login":"demo","senha":"errada"}'
confere "login com senha errada -> 401" 401 "$CODE"
req POST /api/login.php -H 'Content-Type: application/json' -d '{"login":"demo","senha":"demo123"}'
confere "login demo/demo123 -> 200" 200 "$CODE"
campo "login devolve ok:true" 'd["ok"]' true
req GET /api/me.php
confere "me com sessão -> 200" 200 "$CODE"
campo "me devolve login demo" 'd["usuario"]["login"]' '"demo"'

# ---------- b) ofertas ----------
echo "-- b) ofertas --"
req GET /api/ofertas.php
confere "ofertas -> 200" 200 "$CODE"
campo "ofertas ok:true" 'd["ok"]' true
campo "ofertas recorte R09" 'd["recorte"]' '"R09"'
campo "ofertas: 2 ofertas" 'len(d["ofertas"])' 2
campo "ofertas: O07 com 11 edições" '[len(o["edicoes"]) for o in d["ofertas"] if o["codigo"]=="O07"]' '[11]'
campo "ofertas: O35 com 11 edições" '[len(o["edicoes"]) for o in d["ofertas"] if o["codigo"]=="O35"]' '[11]'
ID07="$(val '[o["id"] for o in d["ofertas"] if o["codigo"]=="O07"][0]' | tr -d '"')"
ID35="$(val '[o["id"] for o in d["ofertas"] if o["codigo"]=="O35"][0]' | tr -d '"')"
case "$ID07$ID35" in *[!0-9]*|"") falha "ids de O07/O35 lidos de /api/ofertas.php" "O07='$ID07' O35='$ID35'"; ID07=1; ID35=2 ;; esac

# ---------- c) resultado ----------
echo "-- c) resultado --"
req GET "/api/resultado.php?oferta_id=$ID07&ano=2015"
confere "resultado O07/2015 -> 200" 200 "$CODE"
campo "O07/2015 ano" 'd["ano"]' 2015
campo "O07/2015 inscritos 64" 'd["resultado"]["inscritos"]' 64
campo "O07/2015 participantes 60" 'd["resultado"]["participantes"]' 60
campo "O07/2015 participação 93.8" 'd["resultado"]["participacao"]' 93.8
campo "O07/2015 FG 56.5933" 'd["resultado"]["nota_formacao_geral"]' 56.5933
campo "O07/2015 CE 38.575" 'd["resultado"]["nota_componente_especifico"]' 38.575
campo "O07/2015 conceito 1.9632" 'd["resultado"]["conceito_continuo"]' 1.9632
campo "O07/2015 faixa 3" 'd["resultado"]["conceito_faixa"]' '"3"'
campo "O07/2015 origem OFICIAL_INEP" 'd["resultado"]["origem_dado"]' '"OFICIAL_INEP"'
campo "O07/2015 mensagem null" 'd["mensagem"]' null
req GET "/api/resultado.php?oferta_id=$ID07"
campo "resultado sem ano devolve 2025" 'd["ano"]' 2025
req GET "/api/resultado.php?oferta_id=$ID07&ano=1999"
confere "ano inexistente -> 200" 200 "$CODE"
campo "ano inexistente: ok:true" 'd["ok"]' true
campo "ano inexistente: resultado null" 'd["resultado"]' null
campo "ano inexistente: mensagem" 'd["mensagem"]' '"Sem dados para esta oferta/edição."'
req GET "/api/resultado.php?oferta_id=999&ano=2015"; confere "oferta_id=999 -> 404" 404 "$CODE"
req GET "/api/resultado.php";                         confere "sem oferta_id -> 422" 422 "$CODE"
req GET "/api/resultado.php?oferta_id=abc";           confere "oferta_id=abc -> 422" 422 "$CODE"
req GET "/api/resultado.php?oferta_id=0";             confere "oferta_id=0 -> 422" 422 "$CODE"
req GET "/api/resultado.php?oferta_id=-1";            confere "oferta_id=-1 -> 422" 422 "$CODE"
req GET "/api/resultado.php?oferta_id=1.5";           confere "oferta_id=1.5 -> 422" 422 "$CODE"
req GET "/api/resultado.php?oferta_id[]=1";           confere "oferta_id[]=1 -> 422" 422 "$CODE"
req GET "/api/resultado.php?oferta_id=$ID07&ano=15";  confere "ano=15 -> 422" 422 "$CODE"
req GET "/api/resultado.php?oferta_id=$ID07&ano=abcd"; confere "ano=abcd -> 422" 422 "$CODE"
req POST "/api/resultado.php?oferta_id=$ID07";        confere "POST resultado -> 405" 405 "$CODE"

# ---------- d) historico ----------
echo "-- d) historico --"
req GET "/api/historico.php?oferta_id=$ID07"
confere "historico O07 -> 200" 200 "$CODE"
campo "O07: 11 edições" 'len(d["historico"])' 11
campo "O07: 3 oficiais" 'd["resumo"]["oficiais"]' 3
campo "O07: 8 simulados" 'd["resumo"]["simulados"]' 8
campo "O07: ordem crescente" 'd["historico"]==sorted(d["historico"], key=lambda h: h["ano"])' true
campo "O07: série não limitada" 'd["serie_limitada"]' false
req GET "/api/historico.php?oferta_id=$ID35"
campo "O35: 11 edições" 'len(d["historico"])' 11
campo "O35: 1 oficial" 'd["resumo"]["oficiais"]' 1
campo "O35: 10 simulados" 'd["resumo"]["simulados"]' 10
campo "O35: ordem crescente" 'd["historico"]==sorted(d["historico"], key=lambda h: h["ano"])' true
req GET "/api/historico.php?oferta_id=999"; confere "historico oferta_id=999 -> 404" 404 "$CODE"
req GET "/api/historico.php?oferta_id=abc"; confere "historico oferta_id=abc -> 422" 422 "$CODE"
req GET "/api/historico.php";               confere "historico sem oferta_id -> 422" 422 "$CODE"
req POST "/api/historico.php?oferta_id=$ID07"; confere "POST historico -> 405" 405 "$CODE"
req POST "/api/ofertas.php";                confere "POST ofertas -> 405" 405 "$CODE"

# ---------- f) acoes (T19) ----------
echo "-- f) acoes --"
req GET "/api/acoes.php?oferta_id=$ID07"
confere "acoes O07 -> 200" 200 "$CODE"
campo "acoes O07: ok:true" 'd["ok"]' true
campo "acoes O07: oferta codigo O07" 'd["oferta"]["codigo"]' '"O07"'
campo "acoes O07: rótulo" 'd["oferta"]["rotulo"]' '"Direito · Bacharelado · Presencial"'
campo "acoes O07: total 2" 'd["total"]' 2
campo "acoes O07: total bate com a lista" 'len(d["acoes"])==d["total"]' true
campo "acoes O07: ordem por prazo (2026-11-30, 2027-03-20)" '[a["prazo"] for a in d["acoes"]]' '["2026-11-30", "2027-03-20"]'
campo "acoes O07: tipos de id e oferta_id" '[type(d["acoes"][0]["id"]).__name__, d["acoes"][0]["oferta_id"]==d["oferta"]["id"]]' '["int", true]'
campo "acoes O07: situação da 1ª" 'd["acoes"][0]["situacao"]' '"Em andamento"'
campo "acoes O07: 1ª com anexo plano.pdf" 'd["acoes"][0]["anexo"]["nome_original"]' '"plano.pdf"'
campo "acoes O07: anexo existe:true" 'd["acoes"][0]["anexo"]["existe"]' true
campo "acoes O07: anexo url" 'd["acoes"][0]["anexo"]["url"]' '"../uploads/demo_plano_acao.pdf"'
campo "acoes O07: 2ª sem anexo (null)" 'd["acoes"][1]["anexo"]' null
campo "acoes O07: sem campos extras da oferta na ação" '"oferta" in d["acoes"][0]' false
ACAO_COM_ANEXO="$(val 'd["acoes"][0]["id"]')"
ACAO_SEM_ANEXO="$(val 'd["acoes"][1]["id"]')"
URL_ANEXO="$(val 'd["acoes"][0]["anexo"]["url"]' | tr -d '"')"
CODE_ANEXO="$(curl -s -o /dev/null -w '%{http_code}' -b "$JAR" "$URL/painel/$URL_ANEXO")"
confere "arquivo do anexo é servido pela url relativa -> 200" 200 "$CODE_ANEXO"
req GET "/api/acoes.php?oferta_id=$ID35"
confere "acoes O35 -> 200" 200 "$CODE"
campo "acoes O35: total 1" 'd["total"]' 1
campo "acoes O35: situação Concluída" 'd["acoes"][0]["situacao"]' '"Concluída"'
campo "acoes O35: anexo existe:true" 'd["acoes"][0]["anexo"]["existe"]' true
campo "acoes O35: anexo url" 'd["acoes"][0]["anexo"]["url"]' '"../uploads/demo_registro_oficina.png"'
req GET "/api/acoes.php?id=$ACAO_COM_ANEXO"
confere "acao com anexo -> 200" 200 "$CODE"
campo "acao com anexo: id" 'd["acao"]["id"]' "$ACAO_COM_ANEXO"
campo "acao com anexo: oferta embutida" '[d["acao"]["oferta"]["codigo"], d["acao"]["oferta"]["id"]==d["acao"]["oferta_id"]]' '["O07", true]'
campo "acao com anexo: arquivo" 'd["acao"]["anexo"]["arquivo"]' '"demo_plano_acao.pdf"'
campo "acao com anexo: chaves" 'sorted(d["acao"].keys())' '["anexo", "criado_em", "descricao", "id", "oferta", "oferta_id", "prazo", "responsavel", "situacao", "titulo"]'
req GET "/api/acoes.php?id=$ACAO_SEM_ANEXO"
confere "acao sem anexo -> 200" 200 "$CODE"
campo "acao sem anexo: anexo null" 'd["acao"]["anexo"]' null
campo "acao sem anexo: oferta embutida" 'd["acao"]["oferta"]["codigo"]' '"O07"'
req GET "/api/acoes.php?id=$ACAO_SEM_ANEXO&oferta_id=$ID35"
campo "id tem prioridade sobre oferta_id" 'd["acao"]["id"]' "$ACAO_SEM_ANEXO"
req GET "/api/acoes.php?id=9999";          confere "acoes ?id=9999 -> 404" 404 "$CODE"
campo "acoes ?id=9999: mensagem" 'd["erro"]' '"Ação não encontrada."'
req GET "/api/acoes.php?oferta_id=999";    confere "acoes ?oferta_id=999 -> 404" 404 "$CODE"
campo "acoes ?oferta_id=999: mensagem" 'd["erro"]' '"Oferta não encontrada."'
req GET "/api/acoes.php";                  confere "acoes sem parâmetros -> 422" 422 "$CODE"
campo "acoes sem parâmetros: mensagem" 'd["erro"]' '"Informe oferta_id ou id."'
req GET "/api/acoes.php?id=abc";           confere "acoes ?id=abc -> 422" 422 "$CODE"
campo "acoes ?id=abc: mensagem" 'd["erro"]' '"Parâmetro inválido."'
req GET "/api/acoes.php?oferta_id=0";      confere "acoes ?oferta_id=0 -> 422" 422 "$CODE"
req GET "/api/acoes.php?oferta_id=abc";    confere "acoes ?oferta_id=abc -> 422" 422 "$CODE"
req POST "/api/acoes.php?oferta_id=$ID07"; confere "POST acoes -> 405" 405 "$CODE"
campo "POST acoes: mensagem" 'd["erro"]' '"Método não permitido."'

# ---------- e) comparação com o CSV ----------
if [ -n "$CSV" ] && [ -r "$CSV" ]; then
    echo "-- e) CSV $CSV --"
    for par in "O07:$ID07" "O35:$ID35"; do
        cod="${par%%:*}"; id="${par##*:}"
        req GET "/api/historico.php?oferta_id=$id"
        printf '%s' "$BODY" >"$TMP/hist_$cod.json"
        res="$("$PY" -I - "$CSV" "$cod" "$TMP/hist_$cod.json" <<'PY'
import sys, csv, json
caminho, cod, hist = sys.argv[1:4]
api = {h["ano"]: h for h in json.load(open(hist, encoding="utf-8"))["historico"]}
linhas = [l for l in csv.DictReader(open(caminho, encoding="utf-8-sig", newline=""), delimiter=";")
          if l["recorte_id"] == "R09" and l["oferta_id"] == cod]
erros = []
for l in linhas:
    a = api.get(int(l["ano"]))
    ref = cod + "/" + l["ano"]
    if a is None:
        erros.append(ref + ": ausente na API"); continue
    ins, par = int(float(l["inscritos"])), int(float(l["participantes"]))
    if a["inscritos"] != ins: erros.append(ref + " inscritos")
    if a["participantes"] != par: erros.append(ref + " participantes")
    if abs(a["participacao"] - par / ins * 100) > 0.06: erros.append(ref + " participacao")
    if abs(a["nota_formacao_geral"] - float(l["nota_bruta_formacao_geral"])) > 1e-4: erros.append(ref + " FG")
    if abs(a["nota_componente_especifico"] - float(l["nota_bruta_componente_especifico"])) > 1e-4: erros.append(ref + " CE")
    if abs(a["conceito_continuo"] - float(l["conceito_enade_continuo"])) > 1e-4: erros.append(ref + " conceito")
    if a["conceito_faixa"] != l["conceito_enade_faixa"]: erros.append(ref + " faixa")
    if a["origem_dado"] != l["origem_dado"]: erros.append(ref + " origem")
print(len(linhas), "|", "; ".join(erros))
PY
)"
        n="${res%% |*}"; erros="${res#*| }"
        confere "CSV $cod: 11 linhas" 11 "$n"
        if [ -z "$erros" ]; then ok "CSV $cod: todos os campos conferem com a API"; else falha "CSV $cod diverge" "$erros"; fi
    done
elif [ -n "$CSV" ]; then
    echo "AVISO: CSV '$CSV' não encontrado; comparação (e) ignorada."
else
    echo "-- e) CSV não informado; comparação ignorada --"
fi

# ---------- logout ----------
echo "-- logout --"
req POST /api/logout.php
confere "logout -> 200" 200 "$CODE"
req GET /api/me.php
confere "me após logout -> 401" 401 "$CODE"
req GET /api/ofertas.php
confere "ofertas após logout -> 401" 401 "$CODE"

# ---------- extras: sem dados e série limitada ----------
if [ $EXTRAS -eq 1 ]; then
    echo "-- extras: ofertas temporárias (BANCO DE TESTE) --"
    EXTRAS_INSERIDOS=1
    IDS="$(php_extras inserir)"
    IDA="${IDS% *}"; IDB="${IDS#* }"
    case "$IDA$IDB" in *[!0-9]*|"") falha "inserir ofertas temporárias" "saída: $IDS"; IDA=0; IDB=0 ;; esac
    req POST /api/login.php -H 'Content-Type: application/json' -d '{"login":"demo","senha":"demo123"}'

    MSG_RES='"Sem dados para esta oferta/edição."'
    # oferta sem nenhum resultado
    req GET "/api/resultado.php?oferta_id=$IDB&ano=2022"
    confere "sem resultados + ano -> 200" 200 "$CODE"
    campo "sem resultados + ano: ok:true" 'd["ok"]' true
    campo "sem resultados + ano: resultado null" 'd["resultado"]' null
    campo "sem resultados + ano: mensagem" 'd["mensagem"]' "$MSG_RES"
    req GET "/api/resultado.php?oferta_id=$IDB"
    confere "sem resultados, ano omitido -> 200" 200 "$CODE"
    campo "sem resultados, ano omitido: resultado null" 'd["resultado"]' null
    campo "sem resultados, ano omitido: ano null" 'd["ano"]' null
    campo "sem resultados, ano omitido: mensagem" 'd["mensagem"]' "$MSG_RES"
    req GET "/api/historico.php?oferta_id=$IDB"
    confere "historico sem resultados -> 200" 200 "$CODE"
    campo "historico vazio: ok:true" 'd["ok"]' true
    campo "historico vazio: historico []" 'd["historico"]' '[]'
    campo "historico vazio: total_edicoes 0" 'd["resumo"]["total_edicoes"]' 0
    campo "historico vazio: oficiais/simulados 0" '[d["resumo"]["oficiais"], d["resumo"]["simulados"]]' '[0, 0]'
    campo "historico vazio: anos null" '[d["resumo"]["primeiro_ano"], d["resumo"]["ultimo_ano"]]' '[null, null]'
    campo "historico vazio: serie_limitada true" 'd["serie_limitada"]' true
    campo "historico vazio: mensagem" 'd["mensagem"]' '"Sem dados para esta oferta."'
    req GET /api/ofertas.php
    campo "ofertas: oferta sem resultados continua na lista" '[o["edicoes"] for o in d["ofertas"] if o["codigo"]=="TMP_T11B"]' '[[]]'
    # oferta com uma edição
    req GET "/api/historico.php?oferta_id=$IDA"
    confere "historico 1 edição -> 200" 200 "$CODE"
    campo "1 edição: historico com 1 item" 'len(d["historico"])' 1
    campo "1 edição: serie_limitada true" 'd["serie_limitada"]' true
    campo "1 edição: mensagem de série limitada" 'd["mensagem"]' '"Esta oferta possui apenas uma edição publicada. A série histórica é limitada."'
    req GET "/api/resultado.php?oferta_id=$IDA&ano=2022"
    campo "1 edição: resultado existe" 'd["resultado"]["inscritos"]' 10
    campo "1 edição: participação 80.0" 'float(d["resultado"]["participacao"])==80.0' true
    campo "1 edição: sem anterior" 'd["anterior"]' null
    req GET "/api/resultado.php?oferta_id=$IDA&ano=2021"
    campo "1 edição, outro ano: resultado null" 'd["resultado"]' null
    campo "1 edição, outro ano: mensagem" 'd["mensagem"]' "$MSG_RES"
    # ações com anexo inexistente e com "../" no nome armazenado (T19)
    req GET "/api/acoes.php?oferta_id=$IDA"
    confere "acoes da oferta temporária -> 200" 200 "$CODE"
    campo "acoes temporárias: total 2" 'd["total"]' 2
    campo "anexo inexistente: existe:false" '[a["anexo"]["existe"] for a in d["acoes"] if a["titulo"]=="TMP anexo inexistente"]' '[false]'
    campo "anexo inexistente: url" '[a["anexo"]["url"] for a in d["acoes"] if a["titulo"]=="TMP anexo inexistente"]' '["../uploads/nao_existe_tmp.pdf"]'
    campo "anexo com ../: url só com o nome base" '[a["anexo"]["url"] for a in d["acoes"] if a["titulo"]=="TMP anexo com barras"]' '["../uploads/x.pdf"]'
    campo "anexo com ../: arquivo sem barras nem .." '[a["anexo"]["arquivo"] for a in d["acoes"] if a["titulo"]=="TMP anexo com barras"]' '["x.pdf"]'
    campo "anexo com ../: existe:false" '[a["anexo"]["existe"] for a in d["acoes"] if a["titulo"]=="TMP anexo com barras"]' '[false]'
    req POST /api/logout.php
fi

echo
echo "== Resultado: $PASSOU passaram, $FALHOU falharam =="
[ "$FALHOU" -eq 0 ]
