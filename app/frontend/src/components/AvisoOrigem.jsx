import { rotuloOrigem } from '../formatacao.js'

export default function AvisoOrigem({ origem }) {
  const { tipo } = rotuloOrigem(origem)

  if (tipo === 'simulado') {
    return (
      <div className="alert alert-warning py-2 px-3 small mb-3 aviso-origem" role="status">
        Edição simulada: valores gerados para fins didáticos. Não representam resultado oficial do
        Inep.
      </div>
    )
  }

  if (tipo === 'oficial') {
    return (
      <div className="alert alert-success py-2 px-3 small mb-3 aviso-origem" role="status">
        Edição oficial: valores publicados pelo Inep.
      </div>
    )
  }

  return null
}
