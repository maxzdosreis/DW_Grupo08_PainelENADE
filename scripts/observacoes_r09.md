# T32 – Observações do R09 para a apresentação (rascunho de apoio)

## 1. Análise resumida

### Quais anos são oficiais
| Oferta | Anos OFICIAIS (Inep) | Anos SIMULADOS |
|---|---|---|
| O07 Direito (Bacharelado, Presencial) | **2015, 2018, 2022** | 2016, 2017, 2019, 2020, 2021, 2023, 2024, 2025 (8) |
| O35 Tec. em Gestão Pública (Tecnológico, EaD) | **2022** | 2015–2021, 2023–2025 (10) |

Total: 4 oficiais e 18 simulados. Pela metodologia, os simulados de **Direito** são interpolação linear entre as âncoras 2015/2018/2022 (2016, 2017, 2019, 2020, 2021) ou extrapolação de tendência limitada (2023–2025). Os de **Tecnologia em Gestão Pública** são **todos extrapolação a partir de uma única âncora (2022)**. Ou seja: a "série" de Tecnologia em Gestão Pública é praticamente toda construída a partir de um único ponto real.

### O que vale como resultado do Inep (somente oficiais)
**O07 Direito**
| Ano | Contínuo | Faixa | FG | CE | FG − CE | Insc. | Part. | Part. % |
|---|---|---|---|---|---|---|---|---|
| 2015 | 1,96 | 3 | 56,6 | 38,6 | +18,0 | 64 | 60 | 93,8 |
| 2018 | 1,85 | 2 | 45,5 | 35,3 | +10,2 | 62 | 59 | 95,2 |
| 2022 | 2,39 | 3 | 56,8 | 40,5 | +16,3 | 114 | 101 | 88,6 |

- Maior contínuo oficial: 2,39 (2022); menor: 1,85 (2018). Variação 2015→2022: +0,43 (1,96 → 2,39); FG +0,2, CE +1,9; participação −5,2 p.p.
- Tendência pela regra do script (reta ajustada, limiar ±0,20): crescente (+0,46) — **com só 3 pontos e com a queda 2015→2018**; é melhor falar "menor em 2018, maior em 2022" do que "tendência".
- FG acima do CE nas 3 edições oficiais. Faixa mudou 3→2 (2015→2018) e 2→3 (2018→2022).

**O35 Tec. em Gestão Pública** — só **2022** é oficial: contínuo 3,00 (faixa 4), FG 52,4, CE 50,1 (+2,3), 9 participantes de 14 inscritos = 64,3%. **Com um único oficial não existe variação, nem tendência, nem série oficial.**

### Comparação nos mesmos anos
- **Único ano em que as duas ofertas têm registro oficial: 2022.** Direito 2,39 (faixa 3), FG 56,8, CE 40,5, 88,6% (101 de 114). Tec. Gestão Pública 3,00 (faixa 4), FG 52,4, CE 50,1, 64,3% (9 de 14).
- Na série completa (didática), o contínuo de Tec. Gestão Pública fica acima do de Direito nos 11 anos (diferença de +0,30 a +0,92, e ela encolhe depois de 2018) — mas só 2022 é oficial nas duas, então isso é **característica da série didática**, não resultado do Inep.
- Cuidado de amostra: Direito tem 59–102 participantes por edição; Tecnologia em Gestão Pública tem 6–18 (6 em 2015–2019 e 2021; 9 em 2022). Não há, nos dados, desvio-padrão nem intervalo de confiança; não dá para afirmar o quanto isso "balança" a nota, só que cada aluno pesa mais.

### Série completa (vale só como dado didático da base)
- **Direito:** contínuo 1,96 (2015) → 1,85 (2018, mínimo) → 2,39 (2022) → 2,72 (2025, máximo; simulado). FG acima do CE em 11 de 11. Participação cai de 93,8% (2015) para 84,3% (2025, simulado) enquanto os participantes passam de 60 para 102. **O 2,72 é extrapolação, não resultado.**
- **Tec. Gestão Pública:** contínuo 2,63 (2015, mín.) → 3,02 (2023 e 2025, máx.); faixa 3 até 2021 e 4 de 2022 em diante. FG praticamente estável (51,8 em 2015 e em 2025) e CE de 51,5 para 46,8, de modo que FG − CE vai de +0,4 a +5,0. FG acima do CE em 11 de 11, mas com diferenças de 0,05 a 0,64 em 2015–2018 e 2020. **Todo esse desenho vem de uma âncora (2022).**

### Detalhes do que a tela faz (importante para a demonstração)
- Participação = `round(participantes/inscritos*100, 1)` no PHP; bate com a tela (ex.: 60/64 = 93,8%).
- **O selo de variação de faixa (↑/↓/= estável) só aparece quando a edição anterior tem a mesma origem** (`api/resultado.php`, `mesmaOrigem`). Em R09 isso significa que **nenhuma edição mostra seta ↑ ou ↓**: as 13 edições com selo mostram "= estável", e as 3 mudanças de faixa (Direito 2015→2016 e 2018→2019; Gestão Pública 2021→2022) misturam oficial e simulado e ficam sem selo. Por isso, **nas edições oficiais 2018 e 2022 não aparece "↑ +1 faixa"**; para mostrar a mudança de faixa é preciso trocar a edição na mão.
- A tela abre, por padrão, a edição mais recente de cada oferta: **2025, simulada** nas duas ofertas. Troquem a edição antes de falar.
- As 22 faixas estão de acordo com cortes de contínuo em 0,945 / 1,945 / 2,945 / 3,945 (**inferência feita a partir dos dados**; esses cortes não aparecem nos arquivos do professor). Exemplo: Direito 2015 (1,96, faixa 3) e 2018 (1,85, faixa 2).

---

## 2. Observações candidatas (da mais sólida à mais frágil)

### O1 — Direito: Formação Geral acima do Componente Específico nos três anos oficiais
- **Texto proposto:** "Em Direito, nos três anos com resultado oficial do Inep (2015, 2018 e 2022), a nota de Formação Geral ficou sempre acima da de Componente Específico. A diferença foi de 18,0 pontos em 2015, 10,2 em 2018 e 16,3 em 2022."
- **Números:** FG 56,6 / 45,5 / 56,8; CE 38,6 / 35,3 / 40,5; diferenças +18,0 / +10,2 / +16,3.
- **Origem:** 100% oficial (OFICIAL_INEP). Não usar os 11 de 11 da série completa como prova: os simulados são derivados dos oficiais.
- **Onde mostrar:** oferta Direito → edição 2015 → Consultar → card/bloco **Desempenho** (barras FG e CE e a frase "A Formação Geral está 18,0 pontos acima…"); repetir com 2018 e 2022. O selo "Oficial (Inep)" aparece nos cards e no Desempenho.
- **Risco/pergunta:** "FG e CE são provas diferentes; o que isso significa?" → *"Só comparamos as duas notas brutas; não estamos dizendo por que há diferença, nem que uma prova é mais fácil."* Também: "são só 3 anos?" → *"Sim, são os únicos anos oficiais de Direito na base."*

### O2 — 2022, único ano oficial nas duas ofertas: Gestão Pública (EaD) com conceito maior que Direito, porém com poucos participantes
- **Texto proposto:** "Em 2022, único ano com resultado oficial nas duas ofertas, Tecnologia em Gestão Pública (EaD) tem conceito contínuo 3,00 (faixa 4) e Direito 2,39 (faixa 3). Só que Gestão Pública teve 9 participantes, contra 101 em Direito, então a comparação pede cautela."
- **Números:** O35 2022: 3,00, faixa 4, FG 52,4, CE 50,1, 64,3% (9 de 14). O07 2022: 2,39, faixa 3, FG 56,8, CE 40,5, 88,6% (101 de 114).
- **Origem:** oficial nas duas. Ressalva: amostra de 9 alunos; não podemos explicar a diferença (modalidade? curso? tamanho?), só descrevê-la.
- **Onde mostrar:** filtros Edição = 2022 e alternar a oferta Direito ↔ Tec. em Gestão Pública (Consultar): cards Conceito ENADE (faixa 3 → 4), Conceito contínuo (2,39 → 3,00), Participação (88,6% → 64,3%) e Desempenho (diferença 16,3 → 2,3).
- **Risco/pergunta:** "Então EaD é melhor que presencial?" → *"Não dá para dizer: são cursos diferentes, e Gestão Pública teve 9 participantes. Só mostramos que, em 2022, os números oficiais foram esses."*

### O3 — Direito: conceito contínuo oficial de 1,85 (2018) para 2,39 (2022)
- **Texto proposto:** "Em Direito, o conceito contínuo oficial passou de 1,85 em 2018 (faixa 2) para 2,39 em 2022 (faixa 3), com Formação Geral de 45,5 para 56,8."
- **Números:** contínuo 1,85 → 2,39 (maior que o de 2015, 1,96); FG 45,5 → 56,8; CE 35,3 → 40,5; faixa 2 → 3.
- **Origem:** oficial. Ressalva: 2015 (1,96) também é oficial, então o desenho oficial é "queda 2015→2018, alta 2018→2022" (3 pontos).
- **Onde mostrar:** Direito, edição 2018 e depois 2022; apontar o card Conceito contínuo e a faixa. **Atenção:** a seta ↑ não aparece (a edição anterior é simulada); mostrem a faixa trocando a edição.
- **Risco:** "O que causou a melhora?" → *"Não sabemos; só descrevemos o que os números oficiais mostram."* "E entre 2018 e 2022 não há dados oficiais?" → *"Na nossa base, o que há nesse intervalo é simulado."*

### O4 — Direito: participação oficial menor em 2022 mesmo com quase o dobro de participantes
- **Texto proposto:** "Em Direito, entre 2018 e 2022 os participantes oficiais passaram de 59 para 101, mas a participação caiu de 95,2% para 88,6%."
- **Números:** 2015: 60/64 = 93,8%; 2018: 59/62 = 95,2%; 2022: 101/114 = 88,6%.
- **Origem:** oficial. **Onde mostrar:** card Participação (barra e "101 de 114") e tabela de histórico nas edições 2018 e 2022.
- **Risco:** "Isso é queda grave?" → *"São 6,6 pontos percentuais em duas edições oficiais; não vamos além disso."*

### O5 — Direito, série completa: queda até 2018 e alta depois (dado didático)
- **Texto proposto:** "Na série didática de Direito, o conceito contínuo cai de 1,96 (2015) para 1,85 (2018) e sobe até 2,72 em 2025; só 2015, 2018 e 2022 são oficiais."
- **Números:** 1,96 → 1,85 → 2,39 (2022, oficial) → 2,72 (2025). Tendência crescente (+0,93 ajustado), regra do script.
- **Origem:** **mista**. Os anos de 2023 a 2025 são extrapolação de tendência limitada, então a parte final é artefato do método.
- **Onde mostrar:** tabela de histórico (selos Oficial/Simulado) e barra da edição selecionada.
- **Risco:** "2025 é dado real?" → *"Não: é simulado e está identificado com o selo."*

### O6 — Gestão Pública, série completa: Formação Geral estável e Componente Específico em queda (dado didático)
- **Texto proposto:** "Na série didática de Tecnologia em Gestão Pública, a Formação Geral fica em torno de 51–53 e o Componente Específico cai de 51,5 (2015) para 46,8 (2025)."
- **Números:** FG 51,8 → 51,8; CE 51,5 → 46,8; FG − CE de +0,4 a +5,0.
- **Origem:** **simulada** (exceto 2022). Tudo extrapolado de uma única âncora. **Não recomendada**: descreve o método de simulação, não o curso.
- **Risco:** altíssimo (amostra de 6–18 participantes e série simulada).

---

## 3. Recomendação
- **Principal 1: O1.** 100% oficial, o professor vê o selo "Oficial" e a frase da barra na tela, e demonstra em 3 cliques (2015, 2018, 2022) sem depender de simulação.
- **Principal 2: O2.** Usa exatamente os filtros de oferta e edição que a apresentação precisa mostrar, só com registros oficiais, e a ressalva da amostra pequena é parte da própria observação (mostra espírito crítico).
- **Reserva: O3.** Oficial e fácil, mas a ausência da seta ↑ e a existência de 2015 (1,96) exigem explicar o contexto; use se faltar tempo nas duas primeiras ou se O2 for contestada.

---

## 4. Coerência entre ponto forte, ponto de atenção e os números

### Textos que a tela mostra nas edições recomendadas
| Oferta/ano | Ponto forte (banco) | Ponto de atenção (banco) | Coerente? |
|---|---|---|---|
| O07 2015 (FG−CE +18,0) | Formação Geral com resultado superior ao Componente Específico | Acompanhar o desempenho no Componente Específico | Sim |
| O07 2018 (+10,2) | idem | idem | Sim |
| O07 2022 (+16,3) | idem | idem | Sim |
| O35 2022 (+2,3) | idem | idem | Sim (diferença pequena; ver nota) |

### Linhas (das 22) em que o texto **contradiz** os números
**Nenhuma**, pela regra que usei (|FG−CE| ≤ 1,0 = "equilibrado"; > 1,0 = "FG superior"). Detalhe da regra e das 22 linhas na saída do script (seção AUDITORIA). A regra é minha, não do Inep nem do CSV; ela só foi sensível nestes casos: O35 2020 (+0,64, "equilibrado") e O35 2021 (+2,10, "FG superior"). Se vocês adotarem um limiar mais alto (por exemplo 2,5), as linhas O35 2019, 2021 e 2022 (diferenças de 2,32, 2,10 e 2,29) passariam a ser "equilibradas" e o texto atual de "FG superior" divergiria; com limiar 0,5, O35 2018 e 2020 (0,58 e 0,64) passariam a "FG superior" e o texto "equilibrado" divergiria.

### Fragilidades que não são contradição (para vocês decidirem)
1. **Só 4 textos distintos nas 44 colunas.** As 11 linhas de Direito têm exatamente o mesmo ponto forte e o mesmo ponto de atenção, mesmo com FG−CE indo de +10,2 a +18,0 e a faixa passando de 3 a 2. A tela diz "Observações sugeridas a partir dos indicadores" e o rodapé diz "interpretações curtas do grupo", mas o cabeçalho de `banco/dados_iniciais.sql` registra que são **sugestões do CSV** (`ponto_forte_sugerido`/`ponto_atencao_sugerido`), "a revisar pelo grupo". O PDF pede interpretações elaboradas pelo grupo: isso é um risco concreto.
2. **"Ponto forte" é relativo:** em Direito o texto chama de ponto forte a FG ser maior que o CE, mas o CE de Direito é de 35,3 a 40,5 nos anos oficiais; a leitura é "entre os dois componentes", não "forte" em termos absolutos.
3. **Variação do texto em Gestão Pública:** o ponto forte alterna entre "equilibrado" (2015–2018, 2020; diferenças de 0,05 a 0,64) e "FG superior" (2019, 2021, 2022–2025; 2,10 a 5,0) conforme uma regra que não está documentada. A tela mostra ao lado frases como "A Formação Geral está 0,6 pontos acima do Componente Específico" com o texto "Desempenho equilibrado": não é contradição, mas pode gerar pergunta.

### Sugestões de texto (curtas), se decidirem reescrever
| Oferta/ano | Texto atual | Sugestão coerente |
|---|---|---|
| O07 2015 | Formação Geral com resultado superior ao Componente Específico / Acompanhar o desempenho no Componente Específico | Forte: "Formação Geral (56,6) está 18,0 pontos acima do Componente Específico." Atenção: "Componente Específico foi o menor resultado da edição (38,6)." |
| O07 2018 | idem | Forte: "Formação Geral (45,5) acima do Componente Específico (35,3) em 10,2 pontos." Atenção: "Os dois componentes e o conceito (1,85, faixa 2) foram os menores da série oficial." |
| O07 2022 | idem | Forte: "Formação Geral subiu para 56,8; diferença de 16,3 sobre o Componente Específico." Atenção: "Participação em 88,6%, a menor entre os anos oficiais." |
| O35 2022 | idem | Forte: "Conceito contínuo de 3,00 (faixa 4), com Formação Geral e Componente Específico próximos." Atenção: "Apenas 9 participantes (64,3% dos inscritos): resultado sensível a poucos alunos." |
| O35 2015–2018, 2020 | Desempenho equilibrado… / Manter acompanhamento da participação e da evolução histórica | Atenção: "Série simulada com 6 a 7 participantes; participação de 63,6% a 75,0%." (dado didático) |

---

## 5. Roteiros de fala (~60 s cada)

### Roteiro O1 — Direito, 3 anos oficiais
1. *(Filtros: Direito, edição 2015, Consultar.)* "Vou começar por Direito, edição 2015. Esse selo diz 'Oficial (Inep)': é resultado publicado, não simulado."
2. *(Apontar o bloco Desempenho.)* "Aqui, Formação Geral 56,6 e Componente Específico 38,6. A tela diz que a Formação Geral está 18,0 pontos acima."
3. *(Trocar para 2018, Consultar.)* "Em 2018, também oficial: 45,5 contra 35,3, diferença de 10,2."
4. *(Trocar para 2022, Consultar.)* "E em 2022: 56,8 contra 40,5, diferença de 16,3."
5. "Então, nos três anos oficiais de Direito, a Formação Geral ficou sempre acima. Não estamos dizendo o porquê, só o que os números mostram. Nos outros anos, o selo mostra que são dados simulados."

### Roteiro O2 — 2022 nas duas ofertas
1. *(Edição 2022, Direito, Consultar.)* "2022 é o único ano oficial nas duas ofertas. Em Direito: conceito 2,39, faixa 3, participação de 88,6%, 101 de 114."
2. *(Trocar para Tecnologia em Gestão Pública, EaD, 2022, Consultar.)* "Em Tecnologia em Gestão Pública: contínuo 3,00, faixa 4."
3. *(Apontar a Participação.)* "Mas aqui são só 9 participantes de 14, 64,3%."
4. *(Apontar o Desempenho.)* "As notas são próximas: 52,4 e 50,1, só 2,3 de diferença. Em Direito a diferença era 16,3."
5. "Por isso, não dizemos que um curso é melhor que o outro: com 9 alunos, a nota é sensível, e os cursos e as modalidades são diferentes."

---

## 6. Perguntas prováveis do professor

1. **"Esses dados são reais ou simulados?"** — Misto. Dos 22 registros, 4 são oficiais do Inep (Direito 2015, 2018 e 2022; Tec. em Gestão Pública 2022) e 18 são simulados, identificados com selo em cada tela. Pela metodologia do próprio professor, os simulados são artificiais e "não podem ser apresentados como resultados reais"; os oficiais servem de âncora e não são alterados.
2. **"Como os simulados foram gerados?"** — Segundo o `METODOLOGIA_SIMULACAO.md`: interpolação linear entre os anos oficiais com pequena perturbação determinística, e extrapolação de tendência limitada fora do intervalo. Em Direito, os âncoras são 2015, 2018, 2022; em Gestão Pública, só 2022. Não fomos nós que simulamos: recebemos a base pronta.
3. **"Gestão Pública tem poucos participantes. Isso importa?"** — Sim: são 6 a 18 por edição (9 em 2022, 1 aluno ≈ 11% dos participantes), contra 59 a 102 em Direito. Os números mudam muito com poucos alunos e não há nos dados margem de erro; por isso só comparamos de forma descritiva e com ressalva.
4. **"E nos anos sem aplicação/resultados (por exemplo 2020)?"** — A base tem 11 registros por oferta, um por ano; os que não são oficiais foram simulados para "preencher anos sem publicação anual por oferta" (metodologia). Os arquivos não dizem quais anos tiveram prova; só que, para essas ofertas, os anos oficiais publicados são os listados acima. Os anos simulados aparecem com o selo e não os usamos como evidência.
5. **"Qual a diferença entre conceito contínuo e faixa?"** — O contínuo vai de 0 a 5 com casas decimais (a tela mostra 2); a faixa é o valor de 1 a 5 (ou SC) em que ele cai. Nos dados as faixas coincidem com cortes em 0,945/1,945/2,945/3,945 (inferência nossa; não estão nos arquivos). Por isso 1,96 (2015) é faixa 3 e 1,85 (2018) é faixa 2: uma diferença pequena no contínuo pode mudar a faixa.
6. **"Como a participação é calculada e por que há selo de origem?"** — Participação = participantes ÷ inscritos × 100, arredondada para 1 casa (feito no PHP e conferido contra o CSV). O selo existe porque a base mistura oficial e simulado e a própria documentação exige não ocultar a origem; sem ele, um dado simulado poderia ser lido como resultado do Inep. Extra: o selo de variação de faixa só aparece quando a edição anterior tem a mesma origem, para não comparar oficial com simulado.

---

## 7. O que não existe nos dados
- Desvio-padrão, intervalo de confiança, nota por aluno ou número de questões: **não existem**; não é possível quantificar a incerteza de Tec. em Gestão Pública.
- Causa de qualquer variação: não há variável explicativa; todas as observações são descritivas.
- Quais anos tiveram prova: os arquivos não informam; só indicam quais anos têm registro oficial por oferta.
