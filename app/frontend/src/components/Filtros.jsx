import { rotuloEdicao } from '../formatacao.js'

export default function Filtros({
  ofertas,
  selecionado,
  aplicado,
  consultando,
  onMudarOferta,
  onMudarAno,
  onAplicar,
}) {
  const ofertaSelecionada = ofertas.find((o) => o.id === selecionado.ofertaId)
  const edicoes = ofertaSelecionada ? ofertaSelecionada.edicoes : []
  const semEdicoes = edicoes.length === 0

  function aoSubmeter(evento) {
    evento.preventDefault()
    onAplicar()
  }

  return (
    <form className="card card-filtros shadow-sm mb-4" onSubmit={aoSubmeter}>
      <div className="card-body">
        <div className="row g-3 align-items-end">
          <div className="col-12 col-md-6">
            <label htmlFor="filtro-oferta" className="form-label">Oferta de curso</label>
            <select
              id="filtro-oferta"
              className="form-select"
              value={selecionado.ofertaId ?? ''}
              onChange={(e) => onMudarOferta(Number(e.target.value))}
              disabled={consultando}
            >
              {ofertas.map((o) => (
                <option key={o.id} value={o.id}>{o.rotulo}</option>
              ))}
            </select>
          </div>

          <div className="col-12 col-sm-6 col-md-3">
            <label htmlFor="filtro-edicao" className="form-label">Edição do ENADE</label>
            <select
              id="filtro-edicao"
              className="form-select"
              value={semEdicoes ? '' : (selecionado.ano ?? '')}
              onChange={(e) => onMudarAno(Number(e.target.value))}
              disabled={consultando || semEdicoes}
            >
              {semEdicoes ? (
                <option value="">Sem edições disponíveis</option>
              ) : (
                edicoes.map((e) => (
                  <option key={e.ano} value={e.ano}>{rotuloEdicao(e)}</option>
                ))
              )}
            </select>
          </div>

          <div className="col-12 col-sm-6 col-md-3">
            <button type="submit" className="btn btn-primary w-100" disabled={consultando}>
              {consultando ? 'Consultando...' : 'Aplicar filtros'}
            </button>
          </div>
        </div>

        {aplicado && (
          <p className="small text-secondary mb-0 mt-3">
            Última consulta: {aplicado.ano ?? '—'} · {aplicado.rotulo}
          </p>
        )}
      </div>
    </form>
  )
}
