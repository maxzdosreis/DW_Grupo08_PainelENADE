import { useEffect, useRef, useState } from 'react'
import { ERRO_REDE, listarAcoes } from '../api.js'
import { classeSituacao, formatarData } from '../formatacao.js'
import AlertaSucesso from './AlertaSucesso.jsx'
import ConfirmarExclusao from './ConfirmarExclusao.jsx'
import DetalhesAcao from './DetalhesAcao.jsx'
import FormularioAcao from './FormularioAcao.jsx'
import LinkAnexo from './LinkAnexo.jsx'

const MSG_OFERTA_REMOVIDA =
  'Esta oferta não está mais disponível. Escolha outra oferta nos filtros.'

export function TabelaAcoes({ acoes, onVer, onEditar, onExcluir }) {
  return (
    <div className="table-responsive">
      <table className="table table-sm table-hover align-middle mb-0 tabela-acoes">
        <caption className="visually-hidden">
          Ações de acompanhamento da oferta, ordenadas por prazo.
        </caption>
        <thead>
          <tr>
            <th scope="col">Ação</th>
            <th scope="col">Responsável</th>
            <th scope="col">Prazo</th>
            <th scope="col">Situação</th>
            <th scope="col">Anexo</th>
            <th scope="col">Opções</th>
          </tr>
        </thead>
        <tbody>
          {acoes.map((a) => (
            <tr key={a.id}>
              <th scope="row" className="acao-titulo">
                {a.titulo}
              </th>
              <td className="acao-responsavel">{a.responsavel}</td>
              <td className="text-nowrap">{formatarData(a.prazo)}</td>
              <td>
                <span className={classeSituacao(a.situacao)}>{a.situacao}</span>
              </td>
              <td className="acao-anexo">
                <LinkAnexo anexo={a.anexo} />
              </td>
              <td>
                <div className="botoes-opcoes">
                  <button
                    type="button"
                    className="btn btn-sm btn-outline-primary"
                    aria-label={`Ver a ação ${a.titulo}`}
                    onClick={() => onVer(a)}
                  >
                    Ver
                  </button>
                  <button
                    type="button"
                    className="btn btn-sm btn-outline-secondary"
                    aria-label={`Editar a ação ${a.titulo}`}
                    onClick={() => onEditar(a)}
                  >
                    Editar
                  </button>
                  <button
                    type="button"
                    className="btn btn-sm btn-outline-danger"
                    aria-label={`Excluir a ação ${a.titulo}`}
                    onClick={() => onExcluir(a)}
                  >
                    Excluir
                  </button>
                </div>
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}

export default function Acoes({ ofertaId, rotuloOferta, onSessaoExpirada }) {
  const [tela, setTela] = useState('carregando') // carregando | erro | pronto
  const [acoes, setAcoes] = useState([])
  const [erro, setErro] = useState('')
  const [retorno, setRetorno] = useState(null)
  const [modal, setModal] = useState(null)

  const consultaAtual = useRef(0)
  const montado = useRef(true)

  useEffect(() => {
    montado.current = true
    return () => {
      montado.current = false
    }
  }, [])

  async function carregar() {
    const numero = ++consultaAtual.current
    const r = await listarAcoes(ofertaId)
    if (!montado.current || numero !== consultaAtual.current) return

    if (r.status === 401) {
      onSessaoExpirada()
      return
    }
    if (!r.ok) {
      setErro(r.status === 404 ? MSG_OFERTA_REMOVIDA : r.dados.erro || ERRO_REDE)
      setTela('erro')
      return
    }
    setAcoes(Array.isArray(r.dados.acoes) ? r.dados.acoes : [])
    setTela('pronto')
  }

  useEffect(() => {
    setTela('carregando')
    setAcoes([])
    setErro('')
    setRetorno(null)
    setModal(null)
    carregar()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ofertaId])

  function tentarNovamente() {
    setTela('carregando')
    carregar()
  }

  function abrir(novoModal) {
    setRetorno(null)
    setModal(novoModal)
  }

  function fechar() {
    setModal(null)
  }

  function aoConcluir({ mensagem, aviso }) {
    setModal(null)
    setRetorno({ mensagem, aviso: aviso || '' })
    carregar()
  }

  return (
    <section className="card shadow-sm mt-4 card-acoes" aria-labelledby="titulo-acoes">
      <div className="card-body">
        <div className="d-flex flex-wrap align-items-start justify-content-between gap-2 mb-3">
          <div>
            <h2 className="h6 mb-0" id="titulo-acoes">
              Ações de acompanhamento
            </h2>
            <p className="small text-secondary mb-0 acoes-oferta">
              Vinculadas à oferta: {rotuloOferta}
            </p>
          </div>
          {tela === 'pronto' && acoes.length > 0 && (
            <button type="button" className="btn btn-primary btn-sm" onClick={() => abrir({ tipo: 'novo' })}>
              + Nova ação
            </button>
          )}
        </div>

        {retorno && <AlertaSucesso texto={retorno.mensagem} onFechar={() => setRetorno(null)} />}
        {retorno && retorno.aviso && (
          <AlertaSucesso texto={retorno.aviso} onFechar={() => setRetorno(null)} variante="warning" />
        )}

        {tela === 'carregando' && (
          <div className="d-flex align-items-center gap-2 py-4 justify-content-center" role="status">
            <div className="spinner-border spinner-border-sm text-primary" aria-hidden="true" />
            <span>Carregando ações...</span>
          </div>
        )}

        {tela === 'erro' && (
          <div
            className="alert alert-danger d-flex flex-wrap align-items-center justify-content-between gap-2 mb-0"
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

        {tela === 'pronto' && acoes.length === 0 && (
          <div className="text-center py-4 acoes-vazio" role="status">
            <p className="text-secondary mb-3">Nenhuma ação cadastrada para esta oferta.</p>
            <button type="button" className="btn btn-primary btn-sm" onClick={() => abrir({ tipo: 'novo' })}>
              + Nova ação
            </button>
          </div>
        )}

        {tela === 'pronto' && acoes.length > 0 && (
          <TabelaAcoes
            acoes={acoes}
            onVer={(a) => abrir({ tipo: 'ver', acao: a })}
            onEditar={(a) => abrir({ tipo: 'editar', acao: a })}
            onExcluir={(a) => abrir({ tipo: 'excluir', acao: a })}
          />
        )}
      </div>

      {modal && (modal.tipo === 'novo' || modal.tipo === 'editar') && (
        <FormularioAcao
          ofertaId={ofertaId}
          acaoId={modal.tipo === 'editar' ? modal.acao.id : undefined}
          onFechar={fechar}
          onConcluir={aoConcluir}
          onNaoExiste={carregar}
          onSessaoExpirada={onSessaoExpirada}
        />
      )}

      {modal && modal.tipo === 'excluir' && (
        <ConfirmarExclusao
          acao={modal.acao}
          onFechar={fechar}
          onConcluir={aoConcluir}
          onNaoExiste={carregar}
          onSessaoExpirada={onSessaoExpirada}
        />
      )}

      {modal && modal.tipo === 'ver' && (
        <DetalhesAcao
          id={modal.acao.id}
          onFechar={fechar}
          onNaoExiste={carregar}
          onSessaoExpirada={onSessaoExpirada}
        />
      )}
    </section>
  )
}
