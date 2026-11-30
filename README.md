# DW_Grupo08_PainelENADE

## 1. Sobre o projeto

(a preencher)

## 2. Tecnologias

(a preencher)

## 3. Pré-requisitos

(a preencher)

## 4. Instalação e configuração do banco

(a preencher)

## 5. Execução

(a preencher)

## 6. Usuário de demonstração

(a preencher)

## 7. Decisões do projeto

### Exclusão de ações e arquivos anexos

Decisão: **o arquivo físico também é removido**.

- Ao excluir uma ação com anexo, o registro é removido do banco e o arquivo correspondente em `app/uploads/` também é apagado.
- Exceção: se outra ação ainda referenciar o mesmo arquivo, o arquivo é mantido.
- Se o registro for excluído mas o arquivo não puder ser removido do servidor (por exemplo, já não existir ou faltar permissão), a exclusão da ação continua valendo. A resposta da API traz o campo `aviso` (e o evento é gravado no log de erros do PHP). A tela de ações ainda não existe no frontend atual, então hoje o aviso aparece apenas na resposta da API (ver seção 8).
- Na edição de uma ação:
  - **manter** o anexo (não enviar arquivo nem pedir remoção) não altera nada;
  - **substituir** grava o novo arquivo e apaga o antigo;
  - **remover** limpa o anexo da ação e apaga o arquivo antigo;
  - valem as mesmas exceções e o mesmo tipo de aviso. Na edição, o aviso só é gerado quando o arquivo antigo existe no disco e a remoção falha; se ele já não existia, nada é avisado.
  - enviar um arquivo novo e pedir a remoção na mesma requisição é rejeitado (HTTP 422).
- Motivo: evitar arquivos órfãos em `app/uploads/` e manter a pasta coerente com o banco.
- Segurança: o mecanismo só apaga arquivos dentro de `app/uploads/` (o nome gravado é validado como nome base, sem `/`, `\` ou `..`), nunca caminhos fora dela.

### Regras do upload de anexos

- Tipos aceitos: PDF, PNG, JPG e JPEG.
- Tamanho máximo: 2 MB por arquivo; arquivo vazio é rejeitado.
- Quando a extensão `fileinfo` do PHP está habilitada, o tipo real do conteúdo também é conferido com a extensão informada.
- O nome armazenado é gerado pelo sistema, no formato `acao_<16 caracteres hexadecimais>.<ext>`. O nome original enviado é guardado no banco apenas para exibição.
- O anexo é opcional.
- A pasta `app/uploads/` tem um `.htaccess` que impede a listagem do diretório e a execução de scripts.
- Limites do PHP que precisam estar ativos: `upload_max_filesize` de pelo menos `2M` e `post_max_size` de pelo menos `3M` (recomendado, para caber o arquivo de 2 MB mais os campos do formulário). Os valores padrão do PHP (`2M` e `8M`) já atendem.

### Dados do recorte R09

- 2 ofertas: DIREITO (O07) e TECNOLOGIA EM GESTÃO PÚBLICA (O35).
- 22 resultados (11 edições por oferta, 2015 a 2025): 4 oficiais do Inep e 18 simulados para fins didáticos.
- A origem de cada edição é identificada na tela (selo e aviso "oficial" ou "simulado") e no banco (coluna `resultado.origem_dado`, com os valores `OFICIAL_INEP` e `SIMULADO_DIDATICO`).
- Registros simulados **não** são resultados oficiais.

## 8. Limitações conhecidas

- Existe um único tipo de usuário (tabela `usuario`, sem perfis ou permissões diferenciadas).
- Não há proteção contra CSRF: está fora do escopo até a Aula 12. A sessão usa cookie `HttpOnly` com `SameSite=Lax`.
- A validação do anexo confere extensão, tamanho e, quando a extensão `fileinfo` está habilitada, o tipo do conteúdo; não há verificação avançada (por exemplo, antivírus ou análise do conteúdo do arquivo).
- O frontend atual não tem tela de cadastro, edição ou exclusão de ações; os avisos de remoção de arquivo (`aviso`) estão disponíveis na resposta da API e no log do PHP.

## 9. Estrutura do projeto

(a preencher)
