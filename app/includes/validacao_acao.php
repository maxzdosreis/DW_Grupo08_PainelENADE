<?php

require_once __DIR__ . '/validacao.php';

const SITUACOES_ACAO = ['Planejada', 'Em andamento', 'Concluída'];

function validar_acao(array $dados, bool $criando)
{
    $erros = [];
    $limpos = [];

    if ($criando) {
        $oferta = $dados['oferta_id'] ?? null;
        if (is_string($oferta)) {
            // Valor bruto: o trim() apagaria byte nulo das pontas.
            $oferta = tem_caractere_controle($oferta) ? '' : trim($oferta);
        }
        if (is_int($oferta) && $oferta > 0 && $oferta <= 999999999) {
            $limpos['oferta_id'] = $oferta;
        } elseif (is_string($oferta) && preg_match('/^[1-9]\d{0,8}$/', $oferta)) {
            $limpos['oferta_id'] = (int) $oferta;
        } else {
            $erros['oferta_id'] = 'Informe uma oferta válida.';
        }
    }

    $textos = [
        // campo => [máximo, rótulo, "vazio", "longo", aceita quebra de linha, "quebra"]
        'titulo' => [150, 'título', 'Informe o título da ação.', 'O título deve ter no máximo 150 caracteres.', false, 'O título não pode conter quebras de linha.'],
        'descricao' => [2000, 'descrição', 'Informe a descrição da ação.', 'A descrição deve ter no máximo 2000 caracteres.', true, ''],
        'responsavel' => [100, 'responsável', 'Informe o responsável pela ação.', 'O responsável deve ter no máximo 100 caracteres.', false, 'O responsável não pode conter quebras de linha.'],
    ];
    foreach ($textos as $campo => [$max, $rotulo, $msgVazio, $msgLongo, $multilinha, $msgQuebra]) {
        $valor = $dados[$campo] ?? null;
        if ($valor === null) {
            $erros[$campo] = $msgVazio;
            continue;
        }
        if (!is_string($valor)) {
            $erros[$campo] = 'O valor informado para ' . $rotulo . ' é inválido.';
            continue;
        }
        if (!texto_utf8_valido($valor) || tem_caractere_controle($valor)) {
            $erros[$campo] = 'O ' . $rotulo . ' contém caracteres inválidos.';
            continue;
        }
        if (!$multilinha && tem_quebra_ou_tabulacao($valor)) {
            $erros[$campo] = $msgQuebra;
            continue;
        }
        $valor = trim($valor);
        if ($valor === '') {
            $erros[$campo] = $msgVazio;
        } elseif (strlen($valor) > $max * 4 || contar_caracteres($valor) > $max) {
            $erros[$campo] = $msgLongo;
        } else {
            $limpos[$campo] = $valor;
        }
    }

    $situacao = $dados['situacao'] ?? null;
    if (is_string($situacao) && tem_caractere_controle($situacao)) {
        $situacao = 'inválida';
    }
    if ($situacao === null || (is_string($situacao) && trim($situacao) === '')) {
        $erros['situacao'] = 'Informe a situação da ação.';
    } elseif (!is_string($situacao) || !in_array(trim($situacao), SITUACOES_ACAO, true)) {
        $erros['situacao'] = 'Situação inválida. Use Planejada, Em andamento ou Concluída.';
    } else {
        $limpos['situacao'] = trim($situacao);
    }

    $prazo = $dados['prazo'] ?? null;
    if (is_string($prazo) && tem_caractere_controle($prazo)) {
        $prazo = 'inválido';
    }
    if ($prazo === null || (is_string($prazo) && trim($prazo) === '')) {
        $erros['prazo'] = 'Informe o prazo da ação.';
    } elseif (!is_string($prazo) || !data_valida_iso(trim($prazo))) {
        $erros['prazo'] = 'Informe uma data válida no formato AAAA-MM-DD.';
    } elseif ((int) substr(trim($prazo), 0, 4) < 2000 || (int) substr(trim($prazo), 0, 4) > 2100) {
        $erros['prazo'] = 'Informe um prazo entre 2000 e 2100.';
    } else {
        $limpos['prazo'] = trim($prazo);
    }

    return [$erros, $limpos];
}

function data_valida_iso($texto)
{
    if (!preg_match('/^(\d{4})-\d{2}-\d{2}$/', $texto, $m) || (int) $m[1] < 1) {
        return false;
    }
    $data = DateTime::createFromFormat('!Y-m-d', $texto);
    $problemas = DateTime::getLastErrors();
    if ($data === false || ($problemas && ($problemas['warning_count'] > 0 || $problemas['error_count'] > 0))) {
        return false;
    }
    return $data->format('Y-m-d') === $texto;
}
