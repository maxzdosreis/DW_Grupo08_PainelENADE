import { useEffect, useId, useRef, useState } from 'react'
import { ERRO_REDE, criarAcao, editarAcao, verAcao } from '../api.js'
import LinkAnexo from './LinkAnexo.jsx'
import ModalBase from './ModalBase.jsx'

export const SITUACOES = ['Planejada', 'Em andamento', 'Concluída']

const EXTENSOES = ['pdf', 'png', 'jpg', 'jpeg']
const TAMANHO_MAXIMO = 2 * 1024 * 1024 // 2 MB

const MSG = {
  titulo: 'Informe o título da ação.',
  tituloLongo: 'O título deve ter no máximo 150 caracteres.',
  descricao: 'Informe a descrição da ação.',
  descricaoLonga: 'A descrição deve ter no máximo 2000 caracteres.',
  responsavel: 'Informe o responsável pela ação.',
  responsavelLongo: 'O responsável deve ter no máximo 100 caracteres.',
  situacao: 'Informe a situação da ação.',
  situacaoInvalida: 'Situação inválida. Use Planejada, Em andamento ou Concluída.',
  prazo: 'Informe o prazo da ação.',
  prazoInvalido: 'Informe uma data válida.',
  prazoFaixa: 'Informe um prazo entre 2000 e 2100.',
  anexoTipo: 'O anexo deve ser um arquivo PDF, PNG, JPG ou JPEG.',
  anexoTamanho: 'O anexo deve ter no máximo 2 MB.',
  anexoVazio: 'O anexo enviado está vazio.',
  anexoEscolher: 'Escolha o arquivo que substituirá o atual.',
}

const MSG_CORRIJA = 'Corrija os campos indicados.'

const ORDEM_CAMPOS = ['titulo', 'descricao', 'situacao', 'responsavel', 'prazo', 'remover_anexo', 'anexo']

function contar(texto) {
  return Array.from(texto).length
}

export function validarFormulario(valores, arquivo, exigirArquivo = false) {
  const erros = {}

  const titulo = valores.titulo.trim()
  if (titulo === '') erros.titulo = MSG.titulo
  else if (contar(titulo) > 150) erros.titulo = MSG.tituloLongo

  const descricao = valores.descricao.trim()
  if (descricao === '') erros.descricao = MSG.descricao
  else if (contar(descricao) > 2000) erros.descricao = MSG.descricaoLonga

  const responsavel = valores.responsavel.trim()
  if (responsavel === '') erros.responsavel = MSG.responsavel
  else if (contar(responsavel) > 100) erros.responsavel = MSG.responsavelLongo

  if (!SITUACOES.includes(valores.situacao)) {
    erros.situacao = valores.situacao ? MSG.situacaoInvalida : MSG.situacao
  }

  const prazo = valores.prazo.trim()
  const partes = /^(\d{4})-(\d{2})-(\d{2})$/.exec(prazo)
  if (prazo === '') {
    erros.prazo = MSG.prazo
  } else if (!partes) {
    erros.prazo = MSG.prazoInvalido
  } else if (Number(partes[1]) < 2000 || Number(partes[1]) > 2100) {
    erros.prazo = MSG.prazoFaixa
  }

  if (arquivo) {
    const ponto = arquivo.name.lastIndexOf('.')
    const extensao = ponto >= 0 ? arquivo.name.slice(ponto + 1).toLowerCase() : ''
    if (!EXTENSOES.includes(extensao)) erros.anexo = MSG.anexoTipo
    else if (arquivo.size === 0) erros.anexo = MSG.anexoVazio
    else if (arquivo.size > TAMANHO_MAXIMO) erros.anexo = MSG.anexoTamanho
  } else if (exigirArquivo) {
    erros.anexo = MSG.anexoEscolher
  }

  return erros
}

const COMPLEMENTO_ANEXO = {
  substituido: 'Anexo substituído.',
  removido: 'Anexo removido.',
  adicionado: 'Anexo adicionado.',
}

const VALORES_INICIAIS = { titulo: '', descricao: '', situacao: 'Planejada', responsavel: '', prazo: '' }

export default function FormularioAcao({
  ofertaId,
  acaoId,
  onFechar,
  onConcluir,
  onNaoExiste,
  onSessaoExpirada,
}) {
  const edicao = acaoId !== undefined && acaoId !== null
  const base = useId()
  const idForm = `${base}-form`
  const idCampo = (nome) => `${base}-${nome}`

  const [carregando, setCarregando] = useState(edicao)
  const [erroCarga, setErroCarga] = useState('')
  const [valores, setValores] = useState(VALORES_INICIAIS)
  const [anexoAtual, setAnexoAtual] = useState(null)
  const [modoAnexo, setModoAnexo] = useState('manter')
  const [arquivo, setArquivo] = useState(null)
  const [erros, setErros] = useState({})
  const [erroGeral, setErroGeral] = useState('')
  const [enviando, setEnviando] = useState(false)
  const [pedidoFoco, setPedidoFoco] = useState(0)

  const montado = useRef(true)

  useEffect(() => {
    montado.current = true
    return () => {
      montado.current = false
    }
  }, [])

  useEffect(() => {
    if (!edicao) return
    verAcao(acaoId).then((r) => {
      if (!montado.current) return
      if (r.status === 401) {
        onSessaoExpirada()
        return
      }
      if (r.status === 404) {
        setErroCarga('Esta ação não existe mais.')
        onNaoExiste()
        return
      }
      if (!r.ok) {
        setErroCarga(r.dados.erro || ERRO_REDE)
        return
      }
      const a = r.dados.acao
      setValores({
        titulo: a.titulo,
        descricao: a.descricao,
        situacao: a.situacao,
        responsavel: a.responsavel,
        prazo: a.prazo,
      })
      setAnexoAtual(a.anexo)
      setCarregando(false)
    })
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [acaoId])

  useEffect(() => {
    if (pedidoFoco === 0) return
    const primeiro = ORDEM_CAMPOS.find((c) => erros[c])
    if (!primeiro) return
    const destino = primeiro === 'remover_anexo' ? 'modo-manter' : primeiro
    document.getElementById(idCampo(destino))?.focus()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [pedidoFoco])

  useEffect(() => {
    if (edicao && !carregando) document.getElementById(idCampo('titulo'))?.focus()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [carregando])

  function mudar(campo, valor) {
    setValores((v) => ({ ...v, [campo]: valor }))
    if (erros[campo]) setErros((e) => ({ ...e, [campo]: undefined }))
    setErroGeral('')
  }

  function mudarModo(modo) {
    setModoAnexo(modo)
    if (modo !== 'substituir') setArquivo(null)
    setErros((e) => ({ ...e, anexo: undefined, remover_anexo: undefined }))
  }

  const temAnexoAtual = edicao && anexoAtual !== null
  const mostrarArquivo = !temAnexoAtual || modoAnexo === 'substituir'

  async function enviar(evento) {
    evento.preventDefault()
    if (enviando) return
    setErroGeral('')

    const arquivoEnvio = mostrarArquivo ? arquivo : null
    const exigirArquivo = temAnexoAtual && modoAnexo === 'substituir'
    const errosCliente = validarFormulario(valores, arquivoEnvio, exigirArquivo)
    if (Object.keys(errosCliente).length > 0) {
      setErros(errosCliente)
      setErroGeral(MSG_CORRIJA)
      setPedidoFoco((n) => n + 1)
      return
    }
    setErros({})

    const dados = new FormData()
    if (!edicao) dados.append('oferta_id', String(ofertaId))
    dados.append('titulo', valores.titulo.trim())
    dados.append('descricao', valores.descricao.trim())
    dados.append('situacao', valores.situacao)
    dados.append('responsavel', valores.responsavel.trim())
    dados.append('prazo', valores.prazo.trim())
    if (arquivoEnvio) dados.append('anexo', arquivoEnvio)
    if (temAnexoAtual && modoAnexo === 'remover') dados.append('remover_anexo', '1')

    setEnviando(true)
    const r = edicao ? await editarAcao(acaoId, dados) : await criarAcao(dados)
    if (!montado.current) return
    setEnviando(false)

    if (r.status === 401) {
      onSessaoExpirada()
      return
    }

    if (r.ok) {
      const complemento = COMPLEMENTO_ANEXO[r.dados.anexo_resultado]
      const mensagem = [r.dados.mensagem || 'Ação salva com sucesso.', complemento].filter(Boolean).join(' ')
      onConcluir({ mensagem, aviso: r.dados.aviso })
      return
    }

    if (edicao && r.status === 404) {
      setErroGeral('Esta ação não existe mais.')
      onNaoExiste()
      return
    }

    const campos = r.dados.campos && typeof r.dados.campos === 'object' ? r.dados.campos : {}
    const noFormulario = {}
    const restantes = []
    for (const [nome, texto] of Object.entries(campos)) {
      if (nome === 'anexo' && !mostrarArquivo) restantes.push(String(texto))
      else if (ORDEM_CAMPOS.includes(nome)) noFormulario[nome] = String(texto)
      else restantes.push(String(texto))
    }
    setErros(noFormulario)
    setErroGeral([r.dados.erro || ERRO_REDE, ...restantes].join(' '))
    if (Object.keys(noFormulario).length > 0) setPedidoFoco((n) => n + 1)
  }

  function propsCampo(nome) {
    return {
      id: idCampo(nome),
      className: erros[nome] ? 'is-invalid' : '',
      'aria-invalid': erros[nome] ? 'true' : undefined,
      'aria-describedby': erros[nome] ? `${idCampo(nome)}-erro` : undefined,
    }
  }

  function erroDe(nome) {
    return erros[nome] ? (
      <div className="invalid-feedback d-block" id={`${idCampo(nome)}-erro`}>
        {erros[nome]}
      </div>
    ) : null
  }

  const titulo = edicao ? 'Editar ação' : 'Nova ação'
  const bloqueado = carregando || !!erroCarga

  return (
    <ModalBase
      titulo={titulo}
      onFechar={onFechar}
      bloqueado={enviando}
      tamanho="lg"
      rodape={
        <>
          <button type="button" className="btn btn-secondary" onClick={onFechar} disabled={enviando}>
            Cancelar
          </button>
          {!erroCarga && (
            <button type="submit" form={idForm} className="btn btn-primary" disabled={enviando || bloqueado}>
              {enviando ? 'Salvando...' : 'Salvar'}
            </button>
          )}
        </>
      }
    >
      {erroCarga && (
        <div className="alert alert-danger mb-0" role="alert">
          {erroCarga}
        </div>
      )}

      {carregando && !erroCarga && (
        <div className="d-flex align-items-center gap-2 py-3 justify-content-center" role="status">
          <div className="spinner-border spinner-border-sm text-primary" aria-hidden="true" />
          <span>Carregando...</span>
        </div>
      )}

      {!bloqueado && (
        <form id={idForm} onSubmit={enviar} noValidate>
          {erroGeral && (
            <div className="alert alert-danger" role="alert">
              {erroGeral}
            </div>
          )}

          <fieldset disabled={enviando} className="border-0 p-0 m-0">
            <div className="mb-3">
              <label htmlFor={idCampo('titulo')} className="form-label">
                Título
              </label>
              <input
                type="text"
                {...propsCampo('titulo')}
                className={`form-control${erros.titulo ? ' is-invalid' : ''}`}
                maxLength={150}
                value={valores.titulo}
                onChange={(e) => mudar('titulo', e.target.value)}
              />
              {erroDe('titulo')}
            </div>

            <div className="mb-3">
              <label htmlFor={idCampo('descricao')} className="form-label">
                Descrição
              </label>
              <textarea
                {...propsCampo('descricao')}
                className={`form-control${erros.descricao ? ' is-invalid' : ''}`}
                rows={4}
                maxLength={2000}
                value={valores.descricao}
                onChange={(e) => mudar('descricao', e.target.value)}
              />
              {erroDe('descricao')}
            </div>

            <div className="row g-3 mb-3">
              <div className="col-12 col-md-6">
                <label htmlFor={idCampo('situacao')} className="form-label">
                  Situação
                </label>
                <select
                  {...propsCampo('situacao')}
                  className={`form-select${erros.situacao ? ' is-invalid' : ''}`}
                  value={valores.situacao}
                  onChange={(e) => mudar('situacao', e.target.value)}
                >
                  {SITUACOES.map((s) => (
                    <option key={s} value={s}>
                      {s}
                    </option>
                  ))}
                </select>
                {erroDe('situacao')}
              </div>

              <div className="col-12 col-md-6">
                <label htmlFor={idCampo('prazo')} className="form-label">
                  Prazo
                </label>
                <input
                  type="date"
                  {...propsCampo('prazo')}
                  className={`form-control${erros.prazo ? ' is-invalid' : ''}`}
                  min="2000-01-01"
                  max="2100-12-31"
                  value={valores.prazo}
                  onChange={(e) => mudar('prazo', e.target.value)}
                />
                {erroDe('prazo')}
              </div>
            </div>

            <div className="mb-3">
              <label htmlFor={idCampo('responsavel')} className="form-label">
                Responsável
              </label>
              <input
                type="text"
                {...propsCampo('responsavel')}
                className={`form-control${erros.responsavel ? ' is-invalid' : ''}`}
                maxLength={100}
                value={valores.responsavel}
                onChange={(e) => mudar('responsavel', e.target.value)}
              />
              {erroDe('responsavel')}
            </div>

            {temAnexoAtual && (
              <div className="mb-3">
                <div className="form-label mb-1" id={idCampo('anexo-atual')}>
                  Arquivo anexado
                </div>
                <p className="mb-2">
                  <LinkAnexo anexo={anexoAtual} />
                </p>
                <div role="radiogroup" aria-labelledby={idCampo('anexo-atual')}>
                  {[
                    ['manter', 'Manter o arquivo atual'],
                    ['substituir', 'Substituir por outro arquivo'],
                    ['remover', 'Remover o arquivo'],
                  ].map(([valor, rotulo]) => (
                    <div className="form-check" key={valor}>
                      <input
                        className="form-check-input"
                        type="radio"
                        name={`${base}-modo-anexo`}
                        id={idCampo(`modo-${valor}`)}
                        value={valor}
                        aria-invalid={erros.remover_anexo ? 'true' : undefined}
                        aria-describedby={erros.remover_anexo ? `${idCampo('remover_anexo')}-erro` : undefined}
                        checked={modoAnexo === valor}
                        onChange={() => mudarModo(valor)}
                      />
                      <label className="form-check-label" htmlFor={idCampo(`modo-${valor}`)}>
                        {rotulo}
                      </label>
                    </div>
                  ))}
                </div>
                {erroDe('remover_anexo')}
              </div>
            )}

            {mostrarArquivo && (
              <div className="mb-1">
                <label htmlFor={idCampo('anexo')} className="form-label">
                  {temAnexoAtual ? 'Novo arquivo' : 'Anexo'}
                </label>
                <input
                  type="file"
                  {...propsCampo('anexo')}
                  className={`form-control${erros.anexo ? ' is-invalid' : ''}`}
                  accept=".pdf,.png,.jpg,.jpeg"
                  aria-describedby={
                    erros.anexo ? `${idCampo('anexo')}-erro` : `${idCampo('anexo')}-ajuda`
                  }
                  onChange={(e) => {
                    setArquivo(e.target.files && e.target.files[0] ? e.target.files[0] : null)
                    if (erros.anexo) setErros((er) => ({ ...er, anexo: undefined }))
                  }}
                />
                <div className="form-text" id={`${idCampo('anexo')}-ajuda`}>
                  PDF, PNG, JPG ou JPEG, até 2 MB. Opcional.
                </div>
                {erroDe('anexo')}
              </div>
            )}
          </fieldset>
        </form>
      )}
    </ModalBase>
  )
}
