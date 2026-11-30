import { useEffect } from 'react'

export const TEMPO_SUCESSO_MS = 8000

export default function AlertaSucesso({ texto, onFechar, tempo = TEMPO_SUCESSO_MS, className = 'mb-3', variante = 'success' }) {
  useEffect(() => {
    if (!texto) return undefined
    const t = setTimeout(onFechar, tempo)
    return () => clearTimeout(t)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [texto, tempo])

  if (!texto) return null

  return (
    <div className={`alert alert-${variante} alert-dismissible ${className}`} role="status">
      {texto}
      <button type="button" className="btn-close" aria-label="Fechar" onClick={onFechar} />
    </div>
  )
}
