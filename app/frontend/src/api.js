export const API_BASE = import.meta.env.DEV ? '/api' : '../api'

export const ERRO_REDE =
  'Não foi possível conectar ao servidor. Verifique sua conexão e tente novamente.'
export const ERRO_INESPERADO = 'Resposta inesperada do servidor. Tente novamente.'
export const ERRO_INTERNO = 'Erro interno. Tente novamente.'
export const ERRO_SESSAO = 'Sua sessão expirou. Entre novamente.'

function erroPorStatus(status) {
  if (status === 401) return ERRO_SESSAO
  if (status === 404) return 'Não encontrado. Atualize a página e tente novamente.'
  if (status === 413) return 'O anexo deve ter no máximo 2 MB.'
  if (status >= 500) return ERRO_INTERNO
  return ERRO_INESPERADO
}

export async function pedir(caminho, opcoes = {}) {
  const { metodo = 'GET', corpo } = opcoes
  const config = {
    method: metodo,
    credentials: 'same-origin',
    headers: { Accept: 'application/json' },
  }
  if (corpo instanceof FormData) {
    config.body = corpo
  } else if (corpo !== undefined) {
    config.headers['Content-Type'] = 'application/json'
    config.body = JSON.stringify(corpo)
  }

  let resposta
  try {
    resposta = await fetch(`${API_BASE}/${caminho}`, config)
  } catch {
    return { ok: false, status: 0, dados: { ok: false, erro: ERRO_REDE } }
  }

  let dados = null
  try {
    dados = await resposta.json()
  } catch {
    dados = null
  }

  if (dados === null || typeof dados !== 'object' || Array.isArray(dados)) {
    return {
      ok: false,
      status: resposta.status,
      dados: { ok: false, erro: erroPorStatus(resposta.status) },
    }
  }

  const ok = resposta.ok && dados.ok !== false
  if (!ok && (typeof dados.erro !== 'string' || dados.erro.trim() === '')) {
    dados = { ...dados, ok: false, erro: erroPorStatus(resposta.status) }
  }
  return { ok, status: resposta.status, dados }
}

export function login(login, senha) {
  return pedir('login.php', { metodo: 'POST', corpo: { login, senha } })
}

export function logout() {
  return pedir('logout.php', { metodo: 'POST' })
}

export function usuarioAtual() {
  return pedir('me.php')
}

export function listarOfertas() {
  return pedir('ofertas.php')
}

export function buscarResultado(ofertaId, ano) {
  let caminho = `resultado.php?oferta_id=${encodeURIComponent(ofertaId)}`
  if (ano !== null && ano !== undefined) {
    caminho += `&ano=${encodeURIComponent(ano)}`
  }
  return pedir(caminho)
}

export function buscarHistorico(ofertaId) {
  return pedir(`historico.php?oferta_id=${encodeURIComponent(ofertaId)}`)
}

export function listarAcoes(ofertaId) {
  return pedir(`acoes.php?oferta_id=${encodeURIComponent(ofertaId)}`)
}

export function verAcao(id) {
  return pedir(`acoes.php?id=${encodeURIComponent(id)}`)
}

export function criarAcao(formData) {
  return pedir('acoes.php', { metodo: 'POST', corpo: formData })
}

export function editarAcao(id, formData) {
  return pedir(`acoes.php?id=${encodeURIComponent(id)}`, { metodo: 'POST', corpo: formData })
}

export function excluirAcao(id) {
  return pedir(`acoes.php?id=${encodeURIComponent(id)}`, { metodo: 'DELETE' })
}

export function urlAnexo(urlRelativa) {
  const limpa = String(urlRelativa ?? '').replace(/^(\.{1,2}\/)+/, '')
  return (import.meta.env.DEV ? '/' : '../') + limpa
}
