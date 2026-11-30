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
        responder_json(['ok' => false, 'erro' => 'Operação não permitida.'], 405);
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
                $campos[$nome] = 'Valor inválido. Recarregue a página e tente novamente.';
            }
        }
        responder_422('Os dados enviados são inválidos. Recarregue a página e tente novamente.', $campos);
        return;
    }
    if ($id === null && $ofertaId === null) {
        responder_422('Informe a oferta ou a ação desejada.', ['oferta_id' => 'Informe a oferta ou a ação desejada.']);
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
        responder_422('Os dados enviados são inválidos. Recarregue a página e tente novamente.', ['id' => 'Valor inválido. Recarregue a página e tente novamente.']);
        return;
    }

    if (limite_post_excedido()) {
        responder_422('Corrija os campos indicados.', ['anexo' => MSG_ANEXO_TAMANHO]);
        return;
    }

    $corpo = ler_corpo_requisicao();

    try {
        $pdo = conectar();

        $acaoAtual = null;
        if ($id !== null) {
            $acaoAtual = buscar_acao($pdo, $id);
            if ($acaoAtual === null) {
                responder_json(['ok' => false, 'erro' => 'Ação não encontrada.'], 404);
                return;
            }
        }

        [$erros, $limpos] = validar_acao($corpo, $id === null);

        [$erroAnexo, $anexo] = processar_upload_anexo($_FILES['anexo'] ?? []);
        if ($erroAnexo !== null) {
            $erros['anexo'] = $erroAnexo;
        }

        $remover = false;
        if ($id !== null) {
            [$erroRemover, $remover] = ler_remover_anexo($corpo);
            if ($erroRemover !== null) {
                $erros['remover_anexo'] = $erroRemover;
            } elseif ($remover && $anexo !== null) {
                $erros['anexo'] = MSG_ANEXO_CONFLITO;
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
            editar_acao($pdo, $id, $acaoAtual, $limpos, $anexo, $remover);
            return;
        }

        if (buscar_oferta_resumo($pdo, $limpos['oferta_id']) === null) {
            responder_json(['ok' => false, 'erro' => 'Oferta não encontrada.'], 404);
            return;
        }

        $nomeArmazenado = null;
        if ($anexo !== null) {
            $nomeArmazenado = salvar_anexo_ou_responder_500($anexo);
            if ($nomeArmazenado === null) {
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
        } catch (Throwable $e) {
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

function editar_acao(PDO $pdo, int $id, array $acaoAtual, array $limpos, ?array $anexo, bool $remover)
{
    $antigo = (string) $acaoAtual['anexo_arquivo'];
    $novoArquivo = null;
    $alteracao = 'manter';
    $resultado = 'nenhuma_alteracao';

    if ($anexo !== null) {
        $novoArquivo = salvar_anexo_ou_responder_500($anexo);
        if ($novoArquivo === null) {
            return;
        }
        $alteracao = ['nome_original' => $anexo['nome_original'], 'arquivo' => $novoArquivo];
        $resultado = $antigo !== '' ? 'substituido' : 'adicionado';
    } elseif ($remover && $antigo !== '') {
        $alteracao = 'remover';
        $resultado = 'removido';
    }

    try {
        atualizar_acao($pdo, $id, $limpos, $alteracao);
    } catch (Throwable $e) {
        if ($novoArquivo !== null) {
            remover_arquivo_upload($novoArquivo);
        }
        throw $e;
    }

    $aviso = null;
    if ($antigo !== '' && $resultado !== 'nenhuma_alteracao') {
        try {
            if (contar_acoes_com_arquivo($pdo, $antigo, $id) === 0) {
                $caminho = caminho_seguro_upload($antigo);
                if ($caminho !== null && is_file($caminho) && !remover_arquivo_upload($antigo)) {
                    error_log('Ação ' . $id . ' atualizada, mas o anexo anterior "' . $antigo . '" não pôde ser removido.');
                    $aviso = 'A ação foi atualizada, mas o anexo anterior não pôde ser removido do servidor.';
                }
            }
        } catch (Throwable $e) {
            error_log('Ação ' . $id . ' atualizada, mas falhou ao remover o anexo anterior: ' . $e->getMessage());
            $aviso = 'A ação foi atualizada, mas o anexo anterior não pôde ser removido do servidor.';
        }
    }

    $resposta = [
        'ok' => true,
        'mensagem' => 'Ação atualizada com sucesso.',
        'acao' => formatar_acao(buscar_acao($pdo, $id)),
        'anexo_resultado' => $resultado,
    ];
    if ($aviso !== null) {
        $resposta['aviso'] = $aviso;
    }
    responder_json($resposta);
}

function salvar_anexo_ou_responder_500(array $anexo): ?string
{
    try {
        return salvar_upload_anexo($anexo);
    } catch (Throwable $e) {
        error_log('Erro ao salvar anexo: ' . $e->getMessage());
        responder_json(['ok' => false, 'erro' => 'Não foi possível salvar o anexo. Tente novamente.'], 500);
        return null;
    }
}

function tratar_delete()
{
    // DECISÃO DO PROJETO: ao excluir uma ação com anexo, o arquivo físico em app/uploads/
    // também é removido, exceto se outra ação ainda referenciar o mesmo arquivo. Se o
    // registro for excluído mas o arquivo não puder ser apagado, a exclusão continua valendo
    // e a resposta traz o campo "aviso". Ver README, seção 7.
    $id = ler_inteiro_query('id');
    if ($id === null || $id === false) {
        responder_422('Os dados enviados são inválidos. Recarregue a página e tente novamente.', ['id' => 'Valor inválido. Recarregue a página e tente novamente.']);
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
                $aviso = 'A ação foi excluída, mas o anexo não pôde ser removido do servidor.';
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
