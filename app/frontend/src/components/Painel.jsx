import { useEffect, useRef, useState } from 'react'
import { ERRO_REDE, buscarHistorico, buscarResultado, listarOfertas, logout } from '../api.js'
import { textoRodape } from '../formatacao.js'
import Acoes from './Acoes.jsx'
import AvisoOrigem from './AvisoOrigem.jsx'
import CardsIndicadores from './CardsIndicadores.jsx'
import Desempenho from './Desempenho.jsx'
import EstadoSemDados from './EstadoSemDados.jsx'
import Filtros from './Filtros.jsx'
import Sintese from './Sintese.jsx'
import TabelaHistorico from './TabelaHistorico.jsx'

const MSG_OFERTA_REMOVIDA =
  'Esta oferta não está mais disponível. Escolha outra oferta nos filtros.'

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
    setDados(null)

    const semEdicoes = ano === null || ano === undefined
    const [resultado, historico] = await Promise.all([
      semEdicoes ? null : buscarResultado(ofertaId, ano),
      buscarHistorico(ofertaId),
    ])

    if (!montado.current || numero !== consultaAtual.current) return

    if ((resultado && resultado.status === 401) || historico.status === 401) {
      onSessaoExpirada()
      return
    }

    setConsultando(false)

    const falha = [resultado, historico].find((r) => r && !r.ok)
    if (falha) {
      setErro(falha.status === 404 ? MSG_OFERTA_REMOVIDA : falha.dados.erro || ERRO_REDE)
      setErroInicial(false)
      setTela('erro')
      return
    }

    const resultadoFinal = resultado
      ? resultado.dados
      : {
          ok: true,
          oferta: null,
          ano: null,
          resultado: null,
          anterior: null,
          mensagem: historico.dados.mensagem || 'Sem dados para esta oferta.',
        }

    const oferta = listaOfertas.find((o) => o.id === ofertaId)
    setAplicado({
      ofertaId,
      ano: semEdicoes ? null : ano,
      rotulo: oferta
        ? oferta.rotulo
        : (resultadoFinal.oferta?.rotulo ?? historico.dados.oferta?.rotulo ?? ''),
    })
    setDados({ resultado: resultadoFinal, historico: historico.dados })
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

    const lista = Array.isArray(r.dados.ofertas) ? r.dados.ofertas : []
    setOfertas(lista)
    setRecorte(r.dados.recorte)

    if (lista.length === 0) {
      setErro('Nenhuma oferta de curso disponível.')
      setErroInicial(true)
      setTela('vazio')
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
    } else if (r.status === 401) {
      onSessaoExpirada()
    } else {
      setErroSair(r.dados.erro || 'Não foi possível sair. Tente novamente.')
    }
  }

  const res = dados?.resultado.resultado
  const exibirDados = tela === 'pronto' && !consultando && dados
  const linhasHistorico = dados?.historico.historico
  const temHistorico = Array.isArray(linhasHistorico) && linhasHistorico.length > 0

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
          <div className="d-flex align-items-center gap-2 py-5 justify-content-center" role="status">
            <div className="spinner-border spinner-border-sm text-primary" aria-hidden="true" />
            <span>Carregando...</span>
          </div>
        )}

        {tela === 'vazio' && (
          <div className="alert alert-info" role="status">
            {erro}
          </div>
        )}

        {tela === 'erro' && !consultando && (
          <div
            className="alert alert-danger d-flex flex-wrap align-items-center justify-content-between gap-2"
            role="alert"
          >
            <span>{erro}</span>
            {erro !== MSG_OFERTA_REMOVIDA && (
              <button type="button" className="btn btn-sm btn-outline-danger" onClick={tentarNovamente}>
                Tentar novamente
              </button>
            )}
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

        {consultando && tela !== 'carregando' && (
          <div className="d-flex align-items-center gap-2 py-5 justify-content-center" role="status">
            <div className="spinner-border spinner-border-sm text-primary" aria-hidden="true" />
            <span>Carregando...</span>
          </div>
        )}

        {exibirDados && !res && (
          <EstadoSemDados
            rotuloOferta={aplicado?.rotulo ?? ''}
            ano={aplicado?.ano ?? null}
            mensagem={dados.resultado.mensagem}
          />
        )}

        {exibirDados && res && <AvisoOrigem origem={res.origem_dado} />}

        {exibirDados && res && (
          <CardsIndicadores
            resultado={res}
            anterior={dados.resultado.anterior}
            origem={res.origem_dado}
          />
        )}

        {exibirDados && res && (
          <div className="row g-3 mb-4">
            <div className="col-12 col-lg-6">
              <Desempenho resultado={res} ano={aplicado?.ano} />
            </div>
            <div className="col-12 col-lg-6">
              <Sintese resultado={res} />
            </div>
          </div>
        )}

        {exibirDados && (temHistorico || res) && (
          <TabelaHistorico
            historico={dados.historico.historico}
            serieLimitada={dados.historico.serie_limitada}
            mensagem={dados.historico.mensagem}
            anoSelecionado={aplicado?.ano}
            resumo={dados.historico.resumo}
          />
        )}

        {exibirDados && aplicado && (
          <Acoes
            ofertaId={aplicado.ofertaId}
            rotuloOferta={aplicado.rotulo}
            onSessaoExpirada={onSessaoExpirada}
          />
        )}

        {tela !== 'carregando' && ofertas.length > 0 && (
          <footer className="rodape-painel">{textoRodape(dados?.historico?.resumo)}</footer>
        )}
      </main>
    </div>
  )
}
