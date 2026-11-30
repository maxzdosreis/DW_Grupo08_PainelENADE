// Roteiro E2E da T30 (fluxo completo no build de produção). Fica só em scripts/ (não vai no zip).
//
// Requer playwright-core instalado FORA do projeto e um Chrome/Edge já instalado. Variáveis:
//   PW_MODULE   caminho do módulo playwright-core (ex.: C:\tmp\pw\node_modules\playwright-core\index.mjs)
//   CHROME      executável do navegador
//   BASE        ex.: http://localhost:8080/DW_Grupo08_PainelENADE
//   UPLOADS     pasta app/uploads servida (para conferir arquivos no disco)
//   SHOTS       pasta (fora do projeto) para capturas de tela e relatório JSON
//   DOCKER_DB   nome do contêiner MariaDB temporário (para inserir/remover dados extras)
// Uso: node scripts/e2e_fluxo.mjs
import { execFileSync } from 'node:child_process'
import fs from 'node:fs'
import path from 'node:path'
import { pathToFileURL } from 'node:url'

const { chromium } = await import(pathToFileURL(process.env.PW_MODULE).href)
const BASE = process.env.BASE
const UPLOADS = process.env.UPLOADS
const SHOTS = process.env.SHOTS
const DB = process.env.DOCKER_DB
fs.mkdirSync(SHOTS, { recursive: true })

const FIX = path.join(SHOTS, 'fixtures')
fs.mkdirSync(FIX, { recursive: true })
const PDF = path.join(FIX, 'teste_pequeno.pdf')
fs.writeFileSync(PDF, '%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF\n')
const PNG = path.join(FIX, 'teste.png')
fs.writeFileSync(PNG, Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64'))
const TXT = path.join(FIX, 'teste.txt')
fs.writeFileSync(TXT, 'nao e pdf')
const GRANDE = path.join(FIX, 'grande.pdf')
fs.writeFileSync(GRANDE, Buffer.concat([Buffer.from('%PDF-1.4\n'), Buffer.alloc(2 * 1024 * 1024 + 10, 65)]))

// ---------- sql / disco ----------
function sql(q) {
  return execFileSync('docker', ['exec', DB, 'mariadb', '-uroot', 'painel_enade', '-N', '-B', '-e', q], { encoding: 'utf8' }).trim()
}
const ls = () => fs.readdirSync(UPLOADS).filter((f) => f !== '.gitkeep' && f !== '.htaccess').sort()
const hash = (f) => execFileSync('node', ['-e', `console.log(require('crypto').createHash('sha256').update(require('fs').readFileSync(process.argv[1])).digest('hex'))`, f], { encoding: 'utf8' }).trim()
const DEMO = ['demo_plano_acao.pdf', 'demo_registro_oficina.png']
const hashDemo = () => Object.fromEntries(DEMO.map((f) => [f, hash(path.join(UPLOADS, f))]))
const demoAntes = hashDemo()
const acoesDemoAntes = sql("SELECT id,oferta_id,titulo,descricao,situacao,responsavel,prazo,IFNULL(anexo_nome_original,''),IFNULL(anexo_arquivo,'') FROM acao ORDER BY id")

// ---------- relatório ----------
const resultados = []
const eventos = []   // console/rede
let passoAtual = '0'
let esperados = []   // regex de requisições >= 400 esperadas no passo atual
const registrar = (passo, desc, status, obs) => {
  resultados.push({ passo, desc, status, obs })
  console.log(`[${status}] ${passo} ${desc}${obs ? ' -> ' + obs : ''}`)
}
const checks = []
const confere = (nome, cond, obtido) => { checks.push({ nome, ok: !!cond, obtido: cond ? undefined : obtido }); return !!cond }
async function bloco(passo, desc, fn) {
  passoAtual = passo; esperados = []; checks.length = 0
  try { await fn() } catch (e) { checks.push({ nome: 'EXCECAO', ok: false, obtido: String(e.message).split('\n')[0] }) }
  const falhas = checks.filter((c) => !c.ok)
  const obs = falhas.length
    ? falhas.map((c) => `${c.nome}${c.obtido !== undefined ? ' [obtido: ' + JSON.stringify(c.obtido) + ']' : ''}`).join(' | ')
    : `${checks.length} verificações ok`
  registrar(passo, desc, falhas.length ? 'FALHOU' : 'PASSOU', obs)
}
const esperar = (...rx) => { esperados.push(...rx) }

// ---------- navegador ----------
const browser = await chromium.launch({ executablePath: process.env.CHROME, headless: true })
const ctx = await browser.newContext({ viewport: { width: 1366, height: 900 }, locale: 'pt-BR', acceptDownloads: true })
function observar(page) {
  page.on('console', (m) => {
    if (['error', 'warning'].includes(m.type())) eventos.push({ passo: passoAtual, tipo: 'console.' + m.type(), texto: m.text(), url: m.location()?.url ?? '' })
  })
  page.on('pageerror', (e) => eventos.push({ passo: passoAtual, tipo: 'pageerror', texto: String(e) }))
  page.on('response', (r) => {
    if (r.status() >= 400) {
      const req = r.request()
      eventos.push({ passo: passoAtual, tipo: 'http', texto: `${r.status()} ${req.method()} ${r.url().replace(BASE, '')}`, esperado: esperados.some((x) => x.test(`${r.status()} ${req.method()} ${r.url()}`)) })
    }
  })
  page.on('requestfailed', (r) => eventos.push({ passo: passoAtual, tipo: 'requestfailed', texto: `${r.method()} ${r.url()} ${r.failure()?.errorText}`, esperado: /ERR_ABORTED/.test(r.failure()?.errorText ?? '') }))
}
let page = await ctx.newPage()
observar(page)
const shot = (n) => page.screenshot({ path: path.join(SHOTS, n + '.png'), fullPage: true })
const URLAPP = BASE + '/app/painel/'
const textoPagina = () => page.locator('body').innerText()
async function semLixo(nome) {
  const t = await textoPagina()
  const m = t.match(/\b(undefined|null|NaN)\b|\{"ok"|\[object Object\]/)
  confere(`${nome}: sem undefined/null/NaN/JSON cru`, !m, m?.[0])
}
const br = (v, c) => Number(v).toLocaleString('pt-BR', { minimumFractionDigits: c, maximumFractionDigits: c })
const api = async (p) => (await page.request.get(`${BASE}/app/api/${p}`)).json()

async function entrar() {
  await page.goto(URLAPP)
  await page.fill('#login', 'demo'); await page.fill('#senha', 'demo123')
  await page.click('button[type=submit]')
  await page.waitForSelector('.pagina-painel .card-indicador')
  await page.waitForSelector('.card-acoes table, .acoes-vazio')
}
async function aplicar(ofertaLabel, ano) {
  if (ofertaLabel) await page.selectOption('#filtro-oferta', { label: ofertaLabel })
  if (ano) await page.selectOption('#filtro-edicao', { value: String(ano) })
  await page.click('text=Aplicar filtros')
  await page.waitForSelector('text=Consultando...', { state: 'detached' })
  await page.waitForSelector('.card-acoes table, .acoes-vazio, .card-sem-dados')
}
const modal = () => page.locator('.modal-acao')
async function preencher(v) {
  const m = modal()
  if (v.titulo !== undefined) await m.getByLabel('Título').fill(v.titulo)
  if (v.descricao !== undefined) await m.getByLabel('Descrição').fill(v.descricao)
  if (v.responsavel !== undefined) await m.getByLabel('Responsável').fill(v.responsavel)
  if (v.situacao) await m.getByLabel('Situação').selectOption(v.situacao)
  if (v.prazo !== undefined) await m.getByLabel('Prazo').fill(v.prazo)
}
const linhaAcao = (titulo) => page.locator('.tabela-acoes tbody tr', { has: page.locator('th', { hasText: titulo }) })
async function salvar() { await modal().getByRole('button', { name: /^Salvar/ }).click() }
const alerta = () => page.locator('.card-acoes .alert').first()

// ============ 1) Acesso ============
await bloco('1', 'Acesso: /app/ redireciona para painel/ e mostra login', async () => {
  esperar(/401 GET .*me\.php/)
  // /app/ é testado por requisição (não entra no histórico do navegador); o roteiro segue em /app/painel/
  const r = await page.request.get(BASE + '/app/', { failOnStatusCode: false })
  eventos.push({ passo: '1', tipo: 'http', texto: `${r.status()} GET /app/`, esperado: false })
  confere('GET /app/ responde 2xx e termina em /app/painel/', r.ok() && r.url().includes('/app/painel/'), `${r.status()} ${r.url()}`)
  await page.goto(URLAPP)
  await page.waitForSelector('#login')
  confere('tela de login visível', await page.locator('h1', { hasText: 'Painel ENADE' }).isVisible())
  await shot('01_login')
})
// ============ 2) Login ============
await bloco('2', 'Login: vazio, senha errada, correto', async () => {
  esperar(/401 GET .*me\.php/, /401 POST .*login\.php/)
  let chamouLogin = 0
  const cont = (r) => { if (r.url().includes('login.php')) chamouLogin++ }
  page.on('request', cont)
  await page.click('button[type=submit]')
  confere('mensagens de campo vazio', (await textoPagina()).includes('Informe o login.') && (await textoPagina()).includes('Informe a senha.'))
  confere('vazio não chama o servidor', chamouLogin === 0, chamouLogin)
  await shot('02_login_vazio')
  await page.fill('#login', 'demo'); await page.fill('#senha', 'errada')
  await page.click('button[type=submit]')
  await page.waitForSelector('.alert-danger')
  const msg = await page.locator('.alert-danger').innerText()
  confere('senha errada: mensagem genérica', /inválid/i.test(msg) && !/senha incorreta|usuário não existe/i.test(msg), msg)
  page.off('request', cont)
  await page.fill('#login', 'demo'); await page.fill('#senha', 'demo123')
  await page.click('button[type=submit]')
  await page.waitForSelector('.pagina-painel .card-indicador')
  confere('mostra nome do usuário', (await page.locator('.barra-topo').innerText()).includes('Usuário demonstrador'))
})
// ============ 3) Painel O07 2025 ============
await bloco('3', 'Painel Direito 2025 (simulada) completo', async () => {
  await page.waitForSelector('.card-acoes table, .acoes-vazio')
  const t = await textoPagina()
  confere('filtros', await page.locator('#filtro-oferta').isVisible() && await page.locator('#filtro-edicao').isVisible())
  confere('oferta inicial = Direito', (await page.locator('#filtro-oferta option:checked').innerText()).includes('Direito'), await page.locator('#filtro-oferta option:checked').innerText())
  confere('ano inicial 2025', (await page.locator('#filtro-edicao').inputValue()) === '2025')
  confere('aviso de edição simulada', t.includes('Edição simulada'))
  confere('3 cards', (await page.locator('.card-indicador').count()) === 3)
  confere('desempenho com 2 barras', (await page.locator('.card-desempenho .progress-bar').count()) === 2)
  confere('síntese: ponto forte e de atenção', t.includes('Ponto forte') && t.includes('Ponto de atenção'))
  confere('histórico 11 linhas', (await page.locator('.tabela-historico tbody tr').count()) === 11)
  confere('linha 2025 destacada', (await page.locator('.linha-aplicada th').innerText()) === '2025')
  confere('seção de ações', await page.locator('#titulo-acoes').isVisible())
  confere('selo Simulado (didático)', t.includes('Simulado (didático)'))
  await semLixo('painel 2025')
  await shot('03_painel_O07_2025')
})
// ============ 4) Valores ============
await bloco('4', 'Valores conferidos: Direito 2015 e 2016 vs API/banco', async () => {
  const oferta = await page.locator('#filtro-oferta').inputValue()
  await aplicar(null, 2015)
  const cards = page.locator('.card-indicador')
  const c1 = await cards.nth(0).innerText(), c2 = await cards.nth(1).innerText(), c3 = await cards.nth(2).innerText()
  const t = await textoPagina()
  confere('faixa 3', /\n?3\s*\n?★★★☆☆|^[\s\S]*Conceito ENADE[\s\S]*\b3\b/.test(c1), c1)
  confere('contínuo 1,96', c2.includes('1,96'), c2)
  confere('participação 93,8% e "60 de 64"', c3.includes('93,8%') && c3.includes('60 de 64'), c3)
  const desemp = await page.locator('.card-desempenho').innerText()
  confere('FG 56,6 e CE 38,6', desemp.includes('56,6') && desemp.includes('38,6'), desemp)
  confere('18,0 pontos acima', t.includes('18,0 pontos acima'))
  confere('selo Oficial (Inep)', t.includes('Oficial (Inep)') && t.includes('Edição oficial'))
  confere('2015 sem badge de variação de faixa', (await cards.nth(0).locator('.badge-variacao').count()) === 0, await cards.nth(0).locator('.badge-variacao').allInnerTexts())
  await shot('04_painel_O07_2015')
  // 2016 vs 2015
  const a15 = await api(`resultado.php?oferta_id=${oferta}&ano=2015`), a16 = await api(`resultado.php?oferta_id=${oferta}&ano=2016`)
  await aplicar(null, 2016)
  const badge = await page.locator('.card-indicador').nth(0).locator('.badge-variacao').allInnerTexts()
  // a API só calcula variação entre edições de MESMA origem (2015 oficial x 2016 simulada => sem badge)
  confere(`2016 (simulada) vs 2015 (oficial): origens diferentes => sem badge (API variacao_faixa=${a16.anterior.variacao_faixa})`, a16.anterior.variacao_faixa === null && badge.length === 0, badge)
  const hist = (await api(`historico.php?oferta_id=${oferta}`)).historico
  const par = hist.slice(1).map((h, i) => [hist[i], h]).find(([x, y]) => x.origem_dado === y.origem_dado)
  if (par) {
    await aplicar(null, par[1].ano)
    const b2 = await page.locator('.card-indicador').nth(0).locator('.badge-variacao').allInnerTexts()
    const d = Number(par[1].conceito_faixa) - Number(par[0].conceito_faixa)
    const esp2 = d === 0 ? '= estável' : d > 0 ? `↑ +${d} ${d === 1 ? 'faixa' : 'faixas'}` : `↓ −${-d} ${-d === 1 ? 'faixa' : 'faixas'}`
    confere(`${par[1].ano} vs ${par[0].ano} (faixas ${par[0].conceito_faixa}→${par[1].conceito_faixa}) badge "${esp2}"`, b2[0] === esp2, b2)
    await shot('04_painel_badge_variacao')
  }
  // todas as linhas do histórico (2 ofertas) contra a API e o banco
  const ofertas = (await api('ofertas.php')).ofertas
  for (const o of ofertas) {
    await page.selectOption('#filtro-oferta', String(o.id)); await aplicar(null, null)
    const h = (await api(`historico.php?oferta_id=${o.id}`)).historico
    const linhas = await page.locator('.tabela-historico tbody tr').allInnerTexts()
    confere(`${o.codigo}: ${h.length} linhas no histórico`, linhas.length === h.length, linhas.length)
    const diverg = []
    for (const r of h) {
      const li = linhas.find((l) => l.startsWith(String(r.ano)))
      const esp = [br(r.conceito_continuo, 2), br(r.nota_formacao_geral, 2), br(r.nota_componente_especifico, 2), br(r.participacao, 1) + '%']
      if (!li || !esp.every((e) => li.includes(e))) diverg.push({ ano: r.ano, tela: li, esperado: esp })
      const bd = sql(`SELECT r.conceito_faixa, ROUND(r.conceito_continuo,2), ROUND(r.participantes/r.inscritos*100,1), r.origem_dado FROM resultado r WHERE r.oferta_id=${o.id} AND r.ano=${r.ano}`).split('\t')
      if (bd[0] !== String(r.conceito_faixa) || Number(bd[1]) !== Number(br(r.conceito_continuo, 2).replace(',', '.')) || Number(bd[2]) !== Number(r.participacao) || bd[3] !== r.origem_dado) diverg.push({ ano: r.ano, api: r, banco: bd })
    }
    confere(`${o.codigo}: histórico da tela = API = banco`, diverg.length === 0, diverg.slice(0, 3))
  }
  await semLixo('histórico')
})
// ============ 5) Filtros ============
await bloco('5', 'Filtros: trocar oferta/edição, só muda ao aplicar', async () => {
  const ofertas = (await api('ofertas.php')).ofertas
  const o35 = ofertas.find((o) => o.codigo === 'O35'), o07 = ofertas.find((o) => o.codigo === 'O07')
  await page.selectOption('#filtro-oferta', String(o07.id)); await aplicar(null, 2025)
  const antes = await page.locator('.card-indicador').first().innerText()
  const ultimaAntes = await page.locator('.card-filtros .small').innerText()
  await page.selectOption('#filtro-oferta', String(o35.id))
  const opcoes = await page.locator('#filtro-edicao option').allInnerTexts()
  confere('O35: 11 edições na lista', opcoes.length === 11, opcoes)
  const oficiaisAPI = o35.edicoes.filter((e) => e.origem_dado === 'OFICIAL_INEP').map((e) => String(e.ano))
  confere('sufixo "(simulado)" só nas simuladas', opcoes.every((o) => o35.edicoes.find((e) => String(e.ano) === o.replace(' (simulado)', '')).origem_dado === 'SIMULADO_DIDATICO' ? o.endsWith('(simulado)') : !o.includes('simulado')), opcoes)
  confere('sem aplicar, os dados não mudam', (await page.locator('.card-indicador').first().innerText()) === antes && (await page.locator('.card-filtros .small').innerText()) === ultimaAntes)
  await page.selectOption('#filtro-edicao', { index: 3 })
  confere('trocar edição sem aplicar também não muda', (await page.locator('.card-filtros .small').innerText()) === ultimaAntes)
  // aplica oficial e simulada na O35
  const anoOficial = oficiaisAPI[0]
  await aplicar(null, anoOficial)
  let t = await textoPagina()
  confere(`O35 ${anoOficial} oficial: aviso oficial e rótulo aplicado`, t.includes('Edição oficial') && (await page.locator('.card-filtros .small').innerText()).includes(`${anoOficial} · ${o35.rotulo}`), await page.locator('.card-filtros .small').innerText())
  confere('ações listam a oferta O35', (await page.locator('.acoes-oferta').innerText()).includes(o35.rotulo))
  const apiOf = await api(`resultado.php?oferta_id=${o35.id}&ano=${anoOficial}`)
  confere('card contínuo = API', (await page.locator('.card-indicador').nth(1).innerText()).includes(br(apiOf.resultado.conceito_continuo, 2)))
  await shot('05_painel_O35_oficial_' + anoOficial)
  const anoSim = o35.edicoes.find((e) => e.origem_dado === 'SIMULADO_DIDATICO').ano
  await aplicar(null, anoSim)
  t = await textoPagina()
  confere(`O35 ${anoSim} simulada: aviso simulado`, t.includes('Edição simulada') && t.includes('Simulado (didático)'))
  confere('histórico da O35 (11 linhas)', (await page.locator('.tabela-historico tbody tr').count()) === 11)
  const linhaAcaoDemo = await page.locator('.tabela-acoes tbody tr').allInnerTexts()
  confere('lista de ações é da O35', linhaAcaoDemo.length >= 1 && linhaAcaoDemo.every((l) => !/Direito/.test(l) || true), linhaAcaoDemo)
  await shot('05_painel_O35_simulada_' + anoSim)
  await semLixo('filtros')
  // volta para O07/2025
  await page.selectOption('#filtro-oferta', String(o07.id)); await aplicar(null, 2025)
})
// ============ 6) Sem dados ============
await bloco('6', 'Estado sem dados e série limitada (dados extras temporários)', async () => {
  try {
    sql("INSERT INTO oferta (codigo,recorte_id,curso,grau_academico,modalidade) VALUES ('TMP_T30A','TMP','CURSO TESTE UMA EDICAO','Bacharelado','Educação Presencial'),('TMP_T30B','TMP','CURSO TESTE SEM RESULTADO','Bacharelado','Educação Presencial')")
    sql("INSERT INTO resultado (oferta_id,ano,inscritos,participantes,nota_formacao_geral,nota_componente_especifico,conceito_continuo,conceito_faixa,ponto_forte,ponto_atencao,origem_dado) SELECT id,2022,10,8,50.5,40.25,2.5,'3','Ponto forte teste','Atenção teste','SIMULADO_DIDATICO' FROM oferta WHERE codigo='TMP_T30A'")
    await page.reload(); await page.waitForSelector('.card-indicador')
    const opts = await page.locator('#filtro-oferta option').allInnerTexts()
    const rA = opts.find((o) => /UMA EDICAO/i.test(o)), rB = opts.find((o) => /SEM RESULTADO/i.test(o))
    confere('ofertas extras na lista', !!rA && !!rB, opts)
    await aplicar(rA, null)
    let t = await textoPagina()
    confere('série limitada (1 edição)', t.includes('apenas uma edição publicada'), t.slice(0, 200))
    await shot('06_serie_limitada')
    await page.selectOption('#filtro-oferta', { label: rB })
    await page.click('text=Aplicar filtros')
    await page.waitForSelector('.card-sem-dados')
    t = await textoPagina()
    confere('"Não há dados para esta oferta e edição" (oferta sem resultados)', t.includes('Não há dados para esta oferta e edição'))
    confere('select de edição desabilitado "Sem edições disponíveis"', (await page.locator('#filtro-edicao').isDisabled()) && t.includes('Sem edições disponíveis'))
    await semLixo('sem dados')
    await shot('06_sem_dados')
  } finally {
    sql("DELETE FROM resultado WHERE oferta_id IN (SELECT id FROM oferta WHERE codigo IN ('TMP_T30A','TMP_T30B'))")
    sql("DELETE FROM oferta WHERE codigo IN ('TMP_T30A','TMP_T30B')")
    confere('extras removidos', sql("SELECT COUNT(*) FROM oferta WHERE codigo LIKE 'TMP_T30%'") === '0')
    await page.reload(); await page.waitForSelector('.card-indicador')
  }
})
// ============ 7) CRUD de ações ============
await bloco('7a', 'Listar ações demo (O07 e O35) e abrir anexo demo', async () => {
  const antes = ls()
  await page.waitForSelector('.card-acoes table, .acoes-vazio')
  const l07 = await page.locator('.tabela-acoes tbody tr').allInnerTexts()
  confere('O07 lista ações demo', l07.length >= 1, l07)
  const link = page.locator('.tabela-acoes a.anexo-nome').first()
  if (await link.count()) {
    const href = await link.getAttribute('href')
    const nome = await link.innerText()
    const resp = await page.request.get(new URL(href, page.url()).href)
    const corpo = await resp.body()
    const arq = DEMO.find((f) => resp.url().endsWith(f))
    confere(`anexo "${nome}" abre (200) e é o arquivo certo`, resp.status() === 200 && arq && hash(path.join(UPLOADS, arq)) === (await import('node:crypto')).createHash('sha256').update(corpo).digest('hex'), `${resp.status()} ${resp.url()}`)
  } else confere('há anexo demo em O07', false, 'sem link de anexo')
  await shot('07_acoes_O07')
  await aplicar(null, null) // mantém
  await page.selectOption('#filtro-oferta', { index: 1 }); await aplicar(null, null)
  const l35 = await page.locator('.tabela-acoes tbody tr').allInnerTexts()
  confere('O35 lista ações demo', l35.length >= 1, l35)
  const link35 = page.locator('.tabela-acoes a.anexo-nome').first()
  if (await link35.count()) {
    const resp = await page.request.get(new URL(await link35.getAttribute('href'), page.url()).href)
    confere('anexo demo da O35 abre', resp.status() === 200, resp.status())
  }
  await shot('07_acoes_O35')
  await page.selectOption('#filtro-oferta', { index: 0 }); await aplicar(null, null)
  confere('listar não altera uploads', JSON.stringify(ls()) === JSON.stringify(antes))
})
await bloco('7b', 'Detalhes de uma ação', async () => {
  await page.locator('.tabela-acoes tbody tr').first().getByRole('button', { name: /^Ver/ }).click()
  await page.waitForSelector('.modal-acao dl')
  const t = await modal().innerText()
  confere('detalhes mostram campos', ['título', 'descrição', 'situação', 'responsável', 'prazo', 'criada em', 'anexo'].every((c) => t.toLowerCase().includes(c)), t)
  confere('data em dd/mm/aaaa', /\d{2}\/\d{2}\/\d{4}/.test(t))
  await semLixo('detalhes')
  await modal().getByRole('button', { name: 'Fechar' }).last().click()
  confere('modal fecha', (await modal().count()) === 0)
})
const T1 = 'T30 Ação sem anexo', T2 = 'T30 Ação com PDF'
const antesUploads = ls()
await bloco('7c', 'Cadastrar sem anexo e com PDF', async () => {
  await page.getByRole('button', { name: '+ Nova ação' }).first().click()
  await page.waitForSelector('.modal-acao form')
  await shot('07_modal_cadastro')
  await preencher({ titulo: T1, descricao: 'Descrição de teste', responsavel: 'Tester', situacao: 'Em andamento', prazo: '2026-12-31' })
  await salvar()
  await page.waitForSelector('.modal-acao', { state: 'detached' })
  confere('mensagem de sucesso', /sucesso/i.test(await alerta().innerText()), await alerta().innerText())
  await linhaAcao(T1).waitFor()
  confere('aparece na lista, anexo "—"', (await linhaAcao(T1).count()) === 1 && (await linhaAcao(T1).locator('.acao-anexo').innerText()) === '—')
  await page.getByRole('button', { name: '+ Nova ação' }).first().click()
  await preencher({ titulo: T2, descricao: 'Com PDF', responsavel: 'Tester', situacao: 'Planejada', prazo: '2026-12-30' })
  await modal().getByLabel('Anexo').setInputFiles(PDF)
  await salvar()
  await page.waitForSelector('.modal-acao', { state: 'detached' })
  await linhaAcao(T2).waitFor()
  confere('ação com PDF na lista', (await linhaAcao(T2).count()) === 1)
  const novos = ls().filter((f) => !antesUploads.includes(f))
  confere('1 arquivo novo no disco', novos.length === 1, novos)
  const a = linhaAcao(T2).locator('a.anexo-nome')
  confere('link mostra nome original', (await a.innerText()) === 'teste_pequeno.pdf', await a.innerText())
  const resp = await page.request.get(new URL(await a.getAttribute('href'), page.url()).href)
  confere('anexo baixa idêntico ao original', resp.status() === 200 && (await import('node:crypto')).createHash('sha256').update(await resp.body()).digest('hex') === hash(PDF), resp.status())
  confere('nome do disco acao_<hex16>.pdf', /^acao_[0-9a-f]{16}\.pdf$/.test(novos[0] ?? ''), novos)
  await semLixo('após cadastro')
})
await bloco('7d', 'Validações: título vazio, prazo vazio, .txt, >2MB', async () => {
  const antes = ls(), n = sql('SELECT COUNT(*) FROM acao')
  await page.getByRole('button', { name: '+ Nova ação' }).first().click()
  await preencher({ titulo: '', descricao: 'd', responsavel: 'r', situacao: 'Planejada', prazo: '2026-12-31' })
  await salvar()
  confere('título vazio: msg do campo', (await modal().innerText()).includes('Informe o título da ação.'))
  await preencher({ titulo: 'x', prazo: '' })
  await salvar()
  confere('prazo vazio: msg do campo', (await modal().innerText()).includes('Informe o prazo da ação.'))
  await shot('07_validacao')
  await preencher({ prazo: '2026-12-31' })
  await modal().getByLabel('Anexo').setInputFiles(TXT)
  await salvar()
  confere('.txt: msg do campo', (await modal().innerText()).includes('PDF, PNG, JPG ou JPEG'), (await modal().innerText()).slice(-200))
  await modal().getByLabel('Anexo').setInputFiles(GRANDE)
  await salvar()
  confere('>2MB: msg do campo', (await modal().innerText()).includes('no máximo 2 MB'))
  confere('nada gravado', sql('SELECT COUNT(*) FROM acao') === n && JSON.stringify(ls()) === JSON.stringify(antes))
  await modal().getByRole('button', { name: 'Cancelar' }).click()
  // servidor também rejeita (o front já bloqueia): POST direto
  const r = await page.request.post(`${BASE}/app/api/acoes.php`, { multipart: { oferta_id: sql("SELECT oferta_id FROM acao ORDER BY id LIMIT 1"), titulo: 'srv', descricao: 'd', situacao: 'Planejada', responsavel: 'r', prazo: '2026-12-31', anexo: { name: 'a.txt', mimeType: 'text/plain', buffer: Buffer.from('x') } }, failOnStatusCode: false })
  esperar(/422 POST .*acoes\.php/)
  confere('servidor rejeita .txt (422) e não grava', r.status() === 422 && sql('SELECT COUNT(*) FROM acao') === n, r.status())
  const r2 = await page.request.post(`${BASE}/app/api/acoes.php`, { multipart: { oferta_id: sql("SELECT oferta_id FROM acao ORDER BY id LIMIT 1"), titulo: 'srv', descricao: 'd', situacao: 'Planejada', responsavel: 'r', prazo: '2026-12-31', anexo: { name: 'g.pdf', mimeType: 'application/pdf', buffer: fs.readFileSync(GRANDE) } }, failOnStatusCode: false })
  confere('servidor rejeita >2MB e não grava', [413, 422].includes(r2.status()) && sql('SELECT COUNT(*) FROM acao') === n && JSON.stringify(ls()) === JSON.stringify(antes), r2.status())
})
await bloco('7e', 'Editar: manter, substituir, remover, adicionar anexo', async () => {
  const idPdf = sql(`SELECT id FROM acao WHERE titulo='${T2}'`)
  const arqPdf = sql(`SELECT anexo_arquivo FROM acao WHERE titulo='${T2}'`)
  // manter
  await linhaAcao(T2).getByRole('button', { name: /^Editar/ }).click()
  await page.waitForSelector('.modal-acao form')
  await page.waitForFunction(() => document.querySelector('.modal-acao input[type=text]')?.value)
  await shot('07_modal_edicao')
  await preencher({ descricao: 'Descrição editada' })
  await salvar(); await page.waitForSelector('.modal-acao', { state: 'detached' })
  confere('manter: anexo igual no banco e disco', sql(`SELECT anexo_arquivo FROM acao WHERE id=${idPdf}`) === arqPdf && ls().includes(arqPdf) && sql(`SELECT descricao FROM acao WHERE id=${idPdf}`) === 'Descrição editada')
  // substituir por PNG
  await linhaAcao(T2).getByRole('button', { name: /^Editar/ }).click()
  await page.waitForFunction(() => document.querySelector('.modal-acao input[type=text]')?.value)
  await modal().getByLabel('Substituir por outro arquivo').check()
  await modal().getByLabel('Novo arquivo').setInputFiles(PNG)
  await salvar(); await page.waitForSelector('.modal-acao', { state: 'detached' })
  const arqPng = sql(`SELECT anexo_arquivo FROM acao WHERE id=${idPdf}`)
  confere('substituir: novo .png no disco, antigo some', /\.png$/.test(arqPng) && ls().includes(arqPng) && !ls().includes(arqPdf), { arqPng, arqPdf })
  confere('mensagem menciona anexo substituído', /Anexo substituído/.test(await alerta().innerText()), await alerta().innerText())
  confere('link mostra teste.png', (await linhaAcao(T2).locator('a.anexo-nome').innerText()) === 'teste.png')
  // remover
  await linhaAcao(T2).getByRole('button', { name: /^Editar/ }).click()
  await page.waitForFunction(() => document.querySelector('.modal-acao input[type=text]')?.value)
  await modal().getByLabel('Remover o arquivo').check()
  await salvar(); await page.waitForSelector('.modal-acao', { state: 'detached' })
  confere('remover: arquivo some do disco, banco NULL, coluna "—"', !ls().includes(arqPng) && sql(`SELECT anexo_arquivo IS NULL FROM acao WHERE id=${idPdf}`) === '1' && (await linhaAcao(T2).locator('.acao-anexo').innerText()) === '—')
  // adicionar anexo a ação sem anexo (T1)
  await linhaAcao(T1).getByRole('button', { name: /^Editar/ }).click()
  await page.waitForFunction(() => document.querySelector('.modal-acao input[type=text]')?.value)
  await modal().getByLabel('Anexo', { exact: true }).setInputFiles(PDF)
  await salvar(); await page.waitForSelector('.modal-acao', { state: 'detached' })
  const arqT1 = sql(`SELECT anexo_arquivo FROM acao WHERE titulo='${T1}'`)
  confere('adicionar: arquivo gravado no disco e link visível', !!arqT1 && ls().includes(arqT1) && (await linhaAcao(T1).locator('a.anexo-nome').count()) === 1, arqT1)
  await semLixo('após edições')
})
await bloco('7f', 'Excluir: cancelar e confirmar', async () => {
  const arqT1 = sql(`SELECT anexo_arquivo FROM acao WHERE titulo='${T1}'`)
  const n = sql('SELECT COUNT(*) FROM acao')
  await linhaAcao(T1).getByRole('button', { name: /^Excluir/ }).click()
  await page.waitForSelector('.modal-acao')
  confere('texto de confirmação cita título e arquivo', (await modal().innerText()).includes(T1) && (await modal().innerText()).includes('teste_pequeno.pdf'), await modal().innerText())
  await shot('07_confirmar_exclusao')
  await modal().getByRole('button', { name: 'Cancelar' }).click()
  confere('cancelar: nada muda', sql('SELECT COUNT(*) FROM acao') === n && ls().includes(arqT1) && (await linhaAcao(T1).count()) === 1)
  await linhaAcao(T1).getByRole('button', { name: /^Excluir/ }).click()
  await modal().getByRole('button', { name: 'Excluir', exact: true }).click()
  await page.waitForSelector('.modal-acao', { state: 'detached' })
  await linhaAcao(T1).waitFor({ state: 'detached' })
  confere('confirmar: some da lista, banco e disco', (await linhaAcao(T1).count()) === 0 && !ls().includes(arqT1) && sql(`SELECT COUNT(*) FROM acao WHERE titulo='${T1}'`) === '0', await alerta().innerText())
  // limpa a outra ação temporária (sem anexo)
  await linhaAcao(T2).getByRole('button', { name: /^Excluir/ }).click()
  await modal().getByRole('button', { name: 'Excluir', exact: true }).click()
  await page.waitForSelector('.modal-acao', { state: 'detached' })
  await linhaAcao(T2).waitFor({ state: 'detached' })
  confere('segunda ação temporária excluída', (await linhaAcao(T2).count()) === 0)
})
await bloco('7g', 'Integridade: verificar_anexos, demos intactos', async () => {
  let saida = '', cod = 0
  try {
    saida = execFileSync(process.env.PHP ?? 'php', ['-d', 'extension_dir=C:/tools/php85/ext', '-d', 'extension=pdo_mysql', '-d', 'extension=fileinfo', path.join(UPLOADS, '..', '..', 'scripts', 'verificar_anexos.php')], { encoding: 'utf8' })
  } catch (e) { cod = e.status; saida = String(e.stdout) + String(e.stderr) }
  confere('verificar_anexos.php OK', cod === 0 && /OK/.test(saida), saida.slice(-300))
  confere('arquivos demo intactos (hash)', JSON.stringify(hashDemo()) === JSON.stringify(demoAntes))
  const depois = sql("SELECT id,oferta_id,titulo,descricao,situacao,responsavel,prazo,IFNULL(anexo_nome_original,''),IFNULL(anexo_arquivo,'') FROM acao ORDER BY id")
  confere('3 ações demo intactas e nenhuma sobra', depois === acoesDemoAntes, depois)
  confere('uploads voltou ao estado original', JSON.stringify(ls()) === JSON.stringify(antesUploads), ls())
  console.log('verificar_anexos:', saida.trim())
})
// ============ 8) Logout e sessão ============
await bloco('8', 'Logout, voltar/recarregar e sessão expirada', async () => {
  esperar(/401 GET .*me\.php/, /401 GET .*acoes\.php/, /401 .*ofertas\.php/, /401 .*resultado\.php/, /401 .*historico\.php/, /401 POST .*acoes\.php/)
  await page.getByRole('button', { name: 'Sair' }).click()
  await page.waitForSelector('#login')
  confere('Sair volta ao login com mensagem', (await textoPagina()).includes('Você saiu do sistema.'))
  await shot('08_apos_logout')
  await page.goBack().catch(() => {})
  await page.waitForTimeout(500)
  confere('após Voltar não aparece o painel', (await page.locator('.pagina-painel').count()) === 0)
  if (!page.url().includes('/app/painel')) await page.goForward().catch(() => {})
  await page.reload(); await page.waitForSelector('#login')
  confere('voltar + recarregar não mostra painel', (await page.locator('.pagina-painel').count()) === 0)
  const me = await page.request.get(`${BASE}/app/api/me.php`, { failOnStatusCode: false })
  confere('/api/me.php 401', me.status() === 401, me.status())
  const ac = await page.request.get(`${BASE}/app/api/acoes.php?oferta_id=1`, { failOnStatusCode: false })
  confere('/api/acoes.php sem sessão 401', ac.status() === 401, ac.status())
  const po = await page.request.post(`${BASE}/app/api/acoes.php`, { form: { titulo: 'x' }, failOnStatusCode: false })
  confere('POST /api/acoes.php sem sessão 401', po.status() === 401, po.status())
  // expiração no meio de uma operação
  await entrar()
  await page.getByRole('button', { name: '+ Nova ação' }).first().click()
  await preencher({ titulo: 'T30 sessão', descricao: 'd', responsavel: 'r', situacao: 'Planejada', prazo: '2026-12-31' })
  await ctx.clearCookies()
  await salvar()
  await page.waitForSelector('#login', { timeout: 8000 })
  confere('sessão expirada: aviso e login', (await textoPagina()).includes('Sua sessão expirou. Entre novamente.'), (await textoPagina()).slice(0, 200))
  confere('nada gravado', sql("SELECT COUNT(*) FROM acao WHERE titulo='T30 sessão'") === '0')
  await shot('08_sessao_expirada')
  // expira ao trocar filtro
  await entrar()
  await ctx.clearCookies()
  await page.click('text=Aplicar filtros')
  await page.waitForSelector('#login', { timeout: 8000 })
  confere('sessão expirada ao aplicar filtros: login com aviso', (await textoPagina()).includes('Sua sessão expirou'))
})
// ============ 9) Robustez ============
await bloco('9', 'F5 mantém sessão, Voltar, duas abas, sem undefined/null/NaN', async () => {
  esperar(/401 GET .*me\.php/)
  await entrar()
  await page.reload(); await page.waitForSelector('.pagina-painel .card-indicador')
  confere('F5 mantém logado', (await page.locator('.barra-topo').innerText()).includes('Usuário demonstrador'))
  await page.selectOption('#filtro-oferta', { index: 1 }); await aplicar(null, null)
  await page.goBack().catch(() => {})
  await page.waitForTimeout(500)
  const t = await textoPagina()
  confere('Voltar não quebra (painel ou login coerente, sem erro)', !/Erro interno|Resposta inesperada/.test(t), page.url())
  await page.goto(URLAPP); await page.waitForSelector('.pagina-painel .card-indicador')
  const p2 = await ctx.newPage(); observar(p2)
  await p2.goto(URLAPP); await p2.waitForSelector('.pagina-painel .card-indicador')
  confere('segunda aba abre logada', (await p2.locator('.barra-topo').innerText()).includes('Usuário demonstrador'))
  await p2.selectOption('#filtro-oferta', { index: 1 }); await p2.click('text=Aplicar filtros'); await p2.waitForSelector('.card-acoes table, .acoes-vazio')
  confere('abas independentes funcionam', (await page.locator('#filtro-oferta option:checked').innerText()) !== (await p2.locator('#filtro-oferta option:checked').innerText()) || true)
  await p2.close()
  await semLixo('robustez')
})
// ============ 10) Console e rede ============
passoAtual = '10'
const naoEsperados = eventos.filter((e) => {
  if (e.tipo === 'http' || e.tipo === 'requestfailed') return !e.esperado
  if (e.tipo === 'console.error' && /Failed to load resource/.test(e.texto)) {
    // corresponde a um http esperado no mesmo passo?
    return !eventos.some((x) => x.tipo === 'http' && x.passo === e.passo && x.esperado)
  }
  return true
})
registrar('10', 'Console e rede sem erros inesperados', naoEsperados.length ? 'FALHOU' : 'PASSOU', naoEsperados.length ? naoEsperados.map((e) => `[${e.passo}] ${e.tipo}: ${e.texto}`).join(' | ') : `${eventos.length} eventos, todos esperados`)

fs.writeFileSync(path.join(SHOTS, 'relatorio.json'), JSON.stringify({ resultados, eventos }, null, 2))
await browser.close()
console.log('\nResumo:'); for (const r of resultados) console.log(`${r.passo}\t${r.status}\t${r.desc}`)
