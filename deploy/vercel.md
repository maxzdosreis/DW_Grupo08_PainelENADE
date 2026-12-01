# Front-end na Vercel (origem única, proxy para o Render)

A Vercel serve só os estáticos do React em `/app/painel/...`. Tudo que é PHP passa por *rewrites*
externos para o Render, então o navegador enxerga **uma única origem** (sem CORS e sem cookie de terceiros).

```
Navegador -> https://SEU-PROJETO.vercel.app/app/painel/   (estático, Vercel)
          -> https://SEU-PROJETO.vercel.app/app/api/*      (rewrite -> Render)
          -> https://SEU-PROJETO.vercel.app/app/uploads/*  (rewrite -> Render)
```

## 1. Importar o repositório
1. Vercel > **Add New > Project** > escolha o repositório.
2. **Root Directory**: `./` (raiz do repositório).
3. **Framework Preset**: `Other` (o `vercel.json` já define `framework: null`).
4. **Build/Output/Install**: deixe tudo em branco (sem *override*); valem os do `vercel.json`:
   - Install: `cd app/frontend && npm ci`
   - Build: `cd app/frontend && npm run build && ...` (copia `app/painel` para `dist/app/painel`)
   - Output: `dist`
5. **Environment Variables**: nenhuma é necessária.
6. Deploy.

> Erro `No Output Directory named "dist"` = o `vercel.json` não está na raiz importada
> (ou o preset Vite está sobrescrevendo). Confira o Root Directory e limpe os *overrides*.

## 2. Onde trocar RENDER_URL
Arquivo `vercel.json`, bloco `rewrites`. Há **2 ocorrências** (API e uploads); troque as duas por
o host do Render, **sem barra final e sem `/app`**, ex.: `painel-enade.onrender.com`.

Resultado: `https://painel-enade.onrender.com/app/api/:path*` e `.../app/uploads/:path*`.
Faça commit e push; a Vercel redeploya sozinha.

## 3. Cookie de sessão
`PHPSESSID`, Path `/`, sem Domain, `HttpOnly`, `SameSite=Lax`, e `Secure` quando a requisição vem por
HTTPS (`app/includes/auth.php` detecta `X-Forwarded-Proto`). Passa pelo rewrite normalmente.

## 4. Uploads (atenção)
No plano free do Render o disco é **efêmero**: anexos criados depois do deploy somem em
redeploy/reinício. Os anexos de demonstração (versionados na imagem) continuam.
O `Content-Type` vem do Apache do Render e é repassado pelo rewrite.

## 5. Checklist de teste manual
- [ ] `https://SEU.vercel.app/` redireciona para `/app/painel/` e mostra o login.
- [ ] Login com usuário válido; recarregar a página mantém a sessão.
- [ ] DevTools > Network: chamadas vão a `/app/api/...` (mesma origem), status 200, sem erro de CORS.
- [ ] DevTools > Application > Cookies: `PHPSESSID` com Secure, HttpOnly, SameSite=Lax.
- [ ] Filtros do painel (curso/ano etc.) atualizam os dados.
- [ ] Criar ação com anexo (PDF/PNG até 2 MB).
- [ ] Abrir o anexo: abre em `/app/uploads/...` com o tipo correto.
- [ ] Anexo demo abre normalmente.
- [ ] Logout e voltar ao login.

## 6. Problemas comuns
- **503/timeout no primeiro acesso**: *cold start* do Render free (~30-60 s). Aguarde e recarregue.
- **404 em `/app/api/...`**: `RENDER_URL` errado/não trocado, ou o Render não serve em `/app/`.
  Teste direto: `curl -I https://RENDER_URL/app/api/me.php`.
- **Cookie não persiste / volta ao login**: site aberto por outro domínio que não o da Vercel,
  rewrites quebrados (resposta vindo de outra origem), ou bloqueio de cookies no navegador.
- **API chamada em `/api` (404)**: abriu `/app/painel` sem barra final; o redirect do `vercel.json`
  corrige, mas verifique se o deploy está atualizado.
- **Anexo novo sumiu**: disco efêmero do Render (item 4).

## 7. 502 no login
`502 Bad Gateway` em `/app/api/*` = o rewrite aponta para um host inexistente (`RENDER_URL` nao trocado
no `vercel.json`). Depois de trocar, se vier `500`, veja os logs do Render. Para TiDB Cloud defina no Render:
`DB_HOST`, `DB_PORT=4000`, `DB_NAME`, `DB_USER`, `DB_PASSWORD`, `DB_SSL=1`, `SESSION_COOKIE_SECURE=1`.
