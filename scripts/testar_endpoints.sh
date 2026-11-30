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
CRIADAS=()      # ids das ações criadas pelos testes da T20 (removidas no final)
T20_RODOU=0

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
    "$PY" -I -X utf8 -c '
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
    if [ "$T20_RODOU" = "1" ]; then
        if php_limpar_t20 "${CRIADAS[@]}" >"$TMP/limpeza.txt" 2>&1; then
            echo "Ações de teste da T20 removidas do banco ($(cat "$TMP/limpeza.txt") linha(s))."
        else
            echo "AVISO: não foi possível remover as ações de teste (ids: ${CRIADAS[*]:-nenhum})." >&2
            echo "       Apague no banco: DELETE FROM acao WHERE titulo LIKE 'T20-TMP%' OR titulo LIKE 'T21-TMP%' OR titulo LIKE 'T22-TMP%' OR titulo LIKE 'T23-TMP%' OR titulo LIKE 'T24-TMP%' OR titulo LIKE 'T25-TMP%';" >&2
        fi
    fi
    # arquivos temporários da T21 (nunca mexe nos demo_*)
    rm -f "$RAIZ"/app/uploads/teste_t21_* "$RAIZ"/app/uploads/.teste_t21_* "$RAIZ/app/sentinela_t21.txt" "$RAIZ/app/sentinela_t25.txt" "$RAIZ/app/uploads/acao_ffffffffffffffff.pdf"
    # arquivos acao_* criados pelos testes da T23 que sobraram (só os que não existiam antes)
    if [ -f "$TMP/up_antes.txt" ]; then
        for f in "$RAIZ"/app/uploads/acao_*; do
            [ -e "$f" ] || continue
            grep -qxF "$(basename "$f")" "$TMP/up_antes.txt" || rm -f "$f"
        done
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

# Remove as ações criadas pelos testes da T20/T21 que sobraram (ex.: teste interrompido).
# Apaga só os ids registrados e os títulos que começam com "T20-TMP", "T21-TMP", "T22-TMP" ou "T23-TMP".
php_limpar_t20() {
    local opts=()
    if ! php -r 'exit(extension_loaded("pdo_mysql") ? 0 : 1);' >/dev/null 2>&1; then
        opts=(-d extension=pdo_mysql)
    fi
    cat >"$TMP/limpar_t20.php" <<'PHP'
<?php
error_reporting(E_ALL);
require $argv[1] . '/app/config/config.php';
$pdo = new PDO('mysql:host=' . DB_HOST . ';dbname=' . DB_NAME . ';charset=' . DB_CHARSET,
    DB_USER, DB_PASS, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
$total = 0;
$porId = $pdo->prepare('DELETE FROM acao WHERE id = ?');
foreach (array_slice($argv, 2) as $id) {
    if (ctype_digit($id)) {
        $porId->execute([(int) $id]);
        $total += $porId->rowCount();
    }
}
$porTitulo = $pdo->prepare('DELETE FROM acao WHERE titulo LIKE ? OR titulo LIKE ? OR titulo LIKE ? OR titulo LIKE ? OR titulo LIKE ? OR titulo LIKE ?');
$porTitulo->execute(['T20-TMP%', 'T21-TMP%', 'T22-TMP%', 'T23-TMP%', 'T24-TMP%', 'T25-TMP%']);
echo $total + $porTitulo->rowCount();
PHP
    php "${opts[@]}" "$TMP/limpar_t20.php" "$RAIZ" "$@"
}

# Ajusta direto no banco o anexo de uma ação de teste da T21 (antes do upload não há
# endpoint para isso). Só mexe em ações cujo título começa com "T21-TMP".
#   php_t21 anexo ID ARQUIVO   -> grava anexo_arquivo e anexo_nome_original
php_t21() {
    local opts=()
    if ! php -r 'exit(extension_loaded("pdo_mysql") ? 0 : 1);' >/dev/null 2>&1; then
        opts=(-d extension=pdo_mysql)
    fi
    cat >"$TMP/t21.php" <<'PHP'
<?php
error_reporting(E_ALL);
require $argv[1] . '/app/config/config.php';
$pdo = new PDO('mysql:host=' . DB_HOST . ';dbname=' . DB_NAME . ';charset=' . DB_CHARSET,
    DB_USER, DB_PASS, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
if ($argv[2] === 'anexo') {
    $st = $pdo->prepare("UPDATE acao SET anexo_arquivo = ?, anexo_nome_original = 'teste.txt'
                         WHERE id = ? AND (titulo LIKE 'T21-TMP%' OR titulo LIKE 'T22-TMP%')");
    $st->execute([$argv[4], (int) $argv[3]]);
    echo $st->rowCount();
}
PHP
    php "${opts[@]}" "$TMP/t21.php" "$RAIZ" "$@"
}

# Acesso direto ao banco para a T24 (lê as colunas CRUAS e cria linhas de teste "T24-TMP").
#   php_t24 raw ID               -> JSON com nome, arquivo, nulos e tamanho em caracteres
#   php_t24 inconsistente OFERTA -> insere 2 ações de teste (arquivo inexistente e '../x.pdf'); imprime os ids
#   php_t24 meia OFERTA          -> tenta gravar só uma coluna: imprime REJEITADO, ACEITO ou SEM_CHECK
php_t24() {
    local opts=()
    if ! php -r 'exit(extension_loaded("pdo_mysql") ? 0 : 1);' >/dev/null 2>&1; then
        opts=(-d extension=pdo_mysql)
    fi
    cat >"$TMP/t24.php" <<'PHP'
<?php
error_reporting(E_ALL);
require $argv[1] . '/app/config/config.php';
$pdo = new PDO('mysql:host=' . DB_HOST . ';dbname=' . DB_NAME . ';charset=' . DB_CHARSET,
    DB_USER, DB_PASS, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
$ins = "INSERT INTO acao (oferta_id, titulo, descricao, situacao, responsavel, prazo, anexo_nome_original, anexo_arquivo)
        VALUES (?, ?, 'teste', 'Planejada', 'Teste', '2030-01-01', ?, ?)";
if ($argv[2] === 'raw') {
    $st = $pdo->prepare('SELECT anexo_nome_original AS nome, anexo_arquivo AS arquivo,
        anexo_nome_original IS NULL AS nome_nulo, anexo_arquivo IS NULL AS arquivo_nulo,
        CHAR_LENGTH(anexo_nome_original) AS nome_len FROM acao WHERE id = ?');
    $st->execute([(int) $argv[3]]);
    echo json_encode($st->fetch(PDO::FETCH_ASSOC), JSON_UNESCAPED_UNICODE);
} elseif ($argv[2] === 'inconsistente') {
    $st = $pdo->prepare($ins);
    $ids = [];
    foreach ([['T24-TMP arquivo inexistente', 'fantasma.pdf', 'acao_0000000000000000.pdf'],
              ['T24-TMP caminho suspeito', 'x.pdf', '../x.pdf']] as $l) {
        $st->execute([(int) $argv[3], $l[0], $l[1], $l[2]]);
        $ids[] = $pdo->lastInsertId();
    }
    echo implode(' ', $ids);
} elseif ($argv[2] === 'meia') {
    $tem = $pdo->query("SELECT COUNT(*) FROM information_schema.CHECK_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'ck_acao_anexo'")->fetchColumn();
    try {
        $pdo->prepare($ins)->execute([(int) $argv[3], 'T24-TMP meia', 'so_nome.pdf', null]);
        echo $tem ? 'ACEITO' : 'SEM_CHECK';
    } catch (PDOException $e) {
        echo 'REJEITADO';
    }
}
PHP
    php "${opts[@]}" "$TMP/t24.php" "$RAIZ" "$@"
}
verificador() { # roda scripts/verificar_anexos.php; define VER_COD e VER_SAIDA
    local opts=()
    if ! php -r 'exit(extension_loaded("pdo_mysql") ? 0 : 1);' >/dev/null 2>&1; then
        opts=(-d extension=pdo_mysql)
    fi
    VER_SAIDA="$(php "${opts[@]}" "$RAIZ/scripts/verificar_anexos.php" 2>&1)"
    VER_COD=$?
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
req POST /api/acoes.php -H 'Content-Type: application/json' -d '{}'
confere "acoes POST cadastro sem sessão -> 401" 401 "$CODE"
req POST "/api/acoes.php?id=1" -H 'Content-Type: application/json' -d '{}'
confere "acoes POST edição sem sessão -> 401" 401 "$CODE"
req DELETE "/api/acoes.php?id=1"
confere "acoes DELETE sem sessão -> 401" 401 "$CODE"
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
campo "ano inexistente: mensagem" 'd["mensagem"]' '"Não há dados para esta oferta e edição."'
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
campo "acoes sem parâmetros: mensagem" 'd["erro"]' '"Informe a oferta ou a ação desejada."'
req GET "/api/acoes.php?id=abc";           confere "acoes ?id=abc -> 422" 422 "$CODE"
campo "acoes ?id=abc: mensagem" 'd["erro"]' '"Os dados enviados são inválidos. Recarregue a página e tente novamente."'
req GET "/api/acoes.php?oferta_id=0";      confere "acoes ?oferta_id=0 -> 422" 422 "$CODE"
req GET "/api/acoes.php?oferta_id=abc";    confere "acoes ?oferta_id=abc -> 422" 422 "$CODE"
req PUT "/api/acoes.php?id=$ACAO_SEM_ANEXO"; confere "PUT acoes -> 405" 405 "$CODE"
campo "PUT acoes: mensagem" 'd["erro"]' '"Operação não permitida."'
req PATCH "/api/acoes.php?id=$ACAO_SEM_ANEXO"; confere "PATCH acoes -> 405" 405 "$CODE"
req GET "/api/acoes.php?id=$ACAO_SEM_ANEXO"; confere "ação demo continua existindo após PUT/PATCH -> 200" 200 "$CODE"

# ---------- g) acoes: cadastrar e editar (T20) ----------
# Estes testes GRAVAM no banco configurado. Todo título de teste começa com "T20-TMP";
# as ações criadas são removidas no final (limpar) e a ação editada do seed é restaurada.
echo "-- g) acoes: cadastro e edição (T20) --"
T20_RODOU=1
A="/api/acoes.php"

# envia JSON em UTF-8 a partir de arquivo (evita problema de codificação em argumentos)
post_json() { # caminho, corpo
    printf '%s' "$2" >"$TMP/envio.json"
    req POST "$1" -H 'Content-Type: application/json; charset=utf-8' --data-binary "@$TMP/envio.json"
}
total_acoes() { req GET "$A?oferta_id=$1"; val 'd["total"]'; }
guardar_criada() {
    local i
    i="$(val 'd["acao"]["id"]')"
    case "$i" in ""|*[!0-9]*) ;; *) CRIADAS+=("$i") ;; esac
}
# rejeita DESCRIÇÃO CAMINHO CORPO CAMPO: espera 422 com erro no campo indicado
rejeita() {
    post_json "$2" "$3"
    confere "$1 -> 422" 422 "$CODE"
    campo "$1: erro no campo $4" "\"$4\" in d[\"campos\"]" true
}

O7="\"oferta_id\":$ID07"
BASE='"descricao":"desc","situacao":"Planejada","responsavel":"Resp","prazo":"2027-01-01"'
T7="$(total_acoes "$ID07")"; T35="$(total_acoes "$ID35")"

# --- cadastro válido nos três formatos ---
post_json "$A" "{$O7,\"titulo\":\"T20-TMP json ação ✓ 😀\",\"descricao\":\"Descrição com acentos, emoji 🎓 e\\nquebra de linha\",\"situacao\":\"Concluída\",\"responsavel\":\"José d'Ávila\",\"prazo\":\"2020-01-31\"}"
confere "cadastro JSON O07 -> 201" 201 "$CODE"
guardar_criada
ID_JSON="$(val 'd["acao"]["id"]')"
campo "cadastro JSON: ok e mensagem" '[d["ok"], d["mensagem"]]' '[true, "Ação cadastrada com sucesso."]'
campo "cadastro JSON: título com acento e emoji preservado" 'd["acao"]["titulo"]=="T20-TMP json a\u00e7\u00e3o \u2713 \U0001F600"' true
campo "cadastro JSON: descrição com emoji e quebra" 'd["acao"]["descricao"]=="Descri\u00e7\u00e3o com acentos, emoji \U0001F393 e\nquebra de linha"' true
campo "cadastro JSON: situação Concluída e prazo passado" '[d["acao"]["situacao"], d["acao"]["prazo"]]' '["Concluída", "2020-01-31"]'
campo "cadastro JSON: oferta O07 e sem anexo" '[d["acao"]["oferta_id"]==d["acao"]["oferta"]["id"], d["acao"]["oferta"]["codigo"], d["acao"]["anexo"]]' '[true, "O07", null]'
campo "cadastro JSON: mesmas chaves do GET" 'sorted(d["acao"].keys())' '["anexo", "criado_em", "descricao", "id", "oferta", "oferta_id", "prazo", "responsavel", "situacao", "titulo"]'
confere "total O07 aumentou em 1" "$((T7 + 1))" "$(total_acoes "$ID07")"
req GET "$A?oferta_id=$ID07"
campo "id devolvido aparece na listagem" "$ID_JSON in [a[\"id\"] for a in d[\"acoes\"]]" true
req GET "$A?id=$ID_JSON"
campo "GET ?id= devolve o título gravado" 'd["acao"]["titulo"]=="T20-TMP json a\u00e7\u00e3o \u2713 \U0001F600"' true

req POST "$A" -d "oferta_id=$ID35&titulo=T20-TMP%20form%20a%C3%A7%C3%A3o%20%F0%9F%98%80&descricao=desc%20%C3%A7&situacao=Em%20andamento&responsavel=Ana&prazo=2027-02-28"
confere "cadastro urlencoded O35 -> 201" 201 "$CODE"
guardar_criada
ID_FORM="$(val 'd["acao"]["id"]')"
campo "cadastro urlencoded: título, situação e oferta" '[d["acao"]["titulo"]=="T20-TMP form a\u00e7\u00e3o \U0001F600", d["acao"]["situacao"], d["acao"]["oferta"]["codigo"]]' '[true, "Em andamento", "O35"]'

printf '%s' "T20-TMP multipart ação 😀" >"$TMP/titulo.txt"
req POST "$A" -F "oferta_id=$ID35" -F "titulo=<$TMP/titulo.txt" --form-string "descricao=desc" \
    --form-string "situacao=Planejada" --form-string "responsavel=Bia" --form-string "prazo=2027-03-15"
confere "cadastro multipart O35 -> 201" 201 "$CODE"
guardar_criada
ID_MULTI="$(val 'd["acao"]["id"]')"
campo "cadastro multipart: título com acento e emoji" 'd["acao"]["titulo"]=="T20-TMP multipart a\u00e7\u00e3o \U0001F600"' true
confere "total O35 aumentou em 2" "$((T35 + 2))" "$(total_acoes "$ID35")"

# --- texto como digitado: aspas, SQL e HTML são gravados sem escape ---
cat >"$TMP/envio.json" <<JSON
{"oferta_id":$ID07,"titulo":"T20-TMP '; DROP TABLE acao; -- <b>x</b> & \"aspas\"","descricao":"<script>alert(1)</script> it's","situacao":"Planejada","responsavel":"r","prazo":"2027-01-01"}
JSON
req POST "$A" -H 'Content-Type: application/json; charset=utf-8' --data-binary "@$TMP/envio.json"
confere "título com SQL/HTML/aspas -> 201" 201 "$CODE"
guardar_criada
ID_SQL="$(val 'd["acao"]["id"]')"
campo "SQL/HTML: resposta devolve o texto original" 'd["acao"]["titulo"]=="T20-TMP \x27; DROP TABLE acao; -- <b>x</b> & \"aspas\""' true
req GET "$A?id=$ID_SQL"
campo "SQL/HTML: GET devolve o texto sem escape" '[d["acao"]["titulo"]=="T20-TMP \x27; DROP TABLE acao; -- <b>x</b> & \"aspas\"", d["acao"]["descricao"]=="<script>alert(1)</script> it\x27s"]' '[true, true]'
confere "tabela acao intacta após o '; DROP TABLE'" "$((T7 + 2))" "$(total_acoes "$ID07")"
post_json "$A" "{$O7,\"titulo\":\"  T20-TMP com espaços  \",$BASE}"
confere "título com espaços nas pontas -> 201" 201 "$CODE"
guardar_criada
campo "trim aplicado ao título" 'd["acao"]["titulo"]' '"T20-TMP com espaços"'
post_json "$A" "{\"oferta_id\":\"$ID07\",\"titulo\":\"T20-TMP limite 150 $(printf 'x%.0s' $(seq 1 131))\",$BASE}"
confere "título com 150 caracteres e oferta_id como texto -> 201" 201 "$CODE"
guardar_criada

# --- validação do cadastro: nada pode ser gravado ---
echo "-- g) validação do cadastro --"
T7="$(total_acoes "$ID07")"; T35="$(total_acoes "$ID35")"
D='"descricao":"d","situacao":"Planejada","responsavel":"r","prazo":"2027-01-01"'
T='"titulo":"T20-TMP x"'
T151="$(printf 'a%.0s' $(seq 1 151))"
rejeita "título vazio" "$A" "{$O7,\"titulo\":\"\",$D}" titulo
rejeita "título só com espaços" "$A" "{$O7,\"titulo\":\"    \",$D}" titulo
rejeita "título com 151 caracteres" "$A" "{$O7,\"titulo\":\"$T151\",$D}" titulo
rejeita "título ausente" "$A" "{$O7,$D}" titulo
rejeita "título numérico" "$A" "{$O7,\"titulo\":123,$D}" titulo
rejeita "título como array" "$A" "{$O7,\"titulo\":[\"a\"],$D}" titulo
rejeita "título como objeto" "$A" "{$O7,\"titulo\":{\"a\":1},$D}" titulo
rejeita "descrição vazia" "$A" "{$O7,$T,\"descricao\":\"\",\"situacao\":\"Planejada\",\"responsavel\":\"r\",\"prazo\":\"2027-01-01\"}" descricao
rejeita "descrição com 2001 caracteres" "$A" "{$O7,$T,\"descricao\":\"$(printf 'd%.0s' $(seq 1 2001))\",\"situacao\":\"Planejada\",\"responsavel\":\"r\",\"prazo\":\"2027-01-01\"}" descricao
rejeita "descrição como array" "$A" "{$O7,$T,\"descricao\":[],\"situacao\":\"Planejada\",\"responsavel\":\"r\",\"prazo\":\"2027-01-01\"}" descricao
rejeita "responsável vazio" "$A" "{$O7,$T,\"descricao\":\"d\",\"situacao\":\"Planejada\",\"responsavel\":\"\",\"prazo\":\"2027-01-01\"}" responsavel
rejeita "responsável com 101 caracteres" "$A" "{$O7,$T,\"descricao\":\"d\",\"situacao\":\"Planejada\",\"responsavel\":\"$(printf 'r%.0s' $(seq 1 101))\",\"prazo\":\"2027-01-01\"}" responsavel
rejeita "responsável booleano" "$A" "{$O7,$T,\"descricao\":\"d\",\"situacao\":\"Planejada\",\"responsavel\":true,\"prazo\":\"2027-01-01\"}" responsavel
for sit in "concluida" "CONCLUÍDA" "Cancelada" ""; do
    rejeita "situação '$sit'" "$A" "{$O7,$T,\"descricao\":\"d\",\"situacao\":\"$sit\",\"responsavel\":\"r\",\"prazo\":\"2027-01-01\"}" situacao
done
rejeita "situação como array" "$A" "{$O7,$T,\"descricao\":\"d\",\"situacao\":[\"Planejada\"],\"responsavel\":\"r\",\"prazo\":\"2027-01-01\"}" situacao
for pz in "2026-02-30" "30/11/2026" "" "2026-13-01" "2026-1-5" "26-01-01" "abc" "2026-11-30 10:00"; do
    rejeita "prazo '$pz'" "$A" "{$O7,$T,\"descricao\":\"d\",\"situacao\":\"Planejada\",\"responsavel\":\"r\",\"prazo\":\"$pz\"}" prazo
done
rejeita "prazo como número" "$A" "{$O7,$T,\"descricao\":\"d\",\"situacao\":\"Planejada\",\"responsavel\":\"r\",\"prazo\":20261130}" prazo
rejeita "oferta_id ausente" "$A" "{$T,$D}" oferta_id
rejeita "oferta_id=0" "$A" "{\"oferta_id\":0,$T,$D}" oferta_id
rejeita "oferta_id=abc" "$A" "{\"oferta_id\":\"abc\",$T,$D}" oferta_id
rejeita "oferta_id como array" "$A" "{\"oferta_id\":[1],$T,$D}" oferta_id
rejeita "oferta_id decimal" "$A" "{\"oferta_id\":1.5,$T,$D}" oferta_id
rejeita "objeto JSON vazio" "$A" "{}" titulo
req POST "$A" -d "oferta_id=$ID07&titulo=T20-TMP"
confere "formulário incompleto -> 422" 422 "$CODE"
campo "formulário incompleto: lista os campos faltantes" 'sorted(d["campos"].keys())' '["descricao", "prazo", "responsavel", "situacao"]'
campo "422: formato da resposta" '[d["ok"], d["erro"]]' '[false, "Corrija os campos indicados."]'
campo "422: mensagem do prazo ausente" 'd["campos"]["prazo"]' '"Informe o prazo da ação."'
rejeita "vários erros juntos" "$A" "{$O7,\"titulo\":\"\",\"descricao\":\"\",\"situacao\":\"x\",\"responsavel\":\"\",\"prazo\":\"2026-02-30\"}" prazo
campo "vários erros: 5 campos" 'sorted(d["campos"].keys())' '["descricao", "prazo", "responsavel", "situacao", "titulo"]'
campo "mensagem do prazo inválido" 'd["campos"]["prazo"]' '"Informe uma data válida."'
post_json "$A" "{\"oferta_id\":999,$T,$D}"
confere "oferta_id=999 -> 404" 404 "$CODE"
campo "oferta_id=999: mensagem" 'd["erro"]' '"Oferta não encontrada."'
post_json "$A" '{"titulo": quebrado'
confere "JSON inválido -> 400" 400 "$CODE"
campo "JSON inválido: mensagem" 'd["erro"]' '"Os dados enviados são inválidos. Recarregue a página e tente novamente."'
post_json "$A" '"só texto"'
confere "JSON que não é objeto -> 400" 400 "$CODE"
post_json "$A" ''
confere "corpo JSON vazio -> 422 (T22)" 422 "$CODE"
req POST "$A?id=abc" -d "titulo=x"
confere "POST com ?id=abc -> 422" 422 "$CODE"
campo "?id=abc: mensagem" 'd["erro"]' '"Os dados enviados são inválidos. Recarregue a página e tente novamente."'
req POST "$A?id=0" -d "titulo=x";  confere "POST com ?id=0 -> 422" 422 "$CODE"
req POST "$A?id=-3" -d "titulo=x"; confere "POST com ?id=-3 -> 422" 422 "$CODE"
confere "nada gravado nos erros de cadastro (O07)" "$T7" "$(total_acoes "$ID07")"
confere "nada gravado nos erros de cadastro (O35)" "$T35" "$(total_acoes "$ID35")"

# --- edição ---
echo "-- g) edição --"
req GET "$A?id=$ACAO_COM_ANEXO"
printf '%s' "$BODY" >"$TMP/original.json"
"$PY" -I -c '
import sys, json
a = json.load(open(sys.argv[1], encoding="utf-8"))["acao"]
campos = {k: a[k] for k in ("titulo", "descricao", "situacao", "responsavel", "prazo")}
json.dump(campos, open(sys.argv[2], "w", encoding="utf-8"), ensure_ascii=False)
' "$TMP/original.json" "$TMP/restaurar.json"
post_json "$A?id=$ACAO_COM_ANEXO" "{\"oferta_id\":$ID35,\"titulo\":\"T20-TMP editada ação ✓\",\"descricao\":\"Nova descrição 😀\",\"situacao\":\"Concluída\",\"responsavel\":\"Carla\",\"prazo\":\"2030-12-31\"}"
confere "edição válida -> 200" 200 "$CODE"
campo "edição: ok e mensagem" '[d["ok"], d["mensagem"]]' '[true, "Ação atualizada com sucesso."]'
campo "edição: campos devolvidos" '[d["acao"]["titulo"]=="T20-TMP editada a\u00e7\u00e3o \u2713", d["acao"]["situacao"], d["acao"]["responsavel"], d["acao"]["prazo"]]' '[true, "Concluída", "Carla", "2030-12-31"]'
req GET "$A?id=$ACAO_COM_ANEXO"
campo "edição: GET mostra os novos campos" '[d["acao"]["titulo"]=="T20-TMP editada a\u00e7\u00e3o \u2713", d["acao"]["descricao"]=="Nova descri\u00e7\u00e3o \U0001F600", d["acao"]["responsavel"], d["acao"]["prazo"]]' '[true, true, "Carla", "2030-12-31"]'
campo "edição: oferta inalterada mesmo enviando outra oferta_id" '[d["acao"]["oferta_id"]==d["acao"]["oferta"]["id"], d["acao"]["oferta"]["codigo"]]' '[true, "O07"]'
campo "edição: anexo inalterado (nome original e arquivo)" '[d["acao"]["anexo"]["nome_original"], d["acao"]["anexo"]["arquivo"], d["acao"]["anexo"]["existe"]]' '["plano.pdf", "demo_plano_acao.pdf", true]'
# restaura a ação do seed com os valores originais
post_json "$A?id=$ACAO_COM_ANEXO" "$(cat "$TMP/restaurar.json")"
confere "restaurar ação do seed -> 200" 200 "$CODE"
req GET "$A?id=$ACAO_COM_ANEXO"
campo "ação do seed restaurada (situação e prazo)" '[d["acao"]["situacao"], d["acao"]["prazo"]]' '["Em andamento", "2026-11-30"]'
confere "total O07 não mudou nas edições" "$T7" "$(total_acoes "$ID07")"
confere "total O35 não mudou nas edições" "$T35" "$(total_acoes "$ID35")"

req POST "$A?id=$ID_FORM" -d "titulo=T20-TMP%20editada%20form&descricao=outra&situacao=Planejada&responsavel=Davi&prazo=2028-06-01&oferta_id=$ID07"
confere "edição urlencoded -> 200" 200 "$CODE"
campo "edição urlencoded: alterada e oferta mantida (O35)" '[d["acao"]["titulo"], d["acao"]["oferta"]["codigo"]]' '["T20-TMP editada form", "O35"]'
req POST "$A?id=$ID_MULTI" -F "titulo=T20-TMP editada multipart" -F "descricao=outra" -F "responsavel=Eva" -F "prazo=2028-07-02" --form-string "situacao=Em andamento"
confere "edição multipart -> 200" 200 "$CODE"
campo "edição multipart: alterada" '[d["acao"]["titulo"], d["acao"]["prazo"]]' '["T20-TMP editada multipart", "2028-07-02"]'
post_json "$A?id=$ID_FORM" '{"titulo":"T20-TMP editada form","descricao":"outra","situacao":"Planejada","responsavel":"Davi","prazo":"2028-06-01"}'
confere "edição sem alterar nada (mesmos valores) -> 200" 200 "$CODE"

post_json "$A?id=9999" "{$T,$D}"
confere "edição de id inexistente -> 404" 404 "$CODE"
campo "edição inexistente: mensagem" 'd["erro"]' '"Ação não encontrada."'
post_json "$A?id=$ID_FORM" '{"titulo": x'
confere "edição com JSON inválido -> 400" 400 "$CODE"
rejeita "edição: título vazio" "$A?id=$ID_FORM" "{\"titulo\":\"\",$D}" titulo
rejeita "edição: título com 151 caracteres" "$A?id=$ID_FORM" "{\"titulo\":\"$T151\",$D}" titulo
rejeita "edição: situação sem acento" "$A?id=$ID_FORM" "{$T,\"descricao\":\"d\",\"situacao\":\"concluida\",\"responsavel\":\"r\",\"prazo\":\"2027-01-01\"}" situacao
rejeita "edição: prazo 2026-02-30" "$A?id=$ID_FORM" "{$T,\"descricao\":\"d\",\"situacao\":\"Planejada\",\"responsavel\":\"r\",\"prazo\":\"2026-02-30\"}" prazo
rejeita "edição: campos como array" "$A?id=$ID_FORM" '{"titulo":[],"descricao":{},"situacao":[],"responsavel":[],"prazo":[]}' prazo
req GET "$A?id=$ID_FORM"
campo "edição inválida não alterou a ação" '[d["acao"]["titulo"], d["acao"]["responsavel"]]' '["T20-TMP editada form", "Davi"]'
req PUT "$A?id=$ID_FORM" -d "titulo=x"; confere "PUT na edição -> 405" 405 "$CODE"
req PATCH "$A?id=$ID_FORM";              confere "PATCH na edição -> 405" 405 "$CODE"


# ---------- h) acoes: excluir (T21) ----------
# Só exclui ações criadas aqui (título "T21-TMP"). As ações e arquivos demo nunca são tocados.
echo "-- h) acoes: exclusão (T21) --"
nova_t21() { # descrição -> cria ação de teste e deixa o id em T21_ID
    post_json "$A" "{$O7,\"titulo\":\"T21-TMP $1\",$BASE}"
    guardar_criada
    T21_ID="$(val 'd["acao"]["id"]')"
}
T7="$(total_acoes "$ID07")"
nova_t21 "sem anexo"
confere "exclusão: ação de teste criada -> 201" 201 "$CODE"
confere "exclusão: total O07 +1 antes de excluir" "$((T7 + 1))" "$(total_acoes "$ID07")"
req DELETE "$A?id=$T21_ID"
confere "DELETE ação sem anexo -> 200" 200 "$CODE"
campo "DELETE sem anexo: ok e mensagem" '[d["ok"], d["mensagem"]]' '[true, "Ação excluída com sucesso."]'
campo "DELETE sem anexo: arquivo_removido false" 'd["arquivo_removido"]' false
campo "DELETE sem anexo: sem aviso" '"aviso" in d' false
req GET "$A?id=$T21_ID"
confere "GET depois de excluir -> 404" 404 "$CODE"
confere "total O07 volta ao valor original" "$T7" "$(total_acoes "$ID07")"
req DELETE "$A?id=$T21_ID"
confere "excluir a mesma ação de novo -> 404" 404 "$CODE"
campo "excluir de novo: mensagem" 'd["erro"]' '"Ação não encontrada."'
req DELETE "$A?id=999999";  confere "DELETE id inexistente -> 404" 404 "$CODE"
req DELETE "$A?id=abc";     confere "DELETE id=abc -> 422" 422 "$CODE"
campo "DELETE id=abc: mensagem" 'd["erro"]' '"Os dados enviados são inválidos. Recarregue a página e tente novamente."'
req DELETE "$A?id=0";       confere "DELETE id=0 -> 422" 422 "$CODE"
req DELETE "$A?id=-1";      confere "DELETE id=-1 -> 422" 422 "$CODE"
req DELETE "$A?id[]=1";     confere "DELETE id[]=1 -> 422" 422 "$CODE"
req DELETE "$A";            confere "DELETE sem id -> 422" 422 "$CODE"
req PUT "$A?id=$ID_FORM";   confere "PUT continua 405" 405 "$CODE"
req PATCH "$A?id=$ID_FORM"; confere "PATCH continua 405" 405 "$CODE"
req GET "$A?id=$ACAO_COM_ANEXO"
confere "ação demo com anexo intacta -> 200" 200 "$CODE"
campo "ação demo com anexo: arquivo existe" 'd["acao"]["anexo"]["existe"]' true
req GET "$A?id=$ACAO_SEM_ANEXO"
confere "ação demo sem anexo intacta -> 200" 200 "$CODE"

# ---------- i) validação no servidor (T22) ----------
# Matriz de validação de ações (cadastro e edição) e de login. Cada caso inválido confere
# o status HTTP, o campo em "campos" e que NADA mudou no banco (snapshot de todas as ações
# das duas ofertas + da ação editada antes e depois). Títulos de teste começam com "T22-TMP";
# as ações criadas são removidas no final (limpar). Ações e arquivos demo não são tocados.
echo "-- i) validação (T22) --"
PHP_LOG_ANTES=0
if [ -n "${PHP_ERROR_LOG:-}" ] && [ -f "$PHP_ERROR_LOG" ]; then PHP_LOG_ANTES="$(wc -l <"$PHP_ERROR_LOG")"; fi

rep() { head -c "$2" /dev/zero | tr '\0' "$1"; }   # rep CARACTERE_ASCII N
repu() { local i out=""; for ((i = 0; i < $2; i++)); do out="$out$1"; done; printf '%s' "$out"; }  # repu "é" N

TARGET=""
snap() { # estado de todas as ações das duas ofertas (+ a ação alvo, se houver)
    local s
    req GET "$A?oferta_id=$ID07"; s="$BODY"
    req GET "$A?oferta_id=$ID35"; s="$s$BODY"
    if [ -n "$TARGET" ]; then req GET "$A?id=$TARGET"; s="$s$BODY"; fi
    printf '%s' "$s"
}
sem_mudanca() { # snapshot_antes, descrição
    local depois
    depois="$(snap)"
    if [ "$1" = "$depois" ]; then ok "$2: nada gravado ou alterado"; else falha "$2: nada gravado ou alterado" "o banco mudou"; fi
}

declare -A PADRAO
corpo_com() { # campo valor_json_bruto ("__OMITIR__" omite o campo)
    local k out="" v
    PADRAO=([titulo]='"T22-TMP ok"' [descricao]='"d"' [responsavel]='"r"' [situacao]='"Planejada"' [prazo]='"2027-01-01"' [oferta_id]="$ID07")
    if [ -n "$1" ]; then PADRAO[$1]="$2"; fi
    for k in oferta_id titulo descricao responsavel situacao prazo; do
        if [ "$k" = oferta_id ] && [ "$MODO" = edição ]; then continue; fi
        v="${PADRAO[$k]}"
        if [ "$v" = "__OMITIR__" ]; then continue; fi
        out="$out${out:+,}\"$k\":$v"
    done
    printf '{%s}' "$out"
}
form_com() { # campo valor_urlencoded
    local k out="" v
    PADRAO=([titulo]='T22-TMP+ok' [descricao]='d' [responsavel]='r' [situacao]='Planejada' [prazo]='2027-01-01' [oferta_id]="$ID07")
    if [ -n "$1" ]; then PADRAO[$1]="$2"; fi
    for k in oferta_id titulo descricao responsavel situacao prazo; do
        if [ "$k" = oferta_id ] && [ "$MODO" = edição ]; then continue; fi
        out="$out${out:+&}$k=${PADRAO[$k]}"
    done
    printf '%s' "$out"
}

# rejeita_v DESCRIÇÃO CAMPO CORPO_JSON: 422 com erro no campo, formato padrão e banco intacto
rejeita_v() {
    local antes d="$MODO: $1"
    antes="$(snap)"
    post_json "$CAM" "$3"
    confere "$d -> 422" 422 "$CODE"
    campo "$d: mensagem no campo $2" "isinstance(d[\"campos\"].get(\"$2\"), str) and d[\"campos\"][\"$2\"]!=\"\"" true
    campo "$d: formato {ok:false, erro, campos}" '[d["ok"], d["erro"]]' '[false, "Corrija os campos indicados."]'
    sem_mudanca "$antes" "$d"
}
caso() { rejeita_v "$1" "$2" "$(corpo_com "$2" "$3")"; }
caso_form() { # descrição campo valor_urlencoded
    local antes d="$MODO: formulário, $1"
    antes="$(snap)"
    req POST "$CAM" --data-binary "$(form_com "$2" "$3")"
    confere "$d -> 422" 422 "$CODE"
    campo "$d: mensagem no campo $2" "isinstance(d[\"campos\"].get(\"$2\"), str) and d[\"campos\"][\"$2\"]!=\"\"" true
    sem_mudanca "$antes" "$d"
}
# recusa_400 DESCRIÇÃO ARQUIVO: corpo JSON malformado -> 400 e banco intacto
recusa_400() {
    local antes d="$MODO: $1"
    antes="$(snap)"
    req POST "$CAM" -H 'Content-Type: application/json; charset=utf-8' --data-binary "@$2"
    confere "$d -> 400" 400 "$CODE"
    campo "$d: mensagem" 'd["erro"]' '"Os dados enviados são inválidos. Recarregue a página e tente novamente."'
    sem_mudanca "$antes" "$d"
}
# aceita DESCRIÇÃO CAMPO VALOR_JSON EXPRESSÃO_PY ESPERADO: caso válido (201 no cadastro, 200 na edição)
aceita() {
    local esperado=200 d="$MODO: $1"
    if [ "$MODO" = cadastro ]; then esperado=201; fi
    post_json "$CAM" "$(corpo_com "$2" "$3")"
    confere "$d -> $esperado" "$esperado" "$CODE"
    if [ "$MODO" = cadastro ]; then guardar_criada; fi
    if [ -n "$4" ]; then campo "$d: valor gravado" "$4" "$5"; fi
}

matriz_acao() {
    local f max M
    # --- textos: título, descrição, responsável ---
    for f in titulo descricao responsavel; do
        case "$f" in titulo) max=150 ;; descricao) max=2000 ;; responsavel) max=100 ;; esac
        caso "$f vazio" "$f" '""'
        caso "$f só com espaços" "$f" '"     "'
        caso "$f com $((max + 1)) caracteres" "$f" "\"$(rep x $((max + 1)))\""
        caso "$f com $((max + 1)) caracteres acentuados" "$f" "\"$(repu é $((max + 1)))\""
        caso "$f null" "$f" 'null'
        caso "$f ausente" "$f" '__OMITIR__'
        caso "$f número" "$f" '123'
        caso "$f booleano" "$f" 'true'
        caso "$f array" "$f" '["a"]'
        caso "$f objeto" "$f" '{"a":1}'
        caso "$f com byte nulo no meio" "$f" '"a\u0000b"'
        caso "$f com byte nulo no fim" "$f" '"abc\u0000"'
        caso "$f só com byte nulo" "$f" '"\u0000"'
        caso "$f com \\x01" "$f" '"a\u0001b"'
        caso "$f com \\x08" "$f" '"a\u0008b"'
        caso "$f com \\x0B no começo" "$f" '"\u000babc"'
        caso "$f com \\x0C" "$f" '"a\u000cb"'
        caso "$f com \\x1F" "$f" '"a\u001fb"'
        caso "$f com DEL (\\x7F)" "$f" '"a\u007fb"'
        caso "$f com controle C1 (U+0081)" "$f" '"a\u0081b"'
        caso "$f com controle C1 (U+009F) no fim" "$f" '"abc\u009f"'
        caso_form "$f com UTF-8 inválido" "$f" 'a%FFb'
        caso_form "$f com UTF-8 truncado" "$f" 'ab%C3'
        caso_form "$f com byte nulo" "$f" 'a%00b'
    done
    for f in titulo responsavel; do
        caso "$f com \\n no meio" "$f" '"a\nb"'
        caso "$f com \\r\\n" "$f" '"a\r\nb"'
        caso "$f com \\n no fim" "$f" '"abc\n"'
        caso "$f com tabulação" "$f" '"a\tb"'
        caso "$f com separador de linha Unicode" "$f" '"a b"'
    done
    caso "descrição só com quebras e tabulação" descricao '" \n\t\r\n "'
    # --- situação ---
    for s in '""' '"   "' 'null' '__OMITIR__' '"concluida"' '"Concluida"' '"CONCLUÍDA"' '"Em Andamento"' '"planejada"' '"Cancelada"' '1' 'true' '[]' '{}' '["Planejada"]' '"Planejada\u0000"' '"Plan\u0000ejada"'; do
        caso "situação $s" situacao "$s"
    done
    # --- prazo ---
    for p in '""' '"   "' 'null' '__OMITIR__' '"2026-02-30"' '"2023-02-29"' '"30/11/2026"' '"2026-13-01"' '"2026-00-10"' '"2026-1-5"' '"26-01-01"' '"abc"' '"2026-11-30 10:00"' '"2026-11-30T00:00:00"' '20261130' 'true' '[]' '{}' '"2026-11-30\u0000"' '"2026-11-3\u0000"'; do
        caso "prazo $p" prazo "$p"
    done
    for p in '"0000-00-00"' '"0001-01-01"' '"1000-01-01"' '"1999-12-31"' '"2101-01-01"' '"9999-12-31"'; do
        caso "prazo fora do intervalo $p" prazo "$p"
    done
    post_json "$CAM" "$(corpo_com prazo '"1999-12-31"')"
    campo "$MODO: mensagem do prazo fora do intervalo" 'd["campos"]["prazo"]' '"Informe um prazo entre 2000 e 2100."'
    post_json "$CAM" "$(corpo_com prazo '"2026-02-30"')"
    campo "$MODO: mensagem do prazo impossível" 'd["campos"]["prazo"]' '"Informe uma data válida."'
    caso_form "prazo vazio" prazo ''
    # --- oferta_id (só no cadastro) ---
    if [ "$MODO" = cadastro ]; then
        for o in '__OMITIR__' 'null' '""' '0' '-1' '1.5' '"abc"' '"01"' '"1e3"' '"0x1"' '[1]' '{}' 'true' '9999999999' '"9999999999"' '"1\u0000"'; do
            caso "oferta_id $o" oferta_id "$o"
        done
        # oferta inexistente: 404, nada gravado
        local antes; antes="$(snap)"
        post_json "$CAM" "$(corpo_com oferta_id 999999)"
        confere "$MODO: oferta_id inexistente -> 404" 404 "$CODE"
        campo "$MODO: oferta inexistente: mensagem" 'd["erro"]' '"Oferta não encontrada."'
        sem_mudanca "$antes" "$MODO: oferta inexistente"
    fi
    # --- corpos vazios ---
    local nomes_todos='["descricao", "oferta_id", "prazo", "responsavel", "situacao", "titulo"]'
    if [ "$MODO" = edição ]; then nomes_todos='["descricao", "prazo", "responsavel", "situacao", "titulo"]'; fi
    local c antes
    for c in '' '   ' 'null' '[]' '{}' '[1,2]'; do
        antes="$(snap)"
        post_json "$CAM" "$c"
        confere "$MODO: corpo JSON '$c' -> 422" 422 "$CODE"
        campo "$MODO: corpo JSON '$c': lista todos os campos obrigatórios" 'sorted(d["campos"].keys())' "$nomes_todos"
        campo "$MODO: corpo JSON '$c': formato" '[d["ok"], d["erro"]]' '[false, "Corrija os campos indicados."]'
        sem_mudanca "$antes" "$MODO: corpo JSON '$c'"
    done
    antes="$(snap)"
    req POST "$CAM" -d ""
    confere "$MODO: formulário vazio -> 422" 422 "$CODE"
    campo "$MODO: formulário vazio: lista todos os campos obrigatórios" 'sorted(d["campos"].keys())' "$nomes_todos"
    sem_mudanca "$antes" "$MODO: formulário vazio"
    # --- JSON malformado / UTF-8 inválido dentro do JSON: 400 ---
    printf '%s' '{"titulo": quebrado' >"$TMP/m1.json"; recusa_400 "JSON malformado" "$TMP/m1.json"
    printf '%s' '"só texto"' >"$TMP/m2.json"; recusa_400 "JSON escalar (texto)" "$TMP/m2.json"
    printf '%s' '123' >"$TMP/m3.json"; recusa_400 "JSON escalar (número)" "$TMP/m3.json"
    printf '{"titulo":"a\xffb","descricao":"d","situacao":"Planejada","responsavel":"r","prazo":"2027-01-01"}' >"$TMP/m4.json"
    recusa_400 "JSON com UTF-8 inválido" "$TMP/m4.json"
    printf '%s' '{"titulo":"a\ud800b"}' >"$TMP/m5.json"; recusa_400 "JSON com surrogate solto" "$TMP/m5.json"
    # --- vários erros juntos ---
    post_json "$CAM" "$(corpo_com titulo '""' | sed 's/"descricao":"d"/"descricao":""/; s/"prazo":"2027-01-01"/"prazo":"1999-01-01"/; s/"situacao":"Planejada"/"situacao":"x"/; s/"responsavel":"r"/"responsavel":["a"]/')"
    confere "$MODO: vários erros juntos -> 422" 422 "$CODE"
    campo "$MODO: vários erros: 5 campos" 'sorted(d["campos"].keys())' '["descricao", "prazo", "responsavel", "situacao", "titulo"]'
    # --- campos extras desconhecidos: ignorados ---
    local extras='"id":99999,"criado_em":"2000-01-01 00:00:00","anexo_arquivo":"hack.php","anexo_nome_original":"hack.php","oferta_id_x":1,"admin":true'
    local base; base="$(corpo_com '' '')"
    post_json "$CAM" "${base%\}},$extras}"
    if [ "$MODO" = cadastro ]; then
        confere "cadastro com campos extras -> 201" 201 "$CODE"
        guardar_criada
        campo "cadastro: id gerado pelo banco (extra 'id' ignorado)" 'd["acao"]["id"]!=99999' true
        campo "cadastro: criado_em não veio do corpo" 'd["acao"]["criado_em"].startswith("2000")' false
        campo "cadastro: sem anexo (extras anexo_* ignorados)" 'd["acao"]["anexo"]' null
    else
        confere "edição com campos extras -> 200" 200 "$CODE"
        campo "edição: id inalterado" 'd["acao"]["id"]' "$TARGET"
        campo "edição: criado_em inalterado" 'd["acao"]["criado_em"]' "$CRIADO_EM_ALVO"
        campo "edição: anexo inalterado (extras anexo_* ignorados)" '[d["acao"]["anexo"]["arquivo"], d["acao"]["anexo"]["nome_original"]]' '["teste_t22_x.pdf", "teste.txt"]'
        campo "edição: oferta inalterada" 'd["acao"]["oferta_id"]' "$ID07"
    fi
    # --- regressão: valores válidos continuam aceitos ---
    aceita "acentos e emoji" titulo '"T22-TMP ação é ü ç ✓ 😀"' 'd["acao"]["titulo"]=="T22-TMP ação é ü ç ✓ \U0001F600"' true
    aceita "aspas e SQL" titulo "\"T22-TMP '; DROP TABLE acao; -- \\\"aspas\\\"\"" 'd["acao"]["titulo"]=="T22-TMP \x27; DROP TABLE acao; -- \"aspas\""' true
    aceita "<script> como texto" descricao '"<script>alert(1)</script>"' 'd["acao"]["descricao"]' '"<script>alert(1)</script>"'
    aceita "descrição com quebras e tabulação" descricao '"linha1\nlinha2\r\nlinha3\ttab"' 'd["acao"]["descricao"]=="linha1\nlinha2\r\nlinha3\ttab"' true
    aceita "título com 150 caracteres" titulo "\"$(rep x 150)\"" 'len(d["acao"]["titulo"])' 150
    aceita "título com 150 caracteres acentuados" titulo "\"$(repu é 150)\"" 'len(d["acao"]["titulo"])' 150
    aceita "descrição com 2000 caracteres" descricao "\"$(rep d 2000)\"" 'len(d["acao"]["descricao"])' 2000
    aceita "descrição com 2000 caracteres acentuados" descricao "\"$(repu ã 2000)\"" 'len(d["acao"]["descricao"])' 2000
    aceita "responsável com 100 caracteres" responsavel "\"$(rep r 100)\"" 'len(d["acao"]["responsavel"])' 100
    aceita "responsável com apóstrofo e acento" responsavel "\"José d'Ávila\"" 'd["acao"]["responsavel"]=="José d\x27Ávila"' true
    aceita "título e responsável com espaços nas pontas" responsavel '"  Ana  "' 'd["acao"]["responsavel"]' '"Ana"'
    aceita "situação Concluída" situacao '"Concluída"' 'd["acao"]["situacao"]' '"Concluída"'
    aceita "situação Em andamento" situacao '"Em andamento"' 'd["acao"]["situacao"]' '"Em andamento"'
    aceita "prazo no passado (2020-01-31)" prazo '"2020-01-31"' 'd["acao"]["prazo"]' '"2020-01-31"'
    aceita "prazo limite inferior (2000-01-01)" prazo '"2000-01-01"' 'd["acao"]["prazo"]' '"2000-01-01"'
    aceita "prazo limite superior (2100-12-31)" prazo '"2100-12-31"' 'd["acao"]["prazo"]' '"2100-12-31"'
    aceita "prazo bissexto (2024-02-29)" prazo '"2024-02-29"' 'd["acao"]["prazo"]' '"2024-02-29"'
    aceita "prazo no futuro (2035-06-15)" prazo '"2035-06-15"' 'd["acao"]["prazo"]' '"2035-06-15"'
    if [ "$MODO" = cadastro ]; then
        aceita "oferta_id como texto" oferta_id "\"$ID35\"" 'd["acao"]["oferta"]["codigo"]' '"O35"'
    fi
    aceita "caso de referência (tudo válido)" '' '' 'd["ok"]' true
}

# ações de teste: uma a ser editada (com anexo fictício, para provar que a edição não o altera)
MODO=cadastro; CAM="$A"; TARGET=""
post_json "$A" "{$O7,\"titulo\":\"T22-TMP alvo da edição\",$BASE}"
confere "T22: ação-alvo criada -> 201" 201 "$CODE"
guardar_criada
ID_T22="$(val 'd["acao"]["id"]')"
php_t21 anexo "$ID_T22" teste_t22_x.pdf >/dev/null
req GET "$A?id=$ID_T22"
CRIADO_EM_ALVO="$(val 'd["acao"]["criado_em"]')"
campo "T22: ação-alvo com anexo fictício" 'd["acao"]["anexo"]["arquivo"]' '"teste_t22_x.pdf"'

echo "-- i) validação: cadastro --"
MODO=cadastro; CAM="$A"; TARGET=""
matriz_acao
echo "-- i) validação: edição --"
MODO=edição; CAM="$A?id=$ID_T22"; TARGET="$ID_T22"
matriz_acao
MODO=cadastro; TARGET=""

# --- login ---
echo "-- i) validação: login --"
JAR_ORIG="$JAR"; JAR="$TMP/cookies_login.txt"; : >"$JAR"
LG=/api/login.php
login_rej() { # descrição campo corpo_json
    post_json "$LG" "$3"
    confere "login: $1 -> 422" 422 "$CODE"
    campo "login: $1: mensagem no campo $2" "isinstance(d[\"campos\"].get(\"$2\"), str) and d[\"campos\"][\"$2\"]!=\"\"" true
    campo "login: $1: formato {ok:false, erro, campos}" '[d["ok"], isinstance(d["erro"], str) and d["erro"]!="", isinstance(d["campos"], dict)]' '[false, true, true]'
}
login_401() { # descrição corpo_json
    post_json "$LG" "$2"
    confere "login: $1 -> 401" 401 "$CODE"
    campo "login: $1: mensagem genérica" 'd["erro"]' '"Login ou senha inválidos."'
}
login_rej "login vazio" login '{"login":"","senha":"demo123"}'
login_rej "login só com espaços" login '{"login":"   ","senha":"demo123"}'
login_rej "senha vazia" senha '{"login":"demo","senha":""}'
login_rej "senha só com espaços" senha '{"login":"demo","senha":"   "}'
login_rej "login ausente" login '{"senha":"demo123"}'
login_rej "senha ausente" senha '{"login":"demo"}'
for c in '{}' '[]' 'null' ''; do
    login_rej "corpo '$c': login" login "$c"
    campo "login: corpo '$c': lista login e senha" 'sorted(d["campos"].keys())' '["login", "senha"]'
done
for v in 123 true '["demo"]' '{"a":1}' null 1.5; do
    login_rej "login do tipo $v" login "{\"login\":$v,\"senha\":\"demo123\"}"
    login_rej "senha do tipo $v" senha "{\"login\":\"demo\",\"senha\":$v}"
done
login_rej "login com 101 caracteres" login "{\"login\":\"$(rep a 101)\",\"senha\":\"demo123\"}"
login_rej "senha com 201 caracteres" senha "{\"login\":\"demo\",\"senha\":\"$(rep a 201)\"}"
login_rej "senha gigante (50000 caracteres)" senha "{\"login\":\"demo\",\"senha\":\"$(rep a 50000)\"}"
login_rej "login gigante (50000 caracteres)" login "{\"login\":\"$(rep a 50000)\",\"senha\":\"demo123\"}"
login_rej "login com byte nulo" login '{"login":"de\u0000mo","senha":"demo123"}'
login_rej "login com byte nulo no fim" login '{"login":"demo\u0000","senha":"demo123"}'
login_rej "login com quebra de linha" login '{"login":"de\nmo","senha":"demo123"}'
req POST "$LG" --data-binary 'login=a%FFb&senha=x'
confere "login: formulário com UTF-8 inválido -> 422" 422 "$CODE"
campo "login: formulário com UTF-8 inválido: campo login" '"login" in d["campos"]' true
req POST "$LG" --data-binary 'login=demo&senha[]=x'
confere "login: formulário com senha array -> 422" 422 "$CODE"
campo "login: formulário com senha array: campo senha" '"senha" in d["campos"]' true
req POST "$LG" --data-binary 'login[a]=demo&senha=x'
confere "login: formulário com login array -> 422" 422 "$CODE"
req POST "$LG" --data-binary 'login=&senha='
confere "login: formulário vazio -> 422" 422 "$CODE"
campo "login: formulário vazio: login e senha" 'sorted(d["campos"].keys())' '["login", "senha"]'
req GET /api/me.php
confere "login: nenhuma rejeição criou sessão (me -> 401)" 401 "$CODE"
login_401 "senha errada" '{"login":"demo","senha":"errada"}'
login_401 "login inexistente" '{"login":"naoexiste","senha":"demo123"}'
login_401 "senha com espaço no começo" '{"login":"demo","senha":" demo123"}'
login_401 "login com 100 caracteres (limite)" "{\"login\":\"$(rep a 100)\",\"senha\":\"demo123\"}"
login_401 "senha com 200 caracteres (limite)" "{\"login\":\"demo\",\"senha\":\"$(rep a 200)\"}"
login_401 "login com acento e emoji" '{"login":"josé 😀","senha":"x"}'
login_401 "login com aspas e SQL" "{\"login\":\"x' OR '1'='1\",\"senha\":\"x\"}"
req GET /api/me.php
confere "login: credenciais inválidas não criam sessão (me -> 401)" 401 "$CODE"
req POST "$LG" -d 'login=demo&senha=demo123'
confere "login: formulário urlencoded válido -> 200" 200 "$CODE"
req POST /api/logout.php
post_json "$LG" '{"login":"  demo  ","senha":"demo123"}'
confere "login: login com espaços nas pontas é aparado -> 200" 200 "$CODE"
campo "login: devolve ok:true" 'd["ok"]' true
req GET /api/me.php
confere "login: sessão criada após login válido (me -> 200)" 200 "$CODE"
req POST /api/logout.php
JAR="$JAR_ORIG"

# parâmetros de URL inválidos: 422 também traz "campos"
req GET "/api/acoes.php?id=abc"
campo "422 de parâmetro (acoes ?id=abc) traz campos.id" '"id" in d["campos"]' true
req GET "/api/resultado.php?oferta_id=abc"
campo "422 de parâmetro (resultado) traz campos.oferta_id" '"oferta_id" in d["campos"]' true
req GET "/api/historico.php"
campo "422 de parâmetro (historico) traz campos.oferta_id" '"oferta_id" in d["campos"]' true
req DELETE "$A?id=abc"
campo "422 de parâmetro (DELETE) traz campos.id" '"id" in d["campos"]' true

# log de erros do PHP: nenhuma linha nova (opcional: PHP_ERROR_LOG=caminho do error_log do servidor)
if [ -n "${PHP_ERROR_LOG:-}" ]; then
    DEPOIS=0; [ -f "$PHP_ERROR_LOG" ] && DEPOIS="$(wc -l <"$PHP_ERROR_LOG")"
    confere "log do PHP sem warning/notice/erro durante a validação" "$PHP_LOG_ANTES" "$DEPOIS"
else
    echo "(PHP_ERROR_LOG não informado: log do PHP não conferido)"
fi

# ---------- j) acoes: upload de anexo (T23/T24) ----------
# Cria ações "T23-TMP" com arquivos de teste gerados em $TMP e, no fim, exclui tudo pelo
# DELETE (que apaga o arquivo físico). Compara a listagem de app/uploads/ antes e depois.
# As ações e os arquivos demo e o .htaccess nunca são tocados.
echo "-- j) acoes: upload de anexo (T23/T24) --"
UP="$RAIZ/app/uploads"
# curl nativo do Windows não entende /tmp do Git Bash em -F "@arquivo": usa caminho com C:/ quando houver cygpath
T23="$(cygpath -m "$TMP" 2>/dev/null || printf "%s" "$TMP")/t23"; mkdir -p "$T23"
lista_up() { ls -A "$UP" | LC_ALL=C sort; }
lista_up >"$TMP/up_antes.txt"
UP_ANTES="$(cat "$TMP/up_antes.txt")"
APP_ANTES="$(ls -A "$RAIZ/app" | LC_ALL=C sort)"
T23_PARES=()   # "id:arquivo" das ações criadas aqui (arquivo vazio = sem anexo)
CAMPOS_T23=(--form-string "oferta_id=$ID07" --form-string "descricao=desc"
    --form-string "situacao=Planejada" --form-string "responsavel=Resp" --form-string "prazo=2027-01-01")

# arquivos de teste pequenos e reais (o finfo reconhece pelo conteúdo)
printf '%%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%%%EOF\n' >"$T23/ok.pdf"
printf '%%PDF-1.4\n2 0 obj<<>>endobj\ntrailer<<>>\n%%%%EOF\n' >"$T23/ok2.pdf"
printf '%s' 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/q842iQAAAABJRU5ErkJggg==' | base64 -d >"$T23/ok.png"
printf '\xff\xd8\xff\xe0\x00\x10JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00\xff\xd9' >"$T23/ok.jpg"
printf 'texto simples\n' >"$T23/ok.txt"
printf '<?php echo "x"; ?>\n' >"$T23/codigo.php"
: >"$T23/vazio.pdf"
pdf_grande() { { printf '%%PDF-1.4\n'; head -c $(($1 - 9)) /dev/zero; } >"$2"; }   # tamanho, arquivo
pdf_grande 2097152 "$T23/2mb.pdf"
pdf_grande 2097153 "$T23/2mb_mais1.pdf"
pdf_grande 3145728 "$T23/3mb.pdf"
pdf_grande 9437184 "$T23/9mb.pdf"
confere "arquivo de teste de exatamente 2 MB" 2097152 "$(wc -c <"$T23/2mb.pdf" | tr -d ' ')"

envia_anexo() { # título, arquivo, nome enviado ao servidor
    req POST "$A" "${CAMPOS_T23[@]}" --form-string "titulo=$1" -F "anexo=@$2;filename=$3"
}
envia_anexo_utf8() { # igual a envia_anexo, mas o nome do arquivo vai por -K (preserva UTF-8 em qualquer sistema)
    printf 'form = "anexo=@%s;filename=\\"%s\\""\n' "$2" "$3" >"$TMP/curl_utf8.cfg"
    req POST "$A" "${CAMPOS_T23[@]}" --form-string "titulo=$1" -K "$TMP/curl_utf8.cfg"
}
ENVIA=envia_anexo
# Cadastro com anexo válido: confere 201, anexo no formato acao_<16 hex>.<ext>, o GET ?id=,
# o arquivo em app/uploads/ e o download pelo servidor (idênticos ao original).
sobe_ok() { # descrição, arquivo, nome enviado, extensão armazenada, nome original esperado
    "$ENVIA" "T23-TMP $1" "$2" "$3"
    confere "$1 -> 201" 201 "$CODE"
    guardar_criada
    T23_ID="$(val 'd["acao"]["id"]')"
    T23_ARQ="$(val 'd["acao"]["anexo"]["arquivo"]' | tr -d '"')"
    T23_PARES+=("$T23_ID:$T23_ARQ")
    campo "$1: arquivo acao_<16 hex>.$4" '__import__("re").fullmatch(r"acao_[0-9a-f]{16}\.'"$4"'", d["acao"]["anexo"]["arquivo"]) is not None' true
    # compara o texto (não embute o nome na expressão Python: argumentos perdem UTF-8 no Windows)
    confere "$1: nome_original" "\"$5\"" "$(val 'd["acao"]["anexo"]["nome_original"]')"
    campo "$1: existe true e url" '[d["acao"]["anexo"]["existe"], d["acao"]["anexo"]["url"] == "../uploads/" + d["acao"]["anexo"]["arquivo"]]' '[true, true]'
    req GET "$A?id=$T23_ID"
    confere "$1: GET ?id= devolve o mesmo nome_original" "\"$5\"" "$(val 'd["acao"]["anexo"]["nome_original"]')"
    campo "$1: GET ?id= devolve o mesmo arquivo e existe" '[d["acao"]["anexo"]["arquivo"] == "'"$T23_ARQ"'", d["acao"]["anexo"]["existe"]]' '[true, true]'
    if [ -f "$UP/$T23_ARQ" ] && cmp -s "$2" "$UP/$T23_ARQ"; then ok "$1: arquivo em app/uploads/ idêntico ao original"; else falha "$1: arquivo em app/uploads/ idêntico ao original"; fi
    curl -s -o "$TMP/baixado.bin" "$URL/uploads/$T23_ARQ"
    if cmp -s "$2" "$TMP/baixado.bin"; then ok "$1: download pelo servidor idêntico"; else falha "$1: download pelo servidor idêntico"; fi
}
# Cadastro recusado: 422 só com campos.anexo, nenhum arquivo novo e nada gravado no banco.
rejeita_anexo() { # descrição, arquivo, nome enviado, mensagem esperada
    local antes t0
    antes="$(lista_up)"; t0="$(total_acoes "$ID07")"
    envia_anexo "T23-TMP rejeitado" "$2" "$3"
    confere "$1 -> 422" 422 "$CODE"
    campo "$1: mensagem" 'd["campos"]["anexo"]' "\"$4\""
    campo "$1: só o campo anexo" 'list(d["campos"].keys())' '["anexo"]'
    confere "$1: nenhum arquivo novo em app/uploads/" "$antes" "$(lista_up)"
    confere "$1: nada gravado no banco" "$t0" "$(total_acoes "$ID07")"
}

MSG_TIPO="O anexo deve ser um arquivo PDF, PNG, JPG ou JPEG."
MSG_2MB="O anexo deve ter no máximo 2 MB."

# sem login: 401 (a sessão é encerrada só no fim; aqui usa um cookie jar vazio)
CODE="$(curl -s -o /dev/null -w '%{http_code}' -X POST -F 'titulo=x' -F "anexo=@$T23/ok.pdf" "$URL$A")"
confere "cadastro multipart com anexo sem sessão -> 401" 401 "$CODE"

# sem anexo: multipart (campo ausente) e JSON continuam funcionando
req POST "$A" "${CAMPOS_T23[@]}" --form-string "titulo=T23-TMP multipart sem anexo"
confere "cadastro multipart sem anexo -> 201" 201 "$CODE"
guardar_criada; ID_T23_SEM="$(val 'd["acao"]["id"]')"; T23_PARES+=("$ID_T23_SEM:")
campo "multipart sem anexo: anexo null" 'd["acao"]["anexo"]' null
post_json "$A" "{$O7,\"titulo\":\"T23-TMP json sem anexo\",$BASE}"
confere "cadastro JSON sem anexo -> 201" 201 "$CODE"
guardar_criada; T23_PARES+=("$(val 'd["acao"]["id"]'):")
campo "JSON sem anexo: anexo null" 'd["acao"]["anexo"]' null

# anexos válidos (inclui extensão em maiúsculas e exatamente 2 MB)
sobe_ok "anexo PDF" "$T23/ok.pdf" "plano.pdf" pdf "plano.pdf"
sobe_ok "anexo PNG" "$T23/ok.png" "grafico.png" png "grafico.png"
sobe_ok "anexo JPG" "$T23/ok.jpg" "foto.jpg" jpg "foto.jpg"
sobe_ok "anexo JPEG" "$T23/ok.jpg" "imagem.jpeg" jpeg "imagem.jpeg"
sobe_ok "anexo .PDF maiusculo" "$T23/ok.pdf" "RELATORIO.PDF" pdf "RELATORIO.PDF"
sobe_ok "anexo .JPG maiusculo" "$T23/ok.jpg" "FOTO.JPG" jpg "FOTO.JPG"
sobe_ok "anexo de exatamente 2 MB" "$T23/2mb.pdf" "dois_mb.pdf" pdf "dois_mb.pdf"

# dois cadastros com o mesmo nome original: nomes armazenados diferentes, nada sobrescrito
sobe_ok "mesmo nome 1" "$T23/ok.pdf" "igual.pdf" pdf "igual.pdf"; ARQ_1="$T23_ARQ"
sobe_ok "mesmo nome 2" "$T23/ok2.pdf" "igual.pdf" pdf "igual.pdf"; ARQ_2="$T23_ARQ"
if [ "$ARQ_1" != "$ARQ_2" ]; then ok "mesmo nome original: nomes armazenados diferentes"; else falha "mesmo nome original: nomes armazenados diferentes"; fi
if cmp -s "$T23/ok.pdf" "$UP/$ARQ_1" && cmp -s "$T23/ok2.pdf" "$UP/$ARQ_2"; then ok "mesmo nome original: nenhum sobrescreveu o outro"; else falha "mesmo nome original: nenhum sobrescreveu o outro"; fi

# rejeições (422, nada gravado, nenhum arquivo novo)
rejeita_anexo "anexo .txt" "$T23/ok.txt" "notas.txt" "$MSG_TIPO"
rejeita_anexo "anexo .exe" "$T23/ok.txt" "programa.exe" "$MSG_TIPO"
rejeita_anexo "anexo .zip" "$T23/ok.txt" "pacote.zip" "$MSG_TIPO"
rejeita_anexo "anexo .php" "$T23/codigo.php" "shell.php" "$MSG_TIPO"
rejeita_anexo "anexo sem extensão" "$T23/ok.pdf" "semextensao" "$MSG_TIPO"
rejeita_anexo "anexo .pdf.exe" "$T23/ok.pdf" "plano.pdf.exe" "$MSG_TIPO"
if php -r 'exit(class_exists("finfo") ? 0 : 1);' >/dev/null 2>&1; then
    rejeita_anexo "código PHP renomeado para .pdf" "$T23/codigo.php" "falso.pdf" "$MSG_TIPO"
    rejeita_anexo "texto renomeado para .png" "$T23/ok.txt" "falso.png" "$MSG_TIPO"
else
    echo "(extensão fileinfo ausente no PHP CLI: conferência do conteúdo com finfo ignorada)"
fi
rejeita_anexo "anexo vazio (0 bytes)" "$T23/vazio.pdf" "vazio.pdf" "O anexo enviado está vazio."
rejeita_anexo "anexo com 2 MB + 1 byte" "$T23/2mb_mais1.pdf" "grande.pdf" "$MSG_2MB"
rejeita_anexo "anexo de 3 MB" "$T23/3mb.pdf" "tres_mb.pdf" "$MSG_2MB"
rejeita_anexo "corpo acima do post_max_size (9 MB)" "$T23/9mb.pdf" "enorme.pdf" "$MSG_2MB"

# dois arquivos em anexo[]
antes="$(lista_up)"; t0="$(total_acoes "$ID07")"
req POST "$A" "${CAMPOS_T23[@]}" --form-string "titulo=T23-TMP varios" -F "anexo[]=@$T23/ok.pdf;filename=a.pdf" -F "anexo[]=@$T23/ok2.pdf;filename=b.pdf"
confere "dois arquivos em anexo[] -> 422" 422 "$CODE"
campo "anexo[]: mensagem" 'd["campos"]["anexo"]' '"Envie apenas um anexo por ação."'
confere "anexo[]: nenhum arquivo novo em app/uploads/" "$antes" "$(lista_up)"
confere "anexo[]: nada gravado no banco" "$t0" "$(total_acoes "$ID07")"

# arquivo válido com campos inválidos: nada gravado, erros combinados quando aplicável
antes="$(lista_up)"; t0="$(total_acoes "$ID07")"
req POST "$A" "${CAMPOS_T23[@]}" --form-string "titulo=" -F "anexo=@$T23/ok.pdf;filename=valido.pdf"
confere "arquivo válido + título vazio -> 422" 422 "$CODE"
campo "arquivo válido + título vazio: só titulo" 'list(d["campos"].keys())' '["titulo"]'
req POST "$A" "${CAMPOS_T23[@]}" --form-string "titulo=" -F "anexo=@$T23/ok.txt;filename=notas.txt"
confere "arquivo inválido + título vazio -> 422" 422 "$CODE"
campo "arquivo inválido + título vazio: erros combinados" 'sorted(d["campos"].keys())' '["anexo", "titulo"]'
req POST "$A" --form-string "oferta_id=999999" --form-string "titulo=T23-TMP sem oferta" --form-string "descricao=d" \
    --form-string "situacao=Planejada" --form-string "responsavel=R" --form-string "prazo=2027-01-01" -F "anexo=@$T23/ok.pdf;filename=valido.pdf"
confere "arquivo válido + oferta inexistente -> 404" 404 "$CODE"
confere "campos inválidos/oferta inexistente: nenhum arquivo novo" "$antes" "$(lista_up)"
confere "campos inválidos/oferta inexistente: nada gravado no banco" "$t0" "$(total_acoes "$ID07")"

# nomes problemáticos: o disco recebe nome seguro; o banco guarda só o basename limpo
sobe_ok "nome ../../x.pdf" "$T23/ok.pdf" "../../x.pdf" pdf "x.pdf"
if [ ! -e "$RAIZ/x.pdf" ] && [ ! -e "$RAIZ/app/x.pdf" ] && [ ! -e "$UP/x.pdf" ]; then ok "nome ../../x.pdf: nada gravado fora do nome seguro"; else falha "nome ../../x.pdf: nada gravado fora do nome seguro"; fi
sobe_ok "nome a.php.pdf" "$T23/ok.pdf" "a.php.pdf" pdf "a.php.pdf"
NOME_ACENTO="Relatório_ação_😀.pdf"
ENVIA=envia_anexo_utf8; sobe_ok "nome com acentos e emoji (UTF-8)" "$T23/ok.pdf" "$NOME_ACENTO" pdf "$NOME_ACENTO"; ENVIA=envia_anexo
NOME_LONGO="$(printf 'a%.0s' $(seq 1 400)).pdf"
envia_anexo "T23-TMP nome longo" "$T23/ok.pdf" "$NOME_LONGO"
confere "nome com 400 caracteres -> 201" 201 "$CODE"
guardar_criada; T23_PARES+=("$(val 'd["acao"]["id"]'):$(val 'd["acao"]["anexo"]["arquivo"]' | tr -d '"')")
campo "nome longo: 255 caracteres terminando em .pdf" '[len(d["acao"]["anexo"]["nome_original"]), d["acao"]["anexo"]["nome_original"].endswith(".pdf")]' '[255, true]'
envia_anexo "T23-TMP nome de controle" "$T23/ok.pdf" $'\x01\x02.pdf'
confere "nome só com caracteres de controle -> 201" 201 "$CODE"
guardar_criada; T23_PARES+=("$(val 'd["acao"]["id"]'):$(val 'd["acao"]["anexo"]["arquivo"]' | tr -d '"')")
campo "nome de controle: vira anexo.pdf" 'd["acao"]["anexo"]["nome_original"]' '"anexo.pdf"'

# edição com arquivo (T25): adiciona o anexo à ação que não tinha (detalhes na seção l)
req POST "$A?id=$ID_T23_SEM" "${CAMPOS_T23[@]}" --form-string "titulo=T23-TMP multipart sem anexo" -F "anexo=@$T23/ok.pdf;filename=adicionado.pdf"
confere "edição com arquivo -> 200 (anexo adicionado)" 200 "$CODE"
campo "edição com arquivo: anexo_resultado adicionado" 'd["anexo_resultado"]' '"adicionado"'
campo "edição com arquivo: anexo gravado" 'd["acao"]["anexo"]["nome_original"]' '"adicionado.pdf"'
ARQ_T23_SEM="$(val 'd["acao"]["anexo"]["arquivo"]' | tr -d '"')"
for k in "${!T23_PARES[@]}"; do
    [ "${T23_PARES[$k]}" = "$ID_T23_SEM:" ] && T23_PARES[$k]="$ID_T23_SEM:$ARQ_T23_SEM"
done

# exclusão (T21): remove o arquivo físico criado pelos testes
req GET "$A?id=${T23_PARES[2]%%:*}"; ARQ_DEL="$(val 'd["acao"]["anexo"]["arquivo"]' | tr -d '"')"
req DELETE "$A?id=${T23_PARES[2]%%:*}"
confere "DELETE de ação com anexo enviado -> 200" 200 "$CODE"
campo "DELETE com anexo enviado: arquivo_removido true" 'd["arquivo_removido"]' true
if [ ! -e "$UP/$ARQ_DEL" ]; then ok "DELETE com anexo enviado: arquivo físico removido"; else falha "DELETE com anexo enviado: arquivo físico removido"; fi
FALHAS_DEL=0
for par in "${T23_PARES[@]}"; do
    [ "${par%%:*}" = "${T23_PARES[2]%%:*}" ] && continue
    req DELETE "$A?id=${par%%:*}"
    [ "$CODE" = "200" ] || FALHAS_DEL=$((FALHAS_DEL + 1))
    [ -n "${par#*:}" ] && [ -e "$UP/${par#*:}" ] && FALHAS_DEL=$((FALHAS_DEL + 1))
done
confere "exclusão das demais ações de teste remove seus arquivos (falhas)" 0 "$FALHAS_DEL"

# o .htaccess nunca é apagado nem tratado como anexo
nova_t21 "htaccess"; php_t21 anexo "$T21_ID" ".htaccess" >/dev/null
req DELETE "$A?id=$T21_ID"
campo "anexo '.htaccess': arquivo_removido false" 'd["arquivo_removido"]' false
confere "uploads volta exatamente ao estado inicial" "$UP_ANTES" "$(lista_up)"
if [ -f "$UP/.htaccess" ] && [ -f "$UP/demo_plano_acao.pdf" ] && [ -f "$UP/demo_registro_oficina.png" ]; then ok ".htaccess e arquivos demo intactos"; else falha ".htaccess e arquivos demo intactos"; fi
confere "nada novo criado em app/ (fora de uploads)" "$APP_ANTES" "$(ls -A "$RAIZ/app" | LC_ALL=C sort)"

# ---------- k) anexo: persistência no banco (T24) ----------
# Confere que nome original e nome armazenado são gravados JUNTOS e lidos de volta iguais
# (comparando a API com as colunas cruas do banco) e roda scripts/verificar_anexos.php.
# Ações de teste "T24-TMP"; tudo é removido no fim. Ações e arquivos demo não são tocados.
echo "-- k) anexo: persistência no banco (T24) --"
# remove já as ações "T2x-TMP" das seções anteriores (o verificador olha o banco inteiro)
php_limpar_t20 "${CRIADAS[@]}" >/dev/null 2>&1
T24_IDS=()
UP_K_ANTES="$(lista_up)"
confere_raw() { # descrição, id, nome original esperado, arquivo esperado ("" = as duas colunas NULL)
    local raw
    raw="$(php_t24 raw "$2")"
    if [ -z "$4" ]; then
        confere "$1: banco com as duas colunas NULL" '[true, true]' "$(printf '%s' "$raw" | jget '[bool(int(d["nome_nulo"])), bool(int(d["arquivo_nulo"]))]')"
    else
        confere "$1: banco grava nome original" "\"$3\"" "$(printf '%s' "$raw" | jget 'd["nome"]')"
        confere "$1: banco grava nome armazenado" "\"$4\"" "$(printf '%s' "$raw" | jget 'd["arquivo"]')"
    fi
}
envia_t24() { # título, arquivo, nome (UTF-8 via -K); define T24_ID e T24_ARQ
    ENVIA=envia_anexo_utf8; "$ENVIA" "$1" "$2" "$3"; ENVIA=envia_anexo
    guardar_criada
    T24_ID="$(val 'd["acao"]["id"]')"
    T24_ARQ="$(val 'd["acao"]["anexo"]["arquivo"]' | tr -d '"')"
    T24_IDS+=("$T24_ID")
}

# a) cadastro com anexo: API == banco cru, nas duas leituras
envia_t24 "T24-TMP com anexo" "$T23/ok.pdf" "relatório.pdf"
confere "T24 cadastro com anexo -> 201" 201 "$CODE"
confere_raw "T24 com anexo" "$T24_ID" "relatório.pdf" "$T24_ARQ"
campo "T24 com anexo: arquivo acao_<16 hex>.pdf" '__import__("re").fullmatch(r"acao_[0-9a-f]{16}\.pdf", d["acao"]["anexo"]["arquivo"]) is not None' true
req GET "$A?id=$T24_ID"
confere "T24 GET ?id= nome_original" '"relatório.pdf"' "$(val 'd["acao"]["anexo"]["nome_original"]')"
campo "T24 GET ?id= arquivo, url e existe" '[d["acao"]["anexo"]["arquivo"] == "'"$T24_ARQ"'", d["acao"]["anexo"]["url"] == "../uploads/'"$T24_ARQ"'", d["acao"]["anexo"]["existe"]]' '[true, true, true]'
req GET "$A?oferta_id=$ID07"
confere "T24 GET ?oferta_id= nome_original" '"relatório.pdf"' "$(val '[a["anexo"]["nome_original"] for a in d["acoes"] if a["id"] == '"$T24_ID"'][0]')"
campo "T24 GET ?oferta_id= arquivo e existe" '[[a["anexo"]["arquivo"] == "'"$T24_ARQ"'", a["anexo"]["existe"]] for a in d["acoes"] if a["id"] == '"$T24_ID"'][0]' '[true, true]'

# b) cadastro sem anexo (multipart e JSON): NULL, nunca string vazia
req POST "$A" "${CAMPOS_T23[@]}" --form-string "titulo=T24-TMP multipart sem anexo"
confere "T24 multipart sem anexo -> 201" 201 "$CODE"
guardar_criada; T24_ID="$(val 'd["acao"]["id"]')"; T24_IDS+=("$T24_ID")
confere_raw "T24 multipart sem anexo" "$T24_ID" "" ""
post_json "$A" "{$O7,\"titulo\":\"T24-TMP json sem anexo\",$BASE}"
confere "T24 JSON sem anexo -> 201" 201 "$CODE"
guardar_criada; T24_ID="$(val 'd["acao"]["id"]')"; T24_IDS+=("$T24_ID")
confere_raw "T24 JSON sem anexo" "$T24_ID" "" ""

# c) acentos e emoji
NOME_T24="Relatório_ação_😀_ç.pdf"
envia_t24 "T24-TMP acentos e emoji" "$T23/ok.pdf" "$NOME_T24"
confere "T24 nome com acentos e emoji -> 201" 201 "$CODE"
confere_raw "T24 acentos e emoji" "$T24_ID" "$NOME_T24" "$T24_ARQ"
req GET "$A?id=$T24_ID"
confere "T24 acentos e emoji: GET devolve o mesmo nome" "\"$NOME_T24\"" "$(val 'd["acao"]["anexo"]["nome_original"]')"

# d) 255 caracteres multibyte (cerca de 758 bytes) cabem inteiros; 256 viram 255 com a extensão
N255="$(repu "ã" 125)$(repu "😀" 126).pdf"
envia_t24 "T24-TMP 255 chars" "$T23/ok.pdf" "$N255"
confere "T24 nome de 255 caracteres multibyte -> 201" 201 "$CODE"
confere_raw "T24 255 caracteres" "$T24_ID" "$N255" "$T24_ARQ"
confere "T24 255 caracteres: CHAR_LENGTH no banco" 255 "$(php_t24 raw "$T24_ID" | jget 'd["nome_len"]')"
N256="$(repu "ã" 126)$(repu "😀" 126).pdf"
envia_t24 "T24-TMP 256 chars" "$T23/ok.pdf" "$N256"
confere "T24 nome de 256 caracteres -> 201" 201 "$CODE"
campo "T24 256 caracteres: gravado com 255 e termina em .pdf" '[len(d["acao"]["anexo"]["nome_original"]), d["acao"]["anexo"]["nome_original"].endswith(".pdf")]' '[255, true]'
confere "T24 256 caracteres: CHAR_LENGTH no banco" 255 "$(php_t24 raw "$T24_ID" | jget 'd["nome_len"]')"

# e) CHECK: gravar só uma das colunas deve ser recusado pelo banco
RES_META="$(php_t24 meia "$ID07")"
case "$RES_META" in
    REJEITADO) ok "T24 CHECK ck_acao_anexo recusa só uma coluna preenchida" ;;
    SEM_CHECK) echo "(aviso: banco sem ck_acao_anexo — versão sem CHECK ou estrutura antiga; teste ignorado)" ;;
    *) falha "T24 CHECK ck_acao_anexo recusa só uma coluna preenchida" "resultado: $RES_META" ;;
esac

# f) verificador: estado limpo -> OK
verificador
confere "T24 verificador no estado consistente: código 0" 0 "$VER_COD"
case "$VER_SAIDA" in *"RESULTADO: OK"*) ok "T24 verificador imprime RESULTADO: OK" ;; *) falha "T24 verificador imprime RESULTADO: OK" "$VER_SAIDA" ;; esac

# g) estado inconsistente de teste: arquivo inexistente + caminho suspeito + arquivo solto
INC_IDS="$(php_t24 inconsistente "$ID07")"
for i in $INC_IDS; do CRIADAS+=("$i"); done
printf '%%PDF-1.4\n' >"$UP/acao_ffffffffffffffff.pdf"
verificador
if [ "$VER_COD" -ne 0 ]; then ok "T24 verificador acusa o estado inconsistente (código $VER_COD)"; else falha "T24 verificador acusa o estado inconsistente" "código 0"; fi
case "$VER_SAIDA" in *"acao_0000000000000000.pdf"*) ok "T24 verificador A: arquivo inexistente reportado" ;; *) falha "T24 verificador A: arquivo inexistente reportado" "$VER_SAIDA" ;; esac
case "$VER_SAIDA" in *"acao_ffffffffffffffff.pdf"*) ok "T24 verificador B: arquivo solto reportado" ;; *) falha "T24 verificador B: arquivo solto reportado" "$VER_SAIDA" ;; esac
case "$VER_SAIDA" in *"../x.pdf"*) ok "T24 verificador D: valor suspeito reportado" ;; *) falha "T24 verificador D: valor suspeito reportado" "$VER_SAIDA" ;; esac
case "$VER_SAIDA" in *"RESULTADO: 3 problema(s)"*) ok "T24 verificador: resumo com 3 problemas" ;; *) falha "T24 verificador: resumo com 3 problemas" "$VER_SAIDA" ;; esac
if [ -e "$UP/acao_ffffffffffffffff.pdf" ]; then ok "T24 verificador não apagou o arquivo solto (somente leitura)"; else falha "T24 verificador não apagou o arquivo solto"; fi

# limpeza do estado inconsistente e das ações de teste -> verificador volta a OK
rm -f "$UP/acao_ffffffffffffffff.pdf"
for i in $INC_IDS "${T24_IDS[@]}"; do req DELETE "$A?id=$i"; done
verificador
confere "T24 verificador após a limpeza: código 0" 0 "$VER_COD"
case "$VER_SAIDA" in *"RESULTADO: OK"*) ok "T24 verificador após a limpeza: RESULTADO: OK" ;; *) falha "T24 verificador após a limpeza: RESULTADO: OK" "$VER_SAIDA" ;; esac
confere "T24 uploads volta ao estado anterior" "$UP_K_ANTES" "$(lista_up)"
if [ -f "$UP/demo_plano_acao.pdf" ] && [ -f "$UP/demo_registro_oficina.png" ]; then ok "T24 arquivos demo intactos"; else falha "T24 arquivos demo intactos"; fi
req GET "$A?oferta_id=$ID07"
campo "T24 ações demo de O07 intactas (ids 1 e 3)" '[a["id"] for a in d["acoes"] if not a["titulo"].startswith("T2")]' '[1, 3]'

# ---------- l) acoes: editar anexo (T25) ----------
# Manter, substituir, adicionar e remover o anexo na edição (POST ?id=N). Usa ações "T25-TMP"
# criadas aqui (nunca as demo) e arquivos de teste de $TMP. Confere banco, disco e a listagem
# de app/uploads/ antes/depois. Tudo é removido no fim.
echo "-- l) acoes: editar anexo (T25) --"
php_limpar_t20 "${CRIADAS[@]}" >/dev/null 2>&1
UP_L_ANTES="$(lista_up)"
APP_L_ANTES="$(ls -A "$RAIZ/app" | LC_ALL=C sort)"
T25_IDS=()
T25="$T23"   # reaproveita os arquivos de teste da seção j (ok.pdf, ok.png, ok.jpg, 2mb.pdf, ...)
printf '%%PDF-1.4\n3 0 obj<<>>endobj\ntrailer<<>>\n%%%%EOF\n' >"$T25/ok3.pdf"
MSG_CONFLITO="Escolha substituir ou remover o anexo, não as duas coisas."
MSG_VAZIO="O anexo enviado está vazio."
MSG_VARIOS="Envie apenas um anexo por ação."

# Acesso direto ao banco só para montar cenários de teste da T25 (títulos "T25-TMP").
#   php_t25 ins OFERTA TITULO NOME ARQUIVO -> insere uma ação com esse anexo cru; imprime o id
php_t25() {
    local opts=()
    if ! php -r 'exit(extension_loaded("pdo_mysql") ? 0 : 1);' >/dev/null 2>&1; then
        opts=(-d extension=pdo_mysql)
    fi
    cat >"$TMP/t25.php" <<'PHP'
<?php
error_reporting(E_ALL);
require $argv[1] . '/app/config/config.php';
$pdo = new PDO('mysql:host=' . DB_HOST . ';dbname=' . DB_NAME . ';charset=' . DB_CHARSET,
    DB_USER, DB_PASS, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
if ($argv[2] === 'ins') {
    $st = $pdo->prepare("INSERT INTO acao (oferta_id, titulo, descricao, situacao, responsavel, prazo,
        anexo_nome_original, anexo_arquivo) VALUES (?, ?, 'teste', 'Planejada', 'Teste', '2030-01-01', ?, ?)");
    $st->execute([(int) $argv[3], $argv[4], $argv[5], $argv[6]]);
    echo $pdo->lastInsertId();
}
PHP
    php "${opts[@]}" "$TMP/t25.php" "$RAIZ" "$@"
}

guardar25() { # lê o id da resposta e registra para a limpeza
    T25_ID="$(val 'd["acao"]["id"]')"
    case "$T25_ID" in ""|*[!0-9]*) ;; *) T25_IDS+=("$T25_ID"); CRIADAS+=("$T25_ID") ;; esac
}
guardar25_id() { T25_IDS+=("$1"); CRIADAS+=("$1"); }
nova25() { # título [arquivo [nome enviado]] -> T25_ID, T25_ARQ (vazio = sem anexo)
    if [ -n "$2" ]; then
        req POST "$A" "${CAMPOS_T23[@]}" --form-string "titulo=T25-TMP $1" -F "anexo=@$2;filename=${3:-$(basename "$2")}"
    else
        req POST "$A" "${CAMPOS_T23[@]}" --form-string "titulo=T25-TMP $1"
    fi
    guardar25
    T25_ARQ="$(val 'd["acao"]["anexo"]["arquivo"]' 2>/dev/null | tr -d '"')"
    case "$T25_ARQ" in null|ERRO*) T25_ARQ="" ;; esac
}
edita25() { # id, título, args extras do curl (multipart)
    local i="$1" t="$2"; shift 2
    req POST "$A?id=$i" "${CAMPOS_T23[@]}" --form-string "titulo=$t" "$@"
}
arq25() { req GET "$A?id=$1"; val 'd["acao"]["anexo"]["arquivo"]' | tr -d '"'; }
tit25() { req GET "$A?id=$1"; val 'd["acao"]["titulo"]'; }
nulos25() { php_t24 raw "$1" | jget '[bool(int(d["nome_nulo"])), bool(int(d["arquivo_nulo"]))]'; }
existe() { [ -f "$UP/$1" ] && echo sim || echo nao; }

# a) sem login: 401 (cookie jar vazio; nada é alterado)
CODE="$(curl -s -o /dev/null -w '%{http_code}' -X POST -F 'titulo=x' -F "anexo=@$T25/ok.pdf" "$URL$A?id=$ACAO_SEM_ANEXO")"
confere "T25 edição com anexo sem sessão -> 401" 401 "$CODE"

# b) manter (multipart sem arquivo e JSON)
nova25 "manter" "$T25/ok.pdf" "plano.pdf"
M_ID="$T25_ID"; M_ARQ="$T25_ARQ"
edita25 "$M_ID" "T25-TMP manter multipart"
confere "T25 manter multipart -> 200" 200 "$CODE"
campo "T25 manter multipart: anexo_resultado" 'd["anexo_resultado"]' '"nenhuma_alteracao"'
campo "T25 manter multipart: mensagem" 'd["mensagem"]' '"Ação atualizada com sucesso."'
campo "T25 manter multipart: mesmo nome original e arquivo" '[d["acao"]["anexo"]["nome_original"], d["acao"]["anexo"]["arquivo"] == "'"$M_ARQ"'", d["acao"]["anexo"]["existe"]]' '["plano.pdf", true, true]'
campo "T25 manter multipart: sem aviso" '"aviso" in d' false
confere "T25 manter multipart: título alterado" '"T25-TMP manter multipart"' "$(tit25 "$M_ID")"
confere "T25 manter multipart: arquivo ainda no disco" sim "$(existe "$M_ARQ")"
post_json "$A?id=$M_ID" "{\"titulo\":\"T25-TMP manter json\",\"descricao\":\"d\",\"situacao\":\"Concluída\",\"responsavel\":\"R\",\"prazo\":\"2027-05-05\"}"
confere "T25 manter JSON -> 200" 200 "$CODE"
campo "T25 manter JSON: anexo_resultado" 'd["anexo_resultado"]' '"nenhuma_alteracao"'
campo "T25 manter JSON: mesmo arquivo e nome" '[d["acao"]["anexo"]["nome_original"], d["acao"]["anexo"]["arquivo"] == "'"$M_ARQ"'"]' '["plano.pdf", true]'
confere "T25 manter JSON: arquivo ainda no disco" sim "$(existe "$M_ARQ")"
campo "T25 manter: mesmas chaves da ação e da resposta" '[sorted(d.keys()), sorted(d["acao"].keys())]' '[["acao", "anexo_resultado", "mensagem", "ok"], ["anexo", "criado_em", "descricao", "id", "oferta", "oferta_id", "prazo", "responsavel", "situacao", "titulo"]]'
# JSON com remover_anexo falso/ausente também mantém; oferta_id continua imutável
post_json "$A?id=$M_ID" "{\"oferta_id\":$ID35,\"remover_anexo\":false,\"titulo\":\"T25-TMP manter json2\",\"descricao\":\"d\",\"situacao\":\"Planejada\",\"responsavel\":\"R\",\"prazo\":\"2027-05-05\"}"
confere "T25 manter JSON com remover_anexo=false -> 200" 200 "$CODE"
campo "T25 manter JSON com remover_anexo=false: nenhuma_alteracao e oferta_id imutável" '[d["anexo_resultado"], d["acao"]["oferta_id"] == '"$ID07"']' '["nenhuma_alteracao", true]'
for v in 0 false ""; do
    edita25 "$M_ID" "T25-TMP manter rem=$v" --form-string "remover_anexo=$v"
    confere "T25 remover_anexo=\"$v\" mantém -> 200 nenhuma_alteracao" '[200, "nenhuma_alteracao"]' "[$CODE, $(val 'd["anexo_resultado"]')]"
done
confere "T25 manter: arquivo ainda o mesmo" "$M_ARQ" "$(arq25 "$M_ID")"

# c) substituir: PDF -> PNG -> JPG
ANT="$M_ARQ"
edita25 "$M_ID" "T25-TMP subst png" -F "anexo=@$T25/ok.png;filename=foto.png"
confere "T25 substituir PDF por PNG -> 200" 200 "$CODE"
campo "T25 substituir PNG: anexo_resultado" 'd["anexo_resultado"]' '"substituido"'
campo "T25 substituir PNG: sem aviso" '"aviso" in d' false
NOVO="$(arq25 "$M_ID")"
campo "T25 substituir PNG: GET devolve novo nome original" 'd["acao"]["anexo"]["nome_original"]' '"foto.png"'
campo "T25 substituir PNG: nome armazenado novo acao_<16 hex>.png" '__import__("re").fullmatch(r"acao_[0-9a-f]{16}\.png", d["acao"]["anexo"]["arquivo"]) is not None' true
if [ "$NOVO" != "$ANT" ]; then ok "T25 substituir PNG: nome armazenado diferente do antigo"; else falha "T25 substituir PNG: nome armazenado diferente do antigo"; fi
if cmp -s "$T25/ok.png" "$UP/$NOVO"; then ok "T25 substituir PNG: arquivo em app/uploads/ idêntico ao enviado"; else falha "T25 substituir PNG: arquivo em app/uploads/ idêntico ao enviado"; fi
curl -s -o "$TMP/baixado.bin" "$URL/uploads/$NOVO"
if cmp -s "$T25/ok.png" "$TMP/baixado.bin"; then ok "T25 substituir PNG: download idêntico"; else falha "T25 substituir PNG: download idêntico"; fi
confere "T25 substituir PNG: arquivo antigo apagado do disco" nao "$(existe "$ANT")"
confere "T25 substituir PNG: título gravado junto" '"T25-TMP subst png"' "$(tit25 "$M_ID")"
ANT="$NOVO"
edita25 "$M_ID" "T25-TMP subst jpg" -F "anexo=@$T25/ok.jpg;filename=foto.jpg"
confere "T25 substituir PNG por JPG -> 200 substituido" '[200, "substituido"]' "[$CODE, $(val 'd["anexo_resultado"]')]"
NOVO="$(arq25 "$M_ID")"
campo "T25 substituir JPG: nome original e extensão" '[d["acao"]["anexo"]["nome_original"], d["acao"]["anexo"]["arquivo"].endswith(".jpg")]' '["foto.jpg", true]'
if cmp -s "$T25/ok.jpg" "$UP/$NOVO"; then ok "T25 substituir JPG: arquivo idêntico"; else falha "T25 substituir JPG: arquivo idêntico"; fi
confere "T25 substituir JPG: arquivo antigo apagado" nao "$(existe "$ANT")"
confere "T25 substituir JPG: banco com nome e arquivo novos" '["foto.jpg", "'"$NOVO"'"]' "$(php_t24 raw "$M_ID" | jget '[d["nome"], d["arquivo"]]')"

# d) adicionar anexo a ação que não tinha (JSON não tem arquivo; só multipart)
nova25 "adicionar" ""
D_ID="$T25_ID"
campo "T25 ação criada sem anexo" 'd["acao"]["anexo"]' null
edita25 "$D_ID" "T25-TMP adicionar" -F "anexo=@$T25/ok.pdf;filename=novo.pdf"
confere "T25 adicionar anexo -> 200 adicionado" '[200, "adicionado"]' "[$CODE, $(val 'd["anexo_resultado"]')]"
D_ARQ="$(arq25 "$D_ID")"
campo "T25 adicionar: GET devolve o anexo" '[d["acao"]["anexo"]["nome_original"], d["acao"]["anexo"]["existe"]]' '["novo.pdf", true]'
if cmp -s "$T25/ok.pdf" "$UP/$D_ARQ"; then ok "T25 adicionar: arquivo idêntico"; else falha "T25 adicionar: arquivo idêntico"; fi

# e) remover: multipart ("1") e JSON (true / "true" / 1); em ação sem anexo não é erro
ARQ_R="$D_ARQ"
edita25 "$D_ID" "T25-TMP remover" --form-string "remover_anexo=1"
confere "T25 remover multipart -> 200 removido" '[200, "removido"]' "[$CODE, $(val 'd["anexo_resultado"]')]"
campo "T25 remover multipart: anexo null na resposta" 'd["acao"]["anexo"]' null
req GET "$A?id=$D_ID"; campo "T25 remover multipart: GET mostra anexo null" 'd["acao"]["anexo"]' null
confere "T25 remover multipart: duas colunas NULL no banco" '[true, true]' "$(nulos25 "$D_ID")"
confere "T25 remover multipart: arquivo físico apagado" nao "$(existe "$ARQ_R")"
confere "T25 remover multipart: título gravado junto" '"T25-TMP remover"' "$(tit25 "$D_ID")"
edita25 "$D_ID" "T25-TMP remover sem anexo" --form-string "remover_anexo=1"
confere "T25 remover em ação sem anexo -> 200 nenhuma_alteracao" '[200, "nenhuma_alteracao"]' "[$CODE, $(val 'd["anexo_resultado"]')]"
campo "T25 remover em ação sem anexo: sem aviso" '"aviso" in d' false
for forma in 'true' '"true"' '1' '"TRUE"'; do
    nova25 "remover json $forma" "$T25/ok.pdf" "j.pdf"; J_ID="$T25_ID"; J_ARQ="$T25_ARQ"
    post_json "$A?id=$J_ID" "{\"titulo\":\"T25-TMP rem json\",\"descricao\":\"d\",\"situacao\":\"Planejada\",\"responsavel\":\"R\",\"prazo\":\"2027-05-05\",\"remover_anexo\":$forma}"
    confere "T25 remover JSON $forma -> 200 removido" '[200, "removido"]' "[$CODE, $(val 'd["anexo_resultado"]')]"
    confere "T25 remover JSON $forma: colunas NULL e arquivo apagado" '[true, true, "nao"]' "[$(nulos25 "$J_ID" | tr -d '[]'), \"$(existe "$J_ARQ")\"]"
done

# f) conflito arquivo x remover e valores inválidos de remover_anexo
nova25 "conflito" "$T25/ok.pdf" "c.pdf"; F_ID="$T25_ID"; F_ARQ="$T25_ARQ"
ANTES="$(lista_up)"
edita25 "$F_ID" "T25-TMP conflito" --form-string "remover_anexo=1" -F "anexo=@$T25/ok.png;filename=c.png"
confere "T25 arquivo + remover_anexo=1 -> 422" 422 "$CODE"
campo "T25 conflito: mensagem em campos.anexo" 'd["campos"]["anexo"]' "\"$MSG_CONFLITO\""
campo "T25 conflito: só o campo anexo" 'list(d["campos"].keys())' '["anexo"]'
campo "T25 conflito: formato 422 padrão" '[d["ok"], d["erro"]]' '[false, "Corrija os campos indicados."]'
confere "T25 conflito: nada mudou (título, arquivo, disco)" "\"T25-TMP conflito\"|$F_ARQ|$ANTES" "$(tit25 "$F_ID")|$(arq25 "$F_ID")|$(lista_up)"
for v in talvez "sim" "2" "null"; do
    edita25 "$F_ID" "T25-TMP invalido" --form-string "remover_anexo=$v"
    confere "T25 remover_anexo=\"$v\" -> 422" 422 "$CODE"
    campo "T25 remover_anexo=\"$v\": mensagem" 'd["campos"]["remover_anexo"]' '"Opção inválida para remover o anexo."'
done
edita25 "$F_ID" "T25-TMP invalido" --form-string "remover_anexo[]=1"
confere "T25 remover_anexo[]=1 -> 422" 422 "$CODE"
campo "T25 remover_anexo[]=1: mensagem" 'd["campos"]["remover_anexo"]' '"Opção inválida para remover o anexo."'
post_json "$A?id=$F_ID" "{\"titulo\":\"T25-TMP invalido\",\"descricao\":\"d\",\"situacao\":\"Planejada\",\"responsavel\":\"R\",\"prazo\":\"2027-05-05\",\"remover_anexo\":[1]}"
confere "T25 JSON remover_anexo=[1] -> 422" 422 "$CODE"
post_json "$A?id=$F_ID" "{\"titulo\":\"T25-TMP invalido\",\"descricao\":\"d\",\"situacao\":\"Planejada\",\"responsavel\":\"R\",\"prazo\":\"2027-05-05\",\"remover_anexo\":\"talvez\"}"
confere "T25 JSON remover_anexo=\"talvez\" -> 422" 422 "$CODE"
confere "T25 valores inválidos: título, arquivo e disco intactos" "\"T25-TMP conflito\"|$F_ARQ|$ANTES" "$(tit25 "$F_ID")|$(arq25 "$F_ID")|$(lista_up)"
# título inválido + remover inválido: os dois erros juntos
edita25 "$F_ID" "" --form-string "remover_anexo=talvez"
campo "T25 título vazio + remover inválido: os dois campos" 'sorted(d["campos"].keys())' '["remover_anexo", "titulo"]'

# g) rejeições ao substituir: anexo antigo, banco e uploads/ ficam como estavam
rejeita_subst() { # descrição, arquivo, nome enviado, mensagem esperada
    local antes
    antes="$(lista_up)"
    edita25 "$F_ID" "T25-TMP rejeitado" -F "anexo=@$2;filename=$3"
    confere "T25 substituir $1 -> 422" 422 "$CODE"
    campo "T25 substituir $1: mensagem" 'd["campos"]["anexo"]' "\"$4\""
    campo "T25 substituir $1: só o campo anexo" 'list(d["campos"].keys())' '["anexo"]'
    confere "T25 substituir $1: título, anexo antigo e uploads/ intactos" "\"T25-TMP conflito\"|$F_ARQ|$antes|sim" "$(tit25 "$F_ID")|$(arq25 "$F_ID")|$(lista_up)|$(existe "$F_ARQ")"
}
rejeita_subst ".txt" "$T25/ok.txt" "nota.txt" "$MSG_TIPO"
rejeita_subst ".exe" "$T25/ok.txt" "programa.exe" "$MSG_TIPO"
rejeita_subst "vazio" "$T25/vazio.pdf" "vazio.pdf" "$MSG_VAZIO"
rejeita_subst "2 MB + 1 byte" "$T25/2mb_mais1.pdf" "grande.pdf" "$MSG_2MB"
rejeita_subst "3 MB" "$T25/3mb.pdf" "grande3.pdf" "$MSG_2MB"
rejeita_subst "corpo de 9 MB (acima do post_max_size)" "$T25/9mb.pdf" "enorme.pdf" "$MSG_2MB"
ANTES="$(lista_up)"
edita25 "$F_ID" "T25-TMP rejeitado" -F "anexo[]=@$T25/ok.pdf;filename=a.pdf" -F "anexo[]=@$T25/ok2.pdf;filename=b.pdf"
confere "T25 substituir anexo[] duplo -> 422" 422 "$CODE"
campo "T25 substituir anexo[] duplo: mensagem" 'd["campos"]["anexo"]' "\"$MSG_VARIOS\""
confere "T25 substituir anexo[] duplo: intacto" "\"T25-TMP conflito\"|$F_ARQ|$ANTES" "$(tit25 "$F_ID")|$(arq25 "$F_ID")|$(lista_up)"
# 2 MB exatos é aceito
edita25 "$F_ID" "T25-TMP 2mb exato" -F "anexo=@$T25/2mb.pdf;filename=exato.pdf"
confere "T25 substituir por 2 MB exatos -> 200 substituido" '[200, "substituido"]' "[$CODE, $(val 'd["anexo_resultado"]')]"
F_ARQ2="$(arq25 "$F_ID")"
if cmp -s "$T25/2mb.pdf" "$UP/$F_ARQ2"; then ok "T25 2 MB exatos: arquivo idêntico"; else falha "T25 2 MB exatos: arquivo idêntico"; fi
confere "T25 2 MB exatos: arquivo antigo apagado" nao "$(existe "$F_ARQ")"

# h) campos inválidos + arquivo válido: nada gravado
ANTES="$(lista_up)"
edita25 "$F_ID" "" -F "anexo=@$T25/ok.png;filename=h.png"
confere "T25 título vazio + arquivo válido -> 422" 422 "$CODE"
campo "T25 título vazio + arquivo válido: só o campo titulo" 'list(d["campos"].keys())' '["titulo"]'
confere "T25 título vazio + arquivo válido: nada gravado, nenhum arquivo novo, anexo antigo intacto" "\"T25-TMP 2mb exato\"|$F_ARQ2|$ANTES" "$(tit25 "$F_ID")|$(arq25 "$F_ID")|$(lista_up)"
edita25 "$F_ID" "T25-TMP x" --form-string "situacao=Inexistente" -F "anexo=@$T25/ok.png;filename=h.png"
confere "T25 situação inválida + arquivo válido -> 422 sem gravar" "422|$ANTES" "$CODE|$(lista_up)"

# i) dois registros apontando para o MESMO arquivo
nova25 "compartilhado A" "$T25/ok.pdf" "comp.pdf"; I1="$T25_ID"; I_ARQ="$T25_ARQ"
I2="$(php_t25 ins "$ID07" "T25-TMP compartilhado B" "comp.pdf" "$I_ARQ")"; guardar25_id "$I2"
edita25 "$I1" "T25-TMP compartilhado A" -F "anexo=@$T25/ok2.pdf;filename=outro.pdf"
confere "T25 compartilhado: substituir em A -> 200 substituido" '[200, "substituido"]' "[$CODE, $(val 'd["anexo_resultado"]')]"
confere "T25 compartilhado: arquivo NÃO apagado (B ainda usa)" sim "$(existe "$I_ARQ")"
campo "T25 compartilhado: sem aviso" '"aviso" in d' false
edita25 "$I2" "T25-TMP compartilhado B" -F "anexo=@$T25/ok3.pdf;filename=terceiro.pdf"
confere "T25 compartilhado: substituir em B -> 200 substituido" '[200, "substituido"]' "[$CODE, $(val 'd["anexo_resultado"]')]"
confere "T25 compartilhado: arquivo apagado quando ninguém mais usa" nao "$(existe "$I_ARQ")"
nova25 "compartilhado C" "$T25/ok.pdf" "comp.pdf"; I3="$T25_ID"; I3_ARQ="$T25_ARQ"
I4="$(php_t25 ins "$ID07" "T25-TMP compartilhado D" "comp.pdf" "$I3_ARQ")"; guardar25_id "$I4"
edita25 "$I3" "T25-TMP compartilhado C" --form-string "remover_anexo=1"
confere "T25 compartilhado: remover em C -> 200 removido" '[200, "removido"]' "[$CODE, $(val 'd["anexo_resultado"]')]"
confere "T25 compartilhado: arquivo NÃO apagado ao remover (D ainda usa)" sim "$(existe "$I3_ARQ")"
edita25 "$I4" "T25-TMP compartilhado D" --form-string "remover_anexo=1"
confere "T25 compartilhado: remover em D -> 200 removido" '[200, "removido"]' "[$CODE, $(val 'd["anexo_resultado"]')]"
confere "T25 compartilhado: arquivo apagado após a última referência" nao "$(existe "$I3_ARQ")"

# j) segurança: anexo_arquivo "../sentinela_t25.txt" nunca apaga fora de app/uploads/
printf 'sentinela\n' >"$RAIZ/app/sentinela_t25.txt"
S1="$(php_t25 ins "$ID07" "T25-TMP sentinela subst" "s.txt" "../sentinela_t25.txt")"; guardar25_id "$S1"
S2="$(php_t25 ins "$ID07" "T25-TMP sentinela rem" "s.txt" "../sentinela_t25.txt")"; guardar25_id "$S2"
edita25 "$S1" "T25-TMP sentinela subst" -F "anexo=@$T25/ok.pdf;filename=s.pdf"
confere "T25 caminho '../': substituir -> 200 substituido" '[200, "substituido"]' "[$CODE, $(val 'd["anexo_resultado"]')]"
if [ -f "$RAIZ/app/sentinela_t25.txt" ]; then ok "T25 caminho '../': substituir não apagou a sentinela"; else falha "T25 caminho '../': substituir não apagou a sentinela"; fi
campo "T25 caminho '../': sem aviso (caminho recusado, não é falha de disco)" '"aviso" in d' false
edita25 "$S2" "T25-TMP sentinela rem" --form-string "remover_anexo=1"
confere "T25 caminho '../': remover -> 200 removido" '[200, "removido"]' "[$CODE, $(val 'd["anexo_resultado"]')]"
if [ -f "$RAIZ/app/sentinela_t25.txt" ]; then ok "T25 caminho '../': remover não apagou a sentinela"; else falha "T25 caminho '../': remover não apagou a sentinela"; fi
rm -f "$RAIZ/app/sentinela_t25.txt"

# k) arquivo antigo inexistente no disco: substituir e remover continuam 200
nova25 "antigo sumiu subst" "$T25/ok.pdf" "k.pdf"; K1="$T25_ID"; rm -f "$UP/$T25_ARQ"
edita25 "$K1" "T25-TMP antigo sumiu subst" -F "anexo=@$T25/ok2.pdf;filename=k2.pdf"
confere "T25 antigo inexistente: substituir -> 200 substituido" '[200, "substituido"]' "[$CODE, $(val 'd["anexo_resultado"]')]"
campo "T25 antigo inexistente: substituir sem aviso" '"aviso" in d' false
nova25 "antigo sumiu rem" "$T25/ok.pdf" "k.pdf"; K2="$T25_ID"; rm -f "$UP/$T25_ARQ"
edita25 "$K2" "T25-TMP antigo sumiu rem" --form-string "remover_anexo=1"
confere "T25 antigo inexistente: remover -> 200 removido" '[200, "removido"]' "[$CODE, $(val 'd["anexo_resultado"]')]"
campo "T25 antigo inexistente: remover sem aviso" '"aviso" in d' false

# m) ids inválidos, métodos e regressão dos outros ramos
edita25 9999 "T25-TMP x" -F "anexo=@$T25/ok.pdf;filename=x.pdf"
confere "T25 ?id=9999 -> 404" 404 "$CODE"
req POST "$A?id=abc" "${CAMPOS_T23[@]}" --form-string "titulo=x"; confere "T25 ?id=abc -> 422" 422 "$CODE"
req PUT "$A?id=$M_ID"; confere "T25 PUT -> 405" 405 "$CODE"
req PATCH "$A?id=$M_ID"; confere "T25 PATCH -> 405" 405 "$CODE"
nova25 "regressao cadastro" "$T25/ok.pdf" "r.pdf"
confere "T25 regressão: cadastro com anexo -> 201" 201 "$CODE"
campo "T25 regressão: cadastro devolve anexo" 'd["acao"]["anexo"]["nome_original"]' '"r.pdf"'
req GET "$A?id=$T25_ID"; confere "T25 regressão: GET ?id= -> 200" 200 "$CODE"
req DELETE "$A?id=$T25_ID"; confere "T25 regressão: DELETE -> 200" 200 "$CODE"
campo "T25 regressão: DELETE apagou o arquivo" 'd["arquivo_removido"]' true

# limpeza: exclui as ações T25-TMP (DELETE apaga os arquivos que sobraram)
for i in "${T25_IDS[@]}"; do req DELETE "$A?id=$i"; done
verificador
confere "T25 verificador após a limpeza: código 0" 0 "$VER_COD"
case "$VER_SAIDA" in *"RESULTADO: OK"*) ok "T25 verificador após a limpeza: RESULTADO: OK" ;; *) falha "T25 verificador após a limpeza: RESULTADO: OK" "$VER_SAIDA" ;; esac
confere "T25 uploads volta ao estado anterior" "$UP_L_ANTES" "$(lista_up)"
confere "T25 app/ sem arquivos novos (sentinela removida)" "$APP_L_ANTES" "$(ls -A "$RAIZ/app" | LC_ALL=C sort)"
if [ -f "$UP/demo_plano_acao.pdf" ] && [ -f "$UP/demo_registro_oficina.png" ]; then ok "T25 arquivos demo intactos"; else falha "T25 arquivos demo intactos"; fi
req GET "$A?oferta_id=$ID07"
campo "T25 ações demo de O07 intactas (ids 1 e 3)" '[a["id"] for a in d["acoes"] if not a["titulo"].startswith("T2")]' '[1, 3]'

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

    MSG_RES='"Não há dados para esta oferta e edição."'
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
    # exclusão com anexo (T21): arquivos temporários em app/uploads/ e sentinela fora dela
    echo "-- extras: exclusão com anexo (T21) --"
    UP="$RAIZ/app/uploads"
    # c) anexo real é apagado do disco
    printf 'teste' >"$UP/teste_t21_c.txt"
    nova_t21 "com anexo"; php_t21 anexo "$T21_ID" teste_t21_c.txt >/dev/null
    req DELETE "$A?id=$T21_ID"
    confere "DELETE com anexo -> 200" 200 "$CODE"
    campo "DELETE com anexo: arquivo_removido true" 'd["arquivo_removido"]' true
    campo "DELETE com anexo: sem aviso" '"aviso" in d' false
    if [ ! -e "$UP/teste_t21_c.txt" ]; then ok "arquivo do anexo sumiu do disco"; else falha "arquivo do anexo sumiu do disco"; fi
    req GET "$A?id=$T21_ID"; confere "linha do banco removida (GET -> 404)" 404 "$CODE"
    # d) anexo cujo arquivo não existe
    nova_t21 "anexo inexistente"; php_t21 anexo "$T21_ID" teste_t21_inexistente.txt >/dev/null
    req DELETE "$A?id=$T21_ID"
    confere "DELETE com arquivo inexistente -> 200" 200 "$CODE"
    campo "arquivo inexistente: arquivo_removido false" 'd["arquivo_removido"]' false
    campo "arquivo inexistente: aviso" 'd["aviso"]' '"A ação foi excluída, mas o anexo não pôde ser removido do servidor."'
    req GET "$A?id=$T21_ID"; confere "arquivo inexistente: linha removida (GET -> 404)" 404 "$CODE"
    # e) dois registros com o mesmo arquivo
    printf 'teste' >"$UP/teste_t21_e.txt"
    nova_t21 "compartilhado 1"; ID_E1="$T21_ID"; php_t21 anexo "$ID_E1" teste_t21_e.txt >/dev/null
    nova_t21 "compartilhado 2"; ID_E2="$T21_ID"; php_t21 anexo "$ID_E2" teste_t21_e.txt >/dev/null
    req DELETE "$A?id=$ID_E1"
    confere "compartilhado: 1ª exclusão -> 200" 200 "$CODE"
    campo "compartilhado: 1ª não remove o arquivo" 'd["arquivo_removido"]' false
    campo "compartilhado: 1ª sem aviso" '"aviso" in d' false
    if [ -e "$UP/teste_t21_e.txt" ]; then ok "compartilhado: arquivo permanece após a 1ª"; else falha "compartilhado: arquivo permanece após a 1ª"; fi
    req DELETE "$A?id=$ID_E2"
    campo "compartilhado: 2ª remove o arquivo" 'd["arquivo_removido"]' true
    if [ ! -e "$UP/teste_t21_e.txt" ]; then ok "compartilhado: arquivo removido após a 2ª"; else falha "compartilhado: arquivo removido após a 2ª"; fi
    # f) segurança: nomes com ../ ou ocultos nunca apagam nada fora do permitido
    printf 'sentinela' >"$RAIZ/app/sentinela_t21.txt"
    printf 'oculto' >"$UP/.teste_t21_oculto.txt"
    for nome in "../sentinela_t21.txt" "../../app/sentinela_t21.txt" "..\\sentinela_t21.txt" ".teste_t21_oculto.txt"; do
        nova_t21 "seguranca"; php_t21 anexo "$T21_ID" "$nome" >/dev/null
        req DELETE "$A?id=$T21_ID"
        confere "anexo '$nome': DELETE -> 200" 200 "$CODE"
        campo "anexo '$nome': arquivo_removido false" 'd["arquivo_removido"]' false
        campo "anexo '$nome': aviso presente" '"aviso" in d' true
    done
    if [ -e "$RAIZ/app/sentinela_t21.txt" ]; then ok "sentinela fora de uploads NÃO foi apagado"; else falha "sentinela fora de uploads NÃO foi apagado"; fi
    if [ -e "$UP/.teste_t21_oculto.txt" ]; then ok "arquivo oculto (começa com .) NÃO foi apagado"; else falha "arquivo oculto NÃO foi apagado"; fi
    # as ações demo e seus arquivos continuam intactos
    req GET "/api/acoes.php?oferta_id=$ID07"
    campo "demo: ações originais de O07 continuam (ids 1 e 3)" '[a["id"] for a in d["acoes"] if not a["titulo"].startswith("T2")]' '[1, 3]'
    if [ -f "$UP/demo_plano_acao.pdf" ] && [ -f "$UP/demo_registro_oficina.png" ]; then ok "arquivos demo continuam em app/uploads/"; else falha "arquivos demo continuam em app/uploads/"; fi
    req POST /api/logout.php
fi

echo
echo "== Resultado: $PASSOU passaram, $FALHOU falharam =="
[ "$FALHOU" -eq 0 ]
