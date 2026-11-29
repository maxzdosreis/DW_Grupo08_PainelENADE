import { rotuloOrigem } from '../formatacao.js'

export default function OrigemBadge({ origem }) {
  const rotulo = rotuloOrigem(origem)
  return <span className={`badge-origem badge-origem--${rotulo.tipo}`}>{rotulo.texto}</span>
}
