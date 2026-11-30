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
        $campos = [];
        foreach (['id' => $id, 'oferta_id' => $ofertaId] as $nome => $v) {
            if ($v === false) {
                $campos[$nome] = 'Informe um número inteiro positivo.';
            }
        }
        responder_422('Parâmetro inválido.', $campos);
        return;
    }
    if ($id === null && $ofertaId === null) {
        responder_422('Informe oferta_id ou id.', ['oferta_id' => 'Informe oferta_id ou id.']);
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
        responder_422('Parâmetro inválido.', ['id' => 'Informe um número inteiro positivo.']);
        return;
    }

    if ($id === null && limite_post_excedido()) {
        responder_422('Corrija os campos indicados.', ['anexo' => MSG_ANEXO_TAMANHO]);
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

        $anexo = null;
        if ($id === null) {
            [$erroAnexo, $anexo] = processar_upload_anexo($_FILES['anexo'] ?? []);
            if ($erroAnexo !== null) {
                $erros['anexo'] = $erroAnexo;
            }
        }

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

        $nomeArmazenado = null;
        if ($anexo !== null) {
            try {
                $nomeArmazenado = salvar_upload_anexo($anexo);
            } catch (Throwable $e) {
                error_log('Erro ao salvar anexo: ' . $e->getMessage());
                responder_json(['ok' => false, 'erro' => 'Não foi possível salvar o arquivo.'], 500);
                return;
            }
        }

        try {
            $novoId = criar_acao(
                $pdo,
                $limpos,
                $anexo !== null ? $anexo['nome_original'] : null,
                $nomeArmazenado
            );
        } catch (PDOException $e) {
            if ($nomeArmazenado !== null) {
                remover_arquivo_upload($nomeArmazenado);
            }
            throw $e;
        }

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


function tratar_delete()
{
    $id = ler_inteiro_query('id');
    if ($id === null || $id === false) {
        responder_422('Parâmetro inválido.', ['id' => 'Informe um número inteiro positivo.']);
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
