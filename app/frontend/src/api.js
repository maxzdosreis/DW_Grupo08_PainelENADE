export const API_BASE = import.meta.env.DEV ? '/api' : '../api'

const ERRO_REDE = 'Não foi possível conectar ao servidor.'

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

  try {
    const resposta = await fetch(`${API_BASE}/${caminho}`, config)
    const dados = await resposta.json().catch(() => null)
    return {
      ok: resposta.ok && dados !== null && dados.ok !== false,
      status: resposta.status,
      dados: dados ?? { ok: false, erro: 'Resposta inesperada do servidor.' },
    }
  } catch {
    return { ok: false, status: 0, dados: { ok: false, erro: ERRO_REDE } }
  }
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
