import { descreverDiferenca, formatarDecimal, rotuloOrigem } from '../formatacao.js'

function larguraDaNota(valor) {
  if (valor === null || valor === undefined || Number.isNaN(Number(valor))) return 0
  return Math.min(100, Math.max(0, Number(valor)))
}

function LinhaNota({ nome, valor, variante }) {
  const largura = larguraDaNota(valor)
  const semNota = formatarDecimal(valor, 1) === '—'

  return (
    <div className="linha-desempenho">
      <div className="d-flex justify-content-between align-items-baseline mb-1">
        <span className="fw-semibold">{nome}</span>
        <span className="valor-desempenho">{formatarDecimal(valor, 1)}</span>
      </div>
      <div className="progress barra-desempenho">
        <div
          className={`progress-bar barra-desempenho--${variante}`}
          role="progressbar"
          aria-valuenow={semNota ? undefined : largura}
          aria-valuetext={semNota ? 'Nota indisponível' : undefined}
          aria-valuemin={0}
          aria-valuemax={100}
          aria-label={nome}
          style={{ width: `${largura}%` }}
        />
      </div>
    </div>
  )
}

export default function Desempenho({ resultado, ano }) {
  if (!resultado) return null

  const origem = rotuloOrigem(resultado.origem_dado)
  const leitura = descreverDiferenca(resultado.diferenca_fg_ce)

  return (
    <section
      className="card shadow-sm card-desempenho h-100"
      aria-label={ano ? `Desempenho da edição ${ano}` : 'Desempenho'}
    >
      <div className="card-body">
        <div className="d-flex justify-content-between align-items-start gap-2 flex-wrap mb-3">
          <div>
            <h2 className="h6 mb-0">Desempenho</h2>
            <p className="small text-secondary mb-0">
              Notas brutas por componente (escala de 0 a 100)
            </p>
          </div>
          <span className={`badge-origem badge-origem--${origem.tipo}`}>{origem.texto}</span>
        </div>

        <LinhaNota nome="Formação Geral" valor={resultado.nota_formacao_geral} variante="fg" />
        <LinhaNota
          nome="Componente Específico"
          valor={resultado.nota_componente_especifico}
          variante="ce"
        />

        {leitura && (
          <div className="leitura-grupo">
            <div className="leitura-grupo-titulo">Leitura do grupo</div>
            <p className="mb-0">{leitura}</p>
          </div>
        )}
      </div>
    </section>
  )
}
