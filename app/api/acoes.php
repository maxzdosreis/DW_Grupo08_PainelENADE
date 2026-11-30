<?php

require_once __DIR__ . '/../includes/resposta.php';
require_once __DIR__ . '/../includes/db.php';
require_once __DIR__ . '/../includes/auth.php';
require_once __DIR__ . '/../includes/formatacao.php';
require_once __DIR__ . '/../includes/parametros.php';
require_once __DIR__ . '/../includes/corpo.php';
require_once __DIR__ . '/../includes/validacao_acao.php';
require_once __DIR__ . '/../includes/acoes_repo.php';
require_once __DIR__ . '/../includes/uploads.php';

exigir_login();

switch ($_SERVER['REQUEST_METHOD']) {
    case 'GET':
        tratar_get();
        break;
    case 'POST':
        tratar_post();
        break;
    case 'DELETE':
        tratar_delete();
        break;
    default:
        header('Allow: GET, POST, DELETE');
        responder_json(['ok' => false, 'erro' => 'Método não permitido.'], 405);
        break;
}

function tratar_get()
{
    $id = ler_inteiro_query('id');
    $ofertaId = ler_inteiro_query('oferta_id');

    if ($id === false || $ofertaId === false) {
        responder_json(['ok' => false, 'erro' => 'Parâmetro inválido.'], 422);
        return;
    }
    if ($id === null && $ofertaId === null) {
        responder_json(['ok' => false, 'erro' => 'Informe oferta_id ou id.'], 422);
        return;
    }

    try {
        $pdo = conectar();

        if ($id !== null) {
            $linha = buscar_acao($pdo, $id);
            if ($linha === null) {
                responder_json(['ok' => false, 'erro' => 'Ação não encontrada.'], 404);
                return;
            }
            responder_json(['ok' => true, 'acao' => formatar_acao($linha)]);
            return;
        }

        $oferta = buscar_oferta_resumo($pdo, $ofertaId);
        if ($oferta === null) {
            responder_json(['ok' => false, 'erro' => 'Oferta não encontrada.'], 404);
            return;
        }

        $acoes = array_map('formatar_acao', listar_acoes_da_oferta($pdo, $ofertaId));
        responder_json([
            'ok' => true,
            'oferta' => $oferta,
            'total' => count($acoes),
            'acoes' => $acoes,
        ]);
    } catch (PDOException $e) {
        error_log('Erro ao buscar ações: ' . $e->getMessage());
        responder_json(['ok' => false, 'erro' => 'Erro interno. Tente novamente.'], 500);
    }
}

function tratar_post()
{
    $id = ler_inteiro_query('id');
    if ($id === false) {
        responder_json(['ok' => false, 'erro' => 'Parâmetro inválido.'], 422);
        return;
    }

    $corpo = ler_corpo_requisicao();

    try {
        $pdo = conectar();

        if ($id !== null && buscar_acao($pdo, $id) === null) {
            responder_json(['ok' => false, 'erro' => 'Ação não encontrada.'], 404);
            return;
        }

        [$erros, $limpos] = validar_acao($corpo, $id === null);
        if ($erros) {
            responder_json([
                'ok' => false,
                'erro' => 'Corrija os campos indicados.',
                'campos' => $erros,
            ], 422);
            return;
        }

        if ($id !== null) {
            atualizar_acao($pdo, $id, $limpos);
            responder_json([
                'ok' => true,
                'mensagem' => 'Ação atualizada com sucesso.',
                'acao' => formatar_acao(buscar_acao($pdo, $id)),
            ]);
            return;
        }

        if (buscar_oferta_resumo($pdo, $limpos['oferta_id']) === null) {
            responder_json(['ok' => false, 'erro' => 'Oferta não encontrada.'], 404);
            return;
        }

        $novoId = criar_acao($pdo, $limpos);
        responder_json([
            'ok' => true,
            'mensagem' => 'Ação cadastrada com sucesso.',
            'acao' => formatar_acao(buscar_acao($pdo, $novoId)),
        ], 201);
    } catch (PDOException $e) {
        error_log('Erro ao salvar ação: ' . $e->getMessage());
        responder_json(['ok' => false, 'erro' => 'Erro interno. Tente novamente.'], 500);
    }
}

// DELETE /api/acoes.php?id=N — exclui uma ação de acompanhamento.
//
// Decisão de projeto: se a ação tinha anexo, o arquivo físico em app/uploads/ também é
// removido, para não deixar arquivos órfãos. O registro no banco é apagado PRIMEIRO e é
// ele que manda: se o arquivo não puder ser apagado, a resposta continua 200, com aviso.
// O arquivo é preservado quando outra ação ainda referencia o mesmo anexo_arquivo.
function tratar_delete()
{
    $id = ler_inteiro_query('id');
    if ($id === null || $id === false) {
        responder_json(['ok' => false, 'erro' => 'Parâmetro inválido.'], 422);
        return;
    }

    try {
        $pdo = conectar();

        $acao = buscar_acao($pdo, $id);
        if ($acao === null) {
            responder_json(['ok' => false, 'erro' => 'Ação não encontrada.'], 404);
            return;
        }

        if (!excluir_acao($pdo, $id)) {
            // Outra requisição já excluiu a ação entre a busca e o DELETE.
            responder_json(['ok' => false, 'erro' => 'Ação não encontrada.'], 404);
            return;
        }

        $arquivoRemovido = false;
        $aviso = null;
        $arquivo = (string) $acao['anexo_arquivo'];

        if ($arquivo !== '' && contar_acoes_com_arquivo($pdo, $arquivo, $id) === 0) {
            $arquivoRemovido = remover_arquivo_upload($arquivo);
            if (!$arquivoRemovido) {
                error_log('Ação ' . $id . ' excluída, mas o anexo "' . $arquivo . '" não pôde ser removido.');
                $aviso = 'A ação foi excluída, mas o arquivo anexo não pôde ser removido do disco.';
            }
        }

        $resposta = [
            'ok' => true,
            'mensagem' => 'Ação excluída com sucesso.',
            'arquivo_removido' => $arquivoRemovido,
        ];
        if ($aviso !== null) {
            $resposta['aviso'] = $aviso;
        }
        responder_json($resposta);
    } catch (PDOException $e) {
        error_log('Erro ao excluir ação: ' . $e->getMessage());
        responder_json(['ok' => false, 'erro' => 'Erro interno. Tente novamente.'], 500);
    }
}
