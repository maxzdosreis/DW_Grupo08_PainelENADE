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

export function descreverDiferenca(diferenca) {
  if (!ehNumero(diferenca)) return null
  const n = Number(diferenca)
  if (n === 0) {
    return 'Formação Geral e Componente Específico têm a mesma nota nesta edição.'
  }

  const pontos = formatarDecimal(Math.abs(n), 1)
  const sentido = n > 0 ? 'acima' : 'abaixo'
  return `A Formação Geral está ${pontos} pontos ${sentido} do Componente Específico nesta edição.`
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
