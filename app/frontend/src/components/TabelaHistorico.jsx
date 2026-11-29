import { formatarDecimal, formatarPercentual, rotuloOrigem } from '../formatacao.js'

const VAZIO = '—'
const MSG_SERIE_LIMITADA =
  'Esta oferta possui apenas uma edição publicada. A série histórica é limitada.'
const MSG_SEM_DADOS = 'Sem dados para esta oferta.'

function formatarInteiro(valor) {
  if (valor === null || valor === undefined || Number.isNaN(Number(valor))) return VAZIO
  return Number(valor).toLocaleString('pt-BR')
}

function formatarFaixa(faixa) {
  return faixa === null || faixa === undefined || faixa === '' ? VAZIO : String(faixa)
}

export default function TabelaHistorico({ historico, serieLimitada, mensagem, anoSelecionado }) {
  const lista = Array.isArray(historico) ? historico : []

  const linhas = [...lista].reverse()

  return (
    <section className="card shadow-sm mt-4 card-historico">
      <div className="card-body">
        <h2 className="h6 mb-0">Histórico da oferta</h2>
        <p className="small text-secondary mb-3">Todas as edições disponíveis</p>

        {linhas.length === 0 ? (
          <div className="alert alert-info mb-0" role="status">
            {mensagem || MSG_SEM_DADOS}
          </div>
        ) : (
          <>
            {serieLimitada && linhas.length === 1 && (
              <div className="alert alert-info" role="status">
                {mensagem || MSG_SERIE_LIMITADA}
              </div>
            )}

            <div className="table-responsive">
              <table className="table table-sm table-hover align-middle mb-0 tabela-historico">
                <caption className="visually-hidden">
                  Histórico das edições da oferta, da mais recente para a mais antiga, com
                  conceitos, notas, participação e origem do dado.
                </caption>
                <thead>
                  <tr>
                    <th scope="col">Edição</th>
                    <th scope="col">Conceito ENADE (faixa)</th>
                    <th scope="col" className="num">Conceito contínuo</th>
                    <th scope="col" className="num">Formação Geral</th>
                    <th scope="col" className="num">Componente Específico</th>
                    <th scope="col" className="num">Inscritos</th>
                    <th scope="col" className="num">Participantes</th>
                    <th scope="col" className="num">Participação</th>
                    <th scope="col">Origem do dado</th>
                  </tr>
                </thead>
                <tbody>
                  {linhas.map((l) => {
                    const aplicada = l.ano === anoSelecionado
                    const origem = rotuloOrigem(l.origem_dado)
                    return (
                      <tr
                        key={l.ano}
                        className={aplicada ? 'linha-aplicada' : undefined}
                        aria-current={aplicada ? 'true' : undefined}
                      >
                        <th scope="row">{l.ano}</th>
                        <td>{formatarFaixa(l.conceito_faixa)}</td>
                        <td className="num">{formatarDecimal(l.conceito_continuo, 2)}</td>
                        <td className="num">{formatarDecimal(l.nota_formacao_geral, 2)}</td>
                        <td className="num">{formatarDecimal(l.nota_componente_especifico, 2)}</td>
                        <td className="num">{formatarInteiro(l.inscritos)}</td>
                        <td className="num">{formatarInteiro(l.participantes)}</td>
                        <td className="num">{formatarPercentual(l.participacao)}</td>
                        <td>
                          <span className={`badge-origem badge-origem--${origem.tipo}`}>
                            {origem.texto}
                          </span>
                        </td>
                      </tr>
                    )
                  })}
                </tbody>
              </table>
            </div>

            <p className="small text-secondary mt-2 mb-0">
              Registros simulados são dados didáticos e não representam resultado oficial do Inep.
            </p>
          </>
        )}
      </div>
    </section>
  )
}
