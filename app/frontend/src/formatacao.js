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

export function rotuloEdicao(edicao) {
  if (!edicao) return ''
  if (edicao.origem_dado === 'SIMULADO_DIDATICO') return `${edicao.ano} (simulado)`
  return String(edicao.ano)
}

export function descreverComposicao(resumo) {
  if (!resumo || !ehNumero(resumo.total_edicoes) || Number(resumo.total_edicoes) <= 0) return null

  const total = Number(resumo.total_edicoes)
  const oficiais = ehNumero(resumo.oficiais) ? Number(resumo.oficiais) : 0
  const simulados = ehNumero(resumo.simulados) ? Number(resumo.simulados) : 0

  const partes = []
  if (oficiais > 0) partes.push(`${oficiais} ${oficiais === 1 ? 'oficial' : 'oficiais'}`)
  if (simulados > 0) partes.push(`${simulados} ${simulados === 1 ? 'simulado' : 'simulados'}`)

  const titulo = `${total} ${total === 1 ? 'edição' : 'edições'}`
  return partes.length > 0 ? `${titulo}: ${partes.join(' e ')}` : titulo
}

export function textoRodape(resumo) {
  const temIntervalo = resumo && ehNumero(resumo.primeiro_ano) && ehNumero(resumo.ultimo_ano)
  const periodo = temIntervalo ? ` ${resumo.primeiro_ano}–${resumo.ultimo_ano}` : ''
  return `Base didática${periodo}: registros oficiais publicados pelo Inep e registros simulados, identificados em cada edição.`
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

export function formatarData(iso) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(iso ?? '').slice(0, 10))
  return m ? `${m[3]}/${m[2]}/${m[1]}` : VAZIO
}

export function classeSituacao(situacao) {
  if (situacao === 'Concluída') return 'badge-situacao badge-situacao--concluida'
  if (situacao === 'Em andamento') return 'badge-situacao badge-situacao--andamento'
  if (situacao === 'Planejada') return 'badge-situacao badge-situacao--planejada'
  return 'badge-situacao badge-situacao--outra'
}
