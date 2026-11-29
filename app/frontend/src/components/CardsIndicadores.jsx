import {
  descreverVariacaoFaixa,
  formatarDecimal,
  formatarPercentual,
} from '../formatacao.js'
import OrigemBadge from './OrigemBadge.jsx'

const VAZIO = '—'

function Estrelas({ faixa }) {
  return (
    <span className="estrelas" role="img" aria-label={`Faixa ${faixa} de 5`}>
      {[1, 2, 3, 4, 5].map((n) => (n <= faixa ? '★' : '☆'))}
    </span>
  )
}

export default function CardsIndicadores({ resultado, anterior, origem }) {
  if (!resultado) return null

  const faixaTexto = resultado.conceito_faixa
  const faixaNumero = /^[1-5]$/.test(faixaTexto ?? '') ? Number(faixaTexto) : null
  const semConceito = faixaTexto === 'SC'

  const variacao = descreverVariacaoFaixa(anterior?.variacao_faixa)

  const participacao = resultado.participacao
  const largura =
    participacao === null || participacao === undefined || Number.isNaN(Number(participacao))
      ? 0
      : Math.min(100, Math.max(0, Number(participacao)))

  const participantes = resultado.participantes ?? VAZIO
  const inscritos = resultado.inscritos ?? VAZIO

  return (
    <div className="row g-3 mb-4">
      <div className="col-12 col-md-6 col-xl-4">
        <div className="card card-indicador card-indicador--amarelo h-100 shadow-sm">
          <div className="card-body">
            <div className="indicador-topo">
              <span className="indicador-rotulo">Conceito ENADE</span>
              {variacao && (
                <span className={`badge-variacao badge-variacao--${variacao.tipo}`}>
                  {variacao.texto}
                </span>
              )}
            </div>
            <div className="indicador-valor">
              {semConceito ? 'SC' : (faixaNumero ?? VAZIO)}
              {faixaNumero !== null && <Estrelas faixa={faixaNumero} />}
            </div>
            <div className="indicador-legenda">
              {semConceito ? 'Sem conceito publicado' : 'Faixa de 1 a 5'}
            </div>
            <div className="indicador-origem"><OrigemBadge origem={origem} /></div>
          </div>
        </div>
      </div>

      <div className="col-12 col-md-6 col-xl-4">
        <div className="card card-indicador card-indicador--azul h-100 shadow-sm">
          <div className="card-body">
            <div className="indicador-topo">
              <span className="indicador-rotulo">Conceito contínuo</span>
              <span className="badge-variacao badge-variacao--neutro">escala 0–5</span>
            </div>
            <div className="indicador-valor">
              {formatarDecimal(resultado.conceito_continuo, 2)}
              <span className="indicador-unidade">pontos</span>
            </div>
            <div className="indicador-legenda">Resultado da edição selecionada</div>
            <div className="indicador-origem"><OrigemBadge origem={origem} /></div>
          </div>
        </div>
      </div>

      <div className="col-12 col-md-6 col-xl-4">
        <div className="card card-indicador card-indicador--verde h-100 shadow-sm">
          <div className="card-body">
            <div className="indicador-topo">
              <span className="indicador-rotulo">Participação</span>
              <span className="badge-variacao badge-variacao--neutro">
                {participantes} de {inscritos}
              </span>
            </div>
            <div className="indicador-valor">{formatarPercentual(participacao)}</div>
            <div className="progress indicador-barra" style={{ height: '6px' }}>
              <div
                className="progress-bar"
                role="progressbar"
                aria-valuenow={largura}
                aria-valuemin={0}
                aria-valuemax={100}
                aria-label="Participação"
                style={{ width: `${largura}%` }}
              />
            </div>
            <div className="indicador-legenda">Participantes ÷ inscritos</div>
            <div className="indicador-origem"><OrigemBadge origem={origem} /></div>
          </div>
        </div>
      </div>
    </div>
  )
}
