"""Analise dos indicadores do recorte R09 (Painel ENADE) - T32.

Uso:
    python -I scripts/analisar_r09.py [CSV] [--api http://localhost/painel-enade/app]

- CSV: R09_enade_2015_2025.csv (separador ';', UTF-8 com BOM). Se omitido, tenta
  caminhos conhecidos; se nao achar, usa os INSERTs de banco/dados_iniciais.sql.
- --api BASE: confere a tela (API /api/resultado.php e /api/historico.php) contra a analise.

Somente leitura: nao altera banco, SQL, gerador nem codigo do painel.
"""
import csv
import json
import re
import sys
import urllib.request
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
SQL = RAIZ / "banco" / "dados_iniciais.sql"
OFICIAL, SIMULADO = "OFICIAL_INEP", "SIMULADO_DIDATICO"

# Regras de leitura (impressas na saida, escolhidas por este script, nao do Inep):
LIMIAR_TENDENCIA = Decimal("0.20")   # variacao ajustada (reta) do conceito continuo ao longo do periodo
LIMIAR_EQUILIBRIO = Decimal("1.0")   # |FG - CE| <= 1,0 ponto = "equilibrado"


def d(valor):
    return Decimal(str(valor))


def arred(valor, casas):
    return d(valor).quantize(Decimal(1).scaleb(-casas), rounding=ROUND_HALF_UP)


def fmt(valor, casas=2):
    """Formata como a tela (pt-BR, virgula decimal)."""
    if valor is None:
        return "-"
    return f"{arred(valor, casas):.{casas}f}".replace(".", ",")


def sinal(valor, casas=2):
    v = arred(valor, casas)
    return ("+" if v > 0 else "") + fmt(v, casas)


def pct(part, insc):
    return None if not insc else arred(d(part) * 100 / d(insc), 1)


# ---------------------------------------------------------------- carga
def carregar_csv(caminho):
    with open(caminho, encoding="utf-8-sig", newline="") as f:
        linhas = [l for l in csv.DictReader(f, delimiter=";") if l["recorte_id"] == "R09"]
    return [dict(
        oferta=l["oferta_id"], curso=l["curso"], grau=l["grau_academico"], modalidade=l["modalidade"],
        ano=int(l["ano"]), inscritos=int(l["inscritos"]), participantes=int(l["participantes"]),
        fg=d(l["nota_bruta_formacao_geral"]), ce=d(l["nota_bruta_componente_especifico"]),
        cont=d(l["conceito_enade_continuo"]), faixa=l["conceito_enade_faixa"],
        forte=l["ponto_forte_sugerido"], atencao=l["ponto_atencao_sugerido"],
        origem=l["origem_dado"], metodo=l.get("metodo_geracao", ""), ancoras=l.get("anos_ancora", ""),
    ) for l in linhas]


def carregar_sql():
    texto = SQL.read_text(encoding="utf-8")
    ofertas = {}
    for m in re.finditer(r"\('(O\d+)', 'R09', '([^']*)', '([^']*)', '([^']*)'\)", texto):
        ofertas[m.group(1)] = m.groups()[1:]
    regs = []
    padrao = re.compile(
        r"\(\(SELECT id FROM oferta WHERE codigo='(O\d+)'\), (\d{4}), (\d+), (\d+), ([\d.]+), ([\d.]+), "
        r"([\d.]+), '([^']*)', '([^']*)', '([^']*)', '(OFICIAL_INEP|SIMULADO_DIDATICO)'\)")
    for m in padrao.finditer(texto):
        o, ano, ins, par, fg, ce, cont, faixa, forte, aten, orig = m.groups()
        curso, grau, mod = ofertas[o]
        regs.append(dict(oferta=o, curso=curso, grau=grau, modalidade=mod, ano=int(ano),
                         inscritos=int(ins), participantes=int(par), fg=d(fg), ce=d(ce), cont=d(cont),
                         faixa=faixa, forte=forte, atencao=aten, origem=orig, metodo="", ancoras=""))
    return regs


def chave(r):
    return (r["oferta"], r["ano"])


# ---------------------------------------------------------------- calculos
def regressao(pontos):
    n = len(pontos)
    mx = sum(x for x, _ in pontos) / n
    my = sum(y for _, y in pontos) / n
    den = sum((x - mx) ** 2 for x, _ in pontos)
    return sum((x - mx) * (y - my) for x, y in pontos) / den


def tendencia(serie):
    if len(serie) < 2:
        return "indeterminada (menos de 2 edicoes)", None
    b = regressao([(d(r["ano"]), r["cont"]) for r in serie])
    ajuste = b * (serie[-1]["ano"] - serie[0]["ano"])
    if ajuste > LIMIAR_TENDENCIA:
        nome = "CRESCENTE"
    elif ajuste < -LIMIAR_TENDENCIA:
        nome = "DECRESCENTE"
    else:
        nome = "ESTAVEL"
    return nome, ajuste


def cabecalho(titulo):
    print("\n" + "=" * 100 + f"\n{titulo}\n" + "=" * 100)


def imprimir_serie(rotulo, serie):
    print(f"\n--- {rotulo} ---")
    if not serie:
        print("(sem registros)")
        return
    print("anos:", ", ".join(str(r["ano"]) for r in serie))
    print(f"{'ano':<5}{'origem':<9}{'contin.':>8}{'faixa':>6}{'FG':>7}{'CE':>7}{'FG-CE':>8}"
          f"{'insc':>6}{'part':>6}{'part%':>8}")
    for r in serie:
        print(f"{r['ano']:<5}{'OFICIAL' if r['origem'] == OFICIAL else 'simul.':<9}{fmt(r['cont']):>8}"
              f"{r['faixa']:>6}{fmt(r['fg'], 1):>7}{fmt(r['ce'], 1):>7}{sinal(r['fg'] - r['ce'], 1):>8}"
              f"{r['inscritos']:>6}{r['participantes']:>6}{fmt(pct(r['participantes'], r['inscritos']), 1):>8}")
    maior = max(serie, key=lambda r: r["cont"])
    menor = min(serie, key=lambda r: r["cont"])
    print(f"maior conceito continuo: {fmt(maior['cont'])} em {maior['ano']}; "
          f"menor: {fmt(menor['cont'])} em {menor['ano']}")
    if len(serie) >= 2:
        a, b = serie[0], serie[-1]
        print(f"variacao {a['ano']} -> {b['ano']}: {sinal(b['cont'] - a['cont'])} "
              f"({fmt(a['cont'])} -> {fmt(b['cont'])}); FG {sinal(b['fg'] - a['fg'], 1)}, "
              f"CE {sinal(b['ce'] - a['ce'], 1)}, participacao "
              f"{sinal(pct(b['participantes'], b['inscritos']) - pct(a['participantes'], a['inscritos']), 1)} p.p.")
        nome, ajuste = tendencia(serie)
        print(f"tendencia: {nome} (variacao ajustada por reta {sinal(ajuste)} ponto; "
              f"regra: > +{LIMIAR_TENDENCIA} crescente, < -{LIMIAR_TENDENCIA} decrescente, senao estavel)")
        mud = [(x, y) for x, y in zip(serie, serie[1:]) if x["faixa"] != y["faixa"]]
        print("mudancas de faixa entre edicoes consecutivas da lista:",
              "; ".join(f"{x['ano']}->{y['ano']}: {x['faixa']}->{y['faixa']}" for x, y in mud) or "nenhuma")
    else:
        print("variacao/tendencia: nao calculavel (1 edicao)")
    acima = sum(1 for r in serie if r["fg"] > r["ce"])
    print(f"FG acima do CE em {acima} de {len(serie)} edicoes; "
          f"media FG-CE = {fmt(sum((r['fg'] - r['ce']) for r in serie) / len(serie), 1)}")
    print(f"participantes: min {min(r['participantes'] for r in serie)}, max {max(r['participantes'] for r in serie)}")


def classificar(r):
    dif = r["fg"] - r["ce"]
    if dif > LIMIAR_EQUILIBRIO:
        return "FG>CE"
    if dif < -LIMIAR_EQUILIBRIO:
        return "CE>FG"
    return "equilibrado"


def auditar(regs):
    cabecalho("AUDITORIA ponto_forte / ponto_atencao x numeros (22 linhas)")
    print(f"Regra de leitura usada: |FG-CE| <= {LIMIAR_EQUILIBRIO} = equilibrado; > {LIMIAR_EQUILIBRIO} = FG superior; "
          f"< -{LIMIAR_EQUILIBRIO} = CE superior.")
    print("Textos distintos encontrados:")
    for t in sorted({r["forte"] for r in regs} | {r["atencao"] for r in regs}):
        print("  -", t)
    problemas = []
    for r in regs:
        cl = classificar(r)
        f, a = r["forte"].lower(), r["atencao"].lower()
        if "superior ao componente" in f and "formação geral" in f and cl != "FG>CE":
            problemas.append((r, "ponto forte diz FG superior, mas numeros: " + cl))
        if "equilibrado" in f and cl != "equilibrado":
            problemas.append((r, "ponto forte diz equilibrado, mas numeros: " + cl))
        if "acompanhar o desempenho no componente" in a and cl == "equilibrado":
            problemas.append((r, "ponto de atencao aponta o CE, mas FG e CE estao equilibrados"))
        if "participação" in a and cl != "equilibrado":
            problemas.append((r, "ponto de atencao generico (participacao) com diferenca " + cl))
    print(f"\nLinhas conferidas: {len(regs)}; contradicoes pela regra acima: {len(problemas)}")
    for r, motivo in problemas:
        print(f"  {r['oferta']} {r['ano']}: {motivo} (FG-CE={sinal(r['fg'] - r['ce'], 2)})")
    print("\nFG-CE mais proximo do limiar (sensibilidade da regra):")
    for r in sorted(regs, key=lambda r: abs(abs(r["fg"] - r["ce"]) - LIMIAR_EQUILIBRIO))[:4]:
        print(f"  {r['oferta']} {r['ano']}: FG-CE={sinal(r['fg'] - r['ce'], 2)} -> '{r['forte']}'")
    print("\nConferencia linha a linha:")
    for r in regs:
        print(f"  {r['oferta']} {r['ano']} FG-CE={sinal(r['fg'] - r['ce'], 2):>7} [{classificar(r):<11}] "
              f"forte={r['forte'][:30]}... | atencao={r['atencao'][:34]}...")


def comparar(regs):
    cabecalho("COMPARACAO O07 (Direito, Bacharelado, Presencial) x O35 (Tec. Gestao Publica, Tecnologico, EaD)")
    por = {chave(r): r for r in regs}
    print("AVISO: O07 tem ~60-100 participantes por edicao; O35 tem 6-18. Em O35 poucos alunos mudam a nota.")
    print(f"{'ano':<5}{'orig07':<8}{'orig35':<8}{'cont07':>8}{'cont35':>8}{'dif':>8}{'fx07':>5}{'fx35':>5}"
          f"{'FG-CE07':>9}{'FG-CE35':>9}{'part07':>8}{'part35':>8}")
    for ano in range(2015, 2026):
        a, b = por[("O07", ano)], por[("O35", ano)]
        print(f"{ano:<5}{'OF' if a['origem'] == OFICIAL else 'sim':<8}{'OF' if b['origem'] == OFICIAL else 'sim':<8}"
              f"{fmt(a['cont']):>8}{fmt(b['cont']):>8}{sinal(b['cont'] - a['cont']):>8}{a['faixa']:>5}{b['faixa']:>5}"
              f"{sinal(a['fg'] - a['ce'], 1):>9}{sinal(b['fg'] - b['ce'], 1):>9}"
              f"{fmt(pct(a['participantes'], a['inscritos']), 1):>8}{fmt(pct(b['participantes'], b['inscritos']), 1):>8}")
    anos_of = [ano for ano in range(2015, 2026)
               if por[("O07", ano)]["origem"] == OFICIAL and por[("O35", ano)]["origem"] == OFICIAL]
    print("\nAnos em que AMBAS as ofertas tem registro oficial:", anos_of or "nenhum")
    for ano in anos_of:
        a, b = por[("O07", ano)], por[("O35", ano)]
        print(f"  {ano}: O07 {fmt(a['cont'])} (faixa {a['faixa']}), FG {fmt(a['fg'], 1)}, CE {fmt(a['ce'], 1)}, "
              f"part. {fmt(pct(a['participantes'], a['inscritos']), 1)}% ({a['participantes']} de {a['inscritos']}) | "
              f"O35 {fmt(b['cont'])} (faixa {b['faixa']}), FG {fmt(b['fg'], 1)}, CE {fmt(b['ce'], 1)}, "
              f"part. {fmt(pct(b['participantes'], b['inscritos']), 1)}% ({b['participantes']} de {b['inscritos']})")
    n_acima = sum(1 for ano in range(2015, 2026) if por[("O35", ano)]["cont"] > por[("O07", ano)]["cont"])
    print(f"Anos (de 11, serie completa) em que O35 > O07 no conceito continuo: {n_acima}")
    gap = [por[("O35", a)]["cont"] - por[("O07", a)]["cont"] for a in range(2015, 2026)]
    print(f"Diferenca O35-O07: de {sinal(min(gap))} a {sinal(max(gap))}")


# ---------------------------------------------------------------- conferencia com a tela (offline)
CORTES = (Decimal("0.945"), Decimal("1.945"), Decimal("2.945"), Decimal("3.945"))


def faixa_por_cortes(cont):
    return str(1 + sum(cont >= c for c in CORTES))


def tela_esperada(regs):
    """Reproduz o que a tela mostra (logica de api/resultado.php + formatacao.js), sem servidor."""
    cabecalho("O QUE A TELA MOSTRA nas edicoes OFICIAIS (reproduzido a partir do codigo do painel)")
    print("Regras do codigo: participacao = round(part/insc*100, 1); conceito continuo 2 casas; notas 1 casa;")
    print("o selo de variacao de faixa no card so aparece se a edicao ANTERIOR (ano imediatamente menor")
    print("na base) tem a MESMA origem (api/resultado.php, 'mesmaOrigem').")
    por = {chave(r): r for r in regs}
    for r in (x for x in regs if x["origem"] == OFICIAL):
        ant = por.get((r["oferta"], r["ano"] - 1))
        if ant is None:
            selo = "sem edicao anterior"
        elif ant["origem"] != r["origem"]:
            selo = f"SEM selo de variacao (anterior {ant['ano']} e simulada)"
        else:
            selo = f"selo: {sinal(int(r['faixa']) - int(ant['faixa']), 0)} faixa(s)"
        print(f"  {r['oferta']} {r['ano']}: faixa {r['faixa']}, continuo {fmt(r['cont'])}, "
              f"participacao {fmt(pct(r['participantes'], r['inscritos']), 1)}% ({r['participantes']} de {r['inscritos']}), "
              f"FG {fmt(r['fg'], 1)}, CE {fmt(r['ce'], 1)}, diferenca {sinal(r['fg'] - r['ce'], 1)} | {selo}")
    com_selo = [(r, por[(r["oferta"], r["ano"] - 1)]) for r in regs
                if (r["oferta"], r["ano"] - 1) in por and por[(r["oferta"], r["ano"] - 1)]["origem"] == r["origem"]]
    mudou = [(r, a) for r, a in com_selo if r["faixa"] != a["faixa"]]
    print(f"\nEdicoes com selo de variacao de faixa (anterior de mesma origem): {len(com_selo)} de {len(regs)}; "
          f"destas, com mudanca de faixa (selo seta): {len(mudou)}; com '= estavel': {len(com_selo) - len(mudou)}")
    for r, a in mudou:
        print(f"  {r['oferta']} {r['ano']}: {a['faixa']} -> {r['faixa']}")
    trocas = [(a, r) for r in regs for a in [por.get((r['oferta'], r['ano'] - 1))]
              if a and a['origem'] != r['origem'] and a['faixa'] != r['faixa']]
    print("Mudancas de faixa que a tela NAO destaca por misturar origens:",
          "; ".join(f"{r['oferta']} {a['ano']}->{r['ano']} ({a['faixa']}->{r['faixa']})" for a, r in trocas) or "nenhuma")
    print("\nEdicao aberta por padrao (ano mais recente de cada oferta):",
          ", ".join(f"{c} {max(r['ano'] for r in regs if r['oferta'] == c)} "
                    f"({'oficial' if por[(c, max(x['ano'] for x in regs if x['oferta'] == c))]['origem'] == OFICIAL else 'simulado'})"
                    for c in sorted({r['oferta'] for r in regs})))
    ok = all(faixa_por_cortes(r["cont"]) == r["faixa"] for r in regs)
    print(f"\nFaixa x conceito continuo: as 22 linhas batem com cortes 0,945/1,945/2,945/3,945? {'SIM' if ok else 'NAO'} "
          "(inferencia a partir dos dados; os cortes oficiais nao constam nos arquivos do professor)")
    for r in regs:
        if faixa_por_cortes(r["cont"]) != r["faixa"]:
            print(f"  fora do corte: {r['oferta']} {r['ano']} continuo {r['cont']} faixa {r['faixa']}")
    print("Anos com registro: " + ", ".join(sorted({str(r['ano']) for r in regs})) +
          " (a base tem as 11 edicoes para cada oferta; 2020 e 2021 existem na base como SIMULADOS nas duas ofertas)")


def get_json(url):
    with urllib.request.urlopen(url, timeout=8) as resp:
        return json.loads(resp.read().decode("utf-8"))


def conferir_api(base, regs):
    cabecalho(f"CONFERENCIA COM A API ({base})")
    try:
        ofertas = get_json(f"{base}/api/ofertas.php")
    except Exception as e:  # noqa: BLE001
        print("API indisponivel:", e)
        return
    lista = ofertas.get("ofertas", ofertas if isinstance(ofertas, list) else [])
    por_cod = {o["codigo"]: o for o in lista}
    erros = 0
    for cod in ("O07", "O35"):
        o = por_cod.get(cod)
        if not o:
            print(f"oferta {cod} nao encontrada na API")
            erros += 1
            continue
        try:
            h = get_json(f"{base}/api/historico.php?oferta_id={o['id']}")
        except Exception as e:  # noqa: BLE001
            print("historico indisponivel:", e)
            erros += 1
            continue
        api = {x["ano"]: x for x in h["historico"]}
        for r in (x for x in regs if x["oferta"] == cod):
            x = api.get(r["ano"])
            esperado = (r["origem"], fmt(r["cont"]), r["faixa"], fmt(pct(r["participantes"], r["inscritos"]), 1),
                        fmt(r["fg"], 1), fmt(r["ce"], 1))
            tela = None if not x else (x["origem_dado"], fmt(x["conceito_continuo"]), x["conceito_faixa"],
                                       fmt(x["participacao"], 1), fmt(x["nota_formacao_geral"], 1),
                                       fmt(x["nota_componente_especifico"], 1))
            if tela != esperado:
                erros += 1
                print(f"  DIVERGE {cod} {r['ano']}: analise={esperado} api={tela}")
        print(f"  {cod}: resumo da API = {h['resumo']}")
    print("Divergencias:", erros)


# ---------------------------------------------------------------- principal
def main(argv):
    api = None
    if "--api" in argv:
        i = argv.index("--api")
        api = argv[i + 1].rstrip("/")
        argv = argv[:i] + argv[i + 2:]
    caminho = argv[0] if argv else None
    if caminho is None:
        for c in (RAIZ / "datasets_enade_2015_2025/dados_por_recorte/R09_enade_2015_2025.csv",
                  RAIZ.parent / "datasets_enade_2015_2025/dados_por_recorte/R09_enade_2015_2025.csv"):
            if c.exists():
                caminho = str(c)
                break

    sql = carregar_sql()
    if caminho and Path(caminho).exists():
        regs, fonte = carregar_csv(caminho), f"CSV {caminho}"
    else:
        regs, fonte = sql, f"banco/dados_iniciais.sql (CSV nao encontrado; metadados de simulacao indisponiveis)"
    regs.sort(key=lambda r: (r["oferta"], r["ano"]))
    cabecalho("ANALISE R09 - fonte de dados")
    print("Fonte:", fonte)
    print(f"Registros: {len(regs)} | oficiais: {sum(r['origem'] == OFICIAL for r in regs)} | "
          f"simulados: {sum(r['origem'] == SIMULADO for r in regs)}")

    if regs is not sql:
        a = {chave(r): r for r in regs}
        b = {chave(r): r for r in sql}
        campos = ("inscritos", "participantes", "fg", "ce", "cont", "faixa", "forte", "atencao", "origem")
        dif = [(k, c) for k in a for c in campos if k not in b or a[k][c] != b[k][c]]
        print(f"CSV x SQL: {len(a)} x {len(b)} linhas; campos divergentes: {len(dif)} {dif[:5] if dif else ''}")

    ofertas = sorted({r["oferta"] for r in regs})
    for cod in ofertas:
        serie = [r for r in regs if r["oferta"] == cod]
        oficiais = [r for r in serie if r["origem"] == OFICIAL]
        p = serie[0]
        cabecalho(f"{cod} - {p['curso']} ({p['grau']}, {p['modalidade']})")
        print("Anos OFICIAIS (Inep):", ", ".join(str(r["ano"]) for r in oficiais))
        print("Anos SIMULADOS (didaticos):", ", ".join(str(r["ano"]) for r in serie if r["origem"] == SIMULADO))
        if regs[0]["metodo"]:
            print("Metodo dos simulados:", "; ".join(sorted({f"{r['metodo']} (ancoras {r['ancoras']})"
                                                             for r in serie if r["origem"] == SIMULADO})))
        imprimir_serie(f"{cod} - SERIE COMPLETA (11 edicoes; vale como dado didatico)", serie)
        imprimir_serie(f"{cod} - SOMENTE OFICIAIS (pode ser afirmado como resultado do Inep)", oficiais)
        print("(obs.: nos oficiais, as 'edicoes consecutivas' podem estar separadas por varios anos)")

    comparar(regs)
    auditar(regs)
    tela_esperada(regs)
    if api:
        conferir_api(api, regs)
    else:
        print("\n(Conferencia com a API nao executada: informe --api BASE para ligar.)")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main(sys.argv[1:])
