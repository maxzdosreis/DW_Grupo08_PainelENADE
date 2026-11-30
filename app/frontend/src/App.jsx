import { useEffect, useState } from 'react'
import { ERRO_SESSAO, usuarioAtual } from './api.js'
import Login from './components/Login.jsx'
import Painel from './components/Painel.jsx'

export default function App() {
  const [estado, setEstado] = useState('carregando')
  const [usuario, setUsuario] = useState(null)
  const [mensagem, setMensagem] = useState(null)

  useEffect(() => {
    let ativo = true
    usuarioAtual().then((r) => {
      if (!ativo) return
      if (r.ok) {
        setUsuario(r.dados.usuario)
        setEstado('logado')
      } else {
        setEstado('deslogado')
      }
    })
    return () => {
      ativo = false
    }
  }, [])

  function aoEntrar(u) {
    setMensagem(null)
    setUsuario(u)
    setEstado('logado')
  }

  function aoSair() {
    setMensagem({ tipo: 'sucesso', texto: 'Você saiu do sistema.' })
    setUsuario(null)
    setEstado('deslogado')
  }

  function aoSessaoExpirada() {
    setMensagem({ tipo: 'aviso', texto: ERRO_SESSAO })
    setUsuario(null)
    setEstado('deslogado')
  }

  if (estado === 'carregando') {
    return (
      <div className="tela-centro">
        <div className="spinner-border text-primary" role="status">
          <span className="visually-hidden">Carregando...</span>
        </div>
      </div>
    )
  }

  if (estado === 'logado') {
    return <Painel usuario={usuario} onSair={aoSair} onSessaoExpirada={aoSessaoExpirada} />
  }

  return <Login aoEntrar={aoEntrar} mensagem={mensagem} aoFecharMensagem={() => setMensagem(null)} />
}
