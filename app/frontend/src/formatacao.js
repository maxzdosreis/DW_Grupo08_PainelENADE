const VAZIO = '—'

function ehNumero(valor) {
  return valor !== null && valor !== undefined && !Number.isNaN(Number(valor))
}

export function formatarDecimal(valor, casas = 2) {
  if (!ehNumero(valor)) return VAZIO
  return Number(valor).toLocaleString('pt-BR', {
    minimumFractionDigits: casas,
    maximumFractionDigits: casas,
  })
}

export function formatarPercentual(valor) {
  if (!ehNumero(valor)) return VAZIO
  return `${formatarDecimal(valor, 1)}%`
}

export function rotuloOrigem(origem) {
  if (origem === 'OFICIAL_INEP') return { texto: 'Oficial (Inep)', tipo: 'oficial' }
  if (origem === 'SIMULADO_DIDATICO') return { texto: 'Simulado (didático)', tipo: 'simulado' }
  return { texto: VAZIO, tipo: 'neutro' }
}

export function descreverVariacaoFaixa(variacao) {
  if (!ehNumero(variacao)) return null
  const n = Number(variacao)
  if (n === 0) return { texto: '= estável', tipo: 'neutro' }

  const modulo = Math.abs(n)
  const unidade = modulo === 1 ? 'faixa' : 'faixas'
  if (n > 0) return { texto: `↑ +${modulo} ${unidade}`, tipo: 'positivo' }
  return { texto: `↓ −${modulo} ${unidade}`, tipo: 'negativo' }
}
