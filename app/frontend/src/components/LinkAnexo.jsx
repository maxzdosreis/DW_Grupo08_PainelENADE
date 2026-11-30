import { urlAnexo } from '../api.js'

export default function LinkAnexo({ anexo }) {
  if (!anexo) return <span>—</span>

  const nome = anexo.nome_original || anexo.arquivo || 'arquivo'

  if (!anexo.existe || !anexo.url) {
    return (
      <span className="text-secondary anexo-nome">
        {nome} <small>(arquivo não encontrado)</small>
      </span>
    )
  }

  return (
    <a href={urlAnexo(anexo.url)} target="_blank" rel="noopener noreferrer" className="anexo-nome">
      {nome}
    </a>
  )
}
