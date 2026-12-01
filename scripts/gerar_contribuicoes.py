"""Gera docs/contribuicoes.pdf a partir de scripts/contribuicoes_dados.json.

Uso (na raiz do projeto):  python -I scripts/gerar_contribuicoes.py [dados.json] [saida.pdf]
Requer reportlab e pypdf (instalar em ambiente virtual fora do projeto).
O PDF só substitui o arquivo de saída se todas as validações passarem.
"""
import json
import os
import re
import sys
import tempfile

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DADOS = os.path.join(RAIZ, "scripts", "contribuicoes_dados.json")
SAIDA = os.path.join(RAIZ, "docs", "contribuicoes.pdf")
MAX_PAGINAS = 2
PROIBIDOS = re.compile(r"PREENCHER|GRUPO_XX|INTEGRANTE_\d|\bTODO\b")


def erro(msg):
    print("ERRO: " + msg, file=sys.stderr)
    sys.exit(1)


def textos(obj):
    if isinstance(obj, str):
        yield obj
    elif isinstance(obj, dict):
        for v in obj.values():
            yield from textos(v)
    elif isinstance(obj, list):
        for v in obj:
            yield from textos(v)


def validar(d):
    for t in textos(d):
        m = PROIBIDOS.search(t)
        if m:
            erro('o campo contém "%s" (dado não preenchido): %r' % (m.group(0), t[:60]))
    for campo in ("grupo", "disciplina", "semestre", "professor", "instituicao",
                  "projeto", "recorte", "data"):
        if not str(d.get(campo, "")).strip():
            erro("campo obrigatório vazio: " + campo)
    esperados = d.get("integrantes_esperados")
    if not isinstance(esperados, int) or esperados < 1:
        erro("integrantes_esperados deve ser um inteiro >= 1")
    ints = d.get("integrantes", [])
    if len(ints) != esperados:
        erro("esperados %d integrante(s), encontrados %d" % (esperados, len(ints)))
    for i in ints:
        nome = str(i.get("nome", "")).strip()
        if not nome:
            erro("integrante sem nome")
        tarefas = [t for b in i.get("tarefas", []) for t in b.get("itens", [])
                   if str(t).strip()]
        if len(tarefas) < 3:
            erro("%s tem %d tarefa(s); o mínimo é 3" % (nome, len(tarefas)))


def registrar_fonte():
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.ttfonts import TTFont
    pares = [
        ("C:/Windows/Fonts/arial.ttf", "C:/Windows/Fonts/arialbd.ttf"),
        ("C:/Windows/Fonts/DejaVuSans.ttf", "C:/Windows/Fonts/DejaVuSans-Bold.ttf"),
        ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
         "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"),
    ]
    for normal, negrito in pares:
        if os.path.exists(normal) and os.path.exists(negrito):
            pdfmetrics.registerFont(TTFont("Corpo", normal))
            pdfmetrics.registerFont(TTFont("Corpo-B", negrito))
            pdfmetrics.registerFontFamily("Corpo", normal="Corpo", bold="Corpo-B")
            return "Corpo", "Corpo-B"
    return "Helvetica", "Helvetica-Bold"  # cobre os acentos do português (WinAnsi)


def montar(d, caminho, tamanho):
    from xml.sax.saxutils import escape as esc
    from reportlab.lib import colors
    from reportlab.lib.pagesizes import A4
    from reportlab.lib.styles import ParagraphStyle
    from reportlab.lib.units import cm
    from reportlab.pdfgen import canvas as rl_canvas
    from reportlab.platypus import Paragraph, SimpleDocTemplate, Table, TableStyle

    f, fb = registrar_fonte()
    lead = tamanho * 1.35
    corpo = ParagraphStyle("c", fontName=f, fontSize=tamanho, leading=lead)
    titulo = ParagraphStyle("t", fontName=fb, fontSize=17, leading=21, spaceAfter=4)
    sec = ParagraphStyle("s", fontName=fb, fontSize=tamanho + 1.5, leading=lead + 3,
                         spaceBefore=10, spaceAfter=4)
    item = ParagraphStyle("i", parent=corpo, leftIndent=10, bulletIndent=0, spaceAfter=1.5)
    cab = ParagraphStyle("h", fontName=fb, fontSize=tamanho, leading=lead,
                         textColor=colors.white)

    grupo = d["grupo"]
    total = {"n": 0}

    class Numerado(rl_canvas.Canvas):
        def __init__(self, *a, **k):
            super().__init__(*a, **k)
            self._paginas = []

        def showPage(self):
            self._paginas.append(dict(self.__dict__))
            self._startPage()

        def save(self):
            n = len(self._paginas)
            total["n"] = n
            for estado in self._paginas:
                self.__dict__.update(estado)
                self.setFont(f, 9)
                self.setFillColor(colors.grey)
                self.drawString(2 * cm, 1.1 * cm, "Grupo %s" % grupo)
                self.drawRightString(A4[0] - 2 * cm, 1.1 * cm,
                                     "Página %d de %d" % (self._pageNumber, n))
                super().showPage()
            super().save()

    h = [Paragraph("Contribuições da equipe", titulo)]
    linhas = [
        ("Disciplina", "%s (%s)" % (d["disciplina"], d["semestre"])),
        ("Professor", d["professor"]),
        ("Instituição", d["instituicao"]),
        ("Projeto", d["projeto"]),
        ("Grupo", d["grupo"]),
        ("Recorte", d["recorte"]),
        ("Data", d["data"]),
    ]
    for r, v in linhas:
        h.append(Paragraph("<b>%s:</b> %s" % (esc(r), esc(v)), corpo))

    h.append(Paragraph("Integrantes e tarefas realizadas", sec))
    dados = [[Paragraph("Integrante", cab), Paragraph("Tarefas realizadas", cab)]]
    for i in d["integrantes"]:
        ini = len(dados)
        for b in i["tarefas"]:
            lista = [Paragraph("<b>%s</b>" % esc(b["bloco"].strip()), corpo)]
            lista += [Paragraph(esc(t.strip()), item, bulletText="\u2022")
                      for t in b["itens"] if t.strip()]
            dados.append([Paragraph("<b>%s</b>" % esc(i["nome"].strip()), corpo)
                          if len(dados) == ini else "", lista])
    t = Table(dados, colWidths=[4 * cm, 13 * cm], repeatRows=1)
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#33415c")),
        ("BOX", (0, 0), (-1, -1), 0.5, colors.HexColor("#999999")),
        ("LINEAFTER", (0, 0), (0, -1), 0.5, colors.HexColor("#999999")),
        ("LINEBELOW", (1, 0), (1, -1), 0.5, colors.HexColor("#999999")),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("TOPPADDING", (0, 0), (-1, -1), 4),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
    ]))
    h.append(t)

    todos = [a for a in d.get("atividades_todos", []) if a.strip()]
    if todos:
        h.append(Paragraph("Atividades realizadas por todos", sec))
        for a in todos:
            h.append(Paragraph(esc(a.strip()), item, bulletText="\u2022"))

    h.append(Paragraph("Resumo do que foi entregue", sec))
    for r in d["resumo"]:
        h.append(Paragraph(esc(r.strip()), item, bulletText="\u2022"))

    obs = d.get("observacao_final", "").strip()
    if obs:
        h.append(Paragraph("Observação", sec))
        h.append(Paragraph(esc(obs), corpo))

    doc = SimpleDocTemplate(caminho, pagesize=A4, leftMargin=2 * cm, rightMargin=2 * cm,
                            topMargin=2 * cm, bottomMargin=2 * cm,
                            title="Contribuições da equipe", author="Grupo %s" % grupo)
    doc.build(h, canvasmaker=Numerado)
    return total["n"]


def main():
    dados_json = sys.argv[1] if len(sys.argv) > 1 else DADOS
    saida = sys.argv[2] if len(sys.argv) > 2 else SAIDA
    try:
        with open(dados_json, encoding="utf-8") as fh:
            d = json.load(fh)
    except (OSError, ValueError) as e:
        erro("não foi possível ler %s: %s" % (os.path.basename(dados_json), e))
    validar(d)
    try:
        import reportlab  # noqa: F401
        import pypdf
    except ImportError as e:
        erro("dependência ausente (%s). Instale reportlab e pypdf em um ambiente virtual." % e)

    pasta = os.path.dirname(os.path.abspath(saida))
    paginas = 0
    for tam in (10.5, 10):
        fd, tmp = tempfile.mkstemp(suffix=".pdf", dir=pasta)
        os.close(fd)
        try:
            montar(d, tmp, tam)
            paginas = len(pypdf.PdfReader(tmp).pages)
            if paginas <= MAX_PAGINAS:
                os.replace(tmp, saida)
                print("OK: %s gerado com %d página(s), fonte %.1f pt." % (
                    os.path.basename(saida), paginas, tam))
                return
        finally:
            if os.path.exists(tmp):
                os.remove(tmp)
    erro("o PDF teria %d páginas (máximo %d, fonte mínima 10 pt). Encurte os textos. "
         "Nada foi gravado." % (paginas, MAX_PAGINAS))


if __name__ == "__main__":
    main()
