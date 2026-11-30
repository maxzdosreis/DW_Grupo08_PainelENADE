import { useEffect, useId, useRef } from 'react'

const FOCAVEIS =
  'a[href], button:not([disabled]), input:not([disabled]):not([type="hidden"]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])'

export default function ModalBase({ titulo, onFechar, bloqueado = false, rodape, tamanho, children }) {
  const idTitulo = useId()
  const caixa = useRef(null)
  const aoFechar = useRef(onFechar)
  const travado = useRef(bloqueado)

  useEffect(() => {
    aoFechar.current = onFechar
    travado.current = bloqueado
  })

  useEffect(() => {
    const elementoAnterior = document.activeElement
    const overflowAnterior = document.body.style.overflow
    document.body.style.overflow = 'hidden'

    const caixaAtual = caixa.current
    const candidatos = Array.from(caixaAtual.querySelectorAll(FOCAVEIS))
    const alvo = candidatos.find((el) => !el.closest('.modal-header')) ?? candidatos[0] ?? caixaAtual
    alvo.focus()

    function aoTeclar(evento) {
      if (evento.key === 'Escape') {
        if (!travado.current) {
          evento.preventDefault()
          aoFechar.current()
        }
        return
      }
      if (evento.key !== 'Tab') return

      const lista = Array.from(caixaAtual.querySelectorAll(FOCAVEIS))
      if (lista.length === 0) {
        evento.preventDefault()
        return
      }
      const primeiro = lista[0]
      const ultimo = lista[lista.length - 1]
      const ativo = document.activeElement
      if (!caixaAtual.contains(ativo)) {
        evento.preventDefault()
        primeiro.focus()
      } else if (evento.shiftKey && ativo === primeiro) {
        evento.preventDefault()
        ultimo.focus()
      } else if (!evento.shiftKey && ativo === ultimo) {
        evento.preventDefault()
        primeiro.focus()
      }
    }

    document.addEventListener('keydown', aoTeclar)
    return () => {
      document.removeEventListener('keydown', aoTeclar)
      document.body.style.overflow = overflowAnterior
      if (elementoAnterior && elementoAnterior.isConnected && elementoAnterior.focus) {
        elementoAnterior.focus()
      }
    }
  }, [])

  return (
    <>
      <div className="modal-backdrop show" />
      <div className="modal d-block modal-acao" role="dialog" aria-modal="true" aria-labelledby={idTitulo}>
        <div
          className={`modal-dialog modal-dialog-scrollable modal-dialog-centered${tamanho ? ` modal-${tamanho}` : ''}`}
        >
          <div className="modal-content" ref={caixa} tabIndex={-1}>
            <div className="modal-header">
              <h2 className="modal-title h5" id={idTitulo}>
                {titulo}
              </h2>
              <button
                type="button"
                className="btn-close"
                aria-label="Fechar"
                onClick={onFechar}
                disabled={bloqueado}
              />
            </div>
            <div className="modal-body">{children}</div>
            {rodape && <div className="modal-footer">{rodape}</div>}
          </div>
        </div>
      </div>
    </>
  )
}
