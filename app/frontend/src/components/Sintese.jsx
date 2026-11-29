const TEXTO_VAZIO = 'Não informado para esta edição.'

function BlocoSintese({ rotulo, texto, variante, icone }) {
  const preenchido = typeof texto === 'string' && texto.trim() !== ''

  return (
    <section className={`bloco-sintese bloco-sintese--${variante}`} aria-label={rotulo}>
      <span className="icone-sintese" aria-hidden="true">
        {icone}
      </span>
      <div className="bloco-sintese-conteudo">
        <strong className="d-block">{rotulo}</strong>
        {preenchido ? (
          <span>{texto}</span>
        ) : (
          <span className="sintese-vazio">{TEXTO_VAZIO}</span>
        )}
      </div>
    </section>
  )
}

export default function Sintese({ resultado }) {
  if (!resultado) return null

  return (
    <section className="card shadow-sm card-sintese h-100" aria-label="Síntese dos indicadores">
      <div className="card-body">
        <div className="mb-3">
          <h2 className="h6 mb-0">Síntese dos indicadores</h2>
          <p className="small text-secondary mb-0">Observações sugeridas a partir dos indicadores</p>
        </div>

        <BlocoSintese
          rotulo="Ponto forte"
          texto={resultado.ponto_forte}
          variante="forte"
          icone="✓"
        />
        <BlocoSintese
          rotulo="Ponto de atenção"
          texto={resultado.ponto_atencao}
          variante="atencao"
          icone="!"
        />

        <p className="sintese-rodape mb-0">
          As observações são interpretações curtas do grupo a partir dos indicadores e devem ser
          coerentes com os registros armazenados no banco.
        </p>
      </div>
    </section>
  )
}
