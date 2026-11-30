const TITULO = 'Não há dados para esta oferta e edição'

export default function EstadoSemDados({ rotuloOferta, ano, mensagem }) {
  const texto = typeof mensagem === 'string' ? mensagem.trim() : ''
  const mostrarMensagem = texto !== '' && texto.replace(/\.$/, '') !== TITULO

  const selecao =
    ano === null || ano === undefined
      ? `${rotuloOferta} · nenhuma edição disponível`
      : `${rotuloOferta} · edição ${ano}`

  return (
    <section className="card shadow-sm card-sem-dados text-center" role="status">
      <div className="card-body">
        <span className="icone-sem-dados" aria-hidden="true">∅</span>
        <h2 className="h6 mb-1">{TITULO}</h2>
        <p className="sem-dados-selecao mb-1">{selecao}</p>
        {mostrarMensagem && <p className="sem-dados-mensagem small mb-1">{texto}</p>}
        <p className="sem-dados-dica small mb-0">
          Escolha outra oferta ou edição nos filtros acima.
        </p>
      </div>
    </section>
  )
}
