<?php

const SITUACOES_ACAO = ['Planejada', 'Em andamento', 'Concluída'];

function validar_acao(array $dados, bool $criando)
{
    $erros = [];
    $limpos = [];

    if ($criando) {
        $oferta = $dados['oferta_id'] ?? null;
        if (is_string($oferta)) {
            $oferta = trim($oferta);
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
        // campo => [máximo, rótulo com artigo, "vazio", "longo"]
        'titulo' => [150, 'título', 'Informe o título da ação.', 'O título deve ter no máximo 150 caracteres.'],
        'descricao' => [2000, 'descrição', 'Informe a descrição da ação.', 'A descrição deve ter no máximo 2000 caracteres.'],
        'responsavel' => [100, 'responsável', 'Informe o responsável pela ação.', 'O responsável deve ter no máximo 100 caracteres.'],
    ];
    foreach ($textos as $campo => [$max, $rotulo, $msgVazio, $msgLongo]) {
        $valor = $dados[$campo] ?? null;
        if ($valor === null) {
            $erros[$campo] = $msgVazio;
            continue;
        }
        // Arrays, números e booleanos não são texto: erro de validação.
        if (!is_string($valor) || !mb_check_encoding($valor, 'UTF-8')) {
            $erros[$campo] = 'O valor informado para ' . $rotulo . ' é inválido.';
            continue;
        }
        $valor = trim($valor);
        if ($valor === '') {
            $erros[$campo] = $msgVazio;
        } elseif (mb_strlen($valor, 'UTF-8') > $max) {
            $erros[$campo] = $msgLongo;
        } else {
            $limpos[$campo] = $valor;
        }
    }

    $situacao = $dados['situacao'] ?? null;
    if ($situacao === null || (is_string($situacao) && trim($situacao) === '')) {
        $erros['situacao'] = 'Informe a situação da ação.';
    } elseif (!is_string($situacao) || !in_array(trim($situacao), SITUACOES_ACAO, true)) {
        $erros['situacao'] = 'Situação inválida. Use Planejada, Em andamento ou Concluída.';
    } else {
        $limpos['situacao'] = trim($situacao);
    }

    $prazo = $dados['prazo'] ?? null;
    if ($prazo === null || (is_string($prazo) && trim($prazo) === '')) {
        $erros['prazo'] = 'Informe o prazo da ação.';
    } elseif (!is_string($prazo) || !data_valida_iso(trim($prazo))) {
        $erros['prazo'] = 'Informe uma data válida no formato AAAA-MM-DD.';
    } else {
        $limpos['prazo'] = trim($prazo);
    }

    return [$erros, $limpos];
}

function data_valida_iso($texto)
{
    if (!preg_match('/^(\d{4})-\d{2}-\d{2}$/', $texto, $m) || (int) $m[1] < 1000) {
        return false;
    }
    $data = DateTime::createFromFormat('!Y-m-d', $texto);
    $problemas = DateTime::getLastErrors();
    if ($data === false || ($problemas && ($problemas['warning_count'] > 0 || $problemas['error_count'] > 0))) {
        return false;
    }
    return $data->format('Y-m-d') === $texto;
}
