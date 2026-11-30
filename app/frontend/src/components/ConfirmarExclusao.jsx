import { useEffect, useRef, useState } from 'react'
import { excluirAcao } from '../api.js'
import ModalBase from './ModalBase.jsx'

const MSG_NAO_EXISTE = 'Esta ação não existe mais.'

export function TextoConfirmacao({ acao }) {
  return (
    <>
      <p>
        Deseja excluir a ação &lsquo;{acao.titulo}&rsquo;? Esta operação não pode ser desfeita.
      </p>
      {acao.anexo && (
        <p className="mb-0">
          O arquivo anexo ({acao.anexo.nome_original || acao.anexo.arquivo}) também será removido.
        </p>
      )}
    </>
  )
}

export default function ConfirmarExclusao({ acao, onFechar, onConcluir, onNaoExiste, onSessaoExpirada }) {
  const [enviando, setEnviando] = useState(false)
  const [erro, setErro] = useState('')
  const [naoExiste, setNaoExiste] = useState(false)
  const montado = useRef(true)

  useEffect(() => {
    montado.current = true
    return () => {
      montado.current = false
    }
  }, [])

  async function excluir() {
    if (enviando) return
    setErro('')
    setEnviando(true)
    const r = await excluirAcao(acao.id)
    if (!montado.current) return
    setEnviando(false)

    if (r.status === 401) {
      onSessaoExpirada()
      return
    }
    if (r.status === 404) {
      setNaoExiste(true)
      onNaoExiste()
      return
    }
    if (!r.ok) {
      setErro(r.dados.erro || 'Não foi possível excluir a ação.')
      return
    }
    onConcluir({ mensagem: r.dados.mensagem || 'Ação excluída com sucesso.', aviso: r.dados.aviso })
  }

  return (
    <ModalBase
      titulo="Excluir ação"
      onFechar={onFechar}
      bloqueado={enviando}
      rodape={
        naoExiste ? (
          <button type="button" className="btn btn-secondary" onClick={onFechar} data-foco-inicial>
            Fechar
          </button>
        ) : (
          <>
            {/* Cancelar vem primeiro: recebe o foco inicial (ação segura) */}
            <button type="button" className="btn btn-secondary" onClick={onFechar} disabled={enviando}>
              Cancelar
            </button>
            <button type="button" className="btn btn-danger" onClick={excluir} disabled={enviando}>
              {enviando ? 'Excluindo...' : 'Excluir'}
            </button>
          </>
        )
      }
    >
      {naoExiste ? (
        <div className="alert alert-warning mb-0" role="alert">
          {MSG_NAO_EXISTE}
        </div>
      ) : (
        <>
          {erro && (
            <div className="alert alert-danger" role="alert">
              {erro}
            </div>
          )}
          <TextoConfirmacao acao={acao} />
        </>
      )}
    </ModalBase>
  )
}
