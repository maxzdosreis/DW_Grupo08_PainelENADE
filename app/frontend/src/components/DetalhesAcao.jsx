import { useEffect, useRef, useState } from 'react'
import { verAcao } from '../api.js'
import { classeSituacao, formatarData } from '../formatacao.js'
import LinkAnexo from './LinkAnexo.jsx'
import ModalBase from './ModalBase.jsx'

const MSG_NAO_EXISTE = 'Esta ação não existe mais.'

function formatarCriadoEm(valor) {
  const texto = String(valor ?? '')
  const data = formatarData(texto)
  const hora = /^\d{4}-\d{2}-\d{2}[ T](\d{2}:\d{2})/.exec(texto)
  return hora ? `${data} ${hora[1]}` : data
}

export function ConteudoDetalhes({ acao }) {
  return (
    <dl className="detalhes-acao mb-0">
      <dt>Título</dt>
      <dd>{acao.titulo}</dd>

      <dt>Descrição</dt>
      <dd className="texto-com-quebras">{acao.descricao}</dd>

      <dt>Situação</dt>
      <dd>
        <span className={classeSituacao(acao.situacao)}>{acao.situacao}</span>
      </dd>

      <dt>Responsável</dt>
      <dd>{acao.responsavel}</dd>

      <dt>Prazo</dt>
      <dd>{formatarData(acao.prazo)}</dd>

      <dt>Criada em</dt>
      <dd>{formatarCriadoEm(acao.criado_em)}</dd>

      <dt>Anexo</dt>
      <dd>
        <LinkAnexo anexo={acao.anexo} />
      </dd>
    </dl>
  )
}

export default function DetalhesAcao({ id, onFechar, onNaoExiste, onSessaoExpirada }) {
  const [acao, setAcao] = useState(null)
  const [erro, setErro] = useState('')
  const montado = useRef(true)

  useEffect(() => {
    montado.current = true
    verAcao(id).then((r) => {
      if (!montado.current) return
      if (r.status === 401) {
        onSessaoExpirada()
        return
      }
      if (r.status === 404) {
        setErro(MSG_NAO_EXISTE)
        onNaoExiste()
        return
      }
      if (!r.ok) {
        setErro(r.dados.erro || 'Não foi possível carregar a ação.')
        return
      }
      setAcao(r.dados.acao)
    })
    return () => {
      montado.current = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [id])

  return (
    <ModalBase
      titulo="Detalhes da ação"
      onFechar={onFechar}
      rodape={
        <button type="button" className="btn btn-secondary" onClick={onFechar}>
          Fechar
        </button>
      }
    >
      {erro && (
        <div className="alert alert-danger mb-0" role="alert">
          {erro}
        </div>
      )}
      {!erro && !acao && (
        <div className="d-flex align-items-center gap-2 py-3 justify-content-center">
          <div className="spinner-border spinner-border-sm text-primary" role="status" aria-hidden="true" />
          <span>Carregando...</span>
        </div>
      )}
      {acao && <ConteudoDetalhes acao={acao} />}
    </ModalBase>
  )
}
