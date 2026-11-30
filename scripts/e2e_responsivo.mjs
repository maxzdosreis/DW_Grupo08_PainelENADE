// Roteiro E2E da T31 (responsividade em largura reduzida). Fica só em scripts/ (não vai no zip).
//
// Requer playwright-core instalado FORA do projeto e um Chrome/Edge já instalado. Variáveis:
//   PW_MODULE   caminho do módulo playwright-core (ex.: C:\tmp\pw\node_modules\playwright-core\index.mjs)
//   CHROME      executável do navegador
//   BASE        ex.: http://localhost:8080/t31app   (a app fica em BASE/app/painel/)
//   SHOTS       pasta (fora do projeto) para capturas e relatório JSON
//   FASE        "antes" | "depois" (subpasta de SHOTS)         [padrão: antes]
//   DOCKER_DB   contêiner MariaDB TEMPORÁRIO (para inserir/remover uma oferta sem resultados)
//   DB_NAME     banco temporário dentro do contêiner           [padrão: painel_enade_t31]
//   VIEWPORTS   opcional, lista separada por vírgula (ex.: 360x740,390x844)
// Uso: node scripts/e2e_responsivo.mjs
//
// Cria dados TEMPORÁRIOS (1 ação de estresse, 1 oferta sem resultados, 1 ação de alerta) e remove no final.
// Nunca altera as ações demo nem os arquivos demo. Use só em banco/servidor temporários.
import { execFileSync } from 'node:child_process'
import fs from 'node:fs'
import path from 'node:path'
import { pathToFileURL } from 'node:url'

const { chromium } = await import(pathToFileURL(process.env.PW_MODULE).href)
const BASE = process.env.BASE
const FASE = process.env.FASE || 'antes'
const DB = process.env.DOCKER_DB
const DBNAME = process.env.DB_NAME || 'painel_enade_t31'
const SAIDA = path.join(process.env.SHOTS, FASE)
fs.mkdirSync(SAIDA, { recursive: true })
const URLAPP = BASE + '/app/painel/'

const TODOS = [
  { nome: '360x740', width: 360, height: 740, movel: true },
  { nome: '390x844', width: 390, height: 844, movel: true },
  { nome: '768x1024', width: 768, height: 1024, movel: false },
  { nome: '844x390', width: 844, height: 390, movel: true },
  { nome: '1280x800', width: 1280, height: 800, movel: false },
]
const filtro = process.env.VIEWPORTS ? process.env.VIEWPORTS.split(',') : null
const VIEWPORTS = TODOS.filter((v) => !filtro || filtro.includes(v.nome))

function sql(q) {
  return execFileSync('docker', ['exec', DB, 'mariadb', '-uroot', DBNAME, '-N', '-B', '-e', q], { encoding: 'utf8' }).trim()
}

// ---------- dados de estresse ----------
const GIGANTE = 'PalavraGigantesemNenhumEspacoParaTestarQuebraDeLinhaEmContainersEstreitosÁÉÍÓÚÇ'
const TITULO = ('T31 estresse ' + GIGANTE + ' tituloLongo '.repeat(6)).slice(0, 150)
const DESCRICAO = 'Descrição ' + GIGANTE.repeat(4) + '\nSegunda linha com texto normal para conferir quebras de linha.'
const RESPONSAVEL = ('Responsável ' + 'Fulano-de-Tal-e-Sicrano '.repeat(6)).slice(0, 100)
const ANEXO_NOME =
  'Relatório_de_acompanhamento_pedagógico_do_curso_de_Direito_—_integração_ensino_pesquisa_extensão_e_ação_comunitária_versão_final_revisada_2025.pdf'
const PDF = Buffer.from('%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF\n')
const TMP_OFERTA = 'TMP_T31'
const TITULO_ALERTA = 'T31 alerta temporario'

// ---------- medição dentro da página ----------
function medirNaPagina(opcoes) {
  const { movel } = opcoes
  const W = window.innerWidth, H = window.innerHeight
  const RAIZ = document.querySelector('.modal-acao') || document.body // com modal aberto, mede só o modal
  const visivel = (el) => {
    const r = el.getBoundingClientRect()
    if (r.width === 0 || r.height === 0) return false
    const cs = getComputedStyle(el)
    return cs.visibility !== 'hidden' && cs.display !== 'none' && !el.closest('.visually-hidden')
  }
  const sel = (el) => {
    let s = el.tagName.toLowerCase()
    if (el.id) s += '#' + el.id
    const c = (el.getAttribute('class') || '').trim().split(/\s+/).filter(Boolean).slice(0, 3)
    if (c.length) s += '.' + c.join('.')
    return s
  }
  const todos = Array.from(RAIZ.querySelectorAll('*')).filter(
    (el) => !['SCRIPT', 'STYLE', 'OPTION'].includes(el.tagName) && !el.classList.contains('modal-backdrop') && visivel(el)
  )
  const dentroDeTabela = (el) => !!el.closest('.table-responsive')

  // 1) estouro horizontal da página e de elementos
  const estouros = []
  for (const el of todos) {
    if (dentroDeTabela(el)) continue
    const r = el.getBoundingClientRect()
    if (r.right > W + 1 || r.left < -1) estouros.push({ el: sel(el), left: Math.round(r.left), right: Math.round(r.right) })
  }
  // 2) texto estourando a própria caixa (conteúdo maior que o contêiner, sem rolagem própria)
  const cortes = []
  for (const el of todos) {
    if (dentroDeTabela(el) || ['INPUT', 'TEXTAREA', 'SELECT', 'FORM', 'FIELDSET'].includes(el.tagName)) continue
    const cs = getComputedStyle(el)
    if (['auto', 'scroll'].includes(cs.overflowX) || cs.overflowX === 'hidden') {
      if (cs.overflowX === 'hidden' && el.scrollWidth > el.clientWidth + 1 && !el.classList.contains('progress')) {
        cortes.push({ el: sel(el), scrollWidth: el.scrollWidth, clientWidth: el.clientWidth, tipo: 'hidden' })
      }
      continue
    }
    if (el.scrollWidth > el.clientWidth + 1 && el.clientWidth > 0 && cs.display !== 'inline') {
      cortes.push({ el: sel(el), scrollWidth: el.scrollWidth, clientWidth: el.clientWidth, tipo: 'visible' })
    }
  }

  // 3) alvos de toque
  const alvos = []
  const seletorAlvo = 'button, a[href], select, input:not([type=hidden]), textarea, summary, [role=button]'
  for (const el of Array.from(RAIZ.querySelectorAll(seletorAlvo))) {
    if (!visivel(el)) continue
    let r = el.getBoundingClientRect()
    let w = r.width, h = r.height
    if (el.type === 'radio' || el.type === 'checkbox') {
      const l = el.labels && el.labels[0]
      if (l) {
        const lr = l.getBoundingClientRect()
        w = Math.max(w, lr.width); h = Math.max(h, lr.height)
      }
    }
    alvos.push({ el: sel(el), w: Math.round(w), h: Math.round(h), texto: (el.innerText || el.value || el.getAttribute('aria-label') || '').slice(0, 30) })
  }
  const alvosPequenos = alvos.filter((a) => a.w < 40 || a.h < 40)
  // espaçamento entre botões de opções
  const gaps = []
  RAIZ.querySelectorAll('.botoes-opcoes').forEach((g) => {
    const bs = Array.from(g.children).map((b) => b.getBoundingClientRect())
    for (let i = 1; i < bs.length; i++) {
      const h = bs[i].left - bs[i - 1].right, v = bs[i].top - bs[i - 1].bottom
      gaps.push(Math.round(Math.max(h, v) * 10) / 10)
    }
  })
  const gapMin = gaps.length ? Math.min(...gaps) : null

  // 4) fontes
  const camposPequenos = []
  for (const el of Array.from(RAIZ.querySelectorAll('input:not([type=hidden]):not([type=radio]):not([type=checkbox]), select, textarea'))) {
    if (!visivel(el)) continue
    const fs = parseFloat(getComputedStyle(el).fontSize)
    if (fs < 16) camposPequenos.push({ el: sel(el), fontSize: fs })
  }
  const textoPequeno = {}
  const textoPequenoBadge = {}
  const contrastes = {}
  const parse = (c) => {
    const m = c.match(/rgba?\(([^)]+)\)/)
    if (!m) return null
    const p = m[1].split(/[ ,\/]+/).filter(Boolean).map(Number)
    return { r: p[0], g: p[1], b: p[2], a: p.length > 3 ? p[3] : 1 }
  }
  const sobre = (f, b) => ({ r: f.r * f.a + b.r * (1 - f.a), g: f.g * f.a + b.g * (1 - f.a), b: f.b * f.a + b.b * (1 - f.a), a: 1 })
  const fundoEfetivo = (el) => {
    const pilha = []
    for (let e = el; e; e = e.parentElement) {
      const c = parse(getComputedStyle(e).backgroundColor)
      if (c && c.a > 0) { pilha.push(c); if (c.a === 1) break }
    }
    let base = { r: 255, g: 255, b: 255, a: 1 }
    for (let i = pilha.length - 1; i >= 0; i--) base = sobre(pilha[i], base)
    return base
  }
  const lum = (c) => {
    const f = (v) => { v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
    return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b)
  }
  for (const el of todos) {
    const temTexto = Array.from(el.childNodes).some((n) => n.nodeType === 3 && n.textContent.trim())
    if (!temTexto) continue
    const cs = getComputedStyle(el)
    const tam = parseFloat(cs.fontSize)
    const chave = sel(el)
    const badge = /badge|btn-close/.test(el.getAttribute('class') || '')
    if (tam < 14) (badge ? textoPequenoBadge : textoPequeno)[chave] = tam
    if (el.getAttribute('role') === 'img') continue // glifos decorativos (estrelas) com aria-label
    const fg = parse(cs.color)
    if (!fg) continue
    const bg = fundoEfetivo(el)
    const fgc = sobre(fg, bg)
    const l1 = lum(fgc), l2 = lum(bg)
    const ratio = (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05)
    const grande = tam >= 24 || (tam >= 18.66 && parseInt(cs.fontWeight, 10) >= 700)
    if (ratio < (grande ? 3 : 4.5) && !(el.disabled)) {
      contrastes[chave + ' ' + cs.color + ' / rgb(' + [bg.r, bg.g, bg.b].map(Math.round).join(',') + ')'] = Math.round(ratio * 100) / 100
    }
  }

  // 5) modal
  let modal = null
  const mc = document.querySelector('.modal-acao .modal-content')
  if (mc) {
    const r = mc.getBoundingClientRect()
    const corpo = mc.querySelector('.modal-body')
    const rod = mc.querySelector('.modal-footer')
    const csb = corpo ? getComputedStyle(corpo) : null
    const rr = rod ? rod.getBoundingClientRect() : null
    const botoes = rod ? Array.from(rod.querySelectorAll('button')).map((b) => { const br = b.getBoundingClientRect(); return br.top >= -0.5 && br.bottom <= H + 0.5 && br.left >= -0.5 && br.right <= W + 0.5 }) : []
    modal = {
      left: Math.round(r.left), right: Math.round(W - r.right), top: Math.round(r.top), bottom: Math.round(H - r.bottom),
      altura: Math.round(r.height), alturaViewport: H,
      corpoRolaH: !!corpo && corpo.scrollWidth > corpo.clientWidth + 1, corpoRola: !!corpo && ['auto', 'scroll'].includes(csb.overflowY),
      corpoScrollH: corpo ? corpo.scrollHeight : 0, corpoClientH: corpo ? corpo.clientHeight : 0,
      rodapeNaTela: rr ? rr.top >= -0.5 && rr.bottom <= H + 0.5 : null,
      botoesRodapeAlcancaveis: botoes.length ? botoes.every(Boolean) : null,
    }
    modal.margemOk = r.left >= 7.5 && W - r.right >= 7.5 && r.top >= -0.5 && r.bottom <= H + 0.5
    modal.cabeNaTela = modal.margemOk
  }
  return {
    innerWidth: W, innerHeight: H,
    scrollWidth: document.documentElement.scrollWidth,
    bodyScrollWidth: document.body.scrollWidth,
    paginaSemRolagemH: document.documentElement.scrollWidth <= W,
    estouros: estouros.slice(0, 8), cortes: cortes.slice(0, 8),
    alvosPequenos: movel ? alvosPequenos.slice(0, 12) : [], totalAlvosPequenos: movel ? alvosPequenos.length : 0,
    gapMin, camposPequenos: movel ? camposPequenos : [],
    textoPequeno, textoPequenoBadge, contrastes, modal,
  }
}

// ---------- execução ----------
const browser = await chromium.launch({ executablePath: process.env.CHROME, headless: true })
const relatorio = { fase: FASE, base: BASE, gerado: new Date().toISOString(), viewports: {} }

// preparação dos dados temporários (uma vez)
let idEstresse = null
{
  const ctx0 = await browser.newContext({ viewport: { width: 1280, height: 800 }, locale: 'pt-BR' })
  const p0 = await ctx0.newPage()
  await p0.goto(URLAPP)
  await p0.fill('#login', 'demo'); await p0.fill('#senha', 'demo123'); await p0.click('button[type=submit]')
  await p0.waitForSelector('.pagina-painel .card-indicador')
  const ofertas = (await (await p0.request.get(`${BASE}/app/api/ofertas.php`)).json()).ofertas
  const o07 = ofertas.find((o) => o.codigo === 'O07')
  const r = await p0.request.post(`${BASE}/app/api/acoes.php`, {
    multipart: {
      oferta_id: String(o07.id), titulo: TITULO, descricao: DESCRICAO, situacao: 'Em andamento', responsavel: RESPONSAVEL, prazo: '2026-12-31',
      anexo: { name: ANEXO_NOME, mimeType: 'application/pdf', buffer: PDF },
    },
  })
  const j = await r.json()
  if (!r.ok()) throw new Error('falha ao criar ação de estresse: ' + JSON.stringify(j))
  idEstresse = sql(`SELECT id FROM acao WHERE titulo LIKE 'T31 estresse%' ORDER BY id DESC LIMIT 1`)
  sql(`INSERT INTO oferta (codigo,recorte_id,curso,grau_academico,modalidade) VALUES ('${TMP_OFERTA}','TMP','CURSO DE TESTE SEM RESULTADO T31','Bacharelado','Educação Presencial')`)
  await ctx0.close()
  console.log('dados temporários criados: ação', idEstresse, 'e oferta', TMP_OFERTA)
}

try {
  for (const vp of VIEWPORTS) {
    const ctx = await browser.newContext({
      viewport: { width: vp.width, height: vp.height }, locale: 'pt-BR',
      isMobile: vp.movel, hasTouch: vp.movel, deviceScaleFactor: 1,
    })
    const page = await ctx.newPage()
    const dir = path.join(SAIDA, vp.nome)
    fs.mkdirSync(dir, { recursive: true })
    const rel = { telas: {}, eventos: [], rotacao: null, foco: null }
    relatorio.viewports[vp.nome] = rel
    let passo = '0'
    let esperados = []
    page.on('console', (m) => { if (['error', 'warning'].includes(m.type())) rel.eventos.push({ passo, tipo: 'console.' + m.type(), texto: m.text(), esperado: esperados.some((x) => x.test(m.text())) }) })
    page.on('pageerror', (e) => rel.eventos.push({ passo, tipo: 'pageerror', texto: String(e), esperado: false }))
    page.on('response', (r) => {
      if (r.status() >= 400) rel.eventos.push({ passo, tipo: 'http', texto: `${r.status()} ${r.request().method()} ${r.url().replace(BASE, '')}`, esperado: esperados.some((x) => x.test(`${r.status()} ${r.request().method()} ${r.url()}`)) })
    })
    page.on('requestfailed', (r) => rel.eventos.push({ passo, tipo: 'requestfailed', texto: `${r.method()} ${r.url()} ${r.failure()?.errorText}`, esperado: /ERR_ABORTED/.test(r.failure()?.errorText ?? '') }))

    const esperar = (...x) => { esperados.push(...x) }
    const modal = () => page.locator('.modal-acao')
    const medir = () => page.evaluate(medirNaPagina, { movel: vp.movel })
    async function tela(nome, fn, { cheia = true } = {}) {
      passo = nome; esperados = []
      let erro = null
      try { await fn() } catch (e) { erro = String(e.message).split('\n')[0] }
      if (!vp.movel) await page.mouse.move(0, 0)
      await page.waitForTimeout(450)
      const m = await medir()
      m.erroNoRoteiro = erro
      rel.telas[nome] = m
      try { await page.screenshot({ path: path.join(dir, nome + '.png'), fullPage: cheia }) } catch { /* ignore */ }
      console.log(`[${vp.nome}] ${nome}: scrollW ${m.scrollWidth} x innerW ${m.innerWidth}${erro ? ' ERRO ' + erro : ''}`)
    }
    async function aplicar(rx, ano) {
      if (rx) {
        const label = await page.locator('#filtro-oferta option').evaluateAll((os, src) => os.find((o) => new RegExp(src, 'i').test(o.textContent))?.textContent, rx.source)
        await page.selectOption('#filtro-oferta', { label })
      }
      if (ano) await page.selectOption('#filtro-edicao', { value: String(ano) })
      await page.click('text=Aplicar filtros')
      await page.waitForSelector('text=Consultando...', { state: 'detached' })
      await page.waitForSelector('.card-acoes table, .acoes-vazio, .card-sem-dados')
    }
    const linhaEstresse = () => page.locator('.tabela-acoes tbody tr', { has: page.locator('th', { hasText: 'T31 estresse' }) })
    async function fecharModal() {
      if (await modal().count()) {
        await modal().getByRole('button', { name: /^(Fechar|Cancelar)$/ }).last().click()
        await page.waitForSelector('.modal-acao', { state: 'detached' })
      }
    }

    // --- login ---
    await tela('01_login_erro', async () => {
      esperar(/401 GET .*me\.php/, /401 POST .*login\.php/, /Failed to load resource.*401/)
      await page.goto(URLAPP)
      await page.waitForSelector('#login')
      await page.click('button[type=submit]')
      await page.fill('#login', 'demo'); await page.fill('#senha', 'errada')
      await page.click('button[type=submit]')
      await page.waitForSelector('.alert-danger')
    })
    await tela('02_login_campos_vazios', async () => {
      esperar(/401/, /Failed to load resource.*401/)
      await page.fill('#login', ''); await page.fill('#senha', '')
      await page.click('button[type=submit]')
      await page.waitForSelector('.is-invalid, .invalid-feedback, .text-danger')
    })
    // --- painel O07 2025 ---
    await tela('03_painel_O07_2025', async () => {
      esperar(/Failed to load resource.*401/)
      await page.fill('#login', 'demo'); await page.fill('#senha', 'demo123')
      await page.click('button[type=submit]')
      await page.waitForSelector('.pagina-painel .card-indicador')
      await page.waitForSelector('.card-acoes table, .acoes-vazio')
    })
    await tela('04_painel_O07_2015_oficial', async () => { await aplicar(/Direito/, 2015) })
    await tela('05_painel_O35', async () => { await aplicar(/Gest[aã]o P[uú]blica/, null) })
    await tela('06_sem_dados', async () => { await aplicar(/SEM RESULTADO T31/, null) })
    // --- ações ---
    await tela('07_acoes_lista_O07_com_estresse', async () => {
      await aplicar(/Direito/, 2025)
      await linhaEstresse().waitFor()
      await page.locator('.card-acoes').scrollIntoViewIfNeeded()
    })
    await tela('08_modal_detalhes_estresse', async () => {
      await linhaEstresse().getByRole('button', { name: /^Ver/ }).click()
      await page.waitForSelector('.modal-acao dl')
    }, { cheia: false })
    await fecharModal()
    await tela('09_modal_cadastro_com_erros', async () => {
      await page.getByRole('button', { name: '+ Nova ação' }).first().click()
      await page.waitForSelector('.modal-acao form')
      await modal().getByRole('button', { name: /^Salvar/ }).click()
      await page.waitForSelector('.modal-acao .is-invalid, .modal-acao .invalid-feedback')
    }, { cheia: false })
    await fecharModal()
    await tela('10_modal_edicao_anexo_manter', async () => {
      await linhaEstresse().getByRole('button', { name: /^Editar/ }).click()
      await page.waitForSelector('.modal-acao form')
      await page.waitForFunction(() => document.querySelector('.modal-acao input[type=text]')?.value)
    }, { cheia: false })
    await tela('11_modal_edicao_anexo_substituir', async () => {
      await modal().getByLabel('Substituir por outro arquivo').check()
      await page.waitForSelector('.modal-acao input[type=file]')
    }, { cheia: false })
    await tela('12_modal_edicao_anexo_remover', async () => {
      await modal().getByLabel('Remover o arquivo').check()
    }, { cheia: false })
    await fecharModal()
    await tela('13_modal_confirmar_exclusao', async () => {
      await linhaEstresse().getByRole('button', { name: /^Excluir/ }).click()
      await page.waitForSelector('.modal-acao')
    }, { cheia: false })
    await fecharModal()
    await tela('14_alerta_sucesso', async () => {
      await page.getByRole('button', { name: '+ Nova ação' }).first().click()
      await page.waitForSelector('.modal-acao form')
      const m = modal()
      await m.getByLabel('Título').fill(TITULO_ALERTA)
      await m.getByLabel('Descrição').fill('Descrição temporária')
      await m.getByLabel('Responsável').fill('Teste')
      await m.getByLabel('Prazo').fill('2026-12-30')
      await m.getByRole('button', { name: /^Salvar/ }).click()
      await page.waitForSelector('.modal-acao', { state: 'detached' })
      await page.waitForSelector('.card-acoes .alert-success')
      await page.locator('.card-acoes').scrollIntoViewIfNeeded()
    })
    await tela('15_alerta_sucesso_exclusao', async () => {
      await page.locator('.tabela-acoes tbody tr', { has: page.locator('th', { hasText: TITULO_ALERTA }) }).getByRole('button', { name: /^Excluir/ }).click()
      await page.waitForSelector('.modal-acao')
      await modal().getByRole('button', { name: 'Excluir', exact: true }).click()
      await page.waitForSelector('.modal-acao', { state: 'detached' })
      await page.waitForSelector('.card-acoes .alert-success')
      await page.locator('.card-acoes').scrollIntoViewIfNeeded()
    })
    await tela('16_alerta_erro_lista_acoes', async () => {
      esperar(/500 GET .*acoes\.php/, /Failed to load resource.*500/)
      await page.route('**/api/acoes.php?*', (route) => (route.request().method() === 'GET' ? route.fulfill({ status: 500, contentType: 'application/json', body: JSON.stringify({ ok: false, erro: 'Erro interno. Tente novamente.' }) }) : route.continue()))
      await aplicar(/Gest[aã]o P[uú]blica/, null).catch(() => {})
      await page.waitForSelector('.card-acoes .alert-danger')
      await page.locator('.card-acoes').scrollIntoViewIfNeeded()
    })
    await page.unroute('**/api/acoes.php?*')
    await page.reload(); await page.waitForSelector('.pagina-painel .card-indicador')

    // --- foco por teclado (painel) ---
    {
      passo = 'foco_teclado'
      const falhas = []
      await page.evaluate(() => document.activeElement && document.activeElement.blur())
      for (let i = 0; i < 14; i++) {
        await page.keyboard.press('Tab')
        const info = await page.evaluate(() => {
          const el = document.activeElement
          if (!el || el === document.body) return null
          const cs = getComputedStyle(el)
          const outline = cs.outlineStyle !== 'none' && parseFloat(cs.outlineWidth) > 0
          const sombra = cs.boxShadow !== 'none'
          return { el: el.tagName.toLowerCase() + (el.id ? '#' + el.id : '') + '.' + (el.getAttribute('class') || '').split(/\s+/)[0], visivel: outline || sombra }
        })
        if (info && !info.visivel) falhas.push(info.el)
      }
      rel.foco = { falhas }
    }

    // --- rotação 390x844 -> 844x390 -> 390x844 ---
    if (vp.nome === '390x844') {
      passo = 'rotacao'
      await aplicar(/Direito/, 2025)
      const r1 = await medir()
      await page.setViewportSize({ width: 844, height: 390 }); await page.waitForTimeout(300)
      const r2 = await medir()
      await page.screenshot({ path: path.join(dir, '17_rotacao_paisagem.png'), fullPage: true })
      await linhaEstresse().getByRole('button', { name: /^Editar/ }).click()
      await page.waitForSelector('.modal-acao form'); await page.waitForTimeout(300)
      const r3 = await medir()
      await page.screenshot({ path: path.join(dir, '18_rotacao_modal_edicao_paisagem.png') })
      await page.setViewportSize({ width: 390, height: 844 }); await page.waitForTimeout(300)
      const r4 = await medir()
      await fecharModal()
      rel.rotacao = {
        retrato: [r1.scrollWidth, r1.innerWidth], paisagem: [r2.scrollWidth, r2.innerWidth],
        paisagemModal: [r3.scrollWidth, r3.innerWidth, r3.modal], voltaRetratoModal: [r4.scrollWidth, r4.innerWidth, r4.modal],
      }
    }
    await ctx.close()
  }
} finally {
  // limpeza dos dados temporários
  try {
    sql(`DELETE FROM acao WHERE titulo LIKE 'T31 estresse%' OR titulo='${TITULO_ALERTA}'`)
    sql(`DELETE FROM oferta WHERE codigo='${TMP_OFERTA}'`)
    const arqs = sql("SELECT anexo_arquivo FROM acao WHERE anexo_arquivo IS NOT NULL")
    relatorio.restante = { acoes: sql('SELECT COUNT(*) FROM acao'), ofertas: sql('SELECT COUNT(*) FROM oferta'), anexos: arqs }
  } catch (e) { console.error('falha na limpeza', e.message) }
  await browser.close()
}

fs.writeFileSync(path.join(SAIDA, 'relatorio.json'), JSON.stringify(relatorio, null, 1))
console.log('relatório:', path.join(SAIDA, 'relatorio.json'), JSON.stringify(relatorio.restante))
