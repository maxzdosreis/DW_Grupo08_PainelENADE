import { useRef, useState } from 'react'
import { login as fazerLogin } from '../api.js'
import AlertaSucesso from './AlertaSucesso.jsx'

export default function Login({ aoEntrar, mensagem, aoFecharMensagem }) {
  const [usuario, setUsuario] = useState('')
  const [senha, setSenha] = useState('')
  const [erros, setErros] = useState({})
  const [erroServidor, setErroServidor] = useState('')
  const [enviando, setEnviando] = useState(false)
  const campoLogin = useRef(null)
  const campoSenha = useRef(null)

  function focarPrimeiroErro(lista) {
    setTimeout(() => {
      if (lista.login) campoLogin.current?.focus()
      else if (lista.senha) campoSenha.current?.focus()
    }, 0)
  }

  async function enviar(evento) {
    evento.preventDefault()
    setErroServidor('')
    if (aoFecharMensagem) aoFecharMensagem()

    const novosErros = {}
    if (usuario.trim() === '') novosErros.login = 'Informe o login.'
    if (senha === '') novosErros.senha = 'Informe a senha.'
    setErros(novosErros)
    if (Object.keys(novosErros).length > 0) {
      focarPrimeiroErro(novosErros)
      return
    }

    setEnviando(true)
    const r = await fazerLogin(usuario.trim(), senha)
    setEnviando(false)
    setSenha('')

    if (r.ok) {
      aoEntrar(r.dados.usuario)
      return
    }

    const campos = r.status === 422 && r.dados.campos && typeof r.dados.campos === 'object' ? r.dados.campos : {}
    const doServidor = {}
    if (typeof campos.login === 'string') doServidor.login = campos.login
    if (typeof campos.senha === 'string') doServidor.senha = campos.senha
    setErros(doServidor)
    if (Object.keys(doServidor).length > 0) {
      setErroServidor('')
      focarPrimeiroErro(doServidor)
    } else {
      setErroServidor(r.dados.erro || 'Não foi possível entrar. Tente novamente.')
    }
  }

  function propsCampo(nome) {
    return {
      className: 'form-control' + (erros[nome] ? ' is-invalid' : ''),
      'aria-invalid': erros[nome] ? 'true' : undefined,
      'aria-describedby': erros[nome] ? `${nome}-erro` : undefined,
    }
  }

  return (
    <main className="tela-centro">
      <div className="card cartao-login shadow-sm">
        <div className="card-body p-4">
          <h1 className="h3 titulo-painel mb-1">Painel ENADE</h1>
          <p className="text-secondary mb-4">Gestão por indicadores</p>

          {mensagem && mensagem.tipo === 'sucesso' && !erroServidor && (
            <AlertaSucesso texto={mensagem.texto} onFechar={aoFecharMensagem} />
          )}

          {mensagem && mensagem.tipo === 'aviso' && !erroServidor && (
            <AlertaSucesso texto={mensagem.texto} onFechar={aoFecharMensagem} variante="warning" />
          )}

          {erroServidor && (
            <div className="alert alert-danger" role="alert">
              {erroServidor}
            </div>
          )}

          <form onSubmit={enviar} noValidate>
            <div className="mb-3">
              <label htmlFor="login" className="form-label">Login</label>
              <input
                id="login"
                name="login"
                type="text"
                ref={campoLogin}
                {...propsCampo('login')}
                autoComplete="username"
                value={usuario}
                onChange={(e) => { setUsuario(e.target.value); setErroServidor('') }}
                disabled={enviando}
              />
              {erros.login && (
                <div className="invalid-feedback" id="login-erro">{erros.login}</div>
              )}
            </div>

            <div className="mb-4">
              <label htmlFor="senha" className="form-label">Senha</label>
              <input
                id="senha"
                name="senha"
                type="password"
                ref={campoSenha}
                {...propsCampo('senha')}
                autoComplete="current-password"
                value={senha}
                onChange={(e) => { setSenha(e.target.value); setErroServidor('') }}
                disabled={enviando}
              />
              {erros.senha && (
                <div className="invalid-feedback" id="senha-erro">{erros.senha}</div>
              )}
            </div>

            <button type="submit" className="btn btn-primary w-100" disabled={enviando}>
              {enviando ? 'Entrando...' : 'Entrar'}
            </button>
          </form>
        </div>
      </div>
    </main>
  )
}
