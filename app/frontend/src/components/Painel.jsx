import { useEffect, useRef, useState } from 'react'
import { buscarHistorico, buscarResultado, listarOfertas, logout } from '../api.js'
import CardsIndicadores from './CardsIndicadores.jsx'
import Desempenho from './Desempenho.jsx'
import Filtros from './Filtros.jsx'
import Sintese from './Sintese.jsx'
import TabelaHistorico from './TabelaHistorico.jsx'

const ERRO_REDE = 'Não foi possível conectar ao servidor.'

function anoMaisRecente(oferta) {
  if (!oferta || oferta.edicoes.length === 0) return null
  return Math.max(...oferta.edicoes.map((e) => e.ano))
}

export default function Painel({ usuario, onSair, onSessaoExpirada }) {
  const [tela, setTela] = useState('carregando')
  const [erro, setErro] = useState('')
  const [erroInicial, setErroInicial] = useState(true)

  const [ofertas, setOfertas] = useState([])
  const [recorte, setRecorte] = useState(null)

  const [selecionado, setSelecionado] = useState({ ofertaId: null, ano: null })
  const [aplicado, setAplicado] = useState(null)
  const [dados, setDados] = useState(null)
  const [consultando, setConsultando] = useState(false)

  const [saindo, setSaindo] = useState(false)
  const [erroSair, setErroSair] = useState('')

  const consultaAtual = useRef(0)
  const montado = useRef(true)

  useEffect(() => {
    montado.current = true
    return () => {
      montado.current = false
    }
  }, [])

  async function consultar(listaOfertas, ofertaId, ano) {
    const numero = ++consultaAtual.current
    setConsultando(true)
    setErro('')

    const [resultado, historico] = await Promise.all([
      buscarResultado(ofertaId, ano),
      buscarHistorico(ofertaId),
    ])

    if (!montado.current || numero !== consultaAtual.current) return

    if (resultado.status === 401 || historico.status === 401) {
      onSessaoExpirada()
      return
    }

    setConsultando(false)

    if (!resultado.ok || !historico.ok) {
      const falha = !resultado.ok ? resultado : historico
      setErro(falha.dados.erro || ERRO_REDE)
      setErroInicial(false)
      setTela('erro')
      return
    }

    const oferta = listaOfertas.find((o) => o.id === ofertaId)
    setAplicado({
      ofertaId,
      ano,
      rotulo: oferta ? oferta.rotulo : resultado.dados.oferta.rotulo,
    })
    setDados({ resultado: resultado.dados, historico: historico.dados })
    setTela('pronto')
  }

  async function carregarInicial() {
    setTela('carregando')
    setErro('')
    const r = await listarOfertas()
    if (!montado.current) return

    if (r.status === 401) {
      onSessaoExpirada()
      return
    }
    if (!r.ok) {
      setErro(r.dados.erro || ERRO_REDE)
      setErroInicial(true)
      setTela('erro')
      return
    }

    const lista = r.dados.ofertas
    setOfertas(lista)
    setRecorte(r.dados.recorte)

    if (lista.length === 0) {
      setErro('Nenhuma oferta de curso disponível.')
      setErroInicial(true)
      setTela('erro')
      return
    }

    const primeira = lista[0]
    const ano = anoMaisRecente(primeira)
    setSelecionado({ ofertaId: primeira.id, ano })
    await consultar(lista, primeira.id, ano)
  }

  useEffect(() => {
    carregarInicial()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  function mudarOferta(ofertaId) {
    const oferta = ofertas.find((o) => o.id === ofertaId)
    setSelecionado({ ofertaId, ano: anoMaisRecente(oferta) })
  }

  function mudarAno(ano) {
    setSelecionado((s) => ({ ...s, ano }))
  }

  function aplicarFiltros() {
    consultar(ofertas, selecionado.ofertaId, selecionado.ano)
  }

  function tentarNovamente() {
    if (erroInicial) {
      carregarInicial()
    } else {
      aplicarFiltros()
    }
  }

  async function sair() {
    setErroSair('')
    setSaindo(true)
    const r = await logout()
    setSaindo(false)
    if (r.ok) {
      onSair()
    } else {
      setErroSair(r.dados.erro || 'Não foi possível sair. Tente novamente.')
    }
  }

  const res = dados?.resultado.resultado

  return (
    <div className="pagina-painel">
      <header className="barra-topo">
        <div>
          <h1 className="h5 mb-0 fw-semibold">Painel ENADE</h1>
          <p className="small mb-0 subtitulo-topo">
            Acompanhamento do desempenho por oferta de curso e edição
          </p>
        </div>
        <div className="d-flex align-items-center gap-3">
          <span>{usuario?.nome}</span>
          <button
            type="button"
            className="btn btn-sm btn-outline-light"
            onClick={sair}
            disabled={saindo}
          >
            {saindo ? 'Saindo...' : 'Sair'}
          </button>
        </div>
      </header>

      <main className="container py-4">
        {erroSair && (
          <div className="alert alert-danger" role="alert">
            {erroSair}
          </div>
        )}

        {recorte && <p className="small text-secondary mb-3">Recorte {recorte}</p>}

        {tela === 'carregando' && (
          <div className="d-flex align-items-center gap-2 py-5 justify-content-center">
            <div className="spinner-border spinner-border-sm text-primary" role="status" aria-hidden="true" />
            <span>Carregando...</span>
          </div>
        )}

        {tela === 'erro' && (
          <div
            className="alert alert-danger d-flex flex-wrap align-items-center justify-content-between gap-2"
            role="alert"
          >
            <span>{erro}</span>
            <button type="button" className="btn btn-sm btn-outline-danger" onClick={tentarNovamente}>
              Tentar novamente
            </button>
          </div>
        )}

        {tela !== 'carregando' && ofertas.length > 0 && (
          <Filtros
            ofertas={ofertas}
            selecionado={selecionado}
            aplicado={aplicado}
            consultando={consultando}
            onMudarOferta={mudarOferta}
            onMudarAno={mudarAno}
            onAplicar={aplicarFiltros}
          />
        )}

        {tela === 'pronto' && res && (
          <CardsIndicadores resultado={res} anterior={dados.resultado.anterior} />
        )}

        {tela === 'pronto' && res && (
          <div className="row g-3 mb-4">
            <div className="col-12 col-lg-6">
              <Desempenho resultado={res} ano={aplicado?.ano} />
            </div>
            <div className="col-12 col-lg-6">
              <Sintese resultado={res} />
            </div>
          </div>
        )}

        {tela === 'pronto' && dados && (
          <TabelaHistorico
            historico={dados.historico.historico}
            serieLimitada={dados.historico.serie_limitada}
            mensagem={dados.historico.mensagem}
            anoSelecionado={aplicado?.ano}
          />
        )}

        {tela === 'pronto' && dados && (
          <section className="card shadow-sm mt-4" aria-live="polite">
            <div className="card-body">
              <h2 className="h6 text-uppercase text-secondary">Dados carregados (temporário)</h2>
              <dl className="row mb-0">
                <dt className="col-sm-4">Oferta</dt>
                <dd className="col-sm-8">{dados.resultado.oferta.rotulo}</dd>

                <dt className="col-sm-4">Edição</dt>
                <dd className={`col-sm-8${dados.resultado.mensagem ? '' : ' mb-0'}`}>
                  {aplicado?.ano ?? '—'}
                </dd>

                {dados.resultado.mensagem && (
                  <>
                    <dt className="col-sm-4">Mensagem da API</dt>
                    <dd className="col-sm-8 mb-0">{dados.resultado.mensagem}</dd>
                  </>
                )}
              </dl>
            </div>
          </section>
        )}
      </main>
    </div>
  )
}
